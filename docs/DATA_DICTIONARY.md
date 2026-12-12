# Data Dictionary

**Source:** CFPB Consumer Complaint Database, Open Data API
(`https://www.consumerfinance.gov/data-research/consumer-complaints/search/api/v1/`, `format=csv`).
Field definitions come from the CFPB's official [field reference](https://www.consumerfinance.gov/complaint/data-use/) (page last modified 2026-09-14).
**Licence:** CC0 (public domain), as stated in the API's `_meta.license`.
**Observed on:** 2026-12-12, using API aggregations over complaints received from 2024-01-01 onward.

## What one row means

One row = **one complaint** a consumer submitted to the CFPB about one company. `Complaint ID` identifies it uniquely.
A complaint is published after the company responds, or after 15 days, whichever comes first. So recent complaints can still be "In progress".

## Size (observed 2026-12-12)

| Scope | Rows |
|---|---|
| Whole database, all years | 19,800,686 |
| Received 2024-01-01 onward (all, incl. December 2026 so far) | 15,295,544 |
| **Our slice:** received 2024-01-01 to 2026-11-30, as loaded | **15,123,045** |
| Bulk CSV of whole database | 378 MB zipped, ~6.0 GB unzipped |

## Fields

The API CSV export has 15 columns, in this order. "Contract" means the rule we expect to hold; dbt tests check these in `stg_complaints` (Session 3).

| # | Column (as delivered) | Our name (staging) | Type | Meaning | Contract / known quirks |
|---|---|---|---|---|---|
| 1 | Date received | `date_received` | date | Date the CFPB received the complaint | Never null. API sends a timestamp (`2024-01-02T16:43:33.000Z`); staging keeps the first 10 characters as a date. Checked on all 15,123,045 rows: that date always equals the day window the API returned the row for. |
| 2 | Product | `product` | text | Product the consumer chose, e.g. "Credit card" | Never null. Names change when the CFPB updates its form, but all 11 products in the 2024+ slice already use current names. Mapped to a short `product_group` by a seed; a relationships test fails if a new name appears. |
| 3 | Sub-product | `sub_product` | text | Finer product, e.g. "Checking account" | Can be null. |
| 4 | Issue | `issue` | text | Problem the consumer chose, e.g. "Incorrect information on your report" | 91 distinct values since 2024. |
| 5 | Sub-issue | `sub_issue` | text | Finer issue | Can be null. |
| 6 | Company public response | `company_public_response` | text | Optional public statement chosen by the company from a fixed list | Mostly null or "chooses not to provide a public response" (8.63M rows). |
| 7 | Company | `company_name` | text | Company the complaint is about | Never null. Legal entity name, e.g. "EQUIFAX, INC." |
| 8 | State | `state_code` | text | State of the consumer's mailing address | 62 distinct values: 50 states, DC, territories (PR, GU, VI, AS, MP), military mail codes (AA, AE, AP), freely associated states (PW, FM), and one written out: "UNITED STATES MINOR OUTLYING ISLANDS", which staging turns into `UM`. Can be null. |
| 9 | ZIP code | `zip_code` | text | Mailing ZIP | Text, not a number (keeps leading zeros). Masked for privacy as 3 digits + `XX` or as `XXXXX`. |
| 10 | Tags | `tags` | text | Older American / Servicemember flags | Mostly null. Observed: Servicemember (275,009), Older American (98,539), both (24,359). |
| 11 | Submitted via | `submitted_via` | text | Channel | Web 15,188,955; Phone 50,566; Referral 35,850; Postal mail 20,173. |
| 12 | Date sent to company | `date_sent_to_company` | date | When the CFPB forwarded it | Expected ≥ date received. |
| 13 | Company response to consumer | `company_response` | text | How the company closed the complaint | Accepted values: Closed with explanation (9,044,457), Closed with non-monetary relief (5,510,087), In progress (630,018), Closed with monetary relief (82,048), Untimely response (28,921). |
| 14 | Timely response? | `is_timely` | boolean | Did the company respond in time? | Yes 15,234,649; No 60,895. Never null in source. |
| 15 | Complaint ID | `complaint_id` | bigint | Unique ID | Unique, never null. |

### Derived fields (built in dbt staging, defined here so the meaning is fixed)

| Name | Rule |
|---|---|
| `is_relief` | True for "Closed with monetary relief" or "Closed with non-monetary relief". False for "Closed with explanation" or "Untimely response". Null when "In progress" or missing, because the outcome is not known. Tested by `assert_relief_flag_matches_response`. |
| `product_group` | Short product label from the hand-written `product_groups` seed (11 rows). |
| `is_credit_reporting` | True for "Credit reporting or other personal consumer reports". Lets every analysis be shown with and without credit reporting. |
| Missing values | Staging turns the API's literal `None` and blank strings into SQL null (macro `clean_text`). |

