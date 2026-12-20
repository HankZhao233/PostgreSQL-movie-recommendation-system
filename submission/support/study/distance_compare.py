"""Reconstruct the two paired contrasts and the weight/value ablation from stored top-10 IDs."""
import argparse,csv,json
from pathlib import Path
import numpy as np
from distance_plot import METHODS,OUT,PLAN,REVIEW,STARTS,check,load,read,save,select,sha

def compare(out):
    lock=json.loads((out/'locked.json').read_text(encoding='utf8'))
    check(select(out)==lock,'Early data or locked controls changed')
    with (out/'validation.csv').open(encoding='utf8',newline='') as source:
        table=list(csv.DictReader(source))
    check(len(table)==len(lock['grid'])==103,'Validation size')
    for row,entry in zip(table,lock['grid']):
        check([row['signal'],float(row['beta']),float(row['gamma'])]==entry['params']
              and [float(row[str(y)]) for y in STARTS]==entry['windows']
              and float(row['macro'])==entry['mean'] and int(row['low'])==entry['low'],'Grid row mismatch')
    d,users,vals=read(out,REVIEW,lock['review_params'])
    for y in STARTS:
        check(not set(d['flags']).intersection(load(out/f'slates-{y}.json.gz')['flags']),'Overlapping cohorts')
    params=d['params']
    tests={m:[m,*PLAN['baseline_plot']] for m in METHODS['fixed']}
    tests.update({f'best_{t}':p for t,p in lock['winners'].items()})
    ix={m:params.index(p) for m,p in tests.items()}
    slate=np.array([d['top'][str(u)] for u in users])
    comp=np.array([d['components'][str(u)] for u in users])
    check(slate.shape==(len(users),len(params),10),'Bad dimensions')
    check(np.isfinite(comp).all(),'Non-finite component')
    for j,(_,beta,gamma) in enumerate(params):
        s,pos,neg=comp[:,j].transpose(2,0,1)
        check(float(np.abs(s-pos+gamma*neg).max())<1e-11,'Mismatched score')
        check(np.all(np.diff(s,axis=1)<1.01e-9),'Bad rank order')
    def method(name):
        i=ix[name]
        v=vals[:,i]
        row=next(r for r in lock['grid'] if r['params']==params[i])
        return dict(params=params[i],validation=row['mean'],ndcg=float(v[:,0].mean()),hits=int(v[:,1].sum()),
                    low=int(v[:,2].sum()),recall=float(v[:,3].mean()),coverage=len(set(slate[:,i].flat)))
    draws=np.random.default_rng(PLAN['bootstrap_seed']).integers(len(users),size=(PLAN['resamples'],len(users)))
    def contrast(tag,ref):
        i,j=ix[tag],ix[ref]
        x,y=slate[:,i],slate[:,j]
        deltas=vals[:,i,0]-vals[:,j,0]
        left,right=np.percentile(deltas[draws].mean(axis=1),[2.5,97.5])
        return dict(delta=float(deltas.mean()),ci=[float(left),float(right)],
            wins=int(sum(deltas>1e-10)),ties=int(sum(abs(deltas)<=1e-10)),losses=int(sum(deltas< -1e-10)),
            changed_first=int((x[:,0]!=y[:,0]).sum()),changed_order=int(np.any(x!=y,axis=1).sum()),
            changed_set=int(np.any(np.sort(x,axis=1)!=np.sort(y,axis=1),axis=1).sum()),
            mean_common=float(np.mean([len(set(a)&set(b)) for a,b in zip(x,y)])))
    diffs={t+'-CC':contrast(t,'CC') for t in ('QQ','EE','EC','CE')}
    diffs['best_EE-best_CC']=contrast('best_EE','best_CC')
    control_gaps=[]
    for u in range(len(users)):
        by_item=[dict(zip(slate[u,j],comp[u,j,:,0])) for j in (ix['CC'],ix['QQ'])]
        a,b=by_item
        control_gaps.extend(abs(a[k]-b[k]) for k in set(a)&set(b))
    return dict(n=len(users),movies=d['info']['movies'],n_validation=lock['n'],max_reconstructed_score_gap=float(max(control_gaps)),
                validation_slates=len(table)*lock['n'],review_slates=len(params)*len(users),
                methods={k:method(k) for k in ix},paired=diffs,
                hashes={name:sha(out/name) for name in ['locked.json',f'slates-{REVIEW}.json.gz']})

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',type=Path,default=OUT)
    parser.add_argument('--check',action='store_true')
    args=parser.parse_args()
    result=compare(args.out)
    path=args.out/'comparison.json'
    if args.check:
        check(json.loads(path.read_text(encoding='utf8'))==result,'Comparison differs')
    else:save(path,result)
    for k,v in result['methods'].items():print(k,v)
    for k,v in result['paired'].items():print(k,v)
    print('Paired comparison passed')
if __name__=='__main__':main()
