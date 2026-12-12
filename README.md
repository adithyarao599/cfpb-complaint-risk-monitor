# Consumer Complaint Risk Monitor

> **Status: work in progress.** This README is a skeleton; sections marked *TODO* are filled in as each part is built.

A portfolio project built on the public [CFPB Consumer Complaint Database](https://www.consumerfinance.gov/data-research/consumer-complaints/).
It asks one question: **which financial products, issues and companies show rising complaint volume, weak response quality or unusual spikes, and how should a risk or compliance team prioritise them?**

## Data

- Source: CFPB Consumer Complaint Database Open Data API (public domain, CC0).
- Slice: complaints **received 2024-01-01 to 2026-11-30**, downloaded 2026-12-12: **15,123,045 rows**. All 35 months reconcile exactly with the API's own counts.
- Structured fields only. The CFPB no longer publishes complaint narratives, so there is no text analysis.
- State names and populations come from official U.S. Census Bureau files (state code list and Vintage 2025 population estimates), built by `ingestion/fetch_census.py`, which checks the states sum to the published U.S. total.
- All complaint data is real; nothing is simulated. Two small pieces are typed by hand and labelled as such: the short product labels in `dbt_project/seeds/product_groups.csv` (11 rows) and the names of five postal codes Census does not list (AA, AE, AP, FM, PW) in `dim_state`.
- Field details: [docs/DATA_DICTIONARY.md](docs/DATA_DICTIONARY.md).

## Key findings

*TODO: added in Session 5. Every finding is backed by a saved query.*

## Pipeline

*TODO: diagram.* CFPB API → Python ingestion → PostgreSQL `raw` → dbt `staging` → dbt `marts` → Power BI.

## How to run

Requires Docker Desktop and Python 3.13 on Windows (PowerShell).

```powershell
copy .env.example .env                       # then set your own POSTGRES_PASSWORD
docker compose up -d                         # Postgres 16 on localhost:5433
python -m venv .venv
.venv\Scripts\python -m pip install -r requirements.txt
.venv\Scripts\python -m ingestion.fetch      # ~1,065 daily API downloads, about 4 hours, resumable
.venv\Scripts\python -m ingestion.load       # COPY + upsert into raw.complaints, about 4 minutes
.venv\Scripts\python -m ingestion.checks --reconcile   # row-count, missing-value and API checks
.venv\Scripts\python -m unittest discover -s ingestion/tests -t .
.venv\Scripts\python -m ingestion.fetch_census   # optional: rebuild the committed Census seed
.\scripts\dbt.ps1 source freshness                # warn if raw data is over 35 days old
.\scripts\dbt.ps1 build                           # seeds, models and all tests, about 2 minutes
```

`scripts/dbt.ps1` loads `.env` into the environment and runs dbt from `dbt_project/`; `profiles.yml` holds no secrets.

## Tech stack

PostgreSQL 16 (Docker), dbt (dbt-postgres), Python (requests, pandas, psycopg, matplotlib), Power BI Desktop.

## Limitations

*TODO: complaints are not a statistical sample; volume depends on company size; narratives removed by the CFPB; credit reporting dominates volume; thresholds are judgement calls.*

## How this was built

Built by Adithya Rao with help from Claude Code (an AI coding assistant). Commits co-authored with Claude carry a `Co-Authored-By` trailer.

## Licence

Code: MIT (see [LICENSE](LICENSE)). Data: CFPB, public domain.
