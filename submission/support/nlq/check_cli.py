"""Exercise the real CLI, compare its 126 answers and test an independent date partition."""
from pathlib import Path
import csv, json, subprocess, sys
from reference import slots,answer

root=Path(__file__).resolve().parent.parent
out=root/'out'
def rows(file):
    with (out/file).open(encoding='utf-8-sig',newline='') as f:return list(csv.DictReader(f))
def run(questions,mode='auto'):
    status=subprocess.run([sys.executable,'-B',str(root/'nlq/ask.py'),'--mode',mode,'--limit','1',*questions],
                     cwd=root,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    if status.returncode:sys.exit(status.stdout.decode('utf8','replace')[-1600:])
    return rows('qa4-demo-out.csv')
if __name__=='__main__':
    qwen='--qwen' in sys.argv
    saved=rows('qa4-qwen-answers.csv' if qwen else 'qa4-answers.csv')
    assert len(saved)==126
    live=run([a['question'] for a in saved],'qwen' if qwen else 'auto')
    for a,b in zip(saved,live,strict=True):
        assert a['question']==b['q'] and json.loads(a['answer'] or 'null')==json.loads(b['ans'] or 'null'),a['id']
    print('126 / 126 live and cached decisions agree, including refusals.')
    if qwen:sys.exit(0)
    probes=[('2012年美国科幻电影有多少部','2012 US Science_Fiction'),
            ('2013年美国科幻电影有多少部','2013 US Science_Fiction')]
    for word,span in [('2000年','2000'),('2000年以前','..1999'),('2000年及以前','..2000'),
                      ('2000年以后','2001..'),('2000年及以后','2000..'),('','')]:
        probes.append((word+'中国剧情电影有多少部',span+' CN Drama'))
    sample=run([q for q,_ in probes])
    with (out/'qa4-boundaries.csv').open('w',encoding='utf8',newline='') as f:
        w=csv.DictWriter(f,fieldnames=sample[0].keys())
        w.writeheader()
        for row,(q,terms) in zip(sample,probes,strict=True):
            x=slots(terms)
            assert row['q']==q and row['op']=='count' and json.loads(row['x'])==x
            assert json.loads(row['ans'])==answer('count',x)
            w.writerow(row)
    assert sample[0]['p']==sample[1]['p']
    _,_,eq,lt,le,gt,ge,all_films=[json.loads(r['ans'])[0]['total'] for r in sample]
    assert lt+eq==le and gt+eq==ge and lt+ge==le+gt==all_films
    print('8 / 8 condition probes agree with CSV. Partition:',lt,eq,gt,all_films)
