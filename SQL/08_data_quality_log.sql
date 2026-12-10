-- =====================================================================
-- Project : Customer Segmentation & RFM Analysis (AI-assisted)
-- File    : 08_data_quality_log.sql  (step 8 of 8)
-- Engine  : PostgreSQL (pgAdmin)
-- ---------------------------------------------------------------------
-- PURPOSE
--   Data-quality log: how many rows each cleaning rule affects, from the
--   raw typed table down to the final clean table. Shows what was removed
--   and why, which is part of the project's documentation.
--
-- READS    : typed_sales, clean_sales
-- CREATES  : nothing (read-only query; result was screenshotted for the repo)
-- RUN AFTER: 02_clean_sales.sql (needs the is_product column)
--
-- HOW TO READ THE RESULT
--   * The per-rule counts OVERLAP (a cancellation usually also has a
--     negative quantity), and deduplication removed additional rows, so
--     the rule counts do not add up to the total removed.
--   * Non-product rows are FLAGGED and kept, not removed.
--
-- EXPECTED RESULT
--   Step                          Rows        Share of raw
--   Total rows (typed_sales)      1,067,371   100%
--   Missing customer_id             243,007   22.8%
--   Cancellations (invoice C%)       19,494   1.8%
--   Quantity <= 0                    22,950   2.2%
--   Unit price <= 0                   6,225   0.6%
--   Non-product rows (clean_sales)    2,803   0.4% of clean rows
--   Final rows (clean_sales)        779,374   73.0%
-- =====================================================================

SELECT 'Total rows (typed_sales)'        AS step, COUNT(*) AS rows_count FROM typed_sales
UNION ALL SELECT 'Missing customer_id',        COUNT(*) FROM typed_sales WHERE customer_id IS NULL
UNION ALL SELECT 'Cancellations (invoice C%)', COUNT(*) FROM typed_sales WHERE invoice LIKE 'C%'
UNION ALL SELECT 'Quantity <= 0',              COUNT(*) FROM typed_sales WHERE quantity <= 0
UNION ALL SELECT 'Unit price <= 0',            COUNT(*) FROM typed_sales WHERE price <= 0
UNION ALL SELECT 'Non-product rows (clean_sales)', COUNT(*) FROM clean_sales WHERE NOT is_product
UNION ALL SELECT 'Final rows (clean_sales)',   COUNT(*) FROM clean_sales;
