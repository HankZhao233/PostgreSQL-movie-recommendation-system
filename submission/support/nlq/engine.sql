-- Generated SQL comes exclusively from fixed productions and quoted values.
CREATE SCHEMA IF NOT EXISTS qa4;
CREATE OR REPLACE VIEW qa4.people AS
 SELECT pid,name FROM p2.person_alias
 UNION
 SELECT p.pid,n.name FROM p2.person p JOIN (VALUES
 ('Ge You','葛优'),('You Ge','葛优'),('Xiaogang Feng','冯小刚'),('Yimou Zhang','张艺谋'),
 ('Christopher Nolan','诺兰'),('Jackie Chan','成龙'),('Andy Lau','刘德华'),
 ('Stephen Chow','周星驰'),('Jet Li','李连杰'),('Tom Hanks','汤姆汉克斯')
 ) n(en,name) ON n.en=p.display_name;

CREATE OR REPLACE FUNCTION qa4.fields(q text) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE STRICT AS $f$
DECLARE s text:=regexp_replace(q,'[[:space:]，。？?、！：,]','','g');
    c text[];g text[];a text[];d text[];ys int[];lo int;hi int;cap int;
BEGIN
 -- A conservative closed domain. Unknown requests are never executed as fragments of SQL.
 IF char_length(q)>100 OR length(s)<3 OR s~'[;；''"=$\\]|--|/\*|删除|更新|插入|修改|清空|DROP|SELECT'
   OR s~'票房|评分|豆瓣|票价|时长|片长|推荐|好看|适合|今年|明年|去年|周末|以外|排除|不要|除了|或者|或|改编|评分|平均|场次|最喜欢|第[二三四五]|第二'
 THEN RETURN NULL; END IF;
 SELECT array_agg(DISTINCT v) INTO c FROM (VALUES
 ('中国|国产','China'),('美国','United States'),('日本','Japan'),('法国','France'),
 ('德国','Germany'),('英国','United Kingdom'),('印度','India'),('韩国','South Korea'),
 ('意大利','Italy'),('西班牙','Spain'),('香港','Hong Kong')
 )m(k,v) WHERE s~k;
 SELECT array_agg(DISTINCT v) INTO g FROM (VALUES
 ('动作','Action'),('剧情','Drama'),('爱情','Romance'),('科幻','Science Fiction'),
 ('喜剧','Comedy'),('犯罪','Crime'),('动画','Animation'),('恐怖','Horror'),
 ('奇幻','Fantasy'),('冒险','Adventure'),('悬疑','Mystery'),('战争','War'),('纪录','Documentary')
 )m(k,v) WHERE s~k;
 SELECT array_agg(v) INTO a FROM unnest(ARRAY['葛优','成龙','刘德华','周星驰','李连杰','汤姆汉克斯']) v WHERE strpos(s,v)>0;
 SELECT array_agg(v) INTO d FROM unnest(ARRAY['冯小刚','张艺谋','诺兰']) v WHERE strpos(s,v)>0;
 IF cardinality(c)>1 OR cardinality(g)>1 OR cardinality(a)>1 OR cardinality(d)>1
   OR (s~'导演|执导|掌镜' AND d IS NULL) OR (s~'参演|出演|主演' AND a IS NULL)
   OR s~'(葛优|成龙|刘德华|李连杰|汤姆汉克斯|周星驰)(导演|执导)|(冯小刚|张艺谋|诺兰)(出演|参演)'
 THEN RETURN NULL; END IF;
 SELECT array_agg(m[1]::int ORDER BY n) INTO ys FROM regexp_matches(s,'([0-9]{4})','g') WITH ORDINALITY AS a(m,n);
 IF s~'[0-9]{5}' OR cardinality(ys)>2 OR s~'前[0-9]{3,}名' THEN RETURN NULL; END IF;
 IF cardinality(ys)=2 THEN
   IF ys[1]>ys[2] OR s!~'[0-9]{4}年?(至|到|-|和)[0-9]{4}' OR (s~'[0-9]{4}年?和' AND ys[2]<>ys[1]+1) THEN RETURN NULL; END IF;
   lo:=ys[1];hi:=ys[2];
 ELSIF cardinality(ys)=1 THEN
   CASE
    WHEN s~'[0-9]年?(及以前|及之前|及更早|及以下)' THEN hi:=ys[1];
    WHEN s~'[0-9]年?(及以后|及之后|及更晚|及以上|起)' THEN lo:=ys[1];
    WHEN s~'[0-9]年?(以前|之前)' THEN hi:=ys[1]-1;
    WHEN s~'[0-9]年?(以后|之后)' THEN lo:=ys[1]+1;
    ELSE lo:=ys[1];hi:=ys[1];
   END CASE;
 END IF;
 cap:=substring(s FROM '前([0-9]{1,2})名')::int;
 IF cap=0 OR (s~'前[0-9]{1,2}名' AND cap IS NULL) THEN RETURN NULL; END IF;
 IF s!~'电影|影片|片子|片名|作品|拍了|上映|片单|国产|类型|题材|年|国别|片|部' THEN RETURN NULL; END IF;
 RETURN jsonb_strip_nulls(jsonb_build_object('country',c[1],'genre',g[1],'actor',a[1],
       'director',d[1],'lo',lo,'hi',hi,'topn',cap));
