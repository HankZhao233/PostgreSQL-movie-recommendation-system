-- E7 单片距离实验。先试 SELECT * FROM lab.neighbors(6208)，再选择是否扫全库。
CREATE OR REPLACE FUNCTION lab.neighbors(seed int)
RETURNS TABLE(cos_ids int[],euclid_ids int[],pair_count bigint,max_error float8,tie10 boolean)
LANGUAGE sql STABLE AS $$
 WITH d AS MATERIALIZED (
   SELECT v.mid,q.vec <=> v.vec AS dc,q.vec <-> v.vec AS de
   FROM p2.embedding q CROSS JOIN p2.embedding v WHERE q.mid=seed AND v.mid<>q.mid
 ), c AS (SELECT * FROM d ORDER BY dc,mid LIMIT 11),
    e AS (SELECT * FROM d ORDER BY de,mid LIMIT 10)
 SELECT (SELECT (array_agg(mid ORDER BY dc,mid))[1:10] FROM c),
        (SELECT array_agg(mid ORDER BY de,mid) FROM e),count(*),max(abs(dc-0.5*de*de)),
        (SELECT (array_agg(dc ORDER BY dc,mid))[10]=(array_agg(dc ORDER BY dc,mid))[11] FROM c)
 FROM d
$$;
SELECT * FROM lab.neighbors(6208);
CREATE TABLE IF NOT EXISTS lab.neighbor_check(
 seed int PRIMARY KEY,cos_ids int[],euclid_ids int[],pair_count bigint,max_error float8,tie10 boolean
);
CREATE OR REPLACE PROCEDURE lab.check_range(first_id int,last_id int)
LANGUAGE plpgsql SET jit=off AS $$
DECLARE first_mid int;
BEGIN
 FOR first_mid IN first_id..last_id BY 500 LOOP
  INSERT INTO lab.neighbor_check
  SELECT v.mid,n.* FROM p2.embedding v CROSS JOIN LATERAL lab.neighbors(v.mid) n
  WHERE v.mid BETWEEN first_mid AND least(last_id,first_mid+499)
    AND NOT EXISTS(SELECT FROM lab.neighbor_check t WHERE t.seed=v.mid);
  RAISE NOTICE 'Through mid %',least(last_id,first_mid+499);
 END LOOP;
END $$;
CREATE OR REPLACE VIEW lab.distance_summary AS
SELECT count(*) AS queries,sum(pair_count) AS directed_pairs,
       count(*) FILTER(WHERE cos_ids=euclid_ids) AS same_order,
       count(*) FILTER(WHERE cos_ids @> euclid_ids AND euclid_ids @> cos_ids) AS same_set,
       sum((SELECT count(*) FROM generate_series(1,10) k WHERE cos_ids[k]=euclid_ids[k])) AS same_slots,
       max(max_error) AS max_residual,count(*) FILTER(WHERE tie10) AS ties_10_11,
       (SELECT max(abs(vector_norm(vec)-1)) FROM p2.embedding) AS max_norm_error
FROM lab.neighbor_check;
