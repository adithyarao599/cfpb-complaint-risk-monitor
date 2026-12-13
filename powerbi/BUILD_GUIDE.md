# Power BI build guide

This guide builds the three-page report from the dbt marts. It takes about
60–90 minutes the first time. Every expected number below comes from
[`analysis/sql/07_powerbi_checks.sql`](../analysis/sql/07_powerbi_checks.sql).
If your report shows a different number, the measure or a relationship is
wrong, not the data.

**Before you start**
- Power BI Desktop (free, Windows; Microsoft Store or microsoft.com).
- Docker Desktop running, with the `cfpb_postgres` container healthy.
- `.\scripts\dbt.ps1 build` has finished, so the marts exist.

---

## 1. Connect in Import mode

1. **Home → Get data → More… → PostgreSQL database → Connect.**
2. Server: `localhost:5433`. Database: `complaints`.
   Data connectivity mode: **Import**.
3. Credentials: choose the **Database** tab. User `cfpb`, and the password
   from your own `.env` file. Type it yourself; it never goes in the repo.
4. If Power BI says the connection is not encrypted, choose to connect
   anyway. The database only listens on your own machine.

**Why Import, not DirectQuery.** Import copies the marts into the report
file once. Visuals then respond instantly and the dashboard works with
Docker stopped. DirectQuery would send a SQL query to Postgres on every
click. That suits data that changes by the minute; ours changes once a
month.

## 2. Load the marts only

In the Navigator, tick these six tables:

| Table | Rows | Used on |
|---|---|---|
| `marts.dim_date` | 1,096 | Trends, Early warning |
| `marts.dim_product_group` | 11 | All pages (product slicer) |
| `marts.mart_monthly_product` | 385 | Trends |
| `marts.mart_company_scorecard` | 9,655 | Companies |
| `marts.mart_emerging_issues` | 5,110 | Early warning |
| `marts.mart_state_rates` | 62 | Early warning |

**Do not load `fct_complaints`** (15 million rows). Every visual here
reads an aggregated mart, so the report stays small and fast. The
fact table is for analysts writing SQL.

Click **Transform Data** (not Load). In Power Query:

1. Rename each query to drop the `marts ` prefix: `mart_monthly_product`,
   `dim_date`, and so on. **The DAX file uses these exact names.**
2. Check the column types: `month_start` and `date_day` are **Date**, the
   `is_*` columns are **True/False**, and rates are **Decimal number**.
3. **Close & Apply.**

## 3. Relationships (Model view)

Delete any relationships Power BI created by itself. Then drag to create
these five, all **one-to-many (1:*)** with **single** cross-filter
direction:

| From (one side) | To (many side) |
|---|---|
| `dim_date[date_day]` | `mart_monthly_product[month_start]` |
| `dim_date[date_day]` | `mart_emerging_issues[month_start]` |
| `dim_product_group[product_group]` | `mart_monthly_product[product_group]` |
| `dim_product_group[product_group]` | `mart_company_scorecard[product_group]` |
| `dim_product_group[product_group]` | `mart_emerging_issues[product_group]` |

Then:
- Select `dim_date`, then **Table tools → Mark as date table**, using `date_day`.
- Leave `mart_state_rates` unconnected. It covers one fixed 12-month window
  and has one row per state, so a date or product filter has no meaning
  for it.
- `mart_company_scorecard` has **no** date relationship on purpose. It
  covers a fixed window (2025-10-01 to 2026-09-30), and a date slicer
  silently doing nothing would look like a bug, so the date slicer is
  kept off that page.

**Why single direction.** Filters flow from the small dimension tables
into the marts, never back. Two-way filters can create ambiguous paths
and make numbers change for reasons nobody can explain.

## 4. Theme

**View → Themes → Browse for themes →** `powerbi/theme.json`.

The theme sets an eight-colour categorical palette, ordered so neighbouring
series stay distinct under the common colour-vision deficiencies. It also
sets a red/grey/blue scale for conditional formatting, light gridlines and
Segoe UI text. The checks were run with a palette validator: every hard
check passes. Orange, aqua, yellow and pink are below 3:1 contrast on white,
so any series in those colours gets visible data or series labels (steps
below).

## 5. Measures

1. Open **DAX query view** (the fourth icon in the left bar).
2. Paste the whole of [`measures.dax`](measures.dax) and click **Run**.
3. Four result tables appear. Compare them with the `Expected` comments in
   the file. Check 1 must show 6,945,879 complaints, YoY 0.4088 and a
   credit reporting share of 0.9117.
4. Click **Update model with changes** to save the 14 measures.
5. In **Data view**, select each measure and set its format under
   **Measure tools**:

| Measure | Format |
|---|---|
| Total Complaints, Complaints ex Credit Reporting, Complaints Same Period LY | Whole number, thousands separator |
| YoY Growth, Credit Reporting Share, Timely Rate, Relief Rate | Percentage, 1 decimal |
| Company Relief Rate, Company Timely Rate, Product Relief Benchmark, Relief Gap vs Product | Percentage, 1 decimal |
| Flagged Issues Latest Month, Alert Threshold | Whole number |
| Complaints per 100k ex Credit Reporting | Decimal, 1 decimal |

Optional tidy-up: hide `mart_monthly_product[month_start]` and
`[product_group]`, and `mart_emerging_issues[month_start]`, so report
builders use the dimension columns instead.

