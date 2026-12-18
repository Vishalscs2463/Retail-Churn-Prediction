-- =====================================================================
-- WEEK 1: MySQL setup, schema design and data cleaning
-- Project: Customer Analytics + Churn Prediction (Online Retail II)
-- Run this file STEP BY STEP (select a block, then execute), not all at once.
-- =====================================================================


-- ---------------------------------------------------------------------
-- STEP 1: Create the database
-- ---------------------------------------------------------------------
CREATE DATABASE IF NOT EXISTS retail_churn CHARACTER SET utf8mb4;
USE retail_churn;


-- ---------------------------------------------------------------------
-- STEP 2: Staging table (raw data lands here, never modified)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS stg_online_retail;
CREATE TABLE stg_online_retail (
    invoice_no    VARCHAR(20),
    stock_code    VARCHAR(20),
    description   VARCHAR(255),
    quantity      INT,
    invoice_date  DATETIME,
    unit_price    DECIMAL(10,2),
    customer_id   VARCHAR(20),
    country       VARCHAR(60)
);


-- ---------------------------------------------------------------------
-- STEP 3: Load the CSV
-- First run:  SET GLOBAL local_infile = 1;
-- In Workbench: Edit Connection > Advanced > "Others" box, add:
--               OPT_LOCAL_INFILE=1      (then reconnect)
-- Change the path below. Use forward slashes, even on Windows.
-- ---------------------------------------------------------------------
SET GLOBAL local_infile = 1;

-- This version loads the Kaggle CSV directly (no Python conversion needed).
-- It handles: customer IDs like 13085.0, two possible date formats,
-- and Windows line endings (\r\n).
LOAD DATA LOCAL INFILE 'C:/path/to/online_retail_II.csv'
INTO TABLE stg_online_retail
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(invoice_no, stock_code, @desc, quantity, @dt, unit_price, @cid, @country)
SET description  = NULLIF(@desc, ''),
    invoice_date = COALESCE(STR_TO_DATE(@dt, '%Y-%m-%d %H:%i:%s'),
                            STR_TO_DATE(@dt, '%m/%d/%Y %H:%i')),
    customer_id  = NULLIF(SUBSTRING_INDEX(@cid, '.', 1), ''),
    country      = TRIM(TRAILING '\r' FROM @country);

-- Checkpoint: should be about 1.07 million rows
SELECT COUNT(*) AS total_rows FROM stg_online_retail;

-- Load checks (all three must look right before you continue):
-- (a) should return 0. If not, your date format differs from the two handled above.
SELECT COUNT(*) AS bad_dates FROM stg_online_retail WHERE invoice_date IS NULL;

-- (b) customer_id should look like 13085 (no ".0"); this should return 0
SELECT COUNT(*) AS bad_customer_ids FROM stg_online_retail
WHERE customer_id IS NOT NULL AND customer_id NOT REGEXP '^[0-9]+$';

-- (c) country names should be clean (no hidden carriage return); this should return 0
SELECT COUNT(*) AS bad_country FROM stg_online_retail WHERE country LIKE '%\r%';


-- ---------------------------------------------------------------------
-- STEP 4: Profile the raw data (understand it BEFORE cleaning)
-- Save these outputs. They go in your README.
-- ---------------------------------------------------------------------
-- 4a. Date range
SELECT MIN(invoice_date) AS first_date, MAX(invoice_date) AS last_date
FROM stg_online_retail;

-- 4b. Problem counts
SELECT
    SUM(customer_id IS NULL)                  AS missing_customer,
    SUM(description IS NULL)                  AS missing_description,
    SUM(quantity <= 0)                        AS non_positive_quantity,
    SUM(unit_price <= 0)                      AS non_positive_price,
    SUM(invoice_no LIKE 'C%')                 AS cancelled_lines,
    SUM(stock_code NOT REGEXP '^[0-9]{5}')    AS non_product_codes
FROM stg_online_retail;

-- 4c. Size of the data
SELECT
    COUNT(DISTINCT customer_id) AS customers,
    COUNT(DISTINCT invoice_no)  AS invoices,
    COUNT(DISTINCT stock_code)  AS products,
    COUNT(DISTINCT country)     AS countries
