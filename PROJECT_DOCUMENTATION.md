# Project Documentation: Customer Segmentation & RFM Analysis (AI-Assisted)

**Author:** Shreyansh
**Tools:** PostgreSQL (pgAdmin, psql) · Power BI Desktop · DAX · Claude (Anthropic) as AI assistant

This document is the full build log of the project: what I planned, what I did, in what order, why each decision was made, and what went wrong along the way. The README gives the short version.

---

## 1. Project overview

**Business question:** Which customer segments will give the highest ROI on a retention campaign?

**What I planned to analyse**
- RFM scoring
- Grouping customers into segments: Champions, Loyal, At Risk, Lost

**Where I planned to use AI**
- Code and DAX operations
- Choosing a colour scheme
- Deciding and reasoning about segmentation parameters
- Creating and generating more valuable insights

**Original execution plan (from my notes)**

| Order | Step |
|---|---|
| 1st | Data cleaning in SQL |
| 2nd | Basic and advanced EDA using AI and PostgreSQL (pgAdmin) |
| 3rd | Creating reports (views, final table) |
| 4th | Power BI DAX operations for visuals |
| 5th | Final dashboard for the project |

**How the plan changed in practice**

| Planned | What actually happened | Why |
|---|---|---|
| Views for reports | Final tables instead of views | Static dataset; a view would rerun the expensive deduplication on every access |
| Segmentation then dashboard | Added a **backtest** and an **ROI model** between them | RFM scores say who customers are, not how much a retention campaign pays back |
| Product insights | Dropped | The question is about segments' retention ROI, not product mix |
| Many segments | Exactly **4** | More than 4 was overload for the decision being supported |
| 3-page dashboard | Kept 3 pages, with a monthly revenue trend added to Page 1 | Shows seasonality and revenue mix by segment |

---

## 2. How I worked with AI

- I set up a Claude chat as my supporting analyst for this project and prompted it using the **RTF framework** (Role, Task, Format): I gave it a role (senior data/product analyst), a task (help build a customer segmentation and RFM dashboard) and a format (step-by-step guide and consultation).
- Claude drafted SQL and DAX and suggested reasoning; **I ran every query myself** in pgAdmin / Power BI, pasted back the outputs and screenshots, and Claude reviewed them.
- I **cross-checked values and corrections** instead of accepting output blindly; several AI suggestions were wrong or needed changing (see Section 7).
- Things I learned from the AI that I did not know before: stock codes can carry colour or variant suffixes (for example `15327B`), and why the RFM snapshot date must be the data's last date rather than `NOW()`.

---

## 3. Work log (in order)

### Stage 1: Exploring and loading the data

1. Opened the CSV in Excel to get a rough look at the dataset.
2. Noted the columns and what looked wrong:

| Column | What I noticed |
|---|---|
| Invoice | Inconsistent values |
| Stock Code | Inconsistent values |
| Description | Empty / blank spaces / nulls |
| Quantity | Negative values |
| Invoice Date | (checked format) |
| Price | Negative values |
| Customer ID | Null values |
| Country | (checked) |

3. Created a database named **Customer Segmentation & RFM Analysis Project**.
4. Created an empty table with all columns as **TEXT** (table: `online_retail_raw`), so the import could not fail or silently change values.
5. Used the **psql tool** to copy the data from the CSV into the table.
6. Hit a minor error because of a **typo in the table name**; dropped the table, recreated it with the same columns and the correct spelling, and ran the copy again.
7. Copy succeeded; confirmed with `SELECT *` on the raw table.

### Stage 2: Setting up AI assistance

8. Set up Claude as the assistant for the project and wrote prompts with the RTF framework.
9. Claude proposed an overall roadmap (frame the question, clean, RFM, segments, Power BI model, DAX, dashboard, packaging) and listed common issues in transactional data.

### Stage 3: Typecasting (raw to typed)

10. Asked for queries to type-cast each column. Approach used: keep the raw table as all TEXT, then build `typed_sales` with explicit casts.

