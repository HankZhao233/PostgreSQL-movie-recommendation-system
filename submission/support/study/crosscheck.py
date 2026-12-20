"""Verify SQL top-10 IDs with a dense binary user-item matrix. No database calls."""
import argparse,json
from pathlib import Path
import numpy as np
from calibrate import PLAN,CACHE,BASE,check
from selection import load
from evaluate import load_inputs,split

def run(output,inputs):
    _,log,first,meta,_=inputs
    proof=[]
    for start in PLAN['validation_starts']+[PLAN['review_start']]:
        d=load(output/f'cf-{start}.json.gz')
        info,universe,train,hist,future,flags=split(log,first,meta,start,start+4)
        uids=sorted(flags);users={u:i for i,u in enumerate(uids)}
        others={u:i for i,u in enumerate(sorted({u for u,m,r in train}))}
        ids=sorted(universe);column={m:i for i,m in enumerate(ids)}
        X=np.zeros((len(others),len(ids)))
        for u,m,r in train:X[others[u],column[m]]=r>=4
        n=X.sum(axis=0)
        # Break tied scores by descending likes, then ascending FilmDB ID.
        order=np.lexsort((ids,-n))
        movies=np.array(ids)[order]
        pos=np.zeros((len(uids),len(ids)));neg=np.zeros_like(pos);seen=np.zeros_like(pos,dtype=bool)
        for u,i,r in hist:
            a,b=users[u],column[i]
            seen[a,b]=True
            pos[a,b]=r>=4
            neg[a,b]=r<=2
        m=neg.sum(axis=1,keepdims=True)
        pos/=pos.sum(axis=1,keepdims=True)
        neg/=np.maximum(1,m)
        common=X.T@X
        truth=np.array([d['top'][str(u)] for u in uids])
        prior=None
        slates=0
        max_error=0.
        for k,(alpha,L,b) in enumerate(d['params']):
            if prior!=alpha:
                z=np.sqrt(n+alpha)
                inverse=np.divide(1.,z,out=np.zeros_like(z),where=z>0)
                R=common*inverse[:,None]*inverse[None,:]
                positive=pos@R
                negative=neg@R
                prior=alpha
            w=L*m/np.maximum(m+b,1)
            score=positive-w*negative
            score[seen]=-np.inf
            top=np.argsort(-np.round(score[:,order],9),kind='stable',axis=1)[:,:10]
            actual=movies[top]
            bad=np.argwhere(actual!=truth[:,k])
            if len(bad):
                r,j=bad[0]
                raise ValueError(f"Mismatch {start} user {uids[r]} {d['params'][k]} rank {j+1}: matrix {actual[r,j]} SQL {truth[r,k,j]}")
            if d['components'] is not None:
                final=np.take_along_axis(score,order[top],axis=1)
                expected=np.array([[s[0] for s in d['components'][str(u)][k]] for u in uids])
                max_error=max(max_error,float(np.abs(expected-final).max()))
                check(max_error<1e-12,'Score disagreement')
            slates+=len(uids)
        entry=dict(start=start,users=len(uids),parameter_sets=len(d['params']),matched_slates=slates,
                   matched_positions=10*slates,review_max_score_error=max_error if d['components'] is not None else None)
        proof.append(entry)
        print(entry,flush=True)
    result=dict(windows=proof,matched_positions=sum(e['matched_positions'] for e in proof))
    (output/'matrix-check.json').write_text(json.dumps(result,indent=2),encoding='utf8')

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out',type=Path,default=CACHE)
    p.add_argument('--a4',type=Path,default=Path.home()/'Desktop/DB assignment')
    args=p.parse_args()
    run(args.out,load_inputs(args.a4,BASE/'ml-latest-small.zip'))
