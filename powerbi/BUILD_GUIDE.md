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
4. Save the 14 measures into the model. If **Update model with changes** is
   greyed out or shows (0), click the grey **Update model: Add new measure**
   link above each `MEASURE` line instead, top to bottom. The link then
   disappears, and the measure shows in the Data pane with a calculator
   icon. Press **Ctrl + S** to save the file.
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

### What you are building

Each page has a draft mockup in `docs/mockups/`. They were drawn by
[`scripts/render_dashboard_mockups.py`](../scripts/render_dashboard_mockups.py),
which queries the marts. **They are matplotlib drawings, not Power BI
screenshots.** The layout, fields, colours and every number match what the
steps below produce. Power BI's own fonts, padding and axis ticks will
differ slightly.

To redraw them after a data refresh:

```powershell
.venv\Scripts\python scripts\render_dashboard_mockups.py
```

**Exact positions.** Set the page to **16:9 (1280 × 720)**. Select a
visual, then **Format → General → Properties → Size and position**, and
type the X, Y, Width and Height from the tables below. All are in pixels
from the top-left corner.

**Common settings for every visual:** Title on, 12 pt Segoe UI Semibold
(the theme already sets this). Background white. Totals **off** on every
table (Format → Totals). A total of z-scores or of rates is meaningless.

Rename fields inside a visual by double-clicking the field in the
Visualizations pane. Renaming changes the label only; the measure keeps its
name.

### Page 1: Trends

![Page 1 mockup](../docs/mockups/01_trends_mockup.png)

| Visual | X, Y, W, H | Fields | Settings |
|---|---|---|---|
| Text box: title and subtitle | 24, 10, 900, 60 | "Consumer complaints: what is growing" (20 pt semibold), then the subtitle (10 pt, grey `#666666`): "CFPB complaints received Jan 2024 to Nov 2026. Timely and relief rates use only months up to Sep 2026, when most complaints are closed." | |
| Slicer | 24, 76, 300, 48 | `dim_date[date_day]` | Style **Between**; header renamed "Date received"; set 1/1/2026 to 30/11/2026 |
| Slicer | 340, 76, 220, 48 | `dim_product_group[product_group]` | Style **Dropdown**, multi-select; header "Product group" |
| Card | 24, 132, 237, 92 | Total Complaints | **Display units: None** (otherwise it shows "7M") |
| Card | 273, 132, 237, 92 | YoY Growth | |
| Card | 522, 132, 237, 92 | Credit Reporting Share | |
| Card | 770, 132, 237, 92 | Timely Rate | |
| Card | 1019, 132, 237, 92 | Relief Rate | |
| Line chart | 24, 236, 760, 460 | X: `dim_date[month_start]` · Y: Total Complaints, Complaints ex Credit Reporting | Title "Monthly complaints, all months loaded"; X axis type **Continuous**, no axis titles; legend **off**; **Series labels on**, text colour `#191919`; markers off |
| Bar chart (clustered) | 796, 236, 460, 410 | Y: `dim_product_group[product_group]` · X: YoY Growth | Title "Change vs same months last year"; sort by YoY Growth descending; data labels on; X axis values off; axis titles off; tooltips: Total Complaints, Complaints Same Period LY |
| Text box | 796, 654, 460, 42 | "Money transfer's fall reflects a January 2025 surge in the base year (INSIGHTS F2), not fewer problems." | 9 pt, grey |

**Edit interactions:** select the date slicer, then Format → Edit
interactions, and set the line chart to **None** (the circle-with-a-line
icon). The line then always shows the full history, while the cards and
bars follow the selected period.

**Expected with 1/1/2026–30/11/2026 and all products:** 6,945,879
complaints; YoY 40.9%; credit reporting share 91.2%; timely 99.5%; relief
31.3%. Bars run from Personal loan 64.8% down to Money transfer −53.9%.

### Page 2: Companies

![Page 2 mockup](../docs/mockups/02_companies_mockup.png)

