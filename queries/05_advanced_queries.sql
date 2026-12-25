-- ============================================================
# SQL Sales Analysis 2 — 05 Advanced Queries (CTEs & Window Functions)
# Business Theme: Advanced Analytics
# ============================================================

-- Q21: Customer Cohort Analysis (Monthly Retention)
-- Business Reason: Understand how customer retention changes over time — critical for LTV forecasting.
WITH customer_first_order AS (
    SELECT
        c.customer_id,
        DATE_TRUNC('month', MIN(o.order_purchase_timestamp)) AS cohort_month
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_id
),
order_cohort AS (
    SELECT
        o.customer_id,
        DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
        cfo.cohort_month,
        EXTRACT(MONTH FROM AGE(DATE_TRUNC('month', o.order_purchase_timestamp), cfo.cohort_month)) AS cohort_period
    FROM orders o
    JOIN customer_first_order cfo ON o.customer_id = cfo.customer_id
    WHERE o.order_status = 'delivered'
)
SELECT
    TO_CHAR(cohort_month, 'YYYY-MM') AS cohort_month,
    cohort_period AS months_since_first_order,
    COUNT(DISTINCT customer_id) AS retained_customers
FROM order_cohort
GROUP BY cohort_month, cohort_period
ORDER BY cohort_month, cohort_period;

-- Q22: 3-Month Moving Average of Monthly Revenue
-- Business Reason: Smooth out seasonal noise to see the underlying revenue trend for forecasting.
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
        AVG(monthly_revenue) OVER (ORDER BY order_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)::numeric, 2
    ) AS moving_avg_3m_revenue
FROM monthly_revenue
ORDER BY order_month;

-- Q23: Revenue Concentration (Pareto / 80-20 Analysis)
-- Business Reason: Determine how concentrated revenue is among top customers — informs risk management.
WITH customer_revenue AS (
    SELECT
        c.customer_id,
        ROUND(SUM(oi.price)::numeric, 2) AS customer_revenue
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_id
),
ranked_customers AS (
    SELECT
        customer_id,
        customer_revenue,
        SUM(customer_revenue) OVER (ORDER BY customer_revenue DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_total,
        SUM(customer_revenue) OVER () AS grand_total
    FROM customer_revenue
)
SELECT
    ROUND(running_total / grand_total * 100, 2) AS cumulative_revenue_pct,
    COUNT(*) AS customers_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS customer_share_pct
FROM ranked_customers
GROUP BY running_total / grand_total * 100
HAVING running_total / grand_total * 100 IN (20, 40, 60, 80, 100)
   OR running_total / grand_total * 100 < 20
ORDER BY running_total / grand_total * 100;

-- Q24: Top 5 Products per Region (DENSE_RANK)
-- Business Reason: Identify regional product preferences for localized inventory and marketing.
WITH regional_product_sales AS (
    SELECT
        c.customer_state,
        p.product_id,
        COALESCE(pct.product_category_name_english, p.product_category_name) AS category,
        ROUND(SUM(oi.price)::numeric, 2) AS product_revenue_in_state,
        DENSE_RANK() OVER (
            PARTITION BY c.customer_state
            ORDER BY SUM(oi.price) DESC
        ) AS state_product_rank
    FROM order_items oi
    JOIN orders o ON oi.order_id = o.order_id
    JOIN customers c ON o.customer_id = c.customer_id
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation pct ON p.product_category_name = pct.product_category_name
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_state, p.product_id, p.product_category_name, pct.product_category_name_english
)
SELECT
    customer_state,
    product_id,
    category,
    product_revenue_in_state
FROM regional_product_sales
WHERE state_product_rank <= 5
ORDER BY customer_state, state_product_rank;

-- Q25: Month-over-Month Customer Growth
-- Business Reason: Track whether the customer base is growing or shrinking — key for business health.
WITH monthly_customers AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
        COUNT(DISTINCT o.customer_id) AS active_customers
    FROM orders o
    WHERE o.order_status = 'delivered'
    GROUP BY 1
)
SELECT
    TO_CHAR(order_month, 'YYYY-MM') AS month,
    active_customers,
    ROUND(
        (active_customers - LAG(active_customers) OVER (ORDER BY order_month))
        / NULLIF(LAG(active_customers) OVER (ORDER BY order_month), 0) * 100, 2
    ) AS mom_customer_growth_pct
FROM monthly_customers
ORDER BY order_month;

-- ============================================================
-- End of Advanced Queries
-- ============================================================