| Column | Type | Reason |
|---|---|---|
| invoice | VARCHAR | Cancellations start with `C` |
| stock_code | VARCHAR | Codes like `85123A` and `POST` |
| description | VARCHAR | Free text; empty strings turned into NULL |
| quantity | INTEGER | Whole units |
| invoice_date | TIMESTAMP | Needed for recency and time series |
| price | NUMERIC(10,2) | Never FLOAT for money |
| customer_id | INTEGER (via NUMERIC) | Handles values like `17850.0` |
| country | VARCHAR | Standardised text |

11. Ran a check for rows that would break each cast before creating the typed table, and verified the resulting data types from `information_schema.columns`.

### Stage 4: Cleaning (`clean_sales`)

12. Created `clean_sales` from `typed_sales`: calculated **revenue = quantity × unit price**; removed rows with null customer ID, non-positive quantity or price, duplicates, and cancellation invoices starting with `C` (which also had zero or wrong price and quantity).
13. **Decision: created `clean_sales` as a table, not a view.** The dataset is static, so computing once is faster than rerunning the deduplication window function on every access.
14. Added indexes on `customer_id`, `invoice_no`, `invoice_date`, ran `ANALYZE`, and validated the table (row counts, min quantity and price greater than 0, no null customers, date range matches the source).
15. Wrote the data-quality log (Section 5).

### Stage 5: Stock-code handling

16. Noticed stock codes were inconsistent, including values ending in letters. I did not know stock codes could carry colour or variant letters (for example `15327B`), so I asked Claude and learned the pattern: product codes are 5 digits with an optional letter suffix; letters-only codes (`POST`, `M`, `D`, `DOT`, `BANK CHARGES`, `ADJUST` and similar) are postage, manual entries, discounts or fees.
17. Ran row checks on the stock-code column: row counts per code type, and odd values such as `POST` and `M`.
18. Standardised the column with `UPPER(TRIM())`.
19. Created an **`is_product` flag** by extracting codes that match the valid product pattern. Rows are flagged, not deleted, so the decision stays auditable. 2,803 rows (0.4% of clean rows) are non-product.
20. **Scope decision (mine):** Claude had also suggested a `product_family` column and a `dim_product` table for product-level insights. I decided against them, because the business question is about segment retention ROI, not product segmentation. I kept `is_product`, which protects the Monetary and Frequency values, and never built `dim_product`. The `product_family` column was still added to `clean_sales` by the `ALTER TABLE` in `02_clean_sales.sql`, but no later step uses it.

### Stage 6: Designing the segmentation

21. **Snapshot date:** I asked why we don't use `NOW()` for recency. Answer: the data ends in December 2011, so `NOW()` would give every customer thousands of days of recency and make averages and thresholds meaningless. The snapshot is **max invoice date + 1**.
22. **Why a backtest:** RFM scores describe past behaviour; they don't say who comes back or what a returning customer is worth. A backtest segments customers at an earlier **cutoff (2011-09-09)** and observes the following **90 days**, giving real return rates and revenue per returner.
23. **Decision (mine): 4 segments only**, replacing Claude's first 9-segment design. Rules:

| Segment | Rule |
|---|---|
| Champions | R ≥ 4, F ≥ 4, M ≥ 4 |
| Loyal Customers | R ≥ 4 (not Champions), or R = 3 with F ≥ 4 |
| At Risk | R = 3 (remaining), or R ≤ 2 with F ≥ 3 |
| Lost | R ≤ 2 and F ≤ 2 |

24. Dropped and recreated `segment_backtest` with the 4-segment `CASE` (a table does not update when the query text changes, so it must be rebuilt).
25. **Sanity check passed:** return rates fell in the expected order: Champions 80.9% > Loyal 50.9% > At Risk 28.9% > Lost 17.3%, with over 1,000 customers per segment.

### Stage 7: Segment economics and current segments