END $f$;

-- Competitive keyword classifier sharing the same filters and SQL back end.
CREATE OR REPLACE FUNCTION qa4.cue(q text) RETURNS text LANGUAGE sql IMMUTABLE STRICT AS $f$
 SELECT CASE
  WHEN q~'按年份|按上映年份|按年|分年份|逐年|各年|每年|年份分布|年度分布|哪几年' THEN 'year'
  WHEN q~'按类型|按题材|分类|分类型|每种类型|每个类型|类型分布|各类型|各类' THEN 'genre'
  WHEN q~'按国家|按国别|分国家|各国|每个国家|按出品国|国家分布|出品国分布' THEN 'country'
  WHEN q~'最早|最先|第一部|年份最小' THEN 'first'
  WHEN q~'最新|最晚|最后|最近上映|年份最大' THEN 'last'
  WHEN q~'多少|几部|总数|数量|合计|计数|数一数|总计' THEN 'count'
  WHEN q~'哪些|有什么|片名|清单|片单|列出|找出|列一下' THEN 'list'
 END
$f$;

CREATE OR REPLACE FUNCTION qa4.legacy(q text) RETURNS TABLE(stmt text,ans jsonb) LANGUAGE plpgsql STABLE AS $f$
BEGIN
 RETURN QUERY SELECT query_text,answer FROM lab.ask(q);
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT IN ('年份顺序有误','未识别的问法或人名','分组请注明数量','本模板无法可靠解析该问题') THEN RAISE; END IF;
END $f$;

