-- =====================================================================
-- Project : Customer Segmentation & RFM Analysis (AI-assisted)
-- File    : 07_monthly_revenue.sql   (step 7 of 8)
-- Engine  : PostgreSQL (pgAdmin)
-- ---------------------------------------------------------------------
-- PURPOSE
--   Pre-aggregate revenue by month and CURRENT segment for the Power BI
--   monthly trend chart (Page 1). Aggregating here means Power BI loads a
--   small table instead of the 779k-row clean_sales.
--
-- COLUMNS
--   month             first day of the month
--   segment           the customer's CURRENT segment (from customer_segments)
--   revenue           product revenue in that month
--   active_customers  distinct customers who ordered in that month
--   orders            distinct invoices in that month
--
-- CAVEATS (state these on the dashboard)
--   * Today's segment labels are applied to PAST sales, so the Lost line
--     fades toward zero by construction (Lost customers are defined by
--     having stopped buying). Read the chart as revenue mix and
--     seasonality, not as Lost customers' behaviour.
--   * The last month in the data (Dec 2011) is partial; it is excluded
--     in Power BI and footnoted on the chart.
--
-- READS    : clean_sales, customer_segments
-- CREATES  : monthly_segment_revenue
-- RUN AFTER: 03_rfm_segments.sql
-- RUN NEXT : 08_data_quality_log.sql
-- =====================================================================

-- LAST TABLE FOR MONTHLY TREND ANALYSIS:
DROP TABLE IF EXISTS monthly_segment_revenue;

CREATE TABLE monthly_segment_revenue AS
SELECT DATE_TRUNC('month', c.invoice_date)::date AS month,
       cs.segment,
       ROUND(SUM(c.revenue), 2)        AS revenue,
       COUNT(DISTINCT c.customer_id)   AS active_customers,
       COUNT(DISTINCT c.INVOICE)    AS orders
FROM clean_sales c
JOIN customer_segments cs USING (customer_id)
WHERE c.is_product
GROUP BY 1, 2;
