-- 依赖 06_compare.sql。两个实验共用 CC，避免重复计算或把同一个人计两次。
SELECT method,a AS beta,l AS gamma,validation,ndcg,hit_users,known_low
FROM lab.methods WHERE task='plot' AND method IN ('CC','QQ','EC','CE','EE','best_CC','best_EE')
ORDER BY method;
SELECT first_method,second_method,users,delta,lower95,upper95,changed_order,changed_set,improved,tied,worse
FROM lab.effects WHERE task='plot' AND second_method IN ('CC','best_CC') ORDER BY first_method;

-- 比较用户 491 的权重和名次。举例只解释换位，两片没有后续标签。
SELECT p.signal,p.a AS beta,t.pos,t.mid,d.title,t.support-t.weight*t.aversion AS score,j.stars
FROM lab.top10 t JOIN lab.param p USING(pid) JOIN p2.display d USING(mid)
LEFT JOIN lab.judgment j ON j.task=p.task AND (j.win,j.uid,j.mid)=(t.win,t.uid,t.mid)
WHERE t.uid=491 AND t.win=2015 AND p.task='plot' AND p.a=12 AND p.l=0.5 AND t.mid IN (1033,8642)
ORDER BY p.signal,t.pos;

-- 权重归一化的分母包含用户全部好评。先求窗口和，最后再取 Ice Age (2002) 这一行。
WITH raw AS MATERIALIZED (
 SELECT b.mid AS candidate,h.mid AS anchor,1-(b.vec <=> x.vec) AS c,1-(b.vec <-> x.vec) AS e
 FROM lab.history h JOIN p2.embedding x ON x.mid=h.mid
 CROSS JOIN p2.embedding b
 WHERE h.task='plot' AND h.win=2015 AND h.uid=491 AND h.stars>=4 AND b.mid IN (1033,8642)
), normalized AS (
 SELECT *,exp(beta*(c-1))/sum(exp(beta*(c-1))) OVER w AS w_c,
          exp(beta*(e-1))/sum(exp(beta*(e-1))) OVER w AS w_e
 FROM raw CROSS JOIN (VALUES (0),(12),(32)) z(beta)
 WINDOW w AS (PARTITION BY candidate,beta)
)
SELECT beta,candidate,anchor,w_c,w_e FROM normalized WHERE anchor=1243 ORDER BY beta,candidate;
