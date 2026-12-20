-- E2 先看公开函数，记录前三名，再追踪距离来源。
SELECT * FROM p2.similar(6208);
SELECT x.seed,d.title AS seed_title,m.method,count(*) AS slots
FROM (VALUES (6208),(6207),(33),(10305)) x(seed)
JOIN p2.display d ON d.mid=x.seed
CROSS JOIN LATERAL p2.similar(x.seed) m
GROUP BY x.seed,d.title,m.method ORDER BY x.seed,m.method;

-- 一条查询同时比较两个有序前十的并集。把 6208 换成 10305 再跑。
WITH distances AS MATERIALIZED (
 SELECT t.mid,q.vec <=> t.vec AS dc,q.vec <-> t.vec AS de
 FROM p2.embedding q CROSS JOIN p2.embedding t
 WHERE q.mid=6208 AND t.mid<>q.mid
), ranked AS (
 SELECT *,row_number() OVER(ORDER BY dc,mid) AS cosine_rank,
          row_number() OVER(ORDER BY de,mid) AS euclid_rank FROM distances
)
SELECT mid,title,cosine_rank,euclid_rank,1-dc AS similarity,dc,de,abs(dc-de*de/2) AS residual
FROM ranked JOIN p2.display USING(mid) WHERE cosine_rank<=10 OR euclid_rank<=10
ORDER BY cosine_rank;

-- 无简介时，检查共同演员与导演计分。可与 p2.similar(6207) 对照。
SELECT b.mid,d.title,count(*) FILTER(WHERE b.role='D') AS directors,
       count(*) FILTER(WHERE b.role='A') AS actors,
       sum(CASE b.role WHEN 'D' THEN 2 ELSE 1 END) AS score
FROM p2.credit a JOIN p2.credit b ON a.pid=b.pid AND a.role=b.role AND a.mid<>b.mid
JOIN p2.display d ON d.mid=b.mid WHERE a.mid=6207
GROUP BY b.mid,d.title ORDER BY score DESC,b.mid LIMIT 10;
