-- Two exact searches over precisely the same stored vectors (no ANN index).
-- Retain the eleventh neighbor to audit the top-10 boundary.
SELECT q.mid AS seed,x.*
FROM embedding q CROSS JOIN LATERAL (
  WITH d AS MATERIALIZED (
    SELECT c.mid, (q.vec <=> c.vec) AS dc, (q.vec <-> c.vec) AS de
    FROM embedding c WHERE c.mid<>q.mid
  ), c AS (SELECT * FROM d ORDER BY dc,mid LIMIT 11),
     e AS (SELECT * FROM d ORDER BY de,mid LIMIT 11)
  SELECT (SELECT json_agg(json_build_array(mid,dc,de) ORDER BY dc,mid) FROM c) AS cos,
         (SELECT json_agg(json_build_array(mid,dc,de) ORDER BY de,mid) FROM e) AS l2,
         count(*) AS pairs, max(abs(dc-0.5*de*de)) AS max_error
  FROM d
) x
WHERE q.mid BETWEEN @lo@ AND @hi@ ORDER BY q.mid;
