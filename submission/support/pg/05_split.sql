-- 只初始化一次。UTC 四年窗，用户首次出现按未经影片映射过滤的原始评分判断。
BEGIN;
SET LOCAL search_path = lab,p2,public;
CREATE TABLE lab.period AS
 SELECT y AS win,task,CASE WHEN task='cf' THEN y ELSE y-4 END AS cutoff
 FROM generate_series(2003,2015,4) y CROSS JOIN (VALUES ('cf'),('plot'),('mix')) t(task)
 WHERE task<>'mix' OR y>=2011;

-- old 需要群体有记录。模拟新片在截断前从未被评过，个人前段看过的仍要排除。
CREATE TABLE lab.catalog AS
WITH known AS (
 SELECT p.win,p.task,p.cutoff,m.mid,m.yr,
        count(e.uid) AS votes, count(e.uid) FILTER (WHERE e.stars>=4)::int AS likes
 FROM period p CROSS JOIN mapping m
 LEFT JOIN events e ON e.mid=m.mid AND e.rating_year<p.cutoff
 GROUP BY p.win,p.task,p.cutoff,m.mid,m.yr
)
SELECT win,task,mid,likes,(yr>=cutoff) AS is_new
FROM known WHERE (yr<cutoff AND votes>0)
   OR (task<>'cf' AND yr>=cutoff AND yr<win AND votes=0);
ALTER TABLE catalog ADD PRIMARY KEY(win,task,mid);

-- boundary 是按时间排序的第 floor(0.7*n)+1 条记录；并列时间整体进入后段。
CREATE TABLE lab.split AS
WITH first_seen AS (
 SELECT uid,extract(year FROM to_timestamp(min(ts)) AT TIME ZONE 'UTC')::int AS first_year
 FROM ml_ratings GROUP BY uid
), ordered AS (
 SELECT p.win,p.task,e.uid,e.mid,e.stars,e.ts,c.is_new,
        row_number() OVER(PARTITION BY p.win,p.task,e.uid ORDER BY e.ts,e.mid) AS rn,
        count(*) OVER(PARTITION BY p.win,p.task,e.uid) AS n
 FROM period p JOIN first_seen f ON f.first_year BETWEEN p.win AND p.win+3
 JOIN events e ON e.uid=f.uid AND e.rating_year BETWEEN p.win AND p.win+3
 JOIN catalog c ON (c.win,c.task,c.mid)=(p.win,p.task,e.mid)
), bounded AS (
 SELECT *,max(ts) FILTER(WHERE rn=(7*n)/10+1) OVER(PARTITION BY win,task,uid) AS boundary
 FROM ordered
)
SELECT win,task,uid,mid,stars,ts,is_new,boundary,ts<boundary AS prior
FROM bounded;
ALTER TABLE split ADD PRIMARY KEY(win,task,uid,mid);

CREATE TABLE lab.cohort AS
SELECT win,task,uid,
 count(*) FILTER(WHERE prior AND NOT is_new)::int AS history_n,
 count(*) FILTER(WHERE prior AND is_new)::int AS masked,
 count(*) FILTER(WHERE prior AND NOT is_new AND stars>=4)::int AS n_pos,
 count(*) FILTER(WHERE prior AND NOT is_new AND stars<=2)::int AS n_neg,
 min(ts)/86400=max(ts)/86400 AS same_day
FROM split GROUP BY win,task,uid
HAVING count(*) FILTER(WHERE prior AND NOT is_new)>=5
 AND bool_or(prior AND NOT is_new AND stars>=4)
 AND bool_or(NOT prior AND stars>=4 AND (task<>'plot' OR is_new));
ALTER TABLE cohort ADD PRIMARY KEY(win,task,uid);

CREATE VIEW lab.history AS
 SELECT s.win,s.task,s.uid,s.mid,CASE WHEN s.is_new THEN 3::real ELSE s.stars END AS stars
 FROM split s JOIN cohort u USING(win,task,uid) WHERE s.prior;