## Fields that no longer exist

Older versions of the database had `Consumer complaint narrative`, `Consumer consent provided?` and `Consumer disputed?`. None of the three is in the CSV, the API records or the current field reference, so this project uses structured fields only.

## Known data quality issues (to verify after loading)

1. **API CSV writes missing values as the text `None`**, not as empty cells. Staging converts `None` to SQL null.
2. **Dates arrive as timestamps** in the API export (the bulk CSV uses plain dates).
3. **Credit reporting dominates volume.** "Credit reporting or other personal consumer reports" was about 88% of 2025 complaints and about 91% of 2026 complaints.
4. **Timely rate barely varies** (99.6% "Yes"), so it is a weak signal for ranking companies. Relief rate varies more.
5. **Recent months are not settled.** "In progress" complaints are concentrated in the newest weeks, which drags their relief rates down. Measured after loading: see "Profiling results" below.
6. **Volume grew very fast:** 2.74M (2024) → 5.45M (2025) → 7.12M (2026 to Dec 11). Part of this is how the CFPB and consumers use the system, not only rising harm. Treat raw growth carefully.

## Profiling results (full load, 2026-12-12)

All numbers come from [analysis/sql/00_profiling.sql](../analysis/sql/00_profiling.sql) and `python -m ingestion.checks --reconcile`, run against `raw.complaints`.

### Load and reconciliation

| Measure | Value |
|---|---|
| Rows loaded | **15,123,045** (all distinct complaint IDs) |
| Date received | 2024-01-01 to 2026-11-30, all 1,065 days present |
| Downloaded files | 1,065 daily gzip CSVs, 387 MB on disk |
| Reconciliation vs API | All 35 months match the API count **exactly** (checked 18:26 IST, 2026-12-12) |

### Missing values (NULL, empty or the text `None`)

| Column | Missing |
|---|---|
| complaint_id, date_received, product, company, submitted_via, date_sent_to_company, timely_response | 0% |
| issue | 6 rows (IDs 8550796, 8698781, 8698636, 8719062, 8881244, 9038738; all March–May 2024) |
| company_response | 13 rows |
| state | 21,137 (0.14%) |
| zip_code | 4,228 `None` (0.03%), plus masking (see below) |
| sub_issue | 1.53% |
| company_public_response | 42.16% |
| tags | 97.39% (most complaints have no tag) |

### Volume by year and credit reporting share

| Year | Complaints | Credit reporting | Share |
|---|---|---|---|
| 2024 | 2,734,252 | 2,365,584 | 86.5% |
| 2025 | 5,442,914 | 4,810,283 | 88.4% |
| 2026 (Jan–Nov) | 6,945,879 | 6,332,755 | 91.2% |

**Concentration.** 5,424 distinct companies. The three credit bureaus (TransUnion 30.38%, Equifax 28.75%, Experian 27.57%) account for **86.7%** of all complaints. The next largest, Capital One, has 0.58%.

### Odd values found

1. **State:** 1,259 rows say `UNITED STATES MINOR OUTLYING ISLANDS` instead of a two-letter code (USPS code `UM`). 21,137 rows are `None`.
2. **ZIP code masking:** 743,166 rows (4.9%) have 3 digits + `XX`, and 60,277 rows are `XXXXX` (fully withheld). Both are CFPB privacy masking, not errors, but they mean ZIP-level analysis is unreliable. We will not use ZIP.
3. **Received → sent to company:** median 0 days, 99th percentile 7 days, maximum 495 days. No complaint was sent before it was received.
4. **January 2025 is unusually high:** 475,783 complaints vs 303,982 in Dec 2024 and 335,235 in Feb 2025. The data alone doesn't explain why; it is a known spike to keep in mind (it inflates YoY comparisons for January 2026).

### "In progress" is concentrated in the newest months

Share of complaints still "In progress", by month received (query 6e):

| Month | In progress |
|---|---|
| Jan 2024 – Aug 2026 | ≤ 0.04% every month |
| Sep 2026 | 0.08% |
| Oct 2026 | **18.31%** |
| Nov 2026 | **49.19%** |

**Consequence for modelling.** Volume can be measured for every month. Relief and timely rates for October–November 2026 are not settled yet; using them would make companies look as if relief had collapsed. Response-quality metrics will use complaints received up to 2026-09-30.