26. Built **`segment_economics`** (one row per segment: natural return rate, revenue per returner, revenue per customer). It is a "rate card" from the past, not a list of who to target.
27. **Rebuilt `rfm_scores` and `customer_segments`** (they pre-dated the `is_product` filter and the 4-segment decision) with product rows only, the snapshot date, and the exact same `CASE` as the backtest, so the backtest rates apply to today's segments. Current segment sizes: 1,281 / 1,573 / 1,484 / 1,514 = **5,852 customers**.

### Stage 8: ROI model

28. Built **`segment_roi`** from today's segment sizes plus the backtest rates, using placeholders: **10% uplift, 30% margin, £2 per contact**.
29. A campaign can only win customers who would **not** have returned anyway, so uplift is applied to `(1 − natural return rate)`. Columns kept for explainability: customers, natural return %, extra returners, incremental revenue, incremental profit, campaign cost, net profit, ROI, break-even uplift. I agreed to keep the full chain of columns so the dashboard can explain where the ROI comes from.
30. Default results: ROI 4.84 / 4.14 / 4.78 / 5.05 (Champions / Loyal / At Risk / Lost); total ROI 4.69 on £11.7k spend.

### Stage 9: Robustness and data-quality checks

31. Repeated the backtest at three cutoffs (2011-06-09, 2011-07-24, 2011-09-09).
    - Stable: Loyal Customers rank last every time; return-rate order never changes.
    - Not stable: Champions, At Risk and Lost swap places 1 to 3 (ROIs within about 0.05 at the latest cutoff).
32. Insight: with one uplift for all segments, sliders can change ROI levels but never the ranking, because the ranking depends on `(1 − natural rate) × revenue per returner`, which is nearly equal for the top three. So the dashboard needs **a separate uplift slider per segment**.
33. Ran the data-quality log query (Section 5) and saved screenshots of both checks for the repo.

### Stage 10: Monthly revenue trend

34. **Decision (mine):** include a monthly revenue trend in the dashboard to see revenue trend and seasonality, instead of leaving it out. Built `monthly_segment_revenue` (month × current segment: revenue, active customers, orders).
35. Caveat recorded: the chart uses **current segment labels on past sales**, so the Lost line fades by construction. The chart is titled "Monthly Revenue by current segment", and December 2011 (partial month) is excluded and footnoted.

### Stage 11: Power BI model

36. Chose **Import** mode (small tables, static data, full DAX support, and the `.pbix` works for anyone without database access).
37. Imported `customer_segments`, `segment_economics`, `segment_roi`, `monthly_segment_revenue`. **Decision (mine):** left `segment_roi_by_cutoff` out of the model; it serves as methodology evidence and lives in the repo as screenshots.
38. Created `Dim_Segment` (with a sort order) as the central dimension, one-to-many relationships to the customer and monthly tables, and one-to-one to the economics and ROI tables. Created `Dim_Date` for the monthly trend, marked as a date table.
39. Created six **what-if parameters**: Uplift Champions, Uplift Loyal, Uplift At Risk, Uplift Lost (0% to 30%), Margin (10% to 60%), Cost Per Contact (£0.5 to £10).
40. Created measures: Customers, Total Revenue, Revenue per Customer, Revenue Share %, Customer Share %, Incremental Returners, Incremental Revenue, Incremental Profit, Campaign Cost, Net Profit, Retention ROI, Break-even Uplift. The iterator measures use `SUMX` over segments so total rows are sums, not averages.
41. **Verification:** first test showed all values at their minimums (uplift 0%, margin 10%, cost £0.5), giving ROI −1.00. Cause: the parameters were sitting at minimum values. Fixed by setting the sliders and setting defaults in the generated parameter measures. After the fix, ROI matched `segment_roi`.

### Stage 12: Dashboard build

