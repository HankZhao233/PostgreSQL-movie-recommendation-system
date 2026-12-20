-- Mixed slate: fixed comparison of 0, 1, 2 or 3 slots. The old-catalog order
-- is identical for all four policies. A fifth arm changes only the new-item scorer.
CREATE TEMP TABLE metadata(mid int PRIMARY KEY REFERENCES catalog, is_new boolean NOT NULL, genres text NOT NULL);
COPY metadata FROM '@metadata@' WITH (FORMAT csv);
CREATE TEMP TABLE within_kind AS
SELECT f.*, m.is_new,
   row_number() OVER(PARTITION BY uid,is_new ORDER BY
       round((CASE WHEN is_new THEN attention ELSE cautious_cf END)::numeric,9) DESC,
       likes DESC,mid) AS local_rank,
   row_number() OVER(PARTITION BY uid,is_new ORDER BY
       round((CASE WHEN is_new THEN signed_mean ELSE cautious_cf END)::numeric,9) DESC,
       likes DESC,mid) AS local_mean
FROM features f JOIN metadata m USING(mid);
ANALYZE within_kind;
CREATE TEMP TABLE scored AS
SELECT f.uid,f.mid,p.method,
       CASE WHEN NOT f.is_new THEN -f.local_rank::float8
            WHEN p.slots>=1 AND p.rn=1 THEN -4.5
            WHEN p.slots>=2 AND p.rn=2 THEN -7.5
            WHEN p.slots>=3 AND p.rn=3 THEN -7.75
            ELSE -(1000000+p.rn)::float8 END AS score, f.likes
FROM within_kind f CROSS JOIN LATERAL (VALUES
    ('q0',0,f.local_rank),('q1',1,f.local_rank),('q2',2,f.local_rank),('q3',3,f.local_rank),
    ('q2_mean',2,f.local_mean)) AS p(method,slots,rn)
UNION ALL SELECT uid,mid,'all_att',attention,likes FROM within_kind
UNION ALL SELECT uid,mid,'all_pop',likes::float8,likes FROM within_kind;
