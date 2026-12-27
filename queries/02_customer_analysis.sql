-- ============================================================
-- Customer Analysis: top 10 customers by revenue (customer_unique_id grain)
-- Scope: delivered orders only. Customer identity is
-- customer_unique_id: in Olist, customer_id is an order-level key
-- and almost every customer_id maps to one order.
-- ============================================================

-- Q6: Top 10 Customers by Revenue (customer_unique_id grain)
-- Business Reason: Identify high-value customers for VIP treatment, loyalty programs, and targeted marketing.
WITH customer_revenue AS (
    SELECT
        c.customer_unique_id,
        MIN(c.customer_city) AS customer_city,
        MIN(c.customer_state) AS customer_state,
        COUNT(DISTINCT o.order_id) AS total_orders,
        ROUND(SUM(oi.price)::numeric, 2) AS total_revenue,
        ROUND(
            (SUM(oi.price) / NULLIF(COUNT(DISTINCT o.order_id), 0))::numeric, 2
        ) AS avg_order_value,
        MAX(o.order_purchase_timestamp) AS last_order_date
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT
    customer_unique_id,
    customer_city,
    customer_state,
    total_orders,
    total_revenue,
    avg_order_value,
    last_order_date,
    RANK() OVER (ORDER BY total_revenue DESC) AS revenue_rank
FROM customer_revenue
ORDER BY total_revenue DESC, customer_unique_id
LIMIT 10;

-- Q7: Purchase Frequency Distribution (repeat-purchase buckets)
-- Business Reason: Measure customer loyalty and retention — critical for understanding lifetime value and acquisition strategy.
WITH customer_order_counts AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id) AS order_count
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT
    CASE
        WHEN order_count = 1 THEN 'Single Purchase'
        WHEN order_count BETWEEN 2 AND 3 THEN '2-3 Purchases'
        WHEN order_count BETWEEN 4 AND 5 THEN '4-5 Purchases'
        ELSE '6+ Purchases'
    END AS purchase_frequency_bucket,
    COUNT(*) AS customer_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS customer_share_pct
FROM customer_order_counts
GROUP BY 1
ORDER BY MIN(order_count);

-- Q8: Repeat Purchase Rate (single metric, unique customers)
-- Business Reason: Calculate the overall percentage of customers who made more than one delivered purchase — key retention KPI.
WITH customer_order_counts AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id) AS order_count
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT
    ROUND(
        COUNT(*) FILTER (WHERE order_count > 1) * 100.0 / COUNT(*), 2
    ) AS repeat_purchase_rate_pct,
    COUNT(*) AS total_customers,
    COUNT(*) FILTER (WHERE order_count > 1) AS repeat_customers
FROM customer_order_counts;

-- Q9: Repeat Customers Inactive for 90+ Days (at-risk, top 100 by historical value)
-- Business Reason: Identify previously repeat buyers for win-back campaigns.
-- Definition: 2+ delivered orders and no delivered order for more than 90 days
-- before the latest delivered order purchase timestamp in the dataset.
WITH snapshot AS (
    SELECT MAX(order_purchase_timestamp) AS snapshot_ts
    FROM orders
    WHERE order_status = 'delivered'
),
customer_orders AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id) AS delivered_orders,
        MAX(o.order_purchase_timestamp) AS last_order_date,
        ROUND(SUM(oi.price)::numeric, 2) AS historical_lifetime_value
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
at_risk AS (
    SELECT
        co.customer_unique_id,
        co.delivered_orders,
        co.last_order_date,
        co.historical_lifetime_value,
        FLOOR(
            EXTRACT(EPOCH FROM (s.snapshot_ts - co.last_order_date)) / 86400.0
        )::int AS days_since_last_order
    FROM customer_orders co
    CROSS JOIN snapshot s
)
SELECT
    customer_unique_id,
    delivered_orders,
    last_order_date,
    days_since_last_order,
    historical_lifetime_value
FROM at_risk
WHERE delivered_orders > 1
  AND days_since_last_order > 90
ORDER BY historical_lifetime_value DESC, customer_unique_id
LIMIT 100;

-- Q10: Monthly New vs Returning Customers (customer_unique_id grain)
-- Business Reason: Track customer acquisition vs retention balance to evaluate marketing effectiveness.
WITH customer_first_order AS (
    SELECT
        c.customer_unique_id,
        DATE_TRUNC('month', MIN(o.order_purchase_timestamp)) AS first_order_month
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
monthly_customer_types AS (
    SELECT
        c.customer_unique_id,
        DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
        CASE
            WHEN DATE_TRUNC('month', o.order_purchase_timestamp) = cfo.first_order_month THEN 'New'
            ELSE 'Returning'
        END AS customer_type
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    JOIN customer_first_order cfo ON c.customer_unique_id = cfo.customer_unique_id
    WHERE o.order_status = 'delivered'
)
SELECT
    TO_CHAR(order_month, 'YYYY-MM') AS month,
    customer_type,
    COUNT(DISTINCT customer_unique_id) AS customer_count
FROM monthly_customer_types
GROUP BY order_month, customer_type
ORDER BY order_month, customer_type;

-- ============================================================
-- End of Customer Analysis
-- ============================================================
