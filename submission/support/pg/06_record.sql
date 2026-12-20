-- E6 填表。第一张表用于手算用户 76。不要把未知评分算作差评。
SELECT c.method,max(g.relevant) AS relevant,
       array_agg(g.pos ORDER BY g.pos) FILTER(WHERE g.dcg>0) AS hit_positions,
       round(sum(g.dcg)::numeric,6) AS dcg,round(max(g.idcg)::numeric,6) AS idcg,
       round((sum(g.dcg)/max(g.idcg))::numeric,6) AS ndcg
FROM lab.gain g JOIN lab.control c USING(pid)
WHERE g.win=2015 AND g.uid=76 AND c.task='cf' AND c.method IN ('old_positive','legacy')
GROUP BY c.method ORDER BY c.method DESC;

-- 第二张表与记录 E6 同序，保持原始精度计算 A 减 B，最后才四舍五入。
WITH rows_to_write(idx,task,first_method,second_method) AS (VALUES
    (1,'cf','legacy','old_positive'),
    (2,'cf','legacy','old_fixed'),
    (3,'cf','selected','legacy'),
    (4,'plot','legacy','mean'),
    (5,'plot','selected','legacy')
)
SELECT x.idx AS row_no,x.task,e.users,
       round(a.ndcg::numeric,6) AS ndcg_a,round(b.ndcg::numeric,6) AS ndcg_b,
       round(e.delta::numeric,6) AS delta,
       round(e.lower95::numeric,6) AS lower95,round(e.upper95::numeric,6) AS upper95,
       a.known_low AS low_a,b.known_low AS low_b
FROM rows_to_write x JOIN lab.effects e USING(task,first_method,second_method)
JOIN lab.methods a ON a.task=x.task AND a.method=x.first_method
JOIN lab.methods b ON b.task=x.task AND b.method=x.second_method
WHERE e.segment='all' ORDER BY x.idx;

-- 额外的两项检查。没有差评时，扣分不应改变榜单。
-- 两种惩罚各自优化后再比较，回答的是另一个问题。
SELECT first_method,second_method,segment,users,changed_order,
       round(delta::numeric,6) AS delta,round(lower95::numeric,6) AS lower95,
       round(upper95::numeric,6) AS upper95
FROM lab.effects WHERE task='cf' AND
   (first_method,second_method,segment) IN
   (('legacy','old_positive','m0'),('best_dynamic','best_fixed','all'))
ORDER BY segment DESC;
SELECT task,chosen_a,chosen_l,CASE WHEN task='cf' THEN chosen_b END AS chosen_b,
       adopt FROM lab.decision ORDER BY task;
