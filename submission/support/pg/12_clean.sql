-- PostgreSQL 18。对齐旧版的 Unicode 片名键、英文剧情词集与人员名单规则。
CREATE OR REPLACE FUNCTION lab.title_key(s text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT AS $$
 -- pg_unicode_fast 会将某些附标归入字母。旧匹配键舍去这类附标。
 -- 下列范围取自 Unicode 16 的 U+0900 至 U+0DFF 中 General Category 为 M 的字符。
 -- 仅用于复现本批数据的保守排重规则。原文保留，键相同不能证明是同一部片。
 SELECT regexp_replace(
   regexp_replace(casefold(normalize(s,NFKC) COLLATE "pg_unicode_fast"),'[^[:alnum:]]+','','g') COLLATE "C",
   U&'[\0900-\0903\093A-\093C\093E-\094F\0951-\0957\0962-\0963\0981-\0983\09BC\09BE-\09C4\09C7-\09C8\09CB-\09CD\09D7\09E2-\09E3\09FE'
   || U&'\0A01-\0A03\0A3C\0A3E-\0A42\0A47-\0A48\0A4B-\0A4D\0A51\0A70-\0A71\0A75\0A81-\0A83\0ABC\0ABE-\0AC5\0AC7-\0AC9\0ACB-\0ACD\0AE2-\0AE3\0AFA-\0AFF'
   || U&'\0B01-\0B03\0B3C\0B3E-\0B44\0B47-\0B48\0B4B-\0B4D\0B55-\0B57\0B62-\0B63\0B82\0BBE-\0BC2\0BC6-\0BC8\0BCA-\0BCD\0BD7'
   || U&'\0C00-\0C04\0C3C\0C3E-\0C44\0C46-\0C48\0C4A-\0C4D\0C55-\0C56\0C62-\0C63\0C81-\0C83\0CBC\0CBE-\0CC4\0CC6-\0CC8\0CCA-\0CCD\0CD5-\0CD6\0CE2-\0CE3\0CF3'
   || U&'\0D00-\0D03\0D3B-\0D3C\0D3E-\0D44\0D46-\0D48\0D4A-\0D4D\0D57\0D62-\0D63\0D81-\0D83\0DCA\0DCF-\0DD4\0DD6\0DD8-\0DDF\0DF2-\0DF3]',
   '','g')
$$;
CREATE OR REPLACE FUNCTION lab.plot_terms(s text) RETURNS text[]
LANGUAGE sql IMMUTABLE STRICT AS $$
 SELECT array_agg(DISTINCT x[1]) FROM regexp_matches(lower(s COLLATE "pg_unicode_fast") COLLATE "C",'[a-z]{5,}','g') AS x
 WHERE x[1]<>ALL(string_to_array('which their about other where there after first while being before through without during against family himself herself between later finds woman young mother father would could arrives group another years again story decides people takes wants starts friend friends',' '))
$$;
CREATE OR REPLACE FUNCTION lab.credit_names(raw text) RETURNS text[]
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE x text; names text[]:='{}'; n int;
BEGIN
 FOREACH x IN ARRAY regexp_split_to_array(coalesce(raw,''),E'[\\r\\n;,]|\\s+(and|&)\\s+') LOOP
    x:=btrim(x,E' \t\n\r');
    CONTINUE WHEN x='';
    x:=regexp_replace(x,'^(and|with|voices|y)\s+','');
    n:=cardinality(names);
    IF cardinality(regexp_split_to_array(x,'\s+'))>5 OR x~*'\m(follows|compete|brothers|as|they)\M' THEN RETURN NULL;
    ELSIF x IN ('Jr.','Jr','Sr.','Sr','II','III') AND n>0 THEN names[n]:=names[n]||' '||x;
    ELSIF length(x) NOT BETWEEN 2 AND 48 OR (x COLLATE "pg_unicode_fast")!~'^[[:alnum:]_ .''’À-ž-]+$'
       OR x~*'[0-9]|\m(unknown|director|actor|cast|voice|featuring|starring|various|guest|himself|herself|credited)\M'
    THEN RETURN NULL;
    ELSE names:=array_append(names,x); END IF;
 END LOOP;
 RETURN ARRAY(SELECT v FROM unnest(names) WITH ORDINALITY z(v,idx) GROUP BY v ORDER BY min(idx));
END $$;
-- 只解码百分号后两位十六进制代表的 UTF-8 字节。和 URI 的 path 部分一致。
CREATE OR REPLACE FUNCTION lab.wiki_id(url text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT AS $$
 SELECT convert_from(string_agg(CASE WHEN length(m[1])=3 THEN decode(substr(m[1],2),'hex')
          ELSE convert_to(m[1],'UTF8') END,''::bytea ORDER BY ord),'UTF8')
 FROM regexp_matches(substr(url,length('https://en.wikipedia.org/wiki/')+1),'(%[0-9A-Fa-f]{2}|.)','g')
 WITH ORDINALITY z(m,ord)
$$;
