"""Trace the crossover from raw likes and compare with live SQL results, including boundary cases."""
import csv, json, math, sys, tempfile
from pathlib import Path
from collections import defaultdict
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import build

def run():
    old=json.loads((build.BASE/'study/plan.json').read_text(encoding='utf8'))
    selected=json.loads((build.BASE/'study/calibration/locked.json').read_text(encoding='utf8'))
    likes=defaultdict(set)
    with (build.DATA/'ratings.csv').open(encoding='utf8',newline='') as f:
        for u,m,r in csv.reader(f):
            if int(r)==1:likes[int(m)].add(int(u))
    pair=[2570,1017];anchors=[97,1037,1026]
    rows={i:{j:len(likes[i]&likes[j]) for j in anchors} for i in pair}
    def calc(alpha,i,j):
        denom=math.sqrt((len(likes[i])+alpha)*(len(likes[j])+alpha))
        return rows[i][j]/denom if denom else 0
    def account(alpha):
        a,b=pair
        scores={i:dict(P=(calc(alpha,i,97)+calc(alpha,i,1037))/2,N=calc(alpha,i,1026)) for i in pair}
        dp=scores[a]['P']-scores[b]['P']
        dn=scores[a]['N']-scores[b]['N']
        return dict(terms=scores,deltaP=dp,deltaN=dn,crossing=dp/dn)
    traces={a:account(a) for a in old['alpha']}
    cases={'neutral':(-4,10,.5,5),'base':(-1,10,.5,5),'milder':(-1,10,.5,20),'more_alpha':(-1,20,.5,5),
            'cosine':(-1,0,0,0),'constant':(-1,10,.5,0),'none':(-4,0,.5,0),
            'left':(-1,10,.029,0),'right':(-1,10,.030,0),
            'selected':(-1,*selected['cf']['winner'],*selected['plot']['winner'])}
    sql={k:'SELECT * FROM recommend('+','.join(map(str,[u,1,*z]))+')' for k,(u,*z) in cases.items()}
    with tempfile.TemporaryDirectory(prefix='pair_case_') as folder:
        td=Path(folder)
        build.execute(td,None,None)
        build.backend(td/'data',['SET search_path=p2,public;','SET jit=off;']+
                      [build.export(k,stmt,td) for k,stmt in sql.items()])
        results={k:build.read(td/(k+'.csv')) for k in sql}
    for k,(u,a,L,b,*_) in cases.items():
        group=results[k]
        build.check(len(set(int(t['mid']) for t in group))==10,'Missing results')
        for r in group:
            i=int(r['mid'])
            if i not in pair:continue
            t=traces[a]['terms'][i]
            w=L/(1+b) if u==-1 else 0
            build.check(abs(float(r['support'])-t['P'])<1e-12 and abs(float(r['penalty'])-w*t['N'])<1e-12,'Mismatch '+k)
        print(k,[(r['mid'],r['pos'],round(float(r['score']),6)) for r in group if int(r['mid']) in pair])
    def before(k):return [int(r['mid']) for r in results[k] if int(r['mid']) in pair]
    for k in ['neutral','milder','more_alpha','left']:build.check(before(k)==pair,'Expected original order '+k)
    for k in ['base','right']:build.check(before(k)==pair[::-1],'Expected reversal '+k)
    result=dict(likes={i:len(likes[i]) for i in pair+anchors},joints=rows,trace=traces,queries=sql,results=results)
    (build.OUT/'pair.json').write_text(json.dumps(result,indent=2,ensure_ascii=False),encoding='utf8')
if __name__=='__main__':run()
