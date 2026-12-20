"""Short Chinese questions -> allowlisted predicates, exact spelling for enrolled people."""
import re
COUNTRY={'中国':'China','美国':'United States','日本':'Japan','英国':'United Kingdom','印度':'India','韩国':'South Korea'}
GENRE={'剧情':'Drama','喜剧':'Comedy','动画':'Animation','科幻':'Science Fiction','动作':'Action','爱情':'Romance','犯罪':'Crime'}
PEOPLE={'葛优':'A','冯小刚':'D'}
CASES=[
'中国最早的一部电影',
'葛优在冯小刚导演的哪些电影里出演过',
'中国最新的电影有哪些',
'2025年的中国动画电影有哪些',
'2024年至2025年中国电影有多少部',
'冯小刚导演的电影有哪些',
'葛优出演的电影有哪些',
'按年份统计2024年至2025年中国电影数量',
'按类型统计2025年中国电影数量',
'2025年中国的喜剧电影有哪些',
'2012年美国科幻电影有多少部',
'按国家统计2017年电影数量前5名',
'2010年至2015年冯小刚导演的电影有哪些',
'2000年以前中国剧情电影有多少部'
]
def query(question):
    s=re.sub(r'[\s？?。]','',question)
    filters=[]
    if re.fullmatch(r'葛优在冯小刚导演的(?:哪些|哪几部)电影(?:里|中)(?:出演过|参演过)',s):
        s='葛优出演的冯小刚导演的电影有哪些'
    if s in ('中国最早上映的电影','中国最早的电影是哪部','最早的中国电影'):
        s='中国最早的一部电影'
    group=None
    match=re.match(r'按(年份|类型|国家)统计',s)
    if match:
        group=match[1]
        s=s[match.end():]
    def eat(pattern):
        nonlocal s
        m=re.match(pattern,s)
        if m:s=s[m.end():]
        return m
    span=eat(r'(\d{4})年?(?:至|到|-)(\d{4})年的?')
    if span:
        lo,hi=int(span[1]),int(span[2])
        if lo>hi: raise ValueError("年份顺序有误")
        filters.append(f"d.yr BETWEEN {lo} AND {hi}")
    else:
        y=eat(r'(\d{4})年(以前|以后|之前|之后)?的?')
        if y:
            op={None:'=','以前':'<','之前':'<','以后':'>','之后':'>'}[y[2]]
            filters.append(f'd.yr {op} {int(y[1])}')
    c=eat('('+'|'.join(COUNTRY)+')的?')
    if c:
        filters.append(f"EXISTS (SELECT FROM produced z WHERE z.mid=d.mid AND z.country='{COUNTRY[c[1]]}')")
    for person,role in PEOPLE.items():
        verb='(?:出演|参演)' if role=='A' else '导演'
        if eat(person+verb+'的'):
            filters.append(f"EXISTS (SELECT FROM credit c JOIN person_alias a USING(pid) WHERE c.mid=d.mid AND c.role='{role}' AND a.name='{person}')")
    extreme=eat(r'(最早|最新)(?:上映)?的?(?:一部)?')
    genre=eat('('+'|'.join(GENRE)+')的?')
    if genre:
        filters.append(f"EXISTS (SELECT FROM classified g WHERE g.mid=d.mid AND g.label='{GENRE[genre[1]]}')")
    if not eat('电影|影片'): raise ValueError('未识别的问法或人名')
    where=' AND '.join(filters) or 'TRUE'
    if group and not extreme:
        m=re.fullmatch(r'数量(?:前([1-9]\d?)名)?',s)
        if not m: raise ValueError("分组请注明数量")
        col,join={'年份':('d.yr',''),'国家':('j.country',' JOIN produced j USING(mid)'),
                  '类型':('j.label',' JOIN classified j USING(mid)')}[group]
        tail=(' ORDER BY total DESC,bucket LIMIT '+str(int(m[1]))) if m[1] else ' ORDER BY bucket'
        return f"SELECT {col} AS bucket,count(DISTINCT d.mid) AS total FROM display d{join} WHERE {where} GROUP BY 1"+tail
    if not extreme and s in ('数量','有多少部','有几部'):
        return 'SELECT count(*) AS total FROM display d WHERE '+where
    if group or s not in ('','有哪些','是哪一部','是哪部'): raise ValueError("本模板无法可靠解析该问题")
    base="SELECT d.mid,d.title,d.yr FROM display d WHERE "+where
    if extreme:
        fn='min' if extreme[1]=='最早' else 'max'
        return f"WITH pool AS ({base}) SELECT * FROM pool WHERE yr=(SELECT {fn}(yr) FROM pool) ORDER BY mid"
    return base+" ORDER BY d.yr,d.mid"

if __name__=="__main__":
    import sys
    print(query(''.join(sys.argv[1:]))+';')
