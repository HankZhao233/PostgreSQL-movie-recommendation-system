"""Independent answer key. Reads flat tables, never model predictions or generated SQL."""
import json,csv,re,collections
from pathlib import Path
HOME=Path(__file__).resolve().parent
data=HOME.parent/'data'
def read(name):
    with (data/(name+'.csv')).open(encoding='utf8',newline='') as f:yield from csv.reader(f)
country=dict(CN='China',US='United States',JP='Japan',KR='South Korea',UK='United Kingdom',
             FR='France',IN='India',DE='Germany',IT='Italy',HK='Hong Kong',ES='Spain')
def slots(words):
    x={}
    for w in words.split():
        if w in country:x['country']=country[w]
        elif w[0] in 'ad':x['actor' if w[0]=='a' else 'director']=w[1:]
        elif w[0]=='k':x['topn']=int(w[1:])
        elif w[0].isdigit() or w.startswith('.'):
            lo,hi=w.split('..') if '..' in w else (w,w)
            if lo:x['lo']=int(lo)
            if hi:x['hi']=int(hi)
        else:x['genre']=w.replace('_',' ')
    return x
films={int(i):[t,int(y)] for i,t,y in read('films')}
alias=collections.defaultdict(list)
for i,t in read('aliases'):
    if re.search('[一-鿿]',t):alias[int(i)].append(t)
for i,t in alias.items():films[i][0]=min(t)
attrs=collections.defaultdict(lambda:collections.defaultdict(set))
for rel,k in [('countries','country'),('genres','genre')]:
    for i,t in read(rel):attrs[int(i)][k].add(t)
# IDs checked against raw people and credits; the SQL version looks up English names instead.
people={'f5037':'葛优','f16133':'葛优','w9605.3':'葛优','f4437':'冯小刚','f16274':'张艺谋',
        'f10768':'诺兰','f2368':'成龙','w9211.4':'成龙','w9346.2':'成龙','w9502.5':'成龙',
        'f8261':'刘德华','w9502.2':'刘德华','w9669.2':'刘德华','w9696.2':'刘德华'}
for i,p,r in read('credits'):
    if p in people:attrs[int(i)]['actor' if r=='A' else 'director'].add(people[p])
def answer(op,x):
    if op=='reject':return None
    pool=[i for i,(_,y) in films.items() if x.get('lo',-1)<=y<=x.get('hi',9999) and
          all(x[k] in attrs[i][k] for k in ['country','genre','actor','director'] if k in x)]
    if op=='count':return [dict(total=len(pool))]
    if op in ('country','genre','year'):
        cnt=collections.Counter()
        for i in pool:cnt.update([films[i][1]] if op=='year' else attrs[i][op])
        seq=sorted(cnt,key=lambda k:(-cnt[k],k))[:x['topn']] if 'topn' in x else sorted(cnt)
        return [dict(bucket=k,total=cnt[k]) for k in seq]
    if pool and op in ('first','last'):
        year=(min if op=='first' else max)(films[i][1] for i in pool)
        pool=[i for i in pool if films[i][1]==year]
    return [dict(mid=i,title=films[i][0],yr=films[i][1]) for i in sorted(pool,key=lambda m:(films[m][1],m))]
def dump(o):return json.dumps(o,ensure_ascii=False,separators=(',',':'))
if __name__=='__main__':
    lines=[s.split('|') for s in (HOME/'cases.txt').read_text(encoding='utf8').splitlines() if s and not s.startswith('#')]
    assert len({row[3] for row in lines})==len(lines)
    original=list(csv.DictReader((HOME.parent.parent/'evidence/questions.csv').open(encoding='utf-8-sig')))
    with (HOME/'gold.csv').open('w',encoding='utf8',newline='') as f:
        for no,(split,op,words,q) in enumerate(lines,1):
            x=slots(words)
            result=answer(op,x)
            if split=='base':
                assert q==original[no-1]['question']
                if result!=json.loads(original[no-1]['answer']):print('original differs:',no,len(result))
            csv.writer(f).writerow([no,split,q,op,dump(x),dump(result)])
    print(collections.Counter(r[0] for r in lines))