-- 评分标签仅供榜单生成后的评测。排序过程只读 history、cohort、catalog 和更早的群体记录。
CREATE VIEW lab.judgment AS
 SELECT s.win,s.task,s.uid,s.mid,s.stars,s.is_new
 FROM split s JOIN cohort u USING(win,task,uid)
 WHERE NOT s.prior AND (s.task<>'plot' OR s.is_new);

-- 参数网格。cf 的 a,l,b 对应 α,L,b；剧情的 a,l 对应 β,γ。
CREATE TABLE lab.param (
 pid int GENERATED ALWAYS AS IDENTITY PRIMARY KEY, task text NOT NULL, signal text NOT NULL,
 a int NOT NULL, l float8 NOT NULL, b int NOT NULL DEFAULT 0,
 UNIQUE(task,signal,a,l,b),CHECK(a>=0 AND l>=0 AND b>=0)
);
INSERT INTO lab.param(task,signal,a,l,b)
 SELECT 'cf','CF',a,l,b
 FROM unnest(ARRAY[0,1,2,5,10,20,50,100]) a
 CROSS JOIN unnest(ARRAY[0,0.125,0.25,0.5,0.75,1,1.5,2]::float8[]) l
 CROSS JOIN unnest(ARRAY[0,1,2,5,10,20,50]) b
 WHERE l<>0 OR b=0 ORDER BY a,l,b;
INSERT INTO lab.param(task,signal,a,l)
 SELECT 'plot',s,a,l FROM unnest(ARRAY['CC','EE']) s
 CROSS JOIN unnest(ARRAY[0,1,2,4,8,12,16,24,32,64]) a
 CROSS JOIN unnest(ARRAY[0,.25,.5,.75,1]::float8[]) l ORDER BY s,a,l;
INSERT INTO lab.param(task,signal,a,l) VALUES
 ('plot','QQ',12,.5),('plot','EC',12,.5),('plot','CE',12,.5),
 ('mix','CF',10,.5),('mix','CC',0,.5),('mix','CC',12,.5);
UPDATE lab.param SET b=5 WHERE task='mix' AND signal='CF';
CREATE TABLE lab.top10 (
 win int NOT NULL, pid int REFERENCES lab.param, uid int NOT NULL,
 pos int CHECK(pos BETWEEN 1 AND 10), mid int NOT NULL,
 support float8 NOT NULL, aversion float8 NOT NULL, weight float8 NOT NULL,
 likes int NOT NULL, PRIMARY KEY(win,pid,uid,pos), UNIQUE(win,pid,uid,mid)
);
CREATE TABLE lab.control(
 task text, method text, pid int NOT NULL REFERENCES lab.param,
 PRIMARY KEY(task,method)
);
CREATE VIEW lab.sizes AS
WITH c AS (SELECT win,task,count(*) FILTER(WHERE NOT is_new) AS old_films,
 count(*) FILTER(WHERE is_new) AS new_films FROM catalog GROUP BY win,task)
SELECT win,task,c.old_films,c.new_films,count(*) AS users,
       count(*) FILTER(WHERE n_neg>0) AS with_negative, sum(masked) AS excluded_new
FROM cohort JOIN c USING(win,task) GROUP BY win,task,c.old_films,c.new_films;
ANALYZE lab.split;
ANALYZE lab.catalog;
ANALYZE lab.cohort;
ANALYZE lab.param;
DO $$
BEGIN
 IF EXISTS (SELECT FROM lab.cohort u JOIN lab.period p USING(win,task)
   JOIN lab.events e ON e.uid=u.uid AND e.rating_year<p.cutoff) OR
    EXISTS (SELECT FROM lab.history JOIN lab.judgment USING(win,task,uid,mid))
 THEN RAISE EXCEPTION 'User or movie leaked across the boundary'; END IF;
END $$;
COMMIT;
SELECT * FROM lab.sizes ORDER BY task,win;
SELECT task,signal,count(*) AS configurations FROM lab.param GROUP BY task,signal ORDER BY task,signal;
