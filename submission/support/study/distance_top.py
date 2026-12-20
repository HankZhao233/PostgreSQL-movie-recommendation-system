"""Compare pgvector cosine and Euclidean top-10 on the frozen, already normalized snapshot."""
import argparse, gzip, hashlib, json, math, sys, tempfile
from pathlib import Path
BASE=Path(__file__).resolve().parent
sys.path.insert(0,str(BASE.parent))
import build

OUT=BASE/'distance'
SQL=BASE/'distance_top.sql'
def require(ok,msg):
    if not ok:raise ValueError(msg)
def digest(path):
    with path.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def hashes():
    return {p.name:digest(p) for p in (SQL,build.DATA/'vectors_a4.f32.gz',build.DATA/'vectors_new.csv')}

def measure():
    raw=dict(inputs=hashes(),rows={})
    with tempfile.TemporaryDirectory(prefix='filmdb_nearest_') as work:
        td=Path(work)
        build.execute(td,None,None)
        def query(name,sql):
            build.backend(td/'data',['SET search_path=p2,public;','SET jit=off;',
                'SET max_parallel_workers_per_gather=0;',build.export(name,sql,td)])
            return build.read(td/(name+'.csv'))
        raw['env']=query('env',"""SELECT current_setting('server_version') AS postgres,extversion AS pgvector
            FROM pg_extension WHERE extname='vector'""")[0]
        movies=query('titles',"""SELECT v.mid,d.title,vector_norm(v.vec) AS norm
             FROM embedding v JOIN display d USING(mid) ORDER BY v.mid""")
        raw['titles']={r['mid']:[r['title'],float(r['norm'])] for r in movies}
        template=SQL.read_text(encoding='utf8').strip().rstrip(';')
        for lo in range(1,max(map(int,raw['titles']))+1,500):
            sql=template.replace('@lo@',str(lo)).replace('@hi@',str(lo+499))
            for r in query('neighbors',sql):
                seed=r['seed']
                require(seed not in raw['rows'],'Duplicate seed')
                raw['rows'][seed]={k:json.loads(r[k]) for k in ('cos','l2')}
                raw['rows'][seed].update(pairs=int(r['pairs']),max_error=float(r['max_error']))
            print('Ranked',len(raw['rows']),'of',len(movies),'titles',flush=True)
    return raw

def summarize(raw):
    titles=raw['titles'];rows=raw['rows']
    require(raw['inputs']==hashes(),'Source or SQL changed')
    require(set(rows)==set(titles) and len(rows)==9406,'Incomplete catalog')
    maxnorm=max(abs(v[1]-1) for v in titles.values())
    require(maxnorm<1e-4 and all(math.isfinite(t[1]) for t in titles.values()),'Vector norm check')
    changed=set();set_changed=set();diffs=[];ties=0
    common=slots=first=0;total=0;maxerr=0
    for s,d in rows.items():
        require(d['pairs']==len(titles)-1 and 0<=d['max_error']<1e-3,'Count or unit sphere identity')
        maxerr=max(maxerr,d['max_error']);total+=d['pairs']
        for key,idx in [('cos',1),('l2',2)]:
            items=d[key]
            require(len(items)==len({x[0] for x in items})==11,'Duplicate or short query')
            require(all(str(i) in titles and str(i)!=s and 0<=c<=2.0001 and 0<=e<=2.0001 and
                        abs(c-0.5*e*e)<=d['max_error']+1e-13 for i,c,e in items),'Bad distance or seed')
            require(items==sorted(items,key=lambda t:(t[idx],t[0])),'Incorrect ordering')
        a,b=([x[0] for x in d[k][:10]] for k in ('cos','l2'))
        first+=int(a[0]==b[0]);common+=len(set(a)&set(b));slots+=sum(i==j for i,j in zip(a,b))
        if d['cos'][10][1]==d['cos'][9][1]:ties+=1
        if a!=b:
            changed.add(int(s))
            if set(a)!=set(b):set_changed.add(int(s))
            ranking={i:(c,e) for i,c,e in d['l2']+d['cos']}
            for k,(l,r) in enumerate(zip(a,b),1):
                if l!=r:
                    gap=abs(ranking[l][0]-ranking[r][0])
                    # A reversed ordering should be confined to numerical near-ties.
                    require(gap<=2*d['max_error']+1e-12,'Changed order outside numerical bound')
                    diffs.append(dict(seed=int(s),rank=k,cos_mid=l,l2_mid=r,cos_gap=gap))
    n=len(rows)
    return dict(environment=raw['env'],queries=n,directed_pairs=total,max_abs_norm_delta=maxnorm,
                max_abs_dc_minus_de2_over2=maxerr,top1_same=first,same_order=n-len(changed),
                same_set=n-len(set_changed),same_slots=slots,shared_neighbors=common,
                different_order=sorted(changed),different_set=sorted(set_changed),
                cosine_ties_10_11=ties,differences=diffs)
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out',type=Path,default=OUT)
    p.add_argument('--check',action='store_true')
    a=p.parse_args()
    rawfile=a.out/'neighbors.json.gz';result=a.out/'neighbors.json'
    if a.check:
        doc=json.loads(gzip.decompress(rawfile.read_bytes()))
    else:
        a.out.mkdir(parents=True,exist_ok=True)
        doc=measure()
        rawfile.write_bytes(gzip.compress(json.dumps(doc,separators=(',',':'),ensure_ascii=False).encode(),mtime=0))
    summary=summarize(doc);summary['sha256']=digest(rawfile)
    if a.check:require(json.loads(result.read_text(encoding='utf8'))==summary,'Summary differs')
    else:result.write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf8')
    print({k:v for k,v in summary.items() if not isinstance(v,list)})
if __name__=='__main__':main()
