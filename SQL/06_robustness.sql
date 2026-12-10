-- =====================================================================
-- Project : Customer Segmentation & RFM Analysis (AI-assisted)
-- File    : 06_robustness.sql        (step 6 of 8)
-- Engine  : PostgreSQL (pgAdmin)
-- ---------------------------------------------------------------------
-- PURPOSE
--   Check whether the ROI ranking from 05_roi.sql is STABLE. The main
--   backtest uses a single cutoff (2011-09-09); if a different cutoff
--   gave a different ranking, the recommendation would be fragile.
--   This query repeats the whole backtest at three cutoffs and ranks the
--   segments by ROI at each one.
--
-- HOW IT WORKS
--   cutoffs   : three cutoff dates (each + 90 days must stay inside the data)
--   params    : window and the same ROI assumptions as 05_roi.sql
--   hist      : R, F, M per customer per cutoff (orders before the cutoff)
--   scored    : quintile scores, computed separately for each cutoff
--   segmented : same 4-segment CASE as 03 and 04
--   future    : revenue in the 90 days after each cutoff
--   econ      : natural return rate and revenue per returner per cutoff
--   roi       : ROI PER CUSTOMER (segment size cancels out, which keeps
--               the cutoffs comparable even though their sizes differ)
--
-- READS    : clean_sales
-- CREATES  : nothing (read-only query; results were screenshotted for the
--            repo, not saved as a table)
-- RUN AFTER: 02_clean_sales.sql
-- RUN NEXT : 07_monthly_revenue.sql
--
-- HOW TO READ THE RESULT (roi_rank, 1 = best)
--   Segment           2011-06-09  2011-07-24  2011-09-09
--   Champions              1           2           2
--   At Risk                2           1           3
--   Lost                   3           3           1
--   Loyal Customers        4           4           4
--   Loyal Customers rank last every time, so that finding is stable.
--   The top three swap places (ROIs within about 0.05 at the latest
--   cutoff), so no single winner among them should be claimed.
--   NOTE: NTILE ties on frequency can shift figures slightly between
--   runs (e.g. At Risk return rate 28.9% vs 29.8% at the same cutoff).
-- =====================================================================

-- ROBUSTNESS CHECK: 

WITH cutoffs AS (
    SELECT DATE '2011-06-09' AS cutoff
    UNION ALL SELECT DATE '2011-07-24'
    UNION ALL SELECT DATE '2011-09-09'
),
params AS (
    SELECT 90 AS window_days, 0.10 AS uplift, 0.30 AS margin, 2.00 AS cost_per_contact
),
hist AS (
    SELECT k.cutoff,
           c.customer_id,
           (k.cutoff - MAX(c.invoice_date)::date) AS recency,
           COUNT(DISTINCT c.invoice)           AS frequency,
           SUM(c.revenue)                         AS monetary
    FROM clean_sales c
    CROSS JOIN cutoffs k
    WHERE c.is_product
      AND c.invoice_date::date < k.cutoff
    GROUP BY k.cutoff, c.customer_id
),
scored AS (
    SELECT *,
           NTILE(5) OVER (PARTITION BY cutoff ORDER BY recency DESC) AS r_score,
           NTILE(5) OVER (PARTITION BY cutoff ORDER BY frequency)    AS f_score,
           NTILE(5) OVER (PARTITION BY cutoff ORDER BY monetary)     AS m_score
    FROM hist
),
segmented AS (
    SELECT *,
      CASE
        WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN 'Champions'
        WHEN r_score >= 4                                   THEN 'Loyal Customers'
        WHEN r_score = 3  AND f_score >= 4                  THEN 'Loyal Customers'
        WHEN r_score = 3                                    THEN 'At Risk'
        WHEN r_score <= 2 AND f_score >= 3                  THEN 'At Risk'
        ELSE 'Lost'
      END AS segment
    FROM scored
),
future AS (
    SELECT k.cutoff, c.customer_id, SUM(c.revenue) AS future_revenue
    FROM clean_sales c
    CROSS JOIN cutoffs k CROSS JOIN params p
    WHERE c.is_product
      AND c.invoice_date::date >= k.cutoff
      AND c.invoice_date::date <  k.cutoff + p.window_days
    GROUP BY k.cutoff, c.customer_id
),
econ AS (
    SELECT s.cutoff, s.segment,
           COUNT(*)                                              AS customers,
           AVG((f.customer_id IS NOT NULL)::int)                 AS natural_rate,
           AVG(f.future_revenue) FILTER (WHERE f.customer_id IS NOT NULL) AS rev_per_returner
    FROM segmented s
    LEFT JOIN future f ON f.cutoff = s.cutoff AND f.customer_id = s.customer_id
    GROUP BY s.cutoff, s.segment
),
roi AS (
    SELECT e.*,
           -- ROI per customer: segment size cancels out, so cutoffs are comparable
           ((1 - natural_rate) * p.uplift * rev_per_returner * p.margin - p.cost_per_contact)
             / p.cost_per_contact AS roi
    FROM econ e CROSS JOIN params p
)
SELECT cutoff, segment, customers,
       ROUND(natural_rate * 100, 1)   AS natural_return_pct,
       ROUND(rev_per_returner, 0)     AS rev_per_returner,
       ROUND(roi, 2)                  AS roi,
       RANK() OVER (PARTITION BY cutoff ORDER BY roi DESC) AS roi_rank
FROM roi
ORDER BY cutoff, roi_rank;
