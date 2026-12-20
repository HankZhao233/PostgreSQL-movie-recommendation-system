"""Run SQL grid search on three earlier time windows, or replay frozen controls later."""
import argparse, csv, gzip, hashlib, json, math, re, secrets, tempfile, time
from pathlib import Path
from evaluate import BASE,check,load_inputs,split,cold_split,writecsv,execute,csvrows

PLAN=json.loads((BASE/'plan.json').read_text(encoding='utf8'))
CACHE=BASE/'calibration'
SQL=BASE/'calibrate.sql'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def code_hashes():
    return {s:sha(BASE/s) for s in ['plan.json','calibrate.sql','calibrate.py','evaluate.py','ml-latest-small.zip']}
def grid(task):
    if task=='cf':
        return [(a,w,b) for a in PLAN['alpha'] for w in PLAN['L'] for b in PLAN['b'] if w or b==0]
    return [(t,g) for t in PLAN['beta'] for g in PLAN['gamma']]
def query(td,task,grid,universe,targets,train,hist,vec):
    data=td/'pg'
    secret=td/'pw'
    secret.write_text(secrets.token_urlsafe(24)+'\n',encoding='ascii')
    execute(['initdb','--no-sync','-D',str(data),'-U','model_lab','-E','UTF8','--locale=C',
             '-A','scram-sha-256','--pwfile='+str(secret)])
    secret.unlink()
    writecsv(td/'catalog.csv',((m,vec[m],m in targets) for m in sorted(universe)))
    writecsv(td/'params.csv',((i,*p) if task=='cf' else (i,*p,0) for i,p in enumerate(grid)))
    for name,rows in [('train',train),('hist',hist)]:
        writecsv(td/(name+'.csv'),sorted(rows))
    common,cf,pv,fc,fp,rk,end=re.split(r'^-- @[A-Z_]+ *$',SQL.read_text(encoding='utf8'),flags=re.M)
    sql=[common,cf if task=='cf' else pv]
    coeff='coalesce(p.w*u.m/nullif(u.m+p.b,0),0)' if task=='cf' else 'p.w'
    for t in sorted({p[0] for p in grid}):
        sql.append(((fc if task=='cf' else fp)+rk).replace('@t@',str(t)).replace('@weight@',coeff))
    sql.append(end)
    body='\n'.join(sql)
    for k in ('catalog','train','hist','params','out','counts'):
        body=body.replace('@'+k+'@',(td/(k+'.csv')).as_posix().replace("'","''"))
    check('@' not in body,'Unexpanded SQL placeholder')
    body='\n'.join(l for l in body.splitlines() if not l.lstrip().startswith('--'))
    body=''.join(' '.join(stmt.split())+';\n' for stmt in body.split(';') if stmt.strip())
    execute(['postgres','--single','-D',str(data),'-c','listen_addresses=','-c','exit_on_error=on','postgres'],body)

def run(out,task,start,params,inputs,review):
    counts,log,first,meta,vec=inputs
    end=start+PLAN['window']
    if task=='cf':
        info,universe,train,hist,future,flags=split(log,first,meta,start,end)
        targets=universe
    else:
        info,warm,targets,train,hist,future,flags=cold_split(log,first,meta,start-4,start,end)
        universe=warm|targets
    check(not {u for u,_,_ in train}.intersection(flags),'Training/test users overlap')
    seen={u:set() for u in flags}
    for u,m,r in hist:seen[u].add(m)
    users=sorted(flags)
    print('Ranking in PostgreSQL',task,start,'grid',len(params),'users',len(users),flush=True)
    started=time.perf_counter()
    with tempfile.TemporaryDirectory(prefix='filmdb_grid_') as d:
        td=Path(d)
        query(td,task,params,universe,targets,train,hist,vec)
        sizes={int(x['uid']):int(x['n']) for x in csvrows(td/'counts.csv')}
        check(sizes=={u:len(targets-seen[u]) for u in users},'Unequal candidate sets')
        # Store the exact ranked IDs for every configuration. Review also retains score components.
        slates={u:[[] for _ in params] for u in users}
        components={u:[[] for _ in params] for u in users} if review else None
        prior=None
        for x in csvrows(td/'out.csv'):
            u,p,k,i=map(int,(x['uid'],x['pid'],x['ord'],x['mid']))
            a=slates[u][p]
            check(k==len(a)+1 and i not in a and i in targets and i not in seen[u],'Invalid slate')
            a.append(i)
            score,pos,neg,w=[float(x[v]) for v in ('score','plus','minus','lambda')]
            check(math.isfinite(score) and abs(score-pos+w*neg)<1e-11,'Bad score components')
            if k>1:check(score<=prior+1.00001e-9,'Invalid sort order')
            prior=score
            if review:components[u][p].append([score,pos,neg,w,int(x['likes'])])
        check(all(len(v)==10 for vs in slates.values() for v in vs),'Missing rank')
    # No suffix judgments were exported to SQL. Attach them here, after the rankings are frozen.
    labels={u:{} for u in users}
    for u,m,r in future:
        check(m in targets and m not in seen[u] and m not in labels[u],'Invalid hold-out')
        labels[u][m]=r
    for u in users:
        check(sum(v>=4 for v in labels[u].values())==flags[u]['f_pos']>0,'Missing positives')
    data=dict(task=task,start=start,info=info,params=params,flags=flags,unseen=sizes,
              labels=labels,top=slates,components=components,hashes=code_hashes())
    name=out/f'{task}-{start}.json.gz'
    name.write_bytes(gzip.compress(json.dumps(data,separators=(',',':')).encode(),compresslevel=6,mtime=0))
    print('Saved',name.name,'slates',len(users)*len(params),'seconds',round(time.perf_counter()-started,2),flush=True)
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('stage',choices=['search','review'])
    p.add_argument('--out',type=Path,default=CACHE)
    p.add_argument('--a4',type=Path,default=Path.home()/'Desktop/DB assignment')
    p.add_argument('--tasks',nargs='+',choices=['cf','plot'],default=['cf','plot'])
    a=p.parse_args()
    a.out.mkdir(parents=True,exist_ok=True)
    review=a.stage=='review'
    if review:
        frozen=json.loads((a.out/'locked.json').read_text(encoding='utf8'))
        check(frozen['hashes']==code_hashes(),'Inputs changed after selection')
        check(all(sha(a.out/f)==v for f,v in frozen['windows'].items()),'Development records changed')
    inputs=load_inputs(a.a4,BASE/'ml-latest-small.zip')
    for task in a.tasks:
        params=grid(task) if not review else frozen[task]['review_params']
        for start in ([PLAN['review_start']] if review else PLAN['validation_starts']):
            run(a.out,task,start,params,inputs,review)
if __name__=='__main__':main()
