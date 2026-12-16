-- ============================================================================
-- 01_create_tables.sql
-- Oracle SQL Normalized Schema (3NF) for Food Delivery Analysis
-- Compatible with Oracle Database 19c, 21c, 23ai, and Autonomous Database
-- ============================================================================
-- Note: DELIVERY_PARTNERS is intentionally omitted because the source Kaggle
-- dataset (Food Delivery Order History Data) does not provide Driver/Partner IDs.

-- Drop tables in dependency order if re-initializing
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE RATINGS CASCADE CONSTRAINTS';
EXCEPTION
    WHEN OTHERS THEN IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE ORDERS CASCADE CONSTRAINTS';
EXCEPTION
    WHEN OTHERS THEN IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE CUSTOMERS CASCADE CONSTRAINTS';
EXCEPTION
    WHEN OTHERS THEN IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE RESTAURANTS CASCADE CONSTRAINTS';
EXCEPTION
    WHEN OTHERS THEN IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

-- ----------------------------------------------------------------------------
-- 1. RESTAURANTS (21 unique outlet IDs across 6 brands)
-- ----------------------------------------------------------------------------
CREATE TABLE RESTAURANTS (
    restaurant_id    NUMBER(12)     NOT NULL,
    restaurant_name  VARCHAR2(150)  NOT NULL,
    primary_subzone  VARCHAR2(100)  NOT NULL,
    city             VARCHAR2(100)  NOT NULL,
    CONSTRAINT pk_restaurants PRIMARY KEY (restaurant_id)
);

-- ----------------------------------------------------------------------------
-- 2. CUSTOMERS (11,607 unique anonymized customer IDs)
-- ----------------------------------------------------------------------------
CREATE TABLE CUSTOMERS (
    customer_id      VARCHAR2(128)  NOT NULL,
    first_seen_at    TIMESTAMP,
    CONSTRAINT pk_customers PRIMARY KEY (customer_id)
);

-- ----------------------------------------------------------------------------
-- 3. ORDERS (21,321 order transactions)
-- ----------------------------------------------------------------------------
CREATE TABLE ORDERS (
    order_id                     NUMBER(14)     NOT NULL,
    restaurant_id                NUMBER(12)     NOT NULL,
    customer_id                  VARCHAR2(128)  NOT NULL,
    subzone                      VARCHAR2(100)  NOT NULL,
    order_placed_at              TIMESTAMP      NOT NULL,
    order_status                 VARCHAR2(40)   NOT NULL,
    delivery_channel             VARCHAR2(60)   NOT NULL,
    distance_label               VARCHAR2(20)   NOT NULL,
    distance_km                  NUMBER(5,2),
    items_in_order               VARCHAR2(4000) NOT NULL,
    item_count                   NUMBER(5)      NOT NULL,
    instructions                 VARCHAR2(2000),
    discount_construct           VARCHAR2(255),
    bill_subtotal                NUMBER(12,2)   NOT NULL,
    packaging_charges            NUMBER(10,2)   DEFAULT 0 NOT NULL,
    promo_discount               NUMBER(10,2)   DEFAULT 0 NOT NULL,
    flat_discount                NUMBER(10,2)   DEFAULT 0 NOT NULL,
    gold_discount                NUMBER(10,2)   DEFAULT 0 NOT NULL,
    brand_pack_discount          NUMBER(10,2)   DEFAULT 0 NOT NULL,
    total_discount               NUMBER(10,2)   DEFAULT 0 NOT NULL,
    total_amount                 NUMBER(12,2)   NOT NULL,
    kpt_duration_min             NUMBER(8,2),
    rider_wait_time_min          NUMBER(8,2),
    fulfillment_duration_min     NUMBER(8,2),
    order_ready_marked           VARCHAR2(30)   NOT NULL,
    cancellation_reason          VARCHAR2(150),
    restaurant_compensation      NUMBER(10,2),
    restaurant_penalty           NUMBER(10,2),
    kpt_zero_corrected           NUMBER(1)      DEFAULT 0 NOT NULL,
    is_kpt_outlier               NUMBER(1),
    is_rider_wait_outlier        NUMBER(1),
    is_fulfillment_outlier       NUMBER(1),
    is_total_amount_outlier      NUMBER(1)      DEFAULT 0 NOT NULL,
    is_delayed_order             NUMBER(1),
    is_repeat_same_minute_order  NUMBER(1)      DEFAULT 0 NOT NULL,
    CONSTRAINT pk_orders PRIMARY KEY (order_id),
    CONSTRAINT fk_orders_restaurant FOREIGN KEY (restaurant_id)
        REFERENCES RESTAURANTS (restaurant_id),
    CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id)
        REFERENCES CUSTOMERS (customer_id),
    CONSTRAINT chk_orders_status CHECK (
        order_status IN (
            'Delivered', 'Rejected', 'Returned',
            'Return cancelled', 'Picked up', 'Timed out'
        )
    ),
    CONSTRAINT chk_orders_amounts CHECK (
        bill_subtotal >= 0 AND packaging_charges >= 0 AND total_amount > 0
    ),
    CONSTRAINT chk_orders_timings CHECK (
        (kpt_duration_min IS NULL OR kpt_duration_min > 0) AND
        (rider_wait_time_min IS NULL OR rider_wait_time_min >= 0) AND
        (fulfillment_duration_min IS NULL OR fulfillment_duration_min > 0)
    ),
    CONSTRAINT chk_orders_flags CHECK (
        kpt_zero_corrected IN (0, 1) AND
        is_total_amount_outlier IN (0, 1) AND
        is_repeat_same_minute_order IN (0, 1) AND
        (is_kpt_outlier IS NULL OR is_kpt_outlier IN (0, 1)) AND
        (is_rider_wait_outlier IS NULL OR is_rider_wait_outlier IN (0, 1)) AND
        (is_fulfillment_outlier IS NULL OR is_fulfillment_outlier IN (0, 1)) AND
        (is_delayed_order IS NULL OR is_delayed_order IN (0, 1))
    )
);

-- ----------------------------------------------------------------------------
-- 4. RATINGS (Normalized feedback entity for rated/reviewed/complained orders)
-- ----------------------------------------------------------------------------
CREATE TABLE RATINGS (
    rating_id       NUMBER GENERATED BY DEFAULT ON NULL AS IDENTITY NOT NULL,
    order_id        NUMBER(14)     NOT NULL,
    rating          NUMBER(2,1),
    review_text     VARCHAR2(4000),
    complaint_tag   VARCHAR2(200),
    CONSTRAINT pk_ratings PRIMARY KEY (rating_id),
    CONSTRAINT uq_ratings_order UNIQUE (order_id),
    CONSTRAINT fk_ratings_order FOREIGN KEY (order_id)
        REFERENCES ORDERS (order_id) ON DELETE CASCADE,
    CONSTRAINT chk_ratings_range CHECK (
        rating IS NULL OR (rating >= 1 AND rating <= 5)
    )
);

-- Analytical indexes for joins, time-series queries, and Power BI filters
CREATE INDEX idx_orders_restaurant_id ON ORDERS (restaurant_id);
CREATE INDEX idx_orders_customer_id   ON ORDERS (customer_id);
CREATE INDEX idx_orders_placed_at     ON ORDERS (order_placed_at);
CREATE INDEX idx_orders_status        ON ORDERS (order_status);
CREATE INDEX idx_orders_subzone       ON ORDERS (subzone);
