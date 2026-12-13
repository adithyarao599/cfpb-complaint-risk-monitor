# Power BI build guide (step by step, for first-time users)

This guide walks you through building the three-page report, one click at a
time. It assumes you have never used Power BI before. Allow about two hours
the first time, and save often with **Ctrl + S**.

Every number you are told to expect comes from
[`analysis/sql/07_powerbi_checks.sql`](../analysis/sql/07_powerbi_checks.sql).
If your report shows a different number, a step was missed (usually a filter
or a relationship); the data is not wrong.

**Before you start, check that:**
- Power BI Desktop is installed (free, Windows, from the Microsoft Store).
- Docker Desktop is running and the `cfpb_postgres` container shows as
  healthy.
- `.\scripts\dbt.ps1 build` has finished, so the tables Power BI reads exist.

---

## Part 0: A two-minute tour of Power BI Desktop

Open Power BI Desktop and choose **Blank report**. You will see:

- **The ribbon** across the top, with tabs **Home**, **Insert**, **Modeling**,
  **View** and others. Extra tabs such as **Format**, **Table tools**,
  **Column tools** and **Measure tools** appear only when you select
  something they apply to.
- **The left bar** with five icons, top to bottom:
  1. **Report view**, the canvas where you draw pages. You spend most of
     your time here.
  2. **Table view**, which shows the rows of a table, like a spreadsheet.
  3. **Model view**, which shows tables as boxes and the lines
     (relationships) between them.
  4. **DAX query view**, where you paste and run DAX code.
  5. **TMDL view**, which you will not need.
- **The canvas** in the middle. Each page is a tab along the bottom.
- **Three panes on the right** (in Report view):
  - **Filters**: filters for the selected visual, the page or all pages.
  - **Visualizations**: the gallery of visual types. Under the gallery are
    two small icons. **Build visual** (a chart with a plus) shows the
    *wells* you drop fields into. **Format visual** (a chart with a
    paintbrush) shows formatting, split into a **Visual** tab and a
    **General** tab.
  - **Data**: every table you loaded. Click the arrow next to a table to
    see its columns and measures.

If a pane is missing, open the **View** tab and click its name to show it.

**Words used in this guide:**
- **Visual**: one chart, card, table or slicer on the canvas.
- **Well**: a box in Build visual (such as *X-axis* or *Columns*) that you
  drag a field into.
- **Field**: a column or measure from the Data pane.
- **Measure**: a saved calculation (calculator icon in the Data pane). It
  is worked out again for whatever filters apply.

---

## Part 1: Connect to the database

1. On the **Home** tab, click **Get data** (click the word, not the icon)
   and choose **More…** at the bottom of the list.
2. In the search box type `PostgreSQL`, select **PostgreSQL database** and
   click **Connect**.
3. In the window that opens, fill in:
   - **Server:** `localhost:5433`
   - **Database:** `complaints`
   - **Data Connectivity mode:** choose **Import**.
   Then click **OK**.
4. A sign-in window appears. On the left choose **Database** (not
   Windows). Enter **User name** `cfpb` and the **password from your own
   `.env` file**. Type the password yourself; it is never stored in the
   repo or in the report file. Click **Connect**.
5. If a message says the connection is not encrypted, click **OK** to
   connect anyway. The database only accepts connections from your own
   computer.

**Why Import, not DirectQuery?** Import copies the tables into the report
file once, so visuals respond instantly and the report works even when
Docker is stopped. DirectQuery would send a query to the database on every
click. That suits data that changes by the minute; ours changes once a
month.

---

## Part 2: Choose the six tables

The **Navigator** window lists everything in the database. Expand the list
if needed, then tick exactly these six (they start with `marts.`):

- `marts.dim_date`: one row per day, 1,096 rows
- `marts.dim_product_group`: the 11 product labels
- `marts.mart_monthly_product`: complaints per month and product, 385 rows
- `marts.mart_company_scorecard`: one row per company and product, 9,655 rows
- `marts.mart_emerging_issues`: one row per month, product and issue, 5,110 rows
- `marts.mart_state_rates`: one row per state, 62 rows

**Do not tick `marts.fct_complaints`.** It has 15 million rows. Every visual
in this report reads one of the small summary tables above, so the report
stays fast and small.

Now click **Transform Data** at the bottom (not **Load**). The **Power
Query Editor** window opens.

