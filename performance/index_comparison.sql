-- ============================================================
-- Index Performance Comparison: customer lookup with and without idx_customers_unique_id
-- Question: does idx_customers_unique_id speed up looking up one
-- repeat customer's delivered orders?
-- Benchmark customer: customer_unique_id = '8d50f5eadf50201ccdcedfb9e2ac8455'
-- (15 delivered orders in the canonical Olist dataset).
--
-- This file drops and recreates idx_customers_unique_id and runs
-- EXPLAIN (ANALYZE, BUFFERS, COSTS OFF) twice in each state. Run it
-- through scripts/run_analysis.py --include-performance or psql.
-- Timings depend on hardware, cache and PostgreSQL version: read the
-- plans and actual times in your own run rather than assuming a speedup.
-- ============================================================

-- Benchmark step 1: drop idx_customers_unique_id for the no-index baseline
DROP INDEX IF EXISTS idx_customers_unique_id;

-- Benchmark step 2: no index, first run (cold cache)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT
    o.order_id,
    o.order_purchase_timestamp,
    ROUND(SUM(oi.price)::numeric, 2) AS order_value
FROM customers c
JOIN orders o ON c.customer_id = o.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
WHERE c.customer_unique_id = '8d50f5eadf50201ccdcedfb9e2ac8455'
  AND o.order_status = 'delivered'
GROUP BY o.order_id, o.order_purchase_timestamp
ORDER BY o.order_purchase_timestamp;

-- Benchmark step 3: no index, second run (warm cache; use this for comparison)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT
    o.order_id,
    o.order_purchase_timestamp,
    ROUND(SUM(oi.price)::numeric, 2) AS order_value
FROM customers c
JOIN orders o ON c.customer_id = o.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
WHERE c.customer_unique_id = '8d50f5eadf50201ccdcedfb9e2ac8455'
  AND o.order_status = 'delivered'
GROUP BY o.order_id, o.order_purchase_timestamp
ORDER BY o.order_purchase_timestamp;

-- Benchmark step 4: recreate idx_customers_unique_id
CREATE INDEX idx_customers_unique_id ON customers(customer_unique_id);

-- Benchmark step 5: with index, first run
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT
    o.order_id,
    o.order_purchase_timestamp,
    ROUND(SUM(oi.price)::numeric, 2) AS order_value
FROM customers c
JOIN orders o ON c.customer_id = o.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
WHERE c.customer_unique_id = '8d50f5eadf50201ccdcedfb9e2ac8455'
  AND o.order_status = 'delivered'
GROUP BY o.order_id, o.order_purchase_timestamp
ORDER BY o.order_purchase_timestamp;

-- Benchmark step 6: with index, second run (warm cache; use this for comparison)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT
    o.order_id,
    o.order_purchase_timestamp,
    ROUND(SUM(oi.price)::numeric, 2) AS order_value
FROM customers c
JOIN orders o ON c.customer_id = o.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
WHERE c.customer_unique_id = '8d50f5eadf50201ccdcedfb9e2ac8455'
  AND o.order_status = 'delivered'
GROUP BY o.order_id, o.order_purchase_timestamp
ORDER BY o.order_purchase_timestamp;

-- ============================================================
-- How to read the results
-- ============================================================
-- 1. Compare step 3 (no index, warm) with step 6 (index, warm).
-- 2. Look for "Seq Scan on customers" in the no-index plan versus
--    "Index Scan using idx_customers_unique_id" in the indexed plan.
-- 3. Compare "Execution Time" (ms) at the bottom of each plan.
-- 4. A lookup by customer_unique_id is selective, so an index can help.
--    Indexes are less likely to be used by full-table aggregates such as
--    monthly revenue or order-status distribution, where PostgreSQL
--    usually prefers a sequential scan.
--
-- Indexes created in schema.sql:
--   idx_customers_unique_id, idx_customers_state, idx_sellers_state,
--   idx_products_category, idx_orders_customer_id,
--   idx_orders_order_purchase_timestamp, idx_orders_order_status,
--   idx_order_items_order_id, idx_order_items_product_id,
--   idx_order_items_seller_id, idx_order_payments_order_id,
--   idx_order_reviews_order_id
-- ============================================================
