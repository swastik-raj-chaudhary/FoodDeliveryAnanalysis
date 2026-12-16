-- ============================================================================
-- 03_analysis_queries.sql
-- Oracle SQL Analytical Queries for Food Delivery Operations
-- ============================================================================

-- 1. Total Orders
SELECT COUNT(*) AS total_orders
FROM ORDERS;

-- 2. Total Restaurants (Unique Outlets & Distinct Brands)
SELECT
    COUNT(DISTINCT restaurant_id)   AS total_restaurant_outlets,
    COUNT(DISTINCT restaurant_name) AS total_restaurant_brands
FROM RESTAURANTS;

-- 3. Average Delivery / Pre-Dispatch Fulfillment Time (NULL-safe)
SELECT
    ROUND(AVG(kpt_duration_min), 2)         AS avg_kpt_minutes,
    ROUND(AVG(rider_wait_time_min), 2)      AS avg_rider_wait_minutes,
    ROUND(AVG(fulfillment_duration_min), 2) AS avg_fulfillment_minutes,
    COUNT(fulfillment_duration_min)         AS valid_timed_orders
FROM ORDERS;

-- 4. Average Customer Rating (NULL-safe; excludes unrated orders)
SELECT
    ROUND(AVG(r.rating), 2) AS avg_customer_rating,
    COUNT(r.rating)         AS total_rated_orders,
    (SELECT COUNT(*) FROM ORDERS) - COUNT(r.rating) AS unrated_orders
FROM RATINGS r;

-- 5. Restaurant-wise Order Count (Outlet & Brand)
SELECT
    r.restaurant_id,
    r.restaurant_name,
    r.primary_subzone,
    COUNT(o.order_id)                AS total_orders,
    ROUND(SUM(o.total_amount), 2)    AS total_revenue_inr
FROM RESTAURANTS r
JOIN ORDERS o
    ON r.restaurant_id = o.restaurant_id
GROUP BY r.restaurant_id, r.restaurant_name, r.primary_subzone
ORDER BY total_orders DESC;

-- 6. Top 10 Performing Restaurant Outlets (Composite Score: Volume + Rating + Speed)
WITH outlet_metrics AS (
    SELECT
        r.restaurant_id,
        r.restaurant_name,
        r.primary_subzone,
        COUNT(o.order_id)                                        AS total_orders,
        ROUND(SUM(o.total_amount), 2)                            AS total_revenue_inr,
        ROUND(AVG(o.fulfillment_duration_min), 2)                AS avg_fulfillment_min,
        ROUND(AVG(rt.rating), 2)                                 AS avg_rating,
        COUNT(rt.rating)                                         AS rated_orders,
        ROUND(
            100 * SUM(CASE WHEN o.is_delayed_order = 1 THEN 1 ELSE 0 END)
            / NULLIF(COUNT(o.fulfillment_duration_min), 0),
            2
        ) AS delayed_pct
    FROM RESTAURANTS r
    JOIN ORDERS o
        ON r.restaurant_id = o.restaurant_id
    LEFT JOIN RATINGS rt
        ON o.order_id = rt.order_id
    GROUP BY r.restaurant_id, r.restaurant_name, r.primary_subzone
)
SELECT
    restaurant_id,
    restaurant_name || ' - ' || primary_subzone AS outlet_name,
    total_orders,
    total_revenue_inr,
    avg_fulfillment_min,
    avg_rating,
    rated_orders,
    delayed_pct
FROM outlet_metrics
ORDER BY total_orders DESC, avg_rating DESC NULLS LAST
FETCH FIRST 10 ROWS ONLY;

-- 7. Fastest Restaurant Outlets (Overall & High-Volume >= 100 Orders)
SELECT
    r.restaurant_id,
    r.restaurant_name || ' - ' || r.primary_subzone AS outlet_name,
    COUNT(o.order_id)                         AS total_orders,
    ROUND(AVG(o.kpt_duration_min), 2)         AS avg_kpt_min,
    ROUND(AVG(o.rider_wait_time_min), 2)      AS avg_rider_wait_min,
    ROUND(AVG(o.fulfillment_duration_min), 2) AS avg_fulfillment_min
