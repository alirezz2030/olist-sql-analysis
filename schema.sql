-- ============================================================
-- SQL Sales Analysis 2 — Schema Definition (DDL)
-- Dataset: Brazilian E-Commerce Public Dataset by Olist
-- Target dialect: PostgreSQL 13+ (verified on PostgreSQL 16.4)
-- ============================================================

-- Drop tables if they exist (child tables first; CASCADE keeps re-runs clean)
DROP TABLE IF EXISTS order_reviews CASCADE;
DROP TABLE IF EXISTS order_payments CASCADE;
DROP TABLE IF EXISTS order_items CASCADE;
DROP TABLE IF EXISTS orders CASCADE;
DROP TABLE IF EXISTS products CASCADE;
DROP TABLE IF EXISTS sellers CASCADE;
DROP TABLE IF EXISTS customers CASCADE;
DROP TABLE IF EXISTS geolocation CASCADE;
DROP TABLE IF EXISTS product_category_name_translation CASCADE;
DROP VIEW IF EXISTS v_order_details CASCADE;
DROP VIEW IF EXISTS v_order_summary CASCADE;

-- ============================================================
-- Dimension Tables
-- ============================================================

CREATE TABLE customers (
    customer_id              VARCHAR(32) PRIMARY KEY,
    customer_unique_id       VARCHAR(32) NOT NULL,
    customer_zip_code_prefix INT,
    customer_city            VARCHAR(100),
    customer_state           VARCHAR(2)
);

CREATE TABLE sellers (
    seller_id              VARCHAR(32) PRIMARY KEY,
    seller_zip_code_prefix INT,
    seller_city            VARCHAR(100),
    seller_state           VARCHAR(2)
);

CREATE TABLE products (
    product_id                 VARCHAR(32) PRIMARY KEY,
    product_category_name      VARCHAR(100),
    product_name_length        INT,
    product_description_length INT,
    product_photos_qty         INT,
    product_weight_g           INT,
    product_length_cm          INT,
    product_height_cm          INT,
    product_width_cm           INT
);

CREATE TABLE product_category_name_translation (
    product_category_name         VARCHAR(100) PRIMARY KEY,
    product_category_name_english VARCHAR(100)
);

-- One row per geolocation point. ZIP prefixes repeat with different coordinates
-- in the source data, so there is no natural primary key; rows are loaded as-is.
CREATE TABLE geolocation (
    geolocation_zip_code_prefix INT,
    geolocation_lat             NUMERIC(10, 6),
    geolocation_lng             NUMERIC(10, 6),
    geolocation_city            VARCHAR(100),
    geolocation_state           VARCHAR(2)
);

-- ============================================================
-- Fact Tables
-- ============================================================

CREATE TABLE orders (
    order_id                      VARCHAR(32) PRIMARY KEY,
    customer_id                   VARCHAR(32) NOT NULL REFERENCES customers(customer_id),
    order_status                  VARCHAR(30) NOT NULL,
    order_purchase_timestamp      TIMESTAMP NOT NULL,
    order_approved_at             TIMESTAMP,
    order_delivered_carrier_date  TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP
);

-- Olist has no quantity column: one row = one unit of one product.
CREATE TABLE order_items (
    order_id            VARCHAR(32) NOT NULL REFERENCES orders(order_id),
    order_item_id       INT NOT NULL,
    product_id          VARCHAR(32) NOT NULL REFERENCES products(product_id),
    seller_id           VARCHAR(32) NOT NULL REFERENCES sellers(seller_id),
    shipping_limit_date TIMESTAMP NOT NULL,
    price               DECIMAL(10, 2) NOT NULL CHECK (price >= 0),
    freight_value       DECIMAL(10, 2) NOT NULL CHECK (freight_value >= 0),
    PRIMARY KEY (order_id, order_item_id)
);

-- payment_installments can be 0 in the source data (2 voucher rows), so the
-- constraint is non-negative rather than positive.
CREATE TABLE order_payments (
    order_id             VARCHAR(32) NOT NULL REFERENCES orders(order_id),
    payment_sequential   INT NOT NULL,
    payment_type         VARCHAR(50) NOT NULL,
    payment_installments INT NOT NULL CHECK (payment_installments >= 0),
    payment_value        DECIMAL(10, 2) NOT NULL CHECK (payment_value >= 0),
    PRIMARY KEY (order_id, payment_sequential)
);

-- A review_id is not unique in Olist (99,224 rows, 98,410 distinct review_ids);
-- (review_id, order_id) is unique. Some orders have more than one review, so
-- order-level review metrics must aggregate by order_id.
CREATE TABLE order_reviews (
    review_id               VARCHAR(32) NOT NULL,
    order_id                VARCHAR(32) NOT NULL REFERENCES orders(order_id),
    review_score            INT NOT NULL CHECK (review_score BETWEEN 1 AND 5),
    review_comment_title    TEXT,
    review_comment_message  TEXT,
    review_creation_date    TIMESTAMP NOT NULL,
    review_answer_timestamp TIMESTAMP,
    PRIMARY KEY (review_id, order_id)
);

-- ============================================================
-- Indexes for common query patterns
-- ============================================================

CREATE INDEX idx_customers_unique_id ON customers(customer_unique_id);
CREATE INDEX idx_customers_state ON customers(customer_state);
CREATE INDEX idx_sellers_state ON sellers(seller_state);
CREATE INDEX idx_products_category ON products(product_category_name);
CREATE INDEX idx_orders_customer_id ON orders(customer_id);
CREATE INDEX idx_orders_order_purchase_timestamp ON orders(order_purchase_timestamp);
CREATE INDEX idx_orders_order_status ON orders(order_status);
CREATE INDEX idx_order_items_order_id ON order_items(order_id);
CREATE INDEX idx_order_items_product_id ON order_items(product_id);
CREATE INDEX idx_order_items_seller_id ON order_items(seller_id);
CREATE INDEX idx_order_payments_order_id ON order_payments(order_id);
CREATE INDEX idx_order_reviews_order_id ON order_reviews(order_id);

-- ============================================================
-- End of Schema
-- ============================================================
