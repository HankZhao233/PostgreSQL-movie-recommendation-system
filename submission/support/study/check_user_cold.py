import csv, pathlib, zipfile, io, math, datetime, numpy as np, collections
from pathlib import Path
def rows(f):return list(csv.DictReader(open(f,encoding="utf-8-sig")))
# Run from Project2-report. Optionally pass support/out after a SQL rerun.
import sys
d=Path(sys.argv[1] if len(sys.argv)>1 else 'evidence')
def cold(s):return rows(d/('user-cold-'+s+'.csv'))
m={int(v):int(k) for k,t,v in csv.reader(open('support/data/sources.csv',encoding='utf8')) if t=='movielens'}

yr={int(k):int(y) for k,t,y in csv.reader(open('support/data/films.csv',encoding='utf8')) if int(k) in m.values()}
z=zipfile.ZipFile('support/study/ml-latest-small.zip')
def raw(s):return list(csv.DictReader(io.TextIOWrapper(z.open('ml-latest-small/'+s+'.csv'),encoding='utf-8-sig')))
for r in raw('movies'):
 k=m.get(int(r['movieId']))
 if k: yr[k]=max(yr[k],int(r['title'].rstrip()[-5:-1]))
train=collections.defaultdict(list); user=collections.defaultdict(list); prior=set()
for r in raw('ratings'):
 u=int(r['userId']);k=m.get(int(r['movieId']));t=int(r['timestamp']);a=float(r['rating'])
 if t<1420070400:
  prior.add(u)
  if k and yr[k]<2015:train[k].append((u,a))
 elif k: user[u].append((t,k,a))
ids=np.array(sorted(train));assert len(ids)==3184
ix={k:i for i,k in enumerate(ids)}
b=np.zeros((len(ids),611));v=np.array([len(train[k]) for k in ids])
for i,k in enumerate(ids):
 for u,a in train[k]:b[i,u]=int(a>=4)
n=b.sum(axis=1)
def top(score,seen=()):
 return [j for j in np.lexsort((ids,-n,-score)) if j not in seen][:10]
S={};zero={}
for method,score in [('likes',n),('rate',n/v),('smooth',(n+20*n.sum()/v.sum())/(v+20))]:
 zero[method]=top(score)
 assert [int(r['mid']) for r in cold('start') if r['method']==method]==list(ids[zero[method]])
L=collections.defaultdict(list)
for r in cold('lists'):L[int(r['uid']),int(r['k']),r['method']].append(int(r['mid']))
for r in cold('scores'):S[int(r['uid']),int(r['k']),r['method']]=r
def verify(u,k,method,order,y):
 if max(y.values())<4:
  if method in ('cf','pop'):assert list(ids[order])==L.pop((u,k,method))
  return
 r=S.pop((u,k,method));rel=sum(a>=4 for a in y.values())
 hit=[i for i,j in enumerate(order) if y.get(j,3)>=4]
 val=sum(1/math.log2(i+2) for i in hit)/sum(1/math.log2(i+2) for i in range(min(rel,10)))
 assert abs(val-float(r['ndcg']))<1e-12 and len(hit)==int(r['hits']) and int(r['low'])==sum(y.get(j,3)<=2 for j in order)
 if method in ('cf','pop'): assert list(ids[order])==L.pop((u,k,method))
N=[];dims=[1,3,5,10,20]
sim=(b@b.T)/np.sqrt(np.outer(n+10,n+10))
for u in set(user)-prior:
 a=sorted((t,ix[k],s) for t,k,s in user[u] if k in ix)
 if not a:continue
 if max(s for t,j,s in a)>=4:
  for method,order in zero.items():verify(u,0,method,order,{j:s for t,j,s in a})
 split=a[len(a)*7//10][0]
 h=[(j,s) for t,j,s in a if t<split];y={j:s for t,j,s in a if t>=split}
 if len(h)<20 or any(a[k-1][0]==a[k][0] for k in dims):continue
 if max(y.values())>=4:N.append(len(h))
 allseen={j for j,s in h}
 for k in [0,*dims,9999]:
  seen={j for j,s in h[:k]};p=[j for j,s in h[:k] if s>=4];q=[j for j,s in h[:k] if s<=2]
  score=np.round(sim[p].sum(axis=0)/max(1,len(p))-.5*sim[q].sum(axis=0)/(len(q)+5),9)
  for method,order in [('cf',top(score,seen)),('pop',top(n,seen)),('fixed',top(score,allseen))]: verify(u,k,method,order,y)
assert not S and not L
print('checked all 2361 scores and 13300 ranks. n, min, median, max',len(N),min(N),np.median(N),max(N))
print('same_day',sum(r['same_day']=='t' for r in cold('eligibility') if int(r['n_prior'])>=20 and r['target']=='t' and r['tied']=='f'))
