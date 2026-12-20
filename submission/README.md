# FilmDB · Project 2

[中文报告](report.pdf)　[Typst 源文件](report-retest.typ)　[中文查询实验手册](support/nlq/README.md)

**用自己的数据试一遍**　[第 30 页](report.pdf#page=30) 演示如何查电影编号、修改个人喜恶并调节差评权重。[第 31 页](report.pdf#page=31) 演示如何输入中文问题、查看 SQL、切换模型并核对成绩。在 psql 中执行 `\i pg/try_recommend.sql` 即可运行[可编辑的推荐示例](support/pg/try_recommend.sql)。示例在事务结束时撤销临时反馈。

第 1 页为摘要、环境配置和入口索引，四项任务分别从第 2、4、6、16 页开始。第 28 页给出 Qwen4 原始成绩与复测对照。第 29 页说明完整实验、局限、资料来源与 AI 协助范围。第 32 至 38 页收录 SQL 与查询结果，正文与附录中的 SQL 编号可以双向跳转。

## 快速验收

### macOS

在仓库根目录打开终端。首次运行需安装 Homebrew，并通过 Git LFS 拉取完整向量。若使用 GitHub 下载的 ZIP，建议先用 `git clone` 获取仓库。

```bash
brew install git-lfs postgresql@18 pgvector
git lfs install --local
git lfs pull
cd submission/support
bash pg/open.sh pg/quick_check.psql
```

看到 `PASS | FilmDB tasks 1-4` 即通过。启动器使用私有 Unix 套接字，不监听 TCP 端口。退出后自动关闭数据库，数据保留在 `out/private-postgres/unix-cluster/`。若提示缺少 vector，请检查 pgvector 是否装到了 PostgreSQL 18 对应的扩展目录。

以下命令均在 `submission/support` 中执行。后文 Windows 命令中的 `.\pg\open.cmd -Files` 在 Mac 上换成 `bash pg/open.sh`，后面的脚本路径保持不变。进入 psql 后的 SQL 操作相同，输入 `\q` 退出再执行下一条终端命令。

```bash
bash pg/open.sh pg/try_recommend.sql
bash pg/open.sh
```

**可选的中文查询**　使用随附的小模型权重，只需在 Python 虚拟环境中安装 PyTorch。

```bash
python3 -m venv ~/.venvs/filmdb
source ~/.venvs/filmdb/bin/activate
python -m pip install torch
python -B nlq/film_device.py
python -B nlq/ask.py "中国最早的一部电影"
```

小模型、Qwen3 主干和新增剧情的 MPNet 编码依次检测 CUDA、Apple MPS、CPU。若遇到不兼容的 MPS 算子，可在单次命令前加 `FILMDB_DEVICE=cpu`，例如 `FILMDB_DEVICE=cpu python -B nlq/ask.py "中国电影有多少部"`。Qwen3 另需安装 [Python 依赖](support/requirements.txt) 并按[模型手册](support/nlq/README.md)下载权重。Qwen4 的设备由外部推理服务管理。

此入口用于随附数据的复现，不含 Windows 的 `-Raw`、`-ShowLogin` 及依赖 Windows 原始快照路径的实验。快速验收已在 Ubuntu 上通过，尚未在 macOS 实机验证。

### Windows

在 Windows 中安装 PostgreSQL 18 与 pgvector，把 PostgreSQL 的 bin 目录加入 PATH。在本说明所在目录打开 PowerShell，执行下列命令。请保留原目录结构，先在副本中运行。

```powershell
Set-Location -LiteralPath .\support
.\pg\open.cmd -Files pg/quick_check.psql
```

首次运行会创建独立数据库并导入两遍，随后显示《寒战》的相似电影、用户 −1 的推荐片单和中文问答结果。出现 `PASS | FilmDB tasks 1-4` 后自动关闭实验库。这组检查无需安装 Python 或下载模型。全库核验记录见 [11-audit.txt](evidence/11-audit.txt)。

| 任务 | 报告页码 | 实现与结果 |
|---|---|---|
| 1　数据库扩充 | 2–3 | [完整表结构、键与约束](support/sql/schema.sql) · [数据导入](support/sql/import.sql) · [导入记录](evidence/imports.csv) |
| 2　相似电影 | 4–5 | [p2.similar](support/sql/methods.sql) · [距离对照](support/pg/02_similar.sql) · [检索结果](evidence/similar.csv) |
| 3　个性化推荐 | 6–15 | [p2.recommend](support/sql/methods.sql) · [正负反馈](support/pg/03_recommend.sql) · [冷启动](support/pg/user_cold.psql) · [榜单](evidence/recommendations.csv) |
| 4　中文查询 | 16–28 | [lab.ask 与 14 道题](support/pg/10_qa.sql) · [查询引擎](support/nlq/engine.sql) · [模型与复测](support/nlq/README.md) |

建库总入口为 [00_import.psql](support/pg/00_import.psql)。它调用上述建表、导入和函数脚本，并创建评测用的 lab 表与视图。请通过启动器执行，脚本依赖 psql 的文件导入与路径变量。日常复核直接使用随附的表数据和向量，无需原始 FilmDB 转储。

## 1　启动独立实验库

如需交互查询，在本说明所在目录新开 PowerShell，执行以下命令。

```powershell
Get-Command psql.exe
Set-Location -LiteralPath .\support
.\pg\open.cmd
```

启动器只监听本机回环地址，使用独立的临时端口。首次运行会在 `support/out/` 建库并导入两次。它从同级的 `assignment4/` 读取原有剧情向量，使用 `support/study/ml-latest-small.zip` 中的 MovieLens 原始数据。该 ZIP 是研究输入，提交材料本身未打包。查看报告、运行主实验与复核问答分数均不需要下载大模型。

## 2　核对基础结果

出现 psql 提示符后逐行执行。

```sql
TABLE lab.import_history;
SELECT * FROM p2.similar(6208);
SELECT * FROM p2.recommend(-1);
\i pg/10_qa.sql
SELECT * FROM lab.ask('中国最早的一部电影');
SELECT * FROM lab.ask('葛优在冯小刚导演的哪些电影里出演过');
```

两次导入后均为 10,310 部电影、615 个账号、69,455 条反馈。两张电影榜单各有十部。两道指定题分别返回《难夫难妻》与三部合作片。第一版函数保留第 7 题的漏查记录，完整别名核验见报告第 4.1.4 节与附录 A.7。

## 3　重跑推荐实验

在同一个 psql 窗口中依次执行。主实验会对多组参数逐一排序，耗时取决于设备。

```sql
\i pg/main.psql
\i pg/verify.psql
\i pg/user_cold.psql
\i pg/08_slots.sql
\q
```

`verify.psql` 将重算的电影编号、顺序、命中数、低分数及 NDCG 与 `evidence/sql-slates.csv` 对照。预期只有 `same` 一行，包含 106,599 张榜单、1,065,990 个推荐位置。原始实验结果在 `evidence/`，本次结果在 `support/out/`。留位曲线的数据由 `evidence/06-review-slots.txt` 中两期的 q0 至 q3 行提取，保留原始精度，见 `evidence/retest-slots.csv`。留位脚本会建立实验表，在新库中运行一次即可。

## 4　复核自然语言查询

退出 psql 后仍在 `support` 目录中，分别运行以下六条命令。每条命令使用新会话，避免重复创建同名临时表。

```powershell
.\pg\open.cmd -Files nlq/run.psql
.\pg\open.cmd -Files nlq/order.psql
.\pg\open.cmd -Files nlq/qwen.psql
.\pg\open.cmd -Files nlq/knowledge.psql
.\pg\open.cmd -Files nlq/qwen4.psql
.\pg\open.cmd -Files nlq/qwen4_probe.psql
```

最后一条命令复核表 41、表 42 和图 20。原八示例系统答对 66/70 题，固定预测并补充操作和地区校验后，原题复测达到 70/70。汇总见 `out/q4-comparison.csv`，逐题结果见 `out/q4-decisions.csv`。

这些命令读取已保存的预测和近邻，再执行 SQL。要训练或现场推理，可按 [第四部分实验手册](support/nlq/README.md) 操作。附带小型 Transformer 与线性分类层权重。Qwen3 主干权重和 Qwen4 推理服务需另行配置。

## 5　选做实验所需的原始文件

- 全库核验、精确距离比较、HNSW 和参数重抽样的脚本顺序见第 29 页。索引的耗时和召回率受硬件、负载和建图影响。
- 重新从公开快照选片时，将 `TMDB_movie_dataset_v11.csv` 和 `wiki_movie_plots_deduped.csv` 放在 `C:/Users/Public/Documents/FilmDB-SQL-sources/`。所需的两份 Assignment 4 匹配表已随附。从 `support` 执行 `.\pg\open.cmd -Raw`，在 psql 中运行 `\i pg/12_reselect.psql`。
- 排除同系列电影的实验另需把 `movies_metadata.csv` 放在上述公开快照目录中，完成主实验后再运行 `\i pg/08_series.psql`。这些额外快照未随附，数据来源见第 29 页，已有文件的校验值见 `support/evidence/sources.json`。

## 6　重新生成报告

在本说明所在目录用 Typst 编译 `report-retest.typ`。保留 `evidence/` 和 `support/data/` 的相对位置。排版使用 Noto Serif SC、Noto Sans SC、Libertinus Serif 及 Consolas。可用 `typst compile report-retest.typ preview.pdf` 输出预览。

## 7　Python 源码与模型

下表列出模型文件及运行条件。SQL 复核直接读取留存的预测和近邻，并重新执行数据库查询。现场推理及重训步骤见 [实验手册](support/nlq/README.md)，可选 Python 环境见 [requirements.txt](support/requirements.txt)。

| 内容 | 随附文件与复现方式 |
|---|---|
| 数据准备与 MPNet | [prepare.py](support/prepare.py) 从原始转储和快照筛选电影。[原有电影编码](assignment4/embed_movies.py) 和 [新增电影编码](support/encode.py) 使用相同版本的 MPNet。已提供全部向量和 [编码参数](support/evidence/encoder.json)。仅重新编码时需要模型，新片脚本要求本地缓存。 |
| 小型 Transformer | [训练和推理](support/nlq/model.py) · [权重目录](support/nlq/weights)。包含三种结构、每种三个随机种子的 9 份权重，默认使用带位置编码的模型。 |
| Qwen3-0.6B | [分类层训练](support/nlq/probe.py) · [知识检索](support/nlq/knowledge_vectors.py)。随附 qmean.pt 和 qlast.pt 两份分类层、例句和近邻。仅现场推理或重训需要另取约 1.52 GB 主干文件。从 support 执行 `python -B nlq/fetch_qwen.py`，使用 [官方固定版本](https://huggingface.co/Qwen/Qwen3-0.6B/tree/c1899de289a04d12100db370d81485cdf75e47ca)，校验权重与分词器后存入报告目录下的 build/Qwen3-0.6B。 |
| Qwen4-35B-A3B | [零示例](support/nlq/qwen4-prompt-zero.txt) · [八示例](support/nlq/qwen4-prompt-eight.txt) · [补充条件与优先级](support/nlq/qwen4-contract.txt)。前两份替换 `{question}`，第三份按 [调用脚本](support/nlq/qwen4_probe.py) 追加问句和答案前缀。温度 0，关闭思考，最多生成一个词元。随附操作预测、[SQL 校验](support/nlq/qwen4_guard.psql) 和 [逐题结果](evidence/qa4/q4-decisions.csv)，未附大模型权重。 |

在报告目录运行以下独立核对。第一行复核用户冷启动，第二行用 NumPy 复核 887,400 个推荐位置，第三至五行复核原始选参和距离对照。建议使用副本，第二行会写入核对结果。

```powershell
python -B support/study/check_user_cold.py
python -B support/study/crosscheck.py --a4 assignment4
python -B support/study/compare.py --check
python -B support/study/distance_compare.py --check
python -B support/study/distance_case.py --check
```

早期独立实验的脚本与快照保留在 support/study。若要运行依赖二进制向量缓存的脚本，先在报告目录执行 `python -B support/snapshot.py --a4 assignment4`。从头运行 prepare.py 还需要课程原始 filmdb(1).sql 和第 5 节的两份公开快照，需用 --filmdb、--sources 和 --a4 指定输入。请在独立副本中操作，避免覆盖报告数据。

## 8　来源与提交说明

数据来源、实验限制和 AI 协助见报告第 29 页及各节。OpenAI Codex 还协助了六条英文简介改写、报告起草与修改、脚本整理及复核。MovieLens 数据遵循 [原始使用条件](support/study/MovieLens-README.txt)，参见 Harper 与 Konstan（2015）的 [MovieLens 数据集说明](https://doi.org/10.1145/2827872)。

[文件清单](MANIFEST.csv) 列出除清单自身外的文件、字节数和 SHA-256。请保留 report.pdf 与配套目录的相对路径，逐文件提交，不要将整个项目压缩成单个文件。运行后生成的 support/out、support/logs 和 build 仅供本地使用，含实验库、凭据或外部模型，请勿随报告分发。

