-- E5 填表。只读取早期验证结果和预先登记的方法，不访问后期评分或榜单。
SELECT s.task, sum(s.users) AS users, g.configs, min(c.locked_at) AS locked_at
FROM lab.sizes s
JOIN (SELECT task,count(*) AS configs FROM lab.grid WHERE signal IN ('CF','CC') GROUP BY task) g USING(task)
JOIN (SELECT task,min(locked_at) AS locked_at FROM lab.control GROUP BY task) c USING(task)
WHERE win IN (2003,2007,2011)
GROUP BY s.task,g.configs ORDER BY s.task;

-- 对应记录 E5 的四行。共评读 a,l,b，剧情读 a,l。
SELECT c.task,c.method,g.a,g.l,CASE WHEN c.task='cf' THEN g.b END AS b,
       round(g.v2003::numeric,6) AS v2003,round(g.v2007::numeric,6) AS v2007,
       round(g.v2011::numeric,6) AS v2011,round(g.macro_ndcg::numeric,6) AS mean3,
       g.place
FROM lab.control c JOIN lab.grid g USING(pid)
WHERE c.method IN ('legacy','selected')
ORDER BY c.task,c.method;

-- 单因素与联合调参。每行是相应搜索中验证均值最高的一组参数。
-- L=0 时没有差评扣分，各种 b 完全等价，网格只保留 b=0 的一行。
WITH variants AS (
    SELECT v.experiment,g.a,g.l,g.b,g.macro_ndcg,
           row_number() OVER(PARTITION BY v.experiment ORDER BY g.place) AS rn
    FROM lab.grid g
    CROSS JOIN LATERAL (VALUES
        ('1 alpha only',g.l=0.5 AND g.b=5),
        ('2 L only',g.a=10 AND (g.b=5 OR g.l=0)),
        ('3 L and b',g.a=10),
        ('4 all',true)
    ) v(experiment,keep)
    WHERE g.signal='CF' AND v.keep
)
SELECT experiment,a,l,b,round(macro_ndcg::numeric,6) AS mean3
FROM variants WHERE rn=1 ORDER BY experiment;
