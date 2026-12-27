-- ============================================================
-- Revenue Analysis: monthly revenue trend (delivered orders, merchandise value)
-- Scope: delivered orders only. "Revenue" in Q1-Q3 and Q5 is
-- merchandise value (SUM(order_items.price)) and excludes freight.
-- Q4 reports payment value, which includes freight and is at
-- payment-row grain.
-- ============================================================

-- Q1: Monthly Revenue Trend (delivered orders, merchandise value)
-- Business Reason: Track how revenue changes month-over-month to identify seasonal patterns and growth.
-- MoM growth is shown only when both the current and previous month have at
-- least 30 delivered orders; thin months are left NULL (blank in the CSV) so
-- a one-order launch month cannot produce a misleading four/five-digit spike.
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
    CASE
        WHEN total_orders >= 30
         AND LAG(total_orders) OVER (ORDER BY order_month) >= 30
        THEN ROUND(
            (monthly_revenue - LAG(monthly_revenue) OVER (ORDER BY order_month))
            / NULLIF(LAG(monthly_revenue) OVER (ORDER BY order_month), 0) * 100,
            2
        )
    END AS mom_growth_pct
FROM monthly_revenue
ORDER BY order_month;

-- Q2: Running Total Revenue (Cumulative, delivered orders)
-- Business Reason: Monitor cumulative revenue performance throughout the dataset period.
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
        SUM(monthly_revenue) OVER (
            ORDER BY order_month ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        )::numeric,
        2
    ) AS running_total_revenue
FROM monthly_revenue
ORDER BY order_month;

-- Q3: Revenue by Product Category (English name where available)
-- Business Reason: Understand which product categories drive the most revenue to prioritize inventory and marketing.
WITH category_revenue AS (
    SELECT
        COALESCE(pct.product_category_name_english, p.product_category_name, 'unknown') AS category,
        ROUND(SUM(oi.price)::numeric, 2) AS category_revenue,
        COUNT(DISTINCT oi.order_id) AS orders_with_category,
        ROUND(AVG(oi.price)::numeric, 2) AS avg_item_price
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation pct
           ON p.product_category_name = pct.product_category_name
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
ORDER BY category_revenue DESC, category;

-- Q4: Payment Value by Payment Type (delivered orders; payment-row grain)
-- Business Reason: Understand customer payment preferences to optimize checkout experience and payment provider contracts.
WITH delivered_payments AS (
    SELECT
        op.payment_type,
        op.order_id,
        op.payment_value
    FROM order_payments op
    JOIN orders o ON op.order_id = o.order_id
    WHERE o.order_status = 'delivered'
)
SELECT
    payment_type,
    COUNT(DISTINCT order_id) AS orders_count,
    ROUND(SUM(payment_value)::numeric, 2) AS total_payment_value,
    ROUND(AVG(payment_value)::numeric, 2) AS avg_payment_value,
    ROUND(
        SUM(payment_value) * 100.0 / SUM(SUM(payment_value)) OVER (),
        2
    ) AS payment_share_pct
FROM delivered_payments
GROUP BY payment_type
ORDER BY total_payment_value DESC, payment_type;

-- Q5: Revenue by Seller State (merchandise value; orders can span seller states)
-- Business Reason: Identify which seller states generate the most marketplace revenue for logistics and seller-network decisions.
SELECT
    s.seller_state,
    COUNT(DISTINCT o.order_id) AS total_orders,
    ROUND(SUM(oi.price)::numeric, 2) AS total_revenue,
    ROUND(SUM(oi.freight_value)::numeric, 2) AS total_freight,
    ROUND(
        (SUM(oi.price) / NULLIF(COUNT(DISTINCT o.order_id), 0))::numeric, 2
    ) AS avg_order_value
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
JOIN sellers s ON oi.seller_id = s.seller_id
WHERE o.order_status = 'delivered'
GROUP BY s.seller_state
ORDER BY total_revenue DESC, s.seller_state;

-- ============================================================
-- End of Revenue Analysis
-- ============================================================
