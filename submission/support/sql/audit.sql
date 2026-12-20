WITH coverage AS (
  SELECT f.mid,
    EXISTS(SELECT FROM classified g WHERE g.mid=f.mid) AS genre,
    EXISTS(SELECT FROM plot p WHERE p.mid=f.mid AND btrim(p.body)<>'') AS body,
    EXISTS(SELECT FROM embedding v WHERE v.mid=f.mid) AS vec,
    EXISTS(SELECT FROM produced t WHERE t.mid=f.mid) AS country,
    EXISTS(SELECT FROM produced t WHERE t.mid=f.mid AND t.country='China') AS cn,
    EXISTS(SELECT FROM credit c WHERE c.mid=f.mid AND c.role='A') AS actor,
    EXISTS(SELECT FROM credit c WHERE c.mid=f.mid AND c.role='D') AS director,
    EXISTS(SELECT FROM origin o WHERE o.mid=f.mid AND o.src='enwiki') AS external,
    f.yr FROM added f
)
SELECT (SELECT count(*) FROM film) AS films, (SELECT count(*) FROM origin WHERE src='filmdb') AS old,
       count(*) AS added, count(*) FILTER(WHERE genre AND body) AS joint,
       count(*) FILTER(WHERE genre AND body AND country AND actor AND director AND vec AND external) AS complete,
       count(*) FILTER(WHERE cn) AS china, count(*) FILTER(WHERE cn AND yr>=2024) AS recent_china,
       (SELECT count(*) FROM origin) AS sources,(SELECT count(*) FROM produced) AS countries,
       (SELECT count(*) FROM classified) AS genres,(SELECT count(*) FROM credit) AS credits,
       (SELECT count(*) FROM person) AS people,(SELECT count(*) FROM alias) AS aliases,
       (SELECT count(*) FROM feedback) AS ratings,(SELECT count(*) FROM viewer) AS viewers,
       (SELECT count(*) FROM embedding) AS vectors,
       (SELECT count(*) FROM plot) AS plots, (SELECT count(*) FROM person_alias) AS names,
       (SELECT count(*) FROM country) AS country_keys, (SELECT count(*) FROM genre) AS genre_keys,
       (SELECT count(*) FROM plot p JOIN added n ON p.mid=n.mid
          JOIN (SELECT body FROM plot GROUP BY body HAVING count(*)>1) z USING(body)) AS repeated_plots,
       current_setting('server_version') AS postgres,
       (SELECT extversion FROM pg_extension WHERE extname='vector') AS pgvector
FROM coverage
