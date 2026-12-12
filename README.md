# Consumer Complaint Risk Monitor

> **Status: work in progress.** This README is a skeleton; sections marked *TODO* are filled in as each part is built.

A portfolio project built on the public [CFPB Consumer Complaint Database](https://www.consumerfinance.gov/data-research/consumer-complaints/).
It asks one question: **which financial products, issues and companies show rising complaint volume, weak response quality or unusual spikes, and how should a risk or compliance team prioritise them?**

## Data

- Source: CFPB Consumer Complaint Database Open Data API (public domain, CC0).
- Slice: complaints **received 2024-01-01 to 2026-11-30**, downloaded 2026-12-12: **15,123,045 rows**. All 35 months reconcile exactly with the API's own counts.
- Structured fields only. The CFPB no longer publishes complaint narratives, so there is no text analysis.
- All data is real. Nothing is simulated or hand-entered.
- Field details: [docs/DATA_DICTIONARY.md](docs/DATA_DICTIONARY.md).

## Key findings

*TODO: added in Session 5. Every finding is backed by a saved query.*

## Pipeline

*TODO: diagram.* CFPB API → Python ingestion → PostgreSQL `raw` → dbt `staging` → dbt `marts` → Power BI.

## How to run

Requires Docker Desktop and Python 3.13 on Windows (PowerShell). *dbt steps are added in Session 3.*

```powershell
copy .env.example .env                       # then set your own POSTGRES_PASSWORD
docker compose up -d                         # Postgres 16 on localhost:5433
python -m venv .venv
.venv\Scripts\python -m pip install -r requirements.txt
.venv\Scripts\python -m ingestion.fetch      # ~1,065 daily API downloads, about 4 hours, resumable
.venv\Scripts\python -m ingestion.load       # COPY + upsert into raw.complaints, about 4 minutes
.venv\Scripts\python -m ingestion.checks --reconcile   # row-count, missing-value and API checks
.venv\Scripts\python -m unittest discover -s ingestion/tests -t .
```

## Tech stack

PostgreSQL 16 (Docker), dbt (dbt-postgres), Python (requests, pandas, psycopg, matplotlib), Power BI Desktop.

## Limitations

*TODO: complaints are not a statistical sample; volume depends on company size; narratives removed by the CFPB; credit reporting dominates volume; thresholds are judgement calls.*

## How this was built

Built by Adithya Rao with help from Claude Code (an AI coding assistant). Commits co-authored with Claude carry a `Co-Authored-By` trailer.

## Licence

Code: MIT (see [LICENSE](LICENSE)). Data: CFPB, public domain.