### Rename the tables

On the left of Power Query is the **Queries** list. The names look like
`marts mart_monthly_product`. The DAX code expects names **without** the
`marts ` part, so for each of the six:

1. Right-click the query and choose **Rename**.
2. Delete `marts ` (including the space) so that only, for example,
   `mart_monthly_product` is left. Press **Enter**.

At the end you should have: `dim_date`, `dim_product_group`,
`mart_monthly_product`, `mart_company_scorecard`, `mart_emerging_issues`,
`mart_state_rates`.

### Check the column types

Click each query and look at the small icon on the left of each column
header:
- `date_day` (in dim_date) and `month_start` (in the marts) should show a
  **calendar** icon (Date).
- Columns starting with `is_` should show a **check/cross** icon
  (True/False).
- Rates and averages should show **1.2** (Decimal number).

If an icon is wrong, click it and pick the right type. Normally they are
already correct.

Finally click **Close & Apply** at the top left. Power BI loads the data;
this takes a few seconds.

---

## Part 3: Connect the tables (relationships)

Relationships tell Power BI how a filter on one table should affect
another. For example, picking "Mortgage" in a product slicer should filter
the monthly table, the scorecard table and the issues table.

1. Click **Model view** (third icon on the left bar). Each table is a box.
2. Power BI may have drawn some lines by itself. Remove them so you start
   clean: on the **Home** tab click **Manage relationships**, select each
   row, click **Delete**, then **Close**.
3. Create the first relationship by dragging. Find `date_day` in the
   `dim_date` box and drag it onto `month_start` in the
   `mart_monthly_product` box. A **New relationship** window opens. Check:
   - **Cardinality:** *One to many (1:\*)*, with `dim_date` on the "one" side.
     If it says *Many to one (\*:1)* with the tables listed the other way
     round, that is the same thing and is fine.
   - **Cross-filter direction:** **Single**.
   - **Make this relationship active:** ticked.
   Click **Save**.
4. In the same way, create four more:
   - `dim_date[date_day]` → `mart_emerging_issues[month_start]`
   - `dim_product_group[product_group]` → `mart_monthly_product[product_group]`
   - `dim_product_group[product_group]` → `mart_company_scorecard[product_group]`
   - `dim_product_group[product_group]` → `mart_emerging_issues[product_group]`
5. Open **Manage relationships** again and check there are exactly
   **five** rows, all *1 to many* and *Single*.

Two tables are deliberately left without some links:
- `mart_state_rates` has **no** relationships. It covers one fixed 12-month
  period with one row per state, so a date or product filter has no
  meaning for it.
- `mart_company_scorecard` has **no** date relationship. It covers a fixed
  window (1 Oct 2025 to 30 Sep 2026), so page 2 will have no date slicer.
  A slicer that silently did nothing would look like a bug.

**Why "Single" direction?** Filters then flow only from the small lookup
tables (date, product) into the big ones. Two-way filters can make numbers
change for reasons that are hard to explain.

### Mark the date table

This lets "same period last year" calculations work.

1. Click **Table view** (second icon on the left bar).
2. In the Data pane on the right, click `dim_date`.
3. On the **Table tools** tab, click **Mark as date table**.
4. Turn the setting on, choose **date_day** as the date column, and click
   **Save**. Power BI checks that every day appears once; it will pass.

---

## Part 4: Apply the colour theme

1. Go back to **Report view** (first icon).
2. On the **View** tab, click the small down-arrow at the right of the
   **Themes** gallery.
3. Click **Browse for themes**, go to the project's `powerbi` folder,
   choose `theme.json` and click **Open**.
4. A message confirms the theme was imported.

The theme sets the chart colours, a light grey page background, light
gridlines and the fonts. The colour order was checked with a palette
validator so neighbouring colours stay distinguishable for people with
common colour-vision differences. The orange used for the second line is
light on white, so that line gets a text label at its end (Part 6) rather
than relying on colour alone.

---

## Part 5: Add the measures

### 5.1 Paste and run the DAX file

1. Click **DAX query view** (fourth icon on the left bar).
2. Open [`measures.dax`](measures.dax) in any text editor, select all
   (**Ctrl + A**), copy (**Ctrl + C**) and paste it into the query
   window (**Ctrl + V**).
3. Click **Run**. Four result tables appear at the bottom. Switch between
   them with the **Result 1 of 4** dropdown.
