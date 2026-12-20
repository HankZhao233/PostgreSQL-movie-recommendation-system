"""Cosine vs Euclidean scores on identical cold-start splits. No server, no model download."""
import argparse,csv,gzip,json,math,re,secrets,tempfile
from pathlib import Path
import numpy as np
from calibrate import BASE, CACHE, PLAN, SQL, code_hashes, grid, sha
from evaluate import check, cold_split, load_inputs, writecsv, execute, csvrows
from selection import load,score

OUT=BASE/'distance'
SPEC=BASE/'distance_plan.json'
METHODS=json.loads(SPEC.read_text(encoding='utf8'))
BODY=BASE/'distance_plot.sql'
STARTS=PLAN['validation_starts']
REVIEW=PLAN['review_start']

def save(path,value):
    path.write_text(json.dumps(value,ensure_ascii=False,indent=2),encoding='utf8')

def hashes():
    return {**code_hashes(),**{p.name:sha(p) for p in [SPEC,BODY,Path(__file__),BASE/'selection.py']}}

def configs(winners=None):
    fixed=[[t,*PLAN['baseline_plot']] for t in METHODS['fixed']]
    if winners is None:
        return [[t,*p] for t in METHODS['tuning'] for p in grid('plot')]+[p for p in fixed if p[0] not in METHODS['tuning']]
    return fixed+[v for v in winners.values() if v not in fixed]

def run_sql(td,params,universe,targets,train,hist,vec):
    data=td/'pg'
    secret=td/'pw'
    secret.write_text(secrets.token_urlsafe(24)+'\n',encoding='ascii')
    execute(['initdb','--no-sync','-D',str(data),'-U','model_lab','-E','UTF8','--locale=C',
             '-A','scram-sha-256','--pwfile='+str(secret)])
    secret.unlink()
    # Share a SQL pass among all gamma values for the same scoring rule and beta.
    groups=list(dict.fromkeys((tag,beta) for tag,beta,_ in params))
    writecsv(td/'params.csv',((k,groups.index((t,b)),g,0) for k,(t,b,g) in enumerate(params)))
    writecsv(td/'catalog.csv',((m,vec[m],m in targets) for m in sorted(universe)))
    for name,rows in [('train',train),('hist',hist)]:
        writecsv(td/(name+'.csv'),sorted(rows))
    common,_,_,_,_,rank,export=re.split(r'^-- @[A-Z_]+ *$',SQL.read_text(encoding='utf8'),flags=re.M)
    setup,feat=BODY.read_text(encoding='utf8').split('-- @FEATURE')
    blocks=[common,setup]
    for j,(tag,beta) in enumerate(groups):
        check(tag in METHODS['fixed'] and beta in PLAN['beta'],'Unexpected metric')
        blocks.append(feat.replace('@value@','s_'+tag[1].lower()).replace('@weight_signal@','s_'+tag[0].lower())
                      .replace('@beta@',str(beta)))
        blocks.append(rank.replace('@weight@','p.w').replace('@t@',str(j)))
    script='\n'.join([*blocks,export])
    for k in ('catalog','train','hist','params','out','counts'):
        script=script.replace('@'+k+'@',(td/(k+'.csv')).as_posix().replace("'","''"))
    script='\n'.join(l for l in script.splitlines() if not l.lstrip().startswith('--'))
    check('@' not in script,'Unexpanded placeholder')
    script=''.join(' '.join(stmt.split())+';\n' for stmt in script.split(';') if stmt.strip())
    execute(['postgres','--single','-D',str(data),'-c','listen_addresses=','-c','exit_on_error=on','postgres'],script)

