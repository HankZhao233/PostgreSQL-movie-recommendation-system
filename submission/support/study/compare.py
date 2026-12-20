"""Paired deltas, low-rating counts and stability from the locked comparisons."""
import argparse, json, shutil, tempfile
from pathlib import Path
import numpy as np
from calibrate import BASE,CACHE,PLAN,check,sha,code_hashes
from selection import load,score,reference,lock

def compare(out,task,chosen):
    start=PLAN['review_start']
    d=load(out/f'{task}-{start}.json.gz')
    check(d['params']==chosen['review_params'] and d['start']==start and d['hashes']==code_hashes(),'Unexpected review run')
    users,v=score(d)
    for y in PLAN['validation_starts']:
        check(not set(load(out/f'{task}-{y}.json.gz')['flags']).intersection(d['flags']),'Earlier users in later evaluation')
    reference(d,v)
    idx={key:d['params'].index(a) for key,a in chosen['labels'].items()}
    def group(test):return [j for j,u in enumerate(users) if test(d['flags'][str(u)])]
    groups={'all':list(range(len(users))),'m0':group(lambda f:f['n_neg']==0),'m1_2':group(lambda f:0<f['n_neg']<=2),
            'm3_9':group(lambda f:3<=f['n_neg']<10),'m10':group(lambda f:f['n_neg']>=10),
            'with_negative':group(lambda f:f['n_neg']>0),'cross_day':group(lambda f:not f['same_day'])}
    # Verify each stored score and that the negative weight disappears as designed.
    for u in users:
        k=str(u);m=d['flags'][k]['n_neg']
        for j,p in enumerate(d['params']):
            _,w,*b=p
            expected=w if task=='plot' else (w*m/(m+b[0]) if m else 0)
            previous=None
            for i,(s,pos,neg,l,n) in zip(d['top'][k][j],d['components'][k][j]):
                check(abs(l-expected)<1e-12 and abs(s-pos+l*neg)<1e-12,'Wrong coefficient')
                if not m:check(neg==0,'Empty negative mean')
                if previous is not None:check(s<=previous+1.0001e-9,'Rank order violation')
                previous=s
        if m==0:
            bucket={}
            for p,top in zip(d['params'],d['top'][k]):
                check(bucket.setdefault(p[0],top)==top,'Negative coefficient affects users without negatives')
    pairs=[('selected','legacy')]
    if task=='cf':
        pairs += [('legacy','cosine'),('old_positive','cosine'),('legacy','old_positive'),('legacy','old_fixed'),
                  ('legacy','no_alpha'),('selected','selected_positive'),('selected','selected_fixed'),
                  ('selected','selected_unsmoothed'),('selected','keep_alpha'),('selected','keep_limit'),
                  ('selected','keep_scale'),('selected','best_fixed'),('best_dynamic','best_fixed'),
                  ('alpha_only','legacy'),('best_positive','cosine')]
    else:pairs += [('selected','mean'),('legacy','mean'),('selected','unweighted'),('selected','no_negative'),('selected','keep_beta')]
    result={}
    for name,rows in groups.items():
        if not rows:continue
        w=v[rows]
        sample=np.random.default_rng(PLAN['bootstrap_seed']).integers(0,len(rows),size=(PLAN['resamples'],len(rows)))
        data=dict(n=len(rows),methods={},diff={})
        for key,i in idx.items():
            data['methods'][key]=dict(ndcg=float(w[:,i,0].mean()),hits=int(w[:,i,1].sum()),low=int(w[:,i,2].sum()),
                                      recall=float(w[:,i,3].mean()),coverage=len({m for j in rows for m in d['top'][str(users[j])][i]}))
        for a,b in pairs:
            diff=w[:,idx[a],0]-w[:,idx[b],0]
            left,right=np.percentile(diff[sample].mean(axis=1),[2.5,97.5])
            data['diff'][a+'-'+b]=dict(delta=float(diff.mean()),ci=[float(left),float(right)],
                    wtl=[int((diff>1e-10).sum()),int((abs(diff)<=1e-10).sum()),int((diff< -1e-10).sum())],
                    changed_lists=sum(d['top'][str(users[j])][idx[a]]!=d['top'][str(users[j])][idx[b]] for j in rows))
        result[name]=data
    all_users=result['all']
    accept=(all_users['diff']['selected-legacy']['ci'][0]>0 and all_users['methods']['selected']['low']<=all_users['methods']['legacy']['low'])
    result.update(review_slates=len(d['params'])*len(users),adopt=accept,default=chosen['winner'] if accept else chosen['legacy'])
    return result
def report(out):
    ref=json.loads((out/'locked.json').read_text(encoding='utf8'))
    check(json.loads(json.dumps(lock(out)))==ref,'Cannot reproduce locked parameters')
    data={task:compare(out,task,ref[task]) for task in ('cf','plot')}
    data['hashes']={k.name:sha(k) for k in sorted(out.glob('*.json.gz'))}
    data['locked_sha256']=sha(out/'locked.json')
    return data
if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',type=Path,default=CACHE)
    parser.add_argument('--check',action='store_true',help='Compare to saved results without changing JSON')
    a=parser.parse_args()
    if a.check:
        # selection.lock also writes grid tables. Regenerate them off to the side for a read-only check.
        with tempfile.TemporaryDirectory(prefix='filmdb_verify_') as td:
            scratch=Path(td)
            for f in [a.out/'locked.json',*a.out.glob('*.json.gz')]:
                shutil.copyfile(f,scratch/f.name)
            data=report(scratch)
            for task in ('cf','plot'):
                name=task+'-grid.csv'
                check((a.out/name).read_text(encoding='utf8')==(scratch/name).read_text(encoding='utf8'),'Stored grid differs: '+name)
    else:data=report(a.out)
    for task in ('cf','plot'):
        r=data[task]
        print(task,r['all']['methods']['selected'],r['all']['diff']['selected-legacy'],'adopt',r['adopt'])
    path=a.out/'comparison.json'
    if a.check:check(json.loads(path.read_text(encoding='utf8'))==data,'Saved comparison differs')
    else:path.write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding='utf8')
