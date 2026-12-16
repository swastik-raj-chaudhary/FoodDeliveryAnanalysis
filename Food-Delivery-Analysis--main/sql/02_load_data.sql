-- ============================================================================
-- 02_load_data.sql
-- Data Loading Guide & Oracle Staging / Verification Companion Script
-- ============================================================================
-- Primary automated loading is performed by python/load_to_oracle.py using
-- python-oracledb (batch executemany + transaction rollback + duplicate guard).
--
-- Execution order on macOS / Oracle Client / SQL Developer:
--   1. Run @sql/01_create_tables.sql
--   2. Run from terminal: python python/load_to_oracle.py
--   3. Run post-load verification below (or @sql/05_validation_queries.sql)

-- Optional: Quick row-count verification after python/load_to_oracle.py runs
SELECT 'RESTAURANTS' AS table_name, COUNT(*) AS row_count FROM RESTAURANTS
UNION ALL
SELECT 'CUSTOMERS'   AS table_name, COUNT(*) AS row_count FROM CUSTOMERS
UNION ALL
SELECT 'ORDERS'      AS table_name, COUNT(*) AS row_count FROM ORDERS
UNION ALL
SELECT 'RATINGS'     AS table_name, COUNT(*) AS row_count FROM RATINGS;

-- Sample SQL*Loader / External Table alternative reference:
-- If loading via Oracle SQL Developer "Import Data" wizard:
--   1. Import distinct (restaurant_id, restaurant_name, primary_subzone, city) into RESTAURANTS
--   2. Import distinct (customer_id, MIN(order_placed_at)) into CUSTOMERS
--   3. Import order columns into ORDERS
--   4. Import non-null (order_id, rating, review_text, complaint_tag) into RATINGS
