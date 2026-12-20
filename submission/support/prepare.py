"""Create a frozen, auditable FilmDB export; no connection to any live DB."""
from pathlib import Path
from collections import Counter, defaultdict
import argparse, csv, hashlib, json, re, sqlite3, sys, unicodedata
from urllib.parse import unquote
BASE = Path(__file__).resolve().parent
DATA = BASE / "data"
sys.path.insert(0, str(BASE / "study"))
from evaluate import load_inputs, csvrows, check, writecsv

def sha(p):
    with p.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()

def key(t):
    return re.sub(r'[\W_]+','',unicodedata.normalize('NFKC',t).casefold())

origins = dict(American='United States of America', British='United Kingdom', Canadian='Canada',
               Japanese='Japan', Chinese='China', South_Korean='South Korea', Australian='Australia',
               Russian='Russia', Filipino='Philippines', Turkish='Turkey', Malaysian='Malaysia',
               **{'Hong Kong':'Hong Kong'})
origins.update(dict.fromkeys('Bollywood Tamil Malayalam Telugu Kannada Punjabi Marathi'.split(),'India'))
country_map={'United States of America':'United States','United Kingdom of Great Britain and Northern Ireland':'United Kingdom'}
stop=set("which their about other where there after first while being before through without during against family himself herself between later finds woman young mother father would could arrives group another years again story decides people takes wants starts friend friends".split())
def terms(s):
    return set(re.findall(r'[a-z]{5,}',s.lower())) - stop

def names(s):
    s = s.replace("\r","\n").strip()
    items=[x.strip() for x in re.split(r'[\n;]|,\s*|\s+(?:and|&)\s+',s) if x.strip()]
    out=[]
    for x in items:
        x=re.sub(r"^(?:and|with|voices|y)\s+","",x)
        if len(x.split())>5 or re.search(r'(?i)\b(follows|compete|brothers|as|they)\b',x):
            return []
        if x in ("Jr.","Jr","Sr.","Sr","II","III") and out:
            out[-1] += " "+x
        elif (len(x)>48 or len(x)<2 or not re.fullmatch(r"[\w .'’\-À-ž]+",x)
              or re.search(r"(?i)\d|\b(unknown|director|actor|cast|voice|featuring|starring|various|guest|himself|herself|credited)\b",x)):
            return []
        else:
            out.append(x)
    return list(dict.fromkeys(out))

