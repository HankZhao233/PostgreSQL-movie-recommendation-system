-- Run through index_bench.py in a fresh single-user PostgreSQL cluster.
-- Each block below is passed to the standalone backend on one line.
CREATE EXTENSION vector;
SET jit=off;
SET maintenance_work_mem='160MB';
SET max_parallel_maintenance_workers=0;
SET max_parallel_workers_per_gather=0;
CREATE UNLOGGED TABLE film_test(mid integer PRIMARY KEY, yr integer NOT NULL, vec vector(768) NOT NULL);
ALTER TABLE film_test ALTER COLUMN vec SET STORAGE PLAIN;
COPY film_test FROM '@vectors@' WITH (FORMAT csv);
ANALYZE film_test;
CREATE TEMP TABLE probes(ord integer PRIMARY KEY, mid integer NOT NULL);
COPY probes FROM '@queries@' WITH (FORMAT csv);
CREATE TEMP TABLE build AS SELECT clock_timestamp() AS started;
CREATE INDEX lab_hnsw ON film_test USING hnsw(vec vector_cosine_ops) WITH (m=16, ef_construction=64);
CREATE TEMP TABLE meta AS SELECT current_setting('server_version') AS server_version,
 current_setting('shared_buffers') AS shared_buffers,
 (SELECT extversion FROM pg_extension WHERE extname='vector') AS pgvector,
 (SELECT count(*) FROM film_test) AS films,
 (SELECT count(*) FROM film_test WHERE yr>=2010) AS filtered,
 pg_relation_size('film_test') AS table_bytes,pg_relation_size('lab_hnsw') AS index_bytes,
 extract(epoch FROM clock_timestamp()-started) AS build_seconds FROM build;
CREATE TEMP TABLE measurements(ord int,mid int, filtered boolean, algo text, round_no int, ms float8, ids text);
CREATE TEMP TABLE plans(filtered boolean,algo text,plan json);
-- BLOCK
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
-- BLOCK
COPY measurements TO '@times@' WITH (FORMAT csv,HEADER);
COPY plans TO '@plans@' WITH (FORMAT csv,HEADER);
COPY meta TO '@meta@' WITH (FORMAT csv,HEADER);
