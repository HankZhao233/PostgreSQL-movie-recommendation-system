-- 全量功能检查。每部电影与每个固定账户直接调用正式函数。
CREATE TABLE IF NOT EXISTS lab.movie_check(
 seed int PRIMARY KEY,n bigint,distinct_n bigint,bad bigint,plot bigint,credits bigint,metadata bigint
);
CREATE TABLE IF NOT EXISTS lab.user_check(
 uid int PRIMARY KEY,n bigint,distinct_n bigint,bad bigint,plot_slots bigint
);
CREATE OR REPLACE PROCEDURE lab.audit_all(max_mid int DEFAULT 10310,max_uid int DEFAULT 610)
LANGUAGE plpgsql SET jit=off AS $$
DECLARE lo int;
BEGIN
 FOR lo IN 1..max_mid BY 500 LOOP
  INSERT INTO lab.movie_check
  WITH results AS (
   SELECT f.mid AS seed,q.*,lag(q.sim) OVER w AS prev,lag(q.mid) OVER w AS prev_id
   FROM p2.film f LEFT JOIN LATERAL p2.similar(f.mid) WITH ORDINALITY
        AS q(mid,title,sim,method,ord) ON true
   WHERE f.mid BETWEEN lo AND least(lo+499,max_mid)
     AND NOT EXISTS (SELECT FROM lab.movie_check x WHERE x.seed=f.mid)
   WINDOW w AS (PARTITION BY f.mid ORDER BY q.ord)
  )
  SELECT seed,count(mid),count(DISTINCT mid),
    count(*) FILTER(WHERE mid IS NULL OR mid=seed OR sim IS NULL OR sim>prev OR (sim=prev AND mid<prev_id)),
    count(*) FILTER(WHERE method='plot'),count(*) FILTER(WHERE method='shared credits'),
    count(*) FILTER(WHERE method IN ('country + year','year only'))
  FROM results GROUP BY seed;
  RAISE NOTICE 'Checked titles through %',least(lo+499,max_mid);
 END LOOP;
 FOR lo IN -5..max_uid BY 40 LOOP
  INSERT INTO lab.user_check
  SELECT u.uid,count(q.mid),count(DISTINCT q.mid),
     count(*) FILTER(WHERE h.mid IS NOT NULL OR f.mid IS NULL OR q.pos<>q.ordinality OR
           q.score IS NULL OR abs(q.score-q.support+q.penalty)>1e-10 OR
           (q.route='plot' AND q.pos<>5)),
     count(*) FILTER(WHERE q.route='plot')
  FROM p2.viewer u LEFT JOIN LATERAL p2.recommend(u.uid) WITH ORDINALITY q ON true
  LEFT JOIN p2.feedback h ON h.uid=u.uid AND h.mid=q.mid
  LEFT JOIN p2.film f ON f.mid=q.mid
  WHERE u.uid BETWEEN lo AND least(lo+39,max_uid) AND NOT EXISTS
      (SELECT FROM lab.user_check x WHERE x.uid=u.uid)
  GROUP BY u.uid;
  RAISE NOTICE 'Checked accounts through %',least(lo+39,max_uid);
 END LOOP;
END $$;
CALL lab.audit_all();
SELECT count(*) AS tested,sum(n) AS positions,
 count(*) FILTER(WHERE n<>10 OR distinct_n<>10 OR bad>0 OR plot+credits+metadata<>10) AS failed,
 count(*) FILTER(WHERE metadata=10) AS only_metadata,
 count(*) FILTER(WHERE metadata BETWEEN 1 AND 9) AS partial_metadata
FROM lab.movie_check;
SELECT count(*) AS tested,sum(n) AS positions,
 count(*) FILTER(WHERE n<>10 OR distinct_n<>10 OR bad>0 OR plot_slots>1) AS failed
FROM lab.user_check;