42. **Colour scheme:** one colour per segment, used on every page (Champions green, Loyal blue, At Risk amber, Lost red); neutral colours for non-segment series.
43. **Page 1: Overview.** KPI cards, customers-by-segment donut, customer share vs revenue share, monthly revenue by current segment, segment slicer. Fixes: currency changed from $ to £, partial-month footnote, neutral bar colours so they do not clash with segment colours.
44. **Page 2: Segment Economics.** Return rate and revenue per returner bar charts, current-segment RFM table, written takeaways. I wrote the first takeaways myself; Claude corrected a few inaccurate multiples (for example, Champions order about 3x Loyal, about 4x At Risk and over 10x Lost) and I added the extra insights.
45. **Page 3: ROI Ranking.** Six assumption sliders (with an "Assumptions (not measured results)" label), ROI chart, net profit chart, workings table (extra returners, campaign cost, net profit, break-even uplift), and a recommendation box. I trimmed the table to five columns because ROI is already shown on the chart.
46. **Stress tests** (all passed after checking the numbers by hand):
    - Uplift 0% → ROI −1.00 for every segment.
    - Lost uplift 5% with cost £10 → ROI 0.17 / 0.03 / 0.16 / −0.40; total net profit −£1,060.
    - Margin 10% → ROI 0.71 to 1.02.
47. Final polish: data labels moved outside the bars (so short bars do not truncate labels), recommendation text corrected, sliders reset to defaults before export.

### Stage 13: Packaging

48. Saved the `.pbix`, exported a PDF, took screenshots (three default-state pages plus scenario screenshots), saved SQL scripts in order, and wrote the README and this documentation.

---

## 4. Decision log

| # | Decision | Made by | Reason |
|---|---|---|---|
| 1 | Load raw data as all-TEXT, then cast | AI suggestion, accepted | Prevents silent type guessing on import |
| 2 | `clean_sales` as a **table** | Me | Static data; faster downstream queries |
| 3 | Flag `is_product` instead of deleting non-product rows | AI suggestion, accepted | Auditable; protects RFM values |
| 4 | **Drop** product-level analysis | Me | Not needed for the business question |
| 5 | Snapshot date = max date + 1 | Settled after I questioned `NOW()` | Meaningful recency |
| 6 | Use a **backtest** for return rates | AI proposal, I questioned and accepted | Evidence instead of guessed rates |
| 7 | **4 segments** | Me | Easier to act on than 9 |
| 8 | Uplift applied to non-returners only | AI, after reviewing backtest results | A campaign cannot add value to customers who return anyway |
| 9 | Per-segment uplift sliders | AI proposal after the robustness review | One slider cannot change the ranking |
| 10 | Add monthly revenue trend | Me | Seasonality and revenue mix |
| 11 | Import mode in Power BI | AI recommendation | Self-contained file, full DAX |
| 12 | Leave `segment_roi_by_cutoff` out of Power BI | Me | Methodology evidence, not a dashboard output |
| 13 | Keep all intermediate ROI columns in SQL | Me | Easier to explain later |
| 14 | Trim Page 3 table to 5 columns | Me | ROI already on the chart; space for the recommendation box |

---

## 5. Data-quality log

| Step | Rows | Share of raw |
|---|---|---|
| Raw rows (`typed_sales`) | 1,067,371 | 100% |
| Missing `customer_id` | 243,007 | 22.8% |
| Cancellations (invoice `C%`) | 19,494 | 1.8% |
| Quantity ≤ 0 | 22,950 | 2.2% |
| Unit price ≤ 0 | 6,225 | 0.6% |
| **Final rows (`clean_sales`)** | **779,374** | **73.0%** |
| Non-product rows (flagged, kept) | 2,803 | 0.4% of clean rows |

Rule counts overlap (a cancellation usually also has a negative quantity), and deduplication removed additional rows, so the per-rule counts do not add up to the total removed.

---

## 6. Object inventory

**PostgreSQL tables**

