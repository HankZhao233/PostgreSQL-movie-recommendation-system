-- E3 复制任意一条 SELECT 独立观察。用户 -4 和 -1 的已看集合完全相同。
SELECT uid,mid,title,sign FROM p2.feedback JOIN p2.display USING(mid)
WHERE uid IN (-4,-1) ORDER BY uid,mid;
SELECT * FROM p2.recommend(-1);
WITH r AS MATERIALIZED (
 SELECT v.uid,v.ext,q.* FROM p2.viewer v CROSS JOIN LATERAL p2.recommend(v.uid) q
 WHERE v.uid BETWEEN -5 AND -1
)
SELECT r.uid,r.ext,count(*) AS n,count(DISTINCT r.mid) AS distinct_n,
 count(f.mid) AS seen,max(abs(r.score-r.support+r.penalty)) AS max_error,
 string_agg(DISTINCT route,', ' ORDER BY route) AS routes
FROM r LEFT JOIN p2.feedback f ON f.uid=r.uid AND f.mid=r.mid
GROUP BY r.uid,r.ext ORDER BY r.uid;

-- 留位数分别为 0、1、2、3。组间分数不可直接比较。
SELECT k,array_agg(pos ORDER BY pos) FILTER(WHERE route='plot') AS plot_positions,
       array_agg(mid ORDER BY pos) AS ordered_top10
FROM generate_series(0,3) k CROSS JOIN LATERAL p2.recommend(-1,k)
GROUP BY k ORDER BY k;

-- 下面的事务一起执行。自己改编号时保持喜欢、看过、差评各行的电影编号互异。
-- 新用户 -6 在本次事务内创建。结尾回滚，保留五个固定账户原样。
BEGIN;
INSERT INTO p2.viewer VALUES(-6,'demo','exercise');
INSERT INTO p2.feedback VALUES(-6,97,1),(-6,1037,1),(-6,100,0),(-6,1026,0);
SELECT 'before' AS phase,* FROM p2.recommend(-6);
UPDATE p2.feedback SET sign=-1 WHERE uid=-6 AND mid=1026;
SELECT 'after' AS phase,* FROM p2.recommend(-6);
ROLLBACK;
