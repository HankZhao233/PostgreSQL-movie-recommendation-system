-- Run from psql in support: \i pg/try_recommend.sql
-- Run the complete block. Use four distinct movie IDs.
-- 1 = liked, 0 = seen, -1 = disliked. Keep the updated ID in sync.
BEGIN;
INSERT INTO p2.viewer(uid,src,ext) VALUES (-6,'demo','exercise');
INSERT INTO p2.feedback(uid,mid,sign) VALUES
  (-6,97,1), (-6,1037,1), (-6,100,0), (-6,1026,0);
SELECT pos, title, score, penalty FROM p2.recommend(-6) ORDER BY pos;
UPDATE p2.feedback SET sign=-1 WHERE uid=-6 AND mid=1026;
SELECT pos, title, score, penalty FROM p2.recommend(-6) ORDER BY pos;
ROLLBACK;
