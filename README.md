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

Full detail and sources: [INSIGHTS.md](INSIGHTS.md). Every number comes from a saved query in `analysis/sql/` or the notebook.

1. **Credit reporting is 91.2% of 2026 complaints.** Total volume grew 40.9% (Jan–Nov 2026 vs 2025), but only 6.5% without credit reporting.
2. **A one-month surge in January 2025** (money transfer 1,731 → 49,743, mostly two companies) makes money transfer look 53.9% lower in 2026 than it really is.
3. **Student loan complaints are answered on time 65.6% of the time**, versus 90.8–99.9% for other products; two servicers account for 98.1% of the late responses.
4. **Credit card relief fell from 39.0% (2024) to 26.9%** (12 months to September 2026), and it fell inside seven of the eight largest issuers.
5. **Five issues spiked in November 2026 under three different detection methods**; the share-based method cut the January 2025 false-alarm burst from 62 flags to 11.

## Pipeline

CFPB API → Python ingestion → PostgreSQL `raw` → dbt `staging` → dbt `marts` → Power BI.

| Layer | Objects |
|---|---|
| raw | `raw.complaints` (15,123,045 rows, all text) |
| staging (views) | `stg_complaints`, seeds `census_states`, `product_groups` |
| marts: star schema (tables) | `fct_complaints` (one row per complaint), `dim_company`, `dim_product`, `dim_date`, `dim_state` |
| marts: risk (tables) | `mart_monthly_product`, `mart_company_scorecard`, `mart_emerging_issues`, `mart_state_rates` |

`dbt build` runs 113 tests. Full lineage diagram (generated from dbt's manifest): [docs/LINEAGE.md](docs/LINEAGE.md).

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
.\scripts\dbt.ps1 build                           # seeds, models and 113 tests, about 4 minutes
.\scripts\dbt.ps1 docs generate                   # then: .\scripts\dbt.ps1 docs serve
.venv\Scripts\python scripts/lineage_to_mermaid.py # refresh docs/LINEAGE.md
.venv\Scripts\jupyter-execute --inplace analysis/notebooks/01_early_warning_validation.ipynb
```

`scripts/dbt.ps1` loads `.env` into the environment and runs dbt from `dbt_project/`; `profiles.yml` holds no secrets.

## Analysis

- `analysis/sql/`: profiling, mart checks, a cohort (vintage) view, DENSE_RANK, running total, top-N per group, and the insight queries.
- `analysis/notebooks/01_early_warning_validation.ipynb`: recomputes the dbt z-scores in pandas, then compares them with median/MAD z-scores on counts and on share of product. Charts in `analysis/figures/`.

## Tech stack

PostgreSQL 16 (Docker), dbt (dbt-postgres), Python (requests, pandas, psycopg, matplotlib), Power BI Desktop.

## Limitations

- **Complaints are not a statistical sample.** They come from consumers who chose to complain to the CFPB, so they show where friction is reported, not how common a problem is.
- **Volume depends on company size and market share.** A big lender gets more complaints simply because it has more customers. The data has no customer counts, so the scorecard compares rates (timely, relief) within a product, not raw counts.
- **Credit reporting dominates:** 86.5% of 2024, 88.4% of 2025 and 91.2% of 2026 complaints, mostly about the three national credit bureaus. Every mart can be read without it.
- **No consumer ID.** We cannot tell many people from a few repeat filers or filing services. Some states reach several thousand credit reporting complaints per 100,000 residents a year, which this data alone cannot explain.
- **Recent outcomes are unsettled.** 18.3% of October and 49.2% of November 2026 complaints were still "In progress" when downloaded, so timely and relief rates stop at September 2026.
- **The CFPB no longer publishes narratives**, so there is no text analysis.
- **Thresholds are judgement calls:** 100 complaints to be ranked, z ≥ 2 and 50 complaints for an emerging issue, a 12-month baseline. They are variables in `dbt_project.yml`, with reasons in [docs/DECISIONS.md](docs/DECISIONS.md).
- **Emerging-issue flags burst when everything rises at once** (62 of 113 established issues in January 2025). A count-based z-score cannot separate a market-wide surge from an issue-specific one.
- **Populations are 2025 estimates** applied to a December 2025 to November 2026 window.

## What I would do next

- Add the share-of-product robust z-score to `mart_emerging_issues`, and flag only when count and share methods agree.
- Keep a dated snapshot of each monthly download, so outcomes can be tracked as "In progress" complaints close (a real vintage analysis instead of one snapshot).
- Normalise company volume by size (e.g. accounts or assets from public filings) so scorecards compare like with like.
- Schedule the monthly refresh and alert on the dbt freshness and test results.

## How this was built

Built by Adithya Rao with help from Claude Code (an AI coding assistant). Commits co-authored with Claude carry a `Co-Authored-By` trailer.

## Licence

Code: MIT (see [LICENSE](LICENSE)). Data: CFPB, public domain.
