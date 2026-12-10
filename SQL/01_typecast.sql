-- =====================================================================
-- Project : Customer Segmentation & RFM Analysis (AI-assisted)
-- File    : 01_typecast.sql          (step 1 of 8)
-- Engine  : PostgreSQL (pgAdmin / psql)
-- ---------------------------------------------------------------------
-- PURPOSE
--   Load the raw CSV into a staging table with every column as TEXT,
--   then cast each column to its proper data type in a new table.
--
-- WHY TEXT FIRST?
--   Importing straight into typed columns can fail or silently change
--   values (e.g. Customer ID arriving as 17850.0, dates in mixed
--   formats). Loading as TEXT guarantees the import succeeds; the
--   casting is then done explicitly and can be checked.
--
-- READS    : the source CSV (Online Retail II dataset)
-- CREATES  : online_retail_raw, typed_sales
-- RUN NEXT : 02_clean_sales.sql
--
-- RE-RUNNING: CREATE TABLE below has no DROP, so to start from scratch
--   first run:  DROP TABLE IF EXISTS typed_sales;
--               DROP TABLE IF EXISTS online_retail_raw;
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1.1  RAW STAGING TABLE (all columns as TEXT)
--      Column names mirror the CSV headers.
-- ---------------------------------------------------------------------
CREATE TABLE online_retail_raw (
Invoice text, Stock_Code text, description text, Quantity text,
Invoice_Date text, price text, Customer_ID text, Country text
);

-- 1.1b  DATA LOAD (done in the psql tool, not in pgAdmin's query tool).
--       Template only; replace the path with your CSV location:
--       \copy online_retail_raw FROM '<path-to-csv>' WITH (FORMAT csv, HEADER);

-- 1.1c  Quick look to confirm the load worked.
--       Expected row count: 1,067,371.
select * from online_retail_raw;


-- ---------------------------------------------------------------------
-- 1.2  TYPED TABLE (explicit casts)
--      invoice      -> VARCHAR   (cancellations start with 'C', so not numeric)
--      stock_code   -> VARCHAR   (codes like 85123A, POST)
--      description  -> VARCHAR   (empty strings become NULL via NULLIF)
--      quantity     -> INTEGER   (whole units; negatives = returns)
--      invoice_date -> TIMESTAMP (needed for recency and time series)
--      price        -> NUMERIC(10,2)  (never FLOAT for money)
--      customer_id  -> INTEGER   (goes through NUMERIC to handle '17850.0')
--      country      -> VARCHAR
-- ---------------------------------------------------------------------
CREATE TABLE typed_sales AS
SELECT
    TRIM(invoice)::VARCHAR(20)    AS invoice,
    TRIM(stock_code)::VARCHAR(20)    AS stock_code,
    NULLIF(TRIM(description), '')::VARCHAR(255)   AS description,
    NULLIF(TRIM(quantity), '')::INTEGER        AS quantity,
    NULLIF(TRIM(invoice_date), '')::TIMESTAMP      AS invoice_date,
    NULLIF(TRIM(price), '')::NUMERIC(10,2)  AS price,
    NULLIF(TRIM(customer_id), '')::NUMERIC::INTEGER        AS customer_id,
    NULLIF(TRIM(country), '')::VARCHAR(60)    AS country
FROM online_retail_raw;

-- 1.2b  Preview of the typed table.
--       Expected row count: 1,067,371 (same as the raw table).
SELECT * FROM TYPED_SALES;
