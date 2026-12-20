-- One plot per movie, no fan-out through credits or genres.
CREATE FUNCTION similar(seed int, k int DEFAULT 10)
RETURNS TABLE(mid int,title text,similarity double precision,method text)
LANGUAGE sql STABLE SET search_path=p2,public AS $$
WITH q AS (SELECT vec FROM embedding WHERE mid=seed),
shared AS MATERIALIZED (
    SELECT c.mid, sum(CASE c.role WHEN 'D' THEN 2.0 ELSE 1.0 END)::float8 AS s
    FROM credit a JOIN credit c ON c.pid=a.pid AND c.role=a.role AND c.mid<>a.mid
    WHERE a.mid=seed AND NOT EXISTS(SELECT 1 FROM q) GROUP BY c.mid
),
-- Only fill a short no-plot result. All metadata scores are below one credit.
nearby AS (
    SELECT b.mid, abs(b.yr-a.yr) AS gap, z.mid IS NOT NULL AS same_country
    FROM film a JOIN film b ON b.mid<>a.mid
    LEFT JOIN (SELECT DISTINCT p.mid FROM produced p JOIN produced ref USING(country)
               WHERE ref.mid=seed) z ON z.mid=b.mid
    WHERE a.mid=seed AND NOT EXISTS(SELECT FROM q)
      AND (SELECT count(*) FROM shared)<greatest(0,k)
      AND NOT EXISTS (SELECT FROM shared s WHERE s.mid=b.mid)
),
pool AS (
    SELECT v.mid, 1-(v.vec <=> q.vec) AS s,'plot' AS why
    FROM embedding v CROSS JOIN q WHERE v.mid<>seed
    UNION ALL
    SELECT mid,s,'shared credits' FROM shared
    UNION ALL
    SELECT mid,(CASE WHEN same_country THEN 0.5 ELSE 0 END)+0.4::float8/(1+gap),
           CASE WHEN same_country THEN 'country + year' ELSE 'year only' END
    FROM nearby
),
top_films AS (
    SELECT * FROM pool ORDER BY s DESC,mid LIMIT greatest(0,k)
)
SELECT p.mid,d.title,p.s,p.why FROM top_films p JOIN display d USING(mid)
ORDER BY p.s DESC,p.mid
$$;

-- For warm titles rank by regularized co-likes. For cold titles rank by plot similarity to history.
-- The defaults reproduce the original demo. Named arguments expose the calibration ablations.
CREATE FUNCTION recommend(who int, slots int DEFAULT 1,
    cf_alpha float8 DEFAULT 10, cf_limit float8 DEFAULT 0.5, cf_half float8 DEFAULT 5,
    plot_beta float8 DEFAULT 12, plot_cost float8 DEFAULT 0.5)
RETURNS TABLE(pos int,mid int,title text,route text,score double precision,
              support double precision,penalty double precision,likes int)
