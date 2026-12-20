"""Local character models. Run from support/. No network or external model needed."""
from pathlib import Path
from collections import Counter
import csv, math, random, re, sys, time, json, hashlib
import torch
from film_device import select_device
from torch import nn
import torch.nn.functional as F

HOME=Path(__file__).resolve().parent
LABELS='list count first last year genre country reject'.split()
SEEDS=(17,41,73)
ARCH=('mean','set','pos')
D=48
LEN=48
EPOCHS=12
torch.set_num_threads(4)
def clean(s):
    return re.sub('[，、。！？?,！\\s：:；;]','',re.sub('[0-9]+','0',s.strip()))
def corpus():
    patterns=[
      '哪些是X电影|请列出X影片|我想看X片的名单|X有哪些电影|X电影都有哪几部|找找X影片的片名|X作品有哪些|给一份X片名清单|X电影叫什么名字|有没有X电影请列出来|列一下X作品|X电影都有什么',
      'X电影有多少部|统计X影片的总数|X影片一共几部|X有多少作品|X电影数量是多少|算算X电影有几部|数一数X片子|总计有多少X电影|X一共拍了多少部|请问X电影合计多少部|X作品的部数|X影片数目',
      '最早的X电影|X影片中最早一部|X最先上映的电影|X电影里哪部最早上映|第一部X影片是什么|X年代最早的是哪部|X最早上映的片子|X的电影中最先拍的是哪部|最早能追溯到哪部X影片|X上映时间最早的电影|X年份最小的作品|X最早有哪些片',
      '最新的X电影|X影片中最新一部|X最后上映的电影|X电影里哪部最晚上映|最近的X影片是什么|X年代最晚的是哪部|X最新上映的片子|X的电影中最后拍的是哪部|最近上映了什么X影片|X上映时间最晚的电影|X年份最大的作品|X最新有哪些片',
      '按年份统计X电影数量|X电影每年各有多少部|X电影按年汇总数量|逐年统计X片子|X影片的年份分布是怎样的|X电影每个年份有几部|X哪几年影片最多取前3名|每年拍了多少X电影|X影片分年份计数|X影片按上映年份分组统计|X电影各年度的部数|X每年的电影分别多少部',
      '按类型统计X电影数量|X电影每种类型各有多少部|X电影按题材汇总数量|分类统计X片子|X影片的类型分布是怎样的|X电影每个类型有几部|X哪几类影片最多取前3名|各类型拍了多少X电影|X影片分类型计数|X影片按类型分组统计|X电影各类的部数|X每种题材的电影分别多少部',
      '按国家统计X电影数量|X电影各国各有多少部|X电影按国别汇总数量|分国家统计X片子|X影片的国家分布是怎样的|X电影每个出品国有几部|X哪些国家影片最多取前3名|每个国家拍了多少X电影|X影片分国别计数|X影片按出品地分组统计|X电影各国的部数|X每个国家的电影分别多少部',
      'X电影好不好看|X票房最高的影片|X电影平均分多少|推荐一部X影片|X作品讲了什么故事|X电影的时长是多少|X影片的豆瓣评分|去哪里看X影片|X电影中最值得看的|我喜欢X作品|X电影谁演的|X电影的票价是多少'
    ]
    def expansion(i):
        date=['','2008年','2001年到2012年','2015年以前','2011年以后']
        loc=['','中国','美国','日本','韩国','法国','英国'] if i!=6 else ['']
        types=['','动画','剧情','喜剧','科幻','犯罪','动作','爱情'] if i!=5 else ['']
        crew=['','','','成龙演的','冯小刚导演的','葛优参演的','张艺谋执导的']
        return sorted({a+b+c+d for a in date for b in loc for c in crew for d in types if a+b+c+d})
    rnd=random.Random(20261218)
    rows={}
    for i,pat in enumerate(patterns):
        vals=expansion(i)
        for form in pat.split('|'):
            for item in rnd.sample(vals,36):
                q=clean(form.replace('X',item))
                if q in rows and rows[q]!=i: raise ValueError(q)
                rows[q]=i
    return sorted(rows.items())
def cases():
    return [(no,*line.split('|')) for no,line in enumerate(
        (s for s in (HOME/'cases.txt').read_text(encoding='utf8').splitlines() if s and not s.startswith('#')),1)]
def encode(qs,vocab,device):
    def tokens(q):
        seq=[1]+[vocab.get(ch,2) for ch in clean(q)[:LEN-1]]
        return seq+[0]*(LEN-len(seq))
    return torch.tensor([tokens(q) for q in qs],device=device)
