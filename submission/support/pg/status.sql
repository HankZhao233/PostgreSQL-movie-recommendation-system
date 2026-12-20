-- 执行完一个阶段再检查，长查询启动后暂时不会返回提示符。
SELECT stage,object_name,to_regclass(object_name) IS NOT NULL AS done
FROM (VALUES
 (0,'E0 导入','lab.import_history'),(4,'E4 临界点','lab.crossing'),
 (5,'E5 用户切分','lab.cohort'),(6,'E5 验证与选参','lab.grid'),
 (7,'E5 重抽检查（选做）','lab.stability'),(8,'E6 复核榜单','lab.review'),
 (9,'E6 配对比较','lab.decision'),(10,'E7 近邻函数已安装','lab.distance_summary'),
 (11,'E8 留位','lab.mix_effect'),(12,'E8 系列过滤','lab.series_effect'),
 (13,'E9 索引','lab.index_summary'),(14,'E10 问答','lab.answers'),
 (15,'E11 检查表已建立','lab.movie_check'),(16,'E12 来源核查','lab.source_check'),
 (17,'E12 原始重选','lab.funnel')
) v(idx,stage,object_name) ORDER BY idx;