4. Compare each result with the `Expected` comments in the file. The grid
   rounds to 2 decimals, so 0.9953 shows as 1:
   - Result 1: complaints 6945879, same period LY 4930446, yoy growth
     0.41, yoy ex credit reporting 0.07, credit reporting share 0.91,
     timely 1, relief 0.31.
   - Result 2: Personal loan yoy 0.65 at the top, Money transfer −0.54 at
     the bottom, Student loan timely 0.64.
   - Result 3: MOHELA timely 0.28 and benchmark 0.02.
   - Result 4: 9 flagged issues, 193.0 per 100k.

### 5.2 Save the measures into the model

Running the code only tests the measures; it does not keep them.

1. Click **Update model with changes** at the top.
2. If that button is greyed out or shows **(0)**, use the small grey link
   **Update model: Add new measure** that sits just above each `MEASURE`
   line instead. Scroll to the top and click each link in turn, 17 in
   total. Each link disappears once its measure is added.
3. Check the **Data** pane: the measures now appear inside their tables
   with a calculator icon. For example, `Total Complaints` is inside
   `mart_monthly_product`.
4. Press **Ctrl + S** to save (see Part 7 for the file name).

### 5.3 Format the measures

Formatting decides how numbers look on cards and labels.

1. Click **Table view** (second icon).
2. In the Data pane, click the measure `Total Complaints`. The **Measure
   tools** tab appears at the top.
3. In its **Format** dropdown choose **Whole number**, then click the
   **comma** button ( **,** ) next to it to turn on the thousands separator.
4. Do the same (Whole number + comma) for **Complaints ex Credit
   Reporting** and **Complaints Same Period LY**.
5. Click **YoY Growth**. In **Format** choose **Percentage**, and in the
   decimal-places box next to it type **1**.
6. Do the same (Percentage, 1 decimal) for **Credit Reporting Share**,
   **Timely Rate**, **Relief Rate**, **Company Relief Rate**, **Company
   Timely Rate**, **Product Relief Benchmark** and **Relief Gap vs
   Product**.
7. Set **Flagged Issues Latest Month**, **Alert Threshold** and
   **Flagged Complaints** to **Whole
   number**.
8. Set **Complaints per 100k ex Credit Reporting** to **Decimal number**
   with **1** decimal place.

### 5.4 Format the page 3 table measures

Still in Table view:

1. Click the measure **Flagged 12-Month Average** (in
   `mart_emerging_issues`). Set **Format** to **Decimal number**, **1**
   decimal place, and turn on the **comma**.
2. Click **Flagged z**. Set **Decimal number**, **2** decimal places.

### 5.5 Optional tidy-up

To stop yourself accidentally using the wrong copy of a column, hide the
mart columns that the lookup tables replace. In the Data pane, right-click
each one and choose **Hide in report view**:
- `mart_monthly_product` → `month_start` and `product_group`
- `mart_emerging_issues` → `month_start`

Do **not** hide `mart_emerging_issues[product_group]`: page 3's table uses it.

---

## Part 6: Build the pages

### What you are building

Each page has a draft mockup in `docs/mockups/`, shown at the start of
each page below. They were drawn by
[`scripts/render_dashboard_mockups.py`](../scripts/render_dashboard_mockups.py)
from the same tables. **They are matplotlib drawings, not Power BI
screenshots.** Layout, fields, colours and numbers match what you will
build; Power BI's own fonts, padding and axis ticks will look slightly
different.

To redraw them after a data refresh:

```powershell
.venv\Scripts\python scripts\render_dashboard_mockups.py
```

### Skills you will use on every page

Read these once. The page steps below refer back to them.

**A. Set the page size.** Click an empty part of the canvas (so no visual
is selected). In Visualizations, click **Format page** (the paintbrush).
Open **Canvas settings** and set **Type** to **16:9**. That page is now
1280 × 720 pixels.

**B. Add a visual.** Click an empty part of the canvas first, so you do not
change an existing visual. Then click the visual's icon in the
Visualizations gallery. Hover over the icons to see their names. An empty
box appears on the canvas.

**C. Put fields into a visual.** With the visual selected, open **Build
visual** in the Visualizations pane. Drag a field from the Data pane into
the named well (for example *X-axis*). You can also tick the field's
checkbox, but dragging lets you choose the well.

