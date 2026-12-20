-- E4 第一步。只给出手算所需的六组人数，暂时不输出推荐名次。
-- 每名历史用户只占一行，避免把同一个人重复计算。
WITH liked AS (
    SELECT uid,array_agg(mid) AS films
    FROM lab.events
    WHERE stars>=4 AND mid IN (2570,1017,97,1037,1026)
    GROUP BY uid
), candidates(tag,i) AS (
    VALUES ('F',2570),('D',1017)
), history(j,sign) AS (
    VALUES (97,1),(1037,1),(1026,-1)
)
SELECT tag,i,j,sign,
       count(*) FILTER (WHERE i=ANY(films)) AS n_i,
       count(*) FILTER (WHERE j=ANY(films)) AS n_j,
       count(*) FILTER (WHERE films @> ARRAY[i,j]) AS n_ij
FROM candidates CROSS JOIN history CROSS JOIN liked
GROUP BY tag,i,j,sign ORDER BY tag DESC,sign DESC,j;
