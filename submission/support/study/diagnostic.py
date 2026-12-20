"""Post-hoc collection check with SQL rankings and a separate NumPy replication."""
import argparse, ast, hashlib, json, math, tempfile
from collections import defaultdict
from pathlib import Path
import numpy as np
from evaluate import BASE, check, load_inputs, csvrows, cold_split, isolated_sql
from metrics import interval


def lookup(path,meta):
    tags=defaultdict(set)
    for row in csvrows(path):
        if not row["id"].isdigit():
            continue
        raw=row["belongs_to_collection"]
        tags[int(row["id"])].add(int(ast.literal_eval(raw)["id"]) if raw else None)
    return {m:next(iter(tags[r["tmdb"]])) for m,r in meta.items() if len(tags[r["tmdb"]])==1}


def attention(s, beta=12):
    if s.shape[1]==0:
        return np.zeros(len(s)),s
    w=np.exp(beta*(s-1))
    w/=w.sum(axis=1,keepdims=True)
    return (s*w).sum(axis=1), w


def rank_user(h,old,new,tags,X,idx):
    liked=[i for i,r in h.items() if r>=4 and i in old]
    disliked=[i for i,r in h.items() if r<=2 and i in old]
    all_series={tags[i] for i in h if i in old and tags.get(i)}
    liked_series={tags[i] for i in liked if tags.get(i)}
    possible=np.array(sorted(new-set(h)))
    related={int(i) for i in possible if tags.get(i) in all_series}
    indexes=sorted(set(liked+disliked))
    sims=X[[idx[m] for m in possible]]@X[[idx[m] for m in indexes]].T
    sp=sims[:,[indexes.index(i) for i in liked]]
    sn=sims[:,[indexes.index(i) for i in disliked]]
    mean=sp.mean(axis=1)-(0.5*sn.mean(axis=1) if disliked else 0)
    best=sp.max(axis=1)-(0.5*sn.max(axis=1) if disliked else 0)
    pos,w=attention(sp)
    neg,_=attention(sn)
    weighted=pos-0.5*neg
    first=mean+np.array([4 if tags.get(i) in liked_series else 0 for i in possible])
    scores={"mean":mean,"max":best,"weighted":weighted,"series_first":first}
    independent={}
    for name,s in scores.items():
        ordered=[int(i) for i in possible[np.lexsort((possible,-np.round(s,9)))]]
        independent[name]=ordered
        if name!="series_first":
            independent["filtered_"+name]=[m for m in ordered if m not in related]
    return independent,related,(possible,liked,sp,neg,w,weighted,mean)


def explain(state,f,meta,ratings):
    possible,liked,sp,neg,w,weighted,mean=state
    i=int(np.argmax(weighted))
    j=int(w[i].argmax())
    masked=attention(np.delete(sp,j,axis=1))[0]-0.5*neg
    def inspect(s):
        order=np.lexsort((possible,-np.round(s,9)))
        return dict(rank=int(np.flatnonzero(order==i)[0])+1,score=float(s[i]),
                    top=[[meta[m]["title"],ratings.get(m)] for m in possible[order[:10]]])
    return dict(history=f,target=meta[possible[i]]["title"],stars=ratings.get(possible[i]),
                candidates=len(possible),anchor=meta[liked[j]]["title"],similarity=float(sp[i,j]),
                weight=float(w[i,j]),mean=inspect(mean),weighted=inspect(weighted),masked=inspect(masked))