**D. Rename a field for one visual.** In the well, double-click the field
name (or click its down-arrow and choose **Rename for this visual**), type
the new label and press **Enter**. Only the label changes; the measure or
column keeps its real name.

**E. Set exact size and position.** Select the visual, open **Format
visual → General → Properties**. Under **Size** type the **Height** and
**Width**; under **Position** type **Horizontal** (distance from the left)
and **Vertical** (distance from the top). All numbers are pixels. Using
the numbers in this guide makes your page match the mockup.

**F. Set the visual's title.** **Format visual → General → Title**: turn
**Title** on and type the **Text**. **Subtitle** is just below it and has
its own switch.

**G. Filter one visual.** Select the visual and open the **Filters** pane.
Under **Filters on this visual**, drag the field you want to filter into
**Add data fields here**. Its filter card opens: choose **Basic
filtering** and tick the value (for example **True**). To show only the
top few items, choose **Top N** as the filter type instead (step-by-step
on page 2).

**H. Add a text box.** On the **Insert** tab click **Text box**. Type the
text. To style it, select the text with the mouse; a small toolbar appears
with font, size, bold and colour. For grey text, open the colour picker,
choose **More colours** and type `#666666`.

**I. Copy a visual.** Select it, press **Ctrl + C** then **Ctrl + V**. The
copy appears slightly offset; set its position with skill E and swap its
field.

---

### Page 1: Trends

![Page 1 mockup](../docs/mockups/01_trends_mockup.png)

**What this page answers:** how many complaints came in, how fast that is
growing, and which products drive it.

#### 1.1 Set up the page

1. Double-click the page tab at the bottom (`Page 1`), type `Trends` and
   press **Enter**.
2. Set the page to 16:9 (skill A).

#### 1.2 Title and subtitle

1. Add a text box (skill H) and type two lines:
   - `Consumer complaints: what is growing`: select it, set size **20**,
     bold.
   - `CFPB complaints received Jan 2024 to Nov 2026. Timely and relief
     rates use only months up to Sep 2026, when most complaints are
     closed.`: set size **10**, colour `#666666`.
2. Position (skill E): Horizontal **24**, Vertical **10**, Width **900**,
   Height **60**.

#### 1.3 Date slicer

A slicer is an on-page filter the viewer can change.

1. Add a **Slicer** visual (skill B; the icon is a funnel with lines).
2. Drag `dim_date` → `date_day` into the **Field** well.
3. The slicer shows two date boxes and a slider. This style is called
   **Between**. If it looks different, go to **Format visual → Visual →
   Slicer settings → Options → Style** and choose **Between**.
4. Rename the header: **Format visual → Visual → Slicer header → Title
   text** → `Date received`.
5. Click in the first date box and type **1 January 2026**, then in the
   second box **30 November 2026**. Power BI uses your Windows date
   format, so this may show as 01-01-2026 or 1/1/2026.
6. Position: Horizontal **24**, Vertical **76**, Width **300**, Height
   **48**.

#### 1.4 Product slicer

1. Add another **Slicer**.
2. Drag `dim_product_group` → `product_group` into **Field**.
3. **Format visual → Visual → Slicer settings → Options → Style** →
   **Dropdown**.
4. Slicer header title text: `Product group`.
5. Leave nothing selected, which means "All".
6. Position: Horizontal **340**, Vertical **76**, Width **220**, Height
   **48**.

#### 1.5 The five cards

A card shows one big number.

1. Add a **Card** visual (the icon with "123"). If your Power BI shows
   both **Card** and **Card (new)**, use **Card**.
2. Drag the measure **Total Complaints** (in `mart_monthly_product`) into
   the **Fields** well.
3. It probably shows **7M**. Fix it: **Format visual → Visual → Callout
   value → Display units** → **None**. It now shows **6,945,879**.
4. Position: Horizontal **24**, Vertical **132**, Width **237**, Height
   **92**.
5. Copy this card four times (skill I). For each copy, remove the old
   field from the **Fields** well (click the **×** next to it) and drag in
   the new measure, then set the position. All four are at Vertical
   **132**, Width **237**, Height **92**:
   - **YoY Growth**: Horizontal **273**. Should show **40.9%**.
   - **Credit Reporting Share**: Horizontal **522**. Should show **91.2%**.
   - **Timely Rate**: Horizontal **770**. Should show **99.5%**.
   - **Relief Rate**: Horizontal **1019**. Should show **31.3%**.

