# 第四部分实验手册

macOS 请先按[启动说明](../../README.md#macos)配置环境，再从第 2 步开始。下文的 Windows PowerShell 命令请一次执行一组。想对比小模型和 Qwen，做第 1、2 步即可。复核第 4.1 至 4.3 节，继续到第 5 步。第 6、7 步可选。第 8 步复核 Qwen4 原始成绩，第 9 步复核 SQL 校验后的成绩。

## 1　进入实验目录

```powershell
Set-Location -LiteralPath .\support
$env:PYTHONIOENCODING = 'utf-8'
Get-Command psql.exe
python -B nlq/film_device.py
```

本机使用 Python 3.14.7、PyTorch 2.15.0、PostgreSQL 18.6 和 pgvector 0.8.7。第二行设置输出编码。最后一行显示当前设备，自动选择顺序为 CUDA、Apple MPS、CPU。运行第 3 至 5 步中的 SQL 可直接使用预存分数，无需显卡和 PyTorch。

`ask.py` 在 Windows 上调用 `pg/open.cmd`，在 macOS 上调用 `bash pg/open.sh`。请先用 `\q` 退出此前由这个目录打开的 psql。首次启动会导入数据，沿用原项目的 `..\assignment4\movie_vectors_mpnet768.csv` 和 `study/ml-latest-small.zip`。不要把新命令粘到 psql 窗口。实际运行结果写入 `support/out`。不要将数据库目录、密钥或日志作为报告附件。

## 2　试一次从中文到结果的完整查询

```powershell
python -B nlq/ask.py "中国最早的一部电影" "冯小刚掌镜、葛优参演的片子能报下名字吗" "葛优出演的电影有哪些"
```

先看执行操作和筛选条件，再看 SQL 及返回行。应得到《难夫难妻》、三部合作电影、十部葛优出演的电影。第 7 题旧接口只有九部，新增的《決戰食神》见 `../evidence/qa4/actors.csv`。可以换成自己的问句。一次传多题只启动一次数据库，默认每题显示前 12 行，可用 `--limit 30` 修改。完整结果保存在 `out/qa4-demo-out.csv`，下次查询覆盖。

```powershell
python -B nlq/ask.py "2025年中国恐怖片，能列出名字吗" "2025年中国动画电影的票房有多少"
python -B nlq/ask.py --mode cue "冯小刚掌镜、葛优参演的片子能报下名字吗"
```

第一条应当依次返回空数组和拒答。第二条用关键词判断同一句改写，观察为什么规则没有识别出列片名。演示入口默认读取 `nlq/policy.csv` 里的验证集选择，加载 3 份带位置模型权重，计算三者的平均概率。可指定 `--mode mean`、`set`、`pos`、`cue` 或 `hybrid`。前面三种分别表示字符均值、无位置和带位置模型。

这里只覆盖 `engine.sql` 中列出的固定国家、电影类型和人物角色。最多识别一个国家、一种类型、一位演员和一位导演。未识别的限定词可能被忽略。例如“巴西2020年的电影一共多少部”只提取了年份。不能据此将输出写成巴西影片数量。

### 复现图 13 和图 14（可选）

在 `support` 目录运行以下命令，用已有权重比较“中国电影有哪些”和“中国电影有多少部”。这一步只用 CPU，不需要启动数据库或重新训练。

```powershell
python -B nlq/attention.py
Get-Content -Raw -Encoding UTF8 out/qa4-attention.json
```

图 13 对应 `attention`。四行分别是种子 17 的模型在第二层中四个头的句首注意力，列顺序见 `tokens`。图 14 对应 `probabilities`，取三个带位置编码模型的平均概率。报告读取的快照在 `../evidence/qa4/attention.json`，重新运行不会覆盖它。

### 换成现成的 Qwen3-0.6B

现场推理需要将权重保存到 `build/Qwen3-0.6B`。下载方法见下文，使用预存结果时无需下载。保持在 `support`，用同一组问句分别试默认模型和 Qwen。

```powershell
python -B nlq/ask.py "2025年国产片加起来有几部" "葛优在冯小刚导演的哪些电影里出演过"
python -B nlq/ask.py --mode qwen "2025年国产片加起来有几部" "葛优在冯小刚导演的哪些电影里出演过"
python -B nlq/ask.py --mode qwen "冯小刚掌镜、葛优参演的片子能报下名字吗"
```

默认小模型在第一个问题上拒答，第二个问题能列出三部电影。Qwen 均值方案查到 5 部国产电影，但会拒绝第二个问题。第三条把第二题换一种说法，能查到三部合作电影。先看识别的操作和条件，再看答案。

用 `--mode qwen` 调用验证集选中的方案。`qmean` 和 `qlast` 都冻结 Qwen，分别用词元均值和末词元训练分类层。`qzero`、`qfew`、`qvote` 分别使用无示例、八个示例、八次轮换的提示词。可以加 `--raw` 只关掉额外概率门槛。模型不能直接执行任意文本。第一次加载 PyTorch、Transformers 和权重会有等待时间，一条命令可以带多个问题。

## 3　重做主实验，找出阈值的依据

```powershell
.\pg\open.cmd -Files nlq/run.psql
Import-Csv out/qa4-choices.csv | Where-Object winner -eq 't' | Format-Table cost,method,tau,wrong,miss,loss
Import-Csv out/qa4-metrics.csv | Where-Object { $_.split -eq 'test' -and $_.mode -eq 'tuned' -and $_.method -in 'legacy','cue','mean','set','pos','hybrid' } | Format-Table method,tau,replied,ok,wrong,miss,correct,loss
```

先看验证集，再打开测试集。`cases.txt` 中 1 至 14 是回归题，15 至 56 是验证题，57 至 126 是测试题。`gold.csv` 由原始 CSV 独立生成。`scores.csv` 保存三类模型每个种子与概率平均后的前两名预测。SQL 对相同的操作和条件只执行一次，再按阈值决定是否采纳执行结果。评分比较完整有序结果。交互查询会在执行前决定是否拒答。

- 看第 4.2.3 节时，在 `out/qa4-grid.csv` 中筛选 `method=pos` 和 `cost=0.25`。验证集的错答数加 0.25 倍漏答数在 0.55 处最小，等于 1.25。代价系数是一项假设。相同总代价优先少错答、低阈值。跨方法并列时依次优先 cue、mean、set、pos、hybrid。
- 看第 4.2.4 节时，`ok` 是可答题中答对的数量。`correct` 另计正确拒答。默认模型应为 47 和 60。`raw` 关闭额外概率门槛，仍保留拒答类别和条件检查。`tuned` 用验证集确定的阈值。
- 检查第 4.2.6 节的错误。以下命令逐题显示操作、已识别条件和生成的 SQL。

```powershell
Import-Csv out/qa4-results.csv -Encoding UTF8 | Where-Object { $_.mode -eq 'tuned' -and $_.method -eq 'pos' -and $_.id -in 63,79,122 } | Format-List question,target,model,probability,parsed,sql,first_row
```

## 4　只换词序，观察答案是否跟着变

```powershell
.\pg\open.cmd -Files nlq/order.psql
python -B nlq/ask.py --mode scope "葛优出演的电影不按年份，请按类型统计数量" "葛优出演的电影不按类型，请按年份统计数量"
```

第一条读取 `order-scores.csv`，对 24 对问题重跑 8 种配置。比较 `out/qa4-order.csv` 中单句正确数 `hits` 和两句都对的对数 `both_ok`。带位置的配对训练结果为 21 句、9 对。第二条专门解析有两个不同维度且恰有一个“不按”的问题，应分别返回 8 行和 9 行。该规则来自追加诊断，单独运行。

## 5　检验参考答案和演示入口

```powershell
python -B nlq/audit.py
python -B nlq/check_cli.py
```

先完成第 3、4 步。第一条用标准库核对旧结果、逐题评分和配对比较，结尾应显示 PASS。第二条用本地权重重新推理所有 126 题，再增加 8 道年份检查。预期显示 126 / 126 及 8 / 8，说明现场推理与批量执行一致。核对年份时应有 48 + 4 + 94 = 146。`../evidence/qa4/` 保存报告使用的快照，`out/` 保存本次运行结果。

### 复核第 4.3.1 和 4.3.2 节的 Qwen 结果

```powershell
.\pg\open.cmd -Files nlq/qwen.psql
python -B nlq/audit.py --qwen
python -B nlq/check_cli.py --qwen
Import-Csv out/qa4-qwen-bounds.csv -Encoding UTF8 | Format-Table id,hi,op,n
```

第一条用预存预测执行五种 Qwen 方案，导出 `out/qa4-qwen-metrics.csv` 和逐题结果。第二条从原始表复核第 63 题，原上下界都为 2012 时同为 3 行，把上界放宽到 2013 后变为 3 行和 7 行。第三条重新加载权重，逐题比较 126 个回答或拒答，需安装 PyTorch 和 Transformers。第四条查看两种操作的行数。

### 第 4.3.3 与 4.3.4 节，Qwen3 例句检索

从 `support` 目录执行。只查论文数字时，执行第一步即可。

1. 使用已保存的近邻重跑 PostgreSQL 评测。无需加载模型。

```powershell
.\pg\open.cmd -Files nlq/knowledge.psql
Import-Csv out/qa4-kb-summary.csv | Format-Table
Import-Csv out/qa4-kb-results.csv | Where-Object id -eq 94 | Format-Table method,predicted,confidence,accepted,correct
```

`kb0` 只用原分类层，`kb25` 让完整例句占 25%，`form25` 让去掉筛选条件后的问法占 25%。看 `selected=t` 的行。验证集选中的 `form25` 门槛为 0，测试集正确处理 59 题。比较 `out/qa4-kb-metrics.csv` 中同为 `raw` 的 `kb0` 和 `form25`，两组总正确均为 59，选对操作从 44 题增至 45 题。题号 94 是空结果，操作不同仍可能查到同一答案。

   复核第 4.3.4 节时，打开 `out/qa4-kb-control.csv`，同一门槛下比较 `kb0` 与 `form25`。门槛为 0 时两组总正确均为 59。门槛为 0.55 时两组总正确均为 58，错答从 10 降至 8，漏答从 2 增至 4，总代价从 10.50 降至 9.00。这是测试集上的事后对照，不用于重选门槛。

2. 要亲自建库，先生成向量，再让 pgvector 检索。用第 7 步的模型权重和 `weights/qmean.pt`，无需训练分类层。

```powershell
python -B nlq/knowledge_vectors.py
.\pg\open.cmd -Files nlq/knowledge_live.psql
```

检查 `out/qa4-kb-neighbors.csv` 和 `out/qa4-kb-masked.csv`，每份有 126 × 5 条近邻。报告使用逐题编码，避免改变同批问句影响 BF16 计算。库内例句按 16 句一批编码。`nlq/knowledge-*.csv` 保存报告快照，以上命令只更新 `out/`。

3. 现场查询用验证集选定的问法库。首次使用先完成第 2 步。命令会列出近邻、操作、条件、SQL 与答案。

```powershell
python -B nlq/ask.py --mode qkb "数一下日本2017年的动画电影" "德国动作电影从2015到2017年每年几部"
```

第 70 题应返回 8 部，第 94 题应按年份分组并返回空数组。`--mode qwen` 仍使用原来的分类层，`--mode qkb` 使用知识增强。

## 6　选做，重新训练或改模型

以下命令在单独的 `nlq-trial` 目录工作，保留原权重。第一次执行时使用一个未占用的目录名。`reference.py` 读取 `../evidence/questions.csv` 检查历史结果。打印 `original differs: 7 10` 是第 7 题的已知差异。

```powershell
if (Test-Path .\nlq-trial) { throw '请为下一次实验改用一个新目录名' }
Copy-Item -LiteralPath .\nlq -Destination .\nlq-trial -Recurse
python -B nlq-trial/reference.py
python -B nlq-trial/model.py --train
python -B nlq-trial/order.py
```

`model.py --train` 训练 3 种结构各 3 个种子，写入 `nlq-trial/weights` 和 `nlq-trial/scores.csv`。去掉 `--train` 则仅用已有权重重新推理。`order.py` 从各自的检查点继续训练，生成追加实验分数，不替换主模型。处理器和软件版本可能造成浮点差异。

用复制目录中的输入重新评分。下面只改实验副本的 CSV 路径，并让新结果使用 `trial-` 前缀。

```powershell
foreach ($name in 'run.psql','order.psql') {
    $file = Join-Path '.\nlq-trial' $name
    $sql = [IO.File]::ReadAllText((Resolve-Path $file).Path)
    $sql = $sql.Replace("FROM 'nlq/","FROM 'nlq-trial/").Replace("TO 'out/qa4-","TO 'out/trial-")
    [IO.File]::WriteAllText((Resolve-Path $file).Path,$sql,[Text.UTF8Encoding]::new($false))
    .\pg\open.cmd -Files "nlq-trial/$name"
    if ($LASTEXITCODE) { throw '请检查上方报错' }
}
Copy-Item out/trial-policy.csv nlq-trial/policy.csv
python -B nlq-trial/ask.py "中国最早的一部电影"
```

比较 `out/trial-metrics.csv` 和 `out/qa4-metrics.csv`。只根据新验证集选择参数。反复阅读同一批错题后设计的新规则，应另列为追加实验。

实测第二次从头训练的 126 个默认回答与原记录逐题一致，测试集汇总也一致。单独看带位置模型的种子 17，关闭阈值时验证集答对的可答题数从 29 变为 28。重新训练并不保证每个浮点数相同。

## 7　选做，在新电脑上下载 Qwen 或重训分类层

只复核报告时无需下载。本机使用 PyTorch 2.15.0、Transformers 4.57.6、requests 和 safetensors。新电脑缺少权重时，在 `support` 执行下列命令。固定使用 [Qwen 官方版本 c1899de](https://huggingface.co/Qwen/Qwen3-0.6B/tree/c1899de289a04d12100db370d81485cdf75e47ca)。下载约 1.52 GB，校验权重和分词器 SHA-256，已有合格文件会跳过。

```powershell
python -B nlq/fetch_qwen.py
```

若要重新计算实验，在第 6 步建好的副本中操作。先确认 `nlq-trial/weights/model.json` 的训练集哈希与原记录相同，保证对比使用相同的训练问句。

```powershell
python -B nlq-trial/qwen.py
python -B nlq-trial/probe.py --train
```

前者写入 `qwen-scores.csv` 和各轮预测，后者从训练问句提取特征，重新训练两个分类层并生成 `probe-scores.csv`。不加 `--train` 会直接加载现有分类层。以下命令沿用副本的 `run.psql`，把新增文件单独导出为 `trial-qwen-`。

```powershell
$file = (Resolve-Path '.\nlq-trial\qwen.psql').Path
$sql = [IO.File]::ReadAllText($file)
$sql = $sql.Replace("FROM 'nlq/","FROM 'nlq-trial/").Replace("TO 'out/qa4-","TO 'out/trial-")
[IO.File]::WriteAllText($file,$sql,[Text.UTF8Encoding]::new($false))
.\pg\open.cmd -Files nlq-trial/qwen.psql
Copy-Item out/trial-qwen-policy.csv nlq-trial/qwen-policy.csv
```

本机用 GPU 的 BF16 推理。不同设备或批量可能略微改变概率。`../evidence/qa4` 中的报告快照固定为原来的批量和权重。提交实验材料时保留 `nlq` 及其权重和分数，大模型可按上述脚本从官方仓库重新下载。

## 8　第 4.4 节，Qwen4-35B-A3B 提示词工程

仍在 `support` 中操作。前面 `--mode qwen` 对应 Qwen3-0.6B，下面的 `qwen4` 和 `qwen4few` 调用另一套本地服务。

**只复核报告数字**　退出其他实验库会话，执行下面一行。它读取 `nlq/qwen4-zero.csv` 和 `nlq/qwen4-few.csv`，对两组预测重新生成并执行 SQL，无需启动大模型。

```powershell
.\pg\open.cmd -Files nlq/qwen4.psql
```

**现场对比**　双击 `D:\AI\Qwen4-Basalt\启动 Qwen4.cmd`，等待服务启动。使用同一句话观察“列片名”和“按年份分组”的差别。

```powershell
python -B nlq/ask.py --mode qwen4 "逐年数一数冯小刚执导且葛优出演的作品"
python -B nlq/ask.py --mode qwen4few "逐年数一数冯小刚执导且葛优出演的作品"
```

**完整重跑**　两次各请求 174 题，按顺序执行。程序会续跑 `out` 里的已有记录。若显示 Already complete 并希望重新推理，请先把 `out/qa4-qwen4-live.csv` 和 `out/qa4-qwen4-few-live.csv` 改名留存。报告使用的两份 `nlq` 快照保持不动。

```powershell
python -B nlq/qwen4.py
python -B nlq/qwen4.py --few
.\pg\open.cmd -Files nlq/qwen4-live.psql
```

在 `out/qa4-qwen4-metrics.csv` 中看 `test` 行的 `correct`，本次为 64 和 66。`model_reject` 与 `rule_reject` 分别统计应拒答题中模型主动拒答和规则拦截的次数。`out/qa4-qwen4-order.csv` 的 `both_correct` 是两句都正确的对数。`out/qa4-qwen4-results.csv` 保存实际条件、SQL、结果和每题耗时。按 `split` 和 `id` 一起定位，词序题单独从 1 编号。

本机模型文件为 `Qwen4-35B-A3B-NVFP4.basalt`，别名 `qwen4`。默认连接 `127.0.0.1:18080`，其他本地端口可用环境变量 `FILMDB_BASALT_PORT` 指定。推理用温度 0、`reasoning_effort=none`、`max_tokens=1`，不使用前题上下文。计时包含本机 HTTP 往返，不含加载和数据库执行。实验结束后双击 `停止 Qwen4.cmd` 释放显存。

## 9　第 4.4.3 节，复核原始成绩与 SQL 校验后的成绩

**第一步，复核表 41、表 42 和图 20。** 在 `support` 目录的 PowerShell 中运行下列命令。使用留存预测，重建查询并逐题执行，无需启动模型。若当前在 psql 中，先用 `\q` 退出。

```powershell
.\pg\open.cmd -Files nlq/qwen4_probe.psql
Import-Csv out/q4-comparison.csv |
    Where-Object { $_.model -eq 'archived' -and $_.split -eq 'test' } |
    Format-Table policy,raw_intents,answers,refusals,correct,exact_plans
```

固定原始预测后，模型选项命中数 `raw_intents` 始终为 58。看 `correct` 一列，原系统 `plain` 为 66，仅操作校验 `intent` 为 69，仅地区校验 `region` 为 67，两项校验 `both` 为 70。满分包含 56 道可答题和 14 道正确拒答。规则参考过原题错例，70/70 是原题复测结果。

**第二步，查看哪道题被纠正。** 以下命令并列原操作、执行操作和目标操作。第 122 题的地区不受支持，校验后 `op` 为空，系统拒绝查询。

```powershell
Import-Csv out/q4-decisions.csv |
    Where-Object { $_.model -eq 'archived' -and $_.split -eq 'test' -and
        $_.id -in 73,86,100,122 -and $_.policy -in 'plain','both' } |
    Sort-Object id,policy |
    Format-Table id,policy,intent,unknown_region,op,target,correct
```

**第三步，现场演示（可选）。** 按第 8 步启动本地原版 Qwen4，保持别名 `qwen4`。以下命令使用同一版八示例提示词。第一行执行原流程，第二行启用两项校验。重点对照“模型判断”和“执行操作”。

```powershell
python -B nlq/ask.py --mode qwen4few "2010年及以前最后出品的韩国犯罪片" "巴西2020年的电影一共多少部"
python -B nlq/ask.py --mode qwen4checked "2010年及以前最后出品的韩国犯罪片" "巴西2020年的电影一共多少部"
```

**第四步，重跑两版提示词（可选）。** 在 Basalt 中加载原版模型。先由 `reference.py` 根据标注和电影数据生成 36 道补充题的参考答案，再分别运行八示例提示词和补充范围与优先级的提示词。每版各 210 题，含基础 14、验证 42、原测试 70、词序 48、补充 36。请求只包含提示词与问句。

```powershell
python -B nlq/qwen4_probe.py keys
python -B nlq/qwen4_probe.py eight
python -B nlq/qwen4_probe.py contract
.\pg\open.cmd -Files nlq/qwen4_probe_live.psql
Import-Csv out/q4-comparison.csv |
    Where-Object { $_.split -in 'test','new' -and $_.policy -in 'plain','both' } |
    Format-Table model,split,policy,n,raw_intents,answers,refusals,correct
```

`archived` 为原始记录，`eight` 为八示例重跑，`contract` 为补充范围与优先级的提示词，`cue` 为关键词对照。重跑时，`test` 和 `new` 两组的校验后成绩分别为 70/70、36/36（八示例）和 69/70、36/36（补充范围与优先级）。模型输出可能变化，固定记录见 `nlq/`，报告结果见 `../evidence/qa4/`。

脚本会续跑 `out/q4-eight.csv` 和 `out/q4-contract.csv`。若要从头推理，先把这两份输出改名留存。复核和重跑都会覆盖 `out/q4-comparison.csv` 和 `out/q4-decisions.csv`。地区对照表已随附，复核无需安装 Node.js。推理完成后可双击 `停止 Qwen4.cmd` 释放显存。
