-- 只使用 05_lock 预留的参数。先写出榜单，随后关联后段评分。
CALL lab.rank_window(2015,'cf');
CALL lab.rank_window(2015,'plot');
BEGIN;
SET LOCAL search_path=lab,p2,public;
SET LOCAL work_mem='96MB';
CREATE TABLE lab.review AS SELECT * FROM lab.per_user WHERE win=2015;
ALTER TABLE lab.review ADD PRIMARY KEY(pid,uid);
DO $$
BEGIN
 IF EXISTS (SELECT FROM lab.control c JOIN lab.sizes s USING(task)
    LEFT JOIN (SELECT pid,count(*) AS n FROM lab.review GROUP BY pid) z USING(pid)
    WHERE s.win=2015 AND z.n IS DISTINCT FROM s.users)
 OR EXISTS (SELECT FROM lab.dev d JOIN lab.review r ON r.uid=d.uid AND r.task=d.task)
 THEN RAISE EXCEPTION 'Incomplete or overlapping cohorts'; END IF;
END $$;
CREATE VIEW lab.methods AS
WITH scores AS (
 SELECT pid,count(*) AS users,avg(ndcg) AS ndcg,count(*) FILTER(WHERE hits>0) AS hit_users,
        sum(low) AS known_low,avg(hits::float8/relevant) AS recall
 FROM lab.review GROUP BY pid
), covered AS (
 SELECT pid,count(DISTINCT mid) AS coverage
 FROM lab.top10 WHERE win=2015 GROUP BY pid
)
SELECT c.task,c.method,c.pid,g.signal,g.a,g.l,g.b,g.macro_ndcg AS validation,
       s.users,s.ndcg,s.hit_users,s.known_low,s.recall,x.coverage
FROM lab.control c JOIN lab.grid g USING(pid) JOIN scores s USING(pid) JOIN covered x USING(pid);
COMMIT;

-- E6 的手算题。未观测评分显示为 NULL，低分与未知分开。
SELECT c.method,g.pos,g.mid,g.stars,g.dcg,g.idcg,g.relevant
FROM lab.control c JOIN lab.gain g USING(pid)
WHERE c.task='cf' AND g.win=2015 AND g.uid=76 AND c.method IN ('old_positive','legacy')
ORDER BY c.method,g.pos;
SELECT c.method,r.uid,r.ndcg,r.hits,r.low
FROM lab.review r JOIN lab.control c USING(pid)
WHERE c.task='cf' AND r.uid=76 AND c.method IN ('old_positive','legacy');
SELECT task,method,signal,a,l,b,round(ndcg::numeric,6) AS ndcg,hit_users,known_low,coverage
FROM lab.methods WHERE method IN ('legacy','selected','cosine','old_positive','old_fixed','best_fixed','mean','no_negative')
ORDER BY task,method;
