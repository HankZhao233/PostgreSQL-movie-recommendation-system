-- 每次 CALL 处理一个窗口、一种任务。相同 α 或 β 复用每人的正负分。
-- 只保存实际前十。每个成功窗口独立提交，重复调用会跳过已完成的组合。
CREATE OR REPLACE PROCEDURE lab.rank_window(w int, job text)
LANGUAGE plpgsql SET search_path=lab,p2,public
SET work_mem='96MB' SET jit=off SET max_parallel_workers_per_gather=0
SET plan_cache_mode='force_custom_plan' AS $$
DECLARE cfg record; boundary_year int; added bigint; expected bigint;
BEGIN
 SELECT cutoff INTO STRICT boundary_year FROM lab.period WHERE win=w AND task=job;
 IF w=2015 AND job<>'mix' AND NOT EXISTS (SELECT FROM lab.control WHERE task=job) THEN
    RAISE EXCEPTION 'Run the early windows and 05_lock.sql first';
 END IF;
 CREATE TEMP TABLE jobs ON COMMIT DROP AS
 SELECT * FROM lab.param p WHERE p.task=job
 AND (w<2015 OR job='mix' OR EXISTS(SELECT FROM lab.control c WHERE c.pid=p.pid))
 AND NOT EXISTS (SELECT FROM lab.top10 t WHERE t.win=w AND t.pid=p.pid);
 IF NOT EXISTS (SELECT FROM jobs) THEN
    RAISE NOTICE 'Already ranked % %',job,w;
    DROP TABLE pg_temp.jobs;
    RETURN;
 END IF;
 CREATE TEMP TABLE people_here ON COMMIT DROP AS
 SELECT uid,n_pos,n_neg FROM lab.cohort WHERE win=w AND task=job;
 CREATE TEMP TABLE movies_here ON COMMIT DROP AS
 SELECT mid,is_new,likes FROM lab.catalog WHERE win=w AND task=job;
 CREATE TEMP TABLE seen_here ON COMMIT DROP AS
 SELECT uid,mid,stars FROM lab.history WHERE win=w AND task=job;
 CREATE TEMP TABLE anchor_here ON COMMIT DROP AS
 SELECT uid,mid,stars>=4 AS pos FROM seen_here WHERE stars>=4 OR stars<=2;
 CREATE TEMP TABLE candidates_here ON COMMIT DROP AS
 SELECT u.uid,m.* FROM people_here u CROSS JOIN movies_here m
 WHERE (job<>'plot' OR m.is_new)
 AND NOT EXISTS(SELECT FROM seen_here h WHERE h.uid=u.uid AND h.mid=m.mid);
 CREATE UNIQUE INDEX ON candidates_here(uid,mid);
 ANALYZE people_here; ANALYZE movies_here; ANALYZE anchor_here; ANALYZE candidates_here;
 IF EXISTS (SELECT FROM jobs WHERE signal='CF') THEN
    -- 截断前的群体好评按用户自连接。锚点必须在使用者可见历史里出现。
    CREATE TEMP TABLE train_like ON COMMIT DROP AS
    SELECT e.uid,e.mid FROM lab.events e JOIN movies_here m USING(mid)
    WHERE e.rating_year<boundary_year AND NOT m.is_new AND e.stars>=4;
    ANALYZE train_like;
    CREATE TEMP TABLE together ON COMMIT DROP AS
    SELECT x.mid AS j,y.mid AS i,count(*)::float8 AS n
    FROM train_like x JOIN train_like y ON x.uid=y.uid AND x.mid<>y.mid
    WHERE x.mid IN (SELECT mid FROM anchor_here) GROUP BY x.mid,y.mid;
    ANALYZE together;
 END IF;
 IF EXISTS (SELECT FROM jobs WHERE signal<>'CF') THEN
    -- 每对电影只算一次距离。C、E、Q 见 E7。
    CREATE TEMP TABLE distances ON COMMIT DROP AS
    WITH d AS MATERIALIZED (
      SELECT a.mid AS j,b.mid AS i,a.vec <=> b.vec AS dc,a.vec <-> b.vec AS de
      FROM p2.embedding a CROSS JOIN p2.embedding b
      WHERE a.mid IN (SELECT mid FROM anchor_here)
        AND b.mid IN (SELECT mid FROM movies_here WHERE is_new)
    )
    SELECT j,i,1-dc AS c,1-de AS e,1-de*de/2 AS q FROM d;
    ANALYZE distances;
 END IF;

 FOR cfg IN SELECT DISTINCT signal,a FROM jobs ORDER BY signal,a LOOP
   RAISE NOTICE '% % % a=% at %',job,w,cfg.signal,cfg.a,clock_timestamp();
   IF cfg.signal='CF' THEN
     CREATE TEMP TABLE feat ON COMMIT DROP AS
     WITH sim AS MATERIALIZED (
       SELECT j,i,n/sqrt((x.likes+cfg.a::float8)*(y.likes+cfg.a::float8)) AS s
       FROM together JOIN movies_here x ON x.mid=j JOIN movies_here y ON y.mid=i
     ), parts AS (
       SELECT h.uid,s.i AS mid,sum(s.s) FILTER(WHERE h.pos) AS p,
              sum(s.s) FILTER(WHERE NOT h.pos) AS n
       FROM anchor_here h JOIN sim s ON s.j=h.mid GROUP BY h.uid,s.i
     )
     -- 没有共同好评的历史片仍计入 n_pos 或 n_neg。
     SELECT c.uid,c.mid,c.likes,coalesce(z.p/nullif(u.n_pos,0),0) AS plus,
            coalesce(z.n/nullif(u.n_neg,0),0) AS minus
     FROM candidates_here c JOIN people_here u USING(uid) LEFT JOIN parts z USING(uid,mid)
     WHERE NOT c.is_new;
   ELSE
     CREATE TEMP TABLE feat ON COMMIT DROP AS
     WITH d AS MATERIALIZED (
        SELECT i,j,CASE right(cfg.signal,1) WHEN 'C' THEN c WHEN 'E' THEN e ELSE q END AS s,
               exp(cfg.a::float8*((CASE left(cfg.signal,1) WHEN 'C' THEN c WHEN 'E' THEN e ELSE q END)-1)) AS wt
        FROM distances
     ), parts AS (
        SELECT h.uid,d.i AS mid,h.pos,sum(wt*s)/sum(wt) AS val
        FROM anchor_here h JOIN d ON h.mid=d.j GROUP BY h.uid,d.i,h.pos
     )
     SELECT c.uid,c.mid,c.likes,coalesce(max(z.val) FILTER(WHERE z.pos),0) AS plus,
            coalesce(max(z.val) FILTER(WHERE NOT z.pos),0) AS minus
     FROM candidates_here c LEFT JOIN parts z USING(uid,mid) WHERE c.is_new
     GROUP BY c.uid,c.mid,c.likes;
   END IF;
   CREATE UNIQUE INDEX ON feat(uid,mid);
   ANALYZE feat;
   INSERT INTO lab.top10(win,pid,uid,pos,mid,support,aversion,weight,likes)
   WITH setting AS MATERIALIZED (
     SELECT u.uid,p.pid,CASE WHEN p.signal='CF' THEN coalesce(p.l*u.n_neg/nullif(u.n_neg+p.b,0),0)
                       ELSE p.l END AS penalty
     FROM people_here u CROSS JOIN jobs p WHERE p.signal=cfg.signal AND p.a=cfg.a
   )
   SELECT w,k.pid,k.uid,row_number() OVER (PARTITION BY k.pid,k.uid ORDER BY x.pts DESC,x.likes DESC,x.mid),
          x.mid,x.plus,x.minus,k.penalty,x.likes
   FROM setting k CROSS JOIN LATERAL (
     SELECT f.*,round((f.plus-k.penalty*f.minus)::numeric,9) AS pts
     FROM feat f WHERE f.uid=k.uid ORDER BY pts DESC,f.likes DESC,f.mid LIMIT 10
   ) x;
   GET DIAGNOSTICS added = ROW_COUNT;
   SELECT 10::bigint * count(*) INTO expected FROM people_here CROSS JOIN jobs
      WHERE signal=cfg.signal AND a=cfg.a;
   IF added<>expected THEN RAISE EXCEPTION 'Incomplete rankings % vs %',added,expected; END IF;
   DROP TABLE pg_temp.feat;
 END LOOP;
 IF EXISTS(SELECT FROM lab.top10 t JOIN jobs p USING(pid) JOIN seen_here h USING(uid,mid) WHERE t.win=w)
 THEN RAISE EXCEPTION 'Seen movie in top ten'; END IF;
 IF EXISTS (SELECT FROM jobs WHERE signal='CF') THEN DROP TABLE pg_temp.together,pg_temp.train_like; END IF;
 IF EXISTS (SELECT FROM jobs WHERE signal<>'CF') THEN DROP TABLE pg_temp.distances; END IF;
 DROP TABLE pg_temp.people_here,pg_temp.movies_here,pg_temp.seen_here,pg_temp.anchor_here,
            pg_temp.candidates_here,pg_temp.jobs;
END $$;
