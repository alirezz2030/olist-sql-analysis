-- ============================================================
-- Reporting Views: v_order_details (order-item grain) and v_order_summary (order grain)
-- v_order_details : one row per order item, enriched with customer,
--                   product, seller, payment and review attributes.
-- v_order_summary : one row per order, with delivery timing and
--                   aggregated item/payment/review values.
-- Payment and review subqueries are aggregated to order grain first,
-- so neither can duplicate item rows.
-- delivery_days and days_vs_estimate are NUMERIC day counts computed
-- from EXTRACT(EPOCH FROM interval) / 86400.0.
-- ============================================================

CREATE OR REPLACE VIEW v_order_details AS
SELECT
    o.order_id,
    o.customer_id,
    c.customer_unique_id,
    c.customer_city,
    c.customer_state,
    o.order_status,
    DATE_TRUNC('month', o.order_purchase_timestamp)::date AS order_month,
    o.order_purchase_timestamp,
    o.order_delivered_customer_date,
    o.order_estimated_delivery_date,
    CASE
        WHEN o.order_delivered_customer_date IS NULL THEN 'Not Delivered'
        WHEN o.order_delivered_customer_date <= o.order_estimated_delivery_date THEN 'On Time'
        ELSE 'Late'
    END AS delivery_status,
    ROUND((EXTRACT(EPOCH FROM (
        o.order_delivered_customer_date - o.order_purchase_timestamp
    )) / 86400.0)::numeric, 2) AS delivery_days,
    ROUND((EXTRACT(EPOCH FROM (
        o.order_delivered_customer_date - o.order_estimated_delivery_date
    )) / 86400.0)::numeric, 2) AS days_vs_estimate,
    oi.order_item_id,
    oi.product_id,
    COALESCE(pct.product_category_name_english, p.product_category_name, 'unknown') AS product_category,
    p.product_category_name AS product_category_portuguese,
    oi.seller_id,
    s.seller_city,
    s.seller_state,
    oi.price AS item_revenue,
    oi.freight_value,
    ROUND((oi.price + oi.freight_value)::numeric, 2) AS item_gmv,
    pay.primary_payment_type,
    pay.max_installments,
    pay.total_payment_value,
    pay.payment_count,
    rev.avg_review_score,
    rev.review_count,
    CASE
        WHEN rev.avg_review_score IS NULL THEN 'No review'
        WHEN rev.avg_review_score >= 4 THEN 'Positive (4-5)'
        WHEN rev.avg_review_score >= 3 THEN 'Neutral (3)'
        ELSE 'Negative (1-2)'
    END AS review_sentiment
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
JOIN products p ON oi.product_id = p.product_id
LEFT JOIN product_category_name_translation pct
       ON p.product_category_name = pct.product_category_name
LEFT JOIN sellers s ON oi.seller_id = s.seller_id
LEFT JOIN (
    SELECT
        order_id,
        SUM(payment_value) AS total_payment_value,
        COUNT(*) AS payment_count,
        MAX(payment_installments) AS max_installments,
        (ARRAY_AGG(payment_type ORDER BY payment_sequential))[1] AS primary_payment_type
    FROM order_payments
    GROUP BY order_id
) pay ON o.order_id = pay.order_id
LEFT JOIN (
    SELECT
        order_id,
        ROUND(AVG(review_score)::numeric, 2) AS avg_review_score,
        COUNT(*) AS review_count
    FROM order_reviews
    GROUP BY order_id
) rev ON o.order_id = rev.order_id;

