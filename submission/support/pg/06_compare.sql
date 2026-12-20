-- 每个用户先取两方案的差，再按用户配对重抽。固定散列输入使同版本 PostgreSQL 可重复。
-- 不复用 NumPy 的随机流，有限次重抽的区间端点允许不同。
CREATE OR REPLACE FUNCTION lab.paired_ci(d float8[], draws int DEFAULT 5000)
RETURNS float8[] LANGUAGE sql IMMUTABLE STRICT AS $$
 WITH samples AS (
   SELECT r,avg(d[1+((hashtextextended(r::text||'/'||k::text,20261215)
         & 2147483647) % cardinality(d))::int]) AS delta
   FROM generate_series(1,draws) r CROSS JOIN generate_series(1,cardinality(d)) k GROUP BY r
 )
 SELECT percentile_cont(ARRAY[0.025,0.975]) WITHIN GROUP(ORDER BY delta) FROM samples
$$;

CREATE OR REPLACE VIEW lab.deltas AS
WITH tests(task,first_method,second_method) AS (VALUES
 ('cf','selected','legacy'),('cf','legacy','old_positive'),('cf','legacy','old_fixed'),
 ('cf','legacy','no_alpha'),('cf','old_positive','cosine'),('cf','best_dynamic','best_fixed'),
 ('plot','selected','legacy'),('plot','legacy','mean'),('plot','selected','no_negative'),
 ('plot','QQ','CC'),('plot','EC','CC'),('plot','CE','CC'),('plot','EE','CC'),
 ('plot','best_EE','best_CC')
)
SELECT t.*,a.uid,u.n_neg,u.same_day,a.ndcg-b.ndcg AS delta,
       a.slate<>b.slate AS changed_order,a.membership<>b.membership AS changed_set,
       a.slate[1]<>b.slate[1] AS changed_first
FROM tests t JOIN lab.control x ON x.task=t.task AND x.method=t.first_method
JOIN lab.control y ON y.task=t.task AND y.method=t.second_method
JOIN lab.review a ON a.pid=x.pid JOIN lab.review b ON b.pid=y.pid AND b.uid=a.uid
JOIN lab.cohort u ON u.win=a.win AND u.task=a.task AND u.uid=a.uid;

BEGIN;
CREATE TABLE lab.effects AS
WITH grouped AS (
 SELECT d.*,'all' AS segment FROM lab.deltas d
 UNION ALL
 SELECT d.*,s.segment FROM lab.deltas d CROSS JOIN LATERAL (
    VALUES (CASE WHEN n_neg=0 THEN 'm0' WHEN n_neg<=2 THEN 'm1_2'
                 WHEN n_neg<10 THEN 'm3_9' ELSE 'm10' END),
           (CASE WHEN n_neg>0 THEN 'with_negative' END),
           (CASE WHEN NOT same_day THEN 'cross_day' END)
 ) s(segment)
 WHERE d.task='cf' AND d.first_method='legacy' AND d.second_method='old_positive' AND segment IS NOT NULL
), pairs AS MATERIALIZED (
 SELECT task,first_method,second_method,segment,count(*) AS users,
   avg(delta) AS delta,lab.paired_ci(array_agg(delta ORDER BY uid)) AS ci,
   count(*) FILTER(WHERE delta>1e-10) AS improved,
   count(*) FILTER(WHERE abs(delta)<=1e-10) AS tied,
   count(*) FILTER(WHERE delta< -1e-10) AS worse,
   count(*) FILTER(WHERE changed_order) AS changed_order,
   count(*) FILTER(WHERE changed_set) AS changed_set,
   count(*) FILTER(WHERE changed_first) AS changed_first
 FROM grouped GROUP BY task,first_method,second_method,segment
)
SELECT task,segment,first_method,second_method,users,delta,ci[1] AS lower95,ci[2] AS upper95,
 improved,tied,worse,changed_order,changed_set,changed_first FROM pairs;
CREATE VIEW lab.decision AS
 SELECT e.task,a.a AS chosen_a,a.l AS chosen_l,a.b AS chosen_b,a.ndcg AS chosen_score,
 b.ndcg AS default_score,e.delta,e.lower95,e.upper95,
 a.known_low AS chosen_low,b.known_low AS default_low,
 e.lower95>0 AND a.known_low<=b.known_low AS adopt
 FROM lab.effects e JOIN lab.methods a ON e.task=a.task AND e.first_method=a.method
 JOIN lab.methods b ON e.task=b.task AND e.second_method=b.method
 WHERE e.first_method='selected' AND e.second_method='legacy' AND e.segment='all';
COMMIT;
TABLE lab.decision;
SELECT segment,users,delta,lower95,upper95,improved,tied,worse,changed_order
FROM lab.effects WHERE task='cf' AND first_method='legacy' AND second_method='old_positive'
ORDER BY segment;
