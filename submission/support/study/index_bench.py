"""Search quality benchmark for Task 2, independent of the MovieLens evaluation."""
import argparse, csv, hashlib, json, re, secrets, tempfile
from pathlib import Path
from collections import defaultdict
import numpy as np
from evaluate import BASE, check, execute, csvrows, writecsv


def run(a4,filmdb,td,cache_mb):
    src=filmdb.read_text(encoding="utf-8-sig")
    years={int(m):int(y) for m,y in re.findall(
        r"^INSERT INTO movies VALUES\((\d+),.*,'[^']{2}',(\d+),[^)]*\);",src,re.M)}
    embeddings={int(r["movieid"]):r["embedding"] for r in csvrows(a4/"movie_vectors_mpnet768.csv")}
    check(len(years)==9204 and len(embeddings)==8300 and years.keys()>=embeddings.keys(),"Unexpected snapshot")
    ids=sorted(embeddings)
    anchors=[6208,516,1026]
    more=sorted(set(ids)-set(anchors), key=lambda x:hashlib.sha256(f"filmdb-{x}".encode()).digest())
    probes=list(enumerate(more[117:129],start=-11))+list(enumerate(anchors+more[:117],start=1))
    check(len(set(m for _,m in probes))==132,"Duplicate probe")
    writecsv(td/"vectors.csv",((m,years[m],embeddings[m]) for m in ids))
    writecsv(td/"queries.csv",probes)
    data=td/"data"
    pw=td/"pw"
    pw.write_text(secrets.token_urlsafe(32)+"\n",encoding="ascii")
    execute(["initdb","-D",str(data),"-U","movie_lab","--no-sync","-E","UTF8","--locale=C",
             "-A","scram-sha-256","--pwfile="+str(pw)])
    pw.unlink()
    sql=(BASE/"index_bench.sql").read_text(encoding="utf8")
    parts=sql.split("-- BLOCK")
    check(len(parts)==3,"Missing SQL block")
    lines=[]
    for block in parts:
        clean=" ".join(line.strip() for line in block.splitlines() if not line.strip().startswith("--"))
        lines.extend([clean.strip()] if "DO $$" in clean else [s.strip()+";" for s in clean.split(";") if s.strip()])
    script="\n".join(lines)+"\n"
    for name in ("vectors","queries","times","plans","meta"):
        script=script.replace("@"+name+"@",(td/(name+".csv")).as_posix().replace("'","''"))
    execute(["postgres","--single","-D",str(data),"-c","listen_addresses=",
             "-c",f"shared_buffers={cache_mb}MB","-c","exit_on_error=on","postgres"],script)
    meta=next(csvrows(td/"meta.csv"))
    plans={}
    for p in csvrows(td/"plans.csv"):
        plan=json.loads(p["plan"])[0]
        check(('"Node Type": "Seq Scan"' in json.dumps(plan) if p["algo"]=="exact"
               else '"Index Name": "lab_hnsw"' in json.dumps(plan)), "Unexpected plan")
        plans[p["filtered"]+"_"+p["algo"]]=plan
    check(len(plans)==8,"Plans missing")
    rows=list(csvrows(td/"times.csv"))
    check(len(rows)==120*3*8,"Query count mismatch")
    exact={}
    for r in rows:
        q=int(r["mid"])
        got=tuple(map(int,r["ids"].split(","))) if r["ids"] else ()
        check(len(set(got))==len(got)<=10 and q not in got,"Unexpected ids")
        if r["filtered"]=="t":
            check(all(years[i]>=2010 for i in got),"Year filter")
        if r["algo"]=="exact":
            key=(r["filtered"],q)
            check(len(got)==10 and exact.setdefault(key,got)==got,"Unstable baseline")
    buckets=defaultdict(list)
    for r in rows:
        q=int(r["mid"])
        got=set(map(int,r["ids"].split(","))) if r["ids"] else set()
        matched=len(got.intersection(exact[r["filtered"],q]))
        buckets[r["filtered"]+"_"+r["algo"]].append((float(r["ms"]),matched/10,len(got)))
    summary={}
    for k,v in sorted(buckets.items()):
        arr=np.asarray(v)
        summary[k]=dict(median_ms=float(np.median(arr[:,0])),p95_ms=float(np.percentile(arr[:,0],95)),
                        recall10=float(arr[:,1].mean()), short_runs=int((arr[:,2]<10).sum()),
                        mean_count=float(arr[:,2].mean()),full_matches=int((arr[:,1]==1).sum()))
    # Check the exact 10th/11th gap and independently compare the first-stage baseline.
    X=np.array([json.loads(embeddings[i]) for i in ids],dtype=np.float32).astype(float)
    X/=np.linalg.norm(X,axis=1,keepdims=True)
    mi={m:i for i,m in enumerate(ids)}
    gaps=[]
    for (f,mid),ref in exact.items():
        sim=X@X[mi[mid]]
        sim[mi[mid]]=-np.inf
        if f=="t": sim[np.array([years[m]<2010 for m in ids])]=-np.inf
        ix=np.argsort(-sim,kind="stable")[:11]
        gaps.append(float(sim[ix[9]]-sim[ix[10]]))
        check({ids[i] for i in ix[:10]}==set(ref),f"Check tie or precision for query {mid}")
    meta["min_10_11_gap"]=min(gaps)
    meta["queries"]=120
    meta["trials_per_query"]=3
    meta["warmups"]=12
    return dict(environment=meta,summary=summary,example_plans=plans,measurements=rows)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--a4",type=Path,default=Path.home()/"Desktop/DB assignment")
    p.add_argument("--filmdb",type=Path,default=Path.home()/"Downloads/filmdb(1).sql")
    p.add_argument("--cache-mb",type=int,choices=(16,128,256),default=256)
    p.add_argument("--output",type=Path,default=BASE/"index-results.json")
    args=p.parse_args()
    with tempfile.TemporaryDirectory(prefix="filmdb_search_") as td:
        result=run(args.a4,args.filmdb,Path(td),args.cache_mb)
    print(json.dumps({k:result[k] for k in ("environment","summary")},indent=2))
    args.output.write_text(json.dumps(result,ensure_ascii=False,indent=1),encoding="utf8")
