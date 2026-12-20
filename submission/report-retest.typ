// FilmDB · Project 2 · 中文论文稿。正文与附录中的 SQL 编号互链。
#set document(title:"FilmDB 的扩充、相似电影检索与个性化推荐",keywords:("电影推荐","PostgreSQL","协同过滤","自然语言查询"))
#let serif-font = ("Libertinus Serif", "Noto Serif SC")
#let sans-font = ("Noto Sans SC",)
#let mono-font = ("Consolas", "Noto Sans SC")
// 全文只用一组蓝灰色。比较曲线同时使用虚实线和不同标记。
#let ink = rgb("#192632")
#let navy = rgb("#152F4A")
#let series = rgb("#234E77")
#let comparison = rgb("#60758A")
#let slate = rgb("#465B6F")
#let line-color = rgb("#AABAC9")
#let tint = rgb("#E2EBF4")
#let code-bg = rgb("#F0F4F8")
#let neutral = rgb("#EDF0F4")

#let nd = [NDCG@10]
#let rten = [Recall@10]
#let sec-ref(target) = [第 #ref(target, supplement: none) 节]
#let esep = [#h(5pt)#text(fill:line-color)[·]#h(5pt)]
#let part-a = [Task 1　数据库扩充与关系设计]
#let part-b = [Task 2　相似电影检索]
#let part-c = [Task 3　个性化电影推荐]
#let part-d = [Task 4　自然语言查询]
// 每组材料随正文排版。页脚列出本页涉及的脚本与实验记录。
#let sources(title,files)=metadata((source:true,title:title,files:files))
#let markers(n)=query(metadata).filter(it=>type(it.value)==dictionary and it.value.at("source",default:false) and it.location().page()<=n)

#set page(
  paper:"a4", margin:(left:21mm,right:21mm,top:20mm,bottom:20mm),
  header-ascent: 30%,footer-descent: 32%,
  header:context {
    let n=counter(page).get().first()
    let part=if n==1 {[摘要与实验环境]} else {markers(n).last().value.title}
    set text(font:sans-font,size:8.5pt,fill:slate)
    grid(columns:(auto,1fr,auto),align:horizon,
      text(weight:"bold",tracking:0.075em,fill:navy)[FILMDB],
      [#h(8pt)数据库原理　/　Project 2], part)
    v(3pt)
    line(length:100%,stroke:0.55pt+navy)
  },
  footer:context {
    let n=counter(page).get().first()
    let info=if n>1 {
      let all=markers(n)
      let cur=all.filter(m=>m.location().page()==n)
      let old=all.filter(m=>m.location().page() < n)
      if cur.len()==0 or (old.len()>0 and cur.first().location().position().y>24mm and old.last().value.title==cur.first().value.title) {
        cur=(old.last(),)+cur
      }
      let files=cur.map(m=>m.value.files).flatten().dedup()
      set par(justify:false,leading:0.32em)
      files.map(f=>box(raw(f.split("/").last()))).join(esep)
    }
    set text(font:serif-font,size:8.2pt,fill:slate)
    show raw.where(block:false):set text(font:mono-font,size:7.3pt,fill:slate)
    line(length:100%,stroke:0.4pt+line-color)
    v(3.4pt)
    grid(columns:(1fr,auto),align:horizon,
      if n==1 {[数据库系统课程项目　·　电影推荐与查询]} else {info},
      text(size:9pt,fill:navy)[#n#h(4pt)/#h(4pt)#counter(page).final().first()])
  },
)
#set text(font:serif-font,size:10.7pt,lang:"zh",fill:ink)
#set par(justify:true,leading:0.57em,spacing:0.84em,first-line-indent:0pt)
#let heading-numbering(..nums) = {
  let n=nums.pos()
  if n.len()==1 and n.first()<=4 { return "Task "+str(n.first()) }
  if n.len()==2 {
    if n.first()<=4 {return numbering("1.1",..n)}
    if n.first()==5 {return "A."+str(n.at(1))}
  }
  if n.len()==3 and n.first()==4 {return numbering("1.1.1",..n)}
  none
}
#set heading(numbering:heading-numbering)
#show link:set text(fill:series)

#show heading:set block(above:10pt,below:6pt)
#show heading.where(level:1):set text(font:serif-font,size:19pt,weight:"bold",fill:navy)
#show heading.where(level:1):set block(above:0pt,below:10pt)
#show heading.where(level:2):set text(font:serif-font,size:14pt,weight:"bold",fill:navy)
#show heading.where(level:3):set text(font:sans-font,size:11.9pt,weight:"bold",fill:ink)
#show heading.where(level:4):set text(font:sans-font,size:10.6pt,weight:"bold",fill:navy)
#let key(body)=text(weight:"bold",fill:navy,body)
#let accent(body)=text(fill:series,weight:"bold",body)
#let thead(body)=text(fill:ink,weight:"bold",body)
#let hi(body)=text(fill:series,weight:"bold",body)
#let labelcap(label,caption)=block(above:7pt,below:4.5pt,sticky:true)[
  #set text(font:serif-font,size:9.45pt,fill:ink)
  #set par(leading:0.42em,justify:false)
  #text(weight:"bold",fill:navy)[#label]#h(0.9em)#caption
]
#let figcap(n,caption)=block(above:4pt,below:6pt,inset:(bottom:1pt),breakable:false)[
  #set text(font:serif-font,size:9.35pt,fill:slate)
  #set par(leading:0.42em,justify:false)
  #align(center)[#text(fill:navy,weight:"bold")[图 #n]#h(0.85em)#caption]
]
#let note(body)=block(above:4pt,below:3pt,inset:(top:1.5pt,bottom:3pt),text(size:9.4pt,fill:slate,body))
#let conclusion(num,body)=block(above:13pt,below:0pt,breakable:false,
  stroke:(top:0.75pt+navy),inset:(top:7pt))[
  #text(font:sans-font,weight:"bold",fill:navy)[Task #num　结论]#h(1em)#body
]
#let lead(body)=block(above:4pt,below:5pt,body)
#let small-block(body)=text(size:9.9pt,body)
#show raw.where(block:false):set text(font:mono-font,fill:navy)
#show raw.where(block:true):set text(font:mono-font,size:9.25pt,fill:ink)
#let codeblock(body)=block(width:100%,inset:(left:9pt,right:3pt,top:3pt,bottom:3pt),stroke:(left:0.65pt+line-color),above:3pt,below:5pt,body)
#let qcode(body)=text(size:9.2pt,codeblock(body))
#show table:set text(font:sans-font,size:9.55pt,fill:ink)
#show table:set par(justify:false,leading:0.5em)

// 正文编号跳到附录，附录编号返回正文中首次引用该段查询的位置。
#let sql-ref(id) = box({
  metadata("back-" + id)
  link(label("sql-" + id), text(font: sans-font, size: 9pt, weight: "bold", fill: series)[SQL #id])
})
#let sql-title(id, title) = block(above: 8pt, below: 2pt, sticky: true)[
  #set text(font: sans-font, size: 10.6pt, weight: "bold")
  #context link(query(metadata.where(value: "back-" + id)).first().location())[
    #text(fill: series)[SQL #id]
  ]
  #h(6pt)#text(fill: navy, title)
]

#let qaout(body) = block(above: 2pt, below: 4pt, {
  set text(font: sans-font, size: 9.6pt)
  text(fill: series, weight: "bold", [返回])
  h(6pt)
  body
})

// 4.2 的示意图用毫米定位，导出 PDF 时文字和连线仍为矢量。
// 数据图使用 support/nlq/attention.py 从已保存权重提取的实测值。
#let tr-examples = json("evidence/qa4/attention.json").examples
#let tr-at(x, y, w, h, body, bg: none, edge: none, r: 0, a: center + horizon) = {
  place(top + left, dx:x*1mm, dy:y*1mm, rect(
    width:w*1mm, height:h*1mm, inset:0pt, radius:r*1mm, stroke:edge, fill:bg,
    align(a, body)
  ))
}
#let tr-txt(s, c, body, bold:false) = text(
  font:sans-font, size:s*1pt, fill:c, weight:if bold {"bold"} else {"regular"}, body)
#let tr-line(x,y,u,v,c:slate,t:0.8pt,tip:false) = {
  place(top+left, line(start:(x*1mm,y*1mm),end:(u*1mm,v*1mm),stroke:t+c))
  if tip {
    let dx=if u==x {0} else if u > x {1} else {-1}
    let dy=if v==y {0} else if v > y {1} else {-1}
    for z in (-1,1) {
      place(top+left,line(start:(u*1mm,v*1mm),
        end:((u - 1.55*dx + 0.95*z*dy)*1mm,(v - 1.55*dy + 0.95*z*dx)*1mm),stroke:t+c))
    }
  }
}
#let tr-wrap(height-mm, draw) = block(width:100%,above:4pt,below:6pt,breakable:false,{
  set par(justify:false, leading:0.36em,spacing:0pt)
  set text(font:sans-font,size:9pt,fill:ink)
  align(center,box(width:168mm,height:height-mm*1mm,draw()))
})

#let tr-route() = tr-wrap(45,()=>{
  tr-at(0,8,41,29,[],bg:navy,r:1.8)
  tr-at(0,10,41,6,tr-txt(8.6,rgb("#D4E2F1"),[中文问句],bold:true))
  tr-at(0,17,41,16,tr-txt(10.1,white,[冯小刚掌镜、葛优\ 参演的片子能报下\ 名字吗？]))
  for (iy,heading,detail,bg,col) in (
    (1,[Transformer · 选操作],[列片名　0.6473 > 0.55],tint,series),
    (25,[PostgreSQL · 提取条件],[导演　冯小刚　演员　葛优],neutral,comparison)
  ) {
    tr-at(52,iy,60,19,[],bg:bg,r:1.6)
    tr-at(52,iy+2,60,7,tr-txt(10.3,col,heading,bold:true))
    tr-at(52,iy+10,60,6,tr-txt(9.4,ink,detail))
    tr-line(46,iy+9.5,51,iy+9.5,c:col,tip:true)
    tr-line(112,iy+9.5,117,iy+9.5,c:col)
  }
  for (x1,x2) in ((41,46),(117,122)) {
    let x=if x1==41 {x2} else {x1}
    tr-line(x,10.5,x,34.5)
    tr-line(x1,22.5,x2,22.5,tip:x1==117)
  }
  tr-at(123,4,45,37,[],bg:code-bg,r:1.8)
  tr-at(123,6,45,8,tr-txt(10.2,navy,[执行 SQL · 3 部],bold:true))
  tr-line(128,14,163,14,c:line-color,t:0.55pt)
  for (i,name) in ("天下无贼","非诚勿扰","私人订制").enumerate() {
    tr-at(123,15.5+7.5*i,45,7,tr-txt(9.7,ink,[《#name》]))
  }
})

#let tr-model() = tr-wrap(87,()=>{
  let tags=tr-examples.at(1).tokens
  tr-at(0,0,33,9,tr-txt(9.3,navy,[字符与位置],bold:true),a:left+horizon)
  for (i,t) in tags.enumerate() {
    let x=33+11.1*i
    let bg=if i==0 {navy} else if i < 6 {code-bg} else {tint}
    tr-at(x,0,10,8,tr-txt(9.4,if i==0 {white} else if i < 6 {ink} else {series},t,bold:true),bg:bg,r:1)
    tr-at(x,8.5,10,5,tr-txt(8,slate,str(i)))
  }
  tr-at(134,0,34,8,tr-txt(8.6,slate,[填充 × 39]),edge:0.65pt+line-color,r:1)
  tr-at(134,8.5,34,5,tr-txt(8,slate,[9 至 47]))
  tr-line(33,14,33,15.5)
  tr-line(33,15.5,132,15.5)
  tr-line(132,14,132,15.5)
  tr-line(38,15.5,38,20,tip:true)
  tr-at(0,21,48,12,tr-txt(9.3,navy,[字符向量 + 位置编码],bold:true),bg:code-bg,r:1.4)
  tr-at(0,34,48,9,tr-txt(9,slate,[每个位置 48 维]))
  tr-line(48,27,54,27,c:series,tip:true)
  tr-at(55,20,72,48.5,[],bg:tint,r:1.8)
  tr-at(55,21,72,6,tr-txt(9.4,series,[依次通过两层编码器],bold:true))
  tr-at(55,27,72,6,tr-txt(8.8,navy,[归一化后，每个头分别计算 Q、K、V]))
  for j in range(4) {
    tr-at(58+j*16.7,34,15.7,11,tr-txt(8.8,white,[头 #(j+1)\ 12 维]),bg:series,r:1)
    tr-line(65.85+j*16.7,45,65.85+j*16.7,48,c:series,tip:true)
  }
  tr-at(58,48.8,65.8,7,tr-txt(8.9,navy,[拼接成 48 维 → 投影 + 残差]),bg:white,r:0.8)
  tr-at(58,58,65.8,7.5,tr-txt(8.9,navy,[前馈网络　48 → 96 → 48　+ 残差]),bg:white,r:0.8)
  tr-line(127,26.5,132.5,26.5,c:series,tip:true)
  tr-at(133.5,21,34.5,11,tr-txt(9.3,navy,[取句首 CLS],bold:true),bg:code-bg,r:1)
  tr-line(150.75,32,150.75,36,tip:true)
  tr-at(133.5,37,34.5,14,tr-txt(9.2,navy,[归一化与分类\ 48 → 8]),bg:code-bg,r:1)
  tr-line(150.75,51,150.75,55,tip:true)
  tr-at(133.5,56,34.5,11,tr-txt(9.6,white,[八类概率],bold:true),bg:navy,r:1)
  tr-at(0,54,48,13,tr-txt(9.5,comparison,[训练标签　计数],bold:true),bg:neutral,r:1.3)
  tr-line(24,67,24,78,c:comparison)
  tr-line(24,78,52,78,c:comparison,tip:true)
  tr-line(150.75,67,150.75,78,c:comparison)
  tr-line(150.75,78,130,78,c:comparison,tip:true)
  tr-at(53,72.5,76,11,tr-txt(9.4,comparison,[计算交叉熵 → 反向传播求梯度 → 更新参数],bold:true),bg:neutral,r:1.2)
})

#let tr-heat() = tr-wrap(47,()=>{
  let palette=(rgb("#F0F4F8"),rgb("#DFE8F2"),rgb("#C6D7E8"),rgb("#A9C2DA"),
    rgb("#87A9C9"),rgb("#436C96"),rgb("#2A4F77"),rgb("#122F4F"))
  for (i,row) in tr-examples.enumerate() {
    let x=i*86
    tr-at(x,0,82,7,tr-txt(10,navy,row.question,bold:true),a:left+horizon)
    for (j,token) in row.tokens.enumerate() {
      let col=if j>5 {series} else {slate}
      tr-at(x+11+j*7.9,7,7.5,6,tr-txt(if j==0 {7.6} else {8.7},col,token,bold:true))
    }
    for (h,weights) in row.attention.enumerate() {
      let y=13.5+6.7*h
      tr-at(x,y,10.4,6.2,tr-txt(8.3,slate,[头 #(h+1)]))
      for (j,w) in weights.enumerate() {
        let tone=(0.005,0.05,0.1,0.2,0.3,0.5,0.75).filter(z=>w>=z).len()
        let label=if w < 0.005 {"·"} else {str(int(calc.round(w*100)))}
        tr-at(x+11+j*7.9,y,7.5,6.2,tr-txt(8.5,if tone>=5 {white} else {navy},label,bold:w>=0.2),bg:palette.at(tone),r:0.55)
      }
    }
  }
  tr-at(0,41,168,5,tr-txt(8.2,slate,[每行在取整前合计 100%。格内数字为百分比，点表示权重小于 0.5%，省略填充位置。]),a:left+horizon)
})

// 坐标单位统一为毫米。数据值仅在输出数值标签时舍入。
#let chart-grid=rgb("#D2DCE6")
#let seg(x,y,u,v,c:chart-grid,w:0.45pt,dash:none)=place(top+left,
  line(start:(x*1mm,y*1mm),end:(u*1mm,v*1mm),stroke:(paint:c,thickness:w,dash:dash)))
#let dot(x,y,c,sq:false,r:0.97,open:false)={
  let fill=if open {white} else {c}
  let edge=if open {0.95pt+c} else {0.4pt+white}
  place(top+left,dx:(x - r)*1mm,dy:(y - r)*1mm,
    if sq {rect(width:2*r*1mm,height:2*r*1mm,fill:fill,stroke:edge)}
    else {circle(radius:r*1mm,fill:fill,stroke:edge)})
}
#let lab(x,y,w,label,c:slate,s:8.8,b:false,a:center)=tr-at(x,y - 2.6,w,5.2,tr-txt(s,c,label,bold:b),a:a+horizon)
#let fix(x,k,sign:false)={
  let u=calc.pow(10,k)
  let m=int(calc.round(calc.abs(x)*u))
  let f=str(calc.rem(m,u))
  (if m==0 {""} else if x < 0 {"−"} else if sign {"+"} else {""})+str(calc.quo(m,u))+"."+"0"*(k - f.len())+f
}
#let trace(xx,yy,col,alt:false)={
  assert(xx.len()==yy.len())
  for i in range(1,xx.len()) {
    seg(xx.at(i - 1),yy.at(i - 1),xx.at(i),yy.at(i),c:col,w:1.15pt,dash:if alt {"dashed"} else {none})
  }
  for (i,x) in xx.enumerate() {dot(x,yy.at(i),col,sq:alt,open:alt)}
}
#let legend(x,y,title,c,alt:false)={
  seg(x,y,x+10,y,c:c,w:1.1pt,dash:if alt {"dashed"} else {none})
  dot(x+5,y,c,sq:alt,open:alt)
  lab(x+12,y,52,title,c:c,a:left)
}
#let score-diff-figure()=tr-wrap(56,()=>{
  // 直接取表内的共同好评人数，避免将五位小数当成真实交点。
  let sim(n,m,p)=p/calc.sqrt((n+10)*(m+10))
  let pos(n,x,y)=(sim(n,112,x)+sim(n,107,y))/2
  let da=pos(179,65,76) - pos(55,45,37)
  let db=sim(179,95,57) - sim(55,95,20)
  let root=da/db
  let X(t)=20+142*t/0.09
  let Y(z)=6+40*(0.006 - z)/0.016
  let F(t)=Y(da - db*t)
  lab(0,2.5,41,[得分差 $S_F - S_D$],a:left,c:navy,b:true)
  for i in (-8,-4,0,4) {
    let y=Y(i/1000)
    seg(20,y,162,y,c:if i==0 {slate} else {chart-grid},w:if i==0 {0.7pt} else {0.4pt})
    lab(0,y,17,if i==0 {"0"} else {fix(i/1000,3,sign:true)},a:right)
  }
  seg(20,46,162,46,c:slate)
  for i in (0,2,4,6,8) {
    let x=X(i/100)
    seg(x,46,x,47.2,c:slate)
    lab(x - 6,50.6,12,fix(i/100,2))
  }
  lab(152,51,15,[$lambda$],c:navy,s:10)
  seg(X(0),F(0),X(root),F(root),c:series,w:1.6pt)
  seg(X(root),F(root),X(0.09),F(0.09),c:series,w:1.6pt)
  seg(X(root),9,X(root),46,c:navy,dash:"dashed")
  dot(X(root),Y(0),navy,r:1.23)
  lab(X(root) - 20,5,40,[$lambda_*$ = #fix(root,5)],c:navy,b:true,s:9.4)
  lab(21,16.3,22,[F 领先],c:series,b:true)
  lab(89,34.9,20,[D 领先],c:comparison,b:true)
  let t=1/12
  seg(X(t),28,X(t),F(t),c:comparison,dash:"dashed")
  dot(X(t),F(t),comparison,r:1.33)
  lab(122,24.75,41,[默认 $lambda=1 slash 12$],c:comparison,b:true)
  lab(110,43.2,30,fix(da - db*t,5,sign:true),a:right,c:comparison)
})
#let profiles-figure()=tr-wrap(61,()=>{
  let grid=csv("evidence/sql-grid.csv",row-type:dictionary).filter(r=>r.signal=="CF")
  assert(grid.len()==400)
  let Y(t)=14+37*(0.132 - t)/0.018
  lab(0,2.5,27,[平均 NDCG],a:left,b:true,c:navy)
  legend(32,2.5,[初始参数 (10, 0.5, 5)],series)
  legend(95,2.5,[验证首位 (10, 0.75, 20)],comparison,alt:true)
  for (p,title) in ([$alpha$　平滑参数],[$L$　扣分上限],[$b$　收缩参数]).enumerate() {
    let x=14.5+p*52.5
    let vals=((0,1,2,5,10,20,50,100),(0,0.125,0.25,0.5,0.75,1,1.5,2),(0,1,2,5,10,20,50)).at(p)
    let xx=range(vals.len()).map(i=>x+46*i/(vals.len() - 1))
    lab(x,10,46,title,c:navy,b:true,s:9.7)
    for v in (0.115,0.120,0.125,0.130) {
      seg(x,Y(v),x+46,Y(v))
      if p==0 {lab(0,Y(v),12,fix(v,3),a:right,s:8.3)}
    }
    seg(x,51,x+46,51,c:slate)
    for (j,u) in vals.enumerate() {
      let X=xx.at(j)
      seg(X,51,X,52.1,c:slate)
      lab(X - 4,55.7,8,if u>0 and u < 1 {str(u).slice(1)} else {str(u)},s:8.2)
    }
    for (i,base) in ((10,0.5,5),(10,0.75,20)).enumerate() {
      let yy=vals.map(v=>{
        let a=base
        a.at(p)=v
        if a.at(1)==0 {a.at(2)=0}
        let t=grid.filter(r=>int(r.a)==a.at(0) and float(r.l)==a.at(1) and int(r.b)==a.at(2))
        assert(t.len()==1)
        Y(float(t.first().macro_ndcg))
      })
      for y in yy {assert(y>=14 and y<=51)}
      trace(xx,yy,if i==0 {series} else {comparison},alt:i==1)
    }
  }
})
// 两组区间图使用相同的标记语义，横轴与数值列均直接取配对复核数据。
#let forest(rows,lo,hi,ticks,first,step:7.6)=tr-wrap(16+step*rows.len(),()=>{
  let X(t)=23+83*(t - lo)/(hi - lo)
  let bottom=6.5+step*rows.len()
  lab(0,2.5,22,first,a:left,b:true,c:navy)
  lab(24,2.5,82,[平均 NDCG 差值],b:true,c:navy)
  lab(108,2.5,19,[均值差],a:right,b:true,c:navy)
  lab(127,2.5,41,[配对 95% 区间],a:right,b:true,c:navy)
  seg(0,6,168,6,c:line-color)
  for u in ticks {
    seg(X(u),6.5,X(u),bottom,c:if u==0 {navy} else {chart-grid},w:if u==0 {0.78pt} else {0.4pt})
    lab(X(u) - 6.5,bottom+4.5,13,if u==0 {"0"} else {fix(u,if hi>0.02 {2} else {3},sign:true)},s:8.1)
  }
  for (i,row) in rows.enumerate() {
    let (name,m,l,h)=row
    assert(lo<=l and l<=m and m<=h and h<=hi)
    let y=6.5+step*(i+0.5)
    let c=if l>0 {series} else if h < 0 {comparison} else {slate}
    lab(0,y,22,name,c:navy,a:left)
    seg(X(l),y,X(h),y,c:c,w:1pt)
    for a in (l,h) {seg(X(a),y - 1.12,X(a),y+1.12,c:c,w:0.8pt)}
    dot(X(m),y,c,sq:true,r:1.05)
    lab(108,y,19,fix(m,5,sign:true),a:right,c:c,b:true)
    lab(127,y,41,"["+fix(l,5)+", "+fix(h,5)+"]",a:right,s:8.65)
  }
})
#let cold-figure()={
  let data=csv("evidence/user-cold-diff.csv",row-type:dictionary).filter(r=>r.stage=="steps" and r.k!="0" and r.method=="cf")
  assert(data.len()==6)
  let rows=data.map(r=>(if r.k=="9999" {"完整前段"} else {r.k+" 条"},float(r.diff),float(r.lo),float(r.hi)))
  forest(rows,-0.042,0.082,(-0.04,-0.02,0,0.02,0.04,0.06,0.08),[历史评分],step:6.5)
}
#let distance-figure()={
  let data=csv("evidence/sql-effects.csv",row-type:dictionary).filter(r=>r.task=="plot" and r.segment=="all")
  let rows=("EC","CE","EE","best_EE").map(k=>{
    let r=data.find(t=>t.first_method==k and t.second_method==(if k=="best_EE" {"best_CC"} else {"CC"}))
    (if k=="best_EE" {"EE 重选"} else {k},float(r.delta),float(r.lower95),float(r.upper95))
  })
  forest(rows,-0.010,0.010,(-0.010,-0.005,0,0.005,0.010),[距离组合])
}

#let slots-figure()=tr-wrap(53,()=>{
  let rows=csv("evidence/retest-slots.csv",row-type:dictionary)
  let X(q)=25+q*43
  let Y(z)=10+31*(0.122 - z)/0.012
  lab(0,2.6,35,[整榜 NDCG],c:navy,b:true,a:left)
  legend(40,2.6,[2015–18　140 人],series)
  legend(103,2.6,[2011–14　65 人],comparison,alt:true)
  for t in (0.11,0.114,0.118,0.122) {
    seg(17,Y(t),165,Y(t))
    lab(0,Y(t),14,fix(t,3),a:right)
  }
  for k in range(4) {lab(X(k) - 8,48.5,16,[$q=#k$],c:navy)}
  for (j,yr) in ("2015","2011").enumerate() {
    let r=rows.filter(v=>v.win==yr).sorted(key:v=>int(v.q))
    assert(r.len()==4)
    let c=if j==0 {series} else {comparison}
    let yy=r.map(t=>Y(float(t.ndcg)))
    trace(range(4).map(X),yy,c,alt:j==1)
    for (k,t) in r.enumerate() {
      let dy=if (j==0 and k==0) or (j==1 and k>0) {3.6} else {-3.7}
      lab(X(k) - 10,yy.at(k)+dy,20,fix(float(t.ndcg),5),s:8.5,c:c,b:true)
    }
  }
})
#let threshold-chart()=tr-wrap(53,()=>{
  let data=csv("evidence/qa4/grid.csv",row-type:dictionary).filter(r=>float(r.cost)==0.25)
  let X(t)=12+150*t/0.95
  let Y(t)=44 - (t - 1)*11.6
  lab(0,2.4,43,[验证总代价],c:navy,b:true,a:left)
  legend(60,2.4,[带位置编码],series)
  legend(117,2.4,[无位置编码],comparison,alt:true)
  for u in range(1,5) {
    seg(12,Y(u),162,Y(u))
    lab(0,Y(u),9,str(u),a:right)
  }
  seg(X(0.55),8.5,X(0.55),45,c:navy,dash:"dashed",w:0.6pt)
  for t in (0,0.1,0.2,0.3,0.4,0.55,0.7,0.8,0.95) {
    lab(X(t) - 6,48.7,12,fix(t,2),b:t==0.55,c:if t==0.55 {navy} else {slate})
  }
  for (m,c) in (("set",comparison),("pos",series)) {
    let rows=data.filter(r=>r.method==m).sorted(key:r=>float(r.tau))
    assert(rows.len()==21 and float(rows.last().loss)==8.75)
    let r=rows.slice(0,20)
    trace(r.map(a=>X(float(a.tau))),r.map(a=>Y(float(a.loss))),c,alt:m=="set")
  }
  lab(X(0.55)+10,42.6,38,[$tau=0.55$，代价 1.25],b:true,c:series,a:left)
})

