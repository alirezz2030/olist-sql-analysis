-- ============================================================
# SQL Sales Analysis 2 — Index Performance Comparison
# Compares query performance with and without indexes on large tables
# ============================================================

-- NOTE: To run this in production, execute on a restored copy of the full Olist dataset
-- (100k+ orders) to see meaningful timing differences.

-- ============================================================
-- STEP 1: Run query WITHOUT the index on orders(customer_id)
-- ============================================================

-- Drop the index first to simulate no-index scenario
-- DROP INDEX IF EXISTS idx_orders_customer_id;

EXPLAIN ANALYZE
SELECT
    c.customer_id,
    COUNT(DISTINCT o.order_id) AS total_orders,
    ROUND(SUM(oi.price)::numeric, 2) AS total_revenue
FROM customers c
JOIN orders o ON c.customer_id = o.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_id
ORDER BY total_revenue DESC
LIMIT 20;

-- Expected: Sequential Scan on orders, Hash Join, higher execution time
-- Look for: "Seq Scan on orders" and total execution time in ms

-- ============================================================
-- STEP 2: Run query WITH the index on orders(customer_id)
-- ============================================================

-- Recreate the index
-- CREATE INDEX idx_orders_customer_id ON orders(customer_id);

EXPLAIN ANALYZE
SELECT
    c.customer_id,
    COUNT(DISTINCT o.order_id) AS total_orders,
    ROUND(SUM(oi.price)::numeric, 2) AS total_revenue
FROM customers c
JOIN orders o ON c.customer_id = o.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_id
ORDER BY total_revenue DESC
LIMIT 20;

-- Expected: Index Scan or Bitmap Heap Scan on orders using idx_orders_customer_id,
-- lower execution time than the no-index version

-- ============================================================
-- STEP 3: Index on order_purchase_timestamp for time-based queries
-- ============================================================

-- CREATE INDEX idx_orders_order_purchase_timestamp ON orders(order_purchase_timestamp);

EXPLAIN ANALYZE
SELECT
    DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
    ROUND(SUM(oi.price)::numeric, 2) AS monthly_revenue
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_purchase_timestamp >= '2024-01-01'
  AND o.order_purchase_timestamp < '2024-04-01'
  AND o.order_status = 'delivered'
GROUP BY order_month
ORDER BY order_month;

-- With index: Index Scan using idx_orders_order_purchase_timestamp
-- Without index: Sequential Scan on orders (slower on large tables)

-- ============================================================
-- STEP 4: Composite index for customer + status queries
-- ============================================================

-- CREATE INDEX idx_orders_customer_status ON orders(customer_id, order_status);

EXPLAIN ANALYZE
SELECT
    c.customer_state,
    COUNT(*) AS order_count
FROM customers c
JOIN orders o ON c.customer_id = o.customer_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_state;

-- Composite index helps when filtering by customer_id AND order_status together

-- ============================================================
-- How to interpret results
-- ============================================================
--
-- 1. Look at "Execution Time" in the EXPLAIN ANALYZE output
-- 2. Compare: WITHOUT index vs WITH index
-- 3. Look for "Seq Scan" (bad on large tables) vs "Index Scan" / "Bitmap Heap Scan" (good)
-- 4. Typical improvements: 2x-10x faster on tables with 100k+ rows
--
-- Indexes created in schema.sql:
--   idx_orders_customer_id
--   idx_orders_order_purchase_timestamp
--   idx_orders_order_status
--   idx_order_items_order_id
--   idx_order_items_product_id
--   idx_order_items_seller_id
--   idx_order_payments_order_id
--   idx_order_reviews_order_id
--   idx_products_category
--   idx_customers_state
--   idx_sellers_state

-- ============================================================
-- End of Index Comparison
-- ============================================================
