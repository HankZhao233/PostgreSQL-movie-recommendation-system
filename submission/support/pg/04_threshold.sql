-- E4 用原始群体好评计算候选 i 与三条反馈 j 的人数。
CREATE OR REPLACE VIEW lab.pairs AS
WITH liked AS (
 SELECT f.uid,f.mid FROM p2.feedback f JOIN p2.viewer v USING(uid)
 WHERE v.src='movielens' AND f.sign=1 AND f.mid IN (2570,1017,97,1037,1026)
), examples AS (
 SELECT i,j FROM (VALUES (2570),(1017)) c(i) CROSS JOIN (VALUES (97),(1037),(1026)) h(j)
)
SELECT i,j,(SELECT count(*) FROM liked WHERE mid=i) AS n_i,
       (SELECT count(*) FROM liked WHERE mid=j) AS n_j,
       (SELECT count(*) FROM liked a JOIN liked b USING(uid) WHERE a.mid=i AND b.mid=j) AS n_ij
FROM examples;
SELECT * FROM lab.pairs ORDER BY i DESC,j;

-- 改动 alpha 做单因素对照。平均正向和负向相似度分别作为 A、B。
CREATE OR REPLACE VIEW lab.crossing AS
WITH sim AS (
 SELECT i,j,alpha,coalesce(n_ij/nullif(sqrt((n_i+alpha::float8)*(n_j+alpha::float8)),0),0) AS s
 FROM lab.pairs CROSS JOIN unnest(ARRAY[0,1,2,5,10,20,50,100]) alpha
), parts AS (
 SELECT alpha,i,avg(s) FILTER(WHERE j IN (97,1037)) AS a,
        avg(s) FILTER(WHERE j=1026) AS b FROM sim GROUP BY alpha,i
), both_films AS (
 SELECT f.alpha,f.a AS a_f,d.a AS a_d,f.b AS b_f,d.b AS b_d,
        (f.a-d.a)/nullif(f.b-d.b,0) AS lambda_star
 FROM parts f JOIN parts d USING(alpha) WHERE f.i=2570 AND d.i=1017
)
SELECT *,0.5/nullif(lambda_star,0)-1 AS b_star_at_l05_m1 FROM both_films;
SELECT * FROM lab.crossing ORDER BY alpha;

-- 固定一条差评，把手算的临界点与实际 SQL 名次对照。
WITH trials(l,b) AS (VALUES (0.029::float8,0),(0.030,0),(0.5,16),(0.5,17),(0.5,5))
SELECT l,b,l/(1+b) AS lambda,r.pos,r.mid,r.title,r.support,r.penalty,r.score,
       abs(r.score-CASE r.mid WHEN 2570 THEN a_f-l/(1+b)*b_f ELSE a_d-l/(1+b)*b_d END) AS abs_error
FROM trials CROSS JOIN lab.crossing x
CROSS JOIN LATERAL p2.recommend(-1,1,x.alpha,l,b) r
WHERE x.alpha=10 AND r.mid IN (2570,1017)
ORDER BY l,b,r.pos;

-- 差评条数增加时，比较两组上限与半饱和参数。
SELECT m,0.5*m/(m+5) AS legacy,0.75*m/(m+20) AS candidate
FROM generate_series(0,40) m ORDER BY m;
