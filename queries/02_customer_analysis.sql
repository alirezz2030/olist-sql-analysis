-- ============================================================
# SQL Sales Analysis 2 — 02 Customer Analysis
# Business Theme: Customers
# ============================================================

-- Q6: Top 10 Customers by Revenue
-- Business Reason: Identify high-value customers for VIP treatment, loyalty programs, and targeted marketing.
WITH customer_revenue AS (
    SELECT
        c.customer_id,
        c.customer_city,
        c.customer_state,
        COUNT(DISTINCT o.order_id) AS total_orders,
        ROUND(SUM(oi.price)::numeric, 2) AS total_revenue,
        ROUND(AVG(oi.price)::numeric, 2) AS avg_order_value,
        MAX(o.order_purchase_timestamp) AS last_order_date
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_id, c.customer_city, c.customer_state
)
SELECT
    customer_id,
    customer_city,
    customer_state,
    total_orders,
    total_revenue,
    avg_order_value,
    last_order_date,
    RANK() OVER (ORDER BY total_revenue DESC) AS revenue_rank
FROM customer_revenue
ORDER BY total_revenue DESC
LIMIT 10;

-- Q7: Repeat Purchase Rate
-- Business Reason: Measure customer loyalty and retention — critical for understanding lifetime value and acquisition strategy.
WITH customer_order_counts AS (
    SELECT
        c.customer_id,
        COUNT(DISTINCT o.order_id) AS order_count
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_id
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
ORDER BY 
    CASE 
        WHEN purchase_frequency_bucket = 'Single Purchase' THEN 1
        WHEN purchase_frequency_bucket = '2-3 Purchases' THEN 2
        WHEN purchase_frequency_bucket = '4-5 Purchases' THEN 3
        ELSE 4
    END;

-- Q8: Repeat Purchase Rate (Single Metric)
-- Business Reason: Calculate the overall percentage of customers who made more than one purchase — key retention KPI.
WITH customer_order_counts AS (
    SELECT
        c.customer_id,
        COUNT(DISTINCT o.order_id) AS order_count
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_id
)
SELECT
    ROUND(
        COUNT(*) FILTER (WHERE order_count > 1) * 100.0 / COUNT(*), 2
    ) AS repeat_purchase_rate_pct,
    COUNT(*) AS total_customers,
    COUNT(*) FILTER (WHERE order_count > 1) AS repeat_customers
FROM customer_order_counts;

-- Q9: Customers with No Purchase in 90 Days (At-Risk)
-- Business Reason: Identify inactive customers for win-back campaigns and churn prevention initiatives.
WITH customer_last_order AS (
    SELECT
        c.customer_id,
        c.customer_city,
        c.customer_state,
        MAX(o.order_purchase_timestamp) AS last_order_date,
        (SELECT MAX(order_purchase_timestamp) FROM orders) AS max_order_date
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_id, c.customer_city, c.customer_state
)
SELECT
    customer_id,
    customer_city,
    customer_state,
    last_order_date,
    (max_order_date - last_order_date) AS days_since_last_order,
    ROUND(
        (SELECT SUM(oi.price) FROM orders o2
         JOIN order_items oi ON o2.order_id = oi.order_id
         WHERE o2.customer_id = clo.customer_id AND o2.order_status = 'delivered')::numeric, 2
    ) AS historical_lifetime_value
FROM customer_last_order clo
WHERE (max_order_date - last_order_date) > 90
ORDER BY days_since_last_order DESC;

-- Q10: Monthly New vs Returning Customers
-- Business Reason: Track customer acquisition vs retention balance to evaluate marketing effectiveness.
WITH customer_first_order AS (
    SELECT
        c.customer_id,
        DATE_TRUNC('month', MIN(o.order_purchase_timestamp)) AS first_order_month
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_id
),
monthly_customer_types AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
        cfo.customer_id,
        CASE
            WHEN DATE_TRUNC('month', o.order_purchase_timestamp) = cfo.first_order_month THEN 'New'
            ELSE 'Returning'
        END AS customer_type
    FROM orders o
    JOIN customer_first_order cfo ON o.customer_id = cfo.customer_id
    WHERE o.order_status = 'delivered'
)
SELECT
    TO_CHAR(order_month, 'YYYY-MM') AS month,
    customer_type,
    COUNT(DISTINCT customer_id) AS customer_count
FROM monthly_customer_types
GROUP BY order_month, customer_type
ORDER BY order_month, customer_type;

-- ============================================================
-- End of Customer Analysis
-- ============================================================
