-- Cold-start arm. Reuses rank.sql's setup, audit and post-ranking labels.
-- There is no training rating for any movie that can enter candidates.
CREATE TEMP TABLE metadata(mid int PRIMARY KEY REFERENCES catalog, is_new boolean NOT NULL, genres text NOT NULL);
COPY metadata FROM '@metadata@' WITH (FORMAT csv);
CREATE TEMP TABLE releases AS SELECT mid FROM metadata WHERE is_new;
CREATE TEMP TABLE old_movies AS
SELECT mid,count(*) FILTER (WHERE rating>=4)::int AS n FROM train GROUP BY mid;
CREATE TEMP TABLE candidates AS
SELECT u.uid,c.mid FROM (SELECT DISTINCT uid FROM history) u CROSS JOIN releases c
WHERE NOT EXISTS (SELECT 1 FROM history h WHERE (h.uid,h.mid)=(u.uid,c.mid));
CREATE UNIQUE INDEX ON candidates(uid,mid);
CREATE TEMP TABLE anchors AS
SELECT h.* FROM history h JOIN old_movies o USING(mid) WHERE rating>=4 OR rating<=2;
CREATE TEMP TABLE tags AS
SELECT mid,unnest(string_to_array(genres,'|')) AS tag FROM metadata WHERE genres<>'(no genres listed)';
CREATE TEMP TABLE counts AS SELECT mid,count(*) AS n FROM tags GROUP BY mid;
CREATE TEMP TABLE overlap AS
SELECT a.mid AS item,b.mid AS older,count(*) AS hits
FROM tags a JOIN tags b USING(tag) JOIN releases r ON r.mid=a.mid JOIN old_movies o ON o.mid=b.mid
GROUP BY a.mid,b.mid;
ANALYZE anchors;
ANALYZE candidates;
ANALYZE old_movies;
ANALYZE releases;
ANALYZE overlap;

-- Jaccard after aggregating the many-to-many join. Similarities use only static data.
CREATE TEMP TABLE sim AS
WITH pairs AS (
 SELECT a.mid AS item,b.mid AS older,1-(a.vec <=> b.vec) AS s,
    coalesce(t.hits::float8/nullif(ca.n+cb.n-t.hits,0),0) AS g
 FROM (catalog a JOIN releases r ON r.mid=a.mid LEFT JOIN counts ca ON ca.mid=a.mid)
 CROSS JOIN (catalog b JOIN old_movies o ON o.mid=b.mid LEFT JOIN counts cb ON cb.mid=b.mid)
 LEFT JOIN overlap t ON t.item=a.mid AND t.older=b.mid
)
SELECT *,0.8*s+0.2*g AS mixed FROM pairs;
ANALYZE sim;
CREATE TEMP TABLE user_side AS
SELECT c.uid,c.mid,h.rating>=4 AS pos,count(*)::int AS n,
       avg(t.g) AS genre,avg(t.s) AS av,
       sum(exp(12*(t.s-1))*t.s)/sum(exp(12*(t.s-1))) AS att,
       sum(exp(12*(t.mixed-1))*t.mixed)/sum(exp(12*(t.mixed-1))) AS hybrid
FROM candidates c JOIN anchors h ON h.uid=c.uid
JOIN sim t ON t.older=h.mid AND t.item=c.mid
GROUP BY c.uid,c.mid,h.rating>=4;
ANALYZE user_side;
-- Top ten neighbors in the older catalog for every new movie. Both transfer methods
-- use exactly these neighbors to separate preference from a generic popularity boost.
CREATE TEMP TABLE neighbors AS
SELECT item,older,exp(12*(mixed-1)) AS w
FROM (SELECT *,row_number() OVER(PARTITION BY item ORDER BY mixed DESC, older) AS k FROM sim) t
WHERE k<=10;
CREATE TEMP TABLE proxies AS SELECT DISTINCT older FROM neighbors;
CREATE TEMP TABLE together AS
SELECT a.mid AS anchor, b.mid AS older, count(*)::int AS n
FROM train a JOIN train b ON a.uid=b.uid JOIN proxies p ON p.older=b.mid
WHERE a.rating>=4 AND b.rating>=4 GROUP BY a.mid,b.mid;
ANALYZE together;
ANALYZE proxies;
CREATE TEMP TABLE co AS
SELECT a.mid AS anchor,p.older,coalesce(t.n,0)::float8/sqrt((a.n+10)::float8*(o.n+10)) AS cf
FROM old_movies a CROSS JOIN (proxies p JOIN old_movies o ON o.mid=p.older)
LEFT JOIN together t ON t.anchor=a.mid AND t.older=p.older;
ANALYZE co;
CREATE TEMP TABLE proxy_scores AS
SELECT h.uid,c.older,avg(c.cf) FILTER (WHERE h.rating>=4)
    - 0.5 * coalesce(sum(c.cf) FILTER (WHERE h.rating<=2),0)/(5+count(*) FILTER (WHERE h.rating<=2)) AS cf
FROM anchors h JOIN co c ON c.anchor=h.mid
GROUP BY h.uid,c.older;
ANALYZE proxy_scores;
CREATE TEMP TABLE propagated AS
SELECT ps.uid,n.item AS mid,sum(ps.cf*n.w)/sum(n.w) AS pref,
       sum(o.n*n.w)/sum(n.w) AS pop
FROM proxy_scores ps JOIN neighbors n ON n.older=ps.older JOIN old_movies o ON o.mid=n.older
GROUP BY ps.uid,n.item;
ANALYZE propagated;
CREATE TEMP TABLE scored AS
WITH features AS (
 SELECT c.uid,c.mid,x.pop,x.pref,
        p.genre-0.5*coalesce(n.genre,0) AS genre,
        p.av-0.5*coalesce(n.av,0) AS av,
        p.att-0.5*coalesce(n.att,0) AS att,
        p.hybrid-0.5*coalesce(n.hybrid,0) AS full_profile,
        p.hybrid AS positive
 FROM candidates c
 JOIN user_side p ON p.uid=c.uid AND p.mid=c.mid AND p.pos
 LEFT JOIN user_side n ON n.uid=c.uid AND n.mid=c.mid AND NOT n.pos
 JOIN propagated x ON x.uid=c.uid AND x.mid=c.mid
)
SELECT f.uid,f.mid,s.method,s.score,0::int AS likes FROM features f
CROSS JOIN LATERAL (VALUES
    ('genre',f.genre),
    ('signed',f.av),
    ('att',f.att),
    ('mixed_pos',f.positive),
    ('mixed',f.full_profile),
    ('proxy_pop',f.pop),
    ('proxy_cf',f.pref)
) AS s(method,score);
