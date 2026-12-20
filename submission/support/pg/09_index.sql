-- E9 仅在旧库的 8,300 个向量上测量，避免改变正式的精确检索。
-- 测试表用完即释放。保留每轮摘要、原始结果及执行计划。
BEGIN;
SET LOCAL search_path=lab,p2,public;
SET LOCAL jit=off;
SET LOCAL maintenance_work_mem='160MB';
SET LOCAL max_parallel_maintenance_workers=0;
SET LOCAL max_parallel_workers_per_gather=0;
CREATE TEMP TABLE film_test(mid int PRIMARY KEY,yr int,vec vector(768)) ON COMMIT DROP;
ALTER TABLE film_test ALTER COLUMN vec SET STORAGE PLAIN;
INSERT INTO film_test
SELECT mid,yr,vec FROM p2.embedding JOIN p2.film USING(mid) JOIN p2.origin USING(mid)
WHERE src='filmdb' ORDER BY mid;
ANALYZE film_test;

-- 固定 3 个已知种子，其余按 SHA256 排序。12 个预热查询不计入 120 个正式查询。
CREATE TEMP TABLE probes(ord int PRIMARY KEY,mid int UNIQUE) ON COMMIT DROP;
INSERT INTO probes VALUES (1,6208),(2,516),(3,1026);
INSERT INTO probes
SELECT CASE WHEN seq<=117 THEN seq+3 ELSE seq-129 END,mid FROM (
 SELECT mid,row_number() OVER(ORDER BY sha256(convert_to('filmdb-'||mid,'UTF8'))) AS seq
 FROM film_test WHERE mid NOT IN(6208,516,1026)
) t WHERE seq<=129;
CREATE TEMP TABLE build ON COMMIT DROP AS SELECT clock_timestamp() AS started;
CREATE INDEX lab_hnsw ON film_test USING hnsw(vec vector_cosine_ops) WITH (m=16,ef_construction=64);
CREATE TEMP TABLE meta ON COMMIT DROP AS SELECT extract(epoch FROM clock_timestamp()-started)*1000 AS build_ms,
 pg_relation_size('lab_hnsw') AS index_bytes,current_setting('shared_buffers') AS buffers FROM build;
CREATE TEMP TABLE measurements(ord int,mid int,filtered boolean,algo text,round_no int,ms float8,ids text) ON COMMIT DROP;
CREATE TEMP TABLE plans(filtered boolean,algo text,plan json) ON COMMIT DROP;
-- 与研究稿使用同一组过滤、搜索宽度、迭代扫描和打乱顺序。
DO $$
DECLARE
 q record;
 trial record;
 statement text;
 t timestamptz;
 found_ids int[];
 lap float8;
 plan_record json;
BEGIN
 FOR q IN SELECT p.ord,p.mid,t.vec FROM probes p JOIN film_test t USING(mid) ORDER BY ord LOOP
   FOR trial IN
       SELECT f,method,ef,it,rep FROM
        (VALUES(false),(true)) FILTERS(f)
        CROSS JOIN (VALUES ('exact',40,'off'),('h40',40,'off'),('h100',100,'off'),
                          ('h40s',40,'strict_order'),('h100s',100,'strict_order')) methods(method,ef,it)
        CROSS JOIN generate_series(1,3) r(rep)
       WHERE f OR it='off'
       ORDER BY md5(q.ord::text || '/' || f::text || '/' || method || '/' || rep::text)
   LOOP
     PERFORM set_config('enable_indexscan',CASE WHEN trial.method='exact' THEN 'off' ELSE 'on' END,true);
     PERFORM set_config('enable_seqscan',CASE WHEN trial.method='exact' THEN 'on' ELSE 'off' END,true);
     PERFORM set_config('hnsw.ef_search',trial.ef::text,true);
     PERFORM set_config('hnsw.iterative_scan',trial.it,true);
     statement := 'SELECT array_agg(mid ORDER BY distance,mid) FROM (SELECT mid, vec <=> $1 AS distance FROM film_test WHERE mid<>$2 '
       || CASE WHEN trial.f THEN 'AND yr>=2010 ' ELSE '' END
       || 'ORDER BY vec <=> $1 LIMIT 10) AS ten';
     t := clock_timestamp();
     EXECUTE statement INTO found_ids USING q.vec,q.mid;
     lap := extract(epoch FROM clock_timestamp()-t)*1000;
     IF q.ord>=1 THEN
       INSERT INTO measurements VALUES(q.ord,q.mid,trial.f,trial.method,trial.rep,lap,coalesce(array_to_string(found_ids,','),''));
     END IF;
     IF q.ord=1 AND trial.rep=1 THEN
       EXECUTE 'EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) '||statement INTO plan_record USING q.vec,q.mid;
       INSERT INTO plans VALUES(trial.f,trial.method,plan_record);
     END IF;
   END LOOP;
 END LOOP;