FROM stg_online_retail;

-- 4d. Exact duplicate rows
SELECT
    (SELECT COUNT(*) FROM stg_online_retail)
  - (SELECT COUNT(*) FROM (SELECT DISTINCT * FROM stg_online_retail) d)
    AS duplicate_rows;

-- 4e. What do the non-product stock codes look like?
SELECT stock_code, COUNT(*) AS n
FROM stg_online_retail
WHERE stock_code NOT REGEXP '^[0-9]{5}'
GROUP BY stock_code
ORDER BY n DESC
LIMIT 20;


-- ---------------------------------------------------------------------
-- STEP 5: Cleaning funnel (how many rows survive each rule)
-- Rules (write these in your README as "cleaning decisions"):
--   R1. Drop rows with no customer_id (cannot do customer-level analysis)
--   R2. Keep only real products (stock code starts with 5 digits);
--       drops POST, DOT, M, BANK CHARGES, AMAZONFEE, etc.
--   R3. Drop rows with unit_price <= 0
--   R4. Sales need quantity > 0; cancellations (invoice starts with C)
--       need quantity < 0. Anything else is an adjustment: drop.
--   R5. Remove exact duplicate rows
-- ---------------------------------------------------------------------
SELECT
    COUNT(*) AS raw_rows,
    SUM(customer_id IS NOT NULL) AS after_R1,
    SUM(customer_id IS NOT NULL
        AND stock_code REGEXP '^[0-9]{5}') AS after_R2,
    SUM(customer_id IS NOT NULL
        AND stock_code REGEXP '^[0-9]{5}'
        AND unit_price > 0) AS after_R3,
    SUM(customer_id IS NOT NULL
        AND stock_code REGEXP '^[0-9]{5}'
        AND unit_price > 0
        AND ((invoice_no NOT LIKE 'C%' AND quantity > 0)
          OR (invoice_no LIKE 'C%'     AND quantity < 0))) AS after_R4
FROM stg_online_retail;

DROP TABLE IF EXISTS stg_clean;
CREATE TABLE stg_clean AS
SELECT DISTINCT                                            -- R5
    invoice_no,
    stock_code,
    description,
    quantity,
    invoice_date,
    unit_price,
    CAST(customer_id AS UNSIGNED) AS customer_id,
    country,
    (invoice_no LIKE 'C%') AS is_cancelled
FROM stg_online_retail
WHERE customer_id IS NOT NULL                              -- R1
  AND stock_code REGEXP '^[0-9]{5}'                        -- R2
  AND unit_price > 0                                       -- R3
  AND ((invoice_no NOT LIKE 'C%' AND quantity > 0)         -- R4
    OR (invoice_no LIKE 'C%'     AND quantity < 0));

-- Checkpoint: this is your final clean row count (after_R5)
SELECT COUNT(*) AS after_R5 FROM stg_clean;


-- ---------------------------------------------------------------------
-- STEP 6: Normalized schema (drop children first because of foreign keys)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS invoice_lines;
DROP TABLE IF EXISTS invoices;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS customers;
DROP TABLE IF EXISTS countries;

CREATE TABLE countries (
    country_id    INT AUTO_INCREMENT PRIMARY KEY,
    country_name  VARCHAR(60) NOT NULL UNIQUE
);

CREATE TABLE customers (
    customer_id   INT UNSIGNED PRIMARY KEY
);

CREATE TABLE products (
    stock_code    VARCHAR(20) PRIMARY KEY,
    description   VARCHAR(255)
);

CREATE TABLE invoices (
    invoice_no    VARCHAR(20) PRIMARY KEY,
    customer_id   INT UNSIGNED NOT NULL,
    country_id    INT NOT NULL,
    invoice_date  DATETIME NOT NULL,
    is_cancelled  TINYINT(1) NOT NULL,
    CONSTRAINT fk_inv_customer FOREIGN KEY (customer_id) REFERENCES customers(customer_id),
    CONSTRAINT fk_inv_country  FOREIGN KEY (country_id)  REFERENCES countries(country_id),
    INDEX idx_inv_customer_date (customer_id, invoice_date),
    INDEX idx_inv_date (invoice_date)
);

