-- 可选。只从三个早期窗口的逐人指标中重抽；每次在各窗内抽回原人数。
-- 同一窗口/任务，各配置共用一套样本。每窗按 1/3 计权。
BEGIN;
SET LOCAL work_mem='96MB';
SET LOCAL max_parallel_workers_per_gather=0;
CREATE TEMP TABLE boot_users ON COMMIT DROP AS
 SELECT task,win,uid,row_number() OVER(PARTITION BY task,win ORDER BY uid)::int AS idx,
 count(*) OVER(PARTITION BY task,win)::int AS n
 FROM lab.cohort WHERE win<2015 AND task IN ('cf','plot');
CREATE TEMP TABLE boot_values ON COMMIT DROP AS
 SELECT g.signal,u.win,u.idx,u.n,d.pid,d.ndcg,d.low
 FROM lab.dev d JOIN lab.grid g USING(pid)
 JOIN boot_users u ON u.task=d.task AND u.win=d.win AND u.uid=d.uid
 WHERE g.signal IN ('CF','CC') AND (d.ndcg>0 OR d.low>0);
ANALYZE boot_values;
CREATE TABLE lab.reselected(signal text,trial int,pid int,PRIMARY KEY(signal,trial));
DO $$
DECLARE first_draw int;
BEGIN
 FOR first_draw IN 1..5000 BY 100 LOOP
  INSERT INTO lab.reselected
  WITH windows AS (
   SELECT DISTINCT CASE task WHEN 'cf' THEN 'CF' ELSE 'CC' END AS signal,win,n FROM boot_users
  ), draws AS MATERIALIZED (
   SELECT signal,win,r AS trial,1+((hashtextextended(win||'/'||r||'/'||k,20261215)
             & 2147483647) % n)::int AS idx,count(*) AS multiplicity
   FROM windows CROSS JOIN generate_series(first_draw,first_draw+99) r CROSS JOIN LATERAL generate_series(1,n) k
   GROUP BY 1,2,3,4
  ), totals AS (
   SELECT a.signal,a.trial,v.pid,sum(v.ndcg*a.multiplicity/v.n)/3 AS macro_ndcg,
          sum(v.low*a.multiplicity) AS known_low
   FROM draws a JOIN boot_values v USING(signal,win,idx)
   GROUP BY a.signal,a.trial,v.pid
  )
  SELECT DISTINCT ON (g.signal,r.trial) g.signal,r.trial,g.pid
  FROM lab.grid g CROSS JOIN generate_series(first_draw,first_draw+99) r(trial)
  LEFT JOIN totals s ON s.pid=g.pid AND s.trial=r.trial AND s.signal=g.signal
  WHERE g.signal IN ('CF','CC')
  ORDER BY g.signal,r.trial,coalesce(s.macro_ndcg,0) DESC,coalesce(s.known_low,0),g.a,g.l,g.b;
  IF (first_draw+99)%500=0 THEN RAISE NOTICE 'Draws per task: %',first_draw+99; END IF;
 END LOOP;
END $$;
CREATE VIEW lab.stability AS
 SELECT g.*,count(r.trial) AS wins,
        sum(count(r.trial)) OVER(PARTITION BY g.signal,g.a) AS marginal_wins_a
 FROM lab.grid g LEFT JOIN lab.reselected r USING(pid)
 WHERE g.signal IN ('CF','CC')
 GROUP BY g.pid;
COMMIT;
SELECT signal,a,l,b,place,wins,marginal_wins_a FROM lab.stability WHERE place=1;
SELECT signal,sum(wins) AS total FROM lab.stability GROUP BY signal;
