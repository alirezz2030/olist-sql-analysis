-- ============================================================
-- Advanced Queries: customer cohort activity (monthly retention, year-aware)
-- Scope: delivered orders only. Cohorts and customer metrics use
-- customer_unique_id. Revenue = SUM(order_items.price), freight
-- excluded. Cohort periods are total month offsets, so they remain
-- correct across year boundaries.
-- ============================================================

-- Q21: Customer Cohort Activity (monthly retention, year-aware month offset)
-- Business Reason: Understand how customer retention changes after acquisition — critical for LTV forecasting.
WITH customer_first_order AS (
    SELECT
        c.customer_unique_id,
        DATE_TRUNC('month', MIN(o.order_purchase_timestamp)) AS cohort_month
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
order_cohort AS (
    SELECT
        c.customer_unique_id,
        DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
        cfo.cohort_month,
        (
            (EXTRACT(YEAR FROM o.order_purchase_timestamp)::int - EXTRACT(YEAR FROM cfo.cohort_month)::int) * 12
            + (EXTRACT(MONTH FROM o.order_purchase_timestamp)::int - EXTRACT(MONTH FROM cfo.cohort_month)::int)
        ) AS cohort_period
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    JOIN customer_first_order cfo ON c.customer_unique_id = cfo.customer_unique_id
    WHERE o.order_status = 'delivered'
)
SELECT
    TO_CHAR(cohort_month, 'YYYY-MM') AS cohort_month,
    cohort_period AS months_since_first_order,
    COUNT(DISTINCT customer_unique_id) AS retained_customers
FROM order_cohort
GROUP BY cohort_month, cohort_period
ORDER BY cohort_month, cohort_period;

-- Q22: 3-Month Moving Average of Monthly Revenue (delivered orders)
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
        AVG(monthly_revenue) OVER (
            ORDER BY order_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        )::numeric,
        2
    ) AS moving_avg_3m_revenue
FROM monthly_revenue
ORDER BY order_month;

-- Q23: Revenue Concentration (Pareto thresholds, customer_unique_id grain)
-- Business Reason: Determine how concentrated revenue is among top customers — informs risk management.
-- For each threshold, reports the number/share of top customers and their share
-- of total delivered merchandise revenue. Top-N uses CEIL(total_customers * pct).
WITH customer_revenue AS (
    SELECT
        c.customer_unique_id,
        SUM(oi.price) AS customer_revenue
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
ranked AS (
    SELECT
        customer_unique_id,
        customer_revenue,
        ROW_NUMBER() OVER (ORDER BY customer_revenue DESC, customer_unique_id) AS revenue_rank,
        SUM(customer_revenue) OVER () AS grand_total,
        COUNT(*) OVER () AS total_customers
    FROM customer_revenue
),
thresholds (threshold_pct, threshold_label) AS (
    VALUES
        (1, 'Top 1%'),
        (5, 'Top 5%'),
        (10, 'Top 10%'),
        (20, 'Top 20%'),
        (50, 'Top 50%'),
        (100, 'All customers')
),
thresholded AS (
    SELECT
        t.threshold_label,
        t.threshold_pct,
        r.customer_revenue,
        r.grand_total,
        r.total_customers,
        r.revenue_rank <= CEIL(r.total_customers * t.threshold_pct / 100.0) AS in_top_group
    FROM ranked r
    CROSS JOIN thresholds t
)
SELECT
    threshold_label,
    threshold_pct,
    COUNT(*) FILTER (WHERE in_top_group) AS customer_count,
    ROUND(
        COUNT(*) FILTER (WHERE in_top_group) * 100.0 / MIN(total_customers), 2
    ) AS customer_share_pct,
    ROUND(
        SUM(customer_revenue) FILTER (WHERE in_top_group) * 100.0 / MIN(grand_total), 2
    ) AS revenue_share_pct
FROM thresholded
GROUP BY threshold_label, threshold_pct
ORDER BY threshold_pct;

-- Q24: Top Products per Customer State (DENSE_RANK <= 5)
-- Business Reason: Identify regional product preferences for localized inventory and marketing.
-- "Region" is customer_state. DENSE_RANK keeps ties, so a state can list more
-- than five rows when products tie on revenue at the cutoff.
WITH regional_product_sales AS (
    SELECT
        c.customer_state,
        p.product_id,
        COALESCE(pct.product_category_name_english, p.product_category_name, 'unknown') AS category,
        ROUND(SUM(oi.price)::numeric, 2) AS product_revenue_in_state,
        DENSE_RANK() OVER (
            PARTITION BY c.customer_state
            ORDER BY SUM(oi.price) DESC
        ) AS state_product_rank
    FROM order_items oi
    JOIN orders o ON oi.order_id = o.order_id
    JOIN customers c ON o.customer_id = c.customer_id
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation pct
           ON p.product_category_name = pct.product_category_name
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_state, p.product_id, p.product_category_name, pct.product_category_name_english
)
SELECT
    customer_state,
    product_id,
    category,
    product_revenue_in_state,
    state_product_rank
FROM regional_product_sales
WHERE state_product_rank <= 5
ORDER BY customer_state, state_product_rank, product_id;

-- Q25: Month-over-Month Active Customer Growth (customer_unique_id grain)
-- Business Reason: Track whether the active customer base is growing or shrinking — key for business health.
WITH monthly_customers AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp)::date AS order_month,
        COUNT(DISTINCT c.customer_unique_id) AS active_customers
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY 1
)
SELECT
    TO_CHAR(order_month, 'YYYY-MM') AS month,
    active_customers,
    ROUND(
        (active_customers - LAG(active_customers) OVER (ORDER BY order_month)) * 100.0
        / NULLIF(LAG(active_customers) OVER (ORDER BY order_month), 0),
        2
    ) AS mom_customer_growth_pct
FROM monthly_customers
ORDER BY order_month;

-- ============================================================
-- End of Advanced Queries
-- ============================================================
