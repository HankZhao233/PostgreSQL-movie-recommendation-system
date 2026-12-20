"""Qwen4 via a local Basalt server. Standard library only. No free-form SQL."""
import argparse
import csv
import http.client
import json
import os
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
PORT = int(os.environ.get('FILMDB_BASALT_PORT','18080'))
LABELS = 'list count first last year genre country reject'.split()
OPS = ['列出片名、作品或清单','求电影总数','求最早上映的电影','求最新或最晚上映的电影',
       '按年份分组统计数量或排名','按类型分组统计数量或排名','按国家分组统计数量或排名',
       '无法回答或不属于这些电影检索操作']
LETTERS = 'ABCDEFGH'
EXAMPLES = ['请列出美国动画影片','法国喜剧电影有多少部','最早的日本电影','最新的英国电影',
            '韩国电影每年各有多少部','美国电影每种类型各有多少部','剧情电影各国各有多少部','动作电影平均分多少']
HEADER = ['group_id','id','question','letter','intent','elapsed_ms','input_tokens','output_tokens']

def prompt(q,few=False):
    text = '判断电影数据库问句要做的操作。只能回答一个大写英文字母，不解释。\n'
    text += '\n'.join(c+' '+op for c,op in zip(LETTERS,OPS))
    if few:
        text += '\n示例\n'+'\n'.join(s+' → '+c for c,s in zip(LETTERS,EXAMPLES))
    return text+'\n问句：'+q+'\n答案：'

def api(path, data=None):
    conn = http.client.HTTPConnection('127.0.0.1',PORT,timeout=180)
    try:
        body = json.dumps(data,ensure_ascii=False).encode() if data is not None else None
        conn.request('POST' if data is not None else 'GET',path,body,{'Content-Type':'application/json'})
        res = conn.getresponse()
        raw = res.read()
        if res.status != 200:raise RuntimeError(f'Basalt {res.status}: {raw[:200]}')
        return json.loads(raw)
    except OSError as e:
        raise SystemExit(f'无法连接 127.0.0.1:{PORT}，请先启动本机 Qwen4。'+str(e)) from e
    finally:
        conn.close()

def ready():
    h = api('/health')
    if h.get('service')!='basalt' or h.get('model')!='qwen4':
        raise SystemExit('目标服务应为本机 Basalt，模型别名 qwen4。')
    if not h.get('loaded') and not h.get('loading'):
        api('/v1/load',{'model':'qwen4'})
    for _ in range(120):
        if api('/health').get('loaded'):return
        time.sleep(1)
    raise SystemExit('模型加载超时。')

def predict(q,few=False):
    start = time.perf_counter()
    res = api('/v1/chat/completions',dict(model='qwen4',messages=[dict(role='user',content=prompt(q,few))],
              temperature=0,reasoning_effort='none',max_tokens=1,stream=False))
    ms = round(1000*(time.perf_counter()-start),2)
    letter = (res['choices'][0]['message']['content'] or '').strip()
    op = LABELS[LETTERS.index(letter)] if len(letter)==1 and letter in LETTERS else 'invalid'
    usage = res.get('usage',{})
    return letter,op,ms,usage.get('prompt_tokens'),usage.get('completion_tokens')

def questions():
    with (HERE/'cases.txt').open(encoding='utf8') as f:
        for i,line in enumerate((x for x in f if x.strip() and not x.startswith('#')),1):
            yield 'main',i,line.rstrip('\r\n').split('|',3)[3]
    # The same 48 prompts are present for every configuration. Read one copy only.
    with (HERE/'order-scores.csv').open(encoding='utf8',newline='') as f:
        for row in csv.reader(f):
            if row[:2]==['set','frozen']:yield 'order',int(row[2]),row[3]

def experiment(few=False):
    tasks=list(questions())
    assert len(tasks)==174 and len(set(tasks))==174
    outfile=HERE.parent/'out'/('qa4-qwen4-few-live.csv' if few else 'qa4-qwen4-live.csv')
    outfile.parent.mkdir(exist_ok=True)
    done=[]
    if outfile.exists():
        with outfile.open(encoding='utf8',newline='') as f:
            done=[(r['group_id'],int(r['id']),r['question']) for r in csv.DictReader(f)]
        if done!=tasks[:len(done)]:raise SystemExit('缓存与本批题目不同，请另存旧记录。')
    if len(done)==len(tasks):print('Already complete:',outfile);return
    ready()
    with outfile.open('a',encoding='utf8',newline='') as f:
        w=csv.writer(f)
        if f.tell()==0:w.writerow(HEADER)
        for j,(g,i,q) in enumerate(tasks[len(done):],len(done)+1):
            row=predict(q,few)
            w.writerow([g,i,q,*row])
            f.flush()
            if j<=3 or j%10==0 or j==174:print(j,g,i,row,flush=True)
if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--few',action='store_true')
    experiment(parser.parse_args().few)
