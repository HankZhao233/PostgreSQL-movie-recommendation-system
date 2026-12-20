-- Break equal votes by the classifier probability and then by label.
CREATE TEMP TABLE kb_rank AS
WITH votes AS (
 SELECT id,op,count(*)/5.0 AS freq FROM neighbors GROUP BY id,op
), classes AS (
 SELECT id,key AS op,value::float8 AS prob
 FROM (SELECT DISTINCT id,probs FROM neighbors) t
 CROSS JOIN LATERAL jsonb_each_text(probs)
), blend AS (
 SELECT id,op,prob,w,(1-w)*prob+w*coalesce(freq,0) AS score
 FROM classes LEFT JOIN votes USING(id,op)
 CROSS JOIN (VALUES (0.00),(0.25),(0.50),(0.75),(1.00)) t(w)
)
SELECT *,row_number() OVER (PARTITION BY id,w ORDER BY score DESC,prob DESC,op) AS pos
FROM blend;
