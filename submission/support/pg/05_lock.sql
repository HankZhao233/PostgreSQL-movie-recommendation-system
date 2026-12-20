-- 在三个早期窗口全部完成后执行一次。这里没有访问 2015 年的排行榜。
BEGIN;
SET LOCAL search_path=lab,p2,public;
SET LOCAL work_mem='96MB';
-- 分母取该用户所有后续目标好评数（最多十个折扣位置）。
CREATE VIEW lab.gain AS
WITH ideal AS (
 SELECT win,task,uid,count(*) FILTER (WHERE stars>=4) AS relevant
 FROM lab.judgment GROUP BY win,task,uid
), discount AS (
 SELECT k,1.0/(ln(k+1.0)/ln(2.0))::float8 AS d FROM generate_series(1,10) k
), denom AS (
 SELECT k,d,sum(d) OVER(ORDER BY k) AS idcg FROM discount
)
SELECT t.win,p.task,t.pid,t.uid,t.pos,t.mid,t.support,t.aversion,t.weight,
       t.support-t.weight*t.aversion AS net,j.stars,i.relevant,
       CASE WHEN j.stars>=4 THEN r.d ELSE 0 END AS dcg,e.idcg,
       CASE WHEN j.stars<=2 THEN 1 ELSE 0 END AS known_low
FROM lab.top10 t JOIN lab.param p USING(pid)
JOIN ideal i ON (i.win,i.task,i.uid)=(t.win,p.task,t.uid)
LEFT JOIN lab.judgment j ON (j.win,j.task,j.uid,j.mid)=(t.win,p.task,t.uid,t.mid)
JOIN discount r ON r.k=t.pos JOIN denom e ON e.k=least(10,i.relevant)
WHERE p.task IN ('cf','plot');

CREATE VIEW lab.per_user AS
 SELECT win,task,pid,uid,sum(dcg ORDER BY pos)/max(idcg) AS ndcg,
        count(*) FILTER(WHERE dcg>0) AS hits,sum(known_low) AS low,
        max(relevant) AS relevant,array_agg(mid ORDER BY pos) AS slate,
        array_agg(mid ORDER BY mid) AS membership
 FROM lab.gain GROUP BY win,task,pid,uid HAVING count(*)=10;

CREATE TABLE lab.dev AS SELECT * FROM lab.per_user WHERE win IN (2003,2007,2011);
ALTER TABLE lab.dev ADD PRIMARY KEY(win,pid,uid);
DO $$
BEGIN
 IF EXISTS (
   SELECT FROM lab.sizes s JOIN lab.param p USING(task)
   LEFT JOIN (SELECT win,pid,count(*) AS n FROM lab.dev GROUP BY win,pid) d
     ON d.win=s.win AND d.pid=p.pid
   WHERE s.win<2015 AND s.task IN ('cf','plot') AND d.n IS DISTINCT FROM s.users
 ) THEN RAISE EXCEPTION 'Incomplete early windows. Run 05_search.sql first.'; END IF;
END $$;

CREATE TABLE lab.grid AS
WITH fold AS (
 SELECT win,pid,avg(ndcg ORDER BY uid) AS score,sum(low) AS low
 FROM lab.dev GROUP BY win,pid
), macro AS (
 SELECT pid,max(score) FILTER(WHERE win=2003) AS v2003,
        max(score) FILTER(WHERE win=2007) AS v2007,
        max(score) FILTER(WHERE win=2011) AS v2011,
        avg(score ORDER BY win) AS macro_ndcg,sum(low) AS known_low
 FROM fold GROUP BY pid HAVING count(*)=3
)
SELECT p.*,v2003,v2007,v2011,macro_ndcg,known_low,
       row_number() OVER(PARTITION BY signal ORDER BY macro_ndcg DESC,known_low,a,l,b) AS place
FROM lab.param p JOIN macro USING(pid);
ALTER TABLE lab.grid ADD PRIMARY KEY(pid);
CREATE TABLE lab.winners AS SELECT * FROM lab.grid WHERE signal IN ('CF','CC','EE') AND place=1;

-- 先登记后期要比较的方法。相同参数允许多个解释标签，物理排名只计算一次。
INSERT INTO lab.control
WITH wanted AS (
 SELECT v.* FROM lab.winners s CROSS JOIN LATERAL (VALUES
 ('legacy',10,0.5,5),('cosine',0,0,0),('old_positive',10,0,0),('old_fixed',10,0.5,0),
 ('no_alpha',0,0.5,5),('selected',s.a,s.l,s.b),('selected_positive',s.a,0,0),
 ('selected_fixed',s.a,s.l,0),('selected_unsmoothed',0,s.l,s.b),
 ('keep_alpha',10,s.l,s.b),('keep_limit',s.a,0.5,s.b),
 ('keep_scale',s.a,s.l,CASE WHEN s.l=0 THEN 0 ELSE 5 END),('alpha_only',s.a,0.5,5)
 ) v(method,a,l,b) WHERE s.signal='CF'
)
SELECT 'cf',w.method,p.pid FROM wanted w JOIN lab.param p USING(a,l,b) WHERE p.signal='CF' AND p.task='cf';

INSERT INTO lab.control
SELECT DISTINCT ON (kind) 'cf',kind,pid
FROM lab.grid CROSS JOIN LATERAL (SELECT CASE WHEN l=0 THEN 'best_positive'
  WHEN b=0 THEN 'best_fixed' ELSE 'best_dynamic' END AS kind) k
WHERE signal='CF' ORDER BY kind,place;

INSERT INTO lab.control
SELECT 'plot',v.method,p.pid
FROM lab.winners s CROSS JOIN LATERAL (VALUES
 ('legacy',12,0.5),('mean',0,0.5),('selected',s.a,s.l),('no_negative',s.a,0),
 ('unweighted',0,s.l),('keep_beta',12,s.l),('keep_gamma',s.a,0.5)
) v(method,a,l)
JOIN lab.param p ON p.task='plot' AND p.signal='CC' AND p.a=v.a AND p.l=v.l
WHERE s.signal='CC';
INSERT INTO lab.control SELECT 'plot',signal,pid FROM lab.param WHERE task='plot' AND a=12 AND l=0.5;
INSERT INTO lab.control SELECT 'plot','best_'||signal,pid FROM lab.winners WHERE task='plot';
ALTER TABLE lab.control ADD COLUMN locked_at timestamptz DEFAULT transaction_timestamp();
COMMIT;

SELECT signal,a,l,b,round(macro_ndcg::numeric,6) AS validation,known_low FROM lab.winners ORDER BY signal;
SELECT a AS alpha,v2003,v2007,v2011,macro_ndcg,place FROM lab.grid
WHERE signal='CF' AND l=0.5 AND b=5 ORDER BY a;
SELECT task,count(DISTINCT pid) AS review_configs FROM lab.control GROUP BY task;
