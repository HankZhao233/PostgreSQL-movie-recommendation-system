"""Cross-platform CLI for the local, closed-domain FilmDB model. No question templates are loaded."""
import argparse, csv, json, subprocess, sys
from pathlib import Path

HERE=Path(__file__).resolve().parent
ROOT=HERE.parent
OUT=ROOT/'out'
names=dict(list='列出电影',count='计数',first='最早',last='最新',year='按年份分组',
           country='按国家分组',genre='按类型分组',reject='拒答')
def main():
    ap=argparse.ArgumentParser(description='FilmDB 中文查询。请先将其他打开的实验库会话正常退出。')
    ap.add_argument('questions',nargs='+',help='一个或多个放在引号里的问题')
    ap.add_argument('--mode',choices=['auto','mean','pos','set','cue','hybrid','scope',
                    'qwen','qzero','qfew','qvote','qmean','qlast','qkb','qwen4','qwen4few','qwen4checked'],default='auto')
    ap.add_argument('--raw',action='store_true',help='关闭概率门槛，仍保留条件检查和拒答类别')
    ap.add_argument('--limit',type=int,default=12,help='每题最多显示的结果行数，完整结果保存在 out 目录')
    ns=ap.parse_args()
    if ns.limit<1 or any(not q.strip() or len(q)>100 or not q.isprintable() for q in ns.questions):
        ap.error('请用 1 至 100 个可打印字符提问，显示行数必须大于零。')
    policy='qwen-policy.csv' if ns.mode.startswith('q') else 'policy.csv'
    with (HERE/policy).open(encoding='utf-8-sig',newline='') as f:
        policies={r['method']:r for r in csv.DictReader(f)}
    mode=ns.mode
    if mode in ('auto','qwen'):mode=next(k for k,v in policies.items() if v['winner']=='t')
    tau=float(policies[mode]['tau']) if mode not in ('scope','qkb') and not mode.startswith('qwen4') and not ns.raw else 0.
    items=list(enumerate(ns.questions,1))
    pred={}
    if mode=='qkb':
        from knowledge_vectors import prepare_live
        prepare_live(items)
    elif mode.startswith('qwen4'):
        from qwen4 import ready,predict
        ready()
        for i,q in items:
            _,op,*_=predict(q,mode in ('qwen4few','qwen4checked'))
            pred[i]=(op if op in names else 'reject',None)
    elif mode.startswith('q'):
        from qwen import decisions
        if mode in ('qmean','qlast'):
            from probe import classify
            results,_=classify(items,[mode])
        else:
            from qwen import classify
            results,_,_=classify(items,[mode])
        pred={i:(y,p) for i,_,y,p,_,_ in decisions(items,results)}
    elif mode not in ['cue','scope']:
        from model import predict
        arch='pos' if mode=='hybrid' else mode
        pred={i:(y,p) for i,_,y,p,_,_ in predict(items,[arch],False)}
    OUT.mkdir(exist_ok=True)
    if mode!='qkb':
        with (OUT/'qa4-demo-in.csv').open('w',encoding='utf8',newline='') as f:
            csv.writer(f).writerows([i,q,mode,tau,*pred.get(i,(None,None))] for i,q in items)
    # Only fixed paths go to the launcher. User text travels through CSV into a temp table.
    script={'qkb':'nlq/knowledge_demo.psql','qwen4checked':'nlq/qwen4_checked.psql'}.get(mode,'nlq/demo.psql')
    launcher=([str(ROOT/'pg/open.cmd'),'-Files'] if sys.platform=='win32'
              else ['bash',str(ROOT/'pg/open.sh')])
    run=subprocess.run([*launcher,script],cwd=ROOT,
                       stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    if run.returncode:
        sys.exit(run.stdout.decode('utf8','replace')[-1800:])
    with (OUT/'qa4-demo-out.csv').open(encoding='utf8',newline='') as f:
        rows=list(csv.DictReader(f))
    if [r['q'] for r in rows]!=ns.questions:sys.exit('请关闭并发查询后重试。')
    print('策略',mode,'  单字母选择，无概率门槛' if mode.startswith('qwen4') else f'  拒答阈值 {tau}',
          '  请核对识别出的条件，词表外的条件可能被忽略。')
    for r in rows:
        print('\n'+r['id']+'. '+r['q'])
        if mode=='qkb':
            print('相似问法',r['examples'])
        if r['pred']:print('模型判断',names[r['pred']],f"{float(r['p']):.2%}" if r['p'] else '')
        print('筛选条件',r['x'] or '无法解析')
        if r.get('unknown_region')=='t':print('地区超出可筛选范围。')
        if not r['stmt']:
            print('拒答，未执行电影查询。')
            continue
        print('执行操作',names[r['op']])
        print('SQL\n'+r['stmt']+';')
        ans=json.loads(r['ans'])
        print('结果',len(ans),'行')
        for obj in ans[:ns.limit]:print('  ',json.dumps(obj,ensure_ascii=False))
        if not ans:print('  []')
        if len(ans)>ns.limit:print('  完整结果见 out/qa4-demo-out.csv')
if __name__=='__main__':main()