CREATE TABLE invoice_lines (
    line_id       BIGINT AUTO_INCREMENT PRIMARY KEY,
    invoice_no    VARCHAR(20) NOT NULL,
    stock_code    VARCHAR(20) NOT NULL,
    quantity      INT NOT NULL,
    unit_price    DECIMAL(10,2) NOT NULL,
    CONSTRAINT fk_line_invoice FOREIGN KEY (invoice_no) REFERENCES invoices(invoice_no),
    CONSTRAINT fk_line_product FOREIGN KEY (stock_code) REFERENCES products(stock_code),
    INDEX idx_line_product (stock_code)
);


-- ---------------------------------------------------------------------
-- STEP 7: Fill the normalized tables from stg_clean (order matters)
-- ---------------------------------------------------------------------
INSERT INTO countries (country_name)
SELECT DISTINCT country FROM stg_clean;

INSERT INTO customers (customer_id)
SELECT DISTINCT customer_id FROM stg_clean;

-- A stock code can have slightly different descriptions over time.
-- MAX() picks one per code. Mention this in your README.
INSERT INTO products (stock_code, description)
SELECT stock_code, MAX(description)
FROM stg_clean
GROUP BY stock_code;

INSERT INTO invoices (invoice_no, customer_id, country_id, invoice_date, is_cancelled)
SELECT s.invoice_no,
       MIN(s.customer_id),
       MIN(c.country_id),
       MIN(s.invoice_date),
       MAX(s.is_cancelled)
FROM stg_clean s
JOIN countries c ON c.country_name = s.country
GROUP BY s.invoice_no;

INSERT INTO invoice_lines (invoice_no, stock_code, quantity, unit_price)
SELECT invoice_no, stock_code, quantity, unit_price
FROM stg_clean;


-- ---------------------------------------------------------------------
-- STEP 8: Validate (every check should pass before moving to Week 2)
-- ---------------------------------------------------------------------
-- 8a. Row counts per table
SELECT 'countries' AS tbl, COUNT(*) AS n FROM countries
UNION ALL SELECT 'customers',     COUNT(*) FROM customers
UNION ALL SELECT 'products',      COUNT(*) FROM products
UNION ALL SELECT 'invoices',      COUNT(*) FROM invoices
UNION ALL SELECT 'invoice_lines', COUNT(*) FROM invoice_lines;

-- 8b. invoice_lines must equal stg_clean row count
SELECT (SELECT COUNT(*) FROM invoice_lines) = (SELECT COUNT(*) FROM stg_clean) AS lines_match;

-- 8c. No orphan lines (should return 0)
SELECT COUNT(*) AS orphan_lines
FROM invoice_lines l
LEFT JOIN invoices i ON i.invoice_no = l.invoice_no
WHERE i.invoice_no IS NULL;

-- 8d. Does each invoice have exactly one customer and one date? (should return 0)
SELECT COUNT(*) AS inconsistent_invoices
FROM (
    SELECT invoice_no
    FROM stg_clean
    GROUP BY invoice_no
    HAVING COUNT(DISTINCT customer_id) > 1
        OR COUNT(DISTINCT invoice_date) > 1
        OR COUNT(DISTINCT country) > 1
) x;

-- 8e. Sanity: date range and net revenue (sales minus returns)
SELECT MIN(invoice_date) AS first_date,
       MAX(invoice_date) AS last_date
FROM invoices;

SELECT ROUND(SUM(l.quantity * l.unit_price), 2) AS net_revenue
FROM invoice_lines l;


-- ---------------------------------------------------------------------
-- STEP 9: ER diagram
-- Workbench menu: Database > Reverse Engineer > pick retail_churn >
-- keep going through the wizard, then File > Export > Export as PNG.
-- Save it as images/er_diagram.png in your GitHub repo.
-- ---------------------------------------------------------------------
