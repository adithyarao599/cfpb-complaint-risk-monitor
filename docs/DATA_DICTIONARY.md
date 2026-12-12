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
| Received 2024-01-01 onward (**our slice**) | 15,295,544 |
| Bulk CSV of whole database | 378 MB zipped, ~6.0 GB unzipped |

## Fields

The API CSV export has 15 columns, in this order. "Contract" means the rule we expect to hold, which dbt tests will check in Session 3.

| # | Column (as delivered) | Our name (staging) | Type | Meaning | Contract / known quirks |
|---|---|---|---|---|---|
| 1 | Date received | `date_received` | date | Date the CFPB received the complaint | Never null. API sends a UTC timestamp (`2024-01-02T16:43:33.000Z`); we cast to a date. |
| 2 | Product | `product` | text | Product the consumer chose, e.g. "Credit card" | Never null. Names change when the CFPB updates its form (2017, 2023, 2026), so we map them to a stable `product_group`. |
| 3 | Sub-product | `sub_product` | text | Finer product, e.g. "Checking account" | Can be null. |
| 4 | Issue | `issue` | text | Problem the consumer chose, e.g. "Incorrect information on your report" | 91 distinct values since 2024. |
| 5 | Sub-issue | `sub_issue` | text | Finer issue | Can be null. |
| 6 | Company public response | `company_public_response` | text | Optional public statement chosen by the company from a fixed list | Mostly null or "chooses not to provide a public response" (8.63M rows). |
| 7 | Company | `company` | text | Company the complaint is about | Never null. Legal entity name, e.g. "EQUIFAX, INC." |
| 8 | State | `state` | text | State of the consumer's mailing address | 62 distinct values: 50 states, DC, territories (PR, GU, VI, AS, MP), military mail codes (AA, AE, AP), freely associated states (PW, FM), and one written out: "UNITED STATES MINOR OUTLYING ISLANDS". Can be null. |
| 9 | ZIP code | `zip_code` | text | Mailing ZIP | Text, not a number (keeps leading zeros). May be 5 digits, 3 digits, or blank for privacy. |
| 10 | Tags | `tags` | text | Older American / Servicemember flags | Mostly null. Observed: Servicemember (275,009), Older American (98,539), both (24,359). |
| 11 | Submitted via | `submitted_via` | text | Channel | Web 15,188,955; Phone 50,566; Referral 35,850; Postal mail 20,173. |
| 12 | Date sent to company | `date_sent_to_company` | date | When the CFPB forwarded it | Expected ≥ date received. |
| 13 | Company response to consumer | `company_response` | text | How the company closed the complaint | Accepted values: Closed with explanation (9,044,457), Closed with non-monetary relief (5,510,087), In progress (630,018), Closed with monetary relief (82,048), Untimely response (28,921). |
| 14 | Timely response? | `is_timely` | boolean | Did the company respond in time? | Yes 15,234,649; No 60,895. Never null in source. |
| 15 | Complaint ID | `complaint_id` | bigint | Unique ID | Unique, never null. |

### Derived fields (built in dbt staging, defined here so the meaning is fixed)

| Name | Rule |
|---|---|
| `is_relief` | True when `company_response` is "Closed with monetary relief" or "Closed with non-monetary relief". Null when "In progress", because the outcome is not known yet. |
| `product_group` | Stable product name across CFPB form updates (mapping in a dbt seed, Session 3). |

## Fields that no longer exist

Older versions of the database had `Consumer complaint narrative`, `Consumer consent provided?` and `Consumer disputed?`. None of the three is in the CSV, the API records or the current field reference, so this project uses structured fields only.

## Known data quality issues (to verify after loading)

1. **API CSV writes missing values as the text `None`**, not as empty cells. Staging converts `None` to SQL null.
2. **Dates arrive as timestamps** in the API export (the bulk CSV uses plain dates).
3. **Credit reporting dominates volume.** "Credit reporting or other personal consumer reports" was about 88% of 2025 complaints and about 91% of 2026 complaints.
4. **Timely rate barely varies** (99.6% "Yes"), so it is a weak signal for ranking companies. Relief rate varies more.
5. **Recent months are incomplete.** "In progress" complaints (630,018) are concentrated in the newest weeks, which drags their relief rates down.
6. **Volume grew very fast:** 2.74M (2024) → 5.45M (2025) → 7.12M (2026 to Dec 11). Part of this is how the CFPB and consumers use the system, not only rising harm. Treat raw growth carefully.

*Section filled in after loading (Session 2): null rates, min/max dates, row-count reconciliation.*
