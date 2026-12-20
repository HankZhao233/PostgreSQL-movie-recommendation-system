-- 支持的词汇和句法可直接在函数里修改。只拼接固定 SQL 片段，取值由 %L 引用。
BEGIN;
CREATE OR REPLACE FUNCTION lab.ask(phrase text)
RETURNS TABLE(query_text text,answer jsonb) LANGUAGE plpgsql STABLE STRICT
SET search_path=p2,public AS $$
DECLARE
 s text:=regexp_replace(phrase,'[[:space:]？?。]','','g');
 m text[]; cond text[]:='{}'; grouping text; extreme text;
 country_en text; genre_en text; projection text; extra text; base text; op text;
BEGIN
 IF s~'^葛优在冯小刚导演的(哪些|哪几部)电影(里|中)(出演过|参演过)$' THEN
    s:='葛优出演的冯小刚导演的电影有哪些';
 ELSIF s IN ('中国最早上映的电影','中国最早的电影是哪部','最早的中国电影') THEN
    s:='中国最早的一部电影';
 END IF;
 m:=regexp_match(s,'^按(年份|类型|国家)统计');
 IF m IS NOT NULL THEN grouping:=m[1]; s:=substr(s,6); END IF;
 m:=regexp_match(s,'^(([0-9]{4})年?(至|到|-)([0-9]{4})年的?)');
 IF m IS NOT NULL THEN
   IF m[2]::int>m[4]::int THEN RAISE EXCEPTION '年份顺序有误'; END IF;
   cond:=array_append(cond,format('d.yr BETWEEN %s AND %s',m[2]::int,m[4]::int));
   s:=substr(s,length(m[1])+1);
 ELSE
   m:=regexp_match(s,'^(([0-9]{4})年(以前|以后|之前|之后)?的?)');
   IF m IS NOT NULL THEN
     op:=CASE WHEN m[3] IN ('以前','之前') THEN '<' WHEN m[3] IN ('以后','之后') THEN '>' ELSE '=' END;
     cond:=array_append(cond,format('d.yr %s %s',op,m[2]::int));
     s:=substr(s,length(m[1])+1);
   END IF;
 END IF;
 m:=regexp_match(s,'^((中国|美国|日本|英国|印度|韩国)的?)');
 IF m IS NOT NULL THEN
   country_en:='{"中国":"China","美国":"United States","日本":"Japan","英国":"United Kingdom","印度":"India","韩国":"South Korea"}'::jsonb->>m[2];
   cond:=array_append(cond,format('EXISTS (SELECT FROM p2.produced z WHERE z.mid=d.mid AND z.country=%L)',country_en));
   s:=substr(s,length(m[1])+1);
 END IF;
 IF s ~ '^葛优(出演|参演)的' THEN
   cond:=array_append(cond,'EXISTS (SELECT FROM p2.credit c JOIN p2.person_alias a USING(pid) WHERE c.mid=d.mid AND c.role=''A'' AND a.name=''葛优'')');
   s:=substr(s,6);
 END IF;
 IF s LIKE '冯小刚导演的%' THEN
   cond:=array_append(cond,'EXISTS (SELECT FROM p2.credit c JOIN p2.person_alias a USING(pid) WHERE c.mid=d.mid AND c.role=''D'' AND a.name=''冯小刚'')');
   s:=substr(s,7);
 END IF;
 m:=regexp_match(s,'^((最早|最新)(上映)?的?(一部)?)');
 IF m IS NOT NULL THEN extreme:=m[2]; s:=substr(s,length(m[1])+1); END IF;
 m:=regexp_match(s,'^((剧情|喜剧|动画|科幻|动作|爱情|犯罪)的?)');
 IF m IS NOT NULL THEN
   genre_en:='{"剧情":"Drama","喜剧":"Comedy","动画":"Animation","科幻":"Science Fiction","动作":"Action","爱情":"Romance","犯罪":"Crime"}'::jsonb->>m[2];
   cond:=array_append(cond,format('EXISTS (SELECT FROM p2.classified g WHERE g.mid=d.mid AND g.label=%L)',genre_en));
   s:=substr(s,length(m[1])+1);
 END IF;
 IF s!~'^(电影|影片)' THEN RAISE EXCEPTION '未识别的问法或人名'; END IF;
 s:=substr(s,3);
 base:=coalesce(nullif(array_to_string(cond,' AND '),''),'TRUE');
 IF grouping IS NOT NULL AND extreme IS NULL THEN
   m:=regexp_match(s,'^数量(前([1-9][0-9]?)名)?$');
   IF m IS NULL THEN RAISE EXCEPTION '分组请注明数量'; END IF;
   projection:=CASE grouping WHEN '年份' THEN 'd.yr' WHEN '国家' THEN 'j.country' ELSE 'j.label' END;
   extra:=CASE grouping WHEN '年份' THEN '' WHEN '国家' THEN ' JOIN p2.produced j USING(mid)' ELSE ' JOIN p2.classified j USING(mid)' END;
   query_text:='SELECT '||projection||' AS bucket,count(DISTINCT d.mid) AS total FROM p2.display d'||extra||
     ' WHERE '||base||' GROUP BY 1'||CASE WHEN m[2] IS NULL THEN ' ORDER BY bucket'
                           ELSE ' ORDER BY total DESC,bucket LIMIT '||m[2]::int END;
 ELSIF extreme IS NULL AND s IN ('数量','有多少部','有几部') THEN
   query_text:='SELECT count(*) AS total FROM p2.display d WHERE '||base;
 ELSIF grouping IS NULL AND s IN ('','有哪些','是哪一部','是哪部') THEN
   query_text:='SELECT d.mid,d.title,d.yr FROM p2.display d WHERE '||base;
   IF extreme IS NOT NULL THEN
     query_text:='WITH pool AS ('||query_text||') SELECT * FROM pool WHERE yr=(SELECT '||
       CASE extreme WHEN '最早' THEN 'min' ELSE 'max' END||'(yr) FROM pool) ORDER BY mid';
   ELSE query_text:=query_text||' ORDER BY d.yr,d.mid'; END IF;
 ELSE RAISE EXCEPTION '本模板无法可靠解析该问题';
 END IF;
 EXECUTE 'SELECT coalesce(jsonb_agg(x),''[]''::jsonb) FROM ('||query_text||') x' INTO answer;
 RETURN NEXT;
