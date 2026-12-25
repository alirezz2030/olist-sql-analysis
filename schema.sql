-- ============================================================
# SQL Sales Analysis 2 — Schema Definition (DDL)
# Dataset: Brazilian Olist E-commerce (multi-table relational)
# ============================================================

-- Drop tables if they exist (for clean re-runs)
DROP TABLE IF EXISTS order_reviews CASCADE;
DROP TABLE IF EXISTS order_payments CASCADE;
DROP TABLE IF EXISTS order_items CASCADE;
DROP TABLE IF EXISTS orders CASCADE;
DROP TABLE IF EXISTS products CASCADE;
DROP TABLE IF EXISTS sellers CASCADE;
DROP TABLE IF EXISTS customers CASCADE;
DROP TABLE IF EXISTS geolocation CASCADE;
DROP TABLE IF EXISTS product_category_name_translation CASCADE;

-- ============================================================
-- Dimension Tables
-- ============================================================

CREATE TABLE customers (
    customer_id             VARCHAR(32) PRIMARY KEY,
    customer_unique_id      VARCHAR(32) NOT NULL,
    customer_zip_code_prefix INT,
    customer_city           VARCHAR(100),
    customer_state          VARCHAR(2)
);

CREATE TABLE sellers (
    seller_id               VARCHAR(32) PRIMARY KEY,
    seller_zip_code_prefix  INT,
    seller_city             VARCHAR(100),
    seller_state            VARCHAR(2)
);

CREATE TABLE products (
    product_id              VARCHAR(32) PRIMARY KEY,
    product_category_name   VARCHAR(100),
    product_name_length     INT,
    product_description_length INT,
    product_photos_qty      INT,
    product_weight_g        INT,
    product_length_cm       INT,
    product_height_cm       INT,
    product_width_cm        INT
);

CREATE TABLE product_category_name_translation (
    product_category_name          VARCHAR(100) PRIMARY KEY,
    product_category_name_english  VARCHAR(100)
);

CREATE TABLE geolocation (
    geolocation_zip_code_prefix  INT,
    geolocation_lat              DECIMAL(10, 6),
    geolocation_lng              DECIMAL(10, 6),
    geolocation_city             VARCHAR(100),
    geolocation_state            VARCHAR(2),
    PRIMARY KEY (geolocation_zip_code_prefix, geolocation_city, geolocation_state)
);

-- ============================================================
-- Fact Tables
-- ============================================================

CREATE TABLE orders (
    order_id                  VARCHAR(32) PRIMARY KEY,
    customer_id               VARCHAR(32) NOT NULL REFERENCES customers(customer_id),
    order_status              VARCHAR(30) NOT NULL,
    order_purchase_timestamp  TIMESTAMP NOT NULL,
    order_approved_at         TIMESTAMP,
    order_delivered_carrier_date TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP
);

CREATE TABLE order_items (
    order_id         VARCHAR(32) NOT NULL REFERENCES orders(order_id),
    order_item_id    INT NOT NULL,
    product_id       VARCHAR(32) NOT NULL REFERENCES products(product_id),
    seller_id        VARCHAR(32) NOT NULL REFERENCES sellers(seller_id),
    shipping_limit_date TIMESTAMP NOT NULL,
    price            DECIMAL(10, 2) NOT NULL CHECK (price >= 0),
    freight_value    DECIMAL(10, 2) NOT NULL CHECK (freight_value >= 0),
    PRIMARY KEY (order_id, order_item_id)
);

CREATE TABLE order_payments (
    order_id              VARCHAR(32) NOT NULL REFERENCES orders(order_id),
    payment_sequential    INT NOT NULL,
    payment_type          VARCHAR(50) NOT NULL,
    payment_installments  INT NOT NULL CHECK (payment_installments > 0),
    payment_value         DECIMAL(10, 2) NOT NULL CHECK (payment_value >= 0),
    PRIMARY KEY (order_id, payment_sequential)
);

CREATE TABLE order_reviews (
    review_id               VARCHAR(32) PRIMARY KEY,
    order_id                VARCHAR(32) NOT NULL REFERENCES orders(order_id),
    review_score            INT NOT NULL CHECK (review_score BETWEEN 1 AND 5),
    review_comment_title    TEXT,
    review_comment_message  TEXT,
    review_creation_date    TIMESTAMP NOT NULL,
    review_answer_timestamp TIMESTAMP
);

-- ============================================================
-- Indexes for common query patterns
-- ============================================================

CREATE INDEX idx_orders_customer_id ON orders(customer_id);
CREATE INDEX idx_orders_order_purchase_timestamp ON orders(order_purchase_timestamp);
CREATE INDEX idx_orders_order_status ON orders(order_status);
CREATE INDEX idx_order_items_order_id ON order_items(order_id);
CREATE INDEX idx_order_items_product_id ON order_items(product_id);
CREATE INDEX idx_order_items_seller_id ON order_items(seller_id);
CREATE INDEX idx_order_payments_order_id ON order_payments(order_id);
CREATE INDEX idx_order_reviews_order_id ON order_reviews(order_id);
CREATE INDEX idx_products_category ON products(product_category_name);
CREATE INDEX idx_customers_state ON customers(customer_state);
CREATE INDEX idx_sellers_state ON sellers(seller_state);

-- ============================================================
-- End of Schema
-- ============================================================
