"""Replay a frozen dataset in an isolated PostgreSQL instance. No service is started."""
import argparse, csv, json, secrets, subprocess, tempfile, re
from collections import Counter
from pathlib import Path
import nl
from snapshot import unpack
BASE=Path(__file__).resolve().parent
DATA,OUT=BASE/'data',BASE/'evidence'
def check(test,msg):
    if not test: raise ValueError(msg)
def sql(name):
    return (BASE/'sql'/(name+'.sql')).read_text(encoding='utf8').strip()
def run(cmd,stdin=None):
    p=subprocess.run(cmd,input=stdin,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                     encoding='utf8',errors='replace',timeout=420)
    if p.returncode or re.search(r'\b(ERROR|FATAL|PANIC):',p.stdout):
        raise RuntimeError(p.stdout[-3200:])
def path(p):
    return p.resolve().as_posix().replace("'","''")
def inputs(old):
    for name in 'films sources aliases countries genres people credits plots ratings'.split():
        yield 'st_'+name,DATA/(name+'.csv'),'FORMAT csv'
    yield 'st_vectors',old,'FORMAT csv, HEADER'
    yield 'st_vectors',DATA/'vectors_new.csv','FORMAT csv'
def seq(question=None):
    items={'similar_hk':"SELECT * FROM similar(6208)",'similar_cn':"SELECT * FROM similar(10305)",
           'no_plot':"SELECT * FROM similar(6207)",'mixed':"SELECT * FROM recommend(-1)",
           'sparse':"SELECT * FROM similar(33)",
           'fallback_coverage':"""WITH summary AS (
                SELECT f.mid,count(s.mid) AS n,count(DISTINCT s.mid) AS unique_n,
                       count(*) FILTER(WHERE s.mid=f.mid) AS self_n,
                       count(*) FILTER(WHERE s.method='shared credits') AS shared_n
                FROM film f LEFT JOIN LATERAL similar(f.mid,10) s ON true
                WHERE NOT EXISTS (SELECT FROM embedding v WHERE v.mid=f.mid)
                GROUP BY f.mid)
             SELECT count(*) AS tested,count(*) FILTER(WHERE n=10 AND unique_n=10 AND self_n=0) AS valid,
                    count(*) FILTER(WHERE shared_n=0) AS no_overlap,
                    count(*) FILTER(WHERE shared_n<10) AS filled FROM summary""",
           'positive':"SELECT * FROM recommend(-4)",'cold':"SELECT * FROM recommend(-2)",
           'myth':"SELECT * FROM recommend(-5)",
           'negative':"SELECT * FROM recommend(-3)",'two_slots':"SELECT * FROM recommend(-1,2)",
           'fanout':"""SELECT d.mid,d.title,count(*) AS joined_rows,count(DISTINCT c.pid) AS actors,
                         count(DISTINCT g.label) AS genres FROM display d JOIN credit c USING(mid)
                         JOIN classified g USING(mid) WHERE d.mid=10305 AND c.role='A' GROUP BY d.mid,d.title""",
           'ge':"""SELECT a.pid,string_agg(a.mid::text,',' ORDER BY a.mid) AS ids FROM credit a
                        JOIN credit b ON a.mid=b.mid WHERE a.pid IN ('f5037','f16133') AND a.role='A'
                        AND b.pid='f4437' AND b.role='D' GROUP BY a.pid ORDER BY a.pid""",
           'integrity':"""WITH results AS (SELECT v.uid,q.* FROM viewer v
                           CROSS JOIN LATERAL recommend(v.uid) q WHERE v.src='demo')
                          SELECT r.uid,count(*) AS n,count(DISTINCT r.mid) AS distinct_n,
                          count(f.mid) AS seen,count(*) FILTER(WHERE r.score NOT BETWEEN -2 AND 2) AS invalid
                          FROM results r LEFT JOIN feedback f ON f.uid=r.uid AND f.mid=r.mid GROUP BY r.uid ORDER BY r.uid"""}
    for n,q in enumerate(nl.CASES,1):items[f'q{n}']=nl.query(q)
    if question:items['custom']=nl.query(question)
    return items