END;
$$;

CREATE TABLE IF NOT EXISTS lab.index_raw(
 run_at timestamptz,seed int,filtered boolean,algo text,rep int,ms float8,ids int[],
 PRIMARY KEY(run_at,seed,filtered,algo,rep)
);
CREATE TABLE IF NOT EXISTS lab.index_build(run_at timestamptz PRIMARY KEY,build_ms numeric,index_bytes bigint,buffers text);
CREATE TABLE IF NOT EXISTS lab.index_plans(run_at timestamptz,filtered boolean,algo text,plan json);
INSERT INTO lab.index_build SELECT transaction_timestamp(),* FROM meta;
INSERT INTO lab.index_plans SELECT transaction_timestamp(),* FROM plans;
INSERT INTO lab.index_raw
 SELECT transaction_timestamp(),mid,filtered,algo,round_no,ms,
        coalesce(string_to_array(ids,',')::int[],ARRAY[]::int[]) FROM measurements;
DO $$
BEGIN
 IF (SELECT count(*) FROM measurements)<>2880 OR (SELECT count(*) FROM film_test)<>8300
    OR EXISTS(SELECT FROM lab.index_raw WHERE run_at=transaction_timestamp()
          AND ((algo='exact' AND cardinality(ids)<>10) OR seed=ANY(ids)))
 THEN RAISE EXCEPTION 'Incomplete benchmark or invalid exact search'; END IF;
END $$;

CREATE OR REPLACE VIEW lab.index_quality AS
SELECT q.run_at,q.seed,q.filtered,q.algo,q.rep,q.ms,cardinality(q.ids) AS returned,
 (SELECT count(*) FROM unnest(q.ids) item WHERE item=ANY(e.ids)) AS common,
 e.ids[1]=ANY(q.ids) AS same_first_present,e.ms-q.ms AS saved_ms
FROM lab.index_raw q JOIN lab.index_raw e USING(run_at,seed,filtered,rep) WHERE e.algo='exact';
CREATE OR REPLACE VIEW lab.index_summary AS
SELECT run_at,filtered,algo,count(*) AS queries,
 percentile_cont(.5) WITHIN GROUP(ORDER BY ms) AS median_ms,
 percentile_cont(.95) WITHIN GROUP(ORDER BY ms) AS p95_ms,
 avg(common)/10 AS recall10,count(*) FILTER(WHERE returned<10) AS short_runs,
 count(*) FILTER(WHERE common<10) AS different_sets,avg(saved_ms) AS mean_saved_ms
FROM lab.index_quality GROUP BY run_at,filtered,algo;
SELECT * FROM lab.index_summary WHERE run_at=transaction_timestamp() ORDER BY filtered,algo;
SELECT rep,count(*) FILTER(WHERE common<10) AS different_of_120,
 count(*) FILTER(WHERE NOT same_first_present) AS missing_exact_first
FROM lab.index_quality WHERE run_at=transaction_timestamp() AND filtered AND algo='h40s' GROUP BY rep ORDER BY rep;
SELECT build_ms,index_bytes,buffers,mean_saved_ms,
 CASE WHEN mean_saved_ms>0 THEN ceil(build_ms/mean_saved_ms) END AS break_even_queries
FROM lab.index_summary JOIN lab.index_build USING(run_at)
WHERE run_at=transaction_timestamp() AND NOT filtered AND algo='h40';
COMMIT;