| Visual | X, Y, W, H | Fields | Settings |
|---|---|---|---|
| Text box: title and subtitle | 24, 10, 1000, 60 | "How companies respond, by product", then: "12 months to 30 Sep 2026. Companies with at least 100 complaints in the product. A low relief rate is a prompt to look closer, not proof of poor treatment." | |
| Slicer | 24, 76, 1232, 36 | `dim_product_group[product_group]` | Style **Tile**, horizontal; **Single select on**; header off; select **Student loan** |
| Table | 24, 124, 780, 572 | `mart_company_scorecard[company_name]` → "Company"; `complaints` (Sum) → "Complaints"; Company Timely Rate → "Timely rate"; Company Relief Rate → "Relief rate"; Product Relief Benchmark → "Product relief"; Relief Gap vs Product → "Relief gap" | Title "Ranked companies in the selected product"; visual filter `is_ranked` = True; sort by Complaints descending; totals off; Grid → row padding 8 |
| Conditional formatting | (on the table) | Relief gap → **Cell elements → Background colour** | Format style **Gradient**, **Add a middle colour** on. Minimum: lowest value, `#ec4647`. Centre: **Number 0**, `#efefef`. Maximum: highest value, `#257de0` |
| Text box | 30, 640, 760, 24 | "Relief gap = company relief rate minus the product's. Red = below the product, blue = above." | 9 pt, grey; place it under the last table row |
| Bar chart (clustered) | 816, 124, 440, 572 | Y: `mart_company_scorecard[company_name]` · X: `untimely_complaints` (Sum) | Title "Complaints not answered in time, top 5"; visual filter on company_name: **Top N, 5, by untimely_complaints**; data labels on; X axis values off |

**Why top 5 and not top 10.** For student loans the 6th and 7th companies
tie at 9 late complaints. Power BI's Top N keeps ties, so "top 10" would
show 11 bars. Two companies account for almost all late responses, and the
top 5 shows that without the tail.

**Expected with Student loan:** 12 companies in the table. MOHELA: 7,154
complaints, timely 27.6%, relief 0.6%, product relief 1.7%, gap −1.1%.
"Servicer under contract with Federal Student Aid": 1,620 complaints,
timely 0.0%. Bars: MOHELA 5,180, Servicer 1,620, EdFinancial 17, Ascent 13,
Federated 12.

### Page 3: Early warning

![Page 3 mockup](../docs/mockups/03_early_warning_mockup.png)

First, in **Data view** set the column formats: `mart_emerging_issues[z_score]`
to Decimal, 2 places; `trailing_12m_mean` to Decimal, 1 place, with a
thousands separator.

| Visual | X, Y, W, H | Fields | Settings |
|---|---|---|---|
| Text box: title and subtitle | 24, 10, 1000, 60 | "What to look at next", then: "Issues whose November 2026 count is at least 2 standard deviations above their previous 12 months, with at least 50 complaints." | |
| Card | 24, 76, 200, 92 | Flagged Issues Latest Month | |
| Text box | 236, 76, 536, 92 | "How to read this page" (bold), then: "Click an issue in the table: the line chart shows its monthly count and the level it had to cross to be flagged (12-month mean + 2 SD)." | |
| Table | 24, 180, 748, 290 | `mart_emerging_issues[product_group]` → "Product"; `issue` → "Issue"; `complaints` (Sum) → "Complaints"; `trailing_12m_mean` (Sum) → "12-month avg"; `z_score` (Sum) → "z" | Title "Flagged in November 2026"; visual filters `is_latest_month` = True and `is_emerging` = True; sort by z descending; totals off |
| Line chart | 24, 482, 748, 214 | X: `dim_date[month_start]` · Y: `mart_emerging_issues[complaints]` (Sum) → "Complaints", Alert Threshold | Title "Click an issue in the table to see its history"; legend off; series labels on; Lines → Alert Threshold: colour `#666666`, **Dashed**, width 1.5 |
| Bar chart (clustered) | 784, 76, 472, 620 | Y: `mart_state_rates[state_name]` · X: Complaints per 100k ex Credit Reporting | Title "Complaints per 100,000 residents, excl. credit reporting"; **Subtitle** on: "Dec 2025 – Nov 2026, top 10"; visual filter on state_name: **Top N, 10, by the measure**; data labels on; X axis values off |

The mockup shows the line chart **after clicking the first table row**
(Money transfer · "Money was not available when promised"). With no row
selected, the line chart sums every issue and Alert Threshold stays blank:
a threshold only makes sense for one issue. Clicking a row filters the
chart by that row's product and issue. The dashed threshold starts in
January 2025, the first month with 12 months of history.

**Expected:** 9 flagged issues; the first row has z 5.09 (407 complaints
against a 246.4 average). The top states are Georgia 377.8, Mississippi
335.2, South Carolina 332.5, Florida 299.4 and District of Columbia 289.1;
10th is Alabama at 249.1 (11th is 226.6, so no tie at the cut-off).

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
| A card shows "7M" instead of 6,945,879 | Set the card's display units to None. |
| Alert Threshold line is missing | No table row is selected, or the issue has under 12 months of history. Click a row. |
| "Update model with changes (0)" is greyed out | Use the **Update model: Add new measure** link above each measure (step 5.4). |
| YoY Growth is blank | The date selection starts before 2025, so no full prior year exists. This is intended. |
| Benchmark and gap columns are blank | More than one product is selected. Turn on single select. |
| Cards differ from the expected numbers | Check the date slicer (1/1/2026–30/11/2026) and that no visual filter is set on the cards. |