def run(log,first,meta,vec,tags,X,idx,window,ref):
    y,a,b=window
    info,warm,cold,train,hist,future,flags=cold_split(log,first,meta,y,a,b)
    with tempfile.TemporaryDirectory(prefix="filmdb_collection_") as temp:
        rows,audits,versions=isolated_sql(Path(temp),warm|cold,vec,train,hist,future,(cold,meta),series=tags)
    grouped=defaultdict(list)
    for r in rows:
        if int(r["rk"])<=10:
            grouped[int(r["uid"]),r["method"]].append(int(r["mid"]))
    history,fut=defaultdict(dict),defaultdict(dict)
    for u,i,r in hist: history[u][i]=r
    for u,i,r in future: fut[u][i]=r
    counts={(int(x["uid"]),x["method"]):int(x["n"]) for x in audits}
    for x in audits:
        check(x["in_top"]=="10" and x["invalid"]==x["seen"]=="0" and x["distinct_n"]==x["n"],"Bad top 10")
    users=sorted(flags)
    values=defaultdict(dict)
    explanations={}
    # Only mixed-slate examples with a future cold positive are eligible here.
    cases={k:v for k,v in ref["joint_test"]["examples"].items() if v["history"]["f_new"]>0} if a==2015 else {}
    kept=[]
    matched=0
    removed_pairs=0
    removed_pos=0
    for u in users:
        ordered,related,state=rank_user(history[u],warm,cold,tags,X,idx)
        pos={m for m,r in fut[u].items() if r>=4}
        removed_pairs+=len(related)
        removed_pos+=len(related&pos)
        if pos-related:
            kept.append(u)
        for k,ex in cases.items():
            fields=("n","excluded","n_pos","n_neg","f_new","same_day")
            if all(ex["history"][field]==flags[u][field] for field in fields) and [meta[m]["title"] for m in ordered["weighted"][:2]]==[
                  entry[0] for entry in ex["top"]["q2"] if entry[2]]:
                check(k not in explanations,"Ambiguous example")
                explanations[k]=explain(state,flags[u],meta,fut[u])
        for m,o in ordered.items():
            top=grouped[u,m]
            check(counts[u,m]==len(o) and len(top)==10,"Unexpected candidate count")
            check(top==o[:10], f"SQL / NumPy mismatch {u}, {m}, {top}, {o[:10]}")
            matched+=1
            target=pos-related if m.startswith("filtered_") else pos
            if not target:
                continue
            hits=[i for i in top if i in target]
            dcg=sum(1/math.log2(k+2) for k,i in enumerate(top) if i in target)
            idcg=sum(1/math.log2(k+2) for k in range(min(10,len(target))))
            values[m][u]={"ndcg":dcg/idcg,"hit":int(bool(hits)),"n_hits":len(hits),
                          "series_hits":len(set(hits)&related),
                          "n_negative":sum(fut[u].get(i,10)<=2 for i in top)}
    check(len(explanations)==len(cases),"Could not identify examples")
    def summary(m,us):
        v=values[m]
        return dict(n=len(us),ndcg=sum(v[u]["ndcg"] for u in us)/len(us),
                    **{k:sum(v[u][k] for u in us) for k in ("hit","n_hits","series_hits","n_negative")})
    def diff(m1,m0,us):
        return interval([values[m1][u]["ndcg"]-values[m0][u]["ndcg"] for u in us])
    all_methods={m:summary(m,users) for m in ("mean","max","weighted","series_first")}
    for m,alias in (("mean","signed"),("weighted","att")):
        if "cold_test" in ref:
            x=ref["cold_test" if a==2015 else "cold_validation"]["groups"]["all"]["methods"][alias]
            check(abs(x["ndcg"]-all_methods[m]["ndcg"])<1e-12 and x["hits"]==all_methods[m]["hit"], "Arm mismatch")
    report=dict(n_verified=matched,n_retained=len(kept),missing_cold_metadata=len(cold-tags.keys()),
                tagged_warm=sum(bool(tags.get(i)) for i in warm),tagged_cold=sum(bool(tags.get(i)) for i in cold),
                removed_pairs=removed_pairs,removed_positives=removed_pos,all_positives=sum(f["f_pos"] for f in flags.values()),
                all=all_methods,retained={m:summary(m,kept) for m in values},
                paired=dict(weighted_vs_mean=diff("weighted","mean",users),weighted_vs_max=diff("weighted","max",users),
                            weighted_vs_first=diff("weighted","series_first",users),
                            retained_before=diff("weighted","mean",kept),
                            after_filter=diff("filtered_weighted","filtered_mean",kept)))
    print(json.dumps(report,ensure_ascii=False,indent=1),flush=True)
    report["examples"]=explanations
    return report


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--a4",type=Path,default=Path.home()/"Desktop/DB assignment")
    p.add_argument("--ml",type=Path,default=BASE/"ml-latest-small.zip")
    p.add_argument("--tags",type=Path,default=Path("C:/Users/Public/Documents/FilmDB-SQL-sources/movies_metadata.csv"))
    p.add_argument("--results",type=Path,default=BASE/"results.json")
    p.add_argument("--output",type=Path,default=BASE/"diagnostic.json")
    args=p.parse_args()
    counts,log,first,meta,vec=load_inputs(args.a4,args.ml)
    tags=lookup(args.tags,meta)
    ref=json.loads(args.results.read_text(encoding="utf-8"))
    check("joint_test" in ref and "cold_test" in ref, "Run evaluate.py with --arm all first")
    ids=sorted(vec)
    X=np.asarray([json.loads(vec[m]) for m in ids],dtype=np.float32).astype(float)
    X/=np.linalg.norm(X,axis=1,keepdims=True)
    idx={m:i for i,m in enumerate(ids)}
    result={"metadata_sha256":hashlib.sha256(args.tags.read_bytes()).hexdigest()}
    for label,window in (("validation",(2007,2011,2015)),("test",(2011,2015,2019))):
        result[label]=run(log,first,meta,vec,tags,X,idx,window,ref)
    args.output.write_text(json.dumps(result,indent=2,ensure_ascii=False),encoding="utf-8")