If a card shows a different value, check the date slicer is still 1 Jan
2026 to 30 Nov 2026 and no product is selected.

#### 1.6 Line chart: monthly complaints

1. Add a **Line chart** visual.
2. Drag `dim_date` → `month_start` into **X-axis**. If it appears as a
   *Date Hierarchy* (Year, Quarter, Month, Day), click the down-arrow next
   to it in the well and choose **month_start** instead.
3. Drag the measures **Total Complaints** and **Complaints ex Credit
   Reporting** into **Y-axis**.
4. In **Format visual → Visual**:
   - **X-axis → Type** → **Continuous**. Turn the X-axis **Title** off.
   - **Y-axis** → turn its **Title** off.
   - **Legend** → off.
   - **Series labels** → on, and set its text colour to `#191919`. This
     writes each line's name at its right end, so nobody has to match
     colours to a legend. If your version has no *Series labels* option,
     leave the **Legend** on instead.
5. Title (skill F): `Monthly complaints, all months loaded`.
6. Position: Horizontal **24**, Vertical **236**, Width **760**, Height
   **460**.

#### 1.7 Bar chart: change versus last year

1. Add a **Clustered bar chart** (horizontal bars).
2. Drag `dim_product_group` → `product_group` into **Y-axis**, and the
   measure **YoY Growth** into **X-axis**.
3. Drag **Total Complaints** and **Complaints Same Period LY** into
   **Tooltips**. Hovering over a bar then shows the counts behind the
   percentage.
4. Sort it: click the **…** (More options) at the top-right corner of the
   visual → **Sort axis** → **YoY Growth**, then again **…** → **Sort
   axis** → **Sort descending**.
5. In **Format visual → Visual**: turn **Data labels** on; under
   **X-axis** turn **Values** and **Title** off; under **Y-axis** turn
   **Title** off.
6. Title: `Change vs same months last year`.
7. Position: Horizontal **796**, Vertical **236**, Width **460**, Height
   **410**.

Check: the top bar is **Personal loan 64.8%** and the bottom one is
**Money transfer -53.9%**.

#### 1.8 Note under the bar chart

1. Add a text box with: `Money transfer's fall reflects a January 2025
   surge in the base year (INSIGHTS F2), not fewer problems.` Size **9**,
   colour `#666666`.
2. Position: Horizontal **796**, Vertical **654**, Width **460**, Height
   **42**.

#### 1.9 Stop the date slicer from cutting the line chart

The cards and bars should follow the date slicer, but the line chart
should always show the full history.

1. Click the **date slicer** to select it.
2. On the **Format** tab in the ribbon, click **Edit interactions**.
   Small icons appear at the top of every other visual.
3. On the **line chart**, click the **None** icon (a circle with a line
   through it).
4. Click **Edit interactions** again to leave this mode.

Change the dates and check that the cards change while the line chart does
not. Then set the dates back to 1 Jan 2026 – 30 Nov 2026 and save.

---

### Page 2: Companies

![Page 2 mockup](../docs/mockups/02_companies_mockup.png)

**What this page answers:** within one product, which companies answer
late or rarely give relief, compared with the product as a whole.

#### 2.1 Set up the page

1. Click the **+** next to the page tabs to add a page, rename it
   `Companies`, and set it to 16:9 (skill A).
2. Add a text box. Title `How companies respond, by product` (20, bold),
   then the subtitle (10, `#666666`): `12 months to 30 Sep 2026. Companies
   with at least 100 complaints in the product. A low relief rate is a
   prompt to look closer, not proof of poor treatment.`
3. Position: Horizontal **24**, Vertical **10**, Width **1000**, Height
   **60**.

#### 2.2 Product buttons (tile slicer)

1. Add a **Slicer** with `dim_product_group` → `product_group`.
2. **Format visual → Visual → Slicer settings**:
   - **Options → Style** → **Tile**. The products become buttons in a row.
   - **Selection → Single select** → on. Only one product can be chosen,
     because comparing companies across a mix of products would mislead.
3. Turn **Slicer header** off.
4. Click **Student loan** to select it.
5. Position: Horizontal **24**, Vertical **76**, Width **1232**, Height
   **36**.

#### 2.3 Company table

