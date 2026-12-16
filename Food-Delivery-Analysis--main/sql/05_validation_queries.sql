-- ============================================================================
-- 05_validation_queries.sql
-- Post-Load Data Integrity, Reconciliation & View Smoke Tests
-- ============================================================================

-- 1. Table Row Count Verification
SELECT 'RESTAURANTS' AS entity, COUNT(*) AS row_count FROM RESTAURANTS
UNION ALL
SELECT 'CUSTOMERS'   AS entity, COUNT(*) AS row_count FROM CUSTOMERS
UNION ALL
SELECT 'ORDERS'      AS entity, COUNT(*) AS row_count FROM ORDERS
UNION ALL
SELECT 'RATINGS'     AS entity, COUNT(*) AS row_count FROM RATINGS;

-- 2. Duplicate Order ID Check (Expected: 0 rows)
SELECT order_id, COUNT(*) AS cnt
FROM ORDERS
GROUP BY order_id
HAVING COUNT(*) > 1;

-- 3. Orphan Foreign Key Checks (Expected: 0)
SELECT COUNT(*) AS orphan_restaurant_orders
FROM ORDERS o
LEFT JOIN RESTAURANTS r ON o.restaurant_id = r.restaurant_id
WHERE r.restaurant_id IS NULL;

SELECT COUNT(*) AS orphan_customer_orders
FROM ORDERS o
LEFT JOIN CUSTOMERS c ON o.customer_id = c.customer_id
WHERE c.customer_id IS NULL;

-- 4. Invalid Timing / Range Checks (Expected: 0)
SELECT
    SUM(CASE WHEN kpt_duration_min <= 0 THEN 1 ELSE 0 END)         AS invalid_kpt_rows,
    SUM(CASE WHEN rider_wait_time_min < 0 THEN 1 ELSE 0 END)       AS invalid_wait_rows,
    SUM(CASE WHEN fulfillment_duration_min <= 0 THEN 1 ELSE 0 END) AS invalid_fulfill_rows,
    SUM(CASE WHEN total_amount <= 0 THEN 1 ELSE 0 END)             AS invalid_amount_rows
FROM ORDERS;

-- 5. Revenue & Rating Reconciliation Check
SELECT
    COUNT(o.order_id)             AS total_orders,
    ROUND(SUM(o.total_amount), 2) AS total_revenue_inr,
    COUNT(rt.rating)              AS rated_orders,
    ROUND(AVG(rt.rating), 2)      AS avg_rating
FROM ORDERS o
LEFT JOIN RATINGS rt ON o.order_id = rt.order_id;

-- 6. Power BI View Smoke Test
SELECT COUNT(*) AS vw_perf_rows   FROM VW_RESTAURANT_PERFORMANCE;
SELECT COUNT(*) AS vw_top10_rows  FROM VW_TOP_RESTAURANTS;
SELECT COUNT(*) AS vw_month_rows  FROM VW_MONTHLY_ORDER_TRENDS;
