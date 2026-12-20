-- Frozen batch. Reject identity conflicts instead of attaching a different source to a reused key.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM st_sources s JOIN origin o USING(src,external_id) WHERE o.mid<>s.mid)
     OR EXISTS (SELECT 1 FROM st_sources s JOIN origin o USING(mid,src) WHERE o.external_id<>s.external_id)
     OR EXISTS (SELECT 1 FROM st_films s JOIN film f USING(mid) WHERE (s.title,s.yr) IS DISTINCT FROM (f.title,f.yr))
  THEN RAISE EXCEPTION 'identity mismatch';
  END IF;
  IF EXISTS (SELECT 1 FROM st_vectors v FULL JOIN st_plots p USING(mid)
             WHERE v.mid IS NULL OR p.mid IS NULL OR md5(p.body)<>v.digest)
     OR EXISTS (SELECT 1 FROM st_plots s JOIN plot p USING(mid) WHERE p.body IS DISTINCT FROM s.body)
  THEN RAISE EXCEPTION 'plot mismatch';
  END IF;
END $$;
INSERT INTO film SELECT * FROM st_films ON CONFLICT(mid) DO NOTHING;
INSERT INTO origin SELECT * FROM st_sources ON CONFLICT(src,external_id) DO NOTHING;
INSERT INTO alias SELECT * FROM st_aliases ON CONFLICT DO NOTHING;
INSERT INTO country SELECT DISTINCT country FROM st_countries ON CONFLICT DO NOTHING;
INSERT INTO produced SELECT * FROM st_countries ON CONFLICT DO NOTHING;
INSERT INTO genre SELECT DISTINCT label FROM st_genres ON CONFLICT DO NOTHING;
INSERT INTO classified SELECT * FROM st_genres ON CONFLICT DO NOTHING;
INSERT INTO person SELECT * FROM st_people ON CONFLICT DO NOTHING;
INSERT INTO credit SELECT * FROM st_credits ON CONFLICT DO NOTHING;
INSERT INTO person_alias VALUES ('f5037','葛优'),('f16133','葛优'),('f4437','冯小刚') ON CONFLICT DO NOTHING;
INSERT INTO plot SELECT * FROM st_plots ON CONFLICT DO NOTHING;
INSERT INTO embedding SELECT mid,vec FROM st_vectors ON CONFLICT DO NOTHING;
INSERT INTO viewer SELECT DISTINCT uid,'movielens',uid::text FROM st_ratings ON CONFLICT DO NOTHING;
INSERT INTO feedback SELECT * FROM st_ratings ON CONFLICT DO NOTHING;
INSERT INTO viewer VALUES (-1,'demo','mixed'),(-2,'demo','cold'),(-3,'demo','negative'),
                          (-4,'demo','positive'),(-5,'demo','myth') ON CONFLICT DO NOTHING;
INSERT INTO feedback VALUES (-1,97,1),(-1,1037,1),(-1,1026,-1),(-1,100,0),
                            (-3,1026,-1),(-4,97,1),(-4,1037,1),(-4,100,0),(-4,1026,0),(-5,7168,1) ON CONFLICT DO NOTHING;