| Table | Purpose |
|---|---|
| `online_retail_raw` | Raw data, all TEXT |
| `typed_sales` | Correct data types |
| `clean_sales` | Cleaned rows with revenue and `is_product` flag |
| `segment_backtest` | Customers segmented at 2011-09-09 with their next-90-day outcome |
| `segment_economics` | Return rate and revenue per returner by segment |
| `rfm_scores` | Current R/F/M values and scores |
| `customer_segments` | Current segment per customer |
| `segment_roi` | ROI model at default assumptions |
| `monthly_segment_revenue` | Revenue by month and current segment |

**Power BI**: `Dim_Segment`, `Dim_Date`, the four data tables above, six what-if parameter tables, and the measures listed in Stage 11.

**Pipeline:** `online_retail_raw` → `typed_sales` → `clean_sales` → `rfm_scores` → `customer_segments`; `clean_sales` → `segment_backtest` → `segment_economics`; `customer_segments` + `segment_economics` → `segment_roi`.

---

## 7. Problems faced, corrections and lessons

| Problem | What happened | Fix / lesson |
|---|---|---|
| Table-name typo | Copy command failed | Dropped and recreated the table with the correct name |
| Not knowing stock codes carry colour suffixes | Found inconsistent stock codes | Asked the AI, learned the pattern, built the `is_product` flag |
| Old tables out of date | `rfm_scores` and `customer_segments` were built before the `is_product` filter and 4-segment decision | Dropped and rebuilt with the same logic as the backtest |
| AI prediction: Champions would rank low on ROI | Data showed Champions at the top (their revenue per returner is 3 to 4 times higher) | Used the data, not the prediction |
| AI prediction: break-even uplift about 2.1% (At Risk) and 2.4% (Lost) | Actual values were 1.73% and 1.65% | Checked by hand; break-even equals assumed uplift divided by (ROI + 1) |
| AI prediction: ROI at 10% margin would be 1.0 to 1.7 | Actual range 0.71 to 1.02 | Margin scales profit linearly; verified by hand |
| First ROI formula used a flat uplift and backtest-date segment sizes | Overstated what a campaign could add and used old sizes | Applied uplift to non-returners only and used today's segment sizes |
| "At Risk are the most recoverable customers" in the recommendation | Not supported by any measured result | Replaced with a statement the data supports (higher natural return rate than Lost) |
| Sliders at minimum | ROI showed −1.00 and 0 extra returners | Set slider values and defaults in the parameter measures |
| Page 3 left at the stress-test margin | Charts contradicted the recommendation text | Reset to defaults before export |
| Bar labels cut off on short bars | "03" and "5K" shown for Loyal | Moved data labels outside the bars |
| `NTILE` tie-splitting | Same cutoff gave slightly different rates in two runs (for example 28.9% vs 29.8%) | Documented as a limitation; fixed frequency thresholds would remove it |

---

## 8. Assumptions and limitations

- Margin (30%) and cost per contact (£2) are assumptions; cost excludes discounts.
- Uplift (10%, equal across segments by default) is assumed; no campaign test data exists.
- One 90-day backtest window containing the Q4 peak; three cutoffs gave a stable bottom rank but an unstable top three.
- `NTILE` ties on frequency cause minor run-to-run differences.
- Revenue trend uses current segment labels on past sales.
- 22.8% of raw rows have no customer ID and cannot be segmented.
- Single UK retailer with a large wholesale share; results may not generalise.

**Conclusion that holds under these limits:** a retention campaign pays back for all four segments while contact cost stays low; Loyal Customers are consistently the weakest target; the best choice among Champions, At Risk and Lost depends on how much uplift a real campaign achieves, which only a live test can settle.

---

## 9. How to reproduce

1. Create the database and a raw `TEXT` table; load the CSV with `\copy`.
2. Run the SQL scripts in order (typecast, clean, RFM and segments, backtest and economics, ROI, robustness, monthly revenue, data-quality log).
3. Open the `.pbix`, point it at your database (Import mode) and refresh.
4. Leave sliders at 10% / 10% / 10% / 10% / 30% / £2.00 for the default view.
