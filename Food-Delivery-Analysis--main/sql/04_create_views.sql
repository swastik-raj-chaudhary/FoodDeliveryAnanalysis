-- ============================================================================
-- 04_create_views.sql
-- Reusable Oracle SQL Views for Power BI Consumption
-- ============================================================================

-- 1. VW_RESTAURANT_PERFORMANCE
CREATE OR REPLACE VIEW VW_RESTAURANT_PERFORMANCE AS
SELECT
    r.restaurant_id,
    r.restaurant_name,
    r.primary_subzone,
    r.city,
    r.restaurant_name || ' - ' || r.primary_subzone AS outlet_label,
    COUNT(o.order_id)                         AS total_orders,
    SUM(CASE WHEN o.order_status = 'Delivered' THEN 1 ELSE 0 END) AS delivered_orders,
    SUM(CASE WHEN o.order_status = 'Rejected' THEN 1 ELSE 0 END)  AS rejected_orders,
    ROUND(SUM(o.total_amount), 2)             AS total_revenue_inr,
    ROUND(AVG(o.total_amount), 2)             AS avg_order_value_inr,
    ROUND(AVG(o.kpt_duration_min), 2)         AS avg_kpt_min,
    ROUND(AVG(o.rider_wait_time_min), 2)      AS avg_rider_wait_min,
    ROUND(AVG(o.fulfillment_duration_min), 2) AS avg_fulfillment_min,
    COUNT(o.fulfillment_duration_min)         AS valid_timed_orders,
    SUM(CASE WHEN o.is_delayed_order = 1 THEN 1 ELSE 0 END) AS delayed_orders,
    ROUND(
        100 * SUM(CASE WHEN o.is_delayed_order = 1 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(o.fulfillment_duration_min), 0),
        2
    ) AS delayed_orders_pct,
    COUNT(rt.rating)                          AS rated_orders,
    ROUND(AVG(rt.rating), 2)                  AS avg_customer_rating
FROM RESTAURANTS r
JOIN ORDERS o
    ON r.restaurant_id = o.restaurant_id
LEFT JOIN RATINGS rt
    ON o.order_id = rt.order_id
GROUP BY r.restaurant_id, r.restaurant_name, r.primary_subzone, r.city;

-- 2. VW_DELIVERY_ANALYSIS (Order-level view for slicing by Date, Status, Subzone)
CREATE OR REPLACE VIEW VW_DELIVERY_ANALYSIS AS
SELECT
    o.order_id,
    o.restaurant_id,
    r.restaurant_name,
    r.primary_subzone,
    r.restaurant_name || ' - ' || r.primary_subzone AS outlet_label,
    o.subzone AS order_subzone,
    o.customer_id,
    o.order_placed_at,
    TRUNC(o.order_placed_at)                  AS order_date,
    TO_CHAR(o.order_placed_at, 'YYYY-MM')     AS order_year_month,
    EXTRACT(HOUR FROM o.order_placed_at)      AS order_hour,
    o.order_status,
    o.distance_label,
    o.distance_km,
    o.item_count,
    o.total_amount,
    o.total_discount,
    o.kpt_duration_min,
    o.rider_wait_time_min,
    o.fulfillment_duration_min,
    o.order_ready_marked,
    o.cancellation_reason,
    o.is_kpt_outlier,
    o.is_rider_wait_outlier,
    o.is_fulfillment_outlier,
    o.is_delayed_order,
    rt.rating,
    rt.complaint_tag
FROM ORDERS o
JOIN RESTAURANTS r
    ON o.restaurant_id = r.restaurant_id
LEFT JOIN RATINGS rt
    ON o.order_id = rt.order_id;

-- 3. VW_RATING_ANALYSIS
CREATE OR REPLACE VIEW VW_RATING_ANALYSIS AS
SELECT
    o.order_id,
    o.restaurant_id,
    r.restaurant_name,
    r.primary_subzone,
    r.restaurant_name || ' - ' || r.primary_subzone AS outlet_label,
    TRUNC(o.order_placed_at)                  AS order_date,
    TO_CHAR(o.order_placed_at, 'YYYY-MM')     AS order_year_month,
    o.order_status,
    o.fulfillment_duration_min,
    o.is_delayed_order,
    rt.rating,
    rt.review_text,
    rt.complaint_tag,
    CASE
        WHEN rt.rating IS NULL THEN 'Unrated'
        WHEN rt.rating >= 4 THEN 'Positive (4-5)'
        WHEN rt.rating = 3  THEN 'Neutral (3)'
        ELSE 'Negative (1-2)'
    END AS rating_sentiment_band
FROM ORDERS o
JOIN RESTAURANTS r
    ON o.restaurant_id = r.restaurant_id
LEFT JOIN RATINGS rt
    ON o.order_id = rt.order_id;

-- 4. VW_TOP_RESTAURANTS (Top 10 Outlets Ranked by Order Volume)
CREATE OR REPLACE VIEW VW_TOP_RESTAURANTS AS
SELECT
    restaurant_id,
    restaurant_name,
    primary_subzone,
    outlet_label,
    total_orders,
    total_revenue_inr,
    avg_fulfillment_min,
    delayed_orders_pct,
    rated_orders,
    avg_customer_rating,
    RANK() OVER (ORDER BY total_orders DESC) AS volume_rank
FROM VW_RESTAURANT_PERFORMANCE
ORDER BY volume_rank
FETCH FIRST 10 ROWS ONLY;

-- 5. VW_MONTHLY_ORDER_TRENDS
CREATE OR REPLACE VIEW VW_MONTHLY_ORDER_TRENDS AS
SELECT
    TO_CHAR(o.order_placed_at, 'YYYY-MM')     AS order_year_month,
    MIN(TRUNC(o.order_placed_at, 'MM'))       AS month_start_date,
    COUNT(o.order_id)                         AS total_orders,
    COUNT(DISTINCT o.customer_id)             AS unique_customers,
    ROUND(SUM(o.total_amount), 2)             AS total_revenue_inr,
    ROUND(AVG(o.total_amount), 2)             AS avg_order_value_inr,
    ROUND(AVG(o.kpt_duration_min), 2)         AS avg_kpt_min,
    ROUND(AVG(o.rider_wait_time_min), 2)      AS avg_rider_wait_min,
    ROUND(AVG(o.fulfillment_duration_min), 2) AS avg_fulfillment_min,
    SUM(CASE WHEN o.is_delayed_order = 1 THEN 1 ELSE 0 END) AS delayed_orders,
    ROUND(
        100 * SUM(CASE WHEN o.is_delayed_order = 1 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(o.fulfillment_duration_min), 0),
        2
    ) AS delayed_orders_pct,
    ROUND(AVG(rt.rating), 2)                  AS avg_customer_rating
FROM ORDERS o
LEFT JOIN RATINGS rt
    ON o.order_id = rt.order_id
GROUP BY TO_CHAR(o.order_placed_at, 'YYYY-MM')
ORDER BY order_year_month;
