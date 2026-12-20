"""Transfer experiment. Frozen Qwen3 backbone, supervised linear probes, no chat prompt."""
from pathlib import Path
import os,sys,csv,json,time,hashlib
os.environ['HF_HUB_OFFLINE']='1'
os.environ['TRANSFORMERS_OFFLINE']='1'
import torch,transformers
from film_device import select_device, synchronize
from torch import nn
import torch.nn.functional as F
from transformers import AutoModel,AutoTokenizer
from fetch_qwen import MODEL,REV,BASE
from model import SEEDS,LABELS,clean

HERE=Path(__file__).resolve().parent
MODES=['qmean','qlast']
class Embedder:
    def __init__(self):
        self.device=select_device()
        self.gpu=self.device=='cuda'
        path=Path(os.environ.get('FILMDB_QWEN',str(BASE)))
        if not (path/'model.safetensors').exists():raise SystemExit('请先运行 python -B nlq/fetch_qwen.py')
        self.tok=AutoTokenizer.from_pretrained(path,local_files_only=True,trust_remote_code=False,padding_side='right')
        self.net=AutoModel.from_pretrained(path,local_files_only=True,trust_remote_code=False,
                 use_safetensors=True,dtype=torch.bfloat16 if self.gpu and torch.cuda.is_bf16_supported() else torch.float32).eval().to(self.device)
        self.net.requires_grad_(False)
    @torch.no_grad()
    def embed(self,questions):
        t=self.tok([clean(q)+'\n操作' for q in questions],padding=True,add_special_tokens=False,return_tensors='pt').to(self.device)
        h=self.net(**t,use_cache=False).last_hidden_state.float()
        n=t.attention_mask.sum(1)
        # Pool question tokens only, omitting the fixed suffix. The second representation
        # reads the last suffix token, which attends to the complete question.
        tail=len(self.tok.encode('\n操作',add_special_tokens=False))
        mask=torch.arange(h.shape[1],device=self.device)[None,:]<(n-tail)[:,None]
        return {'qmean':((h*mask.unsqueeze(-1)).sum(1)/(n-tail).clamp_min(1)[:,None]).cpu(),
                'qlast':h[torch.arange(len(n),device=self.device),n-1].cpu()}
    def batches(self,questions):
        if self.gpu:torch.cuda.reset_peak_memory_stats()
        synchronize(self.device)
        start=time.perf_counter()
        parts=[self.embed(questions[i:i+16]) for i in range(0,len(questions),16)]
        synchronize(self.device)
        t=time.perf_counter()-start
        return {m:torch.cat([p[m] for p in parts]) for m in MODES},dict(n=len(questions),seconds=t,
            peak_mib=torch.cuda.max_memory_allocated()/2**20 if self.gpu else None)

def train(x,y):
    mu=x.mean(0)
    z=F.normalize(x-mu)*x.shape[1]**.5
    heads=[]
    for seed in SEEDS:
        torch.manual_seed(seed)
        head=nn.Linear(z.shape[1],8)
        opt=torch.optim.AdamW(head.parameters(),lr=.003,weight_decay=.01)
        for epoch in range(12):
            for ix in torch.randperm(len(y)).split(128):
                opt.zero_grad(set_to_none=True)
                F.cross_entropy(head(z[ix]),y[ix]).backward()
                torch.nn.utils.clip_grad_norm_(head.parameters(),1.)
                opt.step()
        heads.append(head.state_dict())
    return {'mu':mu,'heads':heads}
@torch.no_grad()
def infer(x,model):
    z=F.normalize(x-model['mu'])*x.shape[1]**.5
    return torch.stack([F.linear(z,w['weight'],w['bias']).softmax(-1) for w in model['heads']]).mean(0)
def classify(items,modes,fit=False):
    start=time.perf_counter()
    enc=Embedder()
    synchronize(enc.device)
    log={'model':MODEL,'rev':REV,'device':torch.cuda.get_device_name() if enc.gpu else enc.device,
        'transformers':transformers.__version__,'load_seconds':time.perf_counter()-start,'torch':str(torch.__version__),
        'dtype':str(enc.net.dtype),'batch_size':16,'seeds':SEEDS}
    if fit:
        from model import cases,corpus
        excl={clean(c[-1]) for c in cases()}
        data=[d for d in corpus() if d[0] not in excl]
        digest=hashlib.sha256(repr(data).encode()).hexdigest()
        assert digest==json.loads((HERE/'weights/model.json').read_text(encoding='utf8'))['sha256']
        log['sha256']=digest
        log['head_parameters']=8*(enc.net.config.hidden_size+1)
        tr,log['features']=enc.batches([q for q,y in data])
        y=torch.tensor([y for q,y in data])
        start=time.perf_counter()
        for a in modes:torch.save(train(tr[a],y),HERE/'weights'/(a+'.pt'))
        log['training_seconds']=time.perf_counter()-start
    if len(items)>=16:enc.embed([q for i,q in items[:16]])
    features,log['inference']=enc.batches([q for i,q in items])
    start=time.perf_counter()
    results={a:infer(features[a],torch.load(HERE/'weights'/(a+'.pt'),map_location='cpu',weights_only=True)) for a in modes}
    log['read_and_predict_seconds']=time.perf_counter()-start
    return results,log
if __name__=='__main__':
    from qwen import decisions
    from model import cases
    items=[(i,q) for i,_,_,_,q in cases()]
    scores,log=classify(items,MODES,'--train' in sys.argv)
    with (HERE/'probe-scores.csv').open('w',encoding='utf8',newline='') as f:
        csv.writer(f).writerows(decisions(items,scores))
    (HERE/('probe-train.json' if '--train' in sys.argv else 'probe-run.json')).write_text(json.dumps(log,ensure_ascii=False,indent=2),encoding='utf8')
    print(log)