## 6. Pages

Page size: **16:9 (1280 × 720)**. Each page has a title text box at the top
left and a one-line note saying where its numbers come from.

### Page 1: Trends

**Title:** "Consumer complaints: what is growing"
**Subtitle:** "CFPB complaints received Jan 2024 to Nov 2026. Timely and
relief rates use only months up to Sep 2026, when most complaints are closed."

| Visual | Fields | Settings |
|---|---|---|
| Slicer | `dim_date[date_day]` | Style **Between**; set 1/1/2026 to 30/11/2026 |
| Slicer | `dim_product_group[product_group]` | Dropdown, multi-select |
| 5 cards | Total Complaints · YoY Growth · Credit Reporting Share · Timely Rate · Relief Rate | One measure per card |
| Line chart | X: `dim_date[month_start]` · Y: Total Complaints, Complaints ex Credit Reporting | X axis type Continuous; legend off; **Series labels on** (names at the line ends) |
| Bar chart (clustered) | Y: `dim_product_group[product_group]` · X: YoY Growth | Sort by YoY Growth descending; data labels on; tooltips: Total Complaints, Complaints Same Period LY |
| Text box | Note under the bar chart | "Money transfer's fall reflects a January 2025 surge in the base year (INSIGHTS F2), not fewer problems." |

**Edit interactions** (Format → Edit interactions, with the date slicer
selected): set the line chart to **None**. The line then always shows the
full history, while the cards and bars follow the selected period.

**Expected with 1/1/2026–30/11/2026 and all products:** 6,945,879
complaints; YoY 40.9%; credit reporting share 91.2%; timely 99.5%; relief
31.3%. Bars run from Personal loan +64.8% down to Money transfer −53.9%.

### Page 2: Companies

**Title:** "How companies respond, by product"
**Subtitle:** "12 months to 30 Sep 2026. Companies with at least 100
complaints in the product. A low relief rate is a prompt to look closer,
not proof of poor treatment."

| Visual | Fields | Settings |
|---|---|---|
| Slicer | `dim_product_group[product_group]` | Tile or dropdown; **Single select on**; choose Student loan |
| Table | `mart_company_scorecard[company_name]`, `complaints` (Sum, rename "Complaints"), Company Timely Rate, Company Relief Rate, Product Relief Benchmark, Relief Gap vs Product | Visual filter `is_ranked` = True; sort by Complaints descending |
| Conditional format | Relief Gap vs Product → Background colour | Gradient, diverging: minimum red, centre 0 grey, maximum blue (the theme's colours) |
| Bar chart | Y: `company_name` · X: `untimely_complaints` (Sum) | Visual filter Top N 10 by untimely_complaints; data labels on; title "Complaints not answered in time" |

**Expected with Student loan:** 12 companies. MOHELA: 7,154 complaints,
timely 27.6%, relief 0.6%, benchmark 1.7%, gap −1.1%. "Servicer under
contract with Federal Student Aid": 1,620 complaints, timely 0.0%.

### Page 3: Early warning

**Title:** "What to look at next"
**Subtitle:** "Issues whose November 2026 count is at least 2 standard
deviations above their previous 12 months, with at least 50 complaints."

| Visual | Fields | Settings |
|---|---|---|
| Card | Flagged Issues Latest Month | |
| Table | `mart_emerging_issues[product_group]`, `issue`, `complaints` (Sum), `trailing_12m_mean` (Sum, rename "12-month average"), `z_score` (Sum, rename "z") | Visual filters `is_latest_month` = True and `is_emerging` = True; sort by z descending |
| Line chart | X: `dim_date[month_start]` · Y: `mart_emerging_issues[complaints]` (Sum), Alert Threshold | Threshold line grey `#666666`, dashed; title "Click an issue in the table to see its history" |
| Bar chart | Y: `mart_state_rates[state_name]` · X: Complaints per 100k ex Credit Reporting | Visual filter Top N 10 by the measure; data labels on; title "Complaints per 100,000 residents, excluding credit reporting, Dec 2025–Nov 2026" |

Clicking a table row filters the line chart to that product and issue. The
blue line is the issue's monthly count; the dashed line is the level it had
to cross to be flagged.

**Expected:** 9 flagged issues. The top states are GA 377.8, MS 335.2,
SC 332.5, FL 299.4 and DC 289.1. The rate across all areas is 193.0.

## 7. Save and screenshot

1. **File → Save as** `powerbi/complaint_risk_monitor.pbix`.
2. For each page at 100% zoom, take a screenshot of the canvas
   (Win + Shift + S) and save it as:
   - `docs/screenshots/01_trends.png`
   - `docs/screenshots/02_companies.png`
   - `docs/screenshots/03_early_warning.png`

Before committing the `.pbix` we check its size. It holds only the
aggregated marts, which are public data and not the raw complaint rows.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| "Could not connect" / connection refused | Docker is not running. Start Docker Desktop and wait for `cfpb_postgres` to be healthy. |
| DAX error "Cannot find table mart_monthly_product" | The query still has the `marts ` prefix. Rename it in Power Query. |
| YoY Growth is blank | The date selection starts before 2025, so no full prior year exists. This is intended. |
| Benchmark and gap columns are blank | More than one product is selected. Turn on single select. |
| Cards differ from the expected numbers | Check the date slicer (1/1/2026–30/11/2026) and that no visual filter is set on the cards. |
