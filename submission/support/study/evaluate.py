"""Reproduce a FilmDB x MovieLens pilot. No existing database connection, no network."""
import argparse, csv, datetime as dt, hashlib, io, json, math, re, secrets
import shutil, subprocess, tempfile, zipfile
from collections import Counter, defaultdict
from pathlib import Path

from metrics import evaluate

BASE = Path(__file__).resolve().parent
ZIP_SHA = "696d65a3dfceac7c45750ad32df2c259311949efec81f0f144fdfb91ebc9e436"
SCRIPT = BASE / "rank.sql"


def check(ok, message):
    if not ok:
        raise ValueError(message)


def csvrows(p):
    with p.open(encoding="utf-8-sig", newline="") as f:
        yield from csv.DictReader(f)


def writecsv(p, rows):
    with p.open("w", encoding="utf-8", newline="") as f:
        csv.writer(f).writerows(rows)


def unique(rows, key):
    a = {}
    for r in rows:
        k = int(r[key])
        check(k not in a, f"Duplicate ID {k}")
        a[k] = r
    return a


def load_inputs(a4, mlzip):
    raw = mlzip.read_bytes()
    check(hashlib.sha256(raw).hexdigest() == ZIP_SHA, "Use the 2018-09 ml-latest-small.zip pinned in the notes.")
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        def read(name):
            with io.TextIOWrapper(z.open("ml-latest-small/" + name + ".csv"), encoding="utf-8-sig", newline="") as f:
                return list(csv.DictReader(f))
        links, labels, events = read("links"), unique(read("movies"), "movieId"), read("ratings")
    plots = unique(csvrows(a4 / "kaggle_plots.csv"), "movieid")
    old = unique(csvrows(a4 / "历史方案/多来源匹配/movie_plots_sql.csv"), "movieid")
    by_source = defaultdict(list)
    for mid, r in old.items():
        if mid not in plots or r["source"] != "TMDB v11":
            continue
        if plots[mid]["plot_summary"].strip() != r["plot_summary"].strip():
            continue
        tmdb = re.fullmatch(r"https://www.themoviedb.org/movie/(\d+)", r["source_url"])
        if tmdb:
            by_source[int(tmdb[1])].append(mid)
    counts = Counter(int(r["tmdbId"]) for r in links if r["tmdbId"])
    match, meta = {}, {}
    for l in links:
        if not l["tmdbId"]:
            continue
        t = int(l["tmdbId"])
        if len(by_source[t]) != 1 or counts[t] != 1:
            continue
        mid, lid = by_source[t][0], int(l["movieId"])
        title = labels[lid]["title"]
        y = re.search(r"\((\d{4})\)\s*$", title)
        if not y or abs(int(y[1]) - int(old[mid]["year_released"])) > 1:
            continue
        check(mid not in meta and lid not in match, "Duplicate link")
        match[lid] = mid
        meta[mid] = dict(title=title, year=max(int(y[1]), int(old[mid]["year_released"])),
                         genres=labels[lid]["genres"], tmdb=t, ml=lid)
    vec, seen = {}, set()
    for r in csvrows(a4 / "movie_vectors_mpnet768.csv"):
        mid = int(r["movieid"])
        check(mid in plots and mid not in seen, f"Unexpected embedding {mid}")
        seen.add(mid)
        digest = hashlib.md5(plots[mid]["plot_summary"].encode("utf-8")).hexdigest()
        check(digest == r["plot_md5"], f"Stale embedding {mid}")
        v = json.loads(r["embedding"])
        check(len(v)==768 and abs(math.sqrt(sum(x*x for x in v))-1)<1e-5, f"Invalid embedding {mid}")
        if mid in meta:
            vec[mid] = r["embedding"]
    check(seen == set(plots), "Missing embeddings")
    first, log = {}, []
    for r in events:
        uid, lid, ts = map(int, (r["userId"], r["movieId"], r["timestamp"]))
        first[uid] = min(ts, first.get(uid, ts))
        if lid in match:
            log.append((uid, match[lid], float(r["rating"]), ts))
    counts = dict(plots=len(plots), archive_matches=sum(len(x) for x in by_source.values()),
                  movies=len(meta), ratings=len(log), users=len({u for u,_,_,_ in log}))
    print("Mapping", counts, flush=True)
    return counts, log, first, meta, vec