CREATE OR REPLACE FUNCTION qa4.compile(op text,x jsonb) RETURNS text LANGUAGE plpgsql IMMUTABLE STRICT AS $f$
DECLARE cond text[]:='{}'; sql0 text;proj text;ex text:='';k text;cap int:=(x->>'topn')::int;
BEGIN
 IF op NOT IN ('list','count','first','last','genre','country','year')
   OR (cap IS NOT NULL AND (cap NOT BETWEEN 1 AND 99 OR op NOT IN ('year','country','genre')))
   OR (x->>'lo')::int>(x->>'hi')::int THEN RETURN NULL; END IF;
 IF x ? 'lo' THEN cond:=array_append(cond,format('d.yr >= %s',(x->>'lo')::int)); END IF;
 IF x ? 'hi' THEN cond:=array_append(cond,format('d.yr <= %s',(x->>'hi')::int)); END IF;
 IF x ? 'country' THEN cond:=array_append(cond,format('EXISTS (SELECT FROM p2.produced z WHERE z.mid=d.mid AND z.country=%L)',x->>'country')); END IF;
 IF x ? 'genre' THEN cond:=array_append(cond,format('EXISTS (SELECT FROM p2.classified z WHERE z.mid=d.mid AND z.label=%L)',x->>'genre')); END IF;
 FOREACH k IN ARRAY ARRAY['actor','director'] LOOP
   IF x ? k THEN
    cond:=array_append(cond,format('EXISTS (SELECT FROM p2.credit c JOIN qa4.people a USING(pid) WHERE c.mid=d.mid AND c.role=%L AND a.name=%L)',
       CASE WHEN k='actor' THEN 'A' ELSE 'D' END,x->>k));
   END IF;
 END LOOP;
 sql0:=' WHERE '||coalesce(nullif(array_to_string(cond,' AND '),''),'TRUE');
 IF op IN ('country','genre','year') THEN
   proj:=CASE op WHEN 'country' THEN 'j.country' WHEN 'genre' THEN 'j.label' ELSE 'd.yr' END;
   ex:=CASE op WHEN 'country' THEN ' JOIN p2.produced j USING(mid)' WHEN 'genre' THEN ' JOIN p2.classified j USING(mid)' ELSE '' END;
   RETURN 'SELECT '||proj||' AS bucket,count(DISTINCT d.mid) AS total FROM p2.film d'||ex||sql0||
      ' GROUP BY 1'||CASE WHEN cap IS NULL THEN ' ORDER BY bucket' ELSE ' ORDER BY total DESC,bucket LIMIT '||cap END;
 ELSIF op='count' THEN RETURN 'SELECT count(*) AS total FROM p2.film d'||sql0;
 END IF;
 sql0:='SELECT d.mid,d.title,d.yr FROM p2.display d'||sql0;
 IF op='list' THEN RETURN sql0||' ORDER BY d.yr,d.mid'; END IF;
 RETURN 'WITH pool AS ('||sql0||') SELECT * FROM pool WHERE yr=(SELECT '||
    CASE op WHEN 'first' THEN 'min' ELSE 'max' END||'(yr) FROM pool) ORDER BY mid';
END $f$;

CREATE OR REPLACE FUNCTION qa4.execute_plan(op text,x jsonb) RETURNS TABLE(stmt text,ans jsonb)
LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $f$
BEGIN
 stmt:=qa4.compile(op,x);
 IF stmt IS NOT NULL THEN
    EXECUTE 'SELECT coalesce(jsonb_agg(rowdata),''[]''::jsonb) FROM ('||stmt||') rowdata' INTO ans;
 END IF;
 RETURN NEXT;
END $f$;

-- Joint inference policy. A rejection produces neither SQL nor any data.
CREATE OR REPLACE FUNCTION qa4.route(method text, cue text, predicted text, confidence float8, tau float8)
RETURNS text LANGUAGE sql IMMUTABLE AS $f$
 SELECT CASE WHEN method='cue' THEN cue
             WHEN method IN ('qwen4','qwen4few') THEN nullif(predicted,'reject')
             WHEN method='hybrid' AND cue IS NOT NULL THEN cue
             WHEN confidence>=tau THEN nullif(predicted,'reject') END
$f$;

-- Separate diagnostic for exactly two grouping phrases, only one of which is positive.
-- It is deliberately not included in the original policy selection.
CREATE OR REPLACE FUNCTION qa4.scoped(q text) RETURNS text LANGUAGE sql IMMUTABLE STRICT AS $f$
 SELECT CASE WHEN count(*)=2 AND count(DISTINCT m[2])=2 AND count(*) FILTER(WHERE m[1]='不')=1
        THEN max(CASE m[2] WHEN '年份' THEN 'year' WHEN '类型' THEN 'genre' ELSE 'country' END)
             FILTER(WHERE m[1] IS NULL) END
 FROM regexp_matches(q,'(不)?按(年份|类型|国家)','g') AS matches(m)
$f$;
