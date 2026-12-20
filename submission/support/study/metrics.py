"""User-level paired evaluation. Missing ratings remain unknown, never explicit dislikes."""
from collections import Counter, defaultdict
import math
import numpy as np

WARM = ("pop","plot","signed","att","cf_pos","cf_fixed","cf","blend")
COLD = ("genre","signed","att","mixed_pos","mixed","proxy_pop","proxy_cf")
JOINT = ("all_pop","all_att","q0","q1","q2","q3","q2_mean")
METRICS = ("ndcg","hit","recall","neg_slots","pair","popularity","positive_slots")


def check(ok, msg):
    if not ok:
        raise RuntimeError(msg)


def safe_mean(xs):
    values = [x for x in xs if x is not None]
    return float(np.mean(values)) if values else None


def interval(values):
    if not values:
        return None
    a = np.array(values)
    ix = np.random.default_rng(20261214).integers(len(a), size=(5000,len(a)))
    low, high = np.percentile(a[ix].mean(axis=1),[2.5,97.5])
    return [float(a.mean()),float(low),float(high)]


def evaluate(info, flags, audit, rows, meta, history, future, cold=False, new_items=None):
    joint = new_items is not None
    METHODS = JOINT if joint else COLD if cold else WARM
    # Check the full rankings, not only the top ten.
    check(len(audit)==len(flags)*len(METHODS), "Missing rankings")
    for a in audit:
        u = int(a["uid"])
        check(a["method"] in METHODS and u in flags, "Unknown method or user")
        excluded = flags[u]["excluded"] if cold else flags[u]["n"] + (flags[u]["excluded"] if joint else 0)
        check(int(a["n"])==info["movies"]-excluded==int(a["distinct_n"]), "Candidate count mismatch")
        check(int(a["in_top"])==10 and int(a["seen"])==int(a["invalid"])==0, "SQL invariant")
    scores = defaultdict(list)
    truth = {(u,m):r for u,m,r in future}
    past = {(u,m) for u,m,_ in history}
    for row in rows:
        u, m, rank = map(int,(row["uid"],row["mid"],row["rk"]))
        rating = float(row["rating"]) if row["rating"] else None
        check((u,m) not in past and truth.get((u,m))==rating, "Leakage")
        scores[u,row["method"]].append((rank,m,rating,int(row["likes"])))
    disc = [1/math.log2(k+1) for k in range(1,11)]
    values, top = {}, {}
    for u,f in flags.items():
        for method in METHODS:
            records=scores[u,method]
            rec=records[:10]
            check([x[0] for x in rec]==list(range(1,11)), "Missing top ten")
            pr=[i for i,_,r,_ in records if r is not None and r>=4]
            nr=[i for i,_,r,_ in records if r is not None and r<=2]
            check(len(pr)==f["f_pos"] and len(nr)==f["f_neg"], "Missing future rank")
            hits=sum(k<=10 for k in pr)
            values[u,method]=dict(
                ndcg=sum(disc[k-1] for k in pr if k<=10)/sum(disc[:min(10,len(pr))]),
                hit=int(hits>0),recall=hits/len(pr),
                neg_slots=sum(k<=10 for k in nr)/10,
                pair=sum(i<j for i in pr for j in nr)/(len(pr)*len(nr)) if nr else None,
                popularity=sum(likes for _,_,_,likes in rec)/10,
                positive_slots=hits/10)
            top[u,method]=[(m,r) for _,m,r,_ in rec]
    groups={"all":sorted(flags),
            "negative_history":[u for u in sorted(flags) if flags[u]["n_neg"]>0],
            "no_negative_history":[u for u in sorted(flags) if not flags[u]["n_neg"]],
            "multiple_days":[u for u in sorted(flags) if not flags[u]["same_day"]]}
    result={"cohort":info,"groups":{}}
    for key,users in groups.items():
        if not users:
            continue
        methods={}
        for m in METHODS:
            methods[m]={k:safe_mean([values[u,m][k] for u in users]) for k in METRICS}
            methods[m]["coverage_count"]=len({film for u in users for film,_ in top[u,m]})
            methods[m]["neg_count"]=sum(round(10*values[u,m]["neg_slots"]) for u in users)
            methods[m]["hits"]=sum(values[u,m]["hit"] for u in users)
            if joint:
                methods[m]["new_hits"]=sum(any(i in new_items and r is not None and r>=4 for i,r in top[u,m]) for u in users)
                methods[m]["old_hits"]=sum(any(i not in new_items and r is not None and r>=4 for i,r in top[u,m]) for u in users)
                methods[m]["new_titles"]=len({i for u in users for i,_ in top[u,m] if i in new_items})
                methods[m]["new_slots"]=sum(i in new_items for u in users for i,_ in top[u,m])
        pairs={}
        contrasts = (("signed","plot"),("att","signed"),("cf_fixed","cf_pos"),("cf","cf_pos"),
                     ("cf","cf_fixed"),("cf","pop"),("blend","cf"),("blend","pop"),("blend","att")) 
        if joint:
            contrasts = (("q1","q0"),("q2","q0"),("q3","q0"),("q2","q1"),("q3","q2"),
                         ("q2","q2_mean"),("q2","all_pop"),("q2","all_att"),("q1","all_pop"))
        elif cold:
            contrasts = (("att","signed"),("mixed","mixed_pos"),("mixed","att"),("mixed","genre"),
                         ("proxy_cf","proxy_pop"),("proxy_cf","mixed"),("proxy_cf","att"),("proxy_cf","genre"))
        for b,a in contrasts:
            diffs={}
            for k in ("ndcg","hit","pair","neg_slots"):
                deltas=[values[u,b][k]-values[u,a][k] for u in users if values[u,a][k] is not None]
                diffs[k]=interval(deltas)
                if k=="ndcg":
                    diffs["wins_ties_losses"]=[sum(x>1e-10 for x in deltas),
                                                sum(abs(x)<=1e-10 for x in deltas),sum(x< -1e-10 for x in deltas)]
            pairs[b+"-"+a]=diffs
        result["groups"][key]=dict(n=len(users),pair_n=sum(flags[u]["f_neg"]>0 for u in users),
                                    methods=methods,paired=pairs)
    # Sanity check. With no negative feedback, all three CF variants must agree.
    if joint:
        for u in groups["all"]:
            for name,k in (("q0",0),("q1",1),("q2",2),("q3",3),("q2_mean",2)):
                check([j+1 for j,(i,_) in enumerate(top[u,name]) if i in new_items]==[5,9,10][:k],"Broken quota")
                check([(i,r) for i,r in top[u,name] if i not in new_items]==top[u,"q0"][:10-k],"Warm order changed")
    for u in groups["no_negative_history"] if not joint else ():
        if cold:
            check(top[u,"mixed_pos"]==top[u,"mixed"], "Negative fallback")
            continue
        check(top[u,"cf_pos"]==top[u,"cf"]==top[u,"cf_fixed"], "Negative fallback")
        check(top[u,"plot"]==top[u,"signed"], "Content fallback")
    # Counterexamples selected AFTER evaluation are illustrative, never additional test data.
    def example(u):
        if joint:
            return dict(history=flags[u],top={m:[[meta[i]["title"],rating,i in new_items] for i,rating in top[u,m]] for m in METHODS})
        return dict(history=flags[u], top={m:[[meta[i]["title"],rating] for i,rating in top[u,m]] for m in METHODS})
    if groups["negative_history"]:
        def diff(u,a,b):
            return values[u,a]["ndcg"]-values[u,b]["ndcg"]
        result["examples"]={}
        cases = (("blend","blend","cf"),("feedback","cf","cf_pos"),("temperature","att","signed"))
        if joint:
            cases=(("quota","q2","q0"),("scorer","q2","q2_mean"))
        elif cold:
            cases=(("genres","mixed","att"),("transfer","proxy_cf","proxy_pop"),("bridge","proxy_cf","mixed"))
        for tag,a,b in cases:
            for side,op in (("gain",max),("loss",min)):
                u=op(groups["negative_history"],key=lambda u:diff(u,a,b))
                result["examples"][tag+"_"+side]=example(u)
    for m,data in result["groups"]["all"]["methods"].items():
        print(m, " ".join(f"{k}={v:.5f}" for k,v in data.items() if v is not None),flush=True)
    return result
