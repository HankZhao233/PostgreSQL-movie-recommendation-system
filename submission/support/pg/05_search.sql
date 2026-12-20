-- 耗时步骤。先跑早期窗口，不使用 2015 年复核结果挑参数。
CALL lab.rank_window(2003,'cf');
CALL lab.rank_window(2007,'cf');
CALL lab.rank_window(2011,'cf');
CALL lab.rank_window(2003,'plot');
CALL lab.rank_window(2007,'plot');
CALL lab.rank_window(2011,'plot');
ANALYZE lab.top10;
SELECT win,signal,count(DISTINCT uid) AS users,count(DISTINCT pid) AS configs,count(*)/10 AS slates
FROM lab.top10 t JOIN lab.param p USING(pid) WHERE win<2015 AND p.task<>'mix'
GROUP BY win,signal ORDER BY win,signal;
