-- Stand-alone experiment. The runner creates a disposable PostgreSQL cluster.
-- File placeholders are resolved only by evaluate.py. One statement per ; delimiter.
SET jit = off;
SET work_mem = '96MB';
SET max_parallel_workers_per_gather = 0;
SET client_min_messages = warning;
CREATE EXTENSION vector;
CREATE TEMP TABLE catalog (mid int PRIMARY KEY, vec vector(768) NOT NULL);
ALTER TABLE catalog ALTER COLUMN vec SET STORAGE PLAIN;
CREATE TEMP TABLE train (uid int, mid int REFERENCES catalog, rating real NOT NULL, PRIMARY KEY(uid,mid));
CREATE TEMP TABLE history (uid int, mid int REFERENCES catalog, rating real NOT NULL, PRIMARY KEY(uid,mid));
COPY catalog FROM '@catalog@' WITH (FORMAT csv);
COPY train FROM '@train@' WITH (FORMAT csv);
COPY history FROM '@history@' WITH (FORMAT csv);
ANALYZE catalog;
ANALYZE train;
ANALYZE history;

-- Freeze the same unseen set for every method. Neutral events also count as seen.
CREATE TEMP TABLE candidates AS
SELECT u.uid, c.mid FROM (SELECT DISTINCT uid FROM history) u CROSS JOIN catalog c
WHERE NOT EXISTS (SELECT 1 FROM history h WHERE (h.uid,h.mid)=(u.uid,c.mid));
CREATE UNIQUE INDEX ON candidates(uid,mid);
CREATE TEMP TABLE popularity AS SELECT mid, count(*) FILTER (WHERE rating>=4)::int AS n FROM train GROUP BY mid;
CREATE UNIQUE INDEX ON popularity(mid);
CREATE TEMP TABLE anchors AS
SELECT * FROM history WHERE rating>=4 OR rating<=2;
CREATE TEMP TABLE basis AS SELECT DISTINCT mid FROM anchors;
ANALYZE candidates;
ANALYZE popularity;
ANALYZE anchors;
ANALYZE basis;

-- Only the earlier cohort is used to count co-likes. The constant 10 stabilizes
-- rare pairs. All neighbors and histories use the same MovieLens item mapping.
CREATE TEMP TABLE together AS
SELECT a.mid AS anchor, b.mid AS item, count(*)::int AS n
FROM train a JOIN train b ON a.uid=b.uid AND a.mid<>b.mid
JOIN basis x ON x.mid=a.mid
WHERE a.rating>=4 AND b.rating>=4 GROUP BY a.mid,b.mid;
ANALYZE together;
CREATE TEMP TABLE similarities AS
SELECT a.mid AS anchor,b.mid AS item,
       (1.0-(a.vec <=> b.vec))::float8 AS s,
       coalesce(t.n,0)::float8/sqrt((pa.n+10)::float8*(pb.n+10)) AS cf
FROM (catalog a JOIN basis x ON x.mid=a.mid JOIN popularity pa ON pa.mid=a.mid)
CROSS JOIN (catalog b JOIN popularity pb ON pb.mid=b.mid)
LEFT JOIN together t ON t.anchor=a.mid AND t.item=b.mid
WHERE a.mid<>b.mid;
ANALYZE similarities;
-- One row per user, candidate and polarity. A positive value of s increases
-- relevance to the corresponding group. Softmax weights are fixed, not trained.
CREATE TEMP TABLE side AS
SELECT c.uid,c.mid,h.rating>=4 AS pos,count(*)::int AS n,
       avg(s.s) AS av, avg(s.cf) AS cf,
       sum(exp(12.0*(s.s-1))*s.s)/sum(exp(12.0*(s.s-1))) AS att
FROM candidates c JOIN anchors h ON h.uid=c.uid
JOIN similarities s ON s.anchor=h.mid AND s.item=c.mid
GROUP BY c.uid,c.mid,h.rating>=4;
ANALYZE side;
CREATE TEMP TABLE features AS
WITH joined AS (
    SELECT c.uid,c.mid,b.n AS likes,coalesce(p.av,0) AS positive,coalesce(n.av,0) AS negative,
           coalesce(p.att,0) AS a_pos,coalesce(n.att,0) AS a_neg,
           coalesce(p.cf,0) AS c_pos,coalesce(n.cf,0) AS c_neg,
           0.5*coalesce(n.n,0)::float8/(coalesce(n.n,0)+5) AS shrink
    FROM candidates c JOIN popularity b ON b.mid=c.mid
    LEFT JOIN side p ON (p.uid,p.mid)=(c.uid,c.mid) AND p.pos
    LEFT JOIN side n ON (n.uid,n.mid)=(c.uid,c.mid) AND NOT n.pos
)
SELECT *, positive - 0.5*negative AS signed_mean,
          a_pos - 0.5*a_neg AS attention,
          c_pos - 0.5*c_neg AS fixed_cf,
          c_pos - shrink*c_neg AS cautious_cf,
          a_pos - shrink*a_neg AS cautious_plot
FROM joined;
ANALYZE features;
CREATE TEMP TABLE scored AS
WITH normalized AS (
    SELECT *,
       coalesce((cautious_cf-avg(cautious_cf) OVER w)/nullif(stddev_pop(cautious_cf) OVER w,0),0) AS zc,
       coalesce((cautious_plot-avg(cautious_plot) OVER w)/nullif(stddev_pop(cautious_plot) OVER w,0),0) AS za
    FROM features WINDOW w AS (PARTITION BY uid)
)
SELECT f.uid,f.mid,s.method,s.score,f.likes
FROM normalized f CROSS JOIN LATERAL (VALUES
    ('pop',f.likes::float8),
    ('plot',f.positive),
    ('signed',f.signed_mean),
    ('att',f.attention),
    ('cf_pos',f.c_pos),
    ('cf_fixed',f.fixed_cf),
    ('cf',f.cautious_cf),
    ('blend',f.zc+0.25*f.za)
) AS s(method,score);
CREATE TEMP TABLE rankings AS
SELECT uid,mid,method,score,likes,
       row_number() OVER(PARTITION BY uid,method ORDER BY round(score::numeric,9) DESC, likes DESC, mid ASC) AS rk
FROM scored;
-- Only after ranking is frozen do we import held-out judgments.
CREATE TEMP TABLE future(uid int,mid int,rating real NOT NULL, PRIMARY KEY(uid,mid));
COPY future FROM '@future@' WITH (FORMAT csv);
ANALYZE future;
COPY (
  SELECT r.uid,r.method,r.rk,r.mid,r.score,r.likes,f.rating
  FROM rankings r LEFT JOIN future f USING(uid,mid)
  WHERE r.rk<=10 OR f.rating IS NOT NULL
  ORDER BY r.uid,r.method,r.rk
) TO '@result@' WITH (FORMAT csv, HEADER);
COPY (
  SELECT uid,method,count(*) AS n,count(DISTINCT mid) AS distinct_n,
         count(*) FILTER (WHERE rk<=10) AS in_top,
         count(*) FILTER (WHERE h.rating IS NOT NULL) AS seen,
         count(*) FILTER (WHERE score IS NULL OR score::text IN ('NaN','Infinity','-Infinity')) AS invalid
  FROM rankings LEFT JOIN history h USING(uid,mid) GROUP BY uid,method
) TO '@audit@' WITH (FORMAT csv, HEADER);
COPY (SELECT current_setting('server_version') AS server_version, extversion AS pgvector
      FROM pg_extension WHERE extname='vector') TO '@versions@' WITH (FORMAT csv, HEADER);
