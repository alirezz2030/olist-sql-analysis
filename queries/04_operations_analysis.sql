-- ============================================================
-- Operations Analysis: delivery timing vs estimate (delivered orders with both dates)
-- Timestamp differences are converted to day counts with
-- EXTRACT(EPOCH FROM interval) / 86400.0 before aggregation.
-- Positive "days vs estimate" means late; negative means early.
-- ============================================================

-- Q16: Delivery Timing vs Estimate (delivered orders with both dates)
-- Business Reason: Measure delivery reliability against the estimate shown to customers.
WITH delivery_delays AS (
    SELECT
        o.order_id,
        EXTRACT(EPOCH FROM (
            o.order_delivered_customer_date - o.order_estimated_delivery_date
        )) / 86400.0 AS days_vs_estimate
    FROM orders o
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_estimated_delivery_date IS NOT NULL
)
SELECT
    CASE
        WHEN days_vs_estimate <= 0 THEN 'On Time'
        ELSE 'Late'
    END AS delivery_status,
    COUNT(*) AS order_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS order_share_pct,
    ROUND(AVG(days_vs_estimate)::numeric, 2) AS avg_days_vs_estimate,
    ROUND(AVG(GREATEST(days_vs_estimate, 0))::numeric, 2) AS avg_days_late,
    ROUND(AVG(GREATEST(-days_vs_estimate, 0))::numeric, 2) AS avg_days_early,
    ROUND(MAX(days_vs_estimate)::numeric, 2) AS max_days_late
FROM delivery_delays
GROUP BY 1
ORDER BY MIN(days_vs_estimate);

-- Q17: Average Delivery Days by Seller State
-- Business Reason: Identify which seller states have slower delivery performance.
-- Grain: one row per (seller_state, order_id) pair. Multi-seller orders appear
-- once per seller state they touch, and item rows do not inflate counts.
WITH seller_orders AS (
    SELECT DISTINCT
        s.seller_state,
        o.order_id,
        o.order_purchase_timestamp,
        o.order_delivered_customer_date
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    JOIN sellers s ON oi.seller_id = s.seller_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
),
delivery_times AS (
    SELECT
        seller_state,
        order_id,
        EXTRACT(EPOCH FROM (
            order_delivered_customer_date - order_purchase_timestamp
        )) / 86400.0 AS delivery_days
    FROM seller_orders
)
SELECT
    seller_state,
    COUNT(*) AS orders_served,
    ROUND(AVG(delivery_days)::numeric, 2) AS avg_delivery_days,
    ROUND(MIN(delivery_days)::numeric, 2) AS min_delivery_days,
    ROUND(MAX(delivery_days)::numeric, 2) AS max_delivery_days
FROM delivery_times
GROUP BY seller_state
ORDER BY avg_delivery_days DESC, seller_state;

-- Q18: Order Status Distribution (all orders; order grain)
-- Business Reason: Monitor fulfillment health — track cancelled, unavailable, shipped and other non-delivered orders.
WITH order_values AS (
    SELECT
        order_id,
        SUM(price) AS item_value
    FROM order_items
    GROUP BY order_id
)
SELECT
    o.order_status,
    COUNT(*) AS order_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS order_share_pct,
    ROUND(COALESCE(SUM(ov.item_value), 0)::numeric, 2) AS total_item_value
FROM orders o
LEFT JOIN order_values ov ON o.order_id = ov.order_id
GROUP BY o.order_status
ORDER BY order_count DESC, o.order_status;

-- Q19: High-Value Delivered Orders with 1-2 Star Reviews (top 100 by order value)
-- Business Reason: Reviews of 1-2 stars are the clearest dissatisfaction signal.
-- Reviews are averaged to order grain first (some orders have multiple reviews),
-- and items are aggregated so each order appears once.
WITH order_reviews_agg AS (
    SELECT
        order_id,
        AVG(review_score) AS avg_review_score,
        MIN(NULLIF(BTRIM(review_comment_title), '')) AS review_comment_title
    FROM order_reviews
    GROUP BY order_id
),
order_items_agg AS (
    SELECT
        oi.order_id,
        COUNT(*) AS item_count,
        SUM(oi.price) AS order_value,
        (ARRAY_AGG(
            COALESCE(pct.product_category_name_english, p.product_category_name, 'unknown')
            ORDER BY oi.price DESC, oi.order_item_id
        ))[1] AS top_priced_item_category
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation pct
           ON p.product_category_name = pct.product_category_name
    GROUP BY oi.order_id
)
SELECT
    o.order_id,
    c.customer_state,
    oi.item_count,
    oi.top_priced_item_category,
    ROUND(oi.order_value::numeric, 2) AS order_value,
    ROUND(orv.avg_review_score::numeric, 2) AS avg_review_score,
    orv.review_comment_title,
    o.order_purchase_timestamp,
    o.order_delivered_customer_date,
    ROUND((EXTRACT(EPOCH FROM (
        o.order_delivered_customer_date - o.order_purchase_timestamp
    )) / 86400.0)::numeric, 2) AS delivery_days
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
JOIN order_reviews_agg orv ON o.order_id = orv.order_id
JOIN order_items_agg oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
  AND orv.avg_review_score <= 2
ORDER BY oi.order_value DESC, orv.avg_review_score ASC, o.order_id
LIMIT 100;

-- Q20: Orders Delivered More Than 3 Days After the Estimated Date (top 20 most delayed)
-- Business Reason: Flag severely delayed orders for logistics partner review and customer service outreach.
WITH order_items_total AS (
    SELECT
        order_id,
        SUM(price) AS order_value
    FROM order_items
    GROUP BY order_id
)
SELECT
    o.order_id,
    c.customer_id,
    c.customer_city,
    c.customer_state,
    o.order_purchase_timestamp,
    o.order_estimated_delivery_date,
    o.order_delivered_customer_date,
    ROUND((EXTRACT(EPOCH FROM (
        o.order_delivered_customer_date - o.order_estimated_delivery_date
    )) / 86400.0)::numeric, 2) AS days_over_estimate,
    ROUND(COALESCE(oi.order_value, 0)::numeric, 2) AS order_value
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
LEFT JOIN order_items_total oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
  AND o.order_estimated_delivery_date IS NOT NULL
  AND EXTRACT(EPOCH FROM (
        o.order_delivered_customer_date - o.order_estimated_delivery_date
      )) / 86400.0 > 3
ORDER BY days_over_estimate DESC, order_value DESC, o.order_id
LIMIT 20;

-- ============================================================
-- End of Operations Analysis
-- ============================================================
