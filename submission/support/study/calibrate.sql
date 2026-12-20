-- PostgreSQL performs candidate generation, aggregation, scoring and top-10 selection.
-- No evaluation targets are loaded in this session. History is the visible prefix.
SET jit=off;
SET max_parallel_workers_per_gather=0;
SET work_mem='96MB';
SET client_min_messages=warning;
CREATE EXTENSION vector;
CREATE TEMP TABLE catalog(mid int PRIMARY KEY, vec vector(768) NOT NULL, candidate boolean);
ALTER TABLE catalog ALTER COLUMN vec SET STORAGE PLAIN;
CREATE TEMP TABLE train(uid int,mid int REFERENCES catalog,r real,PRIMARY KEY(uid,mid));
CREATE TEMP TABLE hist(uid int,mid int REFERENCES catalog,r real,PRIMARY KEY(uid,mid));
CREATE TEMP TABLE params(pid int PRIMARY KEY,t float8,w float8,b float8);
COPY catalog FROM '@catalog@' WITH(FORMAT csv);
COPY train FROM '@train@' WITH(FORMAT csv);
COPY hist FROM '@hist@' WITH(FORMAT csv);
COPY params FROM '@params@' WITH(FORMAT csv);
CREATE TEMP TABLE users AS
  SELECT uid,count(*) FILTER(WHERE r>=4)::int AS p,count(*) FILTER(WHERE r<=2)::int AS m
  FROM hist GROUP BY uid;
CREATE TEMP TABLE pop AS SELECT mid,count(*) FILTER(WHERE r>=4)::int AS likes
  FROM catalog LEFT JOIN train USING(mid) GROUP BY mid;
CREATE TEMP TABLE unseen AS
  SELECT u.uid,c.mid,p.likes FROM users u CROSS JOIN catalog c JOIN pop p ON c.mid=p.mid
  WHERE c.candidate AND NOT EXISTS(SELECT FROM hist h WHERE h.uid=u.uid AND h.mid=c.mid);
CREATE UNIQUE INDEX ON unseen(uid,mid);
CREATE TEMP TABLE anchors AS SELECT * FROM hist WHERE r>=4 OR r<=2;
ANALYZE hist;
ANALYZE train;
ANALYZE users;
ANALYZE unseen;
ANALYZE anchors;
ANALYZE params;
CREATE TEMP TABLE output(uid int,pid int,ord int,mid int,score float8,plus float8,minus float8,lambda float8,likes int);
-- @CF_SETUP
-- Missing pairs contribute zero to the numerator. Their anchors remain in p and m.
CREATE TEMP TABLE pairs AS
  SELECT a.mid AS j,d.mid AS i,count(*)::float8 AS n
  FROM train a JOIN train d ON a.uid=d.uid AND a.mid<>d.mid
  WHERE a.r>=4 AND d.r>=4 AND a.mid IN (SELECT mid FROM anchors) GROUP BY a.mid,d.mid;
ANALYZE pairs;
-- @PLOT_SETUP
CREATE TEMP TABLE dots AS
  SELECT a.mid AS j,c.mid AS i,1-(a.vec <=> c.vec) AS s
  FROM catalog a CROSS JOIN catalog c WHERE c.candidate AND a.mid IN (SELECT mid FROM anchors);
ANALYZE dots;
-- @CF_FEATURES
CREATE TEMP TABLE features AS
WITH similarities AS MATERIALIZED (
 SELECT j,i,n/sqrt((a.likes+@t@::float8)*(d.likes+@t@::float8)) AS sim
 FROM pairs JOIN pop a ON j=a.mid JOIN pop d ON i=d.mid
), sums AS (
 SELECT h.uid,s.i AS mid,sum(sim) FILTER(WHERE h.r>=4) AS pos,
        sum(sim) FILTER(WHERE h.r<=2) AS neg
 FROM anchors h JOIN similarities s ON h.mid=s.j GROUP BY h.uid,s.i)
SELECT c.uid,c.mid,c.likes,coalesce(a.pos/nullif(u.p,0),0) AS plus,
       coalesce(a.neg/nullif(u.m,0),0) AS minus
FROM unseen c JOIN users u USING(uid) LEFT JOIN sums a USING(uid,mid);
-- @PLOT_FEATURES
CREATE TEMP TABLE features AS
WITH d AS MATERIALIZED (SELECT i,j,s,exp(@t@::float8*(s-1)) AS wt FROM dots),
groups AS (
 SELECT h.uid,d.i AS mid,h.r>=4 AS pos,sum(wt*s)/sum(wt) AS a
 FROM anchors h JOIN d ON h.mid=d.j GROUP BY h.uid,d.i,h.r>=4)
SELECT c.uid,c.mid,c.likes,coalesce(max(g.a) FILTER(WHERE g.pos),0) AS plus,
       coalesce(max(g.a) FILTER(WHERE NOT g.pos),0) AS minus
FROM unseen c LEFT JOIN groups g USING(uid,mid) GROUP BY c.uid,c.mid,c.likes;
-- @RANK
CREATE UNIQUE INDEX ON features(uid,mid);
ANALYZE features;
INSERT INTO output
WITH settings AS MATERIALIZED (
 SELECT u.uid,p.pid,@weight@ AS lambda FROM users u CROSS JOIN params p WHERE p.t=@t@
)
SELECT k.uid,k.pid,row_number() OVER (PARTITION BY k.uid,k.pid
       ORDER BY a.rnd DESC,a.likes DESC,a.mid),a.mid,a.plus-k.lambda*a.minus,
       a.plus,a.minus,k.lambda,a.likes
FROM settings k CROSS JOIN LATERAL (
 SELECT f.*,round((f.plus-k.lambda*f.minus)::numeric,9) AS rnd
 FROM features f WHERE f.uid=k.uid ORDER BY rnd DESC,f.likes DESC,f.mid LIMIT 10
) a;
DROP TABLE features;
-- @EXPORT
COPY (SELECT * FROM output ORDER BY uid,pid,ord) TO '@out@' WITH(FORMAT csv, HEADER);
COPY (SELECT uid,count(*) AS n FROM unseen GROUP BY uid ORDER BY uid) TO '@counts@' WITH(FORMAT csv, HEADER);
