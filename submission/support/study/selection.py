"""Select parameters using only the three development windows. No SQL or later cohort required."""
import argparse,csv,gzip,json,math
from pathlib import Path
import numpy as np
from calibrate import BASE,CACHE,PLAN,code_hashes,grid,sha,check

def load(path):return json.loads(gzip.decompress(path.read_bytes()))
def score(d):
    users=sorted(map(int,d['flags']))
    v=np.zeros((len(users),len(d['params']),4))
    w=[1/math.log2(i+2) for i in range(10)]
    for row,u in enumerate(users):
        flags=d['flags'][str(u)]
        truth={int(j):r for j,r in d['labels'][str(u)].items()}
        n=sum(r>=4 for r in truth.values())
        check(n==flags['f_pos']>0,'Holdout positives')
        ideal=sum(w[:n])
        slate=d['top'][str(u)]
        check(len(slate)==len(d['params']),'Parameter count')
        for j,top in enumerate(slate):
            check(len(top)==len(set(top))==10,'Invalid recommendations')
            positives=[k for k,i in enumerate(top) if truth.get(i,3)>=4]
            v[row,j]=(sum(w[k] for k in positives)/ideal,bool(positives),sum(truth.get(i,3)<=2 for i in top),len(positives)/n)
    return users,v

def reference(d,v):
    task=d['task']
    if d['start'] not in (2011,2015):return
    ref=json.loads((BASE/'results.json').read_text(encoding='utf8'))
    key=('cold_' if task=='plot' else '')+('validation' if d['start']==2011 else 'test')
    original=ref[key]['groups']['all']['methods']
    pairs=([([10,0,0],'cf_pos'),([10,.5,0],'cf_fixed'),([10,.5,5],'cf')] if task=='cf'
           else [([0,.5],'signed'),([12,.5],'att')])
    for p,m in pairs:
        i=d['params'].index(p)
        check(abs(v[:,i,0].mean()-original[m]['ndcg'])<1e-12 and int(v[:,i,2].sum())==original[m]['neg_count']
              and int(v[:,i,1].sum())==original[m]['hits'],f'Prior implementation mismatch {key} {m}')
def selection(out,task):
    params=grid(task)
    old=tuple(PLAN['baseline_'+task])
    per=[];people=set()
    for start in PLAN['validation_starts']:
        d=load(out/f'{task}-{start}.json.gz')
        check(d['start']==start and d['task']==task and d['hashes']==code_hashes() and list(map(tuple,d['params']))==params,'Input mismatch')
        users,v=score(d)
        check(not people.intersection(users),'Overlapping evaluation windows')
        people.update(users)
        per.append(v)
        reference(d,v)
    folds=np.stack([v[:,:,0].mean(axis=0) for v in per])
    macro=folds.mean(axis=0)
    lows=sum(v[:,:,2].sum(axis=0) for v in per)
    def choose(scores=macro,pred=lambda p:True,low=lows):
        return min((j for j,p in enumerate(params) if pred(p)),key=lambda j:(-scores[j],low[j],params[j]))
    win=choose()
    winner=params[win]
    controls={'legacy':old,'selected':winner}
    if task=='cf':
        a,L,b=winner
        controls.update(cosine=(0,0,0),old_positive=(10,0,0),old_fixed=(10,.5,0),
            selected_positive=(a,0,0),selected_fixed=(a,L,0),selected_unsmoothed=(0,L,b),
            keep_alpha=(10,L,b),keep_limit=(a,.5,b),keep_scale=(a,L,5 if L else 0),
            alpha_only=(a,.5,5),no_alpha=(0,.5,5),
            best_positive=params[choose(pred=lambda p:p[1]==0)],
            best_fixed=params[choose(pred=lambda p:p[2]==0 and p[1]>0)],
            best_dynamic=params[choose(pred=lambda p:p[2]>0)])
    else:
        t,g=winner
        controls.update(mean=(0,.5),unweighted=(0,g),no_negative=(t,0),keep_beta=(12,g),keep_gamma=(t,.5))
    indices=[params.index(p) for p in controls.values()]
    review=[list(params[j]) for j in sorted(set(indices))]
    paths=[]
    for k,start in enumerate(PLAN['validation_starts']):
        other=[j for j in range(len(per)) if j!=k]
        leave=choose(folds[other].mean(axis=0),low=sum(per[j][:,:,2].sum(axis=0) for j in other))
        best=choose(folds[k],low=per[k][:,:,2].sum(axis=0))
        paths.append(dict(start=start,n=len(per[k]),window_best=params[best],score=float(folds[k,best]),
                         leave_one_out=params[leave],on_excluded=float(folds[k,leave]),legacy=float(folds[k,params.index(old)])))
    # Nonparametric stability diagnostic. Resample users within each window, preserving that window's weight.
    rng=np.random.default_rng(PLAN['bootstrap_seed'])
    trials=PLAN['resamples']
    def reselect(v):
        weights=rng.multinomial(len(v),np.full(len(v),1/len(v)),size=trials)
        return (weights/len(v))@v[:,:,0],weights@v[:,:,2]
    draws=list(map(reselect,per))
    values=sum(x for x,_ in draws)/len(per)
    penalties=sum(x for _,x in draws)
    ix=np.where(values==values.max(axis=1,keepdims=True),penalties,np.inf).argmin(axis=1)
    counts=np.bincount(ix,minlength=len(params))
    with (out/(task+'-grid.csv')).open('w',encoding='utf8',newline='') as f:
        writer=csv.writer(f)
        writer.writerow((['alpha','L','b'] if task=='cf' else ['beta','gamma'])+['v'+str(x) for x in PLAN['validation_starts']]+['macro_ndcg','known_low','bootstrap_wins'])
        for j,p in enumerate(params):
            writer.writerow([*p,*map(float,folds[:,j]),float(macro[j]),int(lows[j]),int(counts[j])])
    return dict(winner=winner,legacy=old,windows=paths,total_users=len(people),grid_size=len(params),slates=len(people)*len(params),
                labels=controls,review_params=review,
                scores={name:dict(by_window=folds[:,j].tolist(),macro=float(macro[j]),low=int(lows[j]))
                        for name,j in zip(controls,indices)},
                bootstrap_wins=int(counts[win]),marginal_wins=[{str(x):int(sum(counts[j] for j,p in enumerate(params) if p[c]==x))
                   for x in sorted(set(p[c] for p in params))} for c in range(len(winner))])
def lock(out):
    doc=dict(hashes=code_hashes(),selector=sha(BASE/'selection.py'),windows={})
    for t in ('cf','plot'):
        for y in PLAN['validation_starts']:
            f=out/f'{t}-{y}.json.gz'
            doc['windows'][f.name]=sha(f)
        doc[t]=selection(out,t)
        a=doc[t]
        print(t,'winner',a['winner'],'macro',a['scores']['selected']['macro'],'baseline',a['scores']['legacy']['macro'],'wins',a['bootstrap_wins'])
    return doc
if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',type=Path,default=CACHE)
    a=parser.parse_args()
    result=lock(a.out)
    (a.out/'locked.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf8')
