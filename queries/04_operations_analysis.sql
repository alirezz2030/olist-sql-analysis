-- ============================================================
# SQL Sales Analysis 2 — 04 Operations Analysis
# Business Theme: Operations (Delivery & Returns)
# ============================================================

-- Q16: Delivery Delay Analysis (Actual vs Estimated)
-- Business Reason: Measure delivery reliability against customer expectations — delays hurt satisfaction and repeat purchases.
WITH delivery_delays AS (
    SELECT
        o.order_id,
        o.order_purchase_timestamp,
        o.order_delivered_customer_date,
        o.order_estimated_delivery_date,
        (o.order_delivered_customer_date - o.order_estimated_delivery_date) AS days_late,
        CASE
            WHEN o.order_delivered_customer_date <= o.order_estimated_delivery_date THEN 'On Time'
            WHEN o.order_delivered_customer_date > o.order_estimated_delivery_date THEN 'Late'
            ELSE 'Not Delivered'
        END AS delivery_status
    FROM orders o
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_estimated_delivery_date IS NOT NULL
)
SELECT
    delivery_status,
    COUNT(*) AS order_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS order_share_pct,
    ROUND(AVG(days_late)::numeric, 2) AS avg_days_late,
    MAX(days_late) AS max_days_late
FROM delivery_delays
GROUP BY delivery_status
ORDER BY 
    CASE delivery_status WHEN 'On Time' THEN 1 WHEN 'Late' THEN 2 ELSE 3 END;

-- Q17: Average Delivery Days by Seller State
-- Business Reason: Identify which regions have slower delivery performance for logistics optimization.
WITH delivery_times AS (
    SELECT
        s.seller_state,
        o.order_id,
        (o.order_delivered_customer_date - o.order_purchase_timestamp) AS delivery_days
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    JOIN sellers s ON oi.seller_id = s.seller_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT
    seller_state,
    COUNT(*) AS total_deliveries,
    ROUND(AVG(delivery_days)::numeric, 2) AS avg_delivery_days,
    ROUND(MIN(delivery_days)::numeric, 2) AS min_delivery_days,
    ROUND(MAX(delivery_days)::numeric, 2) AS max_delivery_days
FROM delivery_times
GROUP BY seller_state
ORDER BY avg_delivery_days DESC;

-- Q18: Order Status Distribution
-- Business Reason: Monitor order fulfillment health — track cancelled, returned, and pending orders for operations improvement.
SELECT
    o.order_status,
    COUNT(*) AS order_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS order_share_pct,
    ROUND(SUM(oi.price)::numeric, 2) AS total_order_value
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
GROUP BY o.order_status
ORDER BY order_count DESC;

-- Q19: Low Review Score Analysis (Potential Returns/Complaints)
-- Business Reason: Reviews below 3 stars indicate customer dissatisfaction — potential proxy for returns and quality issues.
SELECT
    o.order_id,
    c.customer_id,
    oi.product_id,
    p.product_category_name,
    orv.review_score,
    orv.review_comment_title,
    o.order_purchase_timestamp,
    o.order_delivered_customer_date,
    (o.order_delivered_customer_date - o.order_purchase_timestamp) AS delivery_days
FROM orders o
JOIN order_reviews orv ON o.order_id = orv.order_id
JOIN order_items oi ON o.order_id = oi.order_id
JOIN products p ON oi.product_id = p.product_id
JOIN customers c ON o.customer_id = c.customer_id
WHERE orv.review_score <= 3
  AND o.order_status = 'delivered'
ORDER BY orv.review_score ASC, o.order_purchase_timestamp DESC;

-- Q20: Orders with Delivery Exceeding Estimated Date by More Than 3 Days
-- Business Reason: Flag severely delayed orders for logistics partner review and customer service outreach.
SELECT
    o.order_id,
    c.customer_id,
    c.customer_city,
    c.customer_state,
    o.order_purchase_timestamp,
    o.order_estimated_delivery_date,
    o.order_delivered_customer_date,
    (o.order_delivered_customer_date - o.order_estimated_delivery_date) AS days_over_estimate,
    ROUND(SUM(oi.price)::numeric, 2) AS order_value
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
  AND o.order_estimated_delivery_date IS NOT NULL
  AND (o.order_delivered_customer_date - o.order_estimated_delivery_date) > 3
GROUP BY o.order_id, c.customer_id, c.customer_city, c.customer_state,
         o.order_purchase_timestamp, o.order_estimated_delivery_date,
         o.order_delivered_customer_date
ORDER BY days_over_estimate DESC
LIMIT 20;

-- ============================================================
-- End of Operations Analysis
-- ============================================================
