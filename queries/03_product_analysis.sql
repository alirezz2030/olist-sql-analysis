-- ============================================================
# SQL Sales Analysis 2 — 03 Product Analysis
# Business Theme: Products
# ============================================================

-- Q11: Top 10 Best-Selling Products by Revenue
-- Business Reason: Identify star products to promote, bundle, and maintain inventory for.
WITH product_revenue AS (
    SELECT
        p.product_id,
        COALESCE(pct.product_category_name_english, p.product_category_name) AS category,
        SUM(oi.price) AS total_revenue,
        SUM(oi.quantity * 1) AS total_quantity_sold  -- quantity is always 1 in Olist
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation pct ON p.product_category_name = pct.product_category_name
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY p.product_id, p.product_category_name, pct.product_category_name_english
)
SELECT
    product_id,
    category,
    total_revenue,
    total_quantity_sold,
    RANK() OVER (ORDER BY total_revenue DESC) AS revenue_rank
FROM product_revenue
ORDER BY total_revenue DESC
LIMIT 10;

-- Q12: Bottom 10 Worst-Selling Products by Revenue
-- Business Reason: Identify low-performing products for potential discontinuation or discounting.
WITH product_revenue AS (
    SELECT
        p.product_id,
        COALESCE(pct.product_category_name_english, p.product_category_name) AS category,
        SUM(oi.price) AS total_revenue
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation pct ON p.product_category_name = pct.product_category_name
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY p.product_id, p.product_category_name, pct.product_category_name_english
)
SELECT
    product_id,
    category,
    total_revenue,
    RANK() OVER (ORDER BY total_revenue ASC) AS worst_sales_rank
FROM product_revenue
ORDER BY total_revenue ASC
LIMIT 10;

-- Q13: Products with Low Profit Margin (High Discount Impact)
-- Business Reason: Find products where heavy discounting erodes profitability — candidates for price optimization.
WITH product_margin AS (
    SELECT
        p.product_id,
        COALESCE(pct.product_category_name_english, p.product_category_name) AS category,
        ROUND(SUM(oi.price)::numeric, 2) AS total_revenue,
        ROUND(AVG(oi.freight_value)::numeric, 2) AS avg_freight,
        ROUND(SUM(oi.price - oi.freight_value)::numeric, 2) AS estimated_gross_profit,
        ROUND((SUM(oi.price - oi.freight_value) / NULLIF(SUM(oi.price), 0)) * 100, 2) AS estimated_margin_pct
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation pct ON p.product_category_name = pct.product_category_name
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY p.product_id, p.product_category_name, pct.product_category_name_english
    HAVING SUM(oi.price) > 100
)
SELECT
    product_id,
    category,
    total_revenue,
    estimated_gross_profit,
    estimated_margin_pct
FROM product_margin
ORDER BY estimated_margin_pct ASC
LIMIT 10;

-- Q14: Top Product per Category (ROW_NUMBER)
-- Business Reason: Identify the best-performing product in each category for category management and featured placement.
WITH category_product_sales AS (
    SELECT
        COALESCE(pct.product_category_name_english, p.product_category_name) AS category,
        p.product_id,
        ROUND(SUM(oi.price)::numeric, 2) AS category_product_revenue,
        ROW_NUMBER() OVER (
            PARTITION BY COALESCE(pct.product_category_name_english, p.product_category_name)
            ORDER BY SUM(oi.price) DESC
        ) AS category_rank
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation pct ON p.product_category_name = pct.product_category_name
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY p.product_id, p.product_category_name, pct.product_category_name_english
)
SELECT
    category,
    product_id,
    category_product_revenue
FROM category_product_sales
WHERE category_rank = 1
ORDER BY category_product_revenue DESC;

-- Q15: Product Category Performance Summary
-- Business Reason: Compare categories on revenue, order volume, and average order value for assortment planning.
SELECT
    COALESCE(pct.product_category_name_english, p.product_category_name) AS category,
    COUNT(DISTINCT oi.order_id) AS orders_with_category,
    COUNT(DISTINCT p.product_id) AS unique_products_sold,
    ROUND(SUM(oi.price)::numeric, 2) AS category_revenue,
    ROUND(AVG(oi.price)::numeric, 2) AS avg_price_per_item,
    ROUND(SUM(oi.freight_value)::numeric, 2) AS total_freight_charged
FROM order_items oi
JOIN products p ON oi.product_id = p.product_id
LEFT JOIN product_category_name_translation pct ON p.product_category_name = pct.product_category_name
JOIN orders o ON oi.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY p.product_category_name, pct.product_category_name_english
ORDER BY category_revenue DESC;

-- ============================================================
-- End of Product Analysis
-- ============================================================
