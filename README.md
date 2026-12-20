# PostgreSQL-movie-recommendation-system

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

This is a PostgreSQL-based movie recommendation project with three core features: similarity-based movie recommendation inside PostgreSQL, intelligent personalized recommendations driven by user rating data, and natural-language movie recommendation powered by an LLM. The main purpose of this program is that this is a homework : )


The reason why I choose MIT licence is that this is cool

## Project 2 submission

[Read the report (PDF)](submission/report.pdf) · [Reproduce the experiments](submission/README.md) · [Browse the SQL schema](submission/support/sql/schema.sql) · [Model guide](submission/support/nlq/README.md)

The complete coursework submission is in [submission/](submission/). Install Git LFS before cloning to retrieve the original 141 MB movie vectors. If you already cloned the repository, run `git lfs pull` from the repository root.

## macOS quick start

From the repository root, run the following in Terminal with Homebrew installed. If you downloaded a ZIP containing a Git LFS pointer, clone the repository with Git LFS first.

```bash
brew install git-lfs postgresql@18 pgvector
git lfs install --local
git lfs pull
cd submission/support
bash pg/open.sh pg/quick_check.psql
```

Look for `PASS | FilmDB tasks 1-4`. The launcher uses a private Unix socket and stops PostgreSQL on exit. No running database service, Python or model download is needed for this check.

- **Task 3** — Run `bash pg/open.sh pg/try_recommend.sql` or start interactive SQL with `bash pg/open.sh`.
- **Task 4** — See [Python setup and Chinese queries](submission/README.md#macos). PyTorch automatically selects CUDA, Apple MPS or CPU. Use `FILMDB_DEVICE=cpu` to override it.

The bundled MovieLens dataset retains its [original terms](submission/support/study/MovieLens-README.txt). Third-party data and models remain subject to their respective terms.