END $$;

CREATE OR REPLACE VIEW lab.questions(qid,question) AS VALUES
 (1,'中国最早的一部电影'), (2,'葛优在冯小刚导演的哪些电影里出演过'),
 (3,'中国最新的电影有哪些'),(4,'2025年的中国动画电影有哪些'),
 (5,'2024年至2025年中国电影有多少部'),(6,'冯小刚导演的电影有哪些'),
 (7,'葛优出演的电影有哪些'),(8,'按年份统计2024年至2025年中国电影数量'),
 (9,'按类型统计2025年中国电影数量'),(10,'2025年中国的喜剧电影有哪些'),
 (11,'2012年美国科幻电影有多少部'),(12,'按国家统计2017年电影数量前5名'),
 (13,'2010年至2015年冯小刚导演的电影有哪些'),(14,'2000年以前中国剧情电影有多少部');
CREATE OR REPLACE VIEW lab.answers AS
 SELECT q.*,a.* FROM lab.questions q CROSS JOIN LATERAL lab.ask(q.question) a;
DO $$
BEGIN
 IF (SELECT count(*) FROM lab.answers)<>14 THEN RAISE EXCEPTION 'Missing answer'; END IF;
 BEGIN
   PERFORM * FROM lab.ask('你认为最好的电影是什么');
   RAISE EXCEPTION 'Unsupported question accepted';
 EXCEPTION WHEN raise_exception THEN
   IF SQLERRM<>'未识别的问法或人名' THEN RAISE; END IF;
 END;
END $$;
COMMIT;
SELECT qid,question,jsonb_array_length(answer) AS rows,answer->0 AS first_row
FROM lab.answers ORDER BY qid;
SELECT * FROM lab.answers WHERE qid<=2 ORDER BY qid;
