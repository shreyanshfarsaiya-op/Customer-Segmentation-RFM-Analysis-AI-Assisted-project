-- =====================================================================
-- Project : Customer Segmentation & RFM Analysis (AI-assisted)
-- File    : 03_rfm_segments.sql      (step 3 of 8)
-- Engine  : PostgreSQL (pgAdmin)
-- ---------------------------------------------------------------------
-- PURPOSE
--   Score every customer on Recency, Frequency and Monetary value as of
--   TODAY'S snapshot (end of the data), then assign each customer to one
--   of 4 segments: Champions, Loyal Customers, At Risk, Lost.
--   These are the CURRENT segments: they tell you WHO to target.
--
-- KEY RULES
--   * Product rows only (is_product = TRUE), so postage/fees do not
--     inflate Monetary or create fake orders in Frequency.
--   * Snapshot date = MAX(invoice_date) + 1, NOT NOW(). The data ends in
--     December 2011, so NOW() would make every recency thousands of days.
--   * Recency is scored in reverse: fewer days since last order = score 5.
--   * The segment CASE must be IDENTICAL to the one in
--     04_backtest_and_economics.sql, otherwise the backtest rates do
--     not apply to these segments.
--
-- READS    : clean_sales
-- CREATES  : rfm_scores, customer_segments (+ 2 indexes)
-- RUN AFTER: 02_clean_sales.sql
-- RUN NEXT : 04_backtest_and_economics.sql
--
-- KNOWN LIMITATION
--   Most customers have only 1 to 2 orders, so NTILE splits tied
--   frequency values arbitrarily. Two customers with identical behaviour
--   can get different F scores, which causes small differences between
--   runs (documented in the README limitations).
-- =====================================================================


-- 3.0  Drop the tables so this script can be re-run safely.
--      (customer_segments is built from rfm_scores, so it is dropped first.)
DROP TABLE IF EXISTS customer_segments;
DROP TABLE IF EXISTS rfm_scores;


-- ---------------------------------------------------------------------
-- 3.1  RFM SCORES
--      recency   = days between the snapshot date and the last order
--      frequency = number of distinct invoices
--      monetary  = total revenue
--      r/f/m_score = quintiles 1 to 5 (5 = best)
-- ---------------------------------------------------------------------
-- 1. RFM scores (product rows only, snapshot = max date + 1)
CREATE TABLE rfm_scores AS
WITH snapshot AS (
    SELECT MAX(invoice_date)::date + 1 AS snap_date
    FROM clean_sales
),
rfm_base AS (
    SELECT c.customer_id,
           (s.snap_date - MAX(c.invoice_date)::date) AS recency,
           COUNT(DISTINCT c.invoice)              AS frequency,
           SUM(c.revenue)                            AS monetary
    FROM clean_sales c
    CROSS JOIN snapshot s
    WHERE c.is_product = TRUE
    GROUP BY c.customer_id, s.snap_date
)
SELECT *,
       NTILE(5) OVER (ORDER BY recency DESC) AS r_score,  -- recent = 5
       NTILE(5) OVER (ORDER BY frequency)    AS f_score,
       NTILE(5) OVER (ORDER BY monetary)     AS m_score
FROM rfm_base;


-- ---------------------------------------------------------------------
-- 3.2  CUSTOMER SEGMENTS (4 segments, every customer in exactly one)
--        Champions       : R >= 4, F >= 4, M >= 4
--        Loyal Customers : R >= 4 (not Champions), or R = 3 with F >= 4
--        At Risk         : R = 3 (remaining), or R <= 2 with F >= 3
--        Lost            : everyone else (R <= 2 and F <= 2)
-- ---------------------------------------------------------------------
-- 2. Segments (identical CASE to segment_backtest)
CREATE TABLE customer_segments AS
SELECT *,
  CASE
    WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN 'Champions'
    WHEN r_score >= 4                                   THEN 'Loyal Customers'
    WHEN r_score = 3  AND f_score >= 4                  THEN 'Loyal Customers'
    WHEN r_score = 3                                    THEN 'At Risk'
    WHEN r_score <= 2 AND f_score >= 3                  THEN 'At Risk'
    ELSE 'Lost'
  END AS segment
FROM rfm_scores;


-- ---------------------------------------------------------------------
-- 3.3  INDEXES AND STATISTICS (performance only; no effect on results)
--      Helps joins to customer_segments on customer_id and segment.
--      ANALYZE refreshes planner statistics after a rebuild.
-- ---------------------------------------------------------------------
CREATE INDEX idx_cs_customer ON customer_segments (customer_id);
CREATE INDEX idx_cs_segment  ON customer_segments (segment);
ANALYZE rfm_scores;
ANALYZE customer_segments;


-- ---------------------------------------------------------------------
-- 3.4  VERIFICATION
-- ---------------------------------------------------------------------

-- 3.4a  Segment sizes and average RFM values.
--       Expected: 5,852 customers in total
--         Champions 1,281 | Loyal 1,573 | At Risk 1,484 | Lost 1,514
--       Average recency should rise from Champions (about 20 days) to
--       Lost (about 459 days); frequency and monetary should fall.
-- Segment sizes and average RFM values
SELECT segment,
       COUNT(*)                        AS customers,
       ROUND(AVG(recency), 0)          AS avg_recency_days,
       ROUND(AVG(frequency), 1)        AS avg_frequency,
       ROUND(AVG(monetary), 0)         AS avg_monetary,
       ROUND(SUM(monetary), 0)         AS total_monetary
FROM customer_segments
GROUP BY segment
ORDER BY avg_recency_days;

-- 3.4b  Integrity checks.
--       Expected: total_customers = distinct_customers (one row per
--       customer), null_segments = 0, min_recency >= 1.
-- Integrity checks
SELECT COUNT(*)                                   AS total_customers,
       COUNT(DISTINCT customer_id)                AS distinct_customers,
       COUNT(*) FILTER (WHERE segment IS NULL)    AS null_segments,
       MIN(recency)                               AS min_recency
FROM customer_segments;
