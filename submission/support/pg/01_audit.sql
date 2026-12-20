-- E1 第一条结果是 00_import.psql 记录的导入前、首遍、第二遍。
SELECT *,films-lag(films) OVER(ORDER BY pass) AS delta FROM lab.import_history ORDER BY pass;
SELECT current_database(),current_user,version(),extversion AS pgvector
FROM pg_extension WHERE extname='vector';

-- 以电影为单位检验两项同时满足。分母仅包含新增片。
WITH flags AS (
 SELECT a.mid, a.yr,
   EXISTS(SELECT FROM p2.classified c WHERE c.mid=a.mid) AS genre,
   EXISTS(SELECT FROM p2.plot p WHERE p.mid=a.mid AND btrim(p.body)<>'') AS plot,
   EXISTS(SELECT FROM p2.produced p WHERE p.mid=a.mid AND p.country='China') AS china,
   EXISTS(SELECT FROM p2.credit c WHERE c.mid=a.mid AND c.role='A') AS actor,
   EXISTS(SELECT FROM p2.credit c WHERE c.mid=a.mid AND c.role='D') AS director,
   EXISTS(SELECT FROM p2.origin o WHERE o.mid=a.mid) AS sourced
 FROM p2.added a
)
SELECT count(*) AS added,count(*) FILTER(WHERE genre AND plot) AS joint,
       round(100*avg((genre AND plot)::int),2) AS joint_pct,
       count(*) FILTER(WHERE china AND yr>=2024) AS recent_cn,
       count(*) FILTER(WHERE NOT(actor AND director AND sourced)) AS incomplete
FROM flags;

-- 练习一：选一部片核对来源。每个多值属性各自聚合。
SELECT a.mid,a.title,a.yr,o.external_id,
 (SELECT string_agg(label,', ' ORDER BY label) FROM p2.classified WHERE mid=a.mid) AS genres,
 (SELECT count(*) FROM p2.credit WHERE mid=a.mid AND role='A') AS actors,
 (SELECT length(body) FROM p2.plot WHERE mid=a.mid) AS plot_length
FROM p2.added a JOIN p2.origin o USING(mid)
WHERE o.src='enwiki' AND a.yr>=2024
 AND EXISTS (SELECT FROM p2.produced WHERE mid=a.mid AND country='China')
ORDER BY a.yr,a.mid;

-- 练习二：预测 10305 的连接行数，再换掉下面的编号。
SELECT d.mid,d.title,count(*) AS joined_rows,count(DISTINCT c.pid) AS actors,
       count(DISTINCT g.label) AS genres
FROM p2.display d JOIN p2.credit c USING(mid) JOIN p2.classified g USING(mid)
WHERE d.mid=10305 AND c.role='A' GROUP BY d.mid,d.title;

-- 从系统目录直接提取建模证据。函数依赖还需要结合业务含义解释。
SELECT rel.relname AS relation,con.conname,pg_get_constraintdef(con.oid) AS rule
FROM pg_constraint con JOIN pg_class rel ON rel.oid=con.conrelid
WHERE rel.relnamespace='p2'::regnamespace AND con.contype IN ('p','u','f','c')
ORDER BY relation,con.contype,con.conname;
