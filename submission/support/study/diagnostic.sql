-- Test whether the content model simply recognizes a series.
CREATE TEMP TABLE metadata(mid int PRIMARY KEY REFERENCES catalog, is_new boolean NOT NULL, genres text NOT NULL);
COPY metadata FROM '@metadata@' WITH (FORMAT csv);
CREATE TEMP TABLE collection(mid int PRIMARY KEY REFERENCES catalog, series int NOT NULL);
COPY collection FROM '@series@' WITH (FORMAT csv);
CREATE TEMP TABLE previous AS
SELECT h.uid, tag.series, bool_or(h.rating>=4) AS liked
FROM history h JOIN metadata m ON h.mid=m.mid AND NOT m.is_new
JOIN collection tag ON tag.mid=h.mid GROUP BY h.uid,tag.series;
CREATE TEMP TABLE candidates AS
SELECT u.uid, c.mid, p.series IS NOT NULL AS related, coalesce(p.liked,false) AS liked_series
FROM (SELECT DISTINCT uid FROM history) u CROSS JOIN metadata c
LEFT JOIN collection x ON c.mid=x.mid
LEFT JOIN previous p ON (u.uid,x.series)=(p.uid,p.series)
WHERE c.is_new AND NOT EXISTS (SELECT 1 FROM history h WHERE (h.uid,h.mid)=(u.uid,c.mid));
CREATE TEMP TABLE sims AS
SELECT a.mid AS old_id, b.mid, 1-(a.vec <=> b.vec) AS sim
FROM (catalog a JOIN metadata x ON a.mid=x.mid AND NOT x.is_new)
CROSS JOIN (catalog b JOIN metadata y ON b.mid=y.mid AND y.is_new);
ANALYZE candidates;
ANALYZE sims;
CREATE TEMP TABLE sides AS
SELECT c.uid,c.mid,h.rating>=4 AS pos,avg(sim) AS av,max(sim) AS best,
       sum(exp(12*(sim-1))*sim)/sum(exp(12*(sim-1))) AS weighted
FROM candidates c JOIN history h ON c.uid=h.uid
JOIN sims s ON s.mid=c.mid AND h.mid=s.old_id
WHERE h.rating>=4 OR h.rating<=2 GROUP BY c.uid,c.mid,h.rating>=4;
ANALYZE sides;
CREATE TEMP TABLE scored AS
WITH inputs AS (
    SELECT c.*,p.av-0.5*coalesce(n.av,0) AS av,
           p.best-0.5*coalesce(n.best,0) AS strongest,
           p.weighted-0.5*coalesce(n.weighted,0) AS weighted
    FROM candidates c JOIN sides p ON (c.uid,c.mid)=(p.uid,p.mid) AND p.pos
    LEFT JOIN sides n ON (c.uid,c.mid)=(n.uid,n.mid) AND NOT n.pos
)
SELECT f.uid,f.mid,v.method,v.score,0::int AS likes
FROM inputs f CROSS JOIN LATERAL (VALUES
    ('mean',f.av),('max',f.strongest),('weighted',f.weighted),
    ('series_first',f.av+CASE WHEN f.liked_series THEN 4 ELSE 0 END),
    ('filtered_mean',f.av),('filtered_max',f.strongest),('filtered_weighted',f.weighted)
) AS v(method,score)
WHERE NOT f.related OR v.method NOT LIKE 'filtered%';
