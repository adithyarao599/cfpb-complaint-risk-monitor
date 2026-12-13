# Consumer Complaint Risk Monitor

An end-to-end analytics project on the public
[CFPB Consumer Complaint Database](https://www.consumerfinance.gov/data-research/consumer-complaints/).
It loads 15.1 million real complaints received from January 2024 to November
2026 into PostgreSQL. dbt models them into a star schema and four risk marts,
checked by 114 data tests. A three-page Power BI report answers one question:
**which financial products, issues and companies show rising complaint
volume, weak response quality or unusual spikes, and how should a risk or
compliance team prioritise them?** Complaints are what consumers chose to
report, not a sample of every experience, so the report points to where to
look, not to proven misconduct.

![Trends page of the Power BI report](docs/screenshots/01_trends.png)

## Key findings

Full detail, caveats and sources: [INSIGHTS.md](INSIGHTS.md). Every number
comes from a saved query in `analysis/sql/` or from the notebook.

1. **Credit reporting is 91.2% of 2026 complaints.** Total volume grew 40.9% (Jan–Nov 2026 vs the same months of 2025), but only 6.5% without credit reporting.
2. **A one-month surge in January 2025** (money transfer 1,731 → 49,743, mostly two companies) makes money transfer look 53.9% lower in 2026 than it really is.
3. **Student loan complaints are answered on time 65.6% of the time**, against 90.8–99.9% for other products. Two servicers account for 98.1% of the late responses.
4. **Credit card relief fell from 39.0% (2024) to 26.9%** (12 months to September 2026). It fell at seven of the eight largest issuers.
5. **Five issues spiked in November 2026 under all three detection methods.** Scoring an issue's share of its product, instead of its raw count, cut the January 2025 false-alarm burst from 62 flags to 11.

## Pipeline

```mermaid
flowchart LR
    api["CFPB Open Data API<br/>daily windows"] --> fetch["Python<br/>ingestion.fetch"]
    census["Census Bureau files"] --> seedpy["Python<br/>ingestion.fetch_census"]
    fetch --> raw[("PostgreSQL raw<br/>raw.complaints")]
    seedpy --> seed["dbt seed<br/>census_states"]
    raw --> stg["dbt staging<br/>stg_complaints (view)"]
    seed --> core
    stg --> core["dbt marts: star schema<br/>fct_complaints + 5 dims"]
    core --> risk["dbt marts: risk<br/>4 tables"]
    risk --> pbi["Power BI<br/>Import mode, 3 pages"]
```

| Layer | Objects |
|---|---|
| raw | `raw.complaints` (15,123,045 rows, all text, loaded idempotently by upsert on complaint ID) |
| staging (views) | `stg_complaints`; seeds `census_states`, `product_groups` |
| marts: star schema (tables) | `fct_complaints` (one row per complaint), `dim_company`, `dim_product`, `dim_product_group`, `dim_date`, `dim_state` |
| marts: risk (tables) | `mart_monthly_product`, `mart_company_scorecard`, `mart_emerging_issues`, `mart_state_rates` |

Model-level lineage, generated from dbt's manifest: [docs/LINEAGE.md](docs/LINEAGE.md).

## Dashboard

Built by hand in Power BI Desktop from the six mart tables in Import mode
(the 15-million-row fact table is not loaded). The file is
[`powerbi/complaint_risk_monitor.pbix`](powerbi/complaint_risk_monitor.pbix);
the measures are in [`powerbi/measures.dax`](powerbi/measures.dax), and
[`powerbi/BUILD_GUIDE.md`](powerbi/BUILD_GUIDE.md) rebuilds it step by step.

1. **Trends:** KPI cards, monthly volume with and without credit reporting, and the year-over-year change by product.
2. **Companies:** for one product, each company's timely and relief rates against the product, with late responses by company.
3. **Early warning:** issues flagged in the latest month; click one to see its history against its alert threshold. Complaints per 100,000 residents by state, excluding credit reporting.

| Companies (Prepaid card selected) | Early warning |
|---|---|
| ![Companies page](docs/screenshots/02_companies.png) | ![Early warning page](docs/screenshots/03_early_warning.png) |

Every number on the screenshots matches [`analysis/sql/07_powerbi_checks.sql`](analysis/sql/07_powerbi_checks.sql).

## How to run

Requires Docker Desktop, Python 3.13 and PowerShell on Windows. Power BI
Desktop is only needed for the report.

```powershell
copy .env.example .env                       # then set your own POSTGRES_PASSWORD
docker compose up -d                         # Postgres 16 on localhost:5433
python -m venv .venv
.venv\Scripts\python -m pip install -r requirements.txt
.venv\Scripts\python -m ingestion.fetch      # ~1,065 daily API downloads, about 4 hours, resumable
.venv\Scripts\python -m ingestion.load       # COPY + upsert into raw.complaints, about 4 minutes
.venv\Scripts\python -m ingestion.checks --reconcile   # row-count, missing-value and API checks
.venv\Scripts\python -m unittest discover -s ingestion/tests -t .
.\scripts\dbt.ps1 source freshness                # warn if raw data is over 35 days old
.\scripts\dbt.ps1 build                           # seeds, 11 models, 114 data tests
```

Optional steps:

```powershell
.venv\Scripts\python -m ingestion.fetch_census    # rebuild the committed Census seed
.\scripts\dbt.ps1 docs generate                    # then: .\scripts\dbt.ps1 docs serve
.venv\Scripts\python scripts/lineage_to_mermaid.py  # refresh docs/LINEAGE.md
.venv\Scripts\jupyter-execute --inplace analysis/notebooks/01_early_warning_validation.ipynb
.venv\Scripts\python scripts/render_dashboard_mockups.py   # redraw docs/mockups/
```

`scripts/dbt.ps1` loads `.env` into the environment and runs dbt from
`dbt_project/`; `profiles.yml` holds no secrets. Raw data is never committed:
the fetch script downloads it.

## Data

- Source: CFPB Consumer Complaint Database Open Data API (public domain).
- Slice: complaints **received 2024-01-01 to 2026-11-30**, downloaded 2026-12-12: **15,123,045 rows**. All 35 months reconcile exactly with the API's own counts.
- All complaint data is real; nothing is simulated. Two small pieces are typed by hand and labelled as such: the short product labels in `dbt_project/seeds/product_groups.csv` (11 rows), and the names of five postal codes Census does not list (AA, AE, AP, FM, PW) in `dim_state`.
- State names and populations come from official U.S. Census Bureau files (state code list and Vintage 2025 estimates). `ingestion/fetch_census.py` builds them and checks that the states sum to the published U.S. total.
- Field details: [docs/DATA_DICTIONARY.md](docs/DATA_DICTIONARY.md).

## Analysis

- `analysis/sql/`: profiling, mart checks, a cohort (vintage) view, DENSE_RANK, a running total, top-N per group, the insight queries and the Power BI checks.
- `analysis/notebooks/01_early_warning_validation.ipynb`: recomputes the dbt z-scores in pandas, then compares them with median/MAD z-scores on counts and on share of product. Charts are in `analysis/figures/`.

## Tech stack

PostgreSQL 16 (Docker), dbt Core with dbt-postgres, Python (requests,
pandas, psycopg, matplotlib), Power BI Desktop.

## Limitations

- **Complaints are not a statistical sample** of consumer experiences. They come from people who chose to complain to the CFPB, so they show where friction is reported, not how common a problem is.
- **Volume depends on company size and market share.** A large lender gets more complaints because it has more customers. The data has no customer counts, so the scorecard compares rates within a product, not raw volumes.
- **Credit reporting dominates volume:** 86.5% of 2024, 88.4% of 2025 and 91.2% of 2026 complaints, mostly about the three national credit bureaus. Every mart can be read without it.
- **The CFPB removed complaint narratives in August 2026.** Neither the API nor the bulk file has them, so there is no text analysis.
- **Thresholds are judgement calls:** 100 complaints for a company to be ranked, z ≥ 2 and at least 50 complaints for an emerging issue, a 12-month baseline. They are variables in `dbt_project.yml`, with reasons in [docs/DECISIONS.md](docs/DECISIONS.md).
- **No consumer ID.** We cannot tell many people from a few repeat filers or filing services. Some states reach several thousand credit reporting complaints per 100,000 residents a year, which this data cannot explain.
- **Recent outcomes are unsettled.** 18.3% of October and 49.2% of November 2026 complaints were still "In progress" when downloaded, so timely and relief rates stop at September 2026.
- **Emerging-issue flags burst when everything rises at once** (62 of 113 established issues in January 2025). A count-based z-score cannot separate a market-wide surge from an issue-specific one.
- **Populations are 2025 estimates**, applied to a December 2025 to November 2026 window.
- **The CFPB revises recent months.** Re-checked against the API on 13 December 2026, one day after the download, October 2026 had 4,939 fewer complaints (−0.68%) and September and November differed by under 0.01%. All earlier months still matched exactly. Results describe the 12 December snapshot.
- **One snapshot, refreshed by hand.** The data is a single download; there is no scheduler, and the Power BI file must be refreshed manually.

## What I would do next

- Add the share-of-product robust z-score to `mart_emerging_issues`, and flag only when count and share methods agree.
- Keep a dated snapshot of each monthly download, so outcomes can be tracked as "In progress" complaints close.
- Normalise company volume by size (for example, accounts or assets from public filings) so scorecards compare like with like.
- Schedule the monthly refresh, and alert on dbt freshness and test failures.

## Documentation

- [docs/PROJECT_EXPLAINED.md](docs/PROJECT_EXPLAINED.md): the whole project in plain English.
- [docs/DECISIONS.md](docs/DECISIONS.md): design decisions and their trade-offs.
- [docs/LEARNING_LOG.md](docs/LEARNING_LOG.md) and [docs/GLOSSARY.md](docs/GLOSSARY.md).

## How this was built

Built by Adithya Rao with help from Claude Code (an AI coding assistant).
Commits co-authored with Claude carry a `Co-Authored-By` trailer.

## Licence

Code: MIT (see [LICENSE](LICENSE)). Data: CFPB, public domain.