LANGUAGE sql STABLE SET search_path=p2,public SET work_mem='64MB' AS $$
WITH hist AS MATERIALIZED (
    SELECT h.mid,h.sign FROM feedback h WHERE h.uid=who
), anchors AS (
    SELECT h.mid,h.sign,v.vec FROM hist h LEFT JOIN embedding v USING(mid) WHERE h.sign<>0
), settings AS (
    SELECT CASE WHEN EXISTS(SELECT FROM anchors WHERE sign=1 AND vec IS NOT NULL)
                THEN greatest(0,least(slots,3)) ELSE 0 END AS quota,
           (SELECT count(*) FROM anchors WHERE sign=1) AS p,
           (SELECT count(*) FROM anchors WHERE sign=-1) AS n
), events AS MATERIALIZED (
    SELECT r.uid,r.mid,r.sign FROM feedback r JOIN viewer u USING(uid)
    WHERE u.src='movielens' AND r.uid<>who
), pop AS (
    SELECT e.mid,count(*) FILTER(WHERE e.sign=1)::int AS likes FROM events e GROUP BY e.mid
), co AS (
    SELECT a.mid AS anchor,b.mid AS candidate,count(*)::float8 AS joint
    FROM anchors a JOIN events e ON e.mid=a.mid AND e.sign=1
    JOIN events b ON b.uid=e.uid AND b.sign=1 GROUP BY a.mid,b.mid
), candidates AS (
    SELECT f.mid,coalesce(p.likes,0) AS likes,(p.mid IS NULL) AS cold
    FROM film f LEFT JOIN pop p USING(mid)
    WHERE NOT EXISTS (SELECT FROM hist h WHERE h.mid=f.mid)
      AND EXISTS (SELECT FROM viewer u WHERE u.uid=who)
      AND greatest(cf_alpha,cf_limit,cf_half,plot_beta,plot_cost)<'Infinity'::float8
      AND cf_alpha>=0 AND cf_limit>=0 AND cf_half>=0 AND plot_beta>=0 AND plot_cost>=0
), raw_cf AS (
    -- Use IDs only. Retain the zero-count pairs in each polarity's denominator.
    SELECT b.mid,b.likes,a.sign,
           coalesce(c.joint/nullif(sqrt((coalesce(x.likes,0)+cf_alpha)*(b.likes+cf_alpha)),0),0) AS s
    FROM candidates b LEFT JOIN hist a ON a.sign<>0
    LEFT JOIN pop x ON x.mid=a.mid LEFT JOIN co c ON c.anchor=a.mid AND c.candidate=b.mid
    WHERE NOT b.cold
), sides AS (
    SELECT r.mid,false AS cold,r.likes,r.sign,avg(r.s) AS part
    FROM raw_cf r GROUP BY r.mid,r.likes,r.sign
    UNION ALL
    -- Compute the two weighted averages per unscored item before joining the ranking.
    SELECT b.mid,true,b.likes,g.sign,g.part
    FROM candidates b LEFT JOIN embedding v ON v.mid=b.mid
    LEFT JOIN LATERAL (
        SELECT q.sign,sum(exp(plot_beta*(q.s-1))*q.s)/nullif(sum(exp(plot_beta*(q.s-1))),0) AS part
        FROM (SELECT a.sign, 1-(a.vec <=> v.vec) AS s
              FROM anchors a WHERE a.vec IS NOT NULL AND v.vec IS NOT NULL OFFSET 0) q
        GROUP BY q.sign
    ) g ON true
    WHERE b.cold
), vals AS (
    SELECT s.mid,s.cold,s.likes,
      coalesce(max(s.part) FILTER(WHERE s.sign=1),0) AS positive,
      coalesce(max(s.part) FILTER(WHERE s.sign=-1),0) AS negative,
      count(s.part) FILTER(WHERE s.sign=1)>0 AS comparable
    FROM sides s GROUP BY s.mid,s.cold,s.likes
), weighted AS (
    SELECT v.*,t.quota,t.p,t.n,
      CASE WHEN cold THEN plot_cost ELSE coalesce(cf_limit*t.n/nullif(t.n+cf_half,0),0) END * v.negative AS cost
    FROM vals v CROSS JOIN settings t
), numbered AS (
    SELECT w.*,row_number() OVER(PARTITION BY w.cold ORDER BY w.comparable DESC,
      round((w.positive-w.cost)::numeric,9) DESC,w.likes DESC,w.mid) AS rn
    FROM weighted w
), interleaved AS (
    SELECT z.*,CASE WHEN NOT z.cold THEN z.rn::float8
      WHEN z.comparable AND z.rn<=z.quota THEN (ARRAY[4.5,7.5,7.75])[z.rn::int]
      ELSE 1000000+z.rn END AS priority
    FROM numbered z
), slate AS (
    SELECT i.*,row_number() OVER(ORDER BY i.priority,i.mid)::int AS ord
    FROM interleaved i ORDER BY i.priority,i.mid LIMIT 10
)
SELECT r.ord,r.mid,d.title,
       CASE WHEN r.cold AND NOT r.comparable THEN 'fallback'
            WHEN r.cold THEN 'plot' WHEN r.p+r.n=0 THEN 'popularity'
            WHEN r.p=0 THEN 'negative_cf' ELSE 'cf' END,
       r.positive-r.cost,r.positive,r.cost,r.likes
FROM slate r JOIN display d USING(mid) ORDER BY r.ord
$$;
