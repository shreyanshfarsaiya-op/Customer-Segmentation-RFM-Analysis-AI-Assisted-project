# Customer Segmentation & RFM Analysis: Which Segments Give the Highest Retention ROI?

**An AI-assisted data analytics project** | PostgreSQL · Power BI · DAX

> Built by Shreyansh with Claude (Anthropic) as the supporting AI. Every query was run, checked and decided on by me; see [How AI was used](#how-ai-was-used) and the full [Project Documentation](PROJECT_DOCUMENTATION.md).

---

## TL;DR

- **Champions** are 22% of customers but **68% of revenue**.
- A backtest shows return rates fall cleanly across segments: **Champions 80.9% → Loyal 50.9% → At Risk 28.9% → Lost 17.3%** (90-day window).
- At default assumptions (10% uplift, 30% margin, £2 per contact), **every segment pays back** (total ROI **4.69** on £11.7k spend). Champions, At Risk and Lost deliver comparable ROI; **Loyal Customers rank last** at all three backtest cutoffs.
- The ranking of the top three **changes with the time window and with the uplift assumed**, so the dashboard has a slider per segment instead of claiming one winner.
- The conclusion is **robust to margin but fragile to cost**: at £10 per contact, ROI falls to roughly 0.0 to 0.2.

## Business question

> **Which customer segments will give the highest ROI on a retention campaign?**

This is a *campaign-economics* question, not a product or marketing-mix question, so the project deliberately stays at customer-segment level.

## How AI was used

This is an AI-assisted project. Claude helped with:

| Area | What Claude did | What I did |
|---|---|---|
| SQL and DAX | Drafted queries and measures | Ran everything in pgAdmin / Power BI, checked outputs, fixed errors |
| Reasoning | Proposed segment rules, the backtest idea and the ROI formula | Set the scope, questioned choices, and made the final calls |
| Review | Reviewed screenshots and numbers | Re-ran tests and caught when a number or page state was wrong |

Examples of decisions that were mine: materialising `clean_sales` as a table instead of a view, restricting to **4 segments**, dropping product-level analysis, and adding the monthly revenue trend. Several early AI predictions turned out wrong when checked against the data (for example, which segment would rank lowest on ROI) and were corrected; these are listed in the documentation.

## Dataset

- **Online Retail II** (UK online gift retailer, transactions Dec 2009 to Dec 2011), **1,067,371 raw rows**.
- Columns: Invoice, StockCode, Description, Quantity, InvoiceDate, Price, Customer ID, Country.
- Currency: GBP (£).

## Tools

PostgreSQL (pgAdmin, psql for loading) · Power BI Desktop (Import mode) · DAX · Claude (AI assistant)

## Approach

```mermaid
flowchart LR
    A[online_retail_raw<br/>all TEXT] --> B[typed_sales]
    B --> C[clean_sales<br/>+ is_product flag]
    C --> D[rfm_scores]
    D --> E[customer_segments<br/>4 segments]
    C --> F[segment_backtest<br/>cutoff 2011-09-09]
    F --> G[segment_economics]
    E --> H[segment_roi]
    G --> H
    C --> I[monthly_segment_revenue]
    E --> I
    H --> J[Power BI dashboard]
    I --> J
    E --> J
    G --> J
```

1. **Load and type-cast.** Imported everything as TEXT first, then cast to proper types in `typed_sales`.
2. **Clean.** Removed rows with missing customer ID, cancellations (`C` invoices), non-positive quantity or price, and duplicates; standardised stock codes (`UPPER(TRIM())`); added an `is_product` flag so postage, fees and adjustments don't distort RFM. Result: **779,374 clean rows (73.0% of raw)**.
3. **RFM.** Recency, Frequency and Monetary per customer on product rows only, using a snapshot date of *max invoice date + 1* (not `NOW()`), scored 1 to 5 with `NTILE`.
4. **Four segments.**

| Segment | Rule |
|---|---|
| Champions | R ≥ 4, F ≥ 4, M ≥ 4 |
| Loyal Customers | R ≥ 4 (not Champions), or R = 3 with F ≥ 4 |
| At Risk | R = 3 (remaining), or R ≤ 2 with F ≥ 3 |
| Lost | R ≤ 2 and F ≤ 2 |

5. **Backtest.** Segmented customers as of **2011-09-09**, then measured what each segment actually did in the following **90 days**: natural return rate and revenue per returner. This replaces guessed rates with evidence from the data.
6. **ROI model.** A campaign can only win customers who would *not* have returned anyway:

```
Extra returners  = customers × (1 − natural return rate) × uplift
Incremental profit = extra returners × revenue per returner × margin
Campaign cost    = customers × cost per contact
ROI              = (incremental profit − campaign cost) / campaign cost
Break-even uplift = cost per contact / ((1 − natural rate) × revenue per returner × margin)
```

7. **Robustness.** Repeated the backtest at three cutoffs (2011-06-09, 2011-07-24, 2011-09-09) to check whether the ranking is stable.
8. **Dashboard.** Power BI model with what-if sliders for uplift (per segment), margin and cost per contact.

## Results

### Dashboard

| Page 1: Overview | Page 2: Segment Economics | Page 3: ROI Ranking |
|---|---|---|
| <img width="1201" height="677" alt="Overview" src="https://github.com/user-attachments/assets/54e6b790-5ed6-4d38-a918-6bc0d145cffc" />
 | <img width="1197" height="668" alt="Segment Economics" src="https://github.com/user-attachments/assets/30b49654-f51e-47ec-8fee-2ed83e159b68" />
 | <img width="1197" height="670" alt="ROI Ranking" src="https://github.com/user-attachments/assets/c4709389-d129-4f39-9519-909d44c92494" />
 |

### Segment profile (current segments, 5,852 customers)

| Segment | Customers | Avg days since last order | Avg orders | Avg spend | Share of customers | Share of revenue |
|---|---|---|---|---|---|---|
| Champions | 1,281 | 20 | 17 | £9,059 | 21.9% | 68.0% |
| Loyal Customers | 1,573 | 52 | 5 | £1,723 | 26.9% | 15.9% |
| At Risk | 1,484 | 251 | 4 | £1,439 | 25.4% | 12.5% |
| Lost | 1,514 | 459 | 1 | £408 | 25.9% | 3.6% |

### Backtest (90 days after 9 Sep 2011)

| Segment | Natural return rate | Revenue per returner |
|---|---|---|
| Champions | 80.9% | £2,039 |
| Loyal Customers | 50.9% | £699 |
| At Risk | 28.9% | £542 |
| Lost | 17.3% | £488 |

### ROI at default assumptions (10% uplift, 30% margin, £2 per contact)

| Segment | Extra returners | Campaign cost | Net profit | ROI | Break-even uplift |
|---|---|---|---|---|---|
| Champions | 24 | £2,562 | £12,404 | 4.84 | 1.71% |
| Loyal Customers | 77 | £3,146 | £13,039 | 4.14 | 1.94% |
| At Risk | 106 | £2,968 | £14,185 | 4.78 | 1.73% |
| Lost | 125 | £3,028 | £15,284 | 5.05 | 1.65% |
| **Total** | **332** | **£11,704** | **£54,912** | **4.69** | |

### Robustness across backtest cutoffs (ROI rank, 1 = best)

| Segment | 2011-06-09 | 2011-07-24 | 2011-09-09 |
|---|---|---|---|
| Champions | 1 | 2 | 2 |
| At Risk | 2 | 1 | 3 |
| Lost | 3 | 3 | 1 |
| Loyal Customers | 4 | 4 | 4 |

Loyal Customers rank last every time; the top three swap places (their ROIs are within about 0.05 of each other at the latest cutoff).

### Stress tests

| Scenario | Result |
|---|---|
| Margin 10% (others default) | ROI falls to 0.71 to 1.02; still positive for every segment |
| Cost £10 per contact, Lost uplift 5% | ROI 0.17 / 0.03 / 0.16 / −0.40 (Champions / Loyal / At Risk / Lost); total net profit −£1,060 |
| Uplift 0% | ROI −1.00 for every segment (all cost, no return) |

## Recommendations

1. **Prioritise Champions, At Risk and Lost** for retention spend; at default assumptions they deliver comparable ROI. **Deprioritise Loyal Customers**, which ranked last at every cutoff.
2. **Treat Lost as the highest-reward but highest-assumption bet.** It tops ROI and net profit at equal uplift, but win-back is likely harder than nudging At Risk customers; test with a lower uplift before committing budget.
3. **Keep contact cost low.** The campaign survives a margin drop to 10%, but not a combination of high cost and weak uplift.
4. **Do not spend heavily on nudging Champions.** They already return 81% of the time unprompted, so the room to add value is small, even though each return is worth about £2,000.
5. **Run a real test.** Uplift is the biggest unknown; a small A/B campaign would replace the assumption with a measured number.

## Limitations

- **No cost or margin data:** margin (30%) and cost per contact (£2) are assumptions, and cost excludes discounts or incentives.
- **Uplift is assumed** (10%, equal across segments by default), not measured; there is no campaign test data.
- **One backtest window** (90 days) that includes the Q4 peak season; the top-three ranking changed across three cutoffs.
- **`NTILE` ties:** many customers have 1 to 2 orders, so tied frequency values are split arbitrarily, causing small differences between runs (for example, At Risk return rate 28.9% vs 29.8% for the same cutoff).
- **Revenue trend uses current segment labels on past sales**, so the Lost line fades by construction; it should be read as revenue mix, not Lost customers' behaviour.
- **22.8% of raw rows had no customer ID** and cannot be segmented.
- Dataset covers a single UK retailer with a large wholesale share, so results may not generalise.

## Repository structure

```
/sql
  01_typecast.sql
  02_clean_sales.sql
  03_rfm_segments.sql
  04_backtest_and_economics.sql
  05_roi.sql
  06_robustness.sql
  07_monthly_revenue.sql
  08_data_quality_log.sql
/powerbi
  retention_dashboard.pbix
  dashboard.pdf
/images
  (dashboard screenshots, robustness results, data-quality log, stress-test scenarios)
README.md
PROJECT_DOCUMENTATION.md
```

## How to reproduce

1. Create a PostgreSQL database and a raw table with all columns as `TEXT`; load the CSV with `\copy`.
2. Run the SQL scripts in numeric order (01 to 08).
3. Open `retention_dashboard.pbix`, connect it to your PostgreSQL database (Import mode) and click **Refresh**.
4. Leave the Page 3 sliders at 10% / 10% / 10% / 10% / 30% / £2.00 for the default view.

## Project documentation

[`PROJECT_DOCUMENTATION.md`](PROJECT_DOCUMENTATION.md) is the full build log: my handwritten working notes digitised, the step-by-step order of work with Claude, every decision and why it was made, the data-quality log, problems faced and how they were fixed, the object inventory (tables, measures, parameters), and the corrections made to early AI suggestions.

## Author

**Shreyansh** | Data Analyst (fresher)
GitHub: `shreyanshfarsaiya-op` · LinkedIn: `linkedin.com/in/shreyansh-farsaiya-a99503324`
