-- =====================================================================
-- Project : Customer Segmentation & RFM Analysis (AI-assisted)
-- File    : 05_roi.sql               (step 5 of 8)
-- Engine  : PostgreSQL (pgAdmin)
-- ---------------------------------------------------------------------
-- PURPOSE
--   Answer the business question: which segments give the best ROI on a
--   retention campaign? Combines
--     * TODAY'S segment sizes        (customer_segments)  = who to target
--     * past behaviour of each segment (segment_economics) = the rate card
--   with three ASSUMPTIONS the dataset cannot provide.
--
-- ASSUMPTIONS (placeholders, shown as sliders in Power BI)
--   uplift           10%  share of would-be NON-returners the campaign converts
--   margin           30%  profit margin on revenue
--   cost_per_contact GBP 2  campaign cost per customer (excludes discounts)
--
-- MODEL
--   A campaign can only win customers who would NOT have returned anyway,
--   so uplift is applied to (1 - natural return rate), not to everyone:
--     extra returners   = customers * (1 - natural_rate) * uplift
--     incremental rev   = extra returners * rev_per_returner
--     incremental profit= incremental rev * margin
--     campaign cost     = customers * cost_per_contact
--     net profit        = incremental profit - campaign cost
--     ROI               = net profit / campaign cost
--     break-even uplift = cost_per_contact
--                         / ((1 - natural_rate) * rev_per_returner * margin)
--
-- READS    : customer_segments, segment_economics
-- CREATES  : segment_roi
-- RUN AFTER: 03_rfm_segments.sql and 04_backtest_and_economics.sql
-- RUN NEXT : 06_robustness.sql
--
-- EXPECTED RESULT at the defaults above
--   Segment          ROI    Net profit   Break-even uplift
--   Champions        4.84   12,404       1.71%
--   Loyal Customers  4.14   13,039       1.94%
--   At Risk          4.78   14,185       1.73%
--   Lost             5.05   15,284       1.65%
--   Total: 332 extra returners, GBP 11,704 cost, GBP 54,912 net profit.
-- =====================================================================


-- 5.1  BUILD segment_roi
--      params : the three assumptions
--      sizes  : today's customers per segment
--      calc   : joins sizes to the backtest rate card and computes
--               extra returners
--      final  : money columns and ROI (intermediate columns are kept on
--               purpose, so the dashboard can explain every step)
DROP TABLE IF EXISTS segment_roi;

CREATE TABLE segment_roi AS
WITH params AS (
    SELECT 0.10 AS uplift,           -- share of would-be non-returners the campaign converts
           0.30 AS margin,           -- profit margin on revenue
           2.00 AS cost_per_contact  -- campaign cost per customer
),
sizes AS (
    SELECT segment, COUNT(*) AS customers
    FROM customer_segments
    GROUP BY segment
),
calc AS (
    SELECT s.segment,
           s.customers,
           e.natural_return_rate_pct / 100.0                     AS natural_rate,
           e.rev_per_returner,
           s.customers * (1 - e.natural_return_rate_pct / 100.0) * p.uplift AS incr_returners,
           p.margin,
           p.cost_per_contact,
           p.uplift
    FROM sizes s
    JOIN segment_economics e USING (segment)
    CROSS JOIN params p
)
SELECT segment,
       customers,
       ROUND(natural_rate * 100, 1)                              AS natural_return_pct,
       ROUND(incr_returners, 0)                                  AS incr_returners,
       ROUND(incr_returners * rev_per_returner, 0)               AS incr_revenue,
       ROUND(incr_returners * rev_per_returner * margin, 0)      AS incr_profit,
       ROUND(customers * cost_per_contact, 0)                    AS campaign_cost,
       ROUND(incr_returners * rev_per_returner * margin - customers * cost_per_contact, 0)                  AS net_profit,
       ROUND((incr_returners * rev_per_returner * margin - customers * cost_per_contact)/ NULLIF(customers * cost_per_contact, 0), 2)       AS roi,
       -- uplift at which ROI = 0
       ROUND(100 * cost_per_contact/ NULLIF((1 - natural_rate) * rev_per_returner * margin, 0), 1) AS breakeven_uplift_pct
FROM calc
ORDER BY roi DESC;


-- 5.2  VIEW THE RESULT, ranked by ROI.
--      Read it with net_profit too: ROI shows efficiency, net profit shows
--      total payoff, and a small segment can have a high ROI but low profit.
SELECT * FROM segment_roi ORDER BY roi DESC;
