"""Independent, local Qwen4 prompt comparison for FilmDB. Never sends gold data."""
import argparse, csv, json, time, hashlib, http.client
from pathlib import Path
from qwen4 import LABELS, LETTERS, PORT, questions, prompt

ROOT=Path(__file__).resolve().parent.parent
HERE=ROOT/'nlq'
OUT=ROOT/'out'
PREFIX=(HERE/'qwen4-contract.txt').read_text(encoding='utf-8-sig').strip()

def query(method, q):
    if method=='eight':
        return prompt(q, True)
    return PREFIX+'\n问句：'+q+'\n答案：'

def api(port,path,body=None):
    c=http.client.HTTPConnection('127.0.0.1',port,timeout=180)
    try:
        c.request('GET' if body is None else 'POST',path,None if body is None else json.dumps(body,ensure_ascii=False).encode(),{'Content-Type':'application/json'})
        r=c.getresponse()
        data=r.read()
        if r.status!=200:raise RuntimeError(f'Local Basalt returned {r.status}: {data[:160]!r}')
        return json.loads(data)
    finally:
        c.close()

def predict(port,method,q):
    p=query(method,q)
    start=time.perf_counter()
    data=api(port,'/v1/chat/completions',dict(model='qwen4',messages=[dict(role='user',content=p)],temperature=0,reasoning_effort='none',max_tokens=1,stream=False))
    ms=round(1000*(time.perf_counter()-start),2)
    letter=(data['choices'][0]['message']['content'] or '').strip()
    op=LABELS[LETTERS.index(letter)] if len(letter)==1 and letter in LETTERS else 'invalid'
    return [letter,op,ms,data.get('usage',{}).get('prompt_tokens'),hashlib.sha256(p.encode()).hexdigest()]

def supplement():
    return [s.split('|',2) for s in (HERE/'qwen4-new.txt').read_text(encoding='utf-8-sig').splitlines() if s.strip()]

def keys():
    from reference import slots,answer,dump
    with (OUT/'q4-new-key.csv').open('w',encoding='utf8',newline='') as f:
        w=csv.writer(f)
        for i,(op,words,q) in enumerate(supplement(),1):
            x=slots(words)
            w.writerow([i,'new',q,op,dump(x),dump(answer(op,x))])

def run(port,method):
    extra=[('new',i,q) for i,(_,_,q) in enumerate(supplement(),1)]
    tasks=list(questions())+extra
    assert len(tasks)==210 and len(set(q for g,i,q in tasks))==len(tasks)
    state=api(port,'/health')
    if state.get('service')!='basalt' or state.get('model')!='qwen4' or not state.get('loaded'):
        raise SystemExit('Load the original qwen4 in local Basalt first.')
    out=OUT/f'q4-{method}.csv'
    done=[]
    if out.exists():
        with out.open(encoding='utf8',newline='') as f:
            for r in csv.DictReader(f):
                done.append((r['section'],int(r['id']),r['question']))
                if r['digest']!=hashlib.sha256(query(method,r['question']).encode()).hexdigest():
                    raise ValueError('Prompt changed, use a fresh output directory.')
    if done!=tasks[:len(done)]:raise ValueError('Cache does not match the input.')
    with out.open('a',encoding='utf8',newline='') as f:
        w=csv.writer(f)
        if not done:w.writerow('section id question letter intent ms tokens digest'.split())
        for j,(g,i,q) in enumerate(tasks[len(done):],len(done)+1):
            w.writerow([g,i,q,*predict(port,method,q)])
            f.flush()
            if j in (1,14,56,126,174,210) or j%25==0:print(method,j,'/',len(tasks),flush=True)

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('method',choices=['contract','eight','keys'])
    p.add_argument('--port',type=int,default=PORT)
    args=p.parse_args()
    OUT.mkdir(exist_ok=True)
    if args.method=='keys':keys()
    else:run(args.port,args.method)