def batch(out,inputs,start,params):
    _,log,first,meta,vec=inputs
    info,warm,cold,train,hist,future,flags=cold_split(log,first,meta,start-4,start,start+4)
    users=sorted(flags)
    check(not {u for u,_,_ in train}.intersection(users),'Leaked users')
    check(not cold.intersection(m for u,m,r in train),'Leaked new titles')
    seen={u:set() for u in users}
    for u,m,r in hist:
        check(m in warm or r==3,'Unmasked cold feedback')
        seen[u].add(m)
    print('Running SQL',start,len(users),'users',len(params),'configurations',flush=True)
    with tempfile.TemporaryDirectory(prefix='filmdb_metric_') as folder:
        td=Path(folder)
        run_sql(td,params,warm|cold,cold,train,hist,vec)
        sizes={int(r['uid']):int(r['n']) for r in csvrows(td/'counts.csv')}
        check(sizes=={u:len(cold-seen[u]) for u in users},'Candidate pool')
        top={u:[[] for _ in params] for u in users}
        components={u:[[] for _ in params] for u in users} if start==REVIEW else None
        prior=None
        for row in csvrows(td/'out.csv'):
            u,k,i,r=map(int,[row['uid'],row['pid'],row['mid'],row['ord']])
            a=top[u][k]
            check(i in cold and i not in seen[u] and i not in a and r==len(a)+1,'Bad rank')
            a.append(i)
            s,p,n,g=[float(row[x]) for x in ['score','plus','minus','lambda']]
            check(math.isfinite(s) and abs(s-p+g*n)<1e-12 and g==params[k][2],'Bad score')
            check(int(row['likes'])==0 and (r==1 or s<=prior+1.00001e-9),'Invalid candidate or order')
            if components is not None:components[u][k].append([s,p,n])
            prior=s
        check(all(len(a)==10 for ll in top.values() for a in ll),'Truncated ranking')
    # The suffix is used only for scoring, after the database has been closed.
    labels={u:{} for u in users}
    for u,m,r in future:
        check(m in cold and m not in seen[u],'Label overlap')
        labels[u][m]=r
    path=out/f'slates-{start}.json.gz'
    obj=dict(start=start,params=params,info=info,flags=flags,labels=labels,unseen=sizes,top=top,
             components=components,hashes=hashes())
    path.write_bytes(gzip.compress(json.dumps(obj,separators=(',',':')).encode(),compresslevel=6,mtime=0))
    print('Saved',path.name,flush=True)

def read(out,start,params):
    data=load(out/f'slates-{start}.json.gz')
    check(data['hashes']==hashes() and data['params']==params and data['start']==start,'Inconsistent run')
    baseline=load(CACHE/f'plot-{start}.json.gz')
    for key in ['flags','unseen','labels','info']:
        check(data[key]==baseline[key],f'Different {key} for {start}')
    for j,(tag,beta,gamma) in enumerate(params):
        if tag!='CC':continue
        k=baseline['params'].index([beta,gamma])
        check(all(data['top'][u][j]==baseline['top'][u][k] for u in data['top']),'Original cosine not reproduced')
    users,values=score(data)
    return data,users,values

def select(out):
    """Use the three prior windows only. Build controls before running the later cohort."""
    params=configs(); chosen={}; records=[]; uids=set(); windows={}
    for y in STARTS:
        d,u,v=read(out,y,params)
        check(not uids.intersection(u),'Repeating user')
        uids.update(u)
        records.append(v)
        windows[str(y)]=sha(out/f'slates-{y}.json.gz')
    avg=np.stack([v[:,:,0].mean(axis=0) for v in records])
    macro=avg.mean(axis=0)
    low=sum(v[:,:,2].sum(axis=0) for v in records)
    for t in METHODS['tuning']:
        ix=[j for j,config in enumerate(params) if config[0]==t]
        check(len(ix)==50,'Unequal search budgets')
        best=min(ix,key=lambda j:(-macro[j],low[j],params[j][1:]))
        chosen[t]=params[best]
    check(chosen['CC'][1:]==json.loads((CACHE/'locked.json').read_text(encoding='utf8'))['plot']['winner'],
          'Prior parameter selection has drifted')
    return dict(hashes=hashes(),windows=windows,winners=chosen,review_params=configs(chosen),n=len(uids),
                grid=[dict(params=p,windows=avg[:,j].tolist(),mean=float(macro[j]),low=int(low[j])) for j,p in enumerate(params)])

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('stage',choices=['search','review','both'])
    p.add_argument('--out',type=Path,default=OUT)
    p.add_argument('--a4',type=Path,default=Path.home()/'Desktop/DB assignment')
    a=p.parse_args()
    a.out.mkdir(parents=True,exist_ok=True)
    lock=a.out/'locked.json'
    inputs=load_inputs(a.a4,BASE/'ml-latest-small.zip')
    if a.stage!='review':
        for y in STARTS:batch(a.out,inputs,y,configs())
        result=select(a.out)
        save(lock,result)
        with (a.out/'validation.csv').open('w',encoding='utf8',newline='') as f:
            w=csv.writer(f);w.writerow(['signal','beta','gamma',*STARTS,'macro','low'])
            for row in result['grid']:w.writerow([*row['params'],*row['windows'],row['mean'],row['low']])
        print('Locked on earlier windows',result['winners'],flush=True)
    if a.stage!='search':
        result=json.loads(lock.read_text(encoding='utf8'))
        check(result==select(a.out),'Locked selections could not be reproduced')
        batch(a.out,inputs,REVIEW,result['review_params'])
if __name__=='__main__':main()
