-- ============================================================
# SQL Sales Analysis 2 — Reporting View
# Creates a cleaned, denormalized reporting table for fast BI queries
# ============================================================

CREATE OR REPLACE VIEW v_order_details AS
SELECT
    o.order_id,
    o.customer_id,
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
    (o.order_delivered_customer_date - o.order_purchase_timestamp) AS delivery_days,
    (o.order_delivered_customer_date - o.order_estimated_delivery_date) AS days_vs_estimate,
    oi.order_item_id,
    oi.product_id,
    COALESCE(pct.product_category_name_english, p.product_category_name) AS product_category,
    p.product_category_name AS product_category_portuguese,
    oi.seller_id,
    s.seller_city,
    s.seller_state,
    oi.price,
    oi.freight_value,
    (oi.price - oi.freight_value) AS net_item_revenue,
    op.payment_type,
    op.payment_installments,
    op.payment_value AS order_payment_value,
    orv.review_score,
    CASE
        WHEN orv.review_score >= 4 THEN 'Positive (4-5)'
        WHEN orv.review_score = 3 THEN 'Neutral (3)'
        ELSE 'Negative (1-2)'
    END AS review_sentiment
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
JOIN products p ON oi.product_id = p.product_id
LEFT JOIN product_category_name_translation pct ON p.product_category_name = pct.product_category_name
LEFT JOIN sellers s ON oi.seller_id = s.seller_id
LEFT JOIN order_payments op ON o.order_id = op.order_id AND op.payment_sequential = 1
LEFT JOIN order_reviews orv ON o.order_id = orv.order_id;

-- ============================================================
-- Example queries using the view
-- ============================================================

-- Monthly revenue from the view (much faster than joining all tables)
SELECT
    TO_CHAR(order_month, 'YYYY-MM') AS month,
    ROUND(SUM(net_item_revenue)::numeric, 2) AS monthly_net_revenue,
    COUNT(DISTINCT order_id) AS orders,
    ROUND(AVG(delivery_days)::numeric, 2) AS avg_delivery_days
FROM v_order_details
WHERE order_status = 'delivered'
GROUP BY order_month
ORDER BY order_month;

-- Delivery performance by state from the view
SELECT
    customer_state,
    COUNT(*) AS total_orders,
    ROUND(COUNT(*) FILTER (WHERE delivery_status = 'On Time') * 100.0 / COUNT(*), 2) AS on_time_pct,
    ROUND(AVG(delivery_days)::numeric, 2) AS avg_delivery_days
FROM v_order_details
WHERE order_status = 'delivered'
GROUP BY customer_state
ORDER BY avg_delivery_days DESC;

-- ============================================================
-- End of View Definition
-- ============================================================