1. Add a **Table** visual.
2. Drag these into the **Columns** well, in this order, renaming each
   (skill D):
   - `mart_company_scorecard` → `company_name` → rename to `Company`
   - `mart_company_scorecard` → `complaints`. It shows as *Sum of
     complaints*; rename it to `Complaints`.
   - measure **Company Timely Rate** → `Timely rate`
   - measure **Company Relief Rate** → `Relief rate`
   - measure **Product Relief Benchmark** → `Product relief`
   - measure **Relief Gap vs Product** → `Relief gap`

   These four measures are inside the **`mart_company_scorecard`** table in
   the Data pane (calculator icon). **Do not** use *Timely Rate* or *Relief
   Rate* from `mart_monthly_product`, or the `timely_rate` / `relief_rate`
   columns. The monthly table has no company column, so its measures
   would show the same whole-product number on every company row, and
   over a different time window.
3. Show only the ranked companies (skill G): drag
   `mart_company_scorecard` → `is_ranked` into **Filters on this visual**,
   choose **Basic filtering** and tick **True**.
4. Sort by complaints: click the **Complaints** column header in the
   table. Click again if the arrow points the wrong way; the largest
   should be at the top.
5. In **Format visual → Visual**:
   - **Totals** → off. A total row of rates would not mean anything.
   - **Grid → Options → Row padding** → **8**, to make rows easier to read.
6. Title: `Ranked companies in the selected product`.
7. Position: Horizontal **24**, Vertical **124**, Width **780**, Height
   **572**.

#### 2.4 Colour the Relief gap column

The colour shows at a glance which companies are below (red) or above
(blue) their product.

1. With the table selected, in the **Columns** well click the down-arrow
   next to **Relief gap** → **Conditional formatting** → **Background
   colour**.
2. In the window that opens:
   - **Format style**: **Gradient**.
   - Tick **Add a middle colour**.
   - **Minimum**: *Lowest value*, colour `#ec4647` (red). To type a
     colour, click the colour box → **More colours** → type the code.
   - **Centre**: change the dropdown to **Number**, value **0**, colour
     `#efefef` (light grey).
   - **Maximum**: *Highest value*, colour `#257de0` (blue).
3. Click **OK**.

#### 2.5 Note under the table

1. Add a text box: `Relief gap = company relief rate minus the product's.
   Red = below the product, blue = above.` Size **9**, colour `#666666`.
2. Position: Horizontal **30**, Vertical **640**, Width **760**, Height
   **24**. If it covers the last table row, move it a little lower.

#### 2.6 Bar chart: late responses, top 5

1. Add a **Clustered bar chart**.
2. Drag `mart_company_scorecard` → `company_name` into **Y-axis** and
   `untimely_complaints` into **X-axis**. It sums automatically.
3. Keep only the top 5 companies. Open the **Filters** pane. Under
   **Filters on this visual**, expand the **company_name** card:
   - **Filter type** → **Top N**.
   - **Show items** → **Top**, and type **5**.
   - **By value** → drag `untimely_complaints` into that box.
   - Click **Apply filter**.
4. In **Format visual → Visual**: **Data labels** on; under **X-axis**
   turn **Values** and **Title** off; under **Y-axis** turn **Title** off.
5. Title: `Complaints not answered in time, top 5`.
6. Position: Horizontal **816**, Vertical **124**, Width **440**, Height
   **572**.

**Ties still add bars.** Top N keeps every company tied at the cut-off.
For Prepaid card, 4th to 6th place all have 5 late complaints, so the chart
shows 6 bars. That is correct behaviour, not an error.

**Why top 5 and not top 10?** For student loans the 6th and 7th companies
both have 9 late complaints. Power BI's Top N keeps ties, so "top 10" would
show 11 bars. Two companies account for almost all late responses, and the
top 5 shows that clearly.

**Check with Student loan selected:**
- The table has **12** companies. MOHELA: 7,154 complaints, timely 27.6%,
  relief 0.6%, product relief 1.7%, gap −1.1%. "Servicer under contract
  with Federal Student Aid": 1,620 complaints, timely 0.0%.
- The bars read MOHELA 5,180, Servicer… 1,620, EdFinancial Services 17,
  Ascent Holding Co 13, Federated Student Loan Services 12.

---

### Page 3: Early warning

![Page 3 mockup](../docs/mockups/03_early_warning_mockup.png)

