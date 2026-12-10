-- =====================================================================
-- Project : Customer Segmentation & RFM Analysis (AI-assisted)
-- File    : 04_backtest_and_economics.sql   (step 4 of 8)
-- Engine  : PostgreSQL (pgAdmin)
-- ---------------------------------------------------------------------
-- PURPOSE
--   Replace guessed return rates with evidence from the data.
--   (A) segment_backtest : pretend the segmentation was run on
--       2011-09-09, then record what each customer actually did in the
--       following 90 days (did they return? how much did they spend?).
--   (B) segment_economics: collapse the backtest to one row per segment,
--       giving the "rate card" used by the ROI model.
--
-- WHY A BACKTEST?
--   RFM scores only describe past behaviour. They cannot say how likely a
--   segment is to buy again, or what a returning customer is worth. To
--   measure "what happened next" you need data AFTER the point where the
--   segments were assigned, so the segmentation is repeated at an
--   earlier cutoff date.
--
-- KEY RULES
--   * The cutoff must be at least 90 days before MAX(invoice_date) in
--     clean_sales (data ends in Dec 2011).
--   * The segment CASE is IDENTICAL to the one in 03_rfm_segments.sql.
--   * Product rows only (is_product).
--
-- READS    : clean_sales
-- CREATES  : segment_backtest, segment_economics
-- RUN AFTER: 02_clean_sales.sql (03_rfm_segments.sql is independent)
-- RUN NEXT : 05_roi.sql
-- =====================================================================


-- ---------------------------------------------------------------------
-- SECTION A: SEGMENT BACKTEST
-- ---------------------------------------------------------------------

-- 4.1  BUILD segment_backtest (one row per customer active before the cutoff)
--      params    : cutoff date and the follow-up window in days
--      hist      : R, F, M using only orders BEFORE the cutoff
--      scored    : quintile scores 1 to 5 (recent = 5)
--      segmented : 4-segment CASE
--      future    : revenue in the 90 days AFTER the cutoff
--      final     : future_revenue (0 if none) and returned = TRUE/FALSE
--      A table does not update when the query text changes, so it is
--      dropped and rebuilt.
DROP TABLE IF EXISTS segment_backtest;

CREATE TABLE segment_backtest AS
WITH params AS (
    -- cutoff should be ~90+ days before MAX(invoice_date) in clean_sales
    SELECT DATE '2011-09-09' AS cutoff, 90 AS window_days
),
hist AS (
    SELECT c.customer_id,
           (p.cutoff - MAX(c.invoice_date)::date) AS recency,
           COUNT(DISTINCT c.invoice)           AS frequency,
           SUM(c.revenue)                         AS monetary
    FROM clean_sales c
    CROSS JOIN params p
    WHERE c.is_product
      AND c.invoice_date::date < p.cutoff
    GROUP BY c.customer_id, p.cutoff
),
scored AS (
    SELECT *,
           NTILE(5) OVER (ORDER BY recency DESC) AS r_score,  -- recent = 5
           NTILE(5) OVER (ORDER BY frequency)    AS f_score,
           NTILE(5) OVER (ORDER BY monetary)     AS m_score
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
    SELECT c.customer_id, SUM(c.revenue) AS future_revenue
    FROM clean_sales c
    CROSS JOIN params p
    WHERE c.is_product = TRUE
      AND c.invoice_date::date >= p.cutoff
      AND c.invoice_date::date <  p.cutoff + p.window_days
    GROUP BY c.customer_id
)
SELECT s.*,
       COALESCE(f.future_revenue, 0) AS future_revenue,
       (f.customer_id IS NOT NULL)   AS returned
FROM segmented s
LEFT JOIN future f USING (customer_id);

-- 4.1b  Optional preview of the backtest table.
SELECT * 
FROM SEGMENT_BACKTEST;

-- 4.2  SANITY CHECK: return rates must fall in the order
--      Champions > Loyal > At Risk > Lost. If the order is broken, the
--      segment rules need adjusting before going further.
--      Expected: Champions 80.9% | Loyal 50.9% | At Risk 28.9% | Lost 17.3%
--      (segment sizes about 1,205 / 1,302 / 1,420 / 1,326).
SELECT segment, COUNT(*) AS customers,
       ROUND(100.0 * AVG(returned::int), 1) AS return_rate_pct
FROM segment_backtest
GROUP BY segment
ORDER BY return_rate_pct DESC;


-- ---------------------------------------------------------------------
-- SECTION B: SEGMENT ECONOMICS (the "rate card")
-- ---------------------------------------------------------------------

-- 4.3  BUILD segment_economics: one row per segment.
--        natural_return_rate_pct : share who came back WITHOUT a campaign
--        rev_per_returner        : average revenue of customers who did return
--        rev_per_customer        : average revenue across everyone
--        customers               : segment size at the BACKTEST date
--                                  (reference only; the ROI model uses
--                                  today's sizes from customer_segments)
--      Expected rev_per_returner: about 2,039 / 699 / 542 / 488
--      (Champions / Loyal / At Risk / Lost).
DROP TABLE IF EXISTS segment_economics;

CREATE TABLE segment_economics AS
SELECT segment,
       COUNT(*)                                              AS customers,
       ROUND(100.0 * AVG(returned::int), 1)                  AS natural_return_rate_pct,
       ROUND(AVG(future_revenue) FILTER (WHERE returned), 2) AS rev_per_returner,
       ROUND(AVG(future_revenue), 2)                         AS rev_per_customer
FROM segment_backtest
GROUP BY segment;

SELECT * FROM segment_economics ORDER BY natural_return_rate_pct DESC;
