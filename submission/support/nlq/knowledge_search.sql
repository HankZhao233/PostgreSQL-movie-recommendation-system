CREATE TEMP TABLE neighbors AS
SELECT r.id,r.q,r.probs,b.bid,b.example,b.op,b.dist
FROM requests r CROSS JOIN LATERAL (
  SELECT bid,example,op,v <=> r.v AS dist
  FROM bank ORDER BY dist,bid LIMIT 5
) b;
