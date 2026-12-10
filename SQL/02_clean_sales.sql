-- =====================================================================
-- Project : Customer Segmentation & RFM Analysis (AI-assisted)
-- File    : 02_clean_sales.sql       (step 2 of 8)
-- Engine  : PostgreSQL (pgAdmin)
-- ---------------------------------------------------------------------
-- PURPOSE
--   (A) Build clean_sales: remove rows that cannot be used for RFM.
--   (B) Validate the cleaned table.
--   (C) Profile and standardise stock codes, and flag real products
--       (is_product) so postage, fees and adjustments do not distort
--       Frequency or Monetary.
--
-- DESIGN DECISION
--   clean_sales is a TABLE, not a view. The dataset is static, so the
--   deduplication window function runs once instead of on every access.
--
-- READS    : typed_sales
-- CREATES  : clean_sales (+ columns is_product, product_family)
-- RUN AFTER: 01_typecast.sql
-- RUN NEXT : 03_rfm_segments.sql
--
-- RE-RUNNING: first run  DROP TABLE IF EXISTS clean_sales;
-- =====================================================================


-- ---------------------------------------------------------------------
-- SECTION A: CLEANING
-- ---------------------------------------------------------------------

-- 2.1  CLEAN TABLE
--      Rules applied (see the data-quality log in 08_data_quality_log.sql):
--        * dedup        : keep one row per invoice/stock code/quantity/
--                         date/customer combination (ROW_NUMBER, rn = 1)
--        * customer_id IS NOT NULL : anonymous buyers cannot be segmented
--        * quantity > 0, price > 0 : drops returns, adjustments, test rows
--        * invoice NOT LIKE 'C%'   : drops cancellation invoices
--      Also adds revenue = quantity * price.
--      Expected final row count: 779,374 (73.0% of 1,067,371 raw rows).
-- Clean table (PostgreSQL syntax)
CREATE TABLE clean_sales AS
WITH dedup AS (
    SELECT *,
           ROW_NUMBER() OVER (
               PARTITION BY invoice, stock_code, quantity, invoice_date, customer_id
               ORDER BY invoice_date
           ) AS rn
    FROM TYPED_SALES
)
SELECT invoice,
       stock_code,
       TRIM(description)       AS description,
       quantity,
       invoice_date,
	   PRICE,
       customer_id,
       TRIM(country)           AS country,
       quantity * price   AS revenue
FROM dedup
WHERE rn = 1
  AND customer_id IS NOT NULL
  AND quantity > 0
  AND price > 0
  AND invoice NOT LIKE 'C%';

-- 2.1b  Optional preview of the cleaned table.
SELECT * 
FROM CLEAN_SALES;


-- ---------------------------------------------------------------------
-- SECTION B: VALIDATION OF clean_sales
-- ---------------------------------------------------------------------

-- 2.2  VALIDATION CHECKS
--      What to look for: min_qty > 0, min_price > 0, null_customers = 0,
--      and a date range that matches the source (Dec 2009 to Dec 2011).
--      Save these numbers in the data-quality log.
SELECT
    COUNT(*)                         AS total_rows,
    COUNT(DISTINCT customer_id)      AS customers,
    COUNT(DISTINCT invoice)       AS invoices,
    MIN(invoice_date)                AS first_date,
    MAX(invoice_date)                AS last_date,
    MIN(quantity)                    AS min_qty,
    MIN(price)                  AS min_price,
    SUM(CASE WHEN customer_id IS NULL THEN 1 ELSE 0 END) AS null_customers,
    ROUND(SUM(revenue), 2)           AS total_revenue
FROM clean_sales;


-- ---------------------------------------------------------------------
-- SECTION C: STOCK CODE HANDLING
--   Stock codes are messy in three ways:
--     1) real products: 5 digits + optional letter suffix (85123A)
--        (suffix is usually a colour/variant, so it is kept)
--     2) case/whitespace variants (85123a vs 85123A)
--     3) non-product codes: POST, D, M, DOT, BANK CHARGES, ADJUST, etc.
-- ---------------------------------------------------------------------

-- 2.3a  Optional preview before profiling.
SELECT *
FROM CLEAN_SALES;

-- 2.3  PROFILE the code patterns: how many rows, distinct codes and how
--      much revenue each pattern holds. Run this BEFORE deciding rules.
SELECT
    CASE
        WHEN stock_code ~ '^\d{5}$'               THEN '5 digits (standard)'
        WHEN stock_code ~ '^\d{5}[A-Za-z]+$'      THEN '5 digits + letter suffix'
        WHEN stock_code ~ '^[A-Za-z]+$'           THEN 'letters only (likely special)'
        ELSE 'other / mixed'
    END AS pattern,
    COUNT(*)                    AS row_count,
    COUNT(DISTINCT stock_code)  AS distinct_codes,
    ROUND(SUM(revenue), 2)      AS revenue
FROM clean_sales
GROUP BY 1
ORDER BY row_count DESC;

-- 2.4  LIST THE ODD CODES (anything not 5 digits + up to 2 letters) so
--      they can be eyeballed and any legitimate codes allow-listed.
SELECT stock_code, MIN(description) AS sample_desc,
       COUNT(*) AS rows, ROUND(SUM(revenue),2) AS revenue
FROM clean_sales
WHERE stock_code !~ '^\d{5}[A-Za-z]{0,2}$'
GROUP BY stock_code
ORDER BY rows DESC;

-- 2.5  STANDARDISE case and whitespace (85123a -> 85123A).
--      Only rows that actually change are touched.
UPDATE clean_sales
SET stock_code = UPPER(TRIM(stock_code))
WHERE stock_code <> UPPER(TRIM(stock_code));

-- 2.5b  Distinct stock codes after standardising (log the before/after).
SELECT COUNT(DISTINCT stock_code) FROM clean_sales;

-- 2.6  ADD FLAG COLUMNS.
--      is_product     : TRUE for real merchandise (used by every later step)
--      product_family : 5-digit base of the code. NOTE: created here but
--                       NOT used in any later step, because product-level
--                       analysis was dropped from the project scope.
ALTER TABLE clean_sales
    ADD COLUMN is_product    BOOLEAN,
    ADD COLUMN product_family VARCHAR(20);

-- 2.7  POPULATE THE FLAGS.
--      Rows are flagged, not deleted, so the decision stays auditable.
--      Expected non-product rows: 2,803 (0.4% of clean_sales).
UPDATE clean_sales
SET is_product = (stock_code ~ '^\d{5}[A-Z]{0,2}$'),
    product_family = CASE
        WHEN stock_code ~ '^\d{5}[A-Z]{0,2}$' THEN SUBSTRING(stock_code FROM '^\d{5}')
        ELSE NULL
    END;

-- 2.7b  Optional preview to confirm the new columns.
SELECT *
FROM CLEAN_SALES;
