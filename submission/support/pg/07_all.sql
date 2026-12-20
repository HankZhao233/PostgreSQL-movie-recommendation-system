-- 依赖 07_nearest.sql。全库精确检索独立于参数搜索。
CALL lab.check_range(1,10310);
TABLE lab.distance_summary;
SELECT seed,cos_ids,euclid_ids FROM lab.neighbor_check WHERE cos_ids<>euclid_ids;
