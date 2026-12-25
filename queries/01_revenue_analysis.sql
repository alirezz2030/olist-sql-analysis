-- ============================================================
# SQL Sales Analysis 2 — 01 Revenue Analysis
# Business Theme: Revenue
# ============================================================

-- Q1: Monthly Revenue Trend
-- Business Reason: Track how revenue changes month-over-month to identify seasonal patterns and growth.
WITH monthly_revenue AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
        ROUND(SUM(oi.price)::numeric, 2) AS monthly_revenue,
        COUNT(DISTINCT o.order_id) AS total_orders
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY 1
)
SELECT
    TO_CHAR(order_month, 'YYYY-MM') AS month,
    monthly_revenue,
    total_orders,
    ROUND(
        (monthly_revenue - LAG(monthly_revenue) OVER (ORDER BY order_month))
        / NULLIF(LAG(monthly_revenue) OVER (ORDER BY order_month), 0) * 100, 2
    ) AS mom_growth_pct
FROM monthly_revenue
ORDER BY order_month;

-- Q2: Running Total Revenue (Cumulative)
-- Business Reason: Monitor cumulative revenue performance against yearly targets throughout the year.
WITH monthly_revenue AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
        ROUND(SUM(oi.price)::numeric, 2) AS monthly_revenue
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY 1
)
SELECT
    TO_CHAR(order_month, 'YYYY-MM') AS month,
    monthly_revenue,
    ROUND(
        SUM(monthly_revenue) OVER (ORDER BY order_month ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)::numeric, 2
    ) AS running_total_revenue
FROM monthly_revenue
ORDER BY order_month;

-- Q3: Revenue by Product Category (English)
-- Business Reason: Understand which product categories drive the most revenue to prioritize inventory and marketing.
WITH category_revenue AS (
    SELECT
        COALESCE(pct.product_category_name_english, p.product_category_name) AS category,
        ROUND(SUM(oi.price)::numeric, 2) AS category_revenue,
        COUNT(DISTINCT oi.order_id) AS orders_with_category,
        ROUND(AVG(oi.price)::numeric, 2) AS avg_item_price
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation pct ON p.product_category_name = pct.product_category_name
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY 1
)
SELECT
    category,
    category_revenue,
    orders_with_category,
    avg_item_price,
    ROUND(category_revenue / SUM(category_revenue) OVER () * 100, 2) AS revenue_share_pct
FROM category_revenue
ORDER BY category_revenue DESC;

-- Q4: Revenue by Payment Type
-- Business Reason: Understand customer payment preferences to optimize checkout experience and payment provider contracts.
SELECT
    op.payment_type,
    COUNT(DISTINCT op.order_id) AS orders_count,
    ROUND(SUM(op.payment_value)::numeric, 2) AS total_payment_value,
    ROUND(AVG(op.payment_value)::numeric, 2) AS avg_payment_value,
    ROUND(SUM(op.payment_value) / SUM(op.payment_value) OVER () * 100, 2) AS payment_share_pct
FROM order_payments op
JOIN orders o ON op.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY op.payment_type
ORDER BY total_payment_value DESC;

-- Q5: Revenue by Seller State
-- Business Reason: Identify which geographic regions (seller states) generate the most revenue for marketplace expansion decisions.
SELECT
    s.seller_state,
    COUNT(DISTINCT o.order_id) AS total_orders,
    ROUND(SUM(oi.price)::numeric, 2) AS total_revenue,
    ROUND(SUM(oi.freight_value)::numeric, 2) AS total_freight,
    ROUND(AVG(oi.price)::numeric, 2) AS avg_order_value
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
JOIN sellers s ON oi.seller_id = s.seller_id
WHERE o.order_status = 'delivered'
GROUP BY s.seller_state
ORDER BY total_revenue DESC;

-- ============================================================
-- End of Revenue Analysis
-- ============================================================
