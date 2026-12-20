"""Check independent evidence and reproduce paired comparisons using the standard library."""
from pathlib import Path
import csv,json,math
ROOT=Path(__file__).resolve().parent.parent
def read(path):
    with path.open(encoding='utf-8-sig',newline='') as f:return list(csv.DictReader(f))
def rows(name):return read(ROOT/'out'/f'qa4-{name}.csv')
def validate():
    originals=rows('original')
    saved=read(ROOT.parent/'evidence/questions.csv')
    assert len(originals)==len(saved)==14
    assert all(r['qid']==s['qid'] and json.loads(r['answer'])==json.loads(s['answer']) for r,s in zip(originals,saved))
    assert sum(len(json.loads(r['answer'])) for r in originals)==52
    evidence=rows('results')
    def batch(method,split='test',mode='tuned'):
        return {int(r['id']):r for r in evidence if (r['method'],r['split'],r['mode'])==(method,split,mode)}
    assert [i for i,r in batch('legacy','base').items() if r['correct']=='f']==[7]
    actors=rows('actors')
    assert [r['mid'] for r in actors if r['prior']=='f']==['9605']
    assert len(set(r['mid'] for r in actors))==10
    chosen=[r for r in rows('policy') if r['winner']=='t']
    assert len(chosen)==1
    method=chosen[0]['method']
    actual=rows('answers')
    with (ROOT/'nlq/gold.csv').open(encoding='utf8',newline='') as f:gold=list(csv.reader(f))
    assert len(actual)==len(gold)==126
    for r,g in zip(actual,gold):
        assert r['id']==g[0] and r['question']==g[2] and r['method']==method
        assert (json.loads(r['answer'] or 'null')==json.loads(g[-1]))==(r['correct']=='t')
    a=batch(method)
    assert len(a)==70
    for r in evidence:
        assert (r['accepted']=='t')==bool(r['sql'])
        if r['target']!='reject' and r['method']!='legacy':
            assert r['parsed']==r['slots']
            assert r['structure']==r['ok']
    with (ROOT/'out/qa4-paired.csv').open('w',encoding='utf8',newline='') as f:
        w=csv.writer(f)
        w.writerow(['selected','alternative','both','win','loss','neither','two_sided_p'])
        for b in ('legacy','cue','mean','set','pos','hybrid'):
            if b==method:continue
            other=batch(b)
            def count(u,v):return sum(a[i]['correct']==u and other[i]['correct']==v for i in a)
            win,loss=count('t','f'),count('f','t')
            n=win+loss
            p=min(1,2*sum(math.comb(n,k) for k in range(min(win,loss)+1))/2**n)
            w.writerow([method,b,count('t','t'),win,loss,count('f','f'),p])
            print(method,b,win,loss,round(p,5))
    with (ROOT/'out/qa4-intent.csv').open('w',encoding='utf8',newline='') as f:
        w=csv.writer(f)
        w.writerow(['method','target','n','correct','wrong','miss'])
        for m in ('legacy','cue','mean','set','pos','hybrid'):
            rs=batch(m)
            for t in dict.fromkeys(r['target'] for r in rs.values()):
                seq=[r for r in rs.values() if r['target']==t]
                w.writerow([m,t,len(seq),*[sum(r[k]=='t' for r in seq) for k in ('correct','wrong','miss')]])
    threshold=[r for r in a.values() if r['accepted']=='t' and float(r['probability'] or 0)>=.95]
    print('p >= 0.95:',len(threshold),'errors:',[r['id'] for r in threshold if r['wrong']=='t'])
    assert len(rows('order-rows'))==8*48
    assert all(r['fields_match']=='t' for r in rows('order-rows'))
    print('PASS: 14 archived answers, 126 reference evaluations, 70 paired decisions and 384 order trials.')
def qwen_check():
    base=rows('answers')
    chosen=rows('qwen-answers')
    assert len(chosen)==len(base)==126
    with (ROOT/'nlq/gold.csv').open(encoding='utf8',newline='') as f:gold=list(csv.reader(f))
    pairs={}
    for i,(a,b,g) in enumerate(zip(base,chosen,gold,strict=True),1):
        assert a['id']==b['id']==g[0] and b['question']==g[2]
        assert (json.loads(b['answer'] or 'null')==json.loads(g[-1]))==(b['correct']=='t')
        if g[1]=='test':
            key=a['correct'],b['correct']
            pairs[key]=pairs.get(key,0)+1
    assert len(rows('qwen-results'))==126*5*2
    print('70 decisions (default,Qwen)',pairs)
    print('Qwen changed when labels were permuted:',sum(r['split']=='test' and int(r['distinct_ops'])>1 for r in rows('qwen-changes')))
    from reference import slots,answer
    for r in rows('qwen-bounds'):
        assert r['id']=='63'
        x=slots('2012..'+r['hi']+' FR Romance')
        assert json.loads(r['ans'])==answer(r['op'],x)
        print(r['op'],r['hi'],r['n'])
    print('PASS: Qwen decisions and counterfactual queries.')
if __name__=='__main__':
    import sys
    validate()
    if '--qwen' in sys.argv:qwen_check()