def merge(args):
    raw=args.filmdb
    check(sha(raw)=="d62a7bb001192099e8db7c48cd9ef43e1107b870732f711625043e32c6c4c1d9","Only the pinned course dump is handled")
    db=sqlite3.connect(":memory:")
    sql=raw.read_text(encoding="utf-8-sig")
    sql=re.sub(r",E'([^\n]*)'\);",lambda m:",'"+m[1].replace("\\n","\n")+"');",sql)
    db.executescript(sql)
    check(not list(db.execute('pragma foreign_key_check')), "Broken foreign key in dump")
    old=list(db.execute("SELECT movieid,title,year_released,country_name FROM movies JOIN countries ON country=country_code ORDER BY movieid"))
    aliases=list(db.execute("SELECT movieid,title FROM alt_titles WHERE movieid IS NOT NULL AND trim(title)<>''"))
    check(len(old)==9204 and old[-1][0]==9204,"Different movie snapshot")
    blocked={key(x[1]) for x in old+aliases}
    arc=list(csvrows(args.a4/"历史方案/多来源匹配/movie_plots_sql.csv"))
    tmdb_links={int(r["movieid"]):r["source_url"].rsplit("/",1)[-1] for r in arc if r["source"]=="TMDB v11" and r["source_url"].startswith('https://www.themoviedb.org/movie/')}
    used=set(tmdb_links.values())
    texts={int(r["movieid"]):r["plot_summary"] for r in csvrows(args.a4/"kaggle_plots.csv")}
    counts,events,_,meta,_=load_inputs(args.a4,args.ml)
    verified={int(x["movieid"]) for x in arc if int(x["movieid"]) in texts and x["plot_summary"].strip()==texts[int(x["movieid"])].strip()}
    ids=Counter(tmdb_links[m] for m in verified if m in tmdb_links)
    by_id={tmdb_links[m]:m for m in verified if m in tmdb_links and ids[tmdb_links[m]]==1}
    check(all(by_id[str(r["tmdb"])]==m for m,r in meta.items()),"MovieLens mapping")
    wiki=defaultdict(list)
    for x in csvrows(args.sources/"wiki_movie_plots_deduped.csv"):
        if x["Origin/Ethnicity"] in origins and '2008'<=x['Release Year']<='2017':
            wiki[key(x['Title']),x['Release Year']].append(x)
    wiki={k:v[0] for k,v in wiki.items() if len(v)==1 and k[0] not in blocked and len(k[0])>=3}
    tm=defaultdict(list)
    old_genres={}
    for x in csvrows(args.sources/"TMDB_movie_dataset_v11.csv"):
        if x['id'] in by_id and x['genres'].strip():
            old_genres[by_id[x['id']]]=x['genres']
        if not '2008'<=x['release_date'][:4]<='2017' or x['status']!='Released' or x['adult']!='False':
            continue
        k=key(x['title']),x['release_date'][:4]
        if k in wiki:
            tm[k].append(x)
    funnel=Counter(wiki_keys=len(wiki),has_match=len(tm))
    pending=[]
    for k,rows in tm.items():
        if len(rows)!=1: continue
        x,w=rows[0],wiki[k]
        funnel["one_to_one"]+=1
        if x['id'] in used or key(x["original_title"]) in blocked or not re.fullmatch('tt[0-9]+',x['imdb_id']): continue
        if not x['genres'].strip() or 'TV Movie' in x['genres'] or len(x['overview'].strip())<70 or origins[w['Origin/Ethnicity']] not in x['production_countries'].split(', '): continue
        if not w["Wiki Page"].startswith('https://en.wikipedia.org/wiki/'):continue
        funnel['meta']+=1
        d,a=names(w["Director"]),names(w["Cast"])
        if not d or len(d)>4 or len(a)<2: continue
        funnel['people']+=1
        sharing=len(terms(w['Plot']) & terms(x['overview']))
        if sharing<2:continue
        funnel['overlap']+=1
        pending.append((sharing,x,w,d,a))
    pending.sort(key=lambda row:(-min(row[0],5),-int(row[1]['vote_count']),int(row[1]['id'])))
    batch=[]
    # Identical synopsis may signal a remake or a copied plot. Quarantine, never merge.
    seen={'P'+key(v) for v in texts.values()}
    for sharing,x,w,d,a in pending:
        wp=unquote(w['Wiki Page'].split('/wiki/',1)[1])
        signature={'T'+key(x['title']),'T'+key(x['original_title']),'I'+x['imdb_id'],'W'+wp,'M'+x['id'],'P'+key(x['overview'])}
        if signature & seen:continue
        seen |= signature
        batch.append(dict(title=x["title"].strip(),year=int(x["release_date"][:4]),plot=x["overview"].strip(),
                          genres=x["genres"].split(", "), countries=[country_map.get(z,z) for z in x["production_countries"].split(', ')],
                          actors=a[:5],directors=d,source={"tmdb":x["id"],"imdb":x["imdb_id"],"enwiki":wp},
                          overlap=sharing,original=x["original_title"]))
        if len(batch)==1100:break
    funnel['kept']=len(batch)
    print("Join",dict(funnel),flush=True)
    check(len(batch)>=1000,"Too few reliable candidates. Inspect the input files.")
    for row in json.loads((DATA/"chinese.json").read_text(encoding="utf8")):
        batch.append(dict(title=row["title"],year=row["year"],plot=row["plot"],genres=row["genres"].split('|'),
                          countries=['China'],actors=row["actors"].split('|'),directors=row["directors"].split('|'),
                          source={"enwiki":row["page"]},overlap=None,original=row["title"]))
    new=list(enumerate(batch,start=9205))
    films=[(m,t,y) for m,t,y,c in old]
    countries=[(m,c) for m,t,y,c in old]
    genres=[(m,g) for m,t in old_genres.items() for g in t.split(", ") if g]
    sources=[(m,'filmdb',str(m)) for m,_,_,_ in old]
    sources.extend((m,'tmdb',t) for t,m in by_id.items())
    sources.extend((m,'movielens',str(d['ml'])) for m,d in meta.items())
    people={f"f{pid}":' '.join(' '.join(z or '' for z in [fn,sn]).split()) or None for pid,fn,sn in db.execute('select peopleid,first_name,surname from people')}
    credits=[(m,f"f{pid}",role) for m,pid,role in db.execute("select * from credits")]
    for m,z in new:
        films.append((m,z['title'],z['year']))
        if z['original'] and z['original']!=z['title']:aliases.append((m,z['original']))
        countries.extend((m,c) for c in z['countries'])
        genres.extend((m,g) for g in z['genres'])
        sources.extend((m,s,t) for s,t in z['source'].items())
        texts[m]=z['plot']
        # A name on one page does not establish identity across different films.
        book={}
        for role,field in [('D','directors'),('A','actors')]:
            for name in z[field]:
                person=book.setdefault(name,f"w{m}.{len(book)+1}")
                people[person]=name
                credits.append((m,person,role))
    films_by_id={m:(t,y) for m,t,y in films}
    check(len(set((s,t) for m,s,t in sources))==len(sources),"Duplicate external identifier")
    check(len({(key(z["title"]),z["year"]) for _,z in new})==len(batch),"Duplicate incoming name")
    for name,rows in dict(films=films,countries=countries,genres=genres,aliases=aliases,people=people.items(),
                          credits=credits,sources=sources,plots=texts.items()).items():
        writecsv(DATA/(name+".csv"),sorted(set(rows)))
    writecsv(DATA/"new_plots.csv",[(m,z['plot']) for m,z in new])
    check(len({(u,m) for u,m,r,t in events})==len(events),"Repeated user movie")
    writecsv(DATA/"ratings.csv",sorted((u,m,1 if r>=4 else -1 if r<=2 else 0) for u,m,r,t in events))
    writecsv(BASE/"evidence/selection.csv",[("movie_id","title","year","tmdb_id","imdb_id","enwiki_id","overlap","director","cast")]+
             [(m,z['title'],z['year'],z['source'].get('tmdb'),z['source'].get('imdb'),z['source']['enwiki'],z['overlap'],'|'.join(z['directors']),'|'.join(z['actors'])) for m,z in new])
    digests={str(p.name):sha(p) for p in [raw,args.sources/'wiki_movie_plots_deduped.csv',args.sources/'TMDB_movie_dataset_v11.csv',args.ml,DATA/'chinese.json',args.a4/'movie_vectors_mpnet768.csv',args.a4/'kaggle_plots.csv',args.a4/'历史方案/多来源匹配/movie_plots_sql.csv']}
    result=dict(sha256=digests,funnel=dict(funnel),ml=counts,old_genres=len(old_genres),new=len(new),new_cn=sum('China' in z['countries'] for m,z in new),
                old=len(old),total=len(films_by_id),old_tmdb=len(by_id),first_new=9205)
    (BASE/"evidence/sources.json").write_text(json.dumps(result,indent=2,ensure_ascii=False),encoding='utf8')
    print(result)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--filmdb',type=Path,default=Path.home()/'Downloads/filmdb(1).sql')
    p.add_argument('--a4',type=Path,default=Path.home()/'Desktop/DB assignment')
    p.add_argument('--ml',type=Path,default=BASE/'study/ml-latest-small.zip')
    p.add_argument('--sources',type=Path,default=Path('C:/Users/Public/Documents/FilmDB-SQL-sources'))
    merge(p.parse_args())
