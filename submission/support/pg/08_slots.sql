-- E8 两个窗口分别用截断早四年的同一份历史，同时给老片和新片排序。
CALL lab.rank_window(2011,'mix');
CALL lab.rank_window(2015,'mix');
BEGIN;
CREATE TABLE lab.mixed AS
WITH arms(name,slots,beta) AS (
 VALUES ('q0',0,12),('q1',1,12),('q2',2,12),('q3',3,12),('q2_mean',2,0)
), combined AS (
 SELECT t.win,t.uid,t.mid,a.name,p.signal='CC' AS fresh,
    CASE WHEN p.signal='CF' THEN t.pos::numeric
         WHEN t.pos=1 THEN 4.5 WHEN t.pos=2 THEN 7.5 ELSE 7.75 END AS priority
 FROM lab.top10 t JOIN lab.param p USING(pid) CROSS JOIN arms a
 WHERE p.task='mix' AND (p.signal='CF' OR (p.a=a.beta AND t.pos<=a.slots))
), re_rank AS (
 SELECT *,row_number() OVER(PARTITION BY win,uid,name ORDER BY priority,mid) AS pos FROM combined
), ideals AS (
 SELECT win,uid,count(*) FILTER (WHERE stars>=4) AS n
 FROM lab.judgment WHERE task='mix' GROUP BY win,uid
), normal AS (
 SELECT i.win,i.uid,sum(ln(2::float8)/ln((k+1)::float8)) AS idcg
 FROM ideals i CROSS JOIN LATERAL generate_series(1,least(10,i.n)) k GROUP BY i.win,i.uid
)
SELECT r.win,r.uid,r.name,r.mid,r.pos,r.fresh,j.stars,
 CASE WHEN j.stars>=4 THEN ln(2::float8)/ln((r.pos+1)::float8)/d.idcg ELSE 0 END AS gain
FROM re_rank r JOIN normal d USING(win,uid)
LEFT JOIN lab.judgment j ON j.task='mix' AND (j.win,j.uid,j.mid)=(r.win,r.uid,r.mid)
WHERE r.pos<=10;
CREATE VIEW lab.mix_user AS
 SELECT win,name,uid,sum(gain) AS ndcg,bool_or(gain>0) AS hit,bool_or(fresh AND gain>0) AS new_hit,
        count(*) FILTER(WHERE stars<=2) AS low
 FROM lab.mixed GROUP BY win,name,uid;
CREATE VIEW lab.mix_summary AS
 SELECT u.win,u.name,count(*) AS users,avg(ndcg) AS ndcg,
 count(*) FILTER(WHERE hit) AS hits,count(*) FILTER(WHERE new_hit) AS new_hits,
 sum(low) AS known_low,c.coverage
 FROM lab.mix_user u JOIN (SELECT win,name,count(DISTINCT mid) AS coverage FROM lab.mixed GROUP BY win,name) c
 USING(win,name) GROUP BY u.win,u.name,c.coverage;
CREATE TABLE lab.mix_effect AS
SELECT a.win,a.name AS first_method,b.name AS second_method,avg(a.ndcg-b.ndcg) AS delta,
       lab.paired_ci(array_agg(a.ndcg-b.ndcg ORDER BY a.uid)) AS ci
FROM lab.mix_user a JOIN lab.mix_user b USING(win,uid)
WHERE (a.name,b.name) IN (('q2','q2_mean'),('q1','q0'),('q2','q1'),('q3','q2'))
GROUP BY a.win,a.name,b.name;
COMMIT;
SELECT * FROM lab.mix_summary ORDER BY win,name;
SELECT * FROM lab.mix_effect ORDER BY win,first_method,second_method;
