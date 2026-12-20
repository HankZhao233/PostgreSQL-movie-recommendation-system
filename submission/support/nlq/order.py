"""Secondary paired diagnostic. Does not replace deployed weights or change selection."""
import itertools, json, csv, random
import torch
from film_device import select_device
import torch.nn.functional as F
from model import HOME, LABELS, SEEDS, Net, clean, cases, corpus, fname, encode
from reference import slots, answer, dump

names={'year':'年份','genre':'类型','country':'国家'}
def pairs(prefixes,forms):
    for stem,form,(a,b) in itertools.product(prefixes,forms,itertools.combinations(names,2)):
        u,v=[form.format(stem,names[i],names[j]) for i,j in ((a,b),(b,a))]
        assert sorted(clean(u))==sorted(clean(v))
        yield ((u,a),(v,b))

def experiment():
    torch.backends.cuda.matmul.allow_tf32=False
    device=select_device()
    vocab=json.loads((HOME/'weights/model.json').read_text(encoding='utf8'))['vocab']
    topics=['动作','科幻','喜剧','剧情','犯罪','爱情','动画','恐怖','冒险','纪录','战争','奇幻']
    paired=[(clean(q),LABELS.index(y)) for p in pairs(topics,
        ['按{1}统计{0}电影数量，不按{2}','不按{2}，按{1}统计{0}电影数量',
         '{0}电影按{1}汇总数量，不按{2}','{0}电影不按{2}，按{1}汇总数量']) for q,y in p]
    assert len(set(paired))==288
    actors={'葛优出演的':'a葛优','冯小刚导演的':'d冯小刚','成龙出演的':'a成龙','刘德华出演的':'a刘德华'}
    held=list(pairs(actors,['{0}电影请按{1}统计数量，不按{2}','{0}电影不按{2}，请按{1}统计数量']))
    test=[(q,y,slots(next(v for k,v in actors.items() if q.startswith(k)))) for p in held for q,y in p]
    assert len(set(q for q,_,_ in test))==48
    for i in range(0,len(test),2):
        assert answer(test[i][1],test[i][2])!=answer(test[i+1][1],test[i+1][2])
    main=[(q,y) for i,s,y,x,q in cases() if s=='test' and y!='reject']
    removed={clean(c[-1]) for c in cases()}
    base=[v for v in corpus() if v[0] not in removed]
    assert not {clean(q) for q,_,_ in test}&{q for q,y in base+paired}
    def batch(data):
        return encode([x for x,y in data],vocab,device),torch.tensor([y for x,y in data],device=device)
    orig,extra=batch(base),batch(paired)
    inputs=encode([q for q,_,_ in test]+[q for q,y in main],vocab,device)
    with (HOME/'order-scores.csv').open('w',encoding='utf8',newline='') as f:
        writer=csv.writer(f)
        for arch,condition in itertools.product(['set','pos'],['frozen','control','paired']):
            pp=[]
            for seed in SEEDS:
                torch.manual_seed(seed)
                net=Net(len(vocab)+3,arch).to(device)
                net.load_state_dict(torch.load(fname(arch,seed),weights_only=True,map_location=device))
                if condition!='frozen':
                    opt=torch.optim.AdamW(net.parameters(),lr=.0006,weight_decay=.01)
                    rnd=random.Random(seed)
                    other=extra if condition=='paired' else orig
                    for step in range(80):
                        i,j=(rnd.choices(range(len(t[1])),k=64) for t in (orig,other))
                        x,y=(torch.cat([a[i],b[j]]) for a,b in zip(orig,other))
                        opt.zero_grad(set_to_none=True)
                        F.cross_entropy(net(x),y).backward()
                        torch.nn.utils.clip_grad_norm_(net.parameters(),1.)
                        opt.step()
                with torch.no_grad():pp.append(net.eval()(inputs).softmax(-1).cpu())
            probs=torch.stack(pp).mean(0)
            retained=sum(LABELS[s.argmax()]==y for s,(_,y) in zip(probs[len(test):],main))
            for i,(q,y,x) in enumerate(test):
                s=probs[i]
                writer.writerow([arch,condition,i+1,q,y,dump(x),dump(answer(y,x)),LABELS[s.argmax()],
                    float(s.max()),float((s-probs[i^1]).abs().max()),retained])
            print(arch,condition,'original intent hits',retained,flush=True)
if __name__=='__main__':experiment()