// 分母取真实用户的反馈总数。演示账号不在 ratings.csv 中。
#let rating-figure()=tr-wrap(39,()=>{
  let data=csv("support/data/ratings.csv")
  let X(v)=28+88*v/0.60
  assert(data.len()==69445)
  lab(0,3,26,[评分映射],c:navy,b:true,a:left)
  lab(28,3,88,[反馈占比],c:navy,b:true)
  lab(119,3,20,[记录数],c:navy,b:true,a:right)
  lab(142,3,25,[涉及用户数],c:navy,b:true,a:right)
  seg(0,7,168,7,c:line-color)
  for j in range(7) {
    let x=X(j/10)
    seg(x,8,x,31)
    lab(x - 6,35,12,str(j*10)+"%",s:8.4)
  }
  for (i,name) in ([好评　$+1$],[中性　$0$],[差评　$-1$]).enumerate() {
    let r=data.filter(a=>int(a.last())==1 - i)
    let n=r.len()
    assert(n==(35968,25842,7635).at(i))
    let f=n/data.len()
    let y=12+i*7.35
    let c=(series,comparison,series).at(i)
    lab(0,y,27,name,c:c,b:true,a:left,s:9.5)
    tr-at(X(0),y - 1.95,X(f) - X(0),3.9,[],bg:c)
    lab(X(f)+1.5,y,15,fix(100*f,2)+"%",a:left,s:8.7,c:c,b:true)
    lab(119,y,20,str(calc.quo(n,1000))+","+str(calc.rem(n,1000)),a:right,s:9.5)
    lab(142,y,25,str(r.map(a=>a.first()).dedup().len()),a:right,s:9.5)
  }
})
#let ranking-figure()=tr-wrap(64,()=>{
  let rows=csv("evidence/recommendations.csv",row-type:dictionary).filter(r=>r.uid=="-1" and r.route=="cf")
  assert(rows.len()==9)
  let X(v)=26+137*(v - 0.39)/0.11
  lab(0,2.6,26,[榜单名次],a:left,b:true,c:navy)
  dot(65,2.6,series)
  lab(68,2.6,23,[净分],c:series,a:left)
  dot(100,2.6,comparison,sq:true,open:true)
  lab(103,2.6,29,[正分],c:comparison,a:left)
  for t in (39,41,43,45,47,49) {
    let x=X(t/100)
    seg(x,7,x,56)
    lab(x - 6,60,12,fix(t/100,2),s:8.5)
  }
  for (i,row) in rows.enumerate() {
    let y=10+5.35*i
    let lo=float(row.score)
    let hi=float(row.support)
    assert(0.39<=lo and hi<=0.50 and calc.abs(hi - lo - float(row.penalty)) < 1e-9)
    lab(0,y,23,[第 #row.pos 位],a:left,c:navy,s:8.8)
    seg(X(lo),y,X(hi),y,w:1.25pt,c:slate)
    dot(X(hi),y,comparison,sq:true,open:true)
    dot(X(lo),y,series,r:1.14)
  }
})
#let discount-figure()=tr-wrap(50,()=>{
  let X(k)=19+15.5*(k - 1)
  let Y(v)=40 - 27*v
  lab(0,2.5,48,[单次命中的折损权重],a:left,c:navy,b:true)
  lab(110,2.5,55,[$w_k=1 slash log_2(k+1)$],a:right,c:slate,s:9.6)
  for t in (0,0.25,0.50,0.75,1) {
    let y=Y(t)
    seg(12,y,166,y,c:if t==0 {slate} else {chart-grid})
    lab(0,y,10,if t==0 {"0"} else {fix(t,2)},s:8.6,a:right)
  }
  for k in range(1,11){
    let x=X(k)
    let v=1/calc.log(k+1,base:2)
    let y=Y(v)
    let c=if k==10 {navy} else {comparison}
    tr-at(x - 3.8,y,7.6,Y(0) - y,[],bg:c)
    lab(x - 7,y - 3.1,14,if k==1 {"1"} else {fix(v,3)},s:8.5,c:c,b:true)
    lab(x - 6,44,12,str(k))
  }
  lab(162,44,6,[$k$],c:navy)
})
#let tr-bars() = tr-wrap(58,()=>{
  let names=("列片名","计数","最早","最新","按年份","按类型","按国家","拒答")
  let keys=("list","count","first","last","year","genre","country","reject")
  for (i,row) in tr-examples.enumerate() {
    let x=i*86
    let c=series
    let X(v)=x+15+50*v
    lab(x,2.7,82,row.question,c:c,s:9.8,b:true,a:left)
    assert(calc.abs(keys.map(k=>row.probabilities.at(k)).sum() - 1) < 0.00001)
    for v in (0,0.25,0.5,0.75,1) {
      seg(X(v),7,X(v),50,c:chart-grid,w:0.4pt)
      lab(X(v) - 6,54,12,str(int(100*v))+"%",s:8)
    }
    for (j,k) in keys.enumerate() {
      let p=row.probabilities.at(k)
      let y=9.2+5.5*j
      let col=if p>=0.55 {c} else {slate}
      lab(x,y,15,names.at(j),c:col,b:p>=0.55,s:8.6,a:left)
      tr-at(X(0),y - 1.42,50*p,2.84,[],bg:col)
      let v=if p < 0.00005 {"<0.01%"} else {fix(100*p,2)+"%"}
      lab(x+65,y,17,v,c:col,b:p>=0.55,s:8.45,a:right)
    }
    seg(X(0.55),6.6,X(0.55),50.5,c:navy,w:0.65pt,dash:"dashed")
    lab(X(0.55) - 6,2.7,12,[55%],s:8.5,b:true,c:navy)
  }
})

#let qw-pool() = tr-wrap(48,()=>{
  tr-at(0,0,28,8,tr-txt(9.4,navy,[输入词元],bold:true),a:left+horizon)
  for (j,t) in ("中国","电影","有多少","部","换行","操作").enumerate() {
    let x=29+23.4*j
    let col=if j < 4 {series} else if j==4 {slate} else {comparison}
    let bg=if j < 4 {tint} else if j==4 {code-bg} else {neutral}
    tr-at(x,0,22,8,tr-txt(9.8,col,t,bold:true),bg:bg,r:1.1)
    tr-line(x+11,8,x+11,11.3,c:slate,tip:true)
  }
  tr-at(0,12,168,9,tr-txt(9.6,white,[冻结 Qwen3 的参数　·　最后一层为每个词元输出一个 1,024 维向量],bold:true),bg:navy,r:1.25)
  for j in range(4) {
    let x=40+23.4*j
    tr-line(x,21,x,25,c:series)
  }
  tr-line(40,25,110.2,25,c:series)
  tr-line(75.1,25,75.1,29,c:series,tip:true)
  tr-line(157,21,157,25,c:comparison)
  tr-line(157,25,136,25,c:comparison)
  tr-line(136,25,136,29,c:comparison,tip:true)
  for (x,w,col,bg,head,tail) in (
    (0,99,series,tint,[词元均值　取前四个向量的平均值],[1,024 维 → 居中、归一化 → 线性分类 → 八类概率]),
    (102,66,comparison,neutral,[末词元　只取“操作”的向量],[同样处理，单独训练分类层])
  ) {
    tr-at(x,30,w,17,[],bg:bg,r:1.3)
    tr-at(x,31,w,7,tr-txt(9.5,col,head,bold:true))
    tr-at(x,38,w,7,tr-txt(8.8,ink,tail))
  }
})

// 图 17、18 从已保存的五近邻和分类概率重算，无需加载模型。
#let qw-full = csv("support/nlq/knowledge-neighbors.csv",row-type:dictionary)
#let qw-form = csv("support/nlq/knowledge-masked.csv",row-type:dictionary)
#let qw-five(rows,id) = {
  let t=rows.filter(r=>r.id==str(id)).sorted(key:r=>float(r.dist))
  assert(t.len()==5)
  t
}
#let qw-votes(rows,op) = rows.filter(r=>r.op==op).len()
#let qw-four-dec(x) = "0."+str(int(calc.round(x*10000)))
#let qw-search() = tr-wrap(44,()=>{
  let full=qw-five(qw-full,94)
  let form=qw-five(qw-form,94)
  let p=json(bytes(full.first().probs)).year
  let ops=(year:"按年份",first:"最早",last:"最新",count:"计数")
  tr-at(0,0,168,8,tr-txt(9.6,white,[第 94 题　德国动作电影从 2015 到 2017 年每年几部],bold:true),bg:navy,r:1)
  for (x,rows,title,q,col,bg) in (
    (0,full,[整句检索],[德国动作电影从0到0年每年几部],comparison,neutral),
    (86,form,[按问法检索],[电影从每年几部],series,tint)
  ) {
    tr-line(x+41,8,x+41,11.2,c:col,tip:true)
    tr-at(x,12,82,8,tr-txt(8.9,col,[#title　#q],bold:true),bg:bg,r:1)
    for (j,r) in rows.enumerate() {
      let hit=r.op=="year"
      tr-at(x+j*16.6,21.4,15.6,7.6,tr-txt(8.8,if hit {white} else {ink},ops.at(r.op),bold:hit),bg:if hit {series} else {code-bg},r:0.9)
    }
    let n=qw-votes(rows,"year")
    let score=qw-four-dec(0.75*p+0.25*n/5)
    tr-at(x,30,82,8,tr-txt(9.4,col,[“按年份”得 #n 票　融合得分 #score],bold:true))
  }
  tr-at(0,38,168,6,tr-txt(8.4,slate,[检索时用 0 代替数字。去掉国家、类型和年份后，介词“从”仍保留在检索文本中。]),a:left+horizon)
})

#let qw-switch() = tr-wrap(40,()=>{
  let X(w)=30+132*(w - 0.15)/0.15
  let pos=X(0.25)
  for (j,data,name) in ((0,qw-full,[整句检索]),(1,qw-form,[按问法检索])) {
    let rows=qw-five(data,70)
    let p=json(bytes(rows.first().probs))
    let delta=p.count - p.list
    let gap=(qw-votes(rows,"list")-qw-votes(rows,"count"))/5
    let critical=delta/(delta+gap)
    let cut=X(critical)
    let y=6.5+j*12.5
    tr-at(0,y,29,9,tr-txt(9.4,navy,name,bold:true),a:left+horizon)
    tr-at(30,y,cut - 30,9,tr-txt(9.5,series,[计数],bold:true),bg:tint)
    tr-at(cut,y,162 - cut,9,[],bg:neutral)
    let end=if j==0 {pos} else {162}
    tr-at(cut,y,end - cut,9,tr-txt(9.5,comparison,[列片名],bold:true))
    tr-line(cut,y,cut,y+9,c:ink,t:0.85pt)
    let ty=if j==0 {0} else {28.3}
    tr-at(cut - 11,ty,22,6,tr-txt(8.6,ink,qw-four-dec(critical),bold:true))
  }
  tr-line(pos,5.7,pos,28.4,c:navy,t:1.15pt)
  tr-at(pos - 15,0,30,5.5,tr-txt(8.9,navy,[选定值 0.25],bold:true))
  for y in (11,23.5) {
    tr-at(pos - 1.3,y - 1.3,2.6,2.6,[],bg:navy,edge:0.6pt+white,r:1.3)
  }
  tr-line(30,34,162,34,c:line-color,t:0.6pt)
  tr-at(0,33,29,7,tr-txt(8.6,slate,[近邻权重]),a:left+horizon)
  for (v,lab) in ((0.15,"0.15"),(0.20,"0.20"),(0.25,"0.25"),(0.30,"0.30")) {
    let x=X(v)
    tr-line(x,34,x,35.2,c:slate,t:0.55pt)
    tr-at(x - 7,35.2,14,4.8,tr-txt(8.4,slate,lab))
  }
})

// 图 19 按题号配对，正确拒答与答对可答题都计入正确。
#let qw-paired() = tr-wrap(50,()=>{
  let rows=csv("evidence/qa4/qwen4-results.csv",row-type:dictionary).filter(r=>r.split=="test")
  let results(method)=rows.filter(r=>r.method==method).sorted(key:r=>int(r.id))
  let zero=results("qwen4")
  let few=results("qwen4few")
  assert(zero.len()==70 and few.len()==70)
  let groups=()
  let bgs=(code-bg,rgb("#365E86"),comparison,navy)
  let labels=("两次都对","由错变对","由对变错","两次都错")
  for (i,r) in zero.enumerate() {
    let f=few.at(i)
    assert(r.id==f.id and r.question==f.question)
    let k=if r.correct=="t" {if f.correct=="t" {0} else {2}} else {if f.correct=="t" {1} else {3}}
    groups.push(k)
    let x=calc.rem(i,14)*12.05
    let y=calc.quo(i,14)*8.25
    let prefix=("","+","−","×").at(k)
    tr-at(x,y,11.3,7.4,tr-txt(8.9,if k==0 {slate} else {white},prefix+r.id,bold:k!=0),bg:bgs.at(k),r:1)
  }
  for (k,name) in labels.enumerate() {
    let x=k*42
    let count=groups.filter(s=>s==k).len()
    tr-at(x,44,5,4.5,[],bg:bgs.at(k),edge:if k==0 {0.6pt+line-color} else {none},r:0.7)
    tr-at(x+7,42.5,35,7.5,tr-txt(9,if k==0 {slate} else {bgs.at(k)},[#(("","+","−","×").at(k))#name　#count 题],bold:true),a:left+horizon)
  }
})

// 图 20 仅列三组中至少有一组在新增校验前答错的原题。
#let q4-recheck() = tr-wrap(49,()=> {
  let data=csv("evidence/qa4/q4-decisions.csv",row-type:dictionary)
    .filter(r=>r.split=="test" and r.model!="cue" and r.policy in ("plain","both"))
  let ids=data.filter(r=>r.policy=="plain" and r.correct=="f").map(r=>int(r.id)).dedup().sorted()
  let names=(list:"列片名",count:"总数",first:"最早",last:"最晚",year:"按年份",genre:"按类型",country:"按国家",reject:"拒答")
  let methods=("archived","eight","contract")
  let labels=("八示例原始记录","八示例重新推理","补充范围与优先级")
  assert(ids.len()==9 and data.len()==420)
  tr-at(0,0,32,5,tr-txt(9,slate,[题号]),a:left+horizon)
  tr-at(0,5,32,6,tr-txt(9,navy,[目标操作],bold:true),a:left+horizon)
  for (i,m) in methods.enumerate() {
    let y=12.4+i*9
    tr-at(0,y,32,8,tr-txt(9,navy,labels.at(i)),a:left+horizon)
    for (j,id) in ids.enumerate() {
      let x=33+j*15
      let pair=data.filter(r=>int(r.id)==id and r.model==m)
      let pre=pair.find(r=>r.policy=="plain")
      let post=pair.find(r=>r.policy=="both")
      if i==0 {
        tr-at(x,0,14.2,5,tr-txt(9,slate,str(id)))
        tr-at(x,5,14.2,6,tr-txt(9,navy,names.at(pre.target),bold:true))
      }
      let ok=pre.correct=="t"
      let fixed=post.correct=="t"
      assert(not ok or fixed)
      let bg=if ok {code-bg} else if fixed {tint} else {navy}
      let fg=if ok {comparison} else if fixed {series} else {white}
      let op=if ok {"·"} else {names.at(pre.intent)}
      tr-at(x,y,14.2,8,tr-txt(9.1,fg,op,bold:not ok),bg:bg,r:0.8)
    }
  }
  for (k,txt) in ("校验前已正确","经校验纠正","校验后仍错").enumerate() {
    let x=33+k*45
    tr-at(x,42,5.5,4.5,[],bg:(code-bg,tint,navy).at(k),edge:0.4pt+line-color,r:0.6)
    tr-at(x+7.5,40.6,36,7.4,tr-txt(9,slate,txt),a:left+horizon)
  }
})

// ───────────────────────── 图 2：FilmDB 的关系结构 ─────────────────────────
#let er-figure() = align(center, box(width: 166mm, height: 77mm, {
  set text(font: sans-font)
  let H = 74.0
  let X(x) = x * 1mm
  let Y(y) = (H - y) * 1mm
  let ln(x1, y1, x2, y2) = place(
    top + left,
    line(
      start: (X(x1), Y(y1)),
      end: (X(x2), Y(y2)),
      stroke: 0.65pt + slate,
    ),
  )
  let node(x, y, name, fields, w: 32mm, dark: false, link: false) = {
    let f = if dark { navy } else if link { tint } else { code-bg }
    let s = if link { rgb("#839DB9") } else { line-color }
    let tc = if dark { white } else { navy }
    let fc = if dark { white } else { navy }
    place(
      top + left,
      dx: X(x) - w / 2,
      dy: Y(y) - 5mm,
      rect(
        width: w,
        height: 10mm,
        radius: 1pt,
        fill: f,
        stroke: 0.6pt + s,
        inset: 0pt,
        align(center + horizon, {
          text(fill: tc, weight: "bold", size: 9.6pt, name)
          linebreak()
          text(font: mono-font, fill: fc, size: 8.4pt, fields)
        }),
      ),
    )
  }
  let edge(x1, y1, x2, y2, w1: 32, w2: 32, lab: "*") = {
    let dx = x2 - x1
    let dy = y2 - y1
    let u1x = if dx == 0 { 100000.0 } else { (w1 / 2) / calc.abs(dx) }
    let u1y = if dy == 0 { 100000.0 } else { 5.0 / calc.abs(dy) }
    let u2x = if dx == 0 { 100000.0 } else { (w2 / 2) / calc.abs(dx) }
    let u2y = if dy == 0 { 100000.0 } else { 5.0 / calc.abs(dy) }
    let u1 = calc.min(u1x, u1y)
    let u2 = 1.0 - calc.min(u2x, u2y)
    let sx = x1 + dx * u1
    let sy = y1 + dy * u1
    let ex = x1 + dx * u2
    let ey = y1 + dy * u2
    ln(sx, sy, ex, ey)
    let ax = sx + (ex - sx) * 0.20
    let ay = sy + (ey - sy) * 0.20
    let bx = sx + (ex - sx) * 0.82
    let by = sy + (ey - sy) * 0.82
    place(
      top + left,
      dx: X(ax) - 1.6pt,
      dy: Y(ay) - 2.8pt,
      box(fill: white, inset: (x: 0.45pt, y: 0pt), text(size: 7.2pt, fill: slate, "1")),
    )
    place(
      top + left,
      dx: X(bx) - 1.7pt,
      dy: Y(by) - 2.8pt,
      box(fill: white, inset: (x: 0.45pt, y: 0pt), text(size: 7.2pt, fill: slate, lab)),
    )
  }

  for (a, b, c, d, lab) in (
    (55, 41, 17, 69, "*"),
    (55, 41, 17, 51, "*"),
    (55, 41, 17, 33, "0..1"),
    (17, 33, 17, 7, "0..1"),
    (55, 41, 94, 69, "*"),
    (55, 41, 94, 51, "*"),
    (55, 41, 94, 33, "*"),
    (55, 41, 94, 3, "*"),
    (146, 69, 94, 69, "*"),
    (146, 51, 94, 51, "*"),
    (146, 33, 94, 33, "*"),
    (146, 3, 94, 3, "*"),
  ) {
    edge(a, b, c, d, lab: lab, w1: if a == 55 and b == 41 { 23 } else { 32 })
  }
  ln(146, 33, 146, 18)
  place(
    top + left,
    dx: X(147.3),
    dy: Y(25.5) - 2.8pt,
    box(fill: white, inset: (x: 0.5pt, y: 0pt), text(size: 7.2pt, fill: slate, "1 : *")),
  )

  node(17, 69, "alias", "mid, name")
  node(17, 51, "origin", "src, external_id")
  node(17, 33, "plot", "mid")
  node(17, 7, "embedding", "mid")
  node(55, 41, "film", "mid", w: 23mm, dark: true)
  node(94, 69, "produced", "mid, country", link: true)
  node(94, 51, "classified", "mid, label", link: true)
  node(94, 33, "credit", "mid, pid, role", link: true)
  node(94, 3, "feedback", "uid, mid", link: true)
  node(146, 69, "country", "name")
  node(146, 51, "genre", "label")
  node(146, 33, "person", "pid")
  node(146, 3, "viewer", "uid")
  node(146, 18, "person_alias", "pid, name")

  place(
    top + left,
    dx: X(36),
    dy: Y(7) - 5.2mm,
    text(font: sans-font, size: 8.2pt, fill: slate)[
      \* 零至多行 \
      0..1 零或一行\
      1 恰好一行
    ],
  )
}))

#let cohort-flow() = tr-wrap(34,()=>{
  tr-at(0,1,32,32,[],bg:navy,r:1.5)
  tr-at(0,6,32,9,tr-txt(10.5,white,[610 人],bold:true))
  tr-at(0,15,32,12,tr-txt(8.8,white,[匹配到评分的\ 全部用户]))
  tr-line(32,17,36,17)
  tr-line(36,5.5,36,28.5)
  for (j,task,detail,n) in ((0,[共评推荐],[前段有老片好评，后段有老片好评],[140 人]),(1,[剧情推荐],[前段有老片好评，后段有新片好评],[96 人]),(2,[用户冷启动],[零反馈实验 143 人 → 逐步开放历史],[92 人])) {
    let y=1+11.5*j
    let c=if j==2 {comparison} else {series}
    tr-line(36,y+4.5,40,y+4.5,c:c,tip:true)
    tr-at(41,y,30,9,tr-txt(9.2,c,task,bold:true),bg:if j==2 {neutral} else {tint},r:1)
    tr-at(71,y,75,9,tr-txt(8.8,ink,detail))
    tr-at(146,y,22,9,tr-txt(9.5,navy,n,bold:true),bg:code-bg,r:1)
  }
})

// 首页不消耗任务编号。书签和交叉引用由标题生成。
#v(3mm)
#align(center)[
  #text(size:21pt,weight:"bold",fill:navy)[FilmDB 的扩充、相似电影检索与个性化推荐]
  #v(4pt)
  #text(size:12.6pt,fill:slate)[基于 PostgreSQL 的正负反馈建模与中文查询实验]
]
#v(4mm)
#block(width:100%,inset:(x:4mm,y:3.2mm),stroke:(top:0.7pt+navy,bottom:0.5pt+line-color))[
  #set text(size:10.6pt)
  #set par(leading:0.65em)
  #key[摘要]#h(1em)本文基于 PostgreSQL 扩充了 FilmDB，实现了相似电影检索、个性化推荐与中文查询。新增 1,106 部电影后，我们对库中 9,406 部有剧情向量的电影逐一检索。余弦距离与欧氏距离给出的前十部电影及其排序完全一致。在推荐实验中，我们利用 MovieLens 的 69,445 条评分，分别检验差评扣分与剧情加权对推荐质量的影响。

  共评推荐以共同好评人数衡量电影关联。在 2015 至 2018 年的 140 名用户中，固定平滑参数后引入差评扣分，平均 NDCG\@10 从 0.12366 升至 0.13415，配对差值的 95% 区间为 $[0.00342,0.01880]$。动态扣分相对固定扣分的优势尚不明确。另在 96 名用户的模拟新片实验中，按剧情相似度加权后，NDCG 比等权平均高 0.07001，但低分推荐从 4 条增加到 8 条。八示例 Qwen4 系统答对全部 14 道基础题和 70 道测试题中的 66 道。针对错例补充操作与地区校验后，原题复测全部通过。

  #key[关键词]#h(1em)电影推荐　协同过滤　负反馈　冷启动　自然语言查询
]
#v(3mm)
#text(size:15pt,weight:"bold",fill:navy)[实验环境与数据配置]

实验在 Windows 下完成。PostgreSQL 负责数据导入、候选筛选、评分聚合、排序和查询执行。Python 用于文本编码、模型训练与独立复核。

#table(
  columns:(31mm,1fr),inset:(x:4pt,y:5pt),stroke:none,
  table.hline(stroke:0.7pt+navy),
  table.header([#thead[组件]],[#thead[版本及用途]]),
  table.hline(stroke:0.42pt+line-color),
  [数据库],[PostgreSQL 18.6，pgvector 0.8.7。实验库使用 UTF-8，评分按 UTC 年份划分。],
  [运行环境],[Windows PowerShell，Python 3.14.7，PyTorch 2.15.0，Transformers 4.57.6。],
  [文本表示],[all-mpnet-base-v2 生成 768 维剧情向量。Qwen3-0.6B 输出 1,024 维问句表示。],
  [本地推理],[NVIDIA GeForce RTX 5080 Laptop GPU。Qwen3 使用 BF16，Qwen4-35B-A3B 由 Basalt 以 NVFP4 加载。],
  [实验输入],[课程 FilmDB、Assignment 4 向量、TMDB v11、Wikipedia Movie Plots、MovieLens Latest Small 及电影系列元数据。],
  table.hline(stroke:0.7pt+navy),
)
#v(3pt)
#key[运行方式]　在提交目录的 PowerShell 中启动独立数据库。#link(<try-rec>)[第 30 页]可替换观影记录，生成自己的十部推荐。#link(<try-qa>)[第 31 页]可直接用中文提问并查看 SQL。完整实验和外部依赖见#link(<reproduce>)[复现说明]。

#v(3mm)
#block(width:100%,stroke:(top:0.6pt+navy,bottom:0.45pt+line-color),inset:(y:7pt))[
  #set text(size:10pt)
  #let row(tag,ttl,desc,target)=(
    link(target,key(tag)),
    link(target,ttl),
    text(fill:slate,desc),
    context link(target,str(counter(page).at(target).first())),
  )
  #grid(columns:(22mm,42mm,1fr,9mm),align:(left,left,left,right),row-gutter:5.5pt,
    ..row([Task 1],[数据库扩充与关系设计],[数据来源、联合覆盖率与第三范式],<task-db>),
    ..row([Task 2],[相似电影检索],[《寒战》前十名与两种距离的比较],<task-sim>),
    ..row([Task 3],[个性化推荐],[正负反馈、参数选择与冷启动],<task-rec>),
    ..row([Task 4],[自然语言查询],[两道指定题、十二道扩展题与模型对照],<task-qa>),
    ..row([操作指南],[推荐与中文查询],[自定义片单、问句改写与模型切换],<try-rec>),
    ..row([复现说明],[实验步骤与资料来源],[命令、依赖、结果核对与 AI 协助],<reproduce>),
    ..row([附录 A],[SQL 与执行记录],[各项查询及中文问答的逐题结果],<append-sql>),
  )
]
#note[正文中的 SQL 编号链接至对应查询，点击附录编号可返回正文。页脚列出相关脚本与数据文件名。]

#pagebreak(weak:true)
#sources(part-a, ("pg/00_import.psql", "pg/01_audit.sql", "evidence/imports.csv", "data/ratings.csv"))
= 数据库扩充与关系设计 <task-db>
本章我们将扩充 FilmDB 的片目与反馈，核对跨库关联与重复导入的结果。

== 数据来源与扩充规模
在 #raw("p2") 中保留原库 9,204 个电影编号，重建别名与演职关系，出品地改为多对多。新增来源映射、类型、简介、向量、用户与反馈表。论坛数据留在原库，实验中间表存入 #raw("lab")。

匹配 TMDB v11 与 Wikipedia Movie Plots 后选入 1,100 部电影，另补六部近期中国电影。新增片均含片名、年份、出品地、类型、简介、导演、演员及可回查的外部编号。

#labelcap[表 1][同一批数据连续导入两遍。初始状态仅将原库电影及其来源编号写入新库。 #sql-ref("1.1")]

#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1.5fr, 1fr, 1fr, 1fr, 1fr, 1fr),
  align: (left,right,right,right,right,right),
  stroke: none,
  inset: (x: 3.8pt, y: 2.9pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[阶段]], [#thead[电影]], [#thead[来源编号]], [#thead[演职关系]], [#thead[简介]], [#thead[反馈]]),
  table.hline(stroke: 0.42pt + line-color),
  [新库初始状态], [9,204], [9,204], [0], [0], [0],
  [首遍导入], [10,310], [24,337], [52,196], [9,406], [69,455],
  [#hi[再次导入]], [#hi[10,310]], [#hi[24,337]], [#hi[52,196]], [#hi[9,406]], [#hi[69,455]],
  table.hline(stroke: 0.55pt + slate),
)
]

=== 联合覆盖率
按电影编号逐片核查，避免一片多类型导致重复计数。1,106 部新增电影均有类型和非空简介，联合覆盖率为 100%。 #sql-ref("1.2")

=== 从评分到用户反馈
按唯一 TMDB 编号匹配 MovieLens Latest Small，要求上映年份相差不超过一年。3,708 部匹配电影中，3,701 部有评分，共计 610 名用户的 69,445 条记录。 #sql-ref("1.6")

四星及以上记为好评，两星及以下记为差评，其余记为中性。缺少记录表示态度未知。加上五个演示账号的十条反馈，表 1 共计 69,455 条。
#block(breakable:false,above:7pt,below:5pt)[
  #rating-figure()
  #figcap(1)[MovieLens 评分映射后的反馈分布。每条评分只属于一类，同一用户可以出现在多类中。]
]
496 人给过差评，但差评只占评分的 10.99%。第 3.3 节将讨论如何给少量差评分配权重。

#sources(part-a, ("sql/schema.sql", "sql/import.sql", "pg/01_audit.sql"))
== 关系模式与函数依赖