def export(name,query,td):
    return f"COPY ({query}) TO '{path(td/(name+'.csv'))}' WITH (FORMAT csv, HEADER);"
def read(p):
    with p.open(encoding='utf8',newline='') as f:return list(csv.DictReader(f))
def backend(data,statements):
    # -j delimits one input block with a semicolon plus a blank line.
    script='\n\n'.join(statements)+'\n\n'
    run(['postgres','--single','-D',str(data),'-j','-c','listen_addresses=','-c','exit_on_error=on','postgres'],script)

def execute(td,old,items):
    if old is None: old=unpack(td)
    data=td/'data'
    pw=td/'secret'
    pw.write_text(secrets.token_urlsafe(32)+'\n',encoding='ascii')
    run(['initdb','-D',str(data),'-U','film_lab','--no-sync','-E','UTF8','--locale=C',
         '-A','scram-sha-256','--pwfile='+str(pw)])
    pw.unlink()
    statements=['BEGIN;',sql('schema')]
    for table,p,options in inputs(old):
        statements.append(f"COPY {table} FROM '{path(p)}' WITH ({options});")
    if items is None:
        backend(data,statements+[sql('import'),'ANALYZE;',sql('methods'),
                 "INSERT INTO viewer VALUES(-6,'demo','live');",'COMMIT;'])
        return
    # Simulate the original FilmDB baseline using exactly the source-labelled subset.
    statements+=["INSERT INTO film SELECT f.* FROM st_films f JOIN st_sources s USING(mid) WHERE s.src='filmdb';",
                 "INSERT INTO origin SELECT * FROM st_sources WHERE src='filmdb';",
                 export('baseline',"SELECT count(*) AS n FROM film",td)]
    for name in ('first','second'):
        statements += [sql('import'),export(name,sql('audit').rstrip(';'),td)]
    statements+=['ANALYZE;',sql('methods')]
    statements += [export(name,query,td) for name,query in items.items()]
    statements+=['COMMIT;']
    backend(data,statements)
    return {k:read(td/(k+'.csv')) for k in ['baseline','first','second',*items]}

def verify_qa(rows):
    def get(n):
        with (DATA/(n+'.csv')).open(encoding='utf8',newline='') as f:return list(csv.reader(f))
    films={m:int(y) for m,t,y in get('films')}
    countries,genres,cr=get('countries'),get('genres'),get('credits')
    china={m for m,c in countries if c=='China'}
    us={m for m,c in countries if c=='United States'}
    genre=lambda name:{m for m,g in genres if g==name}
    actor={m for m,p,r in cr if p in ('f5037','f16133') and r=='A'}
    director={m for m,p,r in cr if p=='f4437' and r=='D'}
    between=lambda a,b:{m for m,y in films.items() if a<=y<=b}
    newest=china & between(2025,2025)
    recent=china & between(2024,2025)
    def ordered(ids):return sorted(ids,key=lambda m:(films[m],int(m)))
    def group(counts):return [(str(k),str(v)) for k,v in sorted(counts.items())]
    reference=[
        ordered({m for m in china if films[m]==min(map(films.get,china))}),
        ordered(actor & director),ordered({m for m in china if films[m]==max(map(films.get,china))}),
        ordered(newest & genre('Animation')),len(recent),ordered(director),ordered(actor),
        group(Counter(films[m] for m in recent)), group(Counter(g for m,g in genres if m in newest)),
        ordered(newest & genre('Comedy')),len(us & genre('Science Fiction') & between(2012,2012)),
        sorted(group(Counter(c for m,c in countries if films[m]==2017)),key=lambda x:(-int(x[1]),x[0]))[:5],
        ordered(director & between(2010,2015)),len(genre('Drama') & china & between(0,1999))]
    check(len(reference)==len(nl.CASES),"Missing oracle")
    for i,expect in enumerate(reference,1):
        got=rows[f'q{i}']
        if isinstance(expect,int):actual=int(got[0]['total']) if len(got)==1 else None
        elif expect and isinstance(expect[0],tuple):actual=[(r['bucket'],r['total']) for r in got]
        else:actual=[r['mid'] for r in got]
        check(actual==expect,f"Mismatch Q{i} {actual} vs {expect}")
    for s in ['中国最早上映的电影','中国最早的电影是哪部','最早的中国电影']:
        check(nl.query(s)==nl.query(nl.CASES[0]),"Paraphrase")
    for s in ['我会喜欢什么','2026年至2000年电影有哪些','某某导演的电影有哪些','电影有哪些，顺便打分']:
        try: nl.query(s)
        except ValueError: continue
        raise ValueError("Unexpected parse "+s)

