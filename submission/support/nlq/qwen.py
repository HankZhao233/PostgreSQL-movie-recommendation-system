"""Closed-set Qwen3 classifier. All inference runs offline and only logits for A-H are used."""
from pathlib import Path
import os,csv,time,sys,json
os.environ['HF_HUB_OFFLINE']='1'
os.environ['TRANSFORMERS_OFFLINE']='1'
import torch,transformers
from film_device import select_device, synchronize
from transformers import AutoTokenizer,AutoModelForCausalLM
from fetch_qwen import BASE,MODEL,REV
from model import LABELS

HERE=Path(__file__).resolve().parent
OPS=['列出片名、作品或清单','求电影总数','求最早上映的电影','求最新或最晚上映的电影',
     '按年份分组统计数量或排名','按类型分组统计数量或排名','按国家分组统计数量或排名',
     '无法回答或不属于这些电影检索操作']
EXAMPLES=['请列出美国动画影片','法国喜剧电影有多少部','最早的日本电影','最新的英国电影',
          '韩国电影每年各有多少部','美国电影每种类型各有多少部','剧情电影各国各有多少部','动作电影平均分多少']
MODES=['qzero','qfew','qvote']
def question(q,k):
    def letter(j):return chr(65+(j+k)%8)
    text='判断电影数据库问句要做的操作。只能回答一个大写英文字母，不解释。\n'
    text+='\n'.join(chr(65+i)+' '+OPS[(i-max(k,0))%8] for i in range(8))
    if k>=0:
        text+='\n示例\n'+'\n'.join(q0+' → '+letter(i) for i,q0 in enumerate(EXAMPLES))
    return text+'\n问句：'+q+'\n答案：'
@torch.inference_mode()
def classify(items,modes=MODES):
    device=select_device()
    gpu=device=='cuda'
    path=Path(os.environ.get('FILMDB_QWEN',str(BASE)))
    if not (path/'model.safetensors').exists():raise SystemExit('请先运行 python -B nlq/fetch_qwen.py')
    start=time.perf_counter()
    tok=AutoTokenizer.from_pretrained(path,local_files_only=True,trust_remote_code=False,padding_side='left')
    model=AutoModelForCausalLM.from_pretrained(path,local_files_only=True,trust_remote_code=False,
       use_safetensors=True,dtype=torch.bfloat16 if gpu and torch.cuda.is_bf16_supported() else torch.float32).eval().to(device)
    synchronize(device)
    letters=[tok.encode(c,add_special_tokens=False) for c in 'ABCDEFGH']
    assert all(len(x)==1 for x in letters)
    ids=[x[0] for x in letters]
    log={'model':MODEL,'rev':REV,'parameters':sum(x.numel() for x in model.parameters()),
         'device':torch.cuda.get_device_name() if gpu else device,'dtype':str(model.dtype),
         'torch':str(torch.__version__),'transformers':transformers.__version__,
         'load_seconds':time.perf_counter()-start,'n':len(items),'batch_size':16,'letters':ids,'runs':{}}
    def forward(chunk,k):
        seq=[tok.apply_chat_template([{'role':'user','content':question(q,k)}],tokenize=False,
                                      add_generation_prompt=True,enable_thinking=False) for i,q in chunk]
        xx=tok(seq,padding=True,add_special_tokens=False,return_tensors='pt').to(device)
        out=model(**xx,logits_to_keep=1,use_cache=False).logits[:,-1,:].float()
        p=out[:,ids].softmax(-1)
        return p.roll(-max(k,0),-1).cpu(),xx.input_ids.shape[-1]
    forward(items[:min(16,len(items))],0)
    synchronize(device)
    preds={}
    steps=([-1] if 'qzero' in modes else [])+(list(range(8)) if 'qvote' in modes else [0] if 'qfew' in modes else [])
    for k in steps:
        if gpu:torch.cuda.reset_peak_memory_stats()
        begin=time.perf_counter()
        batch=[forward(items[i:i+16],k) for i in range(0,len(items),16)]
        synchronize(device)
        preds[k]=torch.cat([p for p,n in batch])
        log['runs'][str(k)]={'seconds':time.perf_counter()-begin,'max_tokens':max(n for p,n in batch),
                              'peak_mib':torch.cuda.max_memory_allocated()/2**20 if gpu else None}
    result={}
    if 'qzero' in modes:result['qzero']=preds[-1]
    if 'qfew' in modes:result['qfew']=preds[0]
    if 'qvote' in modes:result['qvote']=torch.stack([preds[i] for i in range(8)]).mean(0)
    return result,preds,log
def decisions(items,results):
    for arch,scores in results.items():
        for (no,q),s in zip(items,scores):
            val,idx=s.topk(2)
            yield [no,arch,LABELS[idx[0]],float(val[0]),LABELS[idx[1]],float(val[1])]
if __name__=='__main__':
    from model import cases,clean
    items=[(i,q) for i,_,_,_,q in cases()]
    assert not set(map(clean,EXAMPLES))&{clean(q) for i,q in items}
    scores,rotations,log=classify(items)
    with (HERE/'qwen-scores.csv').open('w',encoding='utf8',newline='') as f:
        csv.writer(f).writerows(decisions(items,scores))
    with (HERE/'qwen-rotations.csv').open('w',encoding='utf8',newline='') as f:
        w=csv.writer(f)
        w.writerow(['id','rotation','op','probability','runner','runner_score'])
        w.writerows(decisions(items,rotations))
    (HERE/'qwen-run.json').write_text(json.dumps(log,ensure_ascii=False,indent=2),encoding='utf8')
    print(log)