**What this page answers:** which issues jumped unusually in the latest
month, and which states complain most for their population.

#### 3.1 Set up the page

1. Add a page, rename it `Early warning`, and set it to 16:9.
2. Text box: `What to look at next` (20, bold), then (10, `#666666`):
   `Issues whose November 2026 count is at least 2 standard deviations
   above their previous 12 months, with at least 50 complaints.`
   Position: Horizontal **24**, Vertical **10**, Width **1000**, Height
   **60**.

#### 3.2 Card: number of flagged issues

1. Add a **Card** with the measure **Flagged Issues Latest Month**. It
   should show **9**.
2. Position: Horizontal **24**, Vertical **76**, Width **200**, Height
   **92**.

#### 3.3 Reading tip

1. Text box: `How to read this page` (12, bold), then (10, `#666666`):
   `Click an issue in the table: the line chart shows its monthly count
   and the level it had to cross to be flagged (12-month mean + 2 SD).`
2. Position: Horizontal **236**, Vertical **76**, Width **536**, Height
   **92**.

#### 3.4 Table: flagged issues

This table uses three measures that already contain the "November 2026,
flagged only" condition. Do **not** add visual filters to it. If the table
is filtered with `is_latest_month` / `is_emerging` in the Filters pane,
clicking a row passes those filters on to the line chart too, and the
line chart shows only one dot (November).

1. Add a **Table** and drag into **Columns**, renaming each (skill D):
   - `mart_emerging_issues` → `product_group` → `Product`
   - `mart_emerging_issues` → `issue` → `Issue`
   - measure **Flagged Complaints** → `Complaints`
   - measure **Flagged 12-Month Average** → `12-month avg`
   - measure **Flagged z** → `z`
2. The table starts out listing every product and issue, then shrinks to
   **9 rows** once the measures are in. Power BI hides rows where every
   measure is blank, and the measures are blank for anything not flagged
   in November 2026.
3. Open the **Filters** pane and check that **Filters on this visual**
   holds no `is_latest_month` or `is_emerging` filter. If one is there,
   remove it (the **×** on its card).
4. Click the **z** column header so the largest z is at the top (5.09).
5. **Format visual → Visual → Totals** → off. A total of z-scores means
   nothing.
6. Title: `Flagged in November 2026`.
7. Position: Horizontal **24**, Vertical **180**, Width **748**, Height
   **290**.
8. Stop row clicks from changing the card: with the table selected, go to
   **Format → Edit interactions** and click **None** on the **Flagged
   Issues** card and on the state bar chart. Click **Edit interactions**
   again to finish. The card then always shows 9, and clicking a row
   filters only the line chart.

#### 3.5 Line chart: one issue's history

1. Add a **Line chart**.
2. **X-axis**: `dim_date` → `month_start` (not the hierarchy).
3. **Y-axis**: `mart_emerging_issues` → `complaints` (rename to
   `Complaints`) and the measure **Alert Threshold**.
4. In **Format visual → Visual**:
   - **Legend** on, **Position: Top left**; **Series labels** off. Series
     labels sit at the end of each line, and for issues whose count ends
     close to the threshold (for example Credit card, *Closing your
     account*: 728 against about 670) Power BI hides one label to avoid an
     overlap. A legend names both lines for every issue. The mockup shows
     series labels because its example issue ends well above the line.
   - **X-axis → Type** → **Continuous**; axis titles off.
   - **Lines**: choose **Alert Threshold** in the series dropdown at the
     top of the section, then set **Line style** → **Dashed** and
     **Width** → **1.5**.
   - Under **Lines → Colours** (or **Colours**), set **Alert Threshold**
     to `#666666` (grey). The threshold then reads as a reference line,
     not as a second data series.
5. Title: `Click an issue in the table to see its history`.
6. Position: Horizontal **24**, Vertical **482**, Width **748**, Height
   **214**.

Now **click the first row of the table** (Money transfer · *Money was not
available when promised*). The line chart shows only that issue: the blue
line is its monthly count and the dashed grey line is the level it had to
cross. The dashed line starts in January 2025, the first month with 12
months of history. With no row selected, the chart adds up all issues and
the threshold is blank, because a threshold only makes sense for one
issue. The mockup shows the chart with the first row selected.

#### 3.6 Bar chart: complaints per 100,000 residents