#labelcap[表 2][关系模式、主键与主要函数依赖。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (35mm, 44mm, 1fr),
  align: (left,left,left),
  stroke: none,
  inset: (x: 3.8pt, y: 2.9pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[表关系]], [#thead[主键]], [#thead[说明]]),
  table.hline(stroke: 0.42pt + line-color),
  [#raw("film"), #raw("plot"), #raw("embedding")], [#raw("mid")], [电影编号分别决定片名与年份、简介正文、768 维向量。],
  [#raw("origin")], [#raw("src, external_id")], [来源与外部编号共同决定 #raw("mid")。另一候选键 #raw("(mid, src)") 决定外部编号。],
  [#raw("person"), #raw("viewer")], [#raw("pid") 与 #raw("uid")], [分别决定署名与来源用户。用户的 (src, ext) 也是候选键。],
  [#raw("country"), #raw("genre")], [#raw("name") 与 #raw("label")], [每个国家名、类型名在各自的表中只存一行。],
  [#raw("produced"), #raw("classified")], [#raw("(mid, country)")#linebreak()#raw("(mid, label)")], [每个组合由两个外键组成。],
  [#raw("alias"), #raw("person_alias")], [#raw("(mid, name)")#linebreak()#raw("(pid, name)")], [同名允许对应多个编号。],
  [#raw("credit")], [#raw("mid, pid, role")], [角色为演员 A 或导演 D，允许一人兼任。],
  [#raw("feedback")], [#raw("uid, mid")], [#raw("sign") $in \{-1,0,1\}$，每对只存当前状态。],
  table.hline(stroke: 0.55pt + slate),
)
]

=== 范式与完整性
#key[1NF]　类型、国家和别名逐项存储。固定编码器的输出作为一个向量值。

#key[2NF]　反馈取决于用户和电影，片名只依赖电影编号，故将片名保留在电影表。

#key[3NF]　来源表仅存编号映射，以免产生“来源与外部编号 $arrow.r$ 电影编号 $arrow.r$ 片名”的传递依赖。

简介引用已有电影，向量引用对应简介。向量的 L2 范数与 1 相差小于 $10^(-4)$。缺少简介时不插入占位向量。 #sql-ref("1.3")

#block(breakable:false,above:7pt,below:5pt)[
  #er-figure()
  #figcap(2)[电影、人物与用户的关系。端点标明对侧每条记录可关联的行数。]
]

#sources(part-a, ("pg/12_reselect.psql", "pg/12_sources.psql", "evidence/recent.csv"))
== 片单筛选与导入
=== 片名匹配与去重
取 2008 至 2017 年的 Wikipedia 片目，统一片名大小写、标点和空白，保留原文。排除已匹配旧片名或别名的记录，再核对年份和简介，减少同名误配。 #sql-ref("1.4")

#labelcap[表 3][候选片逐步筛选结果，数量按电影统计。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (51mm, auto, 1fr),
  align: (left,right,left),
  stroke: none,
  inset: (x: 3.8pt, y: 2.9pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[筛选阶段]], [#thead[剩余]], [#thead[筛选依据]]),
  table.hline(stroke: 0.42pt + line-color),
  [可用 Wiki 键], [6,086], [排除已有条目，要求片名与年份组成的键唯一。],
  [TMDB 有对应记录], [4,458], [同年已上映影片。],
  [一对一匹配], [4,293], [只保留恰好一个候选的键。],
  [元数据检查], [3,569], [外部编号、出品地、类型与简介长度均符合要求。],
  [演职员检查], [2,778], [导演一至四人，演员至少两人。],
  [剧情一致性], [2,466], [两份简介至少有两个去除介词等后的共同英文词。],
  [#accent[排重后按序选入]], [#accent[1,100]], [按截断的重合词数、投票数、TMDB 编号排序。],
  table.hline(stroke: 0.55pt + slate),
)
]

重合词数上限取五。跳过编号、片名键或简介签名重复的记录，直到选满 1,100 部。筛选偏向资料较全、投票较多的电影。缺少可靠的跨片人物编号时，仅在片内识别人物。

=== 补录六部国产新片

第一轮片目截至 2017 年。另选 2024 至 2025 年的六部中国电影，查重后按英文维基百科整理片名、类型与演职人员，改写剧情简介，不添加用户评分。

#labelcap[表 4][近期中国电影的内部编号与英文维基百科页面标识。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (auto, 1fr, auto, auto),
  align: (right,left,left,right),
  stroke: none,
  inset: (x: 3.8pt, y: 2.9pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[ID]], [#thead[中文片名]], [#thead[英文维基百科页面标识]], [#thead[年份]]),
  table.hline(stroke: 0.42pt + line-color),
  [10309], [热辣滚烫], [#raw("YOLO_(film)")], [2024],
  [10305], [哪吒之魔童闹海], [#raw("Ne_Zha_2")], [2025],
  [10306], [唐探1900], [#raw("Detective_Chinatown_1900")], [2025],
  [10307], [南京照相馆], [#raw("Dead_to_Rights_(film)")], [2025],
  [10308], [封神第二部：战火西岐], [#raw("Creation_of_the_Gods_II:_Demon_Force")], [2025],
  [10310], [罗小黑战记2], [#raw("The_Legend_of_Hei_2")], [2025],
  table.hline(stroke: 0.55pt + slate),
)
]

=== 重复导入与冲突处理

数据先写入暂存表。已存在的来源编号跳过，来源映射冲突、片名或年份变动、简介与向量的摘要不符均中止导入。更换批次时仍须核对实体身份。 #sql-ref("1.5")

#conclusion[1][我们按第三范式重构了 FilmDB，增设用户和反馈表，并按来源和外部编号去重。共新增 1,106 部电影，含六部近期中国电影，类型与简介联合覆盖率为 100%。第二次导入未新增记录，库中共有 10,310 部电影、615 个账号和 69,455 条反馈。]

#pagebreak(weak:true)
#sources(part-b, ("sql/methods.sql", "pg/02_similar.sql", "evidence/similar.csv"))
= 相似电影检索 <task-sim>
本章我们将以《寒战》为例，说明如何按剧情相似度排列电影，再检验缺失简介、距离选择与近似索引对检索结果的影响。

== 相似度计算与排序
=== 剧情向量与余弦相似度
相似的情节可能用完全不同的词语描述。为比较语义，我们沿用 Assignment 4 的 8,300 条向量，用同版本的 all-mpnet-base-v2 编码新增的 1,106 条简介。模型对非填充词元的 768 维隐藏状态取平均并归一化。长文本分段后按词元数合并各段的单位向量，再归一化。本批新增简介均只需一段。
输入片有向量时，只与其余有向量的电影比较。用 pgvector 的 #raw("<=>") 计算余弦距离 $d_"cos"$，按相似度 $C=1-d_"cos"$ 从高到低取前十部。

=== 缺少剧情向量时的检索
对缺少向量的 904 部电影，先看是否有共同的导演或演员。由于部分新增人物只在片内编号，这种做法可能漏掉跨片合作。

我们采用一组启发式权重，每名共同导演计 2 分，每名共同演员计 1 分。这样，一名共同导演与两名共同演员贡献相同。相关影片不足十部时，再按出品地和年份补齐。两片年份记作 $t_i,t_j$，有共同出品地时 $I_(i j)=1$，否则为 0。

$
  S_("补位")(i,j) = 0.5 I_(i j) + frac(0.4, 1 + abs(t_i - t_j)).
$

补位系数也按优先级设定，最高分 $0.5 + 0.4 = 0.9$，低于一名共同演员的 1 分。这些权重未用评分数据调优。

《寒战 2》（6207）没有简介，首位为《寒战》（6208），演职得分 3。#emph[Ghazal al-banat]（33）没有共同演职员，首位为 #emph[La Beauté du diable]，补位分为 0.70。两种分数不能直接比较。 #sql-ref("2.1")

== 从《寒战》到全库检索
以《寒战》（6208）为起点。函数先排除输入影片，给每部候选片打分并返回检索依据，按相似度降序排列，同分时按编号升序。 #sql-ref("2.2")

#labelcap[表 5][6208 的完整检索结果。十行均来自剧情向量，片名保留库内写法。]

#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (auto, auto, 1fr, auto, auto, auto, 1fr, auto),
  align: (right,right,left,right,right,right,left,right),
  stroke: none,
  inset: (x: 3.8pt, y: 2.9pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[\#]], [#thead[ID]], [#thead[电影]], [#thead[相似度]], [#thead[\#]], [#thead[ID]], [#thead[电影]], [#thead[相似度]]),
  table.hline(stroke: 0.42pt + line-color),
  [1], [1204], [Rush Hour], [0.71239], [6], [10122], [Red Wine], [0.68322],
  [2], [9696], [解救吾先生], [0.71049], [7], [173], [警察故事], [0.68014],
  [3], [9051], [警察故事4之简单任务], [0.70078], [8], [8768], [Peomjoedosi], [0.67323],
  [4], [9763], [魔警], [0.69539], [9], [9957], [滅門], [0.67209],
  [5], [9879], [撕票風雲], [0.68857], [10], [9154], [Hostage], [0.66919],
  table.hline(stroke: 0.55pt + slate),
)
]

《尖峰时刻》（Rush Hour）与《寒战》都包含警方调查，但想看警队内部权力冲突的观众未必想看喜剧。这个例子说明，剧情相近仍可能有明显的风格差异。

#key[全库核验]　以 10,310 部电影逐一检索，每次均返回十部互异的其他电影。缺少简介的 904 部中，463 部仅凭演职关系即可排满，330 部需要部分补位，111 部完全依赖元数据。 #sql-ref("2.5")

#pagebreak()
#sources(part-b, ("pg/07_nearest.sql", "pg/07_all.sql", "pg/09_index.sql"))
== 余弦距离vs欧式距离 <single-distance>
受 Assoc. prof. Yu的启发，我们比较余弦距离和欧氏距离。对单位向量 $x,y$，记余弦相似度为 #box[$C = x^top y$]，欧氏距离为 #box[$d = norm(x-y)_2$]。展开平方可得

$
  d^2 = x^top x + y^top y - 2 x^top y = 2(1-C), wide d_"cos" = 1-C = frac(d^2, 2).
$

非负距离的平方保持次序。为了检验浮点运算下的实际效果，逐一用每条向量作为起点，排除自身，两种检索都用编号打破平局。向量范数与 1 的最大绝对偏差为 $1.46 times 10^(-7)$。 #sql-ref("2.3")
   

#labelcap[表 6][两种距离在 9,406 个起点上的精确检索结果。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (2fr,1fr,1fr),
  align: (left,right,right),
  stroke: none,
  inset: (x: 3.8pt, y: 2.9pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[精确检索检查]], [#thead[实测]], [#thead[分母或比较项]]),
  table.hline(stroke: 0.42pt + line-color),
  [有向电影对], [88,463,430], [$9406 times 9405$],
  [前十顺序完全一致的电影], [9,406], [9,406],
  [相同位置数], [94,060], [94,060],
  [余弦第十与第十一名并列], [1], [9,406],
  [最大换算残差], [$4.23 times 10^(-7)$], [$abs((1-C) - frac(d^2, 2))$],
  table.hline(stroke: 0.55pt + slate),
)
]

对单位向量，余弦距离随欧氏距离严格递增。实测中，9,406 个起点的前十部电影及其次序也完全一致。

== HNSW 的速度与召回率
精确检索要逐一比较向量。改用 HNSW 图索引能节省多少时间，又会漏掉多少近邻？为保留正式库的精确检索，我们将原库的 8,300 条向量复制到临时表，两种方法都在这张表上测试。

预热 12 次后，120 个起点在八种设置下各跑三轮，共计时 2,880 次。Recall\@10 是找回的精确前十名所占比例。返回不足十部记为短列表。 #sql-ref("2.4")

#labelcap[表 7][不同搜索宽度与年份限制下的时延和召回率。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (29mm,1fr,22mm,22mm,24mm,24mm),
  align: (left,left,right,right,right,right),
  stroke: none,
  inset: (x: 3.8pt, y: 2.9pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[年份条件]], [#thead[搜索方式]], [#thead[中位数 ms]], [#thead[P95 ms]], [#thead[Recall\@10]], [#thead[短列表 / 360]]),
  table.hline(stroke: 0.42pt + line-color),
  [无], [精确], [29.31], [37.52], [1.0000], [0],
  [], [HNSW 40], [7.15], [11.69], [0.9917], [0],
  [], [HNSW 100], [14.32], [21.54], [0.9967], [0],
  table.hline(stroke: 0.3pt + line-color),
  [$>=  2010$], [精确], [28.86], [37.18], [1.0000], [0],
  [], [HNSW 40], [7.56], [11.79], [0.5542], [300],
  [], [HNSW 100], [14.76], [23.24], [0.9150], [84],
  [], [HNSW 40 + 严格迭代], [14.34], [29.66], [0.9575], [0],
  [], [HNSW 100 + 严格迭代], [17.10], [33.11], [0.9733], [0],
  table.hline(stroke: 0.55pt + slate),
)
]

HNSW 后的数字表示 #raw("ef_search")。以 40 为例，无年份限制时，中位时延由 29.31 毫秒降至 7.15 毫秒。限制年份后，360 次查询中有 300 次不足十部。严格迭代补足了数量，但每轮 120 个起点中仍有 36 个与精确检索的结果集合不同。演示采用精确检索。
#conclusion[2][我们用 MPNet 编码剧情简介，按余弦相似度精确检索相似电影。缺少向量时，按共同导演和演员的人数加权计分，不足十部再按出品地和年份补齐。对全库 10,310 部电影逐一测试，每次均按得分从高到低返回十部互不重复的其他电影。输入《寒战》，排名第一的是《尖峰时刻》，相似度为 0.71239。]

#pagebreak(weak:true)
#sources(part-c, ("sql/methods.sql", "pg/03_recommend.sql", "evidence/recommendations.csv"))
= 基于正负反馈的个性化推荐 <task-rec>
本章我们将从一位用户的四条观影记录出发，分析好评和差评如何改变排名，再用 MovieLens 的后续评分检验推荐效果，最后讨论新用户和新电影的冷启动问题。 #link(<try-rec>)[自定义片单见第 30 页。]

== 从四条观影记录到十部推荐
Task 2 只需输入一部电影。现在，用户既喜欢《黑暗骑士》，也喜欢《盗梦空间》。怎样结合两条线索，为他推荐十部没看过且互不重复的电影？

=== 候选筛选
用户还将《泰坦尼克号》和《海底总动员》标为“看过”。SQL 先排除这四部，再按候选片是否有 MovieLens 群体评分分组。五个演示账号均不参与群体统计。 #sql-ref("3.1")

=== 从共同好评到推荐得分
有群体评分的电影进入共评组（CF）。以《搏击俱乐部》为例，分别统计它与《黑暗骑士》《盗梦空间》的共同好评人数，按第 3.3 节的公式换算为两项相似度，取平均即为正分。 #sql-ref("3.2")

没有群体评分的电影进入剧情组（Plot），按剧情相似度加权打分。两组分数不能直接比较，分别排名。暂将能与好评片比较的剧情组第一名放在第五位，其余九部从共评组选。第 3.10 节检验留位的影响。

=== 差评如何影响推荐决策
若用户将《海底总动员》从“看过”改为“不喜欢”，候选集保持不变。只考虑好评的算法仍会给出原榜单。

要让这条差评影响排名，可用同样的方法计算候选片与《海底总动员》的相似度。一般地，正分取候选片与好评片的平均相似度，扣分取它与差评片的平均相似度乘以差评系数，缺失项记零。

正分减去扣分就是净分。组内优先排能与好评片比较的电影，再按净分降序排。净分保留九位小数后仍相同，先看谁的好评人数多，再看谁的编号小。新用户还没有任何记录时，所有电影都是零分，按好评人数就能排出第一张热门榜（见#sec-ref(<user-cold>)）。 #sql-ref("3.3")

=== 加入差评前后的排名变化
表 8 固定已看集合，只改变对《海底总动员》的评价。取初始参数 $(alpha,L,b)=(10,0.5,5)$，扣分为候选片与该片相似度的 $1/12$。以《搏击俱乐部》为例，净分为 $0.46957-0.40462/12 approx 0.43585$。第 3.3 节推导扣分系数，#sec-ref(<penalty-crossing>)从共同好评人数复算相似度。 #sql-ref("3.4")

#labelcap[表 8][给《海底总动员》差评前后，推荐榜前三名的变化。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
 columns: (1fr,20mm,20mm,20mm,20mm,20mm), align: (left,right,right,right,right,right),
 stroke:none, inset:4pt, table.hline(stroke:0.7pt + slate),
 table.header([#thead[候选电影]], [#thead[正分]], [#thead[扣分]], [#thead[净分]], [#thead[补评前]], [#thead[补评后]]),
 table.hline(stroke:0.5pt + slate),
 [《无间行者》], [0.49406], [0.02684], [0.46722], [第 1 名], [第 1 名],
 [《搏击俱乐部》], [0.46957], [0.03372], [0.43585], [第 2 名], [第 3 名],
 [《黑暗骑士崛起》], [0.46481], [0.02017], [0.44463], [第 3 名], [第 2 名],
 table.hline(stroke:0.55pt + slate),
)
]
#note[账号 $-4$ 没有差评，净分等于正分。账号 $-1$ 的正分相同，扣分和净分见表中第三、四列。各列独立舍入。]

《搏击俱乐部》原本领先约 0.0048 分，却比《黑暗骑士崛起》多扣约 0.0135 分，因而从第二名降至第三名。排名确实改变了。要判断这次调整是否合理，还需要用户后来的评分。

#sources(part-c, ("sql/methods.sql", "pg/05_engine.sql", "pg/06_record.sql"))
== 推荐质量评估 <rank-metric>
表 8 展示了差评如何改变排名。下面用真实用户早期的评分生成榜单，考察他们后来喜欢的电影能否进入前十，以及进入后排在第几位。

=== NDCG\@10 与位置折损
假设用户后来给一部电影打了五星。把它排在第一位，应当比排在第十位得分更高。设 $R$ 为后续获得至少四星的目标电影数，只评估 $R >= 1$ 的用户。第 $k$ 位命中其中一部时 $y_k=1$，否则为 0。

$
  upright("NDCG@10") = frac(
    display(sum_(k=1)^(10) frac(y_k, log_2(k+1))),
    display(sum_(k=1)^(min(10, R)) frac(1, log_2(k+1)))
  ).
$

分子把每次命中按位置折算成分数。分母是把用户喜欢的电影全部往前排时能得到的最高分。两者相除，满分为 1。

=== NDCG\@10 计算示例

以 2015 至 2018 年的用户 76 为例，先用早期评分推荐，再用后续好评检验。八部候选片后来获得好评，理想榜单把它们排在前八位，分母约为 3.95346。 #sql-ref("3.5")

两张榜单的第一名都是《星球大战 5：帝国反击战》，均命中。加入差评后，第十名从《夺宝奇兵 3》换成了 #emph[Office Space]，恰好多命中一部。分子增加 $frac(1, log_2(11)) approx 0.28906$，两张榜单的 NDCG 分别为

$
  frac(1, 3.95346) approx 0.25294, wide
  frac(1 + 0.28906, 3.95346) approx 0.32606.
$
#block(breakable:false,above:7pt,below:5pt)[
  #discount-figure()
  #figcap(3)[第 $k$ 位命中一部好评片时对分子的贡献。深色柱表示用户 76 新增的第十位命中。]
]
=== 命中、低分与覆盖
没有评分和明确的差评在 NDCG 中都记零分，含义却不同。因此，我们同时记录命中人数、低分条数与覆盖电影数。

#labelcap[表 9][NDCG 以外的三项评价指标。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
 columns:(auto,1fr),stroke:none,inset:5pt,
 table.hline(stroke:0.7pt + slate),
 [#key[命中人数]], [多少人的前十名中至少有一部后来获得好评？],
 [#key[低分条数]], [所有推荐中，有多少条后来被用户打了两星及以下？未评分的不计入。],
 [#key[覆盖电影数]], [合并所有人的榜单，去重后还剩多少部电影？],
 table.hline(stroke:0.55pt + slate),
)
]

用户 76 的命中数和 NDCG 同时提高，原因是第十位多命中一部。若只改变已命中电影的顺序，命中数保持不变，NDCG 仍能反映差异。

#sources(part-c, ("sql/methods.sql", "pg/04_threshold.sql", "pg/05_engine.sql"))

== 共评相似度与差评权重
=== 样本量与相似度平滑
我们以其他用户的共同好评衡量电影的相似度。若两部电影的好评者完全重合，无论是一人还是一百人，普通余弦相似度 [1] 都等于 1。
记 $x_i$ 为电影 $i$ 的好评向量，每位用户占一行，四星及以上记 1，其余记 0。SQL 按电影统计好评人数 $n_i=x_i^top x_i$，再按用户自连接，得到两部电影的共同好评人数 $n_(i j)=x_i^top x_j$。 #sql-ref("3.6")

为减少小样本造成的高分，给每部电影分配独立的单位基向量 $e_(i)$，在原列后附加 $sqrt(alpha) thin e_(i)$。对不同电影，新分量内积为零，各自的模长平方增加 $alpha  >= 0$。对 $i != j$ 且 $n_i, n_j > 0$ 的情形，有

$
  C_(0)(i,j) = frac(n_(i j), sqrt(n_i n_j)), wide
  z_i = (x_i, sqrt(alpha) thin e_i), wide
  C_(alpha)(i,j) = frac(z_i^top z_j, norm(z_i) norm(z_j))
    = frac(n_(i j), sqrt((n_i + alpha)(n_j + alpha))).
$

把普通余弦 $C_0$ 提出来，就能看出平滑参数 $alpha$ 对每部电影的影响。若两片各有 $n>0$ 个好评，公式可进一步简化。

$
  C_alpha = C_0 sqrt(frac(n_i, n_i + alpha)) sqrt(frac(n_j, n_j + alpha)), wide
  C_alpha = C_0 frac(n, n + alpha) quad (n_i = n_j = n).
$
假设两片的好评者完全重合，看看不同人数下的相似度。

#labelcap[表 10][好评者完全重合时，平滑对相似度的影响。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1fr,24mm,24mm,24mm,24mm),
  align: (left,right,right,right,right),
  stroke: none,
  inset: (x: 3.8pt, y: 2.9pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[好评者完全重合]], [#thead[$n=1$]], [#thead[$n=5$]], [#thead[$n=10$]], [#thead[$n=100$]]),
  table.hline(stroke: 0.42pt + line-color),
  [$C_(0)$], [1.000], [1.000], [1.000], [1.000],
  [#hi[$C_(10)$]], [#hi[0.091]], [#hi[0.333]], [#hi[0.500]], [#hi[0.909]],
  table.hline(stroke: 0.55pt + slate),
)
]

表 8 先取 $alpha=10$。两片各有十个好评时，平滑后相似度减半。这也可能压低真正相似的冷门片。Koren [2] 按共同评分人数收缩相关系数，本文按两片各自的好评数收缩余弦。无交集或分母为零时取零。

=== 差评权重的收缩
对候选片 $i$，分别计算它与好评片集合 $P$、差评片集合 $N$ 的平均相似度 $A$ 和 $B$。没有共同好评的电影按零计入平均，空组取零。记差评数 $m=abs(N)$。

$
  A = frac(1, abs(P)) sum_(j in P) C_(alpha)(i,j), wide
  B = frac(1, m) sum_(j in N) C_(alpha)(i,j).
$
同样的 $B$，可能来自一条差评，也可能来自一百条。为了减小少量差评的影响，设 $d$ 为修正后的负向关联。第一项衡量 $d$ 与各观测值的偏差，第二项通过 L2 正则化将估计向零收缩。

$
  J(d) = underbrace( sum_(j in N) (d - C_(alpha)(i,j))^2,数 据 拟 合 项)+underbrace(b d^2,正 则 化 项), quad
  J'(d) = 2(m+b)d - 2m B, quad b >= 0.
$

当 $m+b>0$ 时，$J''(d)=2(m+b)>0$。令 $J'(d)=0$，得到唯一极小点 $d^* = frac(m B, m+b)$。再设扣分系数上限为 $L >= 0$，得到

$
  S_i = A - L d^* = A - lambda(m) B, wide
  lambda(m) = cases(
    display(frac(L m, m+b)) & quad (m > 0),
    0 & quad (m = 0)
  ).
$

无差评时令 $d^*=0$。有差评时，$b=0$ 对应固定系数。若 $b>0$，则 $m=b$ 时系数达到上限的一半。表 8 取 $L=0.5,b=5$，即最多扣除 $B$ 的一半。此时 $lambda(1)=frac(1,12)$，$lambda(5)=frac(1,4)$。初值是否合适由#sec-ref(<cf-results>)检验。

#sources(part-c, ("pg/04_threshold.sql", "evidence/15-manual.txt"))
== 排名反转的临界点 <penalty-crossing>
引入差评后，得分变化未必导致排名变化。以表 8 的《搏击俱乐部》（$F$）和《黑暗骑士崛起》（$D$）为例，先还原两片的得分，再令得分相等，求出排名发生变化的临界系数。

用户 $-1$ 喜欢《黑暗骑士》（97）和《盗梦空间》（1037），不喜欢《海底总动员》（1026）。三片分别有 112、107、95 个好评。固定 $alpha=10$，下表中间三列统计每部候选片与它们的共同好评人数。

#labelcap[表 11][候选片的好评人数、共同好评人数及两项平均相似度。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1.2fr, auto, auto, auto, auto, auto, auto),
  align: (left,right,right,right,right,right,right),
  stroke: none,
  inset: (x: 3.8pt, y: 2.9pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[候选电影]], [#thead[$n_(i)$]], [#thead[97]], [#thead[1037]], [#thead[1026]], [#thead[$A$]], [#thead[$B$]]),
  table.hline(stroke: 0.42pt + line-color),
  [F#h(1em) Fight Club], [179], [65], [76], [57], [0.46957], [0.40462],
  [D#h(1em) The Dark Knight Rises], [55], [45], [37], [20], [0.46481], [0.24209],
  table.hline(stroke: 0.55pt + slate),
)
]

以 $F$ 为例，代入三组共同好评人数可得

$
  A_F = frac(1, 2) (frac(65, sqrt(189 dot 122)) + frac(76, sqrt(189 dot 117))), wide
  B_F = frac(57, sqrt(189 dot 105)).
$

故 $F$ 的扣分为 $0.40462/12 approx 0.03372$，与表 8 一致。用未舍入的相似度求得

$
  S_F - S_D approx 0.0047642 - 0.1625308 thin lambda, wide
  lambda_(*) = frac(A_F - A_D, B_F - B_D) approx 0.0293126.
$

#block(breakable:false,above:7pt,below:5pt)[
  #score-diff-figure()
  #figcap(4)[两部候选电影的得分差随差评系数变化。零线上方为《搏击俱乐部》领先。]
]

交点左侧 $F$ 领先，右侧 $D$ 领先。临界值取决于当前用户的反馈和所选电影。

=== 用 SQL 验证排名反转
固定 $m=1$、$L=0.5$，可反解出 $b_(*) = frac(L, lambda_(*)) - 1 approx 16.0575$。因此，取相邻整数 16 和 17 就应观察到换位。令 $b=0$ 还能直接检验临界系数两侧的次序。 #sql-ref("3.7")

#labelcap[表 12][临界系数两侧的实际排名与未舍入得分差。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1fr, 1fr, 1fr, 1fr, 1fr, 1fr),
  align: (right,right,right,right,right,right),
  stroke: none,
  inset: (x: 3.8pt, y: 2.9pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[$L$]], [#thead[$b$]], [#thead[$lambda$]], [#thead[第 2 名]], [#thead[第 3 名]], [#thead[$S_(F)-S_(D)$]]),
  table.hline(stroke: 0.42pt + line-color),
  [0.029], [0], [0.029000], [F], [D], [$+.000051$],
  [0.030], [0], [0.030000], [D], [F], [$-.000112$],
  [0.500], [16], [0.029412], [D], [F], [$-.000016$],
  [0.500], [17], [0.027778], [F], [D], [$+.000249$],
  [0.500], [5], [0.083333], [D], [F], [$-.008780$],
  table.hline(stroke: 0.55pt + slate),
)
]

四组边界测试均符合预测。若将 $b$ 增至 20，$lambda$ 降至 0.02381，$F$ 回到第二位。一次换位只能说明机制生效，参数选择还需跨用户检验。

#sources(part-c, ("pg/05_split.sql", "pg/05_lock.sql", "pg/06_compare.sql", "evidence/cohorts.csv"))
== 时间划分与参数选择
本节检验能否找到一组稳定优于初始方案的参数。仅使用 610 名 MovieLens 用户对 3,701 部电影的 69,445 条评分，排除演示反馈。两库上映年份不一致时取较晚者，避免电影过早进入候选集。

=== 可用数据的时间边界
#key[共评推荐]#h(1em) 以 2015 至 2018 年为例，只用 2015 年前上映且已有评分的电影，群体统计也只用此前的评分。按每人在原始 MovieLens 中首次评分的 UTC 年份分组，确保测试用户没参与此前的统计。

#key[模拟新片]#h(1em) 新增的 1,106 部电影没有可供复核的 MovieLens 评分。我们改用有历史记录的电影模拟冷启动。若评测从 $t$ 年开始，群体统计只用 $t-4$ 年以前的评分。将 $[t-4,t)$ 内上映、在该截止点之前没有评分的电影作为新片。本例为 2011 至 2014 年。用户前段评过的新片只用于排除已看，隐藏其评分高低，共 1,375 条。

#labelcap[表 13][分时段的候选规模与有效样本数。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1fr,1fr,1fr,1fr,1fr,1fr),
  align: (left,left,right,right,right,right),
  stroke: none,
  inset: (x: 3.8pt, y: 2.9pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[用途]], [#thead[年份]], [#thead[共评候选]], [#thead[共评人数]], [#thead[新片候选]], [#thead[剧情人数]]),
  table.hline(stroke: 0.42pt + line-color),
  [验证], [2003--06], [1,583], [75], [329], [63],
  [验证], [2007--10], [2,378], [78], [393], [51],
  [验证], [2011--14], [2,855], [65], [397], [51],
  [#hi[复核]], [#hi[2015--18]], [#hi[3,184]], [#hi[140]], [#hi[333]], [#hi[96]],
  table.hline(stroke: 0.55pt + slate),
)
]

#note[电影数为个人排除前的规模。两组任务的入选条件不同，人数不能直接相加。]

#key[个人历史]#h(1em) 将每人在时段内符合范围的 $n$ 条评分按时间排序。以第 $floor(0.7n)+1$ 条的时间为界，之前约 70% 生成榜单，其余用于检验，与分界时间相同的记录均归后段。前段至少评过五部老片且有好评，后段至少有一条目标好评。共评实验以老片为目标，剧情实验以模拟新片为目标。这一筛选偏向活跃用户。 #sql-ref("3.8")

#block(breakable:false,above:7pt,below:5pt)[
  #cohort-flow()
  #figcap(5)[2015 至 2018 年各项实验的入选条件。各组分别筛选，同一人可参与多项实验。]
]

=== 前期选参，后期复核
对每组参数 $theta in G$，先求各时段的平均 NDCG\@10，再将三个均值等权平均。$U_t$ 是从 $t$ 年起入选的用户集合，$D_u(theta)$ 为用户 $u$ 在#sec-ref(<rank-metric>)的得分。

$
  hat(theta) in op("arg max", limits: #true)_(theta in G)
  frac(1, 3) sum_(t in \{2003, 2007, 2011\})
  frac(1, abs(U_t)) sum_(u in U_t) D_(u)(theta).
$

均值并列时先选低分推荐少的，再按参数顺序取较小值。锁定方案后，计算复核期内每位用户相对初始方案的得分差。按用户有放回抽样 5,000 次，取平均差的 2.5% 和 97.5% 分位数作为 95% 区间。

后四年只作历史复核。它们未参与本轮选参，但早期实验用过这些数据。

#key[替换标准]　仅在低分推荐不增加、复核期 NDCG 增益区间全为正时替换初值。

#set par(leading:0.54em,spacing:0.74em)
#sources(part-c, ("pg/05_search.sql", "pg/05_stability.sql", "evidence/sql-grid.csv", "evidence/05-stability.txt"))
== 400 组参数的筛选与检验 <cf-results>
表 8 采用初始值 $(alpha,L,b)=(10,0.5,5)$。参数改变得分，却未必改变排序，因此直接比较各组参数生成的榜单。图 6 中 $L=0$ 时七种 $b$ 等价，只计算一次，共 $8(1+7 times 7)=400$ 组。218 人共产生 87,200 张榜单。 #sql-ref("3.9")

#block(breakable:false,above:7pt,below:5pt)[
  #profiles-figure()
  #figcap(6)[三个验证时段的平均 NDCG。每幅只改变一个参数，横轴按离散取值等距排列，两线共用纵轴。]
]

=== 平滑参数的选择
固定 $(L,b)=(0.5,5)$，$alpha$ 从 0 增到 10 时，验证均值从 0.11589 升到 0.13032，增到 100 时又降到 0.12169。换成 $(0.75,20)$，最高点仍在 10。这两个对照都支持适度收缩，过强的收缩可能埋没冷门电影的有效信息。

=== 扣分上限与实际扣分
固定 $alpha=10$，只把 $L$ 从 0.5 提到 0.75，均值降至 0.12753。再把 $b$ 从 5 提到 20，均值升至 0.13054。令两组差评系数相等，解 $frac(0.5m,m+5)=frac(0.75m,m+20)$，得正数交点 $m=25$。差评有 1 至 24 条时，上限更高的方案反而扣得更轻。后四年有差评的 88 人中，75 人在此范围内。

#labelcap[表 14][代表性参数组合在三个验证时段的表现。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1fr,24mm,24mm,24mm,22mm,14mm),
  align: (left,right,right,right,right,right),
  stroke: none,
  inset: (x: 3.8pt, y:2.7pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[$( alpha ,L,b)$]], [#thead[2003--06]], [#thead[2007--10]], [#thead[2011--14]], [#thead[均值]], [#thead[名次]]),
  table.hline(stroke: 0.42pt + line-color),
  [$0, med 0, med 0$], [0.08907], [0.14768], [0.12723], [0.12133], [197],
  [$10, med 0, med 0$], [0.10037], [0.15142], [0.13136], [0.12772], [62],
  [$10, med .125, med 0$], [0.10368], [0.15491], [0.12947], [0.12935], [11],
  [$10, med .5, med 5$], [0.10510], [0.15504], [0.13082], [0.13032], [4],
  [#hi[$10, med .75, med 20$]], [#hi[0.10440]], [#hi[0.15431]], [#hi[0.13293]], [#hi[0.13054]], [#hi[1]],
  table.hline(stroke: 0.55pt + slate),
)
]

=== 重抽样与选参稳定性
$(10,0.75,20)$ 在前两个时段都落后于默认方案，靠第三个时段反超，平均只领先 0.00022。为检验排名是否稳定，我们在每个时段内有放回地抽取同样多的用户，让所有方案用同一批人比较，重复选参 5,000 次。 #sql-ref("3.9")
原第一名仅胜出 222 次（4.44%），而 $alpha=10$ 的组合共胜出 1,916 次（38.32%）。这 400 组参数中没有明显占优的唯一组合。下文固定验证期选出的组合，在后四年复核。

#sources(part-c, ("pg/06_compare.sql", "evidence/sql-methods.csv", "evidence/sql-effects.csv", "evidence/sql-decision.csv"))
=== 固定参数后的历史复核
在 2015 至 2018 年的 140 名用户中，对同一人固定候选电影与个人历史，只改计分方法。表中低分按推荐条数统计，覆盖按不同电影数统计。 #sql-ref("3.10")

#labelcap[表 15][预先选定的 11 种共评方案中列出 8 种。分数和差值分别用未舍入的数值计算。]

#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1.35fr, auto, auto, auto, auto, auto),
  align: (left,left,right,right,right,right),
  stroke: none,
  inset: (x: 3.8pt, y:2.7pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[方法]], [#thead[$( alpha ,L,b)$]], [#thead[NDCG]], [#thead[命中人数]], [#thead[低分]], [#thead[覆盖]]),
  table.hline(stroke: 0.42pt + line-color),
  [普通余弦], [$0,0,0$], [0.12180], [73], [13], [184],
  [只加平滑], [$10,0,0$], [0.12366], [70], [15], [106],
  [去掉默认平滑], [$0,.5,5$], [0.12928], [71], [14], [211],
  [固定扣一半], [$10,.5,0$], [0.13502], [69], [14], [183],
  [验证最优固定系数], [$10,.125,0$], [0.13084], [71], [15], [109],
  [#hi[默认方案]], [#hi[$10,.5,5$]], [#hi[0.13415]], [#hi[72]], [#hi[16]], [#hi[130]],
  [联合验证首位], [$10,.75,20$], [0.13140], [70], [14], [120],
  [只改变上限 $L$], [$10,.75,5$], [0.13938], [71], [15], [147],
  table.hline(stroke: 0.55pt + slate),
)
]

=== 共评推荐的消融实验
#key[差评的作用] 加入动态扣分后，平均 NDCG 提高 0.01050，95% 区间为 $[0.00342,0.01880]$。多命中两人，也多了一条低分推荐。跨日评分的 77 人平均提高 0.01548。另 63 人在同一天评分，评分时间也可能晚于观影，难以据此判断长期效果。

#key[平滑的代价] 加入平滑后，覆盖从 211 部降至 130 部。平均得分提高 0.00487，但区间 $[-0.00602,0.01600]$ 包含零，尚无法确认这项收益。

#key[固定扣分与动态扣分] 相比固定扣除 $B$ 的一半，默认方案低 0.00087，区间 $[-0.00862,0.00686]$。让两类方法分别选参后，动态方案高 0.00055，区间 $[-0.00476,0.00540]$。两次都看不出稳定优势。

#labelcap[表 16][默认方案相对只加平滑的变化，按历史差评条数分组。]

#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (19mm,21mm,28mm,1fr,43mm),
  align: (left,right,right,center,right),
  stroke: none,
  inset: (x: 3.8pt, y:2.7pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[$m$]], [#thead[人数]], [#thead[$Delta$ NDCG]], [#thead[提高 / 持平 / 降低]], [#thead[配对 95% 区间]]),
  table.hline(stroke: 0.42pt + line-color),
  [0], [52], [0.0000], [0 / 52 / 0], [$[0,0]$],
  [1--2], [27], [0.0122], [7 / 16 / 4], [$[-.0088,.0344]$],
  [3--9], [34], [0.0149], [8 / 21 / 5], [$[-.0027,.0384]$],
  [$>= 10$], [27], [0.0235], [13 / 11 / 3], [$[0.0061,.0430]$],
  table.hline(stroke: 0.55pt + slate),
)
]

52 人没有差评，榜单不变。其余 88 人中，87 人的排名变了，只有 40 人的 NDCG 改变。比如两部没被后续好评命中的电影互换位置，得分就不变。以上分组和多组比较均为探索性分析，区间未作多重校正。

验证期第一名比默认方案少两条低分推荐，但 NDCG 下降 0.00276，区间为 $[-0.00734,0.00144]$。表 15 中的 0.13938 虽然更高，若据此改选参数，就会把复核数据用于调参。

因此保留初始参数 $(10,0.5,5)$。这批用户至少评过五部老片，并且有过好评。对于尚未评分的新用户，还需单独比较第一张榜单的生成方式。

#sources(part-c, ("pg/user_cold.psql", "evidence/user-cold-start.csv", "evidence/user-cold-demo.csv"))
== 用户冷启动与第一张片单 <user-cold>

新用户还没留下喜好，我们先给他们看同一张热门榜。排在前面的应该是好评人数最多的电影，还是好评率最高的电影？

=== 好评人数 vs 好评率

回到 2015 年。此前《肖申克的救赎》有 221 条评分，195 条好评，好评率约 88%。#emph[Living in Oblivion] 仅有 12 条评分，却全是好评。按好评人数，前者第一。换成好评率，后者第一。

我们只用 2015 年前的记录，给 3,184 部电影排出三张前十榜。记一部电影的好评人数为 $h$，总评分人数为 $v$，全部评分中的好评比例为 $p approx 0.528$。第三种方法给每部电影补入相当于 20 条平均水平的评分，减轻小样本的影响。20 是预设的对照值。 #sql-ref("3.11")

我们用 2015 至 2018 年首次评分、且在候选范围内留下记录的 143 名用户检验这三张榜单。生成榜单时不看他们的任何评分，评测时用整个时段内的记录检查命中。这里取消了前面五条历史评分的门槛。

#labelcap[表 17][每个人看到相同的候选电影。低分只统计确实给了两星及以下的记录。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1fr,30mm,23mm,23mm,26mm),align:(left,center,right,right,right),
  stroke:none,inset:(x:6pt,y:4.5pt),table.hline(stroke:0.7pt + slate),
  table.header([#thead[排名依据]],[#thead[排序分数]],[#thead[NDCG\@10]],[#thead[命中人数]],[#thead[低分条数]]),
  table.hline(stroke:0.5pt + slate),
  [#hi[好评人数]],[$h$],[#hi[0.36698]],[#hi[122]],[48],
  [好评率],[$h/v$],[0.02161],[28],[5],
  [平滑好评率],[$frac(h+20p,v+20)$],[0.34977],[119],[43],
  table.hline(stroke:0.55pt + slate),
)
]

直接按好评率选出的十部电影好评率均为 100%，每部却只有 7 至 12 人评过。它们只命中 28 人，低分也少，但没有评分不能当作满意。平滑后命中 119 人，相对好评人数榜的 NDCG 差值为 $-0.01721$，95% 区间 $[-0.03738,0.00325]$。系统保留更简单的好评人数榜。

=== 第一条反馈如何改变榜单

#key[完全空白] 演示账号 $-2$ 的正分、扣分都是零，同分规则决定了整张榜。《肖申克的救赎》以 274 个好评排第一。这里调用完整数据库，所以人数高于 2015 年前的 195 人。

#key[只标记看过] 电影从候选中移除，下一部递补。用户没有表达喜恶，其余电影的相对次序不变。

#key[只给差评] 账号 $-3$ 只给《海底总动员》差评。它与《肖申克的救赎》有 56 位共同好评者，与 #emph[Disclosure] 却没有一位。用户没给过好评，正分均为零。按一条差评的系数 $1/12$，前者的净分为

$
  0 - frac(1,12) times frac(56,sqrt((95+10)(274+10))) approx -0.02702.
$

#emph[Disclosure] 只有 25 个好评，却以零分排到第一。此时算法只能避开与差评片相似的电影。差评系数只要大于零，两片的先后次序就不会改变。

#key[只给好评] 账号 $-5$ 只喜欢《哪吒闹海》。这部片没有群体好评，无法靠共同好评区分候选片。前四名仍和热门榜相同，剧情相似度却让《哪吒之魔童闹海》进入第五位。

#sources(part-c, ("pg/user_cold.psql", "evidence/user-cold-results.csv", "evidence/user-cold-diff.csv"))
=== 评分数量与个性化收益

固定用户和后续评分，只改变可见的历史长度。热门榜与共评推荐都排除已知的已看片，只有后者使用喜恶。两组均从同一批老片中选十部。 #sql-ref("3.11")

#key[样本筛选]　仍按时间划分前约 70% 和后约 30%。143 人中有 100 人前段至少评过 20 部。排除需拆开同一秒评分的 5 人和后段无好评的 3 人，最终比较 92 人。

#labelcap[表 18][每次只显示最早的 $k$ 条评分。命中和低分按“热门榜 / 共评推荐”排列。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
 columns: (1fr,23mm,23mm,24mm,32mm,27mm), align:(left,right,right,right,right,right),
 stroke:none,inset:(x:4.8pt,y:2.7pt),table.hline(stroke:0.7pt + slate),
 table.header([#thead[可见评分]],[#thead[热门榜]],[#thead[共评推荐]],[#thead[平均差值]],[#thead[命中人数]],[#thead[低分条数]]),
 table.hline(stroke:0.5pt + slate),
 [0 条],[0.05269],[0.05269],[0],[22 / 22],[4 / 4],
 [1 条],[0.05377],[0.04213],[−.01164],[23 / 21],[4 / 2],
 [3 条],[0.05599],[0.04631],[−.00968],[25 / 23],[4 / 1],
 [5 条],[0.05996],[0.05289],[−.00707],[26 / 25],[4 / 2],
 [10 条],[0.06336],[0.06181],[−.00155],[26 / 30],[4 / 2],
 [#hi[20 条]],[0.06793],[0.08418],[#hi[+.01625]],[27 / 42],[5 / 3],
 [完整前段],[0.09635],[0.14204],[+.04569],[36 / 52],[9 / 12],
 table.hline(stroke:0.55pt + slate),
)
]
#note[差值为两组平均 NDCG\@10 之差，按未舍入值计算。表 17 用整个时段检验，表 18 仅用后段，零反馈得分不可直接比较。]

首条评分为好评的 73 人中，共评推荐均分为 0.04633，低于热门榜的 0.06100。

在全部 92 人中，前 10 条评分使共评推荐多命中 4 人，但平均得分仍较低，因为命中位置也会影响 NDCG。开放 20 条时，多命中 15 人，均分首次在所测档位中领先。

#block(breakable:false,above:7pt,below:5pt)[
  #cold-figure()
  #figcap(7)[共评推荐与热门榜的配对差值。按用户重抽 5,000 次，横线为 95% 区间。]
]

=== 20 条评分与切换门槛

20 条时，31 人得分提高，45 人持平，16 人降低，平均差的区间为 $[-0.01201,0.04372]$。只有开放完整前段后，区间才全部高于零，达到 $[0.01231,0.07800]$。但每人前段有 20 至 795 条，中位数为 65.5 条，这些区间未做多重比较校正。

#key[排除已看片的影响]　若始终排除前段所有已看片，只逐步公开喜恶，热门榜固定为 0.09635，共评推荐在 5 条时就达到 0.10038。可见，已看记录的完整性也会改变两者的交点。

这 92 人的评分较多，且有 32 人在同一天集中评分，难以据此确定统一的切换门槛。因此，新用户先按好评人数排序。

#sources(part-c, ("sql/methods.sql", "pg/05_engine.sql", "evidence/sql-grid.csv", "evidence/sql-effects.csv"))
== 电影冷启动与剧情加权
没有群体评分时，我们沿用 Task 2 的剧情向量。若用户既喜欢法庭片，也喜欢超级英雄电影，推荐新蝙蝠侠电影时，他对《黑暗骑士》的好评应有更大权重。

=== 按剧情相似度分配权重
等权平均容易低估最相关的电影，只看最相似的一部又容易受偶然匹配影响。

只保留有向量的好评片 $P_v$ 和差评片 $N_v$。取其中任一非空组 $H$，记候选片 $i$ 与历史片 $j$ 的剧情余弦相似度为 $s_j$。在加权平均之外加入熵项，鼓励权重分散。$beta$ 越大，越偏向相似度高的电影。

$
  max_(w_j >= 0, med sum_(j in H) w_j = 1)
    (beta sum_(j in H) w_j s_j - sum_(j in H) w_j ln w_j), wide beta >= 0.
$

这里用自然对数，$w_j=0$ 时对应的熵项按极限取零。目标函数严格凹。对组内权重和为 1 的约束引入乘子 $eta$，由一阶条件得到

$
  beta s_j - ln w_j - 1 + eta = 0 quad ==> quad
  w_j = exp(eta - 1) exp(beta s_j).
$

归一化后，公共因子 $exp(eta - 1)$ 抵消，得到 Softmax 权重。将相似度统一减 1 不改变权重比，还能避免指数过大。好评组和差评组分别加权，再用 $gamma$ 控制扣分。

$
  w_j = frac(exp[beta (s_j - 1)], sum_(k in H) exp[beta (s_k - 1)]), wide
  T_i = sum_(j in P_v) w_j^(+) s_j - gamma sum_(j in N_v) w_j^(-) s_j.
$

空组记零。$beta=0$ 时各片等权。初始方案取 $(beta,gamma)=(12,0.5)$，相似度高出 0.2 的电影获得约 $exp(12 times 0.2) approx 11$ 倍权重，负向均值扣一半。若 $beta=32$，同样的差距会放大到约 602 倍。下文用历史评分检验这两项设置。

对用户 $-1$ 推荐 #emph[Batman & Robin] 时，《黑暗骑士》占好评组权重的 99.37%。加权正分为 0.61734，因《海底总动员》扣 0.09386，按原始精度得净分 0.52347。 #sql-ref("3.12")

=== 权重集中度与推荐效果
交叉比较 $beta in \{0,1,2,4,8,12,16,24,32,64\}$ 和 $gamma in \{0,.25,.5,.75,1\}$，165 人产生 8,250 张验证榜单。后四年有 96 人给 333 部模拟新片中的至少一部打过好评，用他们的后续评分复核。

#labelcap[表 19][剧情加权参数的验证与复核结果。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1fr,21mm,21mm,26mm,25mm,18mm),
  align: (left,left,right,right,right,right),
  stroke: none,
  inset: (x: 3.8pt, y:2.7pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[方法]], [#thead[$( beta , gamma )$]], [#thead[验证均值]], [#thead[复核均值]], [#thead[命中人数]], [#thead[低分]]),
  table.hline(stroke: 0.42pt + line-color),
  [等权平均], [$0,.5$], [0.02617], [0.04148], [21], [4],
  [#hi[默认方案]], [#hi[$12,.5$]], [#hi[0.05307]], [#hi[0.11149]], [#hi[36]], [#hi[8]],
  [验证首位], [$32,.5$], [0.05996], [0.10462], [33], [8],
  [去掉差评], [$32,0$], [0.05340], [0.10297], [34], [8],
  table.hline(stroke: 0.55pt + slate),
)
]

相比等权平均，默认加权方案的 NDCG 提高 0.07001，区间 $[0.03139,0.11153]$，低分推荐从 4 条增至 8 条。固定 $beta=32$ 后加入差评，提升仅为 0.00165，区间 $[-0.00681,0.01208]$。共评中观察到的差评收益，在这里并不明确。
前三个时段分别选出 $beta=8,12,32$。后四年从 12 调到 32，NDCG 下降 0.00687，区间为 $[-0.01548,0.00290]$。

保留 $(beta,gamma)=(12,0.5)$。剧情加权优于等权平均，但继续集中权重的收益并不稳定。由于权重取决于相似度之间的差距，接下来重新检验两种距离的等价性。

#sources(part-c, ("pg/07_scores.sql", "evidence/07-distances.txt", "evidence/sql-effects.csv"))
== 多片加权下的距离选择 <history-distance>
#sec-ref(<single-distance>)表明，两种距离给出的单片近邻次序相同。合并多条历史时，相似度既决定各片的权重，也参与加权求和。为区分两者的影响，我们分别替换这两个位置的相似度。

记欧氏距离为 $d$，余弦相似度为 $C$。直接用欧氏距离打分时取 $E=1-d$，换算回余弦时取 $Q=1-frac(d^2,2)$。对同组内两部历史电影 $j,k$，有

$
  C_j - C_k = frac(d_j + d_k, 2) (E_j - E_k), wide
  frac(w_j, w_k) = exp[beta (s_j - s_k)].
$

电影对不同，$frac(d_j+d_k,2)$ 也会变，调整同一个 $beta$ 很难还原所有权重比。下表固定 $(beta,gamma)=(12,0.5)$。第一个字母表示用什么分数算权重，第二个表示对什么分数求平均。例如 EC 用欧氏分算权重，再对余弦相似度加权。

#labelcap[表 20][按权重和取值分别替换距离，记录 96 名用户的榜单变化。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1.4fr, auto, auto, auto, auto, auto),
  align: (left,left,right,right,right,right),
  stroke: none,
  inset: (x: 3.8pt, y:2.7pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[组合]], [#thead[相对 CC 的改动]], [#thead[次序变化]], [#thead[片目变化]], [#thead[首位变化]], [#thead[NDCG]]),
  table.hline(stroke: 0.42pt + line-color),
  [CC], [全用余弦], [0], [0], [0], [0.11149],
  [QQ], [平方距离换算], [0], [0], [0], [0.11149],
  [EC], [只换权重], [87], [36], [11], [0.10730],
  [CE], [只换取值], [79], [27], [4], [0.11027],
  [EE], [两处都换], [91], [47], [10], [0.10854],
  table.hline(stroke: 0.55pt + slate),
)
]

#note[三列变化均以 96 人为分母。片目变化包含在有序榜单变化中。]

#block(breakable:false)[
=== 权重变化对排名的影响
在用户 491 的 25 部好评片中，与《冰川时代 4》和《疯狂原始人》最接近的都是《冰川时代》（1243）。只换权重后，这条历史对前者的权重从 83.70% 降到 79.77%，对后者从 68.34% 降到 67.73%。前者由领先 0.01004 变为落后 0.00155，前两名互换。用户后来没有给这两片打分，所以这次换位没有可测的增益。

SQL 在每部候选片的全部 25 条好评上求窗口和，然后才筛选编号 1243。若先筛选再算分母，就会误得权重 1。 #sql-ref("3.13")
]

#block(breakable:false,above:7pt,below:5pt)[
  #distance-figure()
  #figcap(8)[相对 CC 的平均 NDCG 差值。前三行固定参数，末行分别用验证集重选参数。]
]

固定参数时，EE 改变了 91 人的榜单。NDCG 在 7 人身上提高、10 人身上降低，79 人持平。CC 和 EE 各试 50 组参数，均选出 $(32,0.5)$，复核均值分别为 0.10462 和 0.10770。

重新选参后，EE 比 CC 高 0.00308，95% 区间 $[-0.00210,0.00814]$ 包含零。换距离会改变榜单，但未显示稳定收益，因此保留余弦距离。

#sources(part-c, ("pg/08_slots.sql", "pg/08_series.psql", "evidence/06-review-slots.txt", "evidence/08-series.txt"))
== 混合推荐中的剧情留位
为剧情组保留第五位，就要从共评组少选一部。我们同时统计两组的后续命中，检验这一取舍对整张榜单的影响。
以 2015 至 2018 年为例，两组都只用 2011 年以前的群体评分。排除已看片前有 2,855 部老片和 333 部模拟新片。混排时两类电影的后续好评都算命中，因此不能直接与#sec-ref(<cf-results>)比较。分别留 0、1、2、3 个位置，依次安排在第 5、9、10 位，其余按共评排名填入。 #sql-ref("3.14")

#block(breakable:false,above:7pt,below:5pt)[
  #slots-figure()
  #figcap(9)[剧情组占用 $q$ 个推荐位置时的整榜 NDCG。各点对应实际评测的留位数。]
]

#labelcap[表 21][2015 至 2018 年。命中以人数计，覆盖以不同电影数计。]

#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1fr,31mm,24mm,24mm,24mm,17mm,17mm),
  align: (left,left,right,right,right,right,right),
  stroke: none,
  inset: (x: 3.8pt, y:2.7pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[$q$]], [#thead[剧情方法]], [#thead[NDCG]], [#thead[任意命中]], [#thead[新片命中]], [#thead[低分]], [#thead[覆盖]]),
  table.hline(stroke: 0.42pt + line-color),
  [0], [无], [0.11408], [65], [0], [16], [125],
  [#hi[1]], [#hi[加权]], [#hi[0.11810]], [#hi[68]], [#hi[11]], [#hi[15]], [#hi[165]],
  [2], [等权], [0.10757], [62], [3], [11], [200],
  [2], [加权], [0.11560], [69], [15], [14], [189],
  [3], [加权], [0.11154], [70], [18], [16], [205],
  table.hline(stroke: 0.55pt + slate),
)
]

#key[位置不变，只改选片方法] 同样留两位，剧情加权让命中新片的人数从 3 人增至 15 人，整榜 NDCG 提高 0.00803，区间 $[0.00355,0.01298]$。低分推荐也多了 3 条。

#key[方法不变，只改位置数量] 留一位相比不留，后期 NDCG 提高 0.00402，区间 $[-0.00196,0.01216]$。早期却降低 0.00752，区间 $[-0.01367,-0.00134]$。多留位置能让更多电影入榜，也可能挤掉用户更喜欢的老片。

=== 排除同系列电影后的复测
新片命中增加，会不会只是因为续集容易认？我们回到只排新片的实验，排除与已看片同系列的候选，共去掉 423 个用户与电影的组合，涉及 398 条后续好评中的 22 条。重新排序并计算理想增益，只比较过滤前后都有目标好评的 95 人。 #sql-ref("3.14")

加权相对等权的优势，过滤前为 $0.06022$，区间 $[0.02628,0.09697]$，过滤后仍有 $0.03263$，区间 $[0.00319,0.06373]$。过滤同时改变候选和目标，不能将降幅全部归因于续集。

两个时段的最佳留位数不同。默认在第五位安排一部符合条件的剧情片，让缺少群体评分的电影也有机会入榜。留一位是覆盖与命中的折中，尚无证据表明它对所有时段都最优。

#sources(part-c, ("sql/methods.sql", "pg/03_recommend.sql", "evidence/recommendations.csv"))

== 最终片单与推荐依据
测试用户 $-1$ 喜欢《黑暗骑士》（97）与《盗梦空间》（1037），不喜欢《海底总动员》（1026），看过《泰坦尼克号》（100）但未表态。四部电影全部排除，前三部参与计分。 #sql-ref("3.15")

#labelcap[表 22][用户 $-1$ 的完整榜单。CF 为共评推荐，Plot 为剧情推荐。各列独立舍入。]

#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (auto, 15mm, 1fr, 15mm, 17mm, 17mm, 17mm),
  align: (right,right,left,left,right,right,right),
  stroke: none,
  inset: (x: 3.8pt, y:2.7pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[\#]], [#thead[ID]], [#thead[电影]], [#thead[路线]], [#thead[正分]], [#thead[扣分]], [#thead[得分]]),
  table.hline(stroke: 0.42pt + line-color),
  [1], [310], [The Departed], [CF], [0.49406], [0.02684], [0.46722],
  [2], [1017], [The Dark Knight Rises], [CF], [0.46481], [0.02017], [0.44463],
  [3], [2570], [Fight Club], [CF], [0.46957], [0.03372], [0.43585],
  [4], [1309], [Shutter Island], [CF], [0.43533], [0.01800], [0.41733],
  [#hi[5]], [#hi[7639]], [#hi[Batman & Robin]], [#hi[#accent[Plot]]], [#hi[0.61734]], [#hi[0.09386]], [#hi[0.52347]],
  [6], [42], [Inglourious Basterds], [CF], [0.44077], [0.02394], [0.41683],
  [7], [319], [#text(size: 8.6pt)[The Lord of the Rings: The Return of the King]], [CF], [0.44822], [0.03453], [0.41369],
  [8], [1893], [Batman Begins], [CF], [0.43357], [0.02573], [0.40784],
  [9], [1216], [The Matrix], [CF], [0.43552], [0.03150], [0.40402],
  [10], [1294], [WALL-E], [CF], [0.42169], [0.02499], [0.39669],
  table.hline(stroke: 0.55pt + slate),
)
]
#block(breakable:false,above:7pt,below:5pt)[
  #ranking-figure()
  #figcap(10)[用户 $-1$ 的九部共评推荐。横线长度对应扣分，第五位采用剧情评分，单独排名。]
]

=== 混合推荐的排序规则
第 3.10 节用近年上映的电影模拟冷启动。实际推荐只看有无群体评分，因此 1997 年上映的 #emph[Batman & Robin] 也能进入剧情组。两组得分尺度不同，先各自排名，再把剧情组首位放到第五位。
例如，第七位的《指环王 3》正分高于第四位的《禁闭岛》，但前者多扣约 0.01653 分，超过正分优势 0.01290。两片的次序由此反转，原因与#sec-ref(<penalty-crossing>)相同。

=== 三类冷启动用户的片单
空历史账号 $-2$ 按群体好评数获得推荐。只有差评的 $-3$ 优先避开与差评片关联强的电影。两者均没有带向量的好评片，因此不留剧情位置。用户 $-5$ 只喜欢《哪吒闹海》，剧情组首位为《哪吒之魔童闹海》，相似度 0.62196，出现在第五位。

#conclusion[3][我们最终采用共评与剧情相结合的推荐方法，用 SQL 排除已看片、汇总好评得分与差评扣分，再分组排序、合并片单。615 个账号各获得十部未看过且互不重复的电影。 #sql-ref("3.15") 在 140 人的共评推荐实验中，固定平滑参数后加入差评扣分，平均 NDCG\@10 从 0.12366 升至 0.13415，低分推荐从 15 条增至 16 条。]

#set par(leading:0.57em,spacing:0.84em)
#pagebreak(weak:true)
#sources(part-d, ("pg/10_qa.sql", "evidence/questions.csv", "evidence/questions.sql"))

#show heading.where(level:3):set text(size:12pt,fill:navy,font:serif-font)

= 自然语言查询与 SQL 执行 <task-qa>
本章我们将用四种方法把中文问题转成 SQL。先用 #link(<qa-fixed>)[固定句式] 回答指定题，再训练 #link(<qa-transformer>)[小型 Transformer] 识别不同问法，最后分别研究 #link(<qa-qwen>)[Qwen3 的知识增强] 和 #link(<qa-four>)[Qwen4 的提示词工程]，比较四种方法在同一批新题上的表现。 #link(<try-qa>)[查询示例见第 31 页。]

== 固定句式与 SQL 模板 <qa-fixed>

“中国电影有哪些”和“中国电影有多少部”都要求筛选中国出品的电影，前者列出片名，后者统计数量。因此，我们将问题拆成两部分，即筛选条件和查询操作。

为此，我们在 #raw("pg/10_qa.sql") 中用 PL/pgSQL 定义了函数 #raw("lab.ask(phrase text)")。它用正则表达式匹配固定句式，提取条件、选择操作，再套用模板生成并执行 SQL。成功时返回两列，#raw("query_text") 是生成的 SQL，#raw("answer") 是查询结果。 #sql-ref("4.0")

=== 指定题一　库中最早的中国电影

#key[中文输入] 中国最早的一部电影。 #sql-ref("4.1")#linebreak()
先从出品地表中筛出中国参与出品的电影，再在这些电影中取最早的上映年份。同年并列的电影全部保留。

#key[查询结果]　《难夫难妻》（7365，1913 年）。这里的“最早”仅指本库收录范围。

=== 指定题二　葛优与冯小刚的合作电影

#key[中文输入] 葛优在冯小刚导演的哪些电影里出演过？ #sql-ref("4.2")#linebreak()
按电影编号分别检查葛优是否参演、冯小刚是否执导。两项条件都满足才保留这部电影，同一部电影只列一次。

#key[查询结果] 7158《天下无贼》（2004）、9033《非诚勿扰》（2008）、976《私人订制》（2013）。
三部电影中的葛优对应两个编号，前两部为 #raw("f5037")，第三部为 #raw("f16133")。只查询一个编号会漏掉合作记录。

=== 十二道扩展题
#labelcap[表 23][十二道扩展题及第一版查询结果。完整 SQL 和逐行结果见附录 A。]

#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (auto, 1.13fr, auto, 1fr),
  align: (right,left,right,left),
  stroke: none,
  inset: (x: 3.8pt, y: 4pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[题号 / SQL]], [#thead[中文输入]], [#thead[返回行数]], [#thead[第一版结果或示例]]),
  table.hline(stroke: 0.42pt + line-color),
  [3  #h(3pt)#sql-ref("4.3")], [中国最新的电影有哪些], [5], [2025 年五部并列],
  [4  #h(3pt)#sql-ref("4.4")], [2025年的中国动画电影有哪些], [2], [哪吒之魔童闹海、罗小黑战记2],
  [5  #h(3pt)#sql-ref("4.5")], [2024年至2025年中国电影有多少部], [1], [6],
  [6  #h(3pt)#sql-ref("4.6")], [冯小刚导演的电影有哪些], [9], [甲方乙方、天下无贼、…],
  [7  #h(3pt)#sql-ref("4.7")], [葛优出演的电影有哪些], [#hi[9]], [霸王别姬、活着、…],
  [8  #h(3pt)#sql-ref("4.8")], [按年份统计2024年至2025年中国电影数量], [2], [$2024 ↦ 1, med 2025 ↦ 5$],
  [9  #h(3pt)#sql-ref("4.9")], [按类型统计2025年中国电影数量], [8], [Action 2, Animation 2, …],
  [10  #h(3pt)#sql-ref("4.10")], [2025年中国的喜剧电影有哪些], [1], [唐探1900],
  [11  #h(3pt)#sql-ref("4.11")], [2012年美国科幻电影有多少部], [1], [17],
  [12  #h(3pt)#sql-ref("4.12")], [按国家统计2017年电影数量前5名], [5], [US 80, IN 50, JP 22, KR 21, CN 15],
  [13  #h(3pt)#sql-ref("4.13")], [2010年至2015年冯小刚导演的电影有哪些], [4], [非诚勿扰2、唐山大地震、…],
  [14  #h(3pt)#sql-ref("4.14")], [2000年以前中国剧情电影有多少部], [1], [48],
  table.hline(stroke: 0.55pt + slate),
)
]

第一版 14 题共返回 52 行。逐片核对后发现，同样查询葛优，指定题的三部合作片完整，而去掉导演限制的第 7 题却少了一部。

#sources(part-d, ("nlq/reference.py", "nlq/engine.sql", "evidence/qa4/actors.csv"))

=== 人物别名缺失导致的漏查 <qa-alias>
#lead[把“冯小刚导演的”几个字去掉，第 2 题就变成了第 7 题。查询仍然能运行，可这次返回的片单少了《決戰食神》。]

==== 从演职记录反查葛优的别名
第一版依靠中文别名查找葛优。为检查是否漏掉编号，我从演职记录反查所有名为 Ge You 或 You Ge 的演员，再用 #raw("NOT EXISTS") 排除已有“葛优”别名的记录。 #sql-ref("4.15")

#key[只找到一行] 演员编号 #raw("w9605.3")，姓名 Ge You，电影编号 9605，《決戰食神》（2017）。

回查新增电影的来源，#raw("TMDB 438857") 对应 #emph[Cook Up a Storm]，演员名单包含 Ge You。我保留原表，在视图 #raw("qa4.people") 里补全别名，再用同样的条件查一次。

#labelcap[表 24][逐个加入演员编号，观察两道题各增加了几部电影。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1fr,auto,auto,auto),align:(left,right,right,right),
  stroke:none,inset:(x:4pt,y:4pt),
  table.hline(stroke:0.7pt + slate),
  table.header([#thead[纳入的演员编号]],[#thead[新增电影]],[#thead[第 7 题：葛优出演]],[#thead[第 2 题：两人合作]]),
  table.hline(stroke:0.5pt + slate),
  [#raw("f5037")（You Ge）],[7],[7],[2],
  [再加入 #raw("f16133")（Ge You）],[2],[9],[3],
  [再加入 #raw("w9605.3")（Ge You）],[1],[#hi[10]],[#hi[3]],
  table.hline(stroke:0.55pt + slate),
)
]

==== 第 2 题与第 7 题的差别
冯小刚没有执导《決戰食神》。即使补回葛优的出演记录，第 2 题也会把它过滤掉。第 7 题没有这层限制，只要把演员匹配改用新的别名视图，就能找齐十部。 #sql-ref("4.16")

记葛优在原记录中出演的电影集合为 $G$，冯小刚导演的电影集合为 $F$，新补回的电影为 $m$。因为 $m in.not G$ 且 $m in.not F$，所以

$ (G union {m}) inter F = G inter F, quad |G union {m}|=|G|+1. $

这一处漏片提醒我，验证 SQL 时可以每次只改一个条件，检查哪些结果应该随之改变。

==== 原始演职记录复核
我在 #raw("cases.txt") 里写下每道题的操作和条件，再用 Python 直接读取原始 CSV，按人物编号逐片核对演员和导演，独立筛选、排序。这个过程不调用问答函数，也不读取模型输出。

附录 A 中的第 7 题保留第一版的 9 部片，补上《決戰食神》就是完整片单。英文同名可能对应不同的人，换一批数据仍要核对演员身份。

补全别名后，第 7 题增加一部电影，第 2 题仍返回原来的三部。14 题合计 53 行，均与独立复核结果一致。下面保持查询条件不变，考察同一问题换一种说法后能否得到相同结果。

#sources(part-d, ("nlq/engine.sql", "nlq/check_cli.py", "evidence/qa4/boundaries.csv"))
== 小型 Transformer 与操作识别 <qa-transformer>
=== 操作分类与条件解析
#lead[“冯小刚掌镜、葛优参演的片子能报下名字吗？”这仍是第 2 题。第一版只认固定句式，换个说法就答不出来。]

==== 模型与 SQL 的分工
我们用 PyTorch 从头训练一个字符级 Transformer，判断该列片名、计数还是执行其他操作。PostgreSQL 从原句提取人名、年份等条件，填入对应的 SQL 模板。以刚才的问句为例。

#block(breakable:false,above:7pt,below:5pt)[
  #tr-route()
  #figcap(11)[模型识别操作，数据库提取查询条件。两者共同确定 SQL 模板及其参数。]
]

带位置的 Transformer 独立训练三次，对“列片名”的平均概率为 0.6473，超过第 4.2.3 节选出的门槛 0.55。查词表发现，“掌”和“镜”都被编码成未知字符。模型仍能从其余信息判断要列片名。

谁导演、谁参演由 #raw("qa4.fields") 的人物词表及角色规则确定。数据库再用 #raw("qa4.people") 匹配别名，按电影编号核对演职记录，结果与第 2 题相同。答对这道题不能说明模型学会了“掌镜”的含义。 #sql-ref("4.17")

==== 年份的编码与提取
模型只需识别“有多少部”，因此连续数字统一替换为 0。把第 11 题中的 2012 改成 2013，模型两次都以 0.9951 的概率选择计数。SQL 从原句读出不同年份，查到的美国科幻片分别为 17 部和 18 部。 #sql-ref("4.18")

年份前后多一个字也会改变结果。“2000 年以前”和“2000 年及以前”相差几部中国剧情片？固定国家和类型，只改年份条件，得到下表。 #sql-ref("4.18")

#labelcap[表 25][以 2000 年为界的中国剧情片数量。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns:(1fr,1fr,1fr,1fr,1fr,1fr),align:center,stroke:none,inset:(x:2pt,y:4pt),
  table.hline(stroke:0.7pt + slate),
  table.header([#thead[以前]],[#thead[及以前]],[#thead[当年]],[#thead[以后]],[#thead[及以后]],[#thead[全部]]),
  table.hline(stroke:0.5pt + slate),
  [$y ≤ 1999$],[$y ≤ 2000$],[$y = 2000$],[$y ≥ 2001$],[$y ≥ 2000$],[不限],
  [48],[52],[#hi[4]],[94],[98],[146],
  table.hline(stroke:0.55pt + slate),
)
]

加一个“及”字，两边都多出 2000 年的 4 部。把“以前、当年、以后”相加，$48+4+94=146$，与不限制年份的结果一致。

==== 分组计数与去重
第 3 题查到 2025 年有 5 部中国电影，第 9 题却分出 8 个类型，合计 12 次。一部电影能同时属于动作和冒险两组。分组后按电影编号去重，保证每部电影在同一组只算一次。 #sql-ref("4.9")

年份和条数转成整数，文本按 SQL 字面量引用。年份区间颠倒、条件冲突时，程序可以拒答。

在“掌镜”这个例子中，数据库识别人名与角色，模型判断应当列出片名。下文考察它如何从训练问句中学会区分操作。

#sources(part-d, ("nlq/model.py", "nlq/weights/model.json", "evidence/qa4/model-train.txt"))
=== 字符级分类器的训练
“中国电影有哪些”要一份片单，“中国电影有多少部”只要一个数。模型在训练时看不到电影答案，只学习区分八类操作。除了列片名和计数，还可以找最早、找最新，按年份、类型或国家分组，或者拒答。

==== 训练问句与操作标签
每类操作写 12 种句式，每种随机填入 36 组条件。例如，把“爱情”填入“某类电影有多少部”，得到“爱情电影有多少部”，标签为“计数”。共生成 $8 times 12 times 36=3456$ 条，删去规范化后与评测题重合的一条，剩下 3,455 条。

#labelcap[表 26][三种模型使用同一份训练数据、词表和分类层结构。位置编码由公式计算，不增加训练参数。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns:(auto,1fr,auto),align:(left,left,right),stroke:none,inset:(x:4pt,y:4pt),
  table.hline(stroke:0.7pt + slate),
  table.header([#thead[模型]],[#thead[如何表示整句]],[#thead[参数量]]),
  table.hline(stroke:0.5pt + slate),
  [字符均值],[对句首标记和有效字符的向量取均值。],[7,640],
  [无位置 Transformer],[两层自注意力，取句首标记的输出。],[45,560],
  [带位置 Transformer],[在输入端加上正弦和余弦位置编码，其余相同。],[45,560],
  table.hline(stroke:0.55pt + slate),
)
]

==== 字符表示与位置编码
“按年份，不按类型”和“按类型，不按年份”用字相同，取平均就分不出区别。为了单独检验字序的作用，我训练了两个结构相同的 Transformer，只给其中一个加位置编码。

去掉空格和常用标点后统一数字。词表包含 146 个普通字符，另设句首、未知和填充标记。每句最多 48 个位置，每个位置用 48 维向量表示。第 $t$ 个位置加上 $P_t$，每两维用一对正弦和余弦，$j=0,…,23$。

$ omega_j = 10000^(-j slash 24), quad P_(t,2j) = sin(t omega_j), quad
  P_(t,2j+1) = cos(t omega_j). $

#block(breakable:false,above:7pt,below:5pt)[
  #tr-model()
  #figcap(12)[字符级 Transformer 的训练过程。句首标记与八个汉字占九个位置，余下 39 个填充位置不参与加权。]
]

每个注意力头都读取完整的 48 维输入，分别得到 12 维的查询（Q）、键（K）和值（V）。第二层接收第一层的输出，分类器只取第二层的句首向量。

表 26 中多出的参数来自两层 Transformer。每层四个投影有 $4 times (48^2+48)=9408$ 个参数，前馈层 9,360 个，两次层归一化共 192 个。总数为 $7640+2 times (9408+9360+192)=45560$。

#sources(part-d, ("nlq/model.py", "nlq/attention.py", "evidence/qa4/attention.json"))
==== 上下文与注意力权重
把“中国电影有哪些”改成“中国电影有多少部”，前五个字完全相同。句首标记怎样接收后面几个字的信息？每层先对输入 $X$ 逐行归一化，再映射成查询 $q$、键 $k$ 和值 $v$。每个头内，位置 $i$ 先给各位置 $j$ 打分，再按权重汇总信息。

$ s_(i j) = frac(q_i^"T" k_j, sqrt(12)), quad
  a_(i j) = frac(exp(s_(i j)), sum_(r in cal(I)) exp(s_(i r))),
  quad h_i = sum_(j in cal(I)) a_(i j) v_j. $

$cal(I)$ 是所有非填充位置。若点积中的 12 项近似独立且方差均为 1，除以 $sqrt(12)$ 可将总分的方差从约 12 降至约 1。四个头的输出拼接、投影后与原输入相加，再经过带残差的前馈层，维数为 $48 → 96 → 48$，中间用 GELU。

#block(breakable:false,above:7pt,below:5pt)[
  #tr-heat()
  #figcap(13)[第二层四个注意力头中，句首标记对各位置的权重。随机种子为 17，颜色越深表示权重越高。]
]

第一句中，头 1 分给“些”的权重为 97.0%。换成第二句，头 1 分给“部”的权重为 78.9%，头 4 则在“多”和“少”上合计分配了 59.2%。这些权重只描述单个头如何汇总信息，不能说明哪个字决定了答案。

==== 分类概率与参数更新
句子向量经过层归一化和线性层，得到八个分数 $z$。Softmax 把分数转成概率。对一批 $B$ 条问句，第 $i$ 句的正确类别为 $y_i$，模型给它的概率越小，交叉熵损失就越大。

$ p_(i c) = frac(exp(z_(i c)),sum_(j=1)^8 exp(z_(i j))),
  quad cal(L) = -frac(1,B) sum_(i=1)^B ln(p_(i y_i)). $

每批计算交叉熵后，反向传播求梯度，AdamW 更新参数。每轮 27 批，12 轮共更新 324 次。为减小初始化与样本顺序的影响，每种结构用种子 17、41、73 各训练一次，预测时对同一结构的三组概率取平均。

#block(breakable:false,above:7pt,below:5pt)[
  #tr-bars()
  #figcap(14)[同一结构三次训练的平均预测概率。虚线表示验证集选出的作答门槛 0.55。]
]

图 13 中约 97% 的权重表示一个注意力头对“些”字的关注程度。图 14 中约 97% 的概率来自三次训练对“列片名”的平均预测。问句改为“多少部”后，“计数”以 81.73% 排在首位。

#sources(part-d, ("nlq/run.psql", "evidence/qa4/grid.csv", "evidence/qa4/choices.csv"))
=== 作答门槛
将“最早”判为“最新”会返回错误片名，拒答则可能漏掉本可回答的问题。我们给两种错误设置不同代价，用验证集确定作答门槛。

==== 问句分组与数据划分
验证题用来定模型和门槛，选好以后再看测试题。

#labelcap[表 27][基础题、验证题与测试题的分配。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns:(auto,auto,auto,1fr),align:(left,right,right,left),stroke:none,inset:(x:4pt,y:3.6pt),
  table.hline(stroke:0.7pt + slate),
  table.header([#thead[用途]],[#thead[可答]],[#thead[应拒答]],[#thead[如何使用]]),
  table.hline(stroke:0.5pt + slate),
  [基础题],[14],[0],[检查两道指定题和十二道扩展题是否仍能答对。],
  [验证集],[35],[7],[七种操作各 5 题，用来选模型和阈值。],
  [测试集],[56],[14],[七种操作各 8 题，锁定配置后比较。],
  table.hline(stroke:0.55pt + slate),
)
]
#note[训练用 AdamW，12 轮，每批 128 条，学习率 0.003，权重衰减 0.01。随机将 5% 的普通字符替换为未知标记，梯度范数上限为 1。]
==== 错答与漏答的代价
模型选择拒答、条件解析失败或最高概率低于 $tau$ 时，系统拒答。其余题逐行核对返回值、顺序和并列项。答错或回答了本该拒答的问题计入 $W$，能答却拒答计入 $M$。

漏答后用户可以换个问法，错答却可能误导用户。我们暂按一次错答相当于四次漏答计，即 $c=0.25$，再改变这一假设，检查选出的门槛是否稳定。 #sql-ref("4.19")

$ J_c(tau) = W(tau) + c M(tau), quad tau in {0,0.05,0.10,…,1}. $

#block(breakable:false,above:7pt,below:5pt)[
  #threshold-chart()
  #figcap(15)[42 道验证题的总代价。横轴为门槛 $tau$。另测的 $tau=1$ 使两组全部拒答，代价均为 8.75。]
]

带位置模型在 0.50 时错 1 题、漏 3 题，代价为 $1+3 times 0.25=1.75$。调到 0.55 后错 0 题、漏 5 题，代价降至 1.25。再调到 0.60 又多漏一题。总代价相同时先选错答少的，再选门槛低的。

==== 作答门槛的确定
若已知问题可答，且 $p$ 表示整条查询正确的概率，作答的预期代价为 $1-p$，由 $1-p<=0.25$ 得 $p>=0.75$。实际模型只给操作打分。直接套用 0.75 会漏掉 9 题，代价升至 2.25。

把漏答代价 $c$ 从 0.25 降到 0.10，验证集仍选带位置模型和 0.55。若提高到 0.50 或 1.00，就会改选无位置模型，门槛降为 0。

据此将带位置模型的作答门槛固定为 0.55。“掌镜”一问的最高概率为 0.6473，系统返回片名。后续 70 道测试题不参与门槛选择。

#sources(part-d, ("evidence/qa4/metrics.csv", "evidence/qa4/intent.csv", "evidence/qa4/paired.csv"))
=== 小型 Transformer vs 关键词规则
第一版遇到“哪个国家动画片最多，列前 3 名”会报解析错误，评测时统一记为拒答。直接与新版比较，补全别名、改进条件解析的功劳也会算给模型。因此另设一套关键词规则，与三种小模型共用条件解析和 SQL 模板。“关键词优先”仅在规则无法判断时调用带位置模型。

#labelcap[表 28][56 题可答，14 题应拒答。“答对”只计正确返回的答案，“总正确”再加正确拒答。各方案沿用验证时选好的门槛。 #sql-ref("4.20")]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1fr,18mm,16mm,16mm,16mm,16mm,19mm,19mm),align:(left,right,right,right,right,right,right,right),
  stroke:none,inset:(x:4pt,y:4pt),
  table.hline(stroke:0.7pt + slate),
  table.header([#thead[方法]],[#thead[阈值]],[#thead[作答]],[#thead[答对]],[#thead[错答]],[#thead[漏答]],[#thead[总正确]],[#thead[总代价]]),
  table.hline(stroke:0.5pt + slate),
  [第一版规则],[—],[0],[0],[0],[56],[14],[14.00],
  [关键词],[—],[48],[40],[8],[9],[53],[10.25],
  [字符均值],[0.85],[44],[40],[4],[13],[53],[7.25],
  [无位置],[0],[57],[#hi[50]],[7],[0],[#hi[63]],[7.00],
  [#hi[带位置]],[0.55],[53],[47],[6],[4],[60],[7.00],
  [关键词优先],[0],[56],[47],[9],[1],[60],[9.25],
  table.hline(stroke:0.55pt + slate),
)
]

==== 作答准确率与总正确率
带位置模型回答了 53 题，答对 47 题，作答准确率为 $47/53 approx 88.68%$。另有 13 题正确拒答，总正确率为 $60/70 approx 85.71%$。关掉门槛，它会回答 57 题，仍只答对 47 题。门槛把四次错答变成四次漏答，总代价从 10 降到 7。

无位置模型多答对三题，也多答错一题。一次错答和四次漏答的代价恰好相同，所以两个模型的测试代价都是 7。演示时保留验证集选出的带位置模型。

==== 各类查询的表现
按国家分组的 8 题中，关键词答对 4 题，带位置模型全对。例如“哪个国家动画片最多，列前 3 名”没有触发分组关键词，规则拒答。模型按出品国分组，查出美国 192 部、日本 69 部、中国 11 部。

#labelcap[表 29][各类可答题的正确数，每类 8 题。最后三列为分组统计。]
#{
  let rows = csv("evidence/qa4/intent.csv").slice(1)
  let hits(m) = rows.filter(r => r.first()==m and r.at(1)!="reject").map(r => int(r.at(3)))
  let a = hits("cue")
  let b = hits("pos")
  table(columns:(1.35fr,1fr,1fr,1fr,1fr,1fr,1fr,1fr),align:center,stroke:none,inset:4pt,
    table.hline(stroke:0.7pt + slate),
    [#thead[方法]],[片名],[计数],[最早],[最新],[年份],[类型],[国家],
    table.hline(stroke:0.5pt + slate),
    [关键词],..a.map(n => [#n]),
    [带位置],..range(7).map(i => {
      let d = b.at(i) - a.at(i)
      table.cell(fill:if d > 0 {tint} else if d < 0 {neutral} else {none}, [#(b.at(i))])
    }),
    table.hline(stroke:0.55pt + slate))
}

列片名少答对 1 题，三类分组合计多答对 7 题，找最新多答对 1 题。逐题比较，47 题双方都对，4 题都错。其余 19 题中，模型单独答对 13 题，规则单独答对 6 题。假设每道分歧题双方胜算各半，出现至少七题差距的概率可以用双侧二项检验计算

$ p = 2 sum_(j=0)^6 binom(19,j) (1/2)^19 approx 0.167. $

这些问句共享部分句式，独立性有限。这批题多答对七道，还不足以断定换一批问法也会如此。

#note[关掉门槛，按种子 17、41、73 的顺序，字符均值模型答对 50、48、48 道可答题，无位置模型为 49、47、49，带位置模型为 46、49、43。单次训练的名次并不稳定。]

带位置模型比关键词规则多答对七题，增益主要来自分组统计。无位置模型又多答对三题。为检验两者能否识别语序，下面只交换句中的两个分组维度。

#sources(part-d, ("nlq/order.py", "nlq/order.psql", "evidence/qa4/order.csv"))
=== 词序与否定的配对实验 <qa-order>
#lead[下面两句话用的字完全相同。要分清它们，关键在于读懂“不按”后面跟着哪个词。]

#key[甲]#h(1em) 葛优出演的电影不按年份，请按类型统计数量。#linebreak()
#key[乙]#h(1em) 葛优出演的电影不按类型，请按年份统计数量。

甲按类型分组，返回 8 行。乙按年份分组，返回 9 行。每对问句只交换两个维度，肯定和否定的位置不变。四组人物条件、三种维度组合、两种语序共 $4 times 3 times 2=24$ 对。肯定在前和否定在前各 12 对，上例属于后者。

==== 无位置编码时的排列不变性
交换“年份”和“类型”，无位置模型只会把相应的字符向量换行。用矩阵 $R$ 表示这次换行，句首和填充位置不动。查询、键和值也按相同顺序换行。设 $A$ 为注意力权重矩阵，$V$ 为值矩阵，则

$ A' = R A R^"T", quad A' (R V) = R A V. $

等式右端的 $R$ 只改变输出的行序。前馈层、残差和层归一化都保留这一性质。最终用来分类的句首行没动，两句就会得到相同的概率。无位置模型继续训练前，同一对问句的概率分量最大差约为 $1.2 times 10^(-7)$。于是模型给出同一种分组方式，至少错一句。

==== 用 288 条配对问句继续训练
从同一份权重继续训练。对照组每步用 128 条原样本，另一组把其中 64 条换成从 288 条配对训练句中抽出的例子。两组学习率均为 0.0006，再训练 80 步。训练句限定电影类型，测试句限定人物。这里关闭概率门槛，直接核对查询结果。

#labelcap[表 30][前两列各有 24 句。最后一列有 24 对，只有同一对的两句都查对才得分。 #sql-ref("4.21")]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1fr,26mm,26mm,26mm),align:(left,right,right,right),stroke:none,inset:(x:4pt,y:3.6pt),
  table.hline(stroke:0.7pt + slate),
  table.header([#thead[方法]],[#thead[肯定在前]],[#thead[否定在前]],[#thead[整对正确]]),
  table.hline(stroke:0.5pt + slate),
  [无位置，原模型或两种继续训练],[12],[12],[0],
  [带位置，原模型或继续训练原样本],[12],[12],[0],
  [带位置，加入配对问句],[21],[#text(fill:comparison)[0]],[9],
  [专门解析“不按”的规则],[24],[24],[#hi[24]],
  table.hline(stroke:0.55pt + slate),
)
]

==== 单句与配对评测
带位置模型补学后，48 句中有 45 句选择了先出现的维度。肯定在前时，24 句答对 21 句。否定在前时，24 句全错。合起来，9 对两句都对，3 对只对一句，12 对全错。整对正确从 0 升至 9，单句正确却从 24 降至 21。

针对这类句子，我们补了一条规则。找出两处“按”后面的维度。若维度不同，且恰好一处是“不按”，就按另一处统计。这条规则未参与表 28 的测试，也不能据此推断它能处理所有否定句。

补充训练后，带位置模型在 48 句中有 45 句选择第一个维度，仅完整答对 9 对。针对该句式编写的规则答对全部 24 对。这一差异说明模型仍依赖位置线索。

#sources(part-d, ("nlq/ask.py", "nlq/README.md", "evidence/qa4/answers.csv"))
=== 高置信度错答分析
带位置模型实际作答 53 题，其中 30 题的最高操作概率不低于 0.95。下列三题均在此范围内，提高门槛至 0.95 仍会答错。

#labelcap[表 31][置信度指模型选中某项操作的概率，保留三位小数。第 63 题连返回行数都与正确答案相同。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns:(1fr,19mm,46mm,43mm),align:(left,right,left,left),
  stroke:none,inset:(x:3.5pt,y:4.5pt),
  table.hline(stroke:0.7pt + slate),
  table.header([#thead[问题]],[#thead[置信度]],[#thead[系统实际返回]],[#thead[应当返回]]),
  table.hline(stroke:0.5pt + slate),
  [63　2012 年，出品地法国，类型爱情，片名呢],[0.999],[按类型统计的三行，第一行是 Comedy 2。],[三部作品的片名，第一部为 #emph[Amour]。],
  [79　意大利剧情片中年头最久的是哪部],[0.993],[取了最大年份，得到 2017 年的 #emph[Call Me by Your Name]。],[取最小年份，得到 1917 年的 #emph[Amleto]。],
  [122　巴西 2020 年的电影一共多少部],[0.980],[只按年份统计，得到 0 部。],[当前国家词表没有“巴西”，应拒答。],
  table.hline(stroke:0.55pt + slate),
)
]

==== 操作误判与条件遗漏
第 63 题说“类型爱情”，模型把筛选爱情片听成了按类型分组。第 79 题把最早听成了最新。第 122 题却选对了计数，丢的是“巴西”这个条件。0.980 只说明模型很确定用户要计数。

==== 查无结果与拒答
第 122 题实际统计了 2020 年的全部电影。即使数据库恰好没有当年的巴西电影，这条查询也从未检查出品国。 #sql-ref("4.22")

再看第 64 题，“2025 年中国恐怖片，能列出名字吗？”三个条件都进入了 SQL，结果为空数组 #raw("[]")，与参考答案相同。前一题缺少条件，应当拒答。这一题条件齐全，空片单就是正确答案。 #sql-ref("4.23")

默认模型在 56 道可答题上返回的 47 份正确答案，操作和条件也与标注一致。要发现第 122 题这样的错误，还得专门保留系统本应拒答的问题。

==== 本地复核
在 #raw("support") 目录下用 PowerShell 运行。第一行试改写的指定题，第二行试否定规则，第三行用留存的模型分数重跑主实验。

#codeblock(```
python -B nlq/ask.py "冯小刚掌镜、葛优参演的片子能报下名字吗"
python -B nlq/ask.py --mode scope "葛优出演的电影不按年份，请按类型统计数量"
.\pg\open.cmd -Files nlq/run.psql
```)

#note[训练题和测试题都由我们编写，部分词汇和句式相同。表 28 的正确率只能说明这批题上的表现，无法直接推断用户自由提问时的效果。]

第 63、79 题选错操作，第 122 题遗漏“巴西”。提高置信度门槛无法消除这两类错误。下文固定条件解析与 SQL 模板，单独检验预训练表示与相似问句对操作选择的影响。

#set par(leading:0.53em,spacing:0.72em)
#sources(part-d, ("nlq/qwen.py", "nlq/probe.py", "nlq/qwen-run.json", "nlq/probe-train.json"))
== Qwen3-0.6B 的知识增强 <qa-qwen>
=== 提示词与冻结特征分类
#lead[遇到新的问法，能否先查一查过去类似的问题用了什么操作？我们先测量 Qwen3 单独作答的效果，再把训练问句建成知识库，比较加入检索前后的结果。]

本机加载 #link("https://huggingface.co/Qwen/Qwen3-0.6B/tree/c1899de289a04d12100db370d81485cdf75e47ca")[Qwen3-0.6B]，共 596,049,920 个参数。这组实验在看过小模型结果后追加，沿用同一批题。

==== 八个选项的顺序效应
把七种查询操作和拒答标成 A 到 H。关闭思考模式，让模型读原始问句，只选一个字母。每个字母都对应一个词元。读取首个输出位置上这八个字母的分数，用 Softmax 算出各自的概率。SQL 仍由 PostgreSQL 按模板生成。

先只给操作说明，再给每类加一个例子。如果模型偏爱某个字母，换一下选项顺序就可能改变答案。第三次实验让每种操作轮流对应八个字母，示例中的字母也跟着换。第 $r$ 轮中，操作 $c$ 对应字母 $pi_r(c)$，该字母的概率为 $p_r(pi_r(c))$。把同一操作的八次概率取平均，得到

$ overline(p)(c) = frac(1,8) sum_(r=0)^7 p_r (pi_r (c)). $

先看未设门槛的首选操作。只给说明时，70 道测试题全部选了 A（列片名）。加入八个示例后，65 题改选 H（拒答）。轮换选项时，21 题的首选操作随顺序改变。八轮概率取平均后，70 题全部选了拒答。 #sql-ref("4.24")

==== 问句表示与线性分类层
直接让模型选字母时，预测高度集中在一个选项上。它的隐藏状态能否区分问句所需的操作？我们固定 Qwen3 的全部权重，用它提取向量，再单独训练一个线性分类器。
输入与小模型相同的规范化问句，在末尾换行追加“操作”。第一种方法取问句各词元的最后一层输出做平均，不计后缀和填充。第二种方法取“操作”末尾那个词元的输出，它能读到前面整句。记向量为 $h$，训练集向量均值为 $mu$，维数 $d=1024$。

#block(breakable:false,above:7pt,below:5pt)[
  #qw-pool()
  #figcap(16)[“中国电影有多少部”的实际分词与两种问句表示。两组共用冻结的 Qwen3，分别训练分类层。]
]

$ u = sqrt(d) frac(h-mu, norm(h-mu)_2), quad z = W u + b. $

减去均值后把向量长度统一为 $sqrt(d)$，让每个向量的分量平方均值为 1。矩阵 $W$ 和偏置 $b$ 合计只需训练 $8 times 1024+8=8200$ 个参数。两种表示都用原来的 3,455 题、三个随机种子和 12 轮训练，保留原字，不做随机替换。

#note[在 RTX 5080 Laptop GPU 上以 BF16 提取训练向量用了 23.86 秒，训练两组分类层共 1.18 秒。预热后每批 16 题，提取 126 题的两种表示共 0.325 秒，PyTorch 峰值显存约 1,175 MiB。计时不含模型加载、分类打分和数据库启动。]

即使给出八个示例，Qwen3 仍在 65 题中选择拒答。改用冻结的问句表示后，只需训练 8,200 个分类层参数。评测时分别核对所选操作和最终查询结果。

#sources(part-d, ("nlq/qwen.psql", "evidence/qa4/qwen-metrics.csv", "evidence/qa4/qwen-bounds.csv"))
=== 选对操作与答对问题
用 42 道验证题为五种 Qwen3 方法分别选择门槛。漏答代价取 0.25 时，词元均值方案错 2 题、漏 1 题，总代价 $2+0.25=2.25$，在五种方法中最低。下面用 70 道测试题比较它与默认小模型。

#labelcap[表 32][“无门槛”列只计关闭概率门槛后答对的可答题。其余列采用选好的门槛。“总正确”包含正确拒答。 #sql-ref("4.24")]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1fr,20mm,17mm,16mm,16mm,16mm,19mm,16mm),align:(left,right,right,right,right,right,right,right),
  stroke:none,inset:(x:3.4pt,y:4pt),
  table.hline(stroke:0.7pt + slate),
  table.header([#thead[方法]],[#thead[无门槛]],[#thead[阈值]],[#thead[答对]],[#thead[错答]],[#thead[漏答]],[#thead[总正确]],[#thead[代价]]),
  table.hline(stroke:0.5pt + slate),
  [只给操作说明],[9],[1.00],[0],[0],[56],[14],[14.00],
  [再给八个示例],[2],[0.50],[1],[0],[55],[15],[13.75],
  [八次轮换平均],[0],[0],[0],[0],[56],[14],[14.00],
  [末词元＋分类层],[46],[0],[46],[9],[2],[59],[9.50],
  [#hi[词元均值＋分类层]],[46],[0.50],[46],[11],[0],[59],[11.00],
  table.hline(stroke:0.35pt + line-color),
  [原带位置小模型],[47],[0.55],[47],[6],[4],[60],[7.00],
  table.hline(stroke:0.55pt + slate),
)
]

==== 两种模型的错答与漏答
对比默认小模型和 Qwen3 均值方案，52 题双方都对，3 题双方都没答对。其余 15 题中，8 题只有小模型答对，7 题只有 Qwen3 答对。例如“2025 年国产片加起来有几部”，小模型拒答，Qwen3 查到 5 部。可回到第 2 题，Qwen3 拒答，改成“冯小刚掌镜、葛优参演”才答对。

==== 年份边界检验
再看第 63 题，“2012 年，出品地法国，类型爱情，片名呢？”小模型误按类型统计。Qwen3 选了“最早”，却恰好列全了三部。我们保留两条 SQL 的操作，只把年份上界改成 2013，观察两条查询是否还会返回同一份片单。

#labelcap[表 33][扩大年份范围对第 63 题结果的影响。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1fr,25mm,25mm,25mm),align:(left,right,right,right),stroke:none,inset:(x:4pt,y:4pt),
  table.hline(stroke:0.7pt + slate),
  table.header([#thead[年份条件]],[#thead[列出片名]],[#thead[取最早年份]],[#thead[漏掉的电影]]),
  table.hline(stroke:0.5pt + slate),
  [$2012 ≤ y ≤ 2012$],[3],[3],[0],
  [$2012 ≤ y ≤ 2013$],[7],[3],[#text(fill:comparison)[4]],
  table.hline(stroke:0.55pt + slate),
)
]

三部电影全在 2012 年上映，取最早年份当然一部也筛不掉。范围放宽后，新增的四部都在 2013 年，便全被“最早”排除了。Qwen3 的 46 份正确结果里，只有 45 份连操作和条件也选对了。 #sql-ref("4.24")

==== 同一问句的跨模型对照
#codeblock(```
python -B nlq/ask.py "2025年国产片加起来有几部"
python -B nlq/ask.py --mode qwen "2025年国产片加起来有几部"
.\pg\open.cmd -Files nlq/qwen.psql
```)

带位置小模型错答 6 题、漏答 4 题，总代价为 7。Qwen3 均值方案没有漏答，却错答 11 题。下文引入已标注的相似问句，检验近邻投票能否减少操作误判。
#sources(part-d, ("nlq/knowledge_vectors.py", "nlq/knowledge_search.sql", "nlq/knowledge_rank.sql"))
=== 相似问句如何参与决策
#lead[“数一下日本 2017 年的动画电影”和“请列出日本动画电影”查的是相似的电影，要求的操作却不同。怎样让检索更关注“数一下”？]

==== 整句检索 vs 问法检索
将 3,455 条训练问句和操作标签存成例句库。建库前已排除与 126 道评测题规范化后重复的记录。检索只提供操作示例，片名和统计结果仍由 FilmDB 实时查询。

#key[整句检索] 沿用词元均值方案，去掉标点并把连续数字替换为 0。冻结 Qwen3，将每句编码成 1,024 维向量，减去库内向量的均值。用 pgvector 按余弦距离取最接近的五句，同距时取编号较小者。 #sql-ref("4.25")

#key[按问法检索] 整句检索有时会选中题材相近、操作不同的例句。于是我们只在检索时去掉词表内的国家、类型、人名和年份条件，合并重复问法，得到 480 条记录。对新问句做相同处理，用这 480 条向量的均值居中。分类器仍读完整的规范化问句，数据库仍从原句提取条件。

==== 五个近邻如何投票
记分类器给操作 $c$ 的概率为 $p_c$，五个近邻中有 $n_c$ 个采用该操作。用 $w$ 控制例句的权重，按下式打分。 #sql-ref("4.26")

$ s_c(w) = (1-w)p_c + w frac(n_c,5), quad w in {0,0.25,0.50,0.75,1}. $

#block(breakable:false,above:7pt,below:5pt)[
  #qw-search()
  #figcap(17)[第 94 题的五个近邻按余弦距离升序排列。两组均取 $w=0.25$，“按年份”的原始概率为 0.4717。]
]

取最高分对应的操作，同分时优先选 $p_c$ 较大者。若最高分低于门槛 $tau$，系统拒答。$w=0$ 时两种检索方式等价，合计九种配置。每种配置沿用 21 个门槛，在 42 道验证题上最小化 $W+0.25M$，其中 $W$ 为错答数，$M$ 为漏答数。

#labelcap[表 34][先按验证代价选配置。右侧列出 70 道测试题的结果，总正确含正确拒答。 #sql-ref("4.27")]
#block(breakable:false,above:3pt,below:5pt)[
#table(
 columns: (1fr,17mm,17mm,24mm,17mm,17mm,17mm,20mm),align:(left,right,right,right,right,right,right,right),
 stroke:none,inset:(x:4pt,y:2.6pt),
 table.hline(stroke:0.7pt + slate),
 table.header([#thead[知识库]],[#thead[$w$]],[#thead[$tau$]],[#thead[验证代价]],[#thead[答对]],[#thead[错答]],[#thead[漏答]],[#thead[总正确]]),
 table.hline(stroke:0.5pt + slate),
 [不检索],[0.00],[0.55],[2.50],[45],[10],[2],[58],
 table.hline(stroke:0.35pt + line-color),
 [整句],[0.25],[0.50],[2.75],[44],[10],[3],[57],
 [整句],[0.50],[0.45],[2.75],[39],[10],[8],[52],
 [整句],[0.75],[0.55],[3.50],[17],[10],[30],[30],
 [整句],[1.00],[0.65],[5.25],[13],[6],[37],[27],
 table.hline(stroke:0.35pt + line-color),
 [#hi[按问法]],[#hi[0.25]],[#hi[0.00]],[#hi[2.00]],[46],[11],[0],[59],
 [按问法],[0.50],[0.50],[3.00],[41],[10],[6],[54],
 [按问法],[0.75],[0.50],[3.50],[39],[7],[10],[53],
 [按问法],[1.00],[0.65],[5.75],[21],[4],[31],[35],
 table.hline(stroke:0.55pt + slate),
)
]
#note[表 32 按批次编码，表 34 统一逐题编码。BF16 下，126 题中有两题的首选操作随批次改变，包括第 94 题。因此检索增益只与本表的“不检索”行比较。按问法检索在查看整句检索错例后追加，属于探索性实验。]
验证集选出按问法检索、近邻占四分之一的方案。相对不检索的基线，验证集少漏答两题，测试集总正确数由 58 增至 59。由于门槛也发生变化，需要固定门槛再比较。

#sources(part-d, ("nlq/knowledge.psql", "evidence/qa4/kb-results.csv", "evidence/qa4/kb-control.csv"))
=== 区分检索与门槛的影响
第 94 题问“德国动作电影从 2015 到 2017 年每年几部”。按批次编码时选“按年份”，改为逐题编码后偏向“最早”。下文统一逐题编码，只改变检索方式和作答门槛。

#labelcap[表 35][比较同一条问句的近邻。各列出距离最近的三句，0 代表被替换的数字。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
 columns:(auto,1fr,1fr),align:(right,left,left),stroke:none,inset:(x:4pt,y:4pt),
 table.hline(stroke:0.7pt + slate),
 table.header([#thead[名次]],[#thead[整句检索]],[#thead[按问法检索]]),
 table.hline(stroke:0.5pt + slate),
 [1],[第一部0年以后美国动作影片是什么],[电影每个年份有几部],
 [2],[请问0年以后日本喜剧电影合计多少部],[电影每年各有多少部],
 [3],[最近的0年到0年法国动作影片是什么],[每年的电影分别多少部],
 table.hline(stroke:0.55pt + slate),
)
]

==== 近邻投票如何修正误判
原先“按年份”的概率为 0.4717，“最早”为 0.4944。把五票全部计入“按年份”，两项得分分别变为

$ s_"年份" (0.25) approx 0.75 times 0.4717 + 0.25 approx 0.6038,
  quad s_"最早" (0.25) approx 0.75 times 0.4944 = 0.3708. $

新得分超过 0.55。不过库中没有符合条件的电影，“最早”和“按年份”都返回空集。关闭门槛后，两种操作都会被判为答对。

#labelcap[表 36][操作看 56 道可答题拒答前的首选。总正确含正确拒答。代价为错答数加漏答数的四分之一。 #sql-ref("4.27")]
#block(breakable:false,above:3pt,below:5pt)[
#table(
 columns: (1fr,17mm,20mm,17mm,17mm,17mm,20mm,17mm),align:(left,right,right,right,right,right,right,right),stroke:none,inset:(x:4pt,y:2.6pt),
 table.hline(stroke:0.7pt + slate),
 table.header([#thead[检索方式]],[#thead[门槛]],[#thead[操作正确]],[#thead[答对]],[#thead[错答]],[#thead[漏答]],[#thead[总正确]],[#thead[代价]]),
 table.hline(stroke:0.5pt + slate),
 ..csv("evidence/qa4/kb-control.csv",row-type:dictionary).enumerate().map(pair=>{
   let (i,r)=pair
   let name=if r.method=="kb0" {"不检索"} else {"按问法"}
   (if i==2 {(table.hline(stroke:0.35pt+line-color),)} else {()}) + (name,r.tau,r.intent_hits,r.ok,r.wrong,r.miss,r.correct,if i==3 {hi(r.loss)} else {r.loss})
 }).flatten(),
 table.hline(stroke:0.55pt + slate),
)
]

固定门槛 0.55，检索让第 94 题从拒答变为答对，第 70 题却从答对变为拒答。第 71、96 题由错答变为漏答，总代价从 10.50 降至 9.00。这是事后对照，不据此重新选参。

==== 近邻误导的临界权重
第 70 题问日本 2017 年有几部动画电影。取 $w=0.25$，整句检索时“列片名”得 0.5094，高于“计数”的 0.4631。按问法检索时，“列片名”少一票，降至 0.4594。“计数”胜出，但未过 0.55。关闭门槛后查到 8 部。

计数原本领先 $Delta=0.55075-0.41248$，整句检索中列片名以四票对一票占优。平分时有

$ (1-w) Delta = w dot frac(3,5), quad w_* = frac(Delta, Delta + 0.6) approx 0.1873. $

按问法检索时票差降到两票，临界值升至 $frac(Delta, Delta + 0.4) approx 0.2569$。选定的 $0.25$ 恰在两者之间。

#block(breakable:false,above:7pt,below:5pt)[
  #qw-switch()
  #figcap(18)[第 70 题的首选操作。分界处两项得分相等，深色竖线为验证集选定的权重。]
]

#note[在 #raw("support") 运行。第一行复核保存的近邻，第二行需本机 Qwen3 权重和问法库。]
#codeblock(```
.\pg\open.cmd -Files nlq/knowledge.psql
python -B nlq/ask.py --mode qkb "德国动作电影从2015到2017年每年几部"
```)

固定门槛后，两组的总正确数相同。关闭门槛且不做检索也能多答对一题，因而无法将这一增益归于近邻投票。下一节改用 Qwen4，直接在提示词中给出示例。

#sources(part-d, ("nlq/qwen4.py", "nlq/qwen4.psql", "evidence/qa4/qwen4-results.csv"))
== Qwen4-35B-A3B 的提示词工程 <qa-four>
=== 零示例 vs 八示例
#lead[Qwen3 将分类概率与近邻票数结合。对现成的 Qwen4，我们把例句直接写入提示词，检验同一组示例对不同问法的影响。]

本机用 Basalt 加载 Qwen4-35B-A3B 的 NVFP4 版本，保持权重不变。每题单独请求，关闭思考模式，温度设为 0，只生成一个词元。模型选出操作后，仍由 PostgreSQL 提取条件并执行查询。

==== 八类操作与对应示例
两组都以“判断电影数据库问句要做的操作。只能回答一个大写英文字母，不解释。”开头，随后列出 A 至 H 的含义。零示例组直接接上用户问句，八示例组在问句前插入下表最右列的八行内容。

#labelcap[表 37][两种提示词共用的操作表及八示例组的附加内容。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns:(auto,1fr,1fr),align:(center,left,left),stroke:none,inset:(x:5pt,y:2.6pt),
  table.hline(stroke:0.7pt + slate),
  table.header([#thead[选项]],[#thead[两组共用的操作说明]],[#thead[仅八示例组提供]]),
  table.hline(stroke:0.5pt + slate),
  [A],[列出片名、作品或清单],[请列出美国动画影片 → A],
  [B],[求电影总数],[法国喜剧电影有多少部 → B],
  [C],[求最早上映的电影],[最早的日本电影 → C],
  [D],[求最新或最晚上映的电影],[最新的英国电影 → D],
  [E],[按年份分组统计数量或排名],[韩国电影每年各有多少部 → E],
  [F],[按类型分组统计数量或排名],[美国电影每种类型各有多少部 → F],
  [G],[按国家分组统计数量或排名],[剧情电影各国各有多少部 → G],
  [H],[无法回答或不属于这些电影检索操作],[动作电影平均分多少 → H],
  table.hline(stroke:0.55pt + slate),
)
]

==== 逐题对照
两组各跑 14 道基础题、42 道验证题、70 道测试题和 48 道词序题。每次加入示例，输入都增加 65 个词元。测试题的单题耗时中位数由 409 毫秒增至 441 毫秒，含本机请求往返，不含模型加载和 SQL 执行。

#labelcap[表 38][只比较直接选字母的方式，均关闭额外概率门槛。表 32 中训练过分类层的 Qwen3 不参与本表比较。 #sql-ref("4.28")]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (1fr,24mm,29mm,30mm,29mm),align:(left,right,right,right,right),
  stroke:none,inset:(x:5pt,y:4pt),
  table.hline(stroke:0.7pt + slate),
  table.header([#thead[模型]],[#thead[示例数]],[#thead[可答题答对 / 56]],[#thead[正确拒答 / 14]],[#thead[总正确 / 70]]),
  table.hline(stroke:0.5pt + slate),
  [Qwen3-0.6B],[0],[9],[13],[22],
  [Qwen3-0.6B],[8],[2],[14],[16],
  table.hline(stroke:0.35pt + line-color),
  [Qwen4-35B-A3B],[0],[51],[13],[64],
  [Qwen4-35B-A3B],[8],[#hi[53]],[13],[#hi[66]],
  table.hline(stroke:0.55pt + slate),
)
]
#note[Qwen3 取八个字母中分数最高者，Qwen4 读取实际生成的字母。Qwen4 在这两组中共输出 348 次，均为有效选项。模型版本、量化和解码方式都有差别，分差不能单独归因于参数量。]

#block(breakable:false,above:7pt,below:5pt)[
  #qw-paired()
  #figcap(19)[加入示例前后的逐题变化。数字为题号，正负号分别表示改对、改错，叉号表示两次都错。]
]

加入示例后，四题改对、两题改错，净增两题。第 70 题和第 100 题都从“按类型”改为“计数”，却只有一题因此改对。

#sources(part-d, ("nlq/qwen4.psql", "evidence/qa4/qwen4-results.csv"))
=== 八个示例的得与失
#labelcap[表 39][按题号对照两次作答。表中只列最终正误发生变化的六题。 #sql-ref("4.29")]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns:(auto,1fr,auto,auto,auto),align:(right,left,center,center,center),stroke:none,inset:(x:4pt,y:4.1pt),
  table.hline(stroke:0.7pt + slate),
  table.header([#thead[题号]],[#thead[问句]],[#thead[零示例]],[#thead[八示例]],[#thead[变化]]),
  table.hline(stroke:0.5pt + slate),
  [70],[数一下日本2017年的动画电影],[按类型],[计数],[#hi[改对]],
  [89],[2024和2025年国产电影分别有几部],[列片名],[按年份],[#hi[改对]],
  [90],[逐年数一数冯小刚执导且葛优出演的作品],[列片名],[按年份],[#hi[改对]],
  [111],[把2014年的爱情电影分国家数一下],[列片名],[按国家],[#hi[改对]],
  table.hline(stroke:0.35pt + line-color),
  [73],[库里年代最早的国产电影叫什么名字],[最早],[列片名],[#text(fill:comparison)[改错]],
  [100],[日本动画片按所有类型分别计数],[按类型],[计数],[#text(fill:comparison)[改错]],
  table.hline(stroke:0.55pt + slate),
)
]

第 70 题和第 100 题都从“按类型”变成“计数”。第 70 题的“动画”限定了要查的电影，计数正确。第 100 题的“按所有类型”要求分组，只返回一个总数便答错了。

==== 片名查询与逐年统计
第 90 题沿用开头的两个人名，要求“逐年数一数冯小刚执导且葛优出演的作品”。没给示例时，它列出三部片名。给出示例后，系统才按年份分组计数。 #sql-ref("4.30")

#key[查询结果] 2004、2008、2013 年各一部。两次都返回三行，但只有第二次回答了“逐年”。
 
第 73 题恰好相反。问最早的国产电影，原先能找到《难夫难妻》，加示例后却列出全部 260 部国产电影。#sec-ref(<qa-order>)的 24 对词序题中，两句都答对的也从 22 对降至 21 对。

==== 模型拒答与规则拦截
在 14 道应拒答题中，没有示例时，Qwen4 主动拒答 2 题，条件检查拦下 11 题。加示例后两者分别为 5 题和 8 题。第 122 题问巴西在 2020 年有多少部电影，两次查询都只保留了年份，统计了所有地区的电影。

#note[以下命令分别用于现场提问和用留存预测复核。]

#codeblock(```
python -B nlq/ask.py --mode qwen4few "逐年数一数冯小刚执导且葛优出演的作品"
.\pg\open.cmd -Files nlq/qwen4.psql
```)

==== 四种方法对比
#labelcap[表 40][比较四套完整系统。总正确含正确拒答。固定句式使用原接口，后三组共用新版条件解析，差距不能全归因于模型。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
 columns: (1fr,25mm,32mm,25mm,17mm),align:(left,right,right,right,right),stroke:none,inset:(x:4pt,y:2.6pt),
 table.hline(stroke:0.7pt + slate),
 table.header([#thead[方法]],[#thead[答对 / 56]],[#thead[正确拒答 / 14]],[#thead[总正确]],[#thead[错答]]),
 table.hline(stroke:0.5pt + slate),
 [固定句式],[0],[14],[14],[0],
 [小型 Transformer（带位置）],[47],[13],[60],[6],
 [Qwen3-0.6B（知识增强）],[46],[13],[59],[11],
 [Qwen4-35B-A3B（八示例）],[53],[13],[#hi[66]],[4],
 table.hline(stroke:0.55pt + slate),
)
]

若保留八示例组的原始预测，只在执行 SQL 前检查操作与地区，能纠正几道错题？

#pagebreak(weak:true)
#sources(part-d, ("nlq/qwen4_guard.psql", "nlq/qwen4_probe.py", "nlq/qwen4_probe.psql", "evidence/qa4/q4-comparison.csv", "evidence/qa4/q4-decisions.csv"))
=== SQL 校验与原题复测 <qa-recheck>

在原测试中，模型选对了 58 题的操作，其中 53 题为查询，5 题为拒答。原有条件检查又拦下 8 次不应执行的查询，故表 40 的系统得分为 66/70。下面固定这 70 次预测和 SQL 模板，分别加入两项校验。

#key[操作校验]　第 86 题问“2010 年及以前最后出品的韩国犯罪片”。“及以前”限定年份上界，“最后”要求取最大年份。先识别时间范围，再判断求最早、最晚还是分组统计，可将本题的“最早”改为“最晚”。同理，第 73 题应求最早，第 100 题应按类型分别计数。

#key[地区校验]　用中文地名表识别问句中的国家或地区，再与接口支持的 11 个国家和地区核对。“巴西”超出可筛选范围，第 122 题应拒答。两项校验均保留模型原有的拒答。

#let check-data = csv("evidence/qa4/q4-comparison.csv",row-type:dictionary)
#let q4-score(m,s,p) = check-data.find(r=>r.model==m and r.split==s and r.policy==p)
#let q4-row(policy,name) = {
  let r = q4-score("archived","test",policy)
  let pct = fix(100 * int(r.correct) / int(r.n),2) + "%"
  assert(int(r.correct)==(plain:66,intent:69,region:67,both:70).at(policy) and r.correct==r.exact_plans)
  (name,[#r.answers],[#r.refusals],[#r.correct],if policy=="both" {hi(pct)} else {pct})
}
#labelcap[表 41][固定八示例组的原始预测，比较两项校验各自的作用。 #sql-ref("4.31")]
#block(breakable:false,above:3pt,below:5pt)[
#table(
 columns:(1fr,28mm,33mm,22mm,25mm),align:(left,right,right,right,right),stroke:none,inset:(x:4pt,y:3pt),
 table.hline(stroke:0.7pt + slate),
 table.header([#thead[新增校验]],[#thead[答对 / 56]],[#thead[正确拒答 / 14]],[#thead[总正确]],[#thead[正确率]]),
 table.hline(stroke:0.5pt + slate),
 ..q4-row("plain",[无（原系统）]),
 ..q4-row("intent",[仅操作]),
 ..q4-row("region",[仅地区]),
 ..q4-row("both",[#hi[操作与地区]]),
 table.hline(stroke:0.55pt + slate),
)
]
两项校验分别纠正了三道查询题和一道拒答题。复测时，56 道可答题的操作、筛选条件和结果均与参考答案一致，14 道应拒答题均未执行查询。校验规则参考过原题错例，故 70/70 只说明这些错误已修复。

==== 两版提示词与 36 道新题
保留八个示例，在提示词中补充可用字段、取值范围及操作优先级。固定两版提示词和校验规则后，分别测试原题和 36 道补充题。补充题含七类查询各 4 题及 8 道应拒答题，参考结果由独立程序计算。

#let q4-pair(split,name,m,method) = {
  let r = q4-score(m,split,"plain")
  let t = q4-score(m,split,"both")
  assert(r.n==t.n and r.raw_intents==t.raw_intents)
  (name,method,[#r.raw_intents],[#r.correct],[#t.correct])
}
#labelcap[表 42][重新推理与关键词对照。操作命中含主动拒答，后两列按查询结果及应拒答题计分。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
 columns:(29mm,1fr,25mm,26mm,27mm),align:(left,left,right,right,right),stroke:none,inset:(x:4pt,y:2.7pt),
 table.hline(stroke:0.7pt + slate),
 table.header([#thead[题集]],[#thead[操作选择方法]],[#thead[操作命中]],[#thead[校验前]],[#thead[校验后]]),
 table.hline(stroke:0.5pt + slate),
 ..q4-pair("test",[原题（70）],"cue",[关键词规则]),
 ..q4-pair("test",[],"eight",[八示例]),
 ..q4-pair("test",[],"contract",[八示例＋范围与优先级]),
 table.hline(stroke:0.4pt + line-color),
 ..q4-pair("new",[补充题（36）],"cue",[关键词规则]),
 ..q4-pair("new",[],"eight",[八示例]),
 ..q4-pair("new",[],"contract",[八示例＋范围与优先级]),
 table.hline(stroke:0.55pt + slate),
)
]
用原提示词重新推理，模型在 7 道原题上改变了选择。第 73、100 题改对，第 81、88 题改错，另三题仍由系统正确拒答。前后两次均答对 66 题，错题却不完全相同。

#block(breakable:false,above:6pt,below:5pt)[
  #q4-recheck()
  #figcap(20)[三次实验中出现过错答的 9 道原题。格内文字为模型选错的操作，圆点表示原系统已答对。]
]

补充范围与优先级后，模型选对的操作从 58 题增至 64 题，系统为何仍答对 66 题？模型主动拒答正确的题数从 5 增至 12，但原有条件检查已能拦下大部分误答。系统正确拒答只从 13 增至 14，可答题却从 53 降至 52，恰好抵消。

增加校验后，仍有第 85 题未能纠正。问“最近能找到的成龙作品是哪部”，模型却选了“最早”，而操作校验没有覆盖“最近”这一说法。

加入两项校验后，两版系统均答对 28 道查询题，并正确拒答 8 题。关键词规则配合同样的校验只答对 32 题。补充题沿用相同的词表和题型，36/36 的成绩不能推广到开放问答。

#conclusion[4][我们用 SQL 模板实现了中文查询，系统同时返回 SQL 语句和执行结果。补全人物别名后，固定句式答对全部 14 道基础题，共返回 53 行。系统默认由小型 Transformer 识别操作，PostgreSQL 提取条件。70 道测试题中，默认方案答对 60 题，八示例 Qwen4 答对 66 题。加入操作和地区校验后，Qwen4 系统的原题复测成绩为 70/70。]

#set par(leading:0.58em,spacing:0.85em)
#pagebreak(weak:true)
#sources([复现与资料来源], ("support/pg/main.psql", "support/pg/verify.psql", "evidence/comparison.json", "evidence/14-verify.txt"))

= 结论与复现说明 <reproduce>

#lead[在有群体评分的电影中，加入差评扣分后，用户后来喜欢的电影平均排得更靠前。动态扣分是否优于固定扣分，现有数据还无法确定。]
没有群体评分时，剧情加权优于等权平均，但最佳留位数随时段变化。用户只为部分电影留下评分，历史复核也无法推断他们对六部近期中国电影的满意度。

中文查询中，Qwen3 的近邻投票能纠正操作，却未必改变答案。八示例 Qwen4 系统原先答对 70 题中的 66 题。检查操作和地区后，原题复测达到 70/70。评测时应分别核对模型选项、SQL 条件与最终结果。

=== 完整实验与结果核对
如果只想给自己推荐电影或输入中文问题，可直接进入#link(<try-rec>)[第 30 页的推荐示例]或#link(<try-qa>)[第 31 页的中文查询]。以下步骤用于重算报告中的排名与评测指标。

#key[PowerShell]　在包含 #raw("report.pdf") 的提交目录打开终端。先按#link(<try-start>)[环境说明]安装 PostgreSQL 和 pgvector。首次启动会读取 #raw("assignment4/") 下的向量与 #raw("support/study/") 下的 MovieLens 数据，导入同一批电影两遍。
#codeblock(```
Set-Location -LiteralPath .\support
.\pg\open.cmd
```)

#key[psql]　出现数据库提示符后，逐行运行下列命令。第一行包含 400 组共评参数的搜索，等待提示符重新出现再继续。最后一行只在首次建立混排实验表时运行。
#codeblock(```
\i pg/main.psql
\i pg/verify.psql
\i pg/user_cold.psql
\i pg/08_slots.sql
```)

第 1 行重算 Task 1 至 3 的主实验，方法对照与配对差值分别见 `out/sql-methods.csv` 和 `out/sql-effects.csv`。第 2 行核对存档，预期只有 `same` 一组。第 3 行复现用户冷启动，差值见 `out/user-cold-diff.csv`。第 4 行在终端显示混排结果，重看时执行 `TABLE lab.mix_summary;`。

下表列出可选实验。在 psql 中用 #raw("\\i pg/文件名") 执行，完成后用 #raw("\\q") 退出。Task 4 的各组复测另开会话，命令见#link(<try-qa>)[第 31 页]。

#labelcap[表 43][扩展实验的脚本及依赖。]
#block(breakable:false,above:3pt,below:5pt)[
#table(
  columns: (47mm, 1fr),
  align: (left,left),
  stroke: none,
  inset: (x: 3.8pt, y: 2.9pt),
  table.hline(stroke: 0.7pt + slate),
  table.header([#thead[扩展实验]], [#thead[按执行顺序列出 #raw("support/pg/") 下的脚本]]),
  table.hline(stroke: 0.42pt + line-color),
  [重抽选参], [#raw("05_stability.sql")],
  [精确检索与近似索引], [#raw("07_all.sql")#h(1em)#raw("09_index.sql")],
  [留位与系列排除], [#raw("08_slots.sql")#h(1em)#raw("08_series.psql")#h(1em)（需系列元数据）],
  [全库检查与逐片来源], [#raw("11_full.sql")#h(1em)#raw("12_sources.psql")],
  [从原始快照重选], [#raw("12_reselect.psql")#h(1em)（用 #raw("-Raw") 启动，见 README）],
  table.hline(stroke: 0.55pt + slate),
)
]

=== 结果核对与外部依赖
独立 NumPy 计算核对了 887,400 个共评位置。将 SQL 结果与以往共评、剧情及距离实验的存档对齐，106,599 张榜单共 1,065,990 个位置全部相同。另一个 SQL 实验库的逐人 NDCG 也一致。两项检查范围重叠。SQL 用固定种子的哈希抽样，区间和胜出次数会与 NumPy 有别。HNSW 计时与召回率受负载和建图影响。

#small-block[
#key[AI 协助]#h(1em) 
本人设计了文章总体结构、数据库结构、优化方法、实验方向、深度挖掘方向以及思路提示等部分，Codex 参与了数据准备、SQL 与 Python 编程、数学推导、模型训练、实验分析和图表设计。 在Task3，4中，ChatGPT也给予了我许多灵感。
剧情实验复用留存的 MPNet 向量。问答使用本地规则和 PyTorch 2.15.0。默认小模型从头训练。追加实验用 Transformers 4.57.6 加载 #link("https://huggingface.co/Qwen/Qwen3-0.6B")[Qwen3-0.6B 官方权重]，固定主干训练分类层，用 pgvector 检索示例。Qwen4 使用本机 Basalt 服务。详见 #raw("support/nlq/README.md")。

本文所有内容都已经过作者充分的阅读，审核与打磨

[1] Sarwar et al. (2001). #link("https://grouplens.org/site-content/uploads/Item-Based-WWW-2001.pdf")[Item-Based Collaborative Filtering Recommendation Algorithms], §#h(0.167em)3.1.1.

[2] Koren (2008). #link("https://cseweb.ucsd.edu/classes/fa17/cse291-b/reading/matrix_factorization.pdf")[Factorization Meets the Neighborhood], §#h(0.167em)2.2, Eq. (2).

#key[数据与模型]#h(1em)
课程 FilmDB 与 Assignment 4,
#link("https://files.grouplens.org/datasets/movielens/ml-latest-small-README.html")[MovieLens Latest Small],
#link("https://www.kaggle.com/datasets/asaniczka/tmdb-movies-dataset-2023-930k-movies")[TMDB v11],
#link("https://www.kaggle.com/datasets/jrobischon/wikipedia-movie-plots")[Wikipedia Movie Plots],
#link("https://www.kaggle.com/datasets/rounakbanik/the-movies-dataset")[The Movies Dataset],
#link("https://huggingface.co/sentence-transformers/all-mpnet-base-v2")[all-mpnet-base-v2].
六条英文百科来源编号列于第 1.3 节。
]

#pagebreak(weak:true)
#sources([操作指南　·　个性化推荐], ("pg/open.cmd","sql/methods.sql","pg/03_recommend.sql","pg/04_threshold.sql","pg/user_cold.psql"))
#text(size:17pt,weight:"bold",fill:navy)[Task 3　复现推荐与自定义片单] <try-rec>

#link(<try-qa>)[只做中文查询可直接跳到下一页。] 本页示例不需要训练模型，也不需要先跑参数搜索。

=== 1　启动实验库 <try-start>
在 Windows 上安装 PostgreSQL 18 和 pgvector，将 PostgreSQL 的 bin 目录加入 PATH。从 GitHub 克隆时需安装 Git LFS，在仓库根目录执行 `git lfs pull`。在含 `report.pdf` 的 `submission` 目录打开 PowerShell，执行以下两行。

#codeblock(```
Set-Location -LiteralPath .\support
.\pg\open.cmd
```)

首次启动会建表并导入两次。出现 #raw("postgres=>") 或 #raw("postgres=#") 后，在同一窗口输入下列命令。此时运行的是 psql。若结果分屏，按空格翻页，按 #raw("q") 结束翻页。

=== 2　复现表 22，查找自己的电影
#codeblock(```
SELECT * FROM p2.recommend(-1);
SELECT mid, title, yr FROM p2.display WHERE title ILIKE '%寒战%';
```)
第一行返回十部电影，首位是 #emph[The Departed]。#raw("pos") 是名次，#raw("route") 是推荐来源，#raw("score") 为正分 #raw("support") 减去扣分 #raw("penalty")。将 $-1$ 换成 $-2$ 可查看无历史用户的热门榜。第二行只需替换两个百分号之间的片名，按年份确认编号。2012 年的《寒战》为 6208。

=== 3　用自己的反馈生成推荐
下例可在 psql 中直接运行 `\i pg/try_recommend.sql`，也可以逐行执行。临时创建用户 $-6$，依次填入用户编号、电影编号和评价。$1$ 表示喜欢，$0$ 表示看过，$-1$ 表示不喜欢。97 和 1037 是两部好评片，100 和 1026 只标记为看过。换成自己的编号时，每部只填一次。修改最后一部电影时，记得同步修改 #raw("UPDATE") 中的编号。

#codeblock(```
BEGIN;
INSERT INTO p2.viewer(uid,src,ext) VALUES (-6,'demo','exercise');
INSERT INTO p2.feedback(uid,mid,sign) VALUES
  (-6,97,1), (-6,1037,1), (-6,100,0), (-6,1026,0);
SELECT pos, title, score, penalty FROM p2.recommend(-6) ORDER BY pos;
UPDATE p2.feedback SET sign=-1 WHERE uid=-6 AND mid=1026;
SELECT pos, title, score, penalty FROM p2.recommend(-6) ORDER BY pos;
ROLLBACK;
```)

#key[预期结果]　把《海底总动员》（1026）从看过改为差评后，《搏击俱乐部》从第二降到第三，《黑暗骑士崛起》升到第二。#raw("ROLLBACK") 撤销本次测试，可重新执行整段。若中途报错，先单独执行 #raw("ROLLBACK;")。

=== 4　自己调整差评权重
#raw("p2.recommend") 的前五个参数依次为用户编号、剧情留位数、平滑参数 $alpha$、差评系数上限 $L$ 和收缩参数 $b$。固定前四项，只把 $b$ 从 16 改为 17，观察两部电影的名次。

#codeblock(```
SELECT v.b, r.pos, r.title, r.score
FROM (VALUES (16), (17)) AS v(b)
CROSS JOIN LATERAL p2.recommend(-1, 1, 10, 0.5, v.b) AS r
WHERE r.mid IN (2570, 1017) ORDER BY v.b, r.pos;
```)
用户 $-1$ 有一条差评，故 $lambda=0.5/(1+b)$。当 $b=16$ 时，$lambda approx 0.02941$，略高于#sec-ref(<penalty-crossing>)的临界值 0.02931，《黑暗骑士崛起》排第二。改为 17 后，$lambda approx 0.02778$，《搏击俱乐部》回到第二。把 16、17 换成其他非负数即可继续比较。

=== 5　复核排名反转与冷启动
在 psql 中输入下列命令。第一行计算表 8 中两部电影换位的临界系数，第二行比较用户历史长短对推荐效果的影响。完整参数实验见#link(<reproduce>)[上一页]。
#codeblock(```
\i pg/04_threshold.sql
\i pg/user_cold.psql
```)
=== 6　用 DataGrip 执行 SQL（可选）
#note[如用 DataGrip，在 PowerShell 启动时将第二行改成 `.\pg\open.cmd -ShowLogin`。保持窗口打开，按终端显示的端口、用户名和密码连接本机 postgres 库，在 Schemas 中勾选 p2 和 lab。只在控制台运行 SQL，带反斜杠的命令留在 psql 中执行。在同一控制台内完整执行事务。先断开 DataGrip，再在 psql 中输入 `\q` 关闭实验库。]

#pagebreak(weak:true)
#sources([操作指南　·　中文查询], ("pg/10_qa.sql","nlq/ask.py","nlq/engine.sql","nlq/README.md","nlq/qwen4_probe.psql"))
#text(size:17pt,weight:"bold",fill:navy)[Task 4　中文提问与模型复测] <try-qa>

=== 1　直接用中文查询
按#link(<try-start>)[上一页第 1 步]进入 psql。若已经进入，直接执行下列命令。第一行创建 #raw("lab.ask") 并运行 14 道基础题，第二行列出可仿写的问句。只用固定句式时无需安装 Python。

#codeblock(```
\i pg/10_qa.sql
SELECT qid, question FROM lab.questions ORDER BY qid;
SELECT * FROM lab.ask('中国最早的一部电影');
SELECT * FROM lab.ask('葛优在冯小刚导演的哪些电影里出演过');
SELECT * FROM lab.ask('2012年美国科幻电影有多少部');
SELECT * FROM lab.ask('2013年美国科幻电影有多少部');
SELECT * FROM lab.ask('按年份统计2024年至2025年中国电影数量');
```)

每次查询返回两列。#raw("query_text") 是实际执行的 SQL，#raw("answer") 是结果。第一道指定题应返回 1913 年的《难夫难妻》，第二道应返回《天下无贼》《非诚勿扰》和《私人订制》。把美国科幻片的年份从 2012 改成 2013，数量从 17 部变为 18 部。最后一句按年分组，2024 年和 2025 年分别为 1 部和 5 部。

#key[自行改写]　保留单引号和分号，替换其中的年份、国家或类型。固定句式不匹配时可从 #raw("lab.questions") 选一个相近的模板。若要换说法，继续第 2 步。

=== 2　用小型 Transformer 提问
先在 psql 中输入 `\q` 并回车，等待实验库关闭。回到 #raw("support") 目录的 PowerShell，运行下列命令。第一行仅在当前 Python 环境缺少 PyTorch 时执行。

#codeblock(```
python -m pip install torch
python -B nlq/ask.py "冯小刚掌镜、葛优参演的片子能报下名字吗"
```)
替换双引号中的问句即可。脚本会自行启停数据库，依次显示模型判断、筛选条件、SQL 和结果。示例应返回三部电影。默认最多展示 12 行，完整结果保存在 #raw("out/qa4-demo-out.csv")，下次提问会覆盖。核对筛选条件，词表外的地名可能被忽略。

=== 3　切换模型
在 PowerShell 中运行。首次使用 Qwen3 时，依次安装依赖、下载主干并建立例句库。看到 480 种问法后可用 `qkb` 提问。最后一行单独测试 Qwen4，需先在本机 Basalt 加载原版 `qwen4`，默认端口为 18080。

#codeblock(```
python -m pip install torch transformers==4.57.6 requests safetensors
python -B nlq/fetch_qwen.py
python -B nlq/knowledge_vectors.py
python -B nlq/ask.py --mode qkb "数一下日本2017年的动画电影"
python -B nlq/ask.py --mode qwen4checked "巴西2020年的电影一共多少部"
```)
日本动画片的查询结果为 8 部。巴西超出可筛选范围，启用地区校验后应拒答。

=== 4　复核报告中的成绩
在 PowerShell 中逐行运行。脚本读取留存的预测和近邻，重新生成并执行 SQL，无需下载模型。输出文件都在 #raw("support/out/") 下。

#codeblock(```
.\pg\open.cmd -Files nlq/run.psql
.\pg\open.cmd -Files nlq/order.psql
.\pg\open.cmd -Files nlq/qwen.psql
.\pg\open.cmd -Files nlq/knowledge.psql
.\pg\open.cmd -Files nlq/qwen4.psql
.\pg\open.cmd -Files nlq/qwen4_probe.psql
```)
#labelcap[表 44][各脚本按上方顺序输出的结果。测试集的总正确数含正确拒答。]
#table(
 columns:(1fr,1.34fr,1.6fr),align:left,stroke:none,inset:(x:4pt,y:2.8pt),
 table.hline(stroke:0.7pt + slate),
 table.header([#thead[复核对象]],[#thead[文件名]],[#thead[核对项]]),
 table.hline(stroke:0.42pt + line-color),
 [小型 Transformer],[`qa4-metrics.csv`],[test，pos，tuned，60/70],
 [词序实验],[`qa4-order.csv`],[pos，paired，整对正确 9/24],
 [Qwen3 分类层],[`qa4-qwen-metrics.csv`],[test，qmean，tuned，59/70],
 [Qwen3 知识增强],[`qa4-kb-summary.csv`],[form25，59/70],
 [Qwen4 提示词],[`qa4-qwen4-metrics.csv`],[test，零示例 64，八示例 66],
 [两项 SQL 校验],[`q4-comparison.csv`],[原题 66/70，复测 70/70],
 table.hline(stroke:0.55pt + slate),
)
#note[在 #raw("q4-comparison.csv") 中筛选 #raw("model=archived")、#raw("split=test")，对照 #raw("correct") 列。原系统 #raw("plain") 为 66，两项校验 #raw("both") 为 70。逐题对照见 #raw("q4-decisions.csv")，重训步骤见 #raw("nlq/README.md")。]

#set par(leading:0.5em,spacing:0.68em)
#pagebreak(weak:true)
#sources([附录 A#h(1em) SQL 查询与执行记录], ("pg/01_audit.sql", "pg/12_reselect.psql", "pg/02_similar.sql", "pg/09_index.sql"))
== 数据库重建与相似电影检索 <append-sql>
#note[点击正文的 SQL 编号查看查询，点击此处的编号返回正文。标为“片段”的代码依赖所在脚本的上下文。实验表须先按复现步骤生成。]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("1.1")[核对两次导入前后的记录数] <sql-1.1>
#qcode(```
SELECT *, films-lag(films) OVER (ORDER BY pass) AS delta
FROM lab.import_history ORDER BY pass;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("1.2")[按电影编号核对类型与简介的联合覆盖率] <sql-1.2>
#qcode(```
SELECT count(*) AS added,
       count(*) FILTER (WHERE
         EXISTS (SELECT FROM p2.classified g WHERE g.mid=a.mid)
         AND EXISTS (SELECT FROM p2.plot p
                     WHERE p.mid=a.mid AND btrim(p.body)<>'')) AS joint
FROM p2.added a;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("1.3")[核对向量的维数、范数及其对应的简介] <sql-1.3>
#qcode(```
SELECT count(*) AS vectors,
       count(*) FILTER (WHERE vector_dims(e.vec) <> 768
         OR abs(vector_norm(e.vec)-1) >= 0.0001 OR p.mid IS NULL) AS failed
FROM p2.embedding e LEFT JOIN p2.plot p USING(mid);
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("1.4")[逐阶段核对筛选数量、重选差异和六部近期电影] <sql-1.4>
#qcode(```
TABLE lab.funnel;
SELECT count(*) AS different FROM lab.reselection_diff;
TABLE lab.cn_check;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("1.5")[跳过重复的来源编号（sql/import.sql 导入片段）] <sql-1.5>
#qcode(```
INSERT INTO origin SELECT * FROM st_sources
ON CONFLICT (src, external_id) DO NOTHING;
```)
]
#block(breakable:false,above:6pt,below:2pt)[
#sql-title("1.6")[电影映射、实际评分与反馈分布] <sql-1.6>
#qcode(```
SELECT (SELECT count(*) FROM lab.mapping) AS mapped,
       count(DISTINCT mid) AS rated, count(*) AS ratings FROM lab.events;
SELECT sign, count(*) AS n, count(DISTINCT uid) AS users
FROM p2.feedback WHERE uid > 0 GROUP BY sign ORDER BY sign DESC;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("2.1")[没有剧情向量时，检查演职匹配与补位结果] <sql-2.1>
#qcode(```
SELECT s.seed,r.* FROM (VALUES (6207),(33)) AS s(seed)
CROSS JOIN LATERAL (SELECT * FROM p2.similar(s.seed) LIMIT 1) r;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("2.2")[检索与《寒战》最相似的十部电影] <sql-2.2>
#qcode(```
SELECT mid, title, similarity, method FROM p2.similar(6208);
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("2.3")[比较余弦距离与欧氏距离的前十名] <sql-2.3>
#qcode(```
SELECT * FROM lab.neighbors(6208);
SELECT * FROM lab.distance_summary;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("2.4")[检查最近一轮 HNSW 检索的耗时、召回率与短列表数] <sql-2.4>
#qcode(```
SELECT filtered,algo,median_ms,p95_ms,recall10,short_runs
FROM lab.index_summary WHERE run_at=(SELECT max(run_at) FROM lab.index_summary)
ORDER BY filtered,algo;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("2.5")[核对全库检索结果与补位数量（pg/11_full.sql）] <sql-2.5>
#qcode(```
SELECT count(*) AS tested,sum(n) AS positions,
       count(*) FILTER (WHERE n<>10 OR distinct_n<>10 OR bad>0
                        OR plot+credits+metadata<>10) AS failed,
       count(*) FILTER (WHERE metadata=10) AS only_metadata,
       count(*) FILTER (WHERE metadata BETWEEN 1 AND 9) AS partial_metadata
FROM lab.movie_check;
```)
]

#sources([附录 A#h(1em) SQL 查询与执行记录], ("sql/methods.sql", "pg/04_threshold.sql", "pg/05_split.sql", "pg/05_lock.sql"))
== 从观影记录到推荐排名
#note[前三段来自 #raw("p2.recommend") 函数。要直接查看完整榜单，请运行 #sql-ref("3.15") 的第一条查询。]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.1")[排除已看电影，标记没有群体评分的候选片（片段）] <sql-3.1>
#qcode(```
SELECT f.mid, coalesce(p.likes,0) AS likes, p.mid IS NULL AS cold
FROM film f LEFT JOIN pop p USING(mid)
WHERE NOT EXISTS (SELECT FROM hist h WHERE h.mid=f.mid)
  AND EXISTS (SELECT FROM viewer u WHERE u.uid=who)
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.2")[按好评和差评分组，分别求平均相似度（片段）] <sql-3.2>
#qcode(```
SELECT r.mid, r.likes, r.sign, avg(r.s) AS part
FROM raw_cf r GROUP BY r.mid, r.likes, r.sign
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.3")[按净分在组内排序，同分时比较好评人数和电影编号（片段）] <sql-3.3>
#qcode(```
row_number() OVER (PARTITION BY w.cold
  ORDER BY w.comparable DESC, round((w.positive-w.cost)::numeric,9) DESC,
           w.likes DESC, w.mid) AS rn
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.4")[对照补评前后两个账号的前三名] <sql-3.4>
#qcode(```
SELECT u.uid, r.pos, r.title, r.support, r.penalty, r.score
FROM (VALUES (-4), (-1)) AS u(uid)
CROSS JOIN LATERAL p2.recommend(u.uid) AS r
WHERE r.pos <= 3 ORDER BY u.uid, r.pos;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.5")[核对用户 76 两张榜单的首末位片名及命中情况] <sql-3.5>
#qcode(```
SELECT c.method,g.pos,g.mid,f.title,g.dcg>0 AS hit
FROM lab.gain g JOIN lab.control c USING(pid) JOIN p2.film f ON f.mid=g.mid
WHERE g.win=2015 AND g.uid=76 AND c.task='cf'
  AND c.method IN ('old_positive','legacy') AND g.pos IN (1,10)
ORDER BY c.method,g.pos;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.6")[计算两部候选片与三部历史电影的好评人数和共同好评人数] <sql-3.6>
#qcode(```
WITH liked AS (
  SELECT f.uid,f.mid FROM p2.feedback f JOIN p2.viewer v USING(uid)
  WHERE v.src='movielens' AND f.sign=1 AND f.mid IN (2570,1017,97,1037,1026)
)
SELECT i,j,(SELECT count(*) FROM liked WHERE mid=i) AS n_i,
       (SELECT count(*) FROM liked WHERE mid=j) AS n_j,
       (SELECT count(*) FROM liked a JOIN liked b USING(uid)
        WHERE a.mid=i AND b.mid=j) AS n_ij
FROM (VALUES (2570),(1017)) c(i) CROSS JOIN (VALUES (97),(1037),(1026)) h(j)
ORDER BY i DESC,j;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.7")[改变扣分参数，检查临界点两侧的名次] <sql-3.7>
#qcode(```
SELECT v.l,v.b,v.l/(1+v.b) AS lambda,r.pos,r.mid,r.score
FROM (VALUES (0.029,0),(0.030,0),(0.5,16),(0.5,17),(0.5,5)) v(l,b)
CROSS JOIN LATERAL p2.recommend(-1,1,10,v.l,v.b) r
WHERE r.mid IN (2570,1017) ORDER BY v.l,v.b,r.pos;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.8")[划分历史评分与后续评分（pg/05_split.sql 窗口函数片段）] <sql-3.8>
#qcode(```
max(ts) FILTER (WHERE rn=(7*n)/10+1)
  OVER (PARTITION BY win,task,uid) AS boundary
-- 仅将 ts < boundary 的记录放入个人历史。
```)
]

#sources([附录 A#h(1em) SQL 查询与执行记录], ("pg/05_lock.sql", "pg/06_compare.sql", "pg/user_cold.psql", "pg/07_scores.sql", "pg/11_full.sql"))
== 参数选择、冷启动与完整榜单

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.9")[按验证得分排序并核对重抽选参结果] <sql-3.9>
#qcode(```
SELECT signal,a,l,b,macro_ndcg,known_low,place
FROM lab.grid WHERE signal IN ('CF','CC','EE') ORDER BY signal,place;
SELECT signal,a,l,b,place,wins,marginal_wins_a FROM lab.stability WHERE place=1;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.10")[复核评分方法，比较有无差评时的配对差值] <sql-3.10>
#qcode(```
SELECT * FROM lab.methods WHERE task='cf' ORDER BY method;
SELECT segment,users,delta,lower95,upper95,improved,tied,worse,changed_order
FROM lab.effects WHERE task='cf' AND first_method='legacy'
  AND second_method='old_positive' ORDER BY segment;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.11")[按三种规则排出前十名（pg/user_cold.psql 临时表片段）] <sql-3.11>
#qcode(```
WITH scores AS (
  SELECT f.*,a.method,a.pts FROM films15 f CROSS JOIN LATERAL (VALUES
    ('likes',likes::float8),('rate',likes::float8/votes),
    ('smooth',(likes+20*base)/(votes+20))) a(method,pts)
), ranks AS (
  SELECT *,row_number() OVER (PARTITION BY method
             ORDER BY pts DESC,likes DESC,mid) AS pos FROM scores
)
SELECT * FROM ranks WHERE pos<=10 ORDER BY method,pos;
-- 在脚本末尾、事务回滚前比较不同历史长度的结果
SELECT * FROM differences ORDER BY stage,k,method;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.12")[按剧情相似度计算加权平均（sql/methods.sql 片段）] <sql-3.12>
#qcode(```
sum(exp(plot_beta*(q.s-1))*q.s)
  / nullif(sum(exp(plot_beta*(q.s-1))),0) AS part
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.13")[先对全部好评归一化，再查看《冰川时代》的权重] <sql-3.13>
#qcode(```
WITH raw AS MATERIALIZED (
 SELECT b.mid AS candidate,h.mid AS anchor,
        1-(b.vec <=> x.vec) AS c,1-(b.vec <-> x.vec) AS e
 FROM lab.history h JOIN p2.embedding x ON x.mid=h.mid
 CROSS JOIN p2.embedding b
 WHERE h.task='plot' AND h.win=2015 AND h.uid=491 AND h.stars>=4 
   AND b.mid IN (1033,8642)
), normalized AS (
 SELECT *,exp(beta*(c-1))/sum(exp(beta*(c-1))) OVER w AS w_c,
          exp(beta*(e-1))/sum(exp(beta*(e-1))) OVER w AS w_e
 FROM raw CROSS JOIN (VALUES (0),(12),(32)) z(beta)
 WINDOW w AS (PARTITION BY candidate,beta)
)
SELECT beta,candidate,anchor,w_c,w_e FROM normalized
WHERE anchor=1243 ORDER BY beta,candidate;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.14")[比较留位方案及排除同系列电影前后的效果] <sql-3.14>
#qcode(```
SELECT * FROM lab.mix_summary ORDER BY win,name;
SELECT * FROM lab.mix_effect ORDER BY win,first_method,second_method;
SELECT * FROM lab.series_effect ORDER BY win,filter_series;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("3.15")[查看用户 −1 的榜单，检查所有账号的推荐结果] <sql-3.15>
#qcode(```
SELECT pos, mid, title, route, support, penalty, score
FROM p2.recommend(-1) ORDER BY pos;
SELECT count(*) AS tested,sum(n) AS positions,
       count(*) FILTER (WHERE n<>10 OR distinct_n<>10 OR bad>0
                        OR plot_slots>1) AS failed
FROM lab.user_check;
```)
]

#sources([附录 A#h(1em) SQL 查询与执行记录], ("pg/10_qa.sql", "evidence/questions.sql", "evidence/questions.csv"))
== 中文问答函数与两道指定题
#note[先运行 #raw("pg/10_qa.sql") 创建函数与视图。SQL 4.1 至 4.14 的尾号对应题号，结果均取自补全别名前的第一版。]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.0")[从中文问题到查询结果（lab.ask 函数片段）] <sql-4.0>
#qcode(```
-- 识别出品地，把条件加入数组。country_en 由中文国家名映射得到。
cond := array_append(cond,format(
  'EXISTS (SELECT FROM p2.produced z WHERE z.mid=d.mid AND z.country=%L)',
  country_en));
-- 用 AND 连接条件，没有条件时保留所有电影。
base := coalesce(nullif(array_to_string(cond,' AND '),''),'TRUE');
-- 计数分支
query_text := 'SELECT count(*) AS total FROM p2.display d WHERE '||base;
-- 执行所选分支生成的语句，将结果行汇总为 JSON 数组。
EXECUTE 'SELECT coalesce(jsonb_agg(x),''[]''::jsonb) FROM ('||query_text||') x'
  INTO answer;
RETURN NEXT;
```)

#note[下列语句可以直接执行。前两行复现正文中列片名与计数的区别，最后一行列出全部十四道题、生成的 SQL 和返回值。]
#qcode(```
SELECT * FROM lab.ask('中国电影有哪些');
SELECT * FROM lab.ask('中国电影有多少部');
SELECT qid,question,query_text,answer FROM lab.answers ORDER BY qid;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.1")[中国最早的一部电影] <sql-4.1>
#qcode(```
SELECT * FROM lab.ask('中国最早的一部电影');
-- 函数生成的查询
WITH pool AS (SELECT d.mid,d.title,d.yr FROM p2.display d
  WHERE EXISTS (SELECT FROM p2.produced z
                WHERE z.mid=d.mid AND z.country='China'))
SELECT * FROM pool WHERE yr=(SELECT min(yr) FROM pool) ORDER BY mid;
```)
#qaout[7365《难夫难妻》（1913）。]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.2")[葛优在冯小刚导演的哪些电影里出演过] <sql-4.2>
#qcode(```
SELECT * FROM lab.ask('葛优在冯小刚导演的哪些电影里出演过');
-- 函数生成的查询
SELECT d.mid,d.title,d.yr FROM p2.display d
WHERE EXISTS (SELECT FROM p2.credit c JOIN p2.person_alias a USING(pid)
              WHERE c.mid=d.mid AND c.role='A' AND a.name='葛优')
  AND EXISTS (SELECT FROM p2.credit c JOIN p2.person_alias a USING(pid)
              WHERE c.mid=d.mid AND c.role='D' AND a.name='冯小刚')
ORDER BY d.yr,d.mid;
```)
#qaout[7158《天下无贼》（2004）、9033《非诚勿扰》（2008）、976《私人订制》（2013）。]
]

#sources([附录 A#h(1em) SQL 查询与执行记录], ("pg/10_qa.sql", "evidence/questions.csv", "evidence/questions.sql"))

== 第 3 至 8 题的 SQL 与结果
#note[两道指定题及函数调用见附录 A.4。每部电影按编号、片名和年份列出。]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.3")[中国最新的电影有哪些] <sql-4.3>

#qcode(```
WITH pool AS (SELECT d.mid,d.title,d.yr FROM p2.display d
WHERE EXISTS (SELECT FROM p2.produced z WHERE z.mid=d.mid AND z.country='China'))
SELECT * FROM pool WHERE yr=(SELECT max(yr) FROM pool) ORDER BY mid;
```)

#qaout[#box[10305#h(0.167em) 哪吒之魔童闹海 (2025)] #text(fill: line-color)[/] #box[10306#h(0.167em) 唐探1900 (2025)] #text(fill: line-color)[/] #box[10307#h(0.167em) 南京照相馆 (2025)]#linebreak()#h(32pt)#box[10308#h(0.167em) 封神第二部：战火西岐 (2025)] #text(fill: line-color)[/] #box[10310#h(0.167em) 罗小黑战记2 (2025)]]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.4")[2025年的中国动画电影有哪些] <sql-4.4>

#qcode(```
SELECT d.mid,d.title,d.yr FROM p2.display d WHERE d.yr = 2025
  AND EXISTS (SELECT FROM p2.produced z WHERE z.mid=d.mid AND z.country='China')
  AND EXISTS (SELECT FROM p2.classified g WHERE g.mid=d.mid AND g.label='Animation')
ORDER BY d.yr,d.mid;
```)

#qaout[#box[10305#h(0.167em) 哪吒之魔童闹海 (2025)] #text(fill: line-color)[/] #box[10310#h(0.167em) 罗小黑战记2 (2025)]]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.5")[2024年至2025年中国电影有多少部] <sql-4.5>

#qcode(```
SELECT count(*) AS total FROM p2.display d WHERE d.yr BETWEEN 2024 AND 2025
  AND EXISTS (SELECT FROM p2.produced z WHERE z.mid=d.mid AND z.country='China');
```)

#qaout[#raw("total") $=6$]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.6")[冯小刚导演的电影有哪些] <sql-4.6>

#qcode(```
SELECT d.mid,d.title,d.yr FROM p2.display d
WHERE EXISTS (SELECT FROM p2.credit c JOIN p2.person_alias a USING(pid)
              WHERE c.mid=d.mid AND c.role='D' AND a.name='冯小刚')
ORDER BY d.yr,d.mid;
```)

#qaout[#box[7167#h(0.167em) 甲方乙方 (1997)] #text(fill: line-color)[/] #box[7158#h(0.167em) 天下无贼 (2004)] #text(fill: line-color)[/] #box[7153#h(0.167em) 集结号 (2007)]#linebreak()#h(32pt)#box[9033#h(0.167em) 非诚勿扰 (2008)] #text(fill: line-color)[/] #box[7156#h(0.167em) 非诚勿扰2 (2010)] #text(fill: line-color)[/] #box[9089#h(0.167em) 唐山大地震 (2010)]#linebreak()#h(32pt)#box[9014#h(0.167em) 一九四二 (2012)] #text(fill: line-color)[/] #box[976#h(0.167em) 私人订制 (2013)] #text(fill: line-color)[/] #box[9040#h(0.167em) 我不是潘金莲 (2016)]]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.7")[葛优出演的电影有哪些#h(1em)#text(size:9pt,fill:slate)[原接口 9 部，补全映射后的 10 部见#sec-ref(<qa-alias>)]] <sql-4.7>

#qcode(```
SELECT d.mid,d.title,d.yr FROM p2.display d
WHERE EXISTS (SELECT FROM p2.credit c JOIN p2.person_alias a USING(pid)
              WHERE c.mid=d.mid AND c.role='A' AND a.name='葛优')
ORDER BY d.yr,d.mid;
```)

#qaout[#box[9011#h(0.167em) 霸王别姬 (1993)] #text(fill: line-color)[/] #box[9002#h(0.167em) 活着 (1994)] #text(fill: line-color)[/] #box[7161#h(0.167em) 有话好好说 (1997)]#linebreak()#h(32pt)#box[7158#h(0.167em) 天下无贼 (2004)] #text(fill: line-color)[/] #box[9033#h(0.167em) 非诚勿扰 (2008)] #text(fill: line-color)[/] #box[980#h(0.167em) 让子弹飞 (2010)]#linebreak()#h(32pt)#box[9105#h(0.167em) 赵氏孤儿 (2010)] #text(fill: line-color)[/] #box[976#h(0.167em) 私人订制 (2013)] #text(fill: line-color)[/] #box[7911#h(0.167em) 一步之遥 (2014)]]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.8")[按年份统计2024年至2025年中国电影数量] <sql-4.8>

#qcode(```
SELECT d.yr AS bucket,count(DISTINCT d.mid) AS total FROM p2.display d
WHERE d.yr BETWEEN 2024 AND 2025
  AND EXISTS (SELECT FROM p2.produced z WHERE z.mid=d.mid AND z.country='China')
GROUP BY 1 ORDER BY bucket;
```)

#qaout[$2024 ↦ 1$ #text(fill: line-color)[/] $2025 ↦ 5$]
]

#sources([附录 A#h(1em) SQL 查询与执行记录], ("pg/10_qa.sql", "evidence/questions.csv", "evidence/questions.sql"))
== 第 9 至 14 题的 SQL 与结果
#note[分组统计在组内按电影编号去重。一部电影仍可能属于多个类型。]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.9")[按类型统计2025年中国电影数量] <sql-4.9>

#qcode(```
SELECT j.label AS bucket,count(DISTINCT d.mid) AS total FROM p2.display d
JOIN p2.classified j USING(mid) WHERE d.yr = 2025
  AND EXISTS (SELECT FROM p2.produced z
              WHERE z.mid=d.mid AND z.country='China')
GROUP BY 1 ORDER BY bucket;
```)

#qaout[#box[Action 2] #text(fill: line-color)[/] #box[Adventure 2] #text(fill: line-color)[/] #box[Animation 2] #text(fill: line-color)[/] #box[Comedy 1] #text(fill: line-color)[/] #box[Drama 1] #text(fill: line-color)[/] #box[Fantasy 2] #text(fill: line-color)[/] #box[History 1] #text(fill: line-color)[/] #box[Mystery 1]]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.10")[2025年中国的喜剧电影有哪些] <sql-4.10>

#qcode(```
SELECT d.mid,d.title,d.yr FROM p2.display d WHERE d.yr = 2025
  AND EXISTS (SELECT FROM p2.produced z
              WHERE z.mid=d.mid AND z.country='China')
  AND EXISTS (SELECT FROM p2.classified g
              WHERE g.mid=d.mid AND g.label='Comedy')
ORDER BY d.yr,d.mid;
```)

#qaout[#box[10306#h(0.167em) 唐探1900 (2025)]]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.11")[2012年美国科幻电影有多少部] <sql-4.11>

#qcode(```
SELECT count(*) AS total FROM p2.display d WHERE d.yr = 2012
  AND EXISTS (SELECT FROM p2.produced z
              WHERE z.mid=d.mid AND z.country='United States')
  AND EXISTS (SELECT FROM p2.classified g
              WHERE g.mid=d.mid AND g.label='Science Fiction');
```)

#qaout[#raw("total") $=17$]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.12")[按国家统计2017年电影数量前5名] <sql-4.12>

#qcode(```
SELECT j.country AS bucket,count(DISTINCT d.mid) AS total FROM p2.display d
JOIN p2.produced j USING(mid) WHERE d.yr = 2017
GROUP BY 1 ORDER BY total DESC,bucket LIMIT 5;
```)

#qaout[#box[United States 80] #text(fill: line-color)[/] #box[India 50] #text(fill: line-color)[/] #box[Japan 22] #text(fill: line-color)[/] #box[South Korea 21] #text(fill: line-color)[/] #box[China 15]]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.13")[2010年至2015年冯小刚导演的电影有哪些] <sql-4.13>

#qcode(```
SELECT d.mid,d.title,d.yr FROM p2.display d
WHERE d.yr BETWEEN 2010 AND 2015
  AND EXISTS (SELECT FROM p2.credit c JOIN p2.person_alias a USING(pid)
              WHERE c.mid=d.mid AND c.role='D' AND a.name='冯小刚')
ORDER BY d.yr,d.mid;
```)

#qaout[#box[7156#h(0.167em) 非诚勿扰2 (2010)] #text(fill: line-color)[/] #box[9089#h(0.167em) 唐山大地震 (2010)] #text(fill: line-color)[/] #box[9014#h(0.167em) 一九四二 (2012)] #text(fill: line-color)[/] #box[976#h(0.167em) 私人订制 (2013)]]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.14")[2000年以前中国剧情电影有多少部] <sql-4.14>

#qcode(```
SELECT count(*) AS total FROM p2.display d WHERE d.yr < 2000
  AND EXISTS (SELECT FROM p2.produced z
              WHERE z.mid=d.mid AND z.country='China')
  AND EXISTS (SELECT FROM p2.classified g
              WHERE g.mid=d.mid AND g.label='Drama');
```)

#qaout[#raw("total") $=48$]
]

#sources([附录 A#h(1em) SQL 查询与执行记录], ("nlq/engine.sql", "nlq/run.psql", "evidence/qa4/actors.csv", "evidence/qa4/boundaries.csv"))
== 人物别名、改写问句与年份边界
#note[以下使用 #raw("qa4.people") 的查询依赖 #raw("nlq/engine.sql") 创建的别名视图。]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.15")[查找没有中文别名的葛优出演记录] <sql-4.15>
#qcode(```
SELECT p.pid, p.display_name, d.mid, d.title, d.yr
FROM p2.person p JOIN p2.credit c USING (pid)
JOIN p2.display d USING (mid)
WHERE c.role = 'A' AND p.display_name IN ('Ge You','You Ge')
  AND NOT EXISTS (SELECT FROM p2.person_alias a
                  WHERE a.pid=p.pid AND a.name='葛优');
```)
#qaout[#raw("w9605.3")，Ge You，9605《決戰食神》（2017）。]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.16")[补全别名后重查第 7 题] <sql-4.16>
#qcode(```
SELECT d.mid,d.title,d.yr FROM p2.display d
WHERE EXISTS (SELECT FROM p2.credit c JOIN qa4.people a USING(pid)
              WHERE c.mid=d.mid AND c.role='A' AND a.name='葛优')
ORDER BY d.yr,d.mid;
```)
#qaout[原有九部电影加《決戰食神》，共十部。]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.17")[把“导演”改成“掌镜”，复核第 2 题] <sql-4.17>
#qcode(```
SELECT d.mid,d.title,d.yr FROM p2.display d
WHERE EXISTS (SELECT FROM p2.credit c JOIN qa4.people a USING(pid)
              WHERE c.mid=d.mid AND c.role='A' AND a.name='葛优')
  AND EXISTS (SELECT FROM p2.credit c JOIN qa4.people a USING(pid)
              WHERE c.mid=d.mid AND c.role='D' AND a.name='冯小刚')
ORDER BY d.yr,d.mid;
```)
#qaout[《天下无贼》《非诚勿扰》《私人订制》。]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.18")[替换年份与比较符，检验条件解析] <sql-4.18>
#qcode(```
SELECT d.yr,count(*) AS total FROM p2.display d
WHERE d.yr IN (2012,2013)
  AND EXISTS (SELECT FROM p2.produced z
              WHERE z.mid=d.mid AND z.country='United States')
  AND EXISTS (SELECT FROM p2.classified g
              WHERE g.mid=d.mid AND g.label='Science Fiction')
GROUP BY d.yr ORDER BY d.yr;

SELECT count(*) FILTER (WHERE yr<2000) AS before_year,
       count(*) FILTER (WHERE yr<=2000) AS through_year,
       count(*) FILTER (WHERE yr=2000) AS in_year,
       count(*) FILTER (WHERE yr>2000) AS after_year,
       count(*) FILTER (WHERE yr>=2000) AS since_year,
       count(*) AS total
FROM p2.display d
WHERE EXISTS (SELECT FROM p2.produced z WHERE z.mid=d.mid AND z.country='China')
  AND EXISTS (SELECT FROM p2.classified g WHERE g.mid=d.mid AND g.label='Drama');
```)
#qaout[2012 和 2013 年分别为 17、18 部。六种年份条件依次得到 48、52、4、94、98、146 部。]
]

#sources([附录 A#h(1em) SQL 查询与执行记录], ("nlq/run.psql", "nlq/order.psql", "nlq/qwen.psql", "nlq/qwen4.psql"))
== 模型评测、错例与分组查询
#note[标有脚本名的查询使用该脚本中的临时表，请在同一会话中执行。SQL 4.22 保留了模型漏掉国家条件的错误。]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.19")[按验证代价选择拒答门槛（run.psql）] <sql-4.19>
#qcode(```
SELECT DISTINCT ON (method) method,tau,wrong,miss,loss
FROM grid WHERE cost=0.25 ORDER BY method,loss,wrong,tau;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.20")[比较相同测试题上的规则与小模型（run.psql）] <sql-4.20>
#qcode(```
SELECT method,tau,replied,ok,wrong,miss,false_accept,correct,loss
FROM metrics WHERE split='test' AND mode='tuned'
  AND method IN ('legacy','cue','hybrid','pos','mean','set') ORDER BY loss;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.21")[按问句对统计两句都答对的次数（order.psql）] <sql-4.21>
#qcode(```
SELECT arch,stage,sum(hits) AS hits,count(*) FILTER (WHERE hits=2) AS both_ok
FROM (SELECT arch,stage,pair,count(*) FILTER (WHERE ok) AS hits
      FROM trial GROUP BY arch,stage,pair) s
GROUP BY arch,stage ORDER BY arch,stage;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.22")[第 122 题的错误查询，只检查了年份] <sql-4.22>
#qcode(```
SELECT count(*) AS total FROM p2.film d
WHERE d.yr >= 2020 AND d.yr <= 2020;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.23")[第 64 题的空结果，年份、国家和类型均已检查] <sql-4.23>
#qcode(```
SELECT d.mid,d.title,d.yr FROM p2.display d WHERE d.yr=2025
  AND EXISTS (SELECT FROM p2.produced z WHERE z.mid=d.mid AND z.country='China')
  AND EXISTS (SELECT FROM p2.classified g WHERE g.mid=d.mid AND g.label='Horror')
ORDER BY d.yr,d.mid;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.24")[对照 Qwen3 的操作选择和年份上限（qwen.psql）] <sql-4.24>
#qcode(```
SELECT method,predicted,count(*) AS n FROM scored
WHERE split='test' AND method IN ('qzero','qfew','qvote')
GROUP BY method,predicted ORDER BY method,n DESC;
SELECT method,tau,ok,wrong,miss,correct,model_intent,exact_plan,loss
FROM metrics WHERE method LIKE 'q%' AND split='test' AND mode='tuned'
ORDER BY loss;
SELECT id,hi,op,n FROM intervention ORDER BY id,hi,op;
```)
]

#pagebreak(weak:true)
#sources([附录 A#h(1em) SQL 查询与执行记录], ("nlq/knowledge_search.sql", "nlq/knowledge_rank.sql", "nlq/knowledge.psql", "nlq/qwen4.psql", "nlq/qwen4_probe.psql"))
== Qwen3 知识检索与 Qwen4 提示词实验
#note[以下均依赖对应脚本中的临时表。SQL 4.25 读取向量，4.26 和 4.27 可使用保存的近邻，4.28 至 4.31 对应 Qwen4 实验。]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.25")[按余弦距离检索五条例句（knowledge_search.sql）] <sql-4.25>
#qcode(```
SELECT r.id,r.q,r.probs,b.bid,b.example,b.op,b.dist
FROM requests r CROSS JOIN LATERAL (
  SELECT bid,example,op,v <=> r.v AS dist
  FROM bank ORDER BY dist,bid LIMIT 5
) b;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.26")[合并分类概率与近邻票数（knowledge_rank.sql）] <sql-4.26>
#qcode(```
CREATE TEMP TABLE kb_rank AS
WITH votes AS (
 SELECT id,op,count(*)/5.0 AS freq FROM neighbors GROUP BY id,op
), classes AS (
 SELECT id,key AS op,value::float8 AS prob
 FROM (SELECT DISTINCT id,probs FROM neighbors) t
 CROSS JOIN LATERAL jsonb_each_text(probs)
), blend AS (
 SELECT id,op,prob,w,(1-w)*prob+w*coalesce(freq,0) AS score
 FROM classes LEFT JOIN votes USING(id,op)
 CROSS JOIN (VALUES (0.00),(0.25),(0.50),(0.75),(1.00)) t(w)
)
SELECT *,row_number() OVER (PARTITION BY id,w ORDER BY score DESC,prob DESC,op) AS pos
FROM blend;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.27")[选择配置，再固定门槛对照检索效果（knowledge.psql）] <sql-4.27>
#qcode(```
SELECT * FROM kb_summary ORDER BY dev_loss,dev_wrong,method;
SELECT * FROM kb_control ORDER BY tau,method DESC;
-- 在同一门槛下，比较首选操作和是否通过门槛。hit 按门槛生效前的结果计算。
SELECT id,method,predicted,gate,stmt IS NOT NULL AND gate>=0.55 AS accepted,hit
FROM scored WHERE split='test' AND method IN ('kb0','form25')
  AND id IN (70,71,94,96) ORDER BY id,method;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.28")[核对 Qwen4 的答案、拒答来源和词序实验（qwen4.psql）] <sql-4.28>
#qcode(```
SELECT split,method,ok,wrong,miss,model_reject,rule_reject,correct
FROM summary ORDER BY split,method;
TABLE order_stats;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.29")[定位加入示例后正误改变的测试题（qwen4.psql）] <sql-4.29>
#qcode(```
SELECT a.id,a.question,a.letter AS no_example,b.letter AS eight_examples,b.correct
FROM scored a JOIN scored b USING(group_id,id)
WHERE a.split='test' AND a.method='qwen4' AND b.method='qwen4few'
  AND a.correct<>b.correct ORDER BY a.id;
```)
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.30")[第 90 题，按年份统计葛优与冯小刚的合作电影] <sql-4.30>
#qcode(```
SELECT d.yr AS bucket, count(DISTINCT d.mid) AS total
FROM p2.film d
WHERE EXISTS (SELECT FROM p2.credit c JOIN qa4.people a USING(pid)
              WHERE c.mid=d.mid AND c.role='A' AND a.name='葛优')
  AND EXISTS (SELECT FROM p2.credit c JOIN qa4.people a USING(pid)
              WHERE c.mid=d.mid AND c.role='D' AND a.name='冯小刚')
GROUP BY 1 ORDER BY bucket;
```)
#qaout[2004、2008 和 2013 年各一部。]
]

#block(breakable:false,above:6pt,below:2pt)[
#sql-title("4.31")[组合两项校验并核对逐题结果（qwen4_probe.psql 节选）] <sql-4.31>
#qcode(```
CREATE TEMP TABLE plans AS
 SELECT f.*,p.policy,
   pg_temp.checked_op(f.intent,demanded,unknown_region,p.check_op,p.check_region) AS op
 FROM features f CROSS JOIN (VALUES
    ('plain',false,false),('intent',true,false),('region',false,true),('both',true,true)
 ) p(policy,check_op,check_region);
-- 执行各组查询并按参考答案评分后，核对汇总和错题。
SELECT * FROM comparison WHERE split IN ('test','new') ORDER BY model,split,policy;
SELECT model,split,policy,id,question,intent,op,target FROM scored WHERE NOT correct
 AND policy IN ('plain','both') AND split IN ('test','new') ORDER BY model,split,policy,id;
```)
#qaout[原预测组按原系统、仅操作、仅地区和两项校验统计，分别答对 66、69、67 和 70 题。]
]
