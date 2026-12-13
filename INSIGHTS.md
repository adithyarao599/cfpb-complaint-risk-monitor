# Insights

Five findings from CFPB complaints received 2024-01-01 to 2026-11-30 (15,123,045 complaints, downloaded
2026-12-12). Every number below comes from a saved query; the source is named under each finding.
Response-quality figures (timely, relief) use complaints received up to 2026-09-30 only, because later
months were still largely "In progress" when downloaded (ADR-012).

**Read these as signals, not verdicts.** Complaints come from consumers who chose to complain; they are not
a sample of all customers, and a large company gets more complaints simply by having more customers.
The data has no consumer ID and, since the CFPB stopped publishing narratives, no complaint text.

---

## F1. Credit reporting is most of the volume, so every headline needs a "without it" version

- Credit reporting was **86.5%** of complaints in 2024, **88.4%** in 2025 and **91.2%** in 2026.
- It is concentrated: **3 companies** make up 80% of credit reporting complaints in the latest 12 months.
  Outside credit reporting it takes **109 of 3,964 companies** to reach 80%.
- Total complaints grew **40.9%** (January–November 2026 vs the same months of 2025). Without credit
  reporting, growth was **6.5%**; without credit reporting and money transfer (see F2), **16.5%**.
- Fastest-growing products outside credit reporting: personal loans **+64.8%**, mortgages **+49.9%**,
  vehicle loans **+32.1%**.

**So what.** A dashboard showing total volume is mostly a credit bureau dashboard. The two segments need
different responses: three companies to engage with on one side, a long tail of lenders and collectors on the other.

*Sources:* `analysis/sql/06_insights.sql` F1a, F1c, F1d; `analysis/sql/04_company_concentration_running_total.sql`.

---

## F2. A one-month surge in January 2025 distorts year-over-year comparisons

- Money transfer complaints went from **1,731** in December 2024 to **49,743** in January 2025 (about 29×),
  then **6,128** in February and **3,032** in March.
- Two companies account for most of January: **Block, Inc. (30,466)** and **Early Warning Services, LLC
  (16,521)**. Bank account complaints also rose from 4,798 to 18,367 that month.
- As a result, money transfer appears to fall **53.9%** in January–November 2026 vs 2025. That is a
  comparison against an inflated base, not evidence of improvement.

**So what.** Year-over-year growth needs a check for one-off events before anyone acts on it. The data does
not say why these complaints arrived in one month, and this project does not guess.

*Sources:* `06_insights.sql` F2a, F2b, F1c.

---

## F3. Student loan complaints are answered on time far less often, almost entirely because of two servicers

- In the 12 months to September 2026, **65.6%** of student loan complaints got a timely response.
  Every other product was between **90.8%** (debt management) and **99.9%** (credit reporting).
- **MOHELA** answered **27.6%** of its 7,154 complaints on time, and the entity the CFPB lists as
  **"Servicer under contract with Federal Student Aid"** answered **0%** of 1,620.
  Together they account for **98.1%** of late student loan responses (74.7% and 23.4%).

**So what.** This is a concentrated, specific problem, not a sector-wide one: one other large servicer,
EdFinancial Services, answered 98.9% of its 1,500 complaints on time.

*Sources:* `06_insights.sql` F3a, F3b.

---

## F4. Credit card complaints end in relief less often than in 2024, and the fall is inside the major issuers

- Closed credit card complaints ended with monetary or non-monetary relief **39.0%** of the time in 2024
  (75,989 closed complaints) and **26.9%** in the 12 months to September 2026 (96,250).
- The fall is not just a shift toward companies that give less relief. Among the eight issuers with the most
  recent complaints, the rate fell at seven, most sharply at Citibank (**57.9% → 43.3%**) and Synchrony
  (**28.7% → 19.8%**), and only slightly at Wells Fargo (28.8% → 27.4%). American Express was flat
  (22.6% → 22.8%).

**So what.** A falling relief rate can mean tougher complaint handling, more complaints without merit, or a
change in how outcomes are recorded. The data cannot tell these apart. It is a question to put to the issuers'
complaint teams, not a conclusion.

*Sources:* `06_insights.sql` F4a, F4b.

---

## F5. Five issues spiked in November 2026 under every method we tried

- The dbt mart flags an issue when its monthly count is at least 2 standard deviations above the previous 12
  months, with at least 50 complaints and a full year of history. The notebook re-scored every issue two more
  ways: with median/MAD on counts, and with median/MAD on the issue's **share** of its product.
- Five issues were flagged by all three in November 2026:
  - Credit card: *Closing your account* (728 complaints) and *Struggling to pay your bill* (213).
  - Personal loan: *Problem when making payments* (557).
  - Money transfer: *Managing, opening, or closing your mobile wallet account* (412) and *Money was not
    available when promised* (407, against a 12-month median of 246).
- Method matters: in January 2025 the mart flagged **62** issues, a market-wide surge, while the share-based
  score flagged **11**.

**So what.** These five are the review shortlist for November 2026. Issues flagged by only one method go on a
watch list. One month of agreement is still a signal, not a confirmed problem.

*Sources:* `analysis/notebooks/01_early_warning_validation.ipynb` (sections 2 and 4); `analysis/sql/01_mart_checks.sql` query 3.

---

## How to reproduce

```powershell
.\scripts\dbt.ps1 build
# then run any file in analysis/sql/ against the database, and open the notebook
```