1. Add a **Clustered bar chart**.
2. **Y-axis**: `mart_state_rates` → `state_name`. **X-axis**: the measure
   **Complaints per 100k ex Credit Reporting**.
3. Keep the top 10 (as in 2.6): Filters pane → **state_name** card →
   **Top N**, **Top 10**, **By value** = the measure → **Apply filter**.
4. Sort by the measure, descending (**…** → **Sort axis**).
5. In **Format visual → Visual**: **Data labels** on; X-axis **Values**
   and **Title** off; Y-axis **Title** off.
6. Title: `Complaints per 100,000 residents, excl. credit reporting`.
   Turn **Subtitle** on with the text `Dec 2025 – Nov 2026, top 10`.
7. Position: Horizontal **784**, Vertical **76**, Width **472**, Height
   **620**.

**Why exclude credit reporting?** With it, some states look implausible
(Mississippi 7,327 per 100k). Without a consumer ID we cannot tell whether
that is many people or a few heavy filers.

**Check:** Georgia 377.8, Mississippi 335.2, South Carolina 332.5, Florida
299.4, District of Columbia 289.1, …, 10th Alabama 249.1. The 11th state
is 226.6, so there is no tie at the cut-off.

---

## Part 7: Save and take screenshots

1. **File → Save as → Browse this device.** Go to the project's `powerbi`
   folder (`D:\cfpb-complaint-risk-monitor\powerbi\`), name the file
   `complaint_risk_monitor`, keep the type **Power BI file (\*.pbix)** and
   click **Save**.
2. For each page:
   - Click the page tab, and on the **View** tab choose **Fit to page**.
   - Click an empty part of the canvas so no visual is selected.
   - Press **Win + Shift + S**, drag a box around just the canvas, then
     click the pop-up notification and save the image.
3. Use these names in the project folder:
   - `docs/screenshots/01_trends.png`
   - `docs/screenshots/02_companies.png` (the saved one uses Prepaid card:
     with Student loan, MOHELA's long name pushed the Relief gap column
     out of view)
   - `docs/screenshots/03_early_warning.png` (with the first table row
     clicked)

The `.pbix` file holds only the summary tables, not the raw complaint
rows, and not your database password. Its size is checked before it is
committed.

---

## Troubleshooting

**"Could not connect" or "connection refused".** Docker is not running.
Start Docker Desktop and wait until `cfpb_postgres` is healthy, then try
again.

**DAX error "Cannot find table mart_monthly_product".** A query still has
the `marts ` prefix. Go to **Home → Transform data** and rename it (Part 2).

**"Update model with changes (0)" is greyed out.** Use the **Update model:
Add new measure** link above each measure instead (Part 5.2).

**A card shows "7M" instead of 6,945,879.** Set the card's **Callout
value → Display units** to **None**.

**YoY Growth is blank.** The date slicer starts before 2025, so there is
no full year before it to compare with. This is intended.

**Relief gap is 0.0% on every row and the column stays grey.** Product
relief is showing each company's own rate instead of the product's. Check
that the *Product relief* field in the table really is **Product Relief
Benchmark** (hover over it in the Columns well), and that its formula
matches measure 10 in `measures.dax`. With Bank account selected, every row
should show 18.4%.

**Product relief and Relief gap are blank.** More than one product is
selected. Turn on **Single select** in the page 2 slicer.

**The page 3 line chart shows one dot (November 2026) after clicking a row.**
The table has visual filters (`is_latest_month`, `is_emerging`), and a
row click passes them on to the line chart. Remove those filters and use
the three *Flagged …* measures instead (step 3.4).

**The flagged-issues card shows 1 instead of 9.** A table row is selected and
cross-filters the card. Set the card to **None** in Edit interactions
(step 3.4, point 8).

**The Alert Threshold label does not appear, though "Show for this series" is on.**
The two lines end too close together, so Power BI hides one series label.
Use the legend at the top left instead (step 3.5).

**Alert Threshold line is missing.** No table row is selected, or that
month has less than 12 months of history. Click a row in the page 3 table.

**A cross-filter does nothing, or numbers look doubled.** Open **Manage
relationships** and check there are exactly the five relationships from
Part 3, all *1 to many* and *Single*.

**Cards differ from the expected numbers.** Check that the date slicer is
1 Jan 2026 – 30 Nov 2026, no product is selected, and no filter was added
to the cards by mistake (Filters pane → *Filters on this visual*).