-- v_order_summary: one row per order with delivery timing and aggregated item, payment and review metrics
CREATE OR REPLACE VIEW v_order_summary AS
SELECT
    o.order_id,
    o.customer_id,
    c.customer_unique_id,
    c.customer_city,
    c.customer_state,
    o.order_status,
    DATE_TRUNC('month', o.order_purchase_timestamp)::date AS order_month,
    o.order_purchase_timestamp,
    o.order_delivered_carrier_date,
    o.order_delivered_customer_date,
    o.order_estimated_delivery_date,
    CASE
        WHEN o.order_delivered_customer_date IS NULL THEN 'Not Delivered'
        WHEN o.order_delivered_customer_date <= o.order_estimated_delivery_date THEN 'On Time'
        ELSE 'Late'
    END AS delivery_status,
    ROUND((EXTRACT(EPOCH FROM (
        o.order_delivered_customer_date - o.order_purchase_timestamp
    )) / 86400.0)::numeric, 2) AS delivery_days,
    ROUND((EXTRACT(EPOCH FROM (
        o.order_delivered_customer_date - o.order_estimated_delivery_date
    )) / 86400.0)::numeric, 2) AS days_vs_estimate,
    COALESCE(oi.item_count, 0) AS item_count,
    COALESCE(oi.seller_count, 0) AS seller_count,
    COALESCE(oi.product_count, 0) AS product_count,
    COALESCE(oi.item_revenue, 0)::numeric(12, 2) AS item_revenue,
    COALESCE(oi.freight_value, 0)::numeric(12, 2) AS freight_value,
    COALESCE(oi.item_gmv, 0)::numeric(12, 2) AS item_gmv,
    pay.primary_payment_type,
    pay.total_payment_value,
    pay.payment_count,
    rev.avg_review_score,
    rev.review_count
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
LEFT JOIN (
    SELECT
        order_id,
        COUNT(*) AS item_count,
        COUNT(DISTINCT seller_id) AS seller_count,
        COUNT(DISTINCT product_id) AS product_count,
        SUM(price) AS item_revenue,
        SUM(freight_value) AS freight_value,
        SUM(price + freight_value) AS item_gmv
    FROM order_items
    GROUP BY order_id
) oi ON o.order_id = oi.order_id
LEFT JOIN (
    SELECT
        order_id,
        SUM(payment_value) AS total_payment_value,
        COUNT(*) AS payment_count,
        (ARRAY_AGG(payment_type ORDER BY payment_sequential))[1] AS primary_payment_type
    FROM order_payments
    GROUP BY order_id
) pay ON o.order_id = pay.order_id
LEFT JOIN (
    SELECT
        order_id,
        ROUND(AVG(review_score)::numeric, 2) AS avg_review_score,
        COUNT(*) AS review_count
    FROM order_reviews
    GROUP BY order_id
) rev ON o.order_id = rev.order_id;

-- ============================================================
-- View example: monthly item revenue, units, orders and average delivery days (order grain)
-- Both use order grain (v_order_summary) so multi-item orders are not
-- overweighted. The 8 delivered orders without a customer-delivery
-- timestamp are excluded here so delivery percentages reconcile.
-- ============================================================

-- Monthly item revenue, units, orders and average delivery days
SELECT
    TO_CHAR(order_month, 'YYYY-MM') AS month,
    ROUND(SUM(item_revenue), 2) AS monthly_item_revenue,
    SUM(item_count) AS units_sold,
    COUNT(*) AS orders,
    ROUND(AVG(delivery_days), 2) AS avg_delivery_days
FROM v_order_summary
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
GROUP BY order_month
ORDER BY order_month;

-- Delivery performance by customer state (order grain)
SELECT
    customer_state,
    COUNT(*) AS delivered_orders,
    ROUND(COUNT(*) FILTER (WHERE delivery_status = 'On Time') * 100.0 / COUNT(*), 2) AS on_time_pct,
    ROUND(COUNT(*) FILTER (WHERE delivery_status = 'Late') * 100.0 / COUNT(*), 2) AS late_pct,
    ROUND(AVG(delivery_days), 2) AS avg_delivery_days
FROM v_order_summary
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
GROUP BY customer_state
ORDER BY avg_delivery_days DESC, customer_state;

-- ============================================================
-- End of View Definition
-- ============================================================