class Block(nn.Module):
    def __init__(self):
        super().__init__()
        self.norm=nn.LayerNorm(D)
        self.qkv=nn.Linear(D,D*3)
        self.out=nn.Linear(D,D)
        self.ff=nn.Sequential(nn.LayerNorm(D),nn.Linear(D,D*2),nn.GELU(),nn.Linear(D*2,D))
    def forward(self,x,mask):
        b,n,d=x.shape
        q,k,v=self.qkv(self.norm(x)).reshape(b,n,3,4,d//4).permute(2,0,3,1,4)
        w=(q @ k.transpose(-2,-1)/math.sqrt(d//4)).masked_fill(mask[:,None,None,:],-1e8).softmax(dim=-1)
        x=x+self.out((w@v).transpose(1,2).reshape(b,n,d))
        return x+self.ff(x)
class Net(nn.Module):
    def __init__(self,vsize,arch):
        super().__init__()
        self.arch=arch
        self.emb=nn.Embedding(vsize,D,padding_idx=0)
        pos=torch.arange(LEN)[:,None]/10000**(torch.arange(0,D,2)/D)
        self.register_buffer('pos',torch.stack((pos.sin(),pos.cos()),dim=2).flatten(1),persistent=False)
        if arch!='mean':
            self.a=Block()
            self.b=Block()
        self.head=nn.Sequential(nn.LayerNorm(D),nn.Linear(D,8))
    def forward(self,t):
        x=self.emb(t)
        if self.arch=='mean':
            return self.head(x.sum(1)/t.ne(0).sum(1,keepdim=True))
        if self.arch=='pos': x=x+self.pos
        pad=t.eq(0)
        return self.head(self.b(self.a(x,pad),pad)[:,0])
def fname(a,s):return HOME/'weights'/f'{a}-{s}.pt'
def train():
    torch.backends.cuda.matmul.allow_tf32=False
    dev=select_device()
    data=corpus()
    overlap={clean(c[-1]) for c in cases()} & {x for x,y in data}
    # Deduplicate by normalized text before any optimization. Never use evaluation labels.
    data=[(x,y) for x,y in data if x not in overlap]
    assert not set(dict(data)) & {clean(c[-1]) for c in cases()}
    vocab={c:j+3 for j,c in enumerate(sorted(set(''.join(x for x,y in data))))}
    batch=encode([x for x,y in data],vocab,dev)
    gold=torch.tensor([y for x,y in data],device=dev)
    (HOME/'weights').mkdir(exist_ok=True)
    log=dict(torch=str(torch.__version__),device=dev,seed=SEEDS,vocab=vocab,size=len(data),
        epochs=EPOCHS,labels=LABELS,sha256=hashlib.sha256(repr(data).encode()).hexdigest(),runs=[])
    print(dev,len(data),Counter(y for x,y in data),len(vocab),flush=True)
    for a in ARCH:
        for seed in SEEDS:
            t=time.monotonic()
            torch.manual_seed(seed)
            m=Net(len(vocab)+3,a).to(dev)
            opt=torch.optim.AdamW(m.parameters(),lr=0.003,weight_decay=.01)
            for epoch in range(EPOCHS):
                m.train()
                for idx in torch.randperm(len(gold),device=dev).split(128):
                    tokens=batch[idx]
                    mask=(tokens>=3)&(torch.rand(tokens.shape,device=dev)<.05)
                    pred=m(tokens.masked_fill(mask,2))
                    loss=F.cross_entropy(pred,gold[idx])
                    opt.zero_grad(set_to_none=True)
                    loss.backward()
                    torch.nn.utils.clip_grad_norm_(m.parameters(),1.)
                    opt.step()
            m.eval()
            with torch.no_grad(): acc=torch.cat([m(z).argmax(-1) for z in batch.split(256)]).eq(gold).float().mean().item()
            torch.save(m.cpu().state_dict(),fname(a,seed))
            stats=dict(arch=a,seed=seed,parameters=sum(p.numel() for p in m.parameters()),train_acc=acc,seconds=time.monotonic()-t)
            print(stats,flush=True)
            log['runs'].append(stats)
    (HOME/'weights/model.json').write_text(json.dumps(log,ensure_ascii=False,indent=2),encoding='utf8')
@torch.inference_mode()
def predict(items,architectures=ARCH,details=True):
    info=json.loads((HOME/'weights/model.json').read_text(encoding='utf8'))
    device=select_device()
    tokens=encode([q for i,q in items],info['vocab'],device)
    probs={}
    for arch in architectures:
        pp=[]
        for seed in SEEDS:
            m=Net(len(info['vocab'])+3,arch)
            m.load_state_dict(torch.load(fname(arch,seed),weights_only=True,map_location='cpu'))
            y=m.to(device).eval()(tokens).softmax(-1).cpu()
            if details:probs[arch+str(seed)]=y
            pp.append(y)
        probs[arch]=torch.stack(pp).mean(0)
    for arch,scores in probs.items():
        for (no,q),s in zip(items,scores):
            val,idx=s.topk(2)
            yield [no,arch,LABELS[idx[0]],float(val[0]),LABELS[idx[1]],float(val[1])]
def export():
    with (HOME/'scores.csv').open('w',newline='',encoding='utf8') as f:
        csv.writer(f).writerows(predict([(i,q) for i,_,_,_,q in cases()]))
if __name__=='__main__':
    if '--train' in sys.argv: train()
    export()