def split(log, first, meta, start, end):
    def epoch(year):
        return int(dt.datetime(year, 1, 1, tzinfo=dt.timezone.utc).timestamp())
    cut, stop = epoch(start), epoch(end)
    train = [(u,m,r) for u,m,r,t in log if t < cut and meta[m]["year"] < start]
    universe = {m for u,m,r in train}
    focus = {u for u,t in first.items() if cut <= t < stop}
    check(not focus.intersection(u for u,_,_ in train), "Training and new-user cohorts overlap")
    groups = defaultdict(list)
    for u,m,r,t in log:
        if u in focus and m in universe and cut <= t < stop:
            groups[u].append((t,m,r))
    hist, future, flags = [], [], {}
    for u, es in groups.items():
        es.sort()
        boundary = es[(7*len(es))//10][0]
        # Keep ties intact. A rating given at the cut belongs entirely to the suffix.
        h = [(u,m,r) for t,m,r in es if t < boundary]
        f = [(u,m,r) for t,m,r in es if t >= boundary]
        if len(h) < 5 or not any(r>=4 for _,_,r in h) or not any(r>=4 for _,_,r in f):
            continue
        check(not {m for _,m,_ in h}.intersection(m for _,m,_ in f), "Seen item in evaluation")
        hist.extend(h)
        future.extend(f)
        flags[u] = dict(n=len(h), n_pos=sum(r>=4 for _,_,r in h), n_neg=sum(r<=2 for _,_,r in h),
                        f_pos=sum(r>=4 for _,_,r in f), f_neg=sum(r<=2 for _,_,r in f),
                        same_day=es[0][0]//86400 == es[-1][0]//86400)
    info = dict(start=start,end_exclusive=end, movies=len(universe), training_ratings=len(train),
                training_users=len(set(r[0] for r in train)), new_users=len(focus), eligible=len(flags),
                negative_history=sum(f["n_neg"]>0 for f in flags.values()),
                negative_future=sum(f["f_neg"]>0 for f in flags.values()),
                same_day=sum(f["same_day"] for f in flags.values()), history=len(hist), future=len(future))
    print("Cohort", info, flush=True)
    return info, universe, train, hist, future, flags


def execute(command, stdin=None):
    res = subprocess.run(command, input=stdin, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         encoding="utf-8", errors="replace", timeout=420)
    if res.returncode or re.search(r"\b(ERROR|FATAL|PANIC):",res.stdout):
        raise RuntimeError(res.stdout[-4000:])


def isolated_sql(td, universe, vec, train, hist, future, cold_arm=None, joint=False, series=None):
    # Standalone single-user backend: no server, TCP listener or connection to the user's database.
    data = td / "data"
    pw = td / "pw"
    pw.write_text(secrets.token_urlsafe(32)+"\n",encoding="ascii")
    execute(["initdb","-D",str(data),"-U","movie_lab","--no-sync","-E","UTF8","--locale=C",
             "-A","scram-sha-256","--pwfile="+str(pw)])
    pw.unlink()
    writecsv(td/"catalog.csv", ((m, vec[m]) for m in sorted(universe)))
    for name, rows in (("train",train),("history",hist),("future",future)):
        writecsv(td/(name+".csv"), sorted(rows))
    sql = SCRIPT.read_text(encoding="utf-8")
    if cold_arm is not None:
        cold, meta = cold_arm
        check(not cold.intersection(m for _,m,_ in train), "Cold item in training")
        writecsv(td/"metadata.csv", ((m, m in cold, meta[m]["genres"]) for m in sorted(universe)))
        if series is not None:
            writecsv(td/"series.csv", ((m,s) for m,s in sorted(series.items()) if m in universe and s is not None))
            block = (BASE/"diagnostic.sql").read_text(encoding="utf-8")
            sql = sql[:sql.index("-- Freeze the same unseen")] + block + "\n" + sql[sql.index("CREATE TEMP TABLE rankings AS"):]
        elif joint:
            block = (BASE/"joint.sql").read_text(encoding="utf-8")
            sql = sql[:sql.index("CREATE TEMP TABLE scored AS")] + block + "\n" + sql[sql.index("CREATE TEMP TABLE rankings AS"):]
            old = "AS n FROM train GROUP BY mid;"
            check(sql.count(old)==1, "Check popularity definition prior to running joint arm")
            sql = sql.replace(old, "AS n FROM catalog LEFT JOIN train USING(mid) GROUP BY mid;")
        else:
            block = (BASE/"cold.sql").read_text(encoding="utf-8")
            sql = sql[:sql.index("-- Freeze the same unseen")] + block + "\n" + sql[sql.index("CREATE TEMP TABLE rankings AS"):]
    sql = "\n".join(l for l in sql.splitlines() if not l.strip().startswith("--"))
    sql = "".join(" ".join(stmt.split())+";\n" for stmt in sql.split(";") if stmt.strip())
    for name in ("catalog","train","history","future","result","audit","versions","metadata","series"):
        sql = sql.replace("@"+name+"@", (td/(name+".csv")).as_posix().replace("'", "''"))
    execute(["postgres","--single","-D",str(data),"-c","listen_addresses=","-c","exit_on_error=on","postgres"], sql)
    return list(csvrows(td/"result.csv")), list(csvrows(td/"audit.csv")), next(csvrows(td/"versions.csv"))


def cold_split(log, first, meta, start, arrival=2015, stop=2019, joint=False):
    def epoch(y):
        return int(dt.datetime(y,1,1,tzinfo=dt.timezone.utc).timestamp())
    cut, begin, end = map(epoch,(start,arrival,stop))
    train = [(u,m,r) for u,m,r,t in log if t<cut and meta[m]["year"]<start]
    warm = {m for _,m,_ in train}
    cold = {m for m,a in meta.items() if start<=a["year"]<arrival} - {m for _,m,_,t in log if t<cut}
    focus = {u for u,t in first.items() if begin<=t<end}
    groups = defaultdict(list)
    for u,m,r,t in log:
        if u in focus and (m in warm or m in cold) and begin <= t < end:
            groups[u].append((t,m,r))
    hist, future, flags = [], [], {}
    for u,es in groups.items():
        es.sort()
        boundary=es[(7*len(es))//10][0]
        h = [(u,m,r) for t,m,r in es if t<boundary and m in warm]
        # No early feedback for new items. Only their IDs exclude seen movies.
        excluded = [(u,m,3.0) for t,m,r in es if t<boundary and m in cold]
        f = [(u,m,r) for t,m,r in es if t>=boundary and (joint or m in cold)]
        if len(h)<5 or not any(r>=4 for _,_,r in h) or not any(r>=4 for _,_,r in f):
            continue
        check(not {m for _,m,_ in h+excluded}.intersection(m for _,m,_ in f), "Seen cold item")
        hist.extend(h+excluded)
        future.extend(f)
        flags[u]=dict(n=len(h), excluded=len(excluded),n_pos=sum(r>=4 for _,_,r in h),n_neg=sum(r<=2 for _,_,r in h),
                      f_new=sum(r>=4 and m in cold for _,m,r in f),
                      f_pos=sum(r>=4 for _,_,r in f), f_neg=sum(r<=2 for _,_,r in f),
                      same_day=es[0][0]//86400==es[-1][0]//86400)
    info=dict(new_from=start,start=arrival,end_exclusive=stop,movies=len(cold),old_movies=len(warm),
              training_ratings=len(train),training_users=len(set(r[0] for r in train)),new_users=len(focus),
              eligible=len(flags),negative_history=sum(f["n_neg"]>0 for f in flags.values()),
              negative_future=sum(f["f_neg"]>0 for f in flags.values()),same_day=sum(f["same_day"] for f in flags.values()),
              history=sum(f["n"] for f in flags.values()),future=len(future),
              excluded=sum(f["excluded"] for f in flags.values()))
    if joint:
        info.update(new_movies=len(cold),movies=len(warm)+len(cold),
                    users_liking_new=sum(f["f_new"]>0 for f in flags.values()))
    print("Mixed" if joint else "Cold batch",info,flush=True)
    return info, warm, cold, train, hist, future, flags


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--a4",type=Path,default=Path.home()/"Desktop/DB assignment")
    parser.add_argument("--ml",type=Path,default=BASE/"ml-latest-small.zip")
    parser.add_argument("--arm",choices=("warm","cold","joint","all"),default="all")
    parser.add_argument("--output",type=Path)
    args=parser.parse_args()
    if args.output is None:
        args.output = BASE/("results.json" if args.arm=="all" else f"{args.arm}-results.json")
    for program in ("initdb", "postgres"):
        check(shutil.which(program), f"Missing {program} in PATH")
    counts, log, first, meta, vec = load_inputs(args.a4,args.ml)
    results = {"mapping":counts, "sha256": {"ml":ZIP_SHA, "sql":hashlib.sha256(SCRIPT.read_bytes()).hexdigest()}}
    for file in ("kaggle_plots.csv","movie_vectors_mpnet768.csv","历史方案/多来源匹配/movie_plots_sql.csv"):
        with (args.a4/file).open("rb") as f:
            results["sha256"][file] = hashlib.file_digest(f, "sha256").hexdigest()
    for label, year, end in (("validation",2011,2015),("test",2015,2019)) if args.arm in ("all","warm") else ():
        info, universe, train, hist, future, flags = split(log,first,meta,year,end)
        with tempfile.TemporaryDirectory(prefix="filmdb_pilot_") as td:
            rows, audit, versions = isolated_sql(Path(td), universe, vec, train, hist, future)
        info.update(versions)
        results[label] = evaluate(info, flags, audit, rows, meta, hist, future)
    if args.arm in ("cold","all"):
        results["sha256"]["cold_sql"]=hashlib.sha256((BASE/"cold.sql").read_bytes()).hexdigest()
        for label, year, arrival, stop in (("cold_validation",2007,2011,2015),("cold_test",2011,2015,2019)):
            info, warm, cold, train, hist, future, flags = cold_split(log,first,meta,year,arrival,stop)
            with tempfile.TemporaryDirectory(prefix="filmdb_cold_") as td:
                rows,audit,versions = isolated_sql(Path(td),warm|cold,vec,train,hist,future,(cold,meta))
            info.update(versions)
            results[label] = evaluate(info, flags, audit, rows, meta, hist, future, cold=True)
    if args.arm in ("joint","all"):
        results["sha256"]["joint_sql"]=hashlib.sha256((BASE/"joint.sql").read_bytes()).hexdigest()
        for label, year, arrival, stop in (("joint_validation",2007,2011,2015),("joint_test",2011,2015,2019)):
            info, warm, cold, train, hist, future, flags = cold_split(log,first,meta,year,arrival,stop,joint=True)
            with tempfile.TemporaryDirectory(prefix="filmdb_joint_") as td:
                rows,audit,versions = isolated_sql(Path(td),warm|cold,vec,train,hist,future,(cold,meta),joint=True)
            info.update(versions)
            results[label] = evaluate(info,flags,audit,rows,meta,hist,future,new_items=cold)
    args.output.write_text(json.dumps(results, ensure_ascii=False, indent=2),encoding="utf-8")
    print("Saved",args.output)


if __name__=="__main__":
    main()
