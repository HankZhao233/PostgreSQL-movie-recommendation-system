// Generate labels for country/region recognition using Node's built-in ICU.
// Run from support. Each line contains ISO-style code, comma, Chinese short name.
const fs = require("node:fs")
const path = require("node:path")
const zh = new Intl.DisplayNames("zh-CN", {type:"region", style:"short", fallback:"none"})
const labels = []
for (let a=65; a<=90; ++a) for(let b=65; b<=90; ++b) {
    const code = String.fromCharCode(a,b)
    const name = zh.of(code)
    if (name && /^[\p{Script=Han}·（）()]{2,}$/u.test(name) && !["ZZ","XA","XB"].includes(code)) labels.push([code,name])
}
fs.writeFileSync(path.join(__dirname,"qwen4-regions.csv"),labels.map(r=>r.join(",")).join("\n")+"\n")
console.log(labels.length,process.versions.icu)