def verify(rows):
    a=rows['first'][0]
    check(a==rows['second'][0],"Changed after importing twice")
    check(int(rows['baseline'][0]['n'])==int(a['old'])==9204,"Wrong baseline")
    check(int(a['films'])-9204==int(a['added'])>=1000,"Net additions")
    check(int(a['complete'])==int(a['added']) and int(a['recent_china'])>=2,"Incomplete")
    check(a['repeated_plots']=='0','Repeated plot')
    check(len(rows['integrity'])==5 and all(r['n']==r['distinct_n']=='10' and r['seen']==r['invalid']=='0'
          for r in rows['integrity']),"Bad recommendations")
    for k in ('mixed','positive','negative','cold','two_slots','myth'):
        rr=rows[k]
        check([int(t['pos']) for t in rr]==list(range(1,11)) and len(set(t['mid'] for t in rr))==10,"Ranks "+k)
    check([r['pos'] for r in rows['two_slots'] if r['route']=='plot']==['5','9'],"Check cold slots")
    check([r['pos'] for r in rows['mixed'] if r['route']=='plot']==['5'],"Check default slot")
    check(all(r['route']=='popularity' for r in rows['cold']),"New user")
    coverage=rows['fallback_coverage'][0]
    check(int(coverage['tested'])==int(a['films'])-int(a['vectors'])==int(coverage['valid']),'Missing fallback')
    for k,seed in [('similar_cn','10305'),('similar_hk','6208'),('no_plot','6207'),('sparse','33')]:
        sim=rows[k];vals=[float(t['similarity']) for t in sim]
        check(len(sim)==10 and vals==sorted(vals,reverse=True)
              and seed not in {t['mid'] for t in sim} and len({t['mid'] for t in sim})==len(sim),"Bad similarity")
    verify_qa(rows)
def report(rows,items):
    lines=['# PostgreSQL 执行记录','', '每条查询都在同一份重导两次的独立快照上运行。问题的参考答案由 Python 从输入 CSV 独立计算，比较有序电影 ID、分组及计数。','']
    for i,q in enumerate(nl.CASES,1):
        k=f'q{i}'
        lines+=['## '+str(i)+'　'+q,'','\x60\x60\x60sql',items[k].replace(' WHERE ','\nWHERE ').replace(' ORDER BY ','\nORDER BY ')+';','\x60\x60\x60','']
        record=rows[k]
        if record:
            lines+=['| '+' | '.join(record[0])+' |','| '+' | '.join('---' for _ in record[0])+' |']
            lines+=['| '+' | '.join(x.replace('|','\\|') for x in r.values())+' |' for r in record]
        lines+=['','参考结果核对通过。','']
    (OUT/'自然语言查询.md').write_text('\n'.join(lines),encoding='utf8')
    (OUT/'run.json').write_text(json.dumps(dict(queries=items,results=rows),ensure_ascii=False,indent=2),encoding='utf8')
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--a4',type=Path,help='Override included vector cache with original Assignment 4 CSV')
    p.add_argument('--ask',help='Show a supported Chinese query and its full answer')
    args=p.parse_args()
    old=args.a4/'movie_vectors_mpnet768.csv' if args.a4 else None
    items=seq(args.ask)
    with tempfile.TemporaryDirectory(prefix='filmdb_') as td: rows=execute(Path(td),old,items)
    if not args.ask: print("Audit",rows['first'],rows['integrity'])
    verify(rows)
    if args.ask:
        print(items['custom']+';')
        print(json.dumps(rows['custom'],ensure_ascii=False,indent=2))
    else:
        report(rows,items)
        print(rows['first'][0],len(nl.CASES),'questions passed.')
        print(rows['q1'],rows['q2'])
        print(rows['mixed'][:2])
if __name__=='__main__':main()
