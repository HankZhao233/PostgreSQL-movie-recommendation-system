-- This block uses the same catalog, visible history, user selection and tie rules as calibrate.sql.
-- No future judgments enter PostgreSQL. Compute both pgvector distances once for each pair.
CREATE TEMP TABLE proximity AS
WITH pairs AS MATERIALIZED (
    SELECT a.mid AS j, c.mid AS i, (a.vec <=> c.vec) AS dc, (a.vec <-> c.vec) AS de
    FROM catalog a CROSS JOIN catalog c
    WHERE c.candidate AND a.mid IN (SELECT mid FROM anchors)
)
SELECT j,i,1-dc AS s_c,1-de AS s_e,1-de*de/2 AS s_q FROM pairs;
ANALYZE proximity;

-- @FEATURE
-- Weight and value signals are intentionally separate for the two one-at-a-time ablations.
CREATE TEMP TABLE features AS
WITH d AS MATERIALIZED (
    SELECT i,j,@value@ AS s,exp(@beta@::float8*(@weight_signal@-1)) AS wt
    FROM proximity
), by_sign AS (
    SELECT h.uid,d.i AS mid,h.r>=4 AS pos,sum(wt*s)/sum(wt) AS avg_s
    FROM anchors h JOIN d ON h.mid=d.j
    GROUP BY h.uid,d.i,h.r>=4
)
SELECT c.uid,c.mid,c.likes,coalesce(max(g.avg_s) FILTER(WHERE g.pos),0) AS plus,
       coalesce(max(g.avg_s) FILTER(WHERE NOT g.pos),0) AS minus
FROM unseen c LEFT JOIN by_sign g USING(uid,mid)
GROUP BY c.uid,c.mid,c.likes;