FROM RESTAURANTS r
JOIN ORDERS o
    ON r.restaurant_id = o.restaurant_id
GROUP BY r.restaurant_id, r.restaurant_name, r.primary_subzone
HAVING COUNT(o.order_id) >= 100
ORDER BY avg_fulfillment_min ASC
FETCH FIRST 5 ROWS ONLY;

-- 8. Slowest Restaurant Outlets (All Outlets & High-Volume >= 100 Orders)
SELECT
    r.restaurant_id,
    r.restaurant_name || ' - ' || r.primary_subzone AS outlet_name,
    COUNT(o.order_id)                         AS total_orders,
    ROUND(AVG(o.kpt_duration_min), 2)         AS avg_kpt_min,
    ROUND(AVG(o.rider_wait_time_min), 2)      AS avg_rider_wait_min,
    ROUND(AVG(o.fulfillment_duration_min), 2) AS avg_fulfillment_min
FROM RESTAURANTS r
JOIN ORDERS o
    ON r.restaurant_id = o.restaurant_id
GROUP BY r.restaurant_id, r.restaurant_name, r.primary_subzone
HAVING COUNT(o.fulfillment_duration_min) >= 10
ORDER BY avg_fulfillment_min DESC
FETCH FIRST 5 ROWS ONLY;

-- 9. Restaurants with Low Ratings (Minimum 5 Rated Orders to Avoid Small-Sample Bias)
SELECT
    r.restaurant_id,
    r.restaurant_name || ' - ' || r.primary_subzone AS outlet_name,
    COUNT(rt.rating)                        AS rated_orders,
    ROUND(AVG(rt.rating), 2)                AS avg_rating,
    SUM(CASE WHEN rt.rating <= 2 THEN 1 ELSE 0 END) AS low_rating_count
FROM RESTAURANTS r
JOIN ORDERS o
    ON r.restaurant_id = o.restaurant_id
JOIN RATINGS rt
    ON o.order_id = rt.order_id
WHERE rt.rating IS NOT NULL
GROUP BY r.restaurant_id, r.restaurant_name, r.primary_subzone
HAVING COUNT(rt.rating) >= 5
ORDER BY avg_rating ASC, low_rating_count DESC;

-- 10. Orders with Unusually Long Fulfillment Times (Flagged IQR Outliers > 42.17 min)
SELECT
    o.order_id,
    r.restaurant_name,
    o.subzone,
    o.order_placed_at,
    o.order_status,
    o.item_count,
    o.kpt_duration_min,
    o.rider_wait_time_min,
    o.fulfillment_duration_min,
    o.order_ready_marked
FROM ORDERS o
JOIN RESTAURANTS r
    ON o.restaurant_id = r.restaurant_id
WHERE o.is_fulfillment_outlier = 1
ORDER BY o.fulfillment_duration_min DESC
FETCH FIRST 25 ROWS ONLY;

-- 11. Delivery / Fulfillment Delay Analysis (By Order Ready Marked & Hour Band)
SELECT
    o.order_ready_marked,
    COUNT(*) AS total_orders,
    COUNT(o.fulfillment_duration_min) AS timed_orders,
    ROUND(AVG(o.kpt_duration_min), 2) AS avg_kpt_min,
    ROUND(AVG(o.rider_wait_time_min), 2) AS avg_rider_wait_min,
    ROUND(AVG(o.fulfillment_duration_min), 2) AS avg_fulfillment_min,
    SUM(CASE WHEN o.is_delayed_order = 1 THEN 1 ELSE 0 END) AS delayed_orders,
    ROUND(
        100 * SUM(CASE WHEN o.is_delayed_order = 1 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(o.fulfillment_duration_min), 0),
        2
    ) AS delayed_pct
FROM ORDERS o
GROUP BY o.order_ready_marked
ORDER BY delayed_pct DESC;

