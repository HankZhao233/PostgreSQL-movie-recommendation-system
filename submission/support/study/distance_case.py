"""Replay a post-hoc example, including all unseen candidates, from stored pgvector distances."""
import argparse,gzip,json,math,sys,tempfile
from pathlib import Path
from distance_plot import BASE,OUT,REVIEW,PLAN,check,load,load_inputs,cold_split,writecsv,sha
sys.path.insert(0,str(BASE.parent))
import build

UID=491
PAIR=(1033,8642)
def example(out,a4):
    _,log,first,meta,vec=load_inputs(a4,BASE/'ml-latest-small.zip')
    _,warm,cold,_,hist,future,flags=cold_split(log,first,meta,REVIEW-4,REVIEW,REVIEW+4)
    positive=sorted(m for u,m,r in hist if u==UID and r>=4)
    seen={m for u,m,r in hist if u==UID}
    targets=sorted(cold-seen)
    check(flags[UID]['n_neg']==0 and len(positive)==25 and len(targets)==328,'Case no longer comparable')
    check(all(i in targets for i in PAIR),'Selected pair must be unseen')
    check(not any(u==UID and m in PAIR for u,m,r in future),'Case note about absent ratings changed')
    # All data the interactive viewer reads are stored locally. No later judgment is used to rank titles.
    with tempfile.TemporaryDirectory(prefix='filmdb_case_') as work:
        td=Path(work)
        build.execute(td,None,None)
        writecsv(td/'a.csv',((m,) for m in positive))
        writecsv(td/'i.csv',((m,) for m in targets))
        sql="""SELECT t.mid AS i,h.mid AS j,v.vec <=> b.vec AS dc,v.vec <-> b.vec AS de
               FROM target t JOIN embedding v USING(mid) CROSS JOIN anchor h
               JOIN embedding b ON b.mid=h.mid ORDER BY t.mid,h.mid"""
        build.backend(td/'data',['SET search_path=p2,public;','SET jit=off;','CREATE TEMP TABLE target(mid int PRIMARY KEY);',
            'CREATE TEMP TABLE anchor(mid int PRIMARY KEY);',
            f"COPY target FROM '{build.path(td/'i.csv')}' WITH (FORMAT csv);",
            f"COPY anchor FROM '{build.path(td/'a.csv')}' WITH (FORMAT csv);",build.export('pairs',sql,td)])
        rows=build.read(td/'pairs.csv')
    check(len(rows)==len(positive)*len(targets),'Incomplete case data')
    dist={(int(r['i']),int(r['j'])):[float(r['dc']),float(r['de'])] for r in rows}
    return dict(uid=UID,pair=PAIR,anchors=positive,items=targets,titles={str(m):meta[m]['title'] for m in targets+positive},
                pairs=[[dist[i,j] for j in positive] for i in targets],reference=sha(out/f'slates-{REVIEW}.json.gz'))

def rank(case,tag,beta):
    def convert(code,a,b):
        return {'C':1-a,'E':1-b,'Q':1-0.5*b*b}[code]
    result=[]
    for i,history in zip(case['items'],case['pairs']):
        exp=[math.exp(beta*(convert(tag[0],a,b)-1)) for a,b in history]
        s=sum(w*convert(tag[1],a,b) for w,(a,b) in zip(exp,history))/sum(exp)
        best=exp.index(max(exp))
        result.append((i,s,case['anchors'][best],exp[best]/sum(exp)))
    return sorted(result,key=lambda r:(-round(r[1],9),r[0]))

def validate(case,out):
    path=out/f'slates-{REVIEW}.json.gz'
    check(case['reference']==sha(path),'Stale case')
    d=load(path)
    check(len(set(case['anchors']))==25 and len(set(case['items']))==328 and not set(case['items'])&set(case['anchors']),'Overlap or missing item')
    check(all(len(x)==25 for x in case['pairs']) and len(case['pairs'])==328,'Expected every distance')
    result=[]
    for k,(tag,beta,gamma) in enumerate(d['params']):
        top=rank(case,tag,beta)[:10]
        check([x[0] for x in top]==d['top'][str(UID)][k],'Rank differs from the SQL trial')
        errors=[abs(v[1]-c[0]) for v,c in zip(top,d['components'][str(UID)][k])]
        check(max(errors)<1e-11,'SQL score mismatch')
        result.append(dict(tag=tag,beta=beta,max_abs_error=max(errors),pair=[t for t in top if t[0] in PAIR]))
    return result

def render(case,out):
    source=(BASE/'distance_view.html.in').read_text(encoding='utf8')
    check(source.count('/*DATA*/')==1,'Viewer data insertion point')
    payload=json.dumps(case,ensure_ascii=False,separators=(',',':')).replace('<',r'\u003c')
    return source.replace('/*DATA*/',payload)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',type=Path,default=OUT)
    parser.add_argument('--a4',type=Path,default=Path.home()/'Desktop/DB assignment')
    parser.add_argument('--rebuild',action='store_true',help='Recreate distances using PostgreSQL and Assignment 4')
    parser.add_argument('--check',action='store_true')
    args=parser.parse_args()
    path=args.out/'case.json.gz'
    if args.rebuild:
        case=example(args.out,args.a4)
        validate(case,args.out)
        path.write_bytes(gzip.compress(json.dumps(case,ensure_ascii=False,separators=(',',':')).encode(),mtime=0))
    case=load(path)
    tests=validate(case,args.out)
    for x in tests:print(x)
    page=args.out/'distance.html'
    if args.check:
        check(page.read_text(encoding='utf8')==render(case,args.out),'Viewer out of date')
    else:
        page.write_text(render(case,args.out),encoding='utf8')
if __name__=='__main__':main()