-- 12. Monthly Order Trends (Volume, Revenue, Fulfillment Speed, Delay Rate)
SELECT
    TO_CHAR(o.order_placed_at, 'YYYY-MM') AS order_month,
    COUNT(o.order_id)                     AS total_orders,
    ROUND(SUM(o.total_amount), 2)         AS total_revenue_inr,
    ROUND(AVG(o.total_amount), 2)         AS avg_order_value_inr,
    ROUND(AVG(o.fulfillment_duration_min), 2) AS avg_fulfillment_min,
    ROUND(
        100 * SUM(CASE WHEN o.is_delayed_order = 1 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(o.fulfillment_duration_min), 0),
        2
    ) AS delayed_pct,
    ROUND(AVG(rt.rating), 2)              AS avg_rating
FROM ORDERS o
LEFT JOIN RATINGS rt
    ON o.order_id = rt.order_id
GROUP BY TO_CHAR(o.order_placed_at, 'YYYY-MM')
ORDER BY order_month;

-- 13. Restaurant Performance Ranking using RANK() and DENSE_RANK()
WITH perf AS (
    SELECT
        r.restaurant_id,
        r.restaurant_name,
        r.primary_subzone,
        COUNT(o.order_id)                         AS total_orders,
        ROUND(SUM(o.total_amount), 2)             AS total_revenue_inr,
        ROUND(AVG(o.fulfillment_duration_min), 2) AS avg_fulfillment_min,
        ROUND(AVG(rt.rating), 2)                  AS avg_rating
    FROM RESTAURANTS r
    JOIN ORDERS o
        ON r.restaurant_id = o.restaurant_id
    LEFT JOIN RATINGS rt
        ON o.order_id = rt.order_id
    GROUP BY r.restaurant_id, r.restaurant_name, r.primary_subzone
)
SELECT
    restaurant_id,
    restaurant_name || ' - ' || primary_subzone AS outlet_name,
    total_orders,
    total_revenue_inr,
    avg_fulfillment_min,
    avg_rating,
    RANK() OVER (ORDER BY total_orders DESC)                    AS volume_rank,
    DENSE_RANK() OVER (ORDER BY avg_fulfillment_min ASC)        AS speed_dense_rank,
    DENSE_RANK() OVER (ORDER BY avg_rating DESC NULLS LAST)     AS rating_dense_rank
FROM perf
ORDER BY volume_rank;

-- 14. Comparison of Restaurant Ratings and Delivery Efficiency Tiers
WITH summary AS (
    SELECT
        r.restaurant_id,
        r.restaurant_name || ' - ' || r.primary_subzone AS outlet_name,
        COUNT(o.order_id)                         AS total_orders,
        ROUND(AVG(o.fulfillment_duration_min), 2) AS avg_fulfillment_min,
        ROUND(AVG(rt.rating), 2)                  AS avg_rating,
        COUNT(rt.rating)                          AS rated_orders
    FROM RESTAURANTS r
    JOIN ORDERS o
        ON r.restaurant_id = o.restaurant_id
    LEFT JOIN RATINGS rt
        ON o.order_id = rt.order_id
    GROUP BY r.restaurant_id, r.restaurant_name, r.primary_subzone
)
SELECT
    outlet_name,
    total_orders,
    avg_fulfillment_min,
    avg_rating,
    rated_orders,
    CASE
        WHEN avg_fulfillment_min <= 22 AND avg_rating >= 4.40 THEN 'Star Performer (Fast & High Rated)'
        WHEN avg_fulfillment_min <= 22 AND avg_rating < 4.40  THEN 'Fast but Needs Quality Focus'
        WHEN avg_fulfillment_min > 22  AND avg_rating >= 4.40 THEN 'High Quality but Slow Fulfillment'
        ELSE 'Needs Operational & Quality Improvement'
    END AS efficiency_quadrant
FROM summary
WHERE rated_orders >= 5
ORDER BY total_orders DESC;
