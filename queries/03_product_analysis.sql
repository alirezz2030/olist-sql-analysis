-- ============================================================
-- Product Analysis: top 10 products by revenue (delivered orders)
-- Scope: delivered orders only. Revenue = SUM(order_items.price),
-- freight excluded. Olist order_items has one row per unit and no
-- quantity or product-cost column, so units = COUNT(*) and true
-- profit margin cannot be computed from this dataset.
-- ============================================================

-- Q11: Top 10 Best-Selling Products by Revenue
-- Business Reason: Identify star products to promote, bundle, and maintain inventory for.
WITH product_revenue AS (
    SELECT
        p.product_id,
        COALESCE(pct.product_category_name_english, p.product_category_name, 'unknown') AS category,
        ROUND(SUM(oi.price)::numeric, 2) AS total_revenue,
        COUNT(*) AS units_sold
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation pct
           ON p.product_category_name = pct.product_category_name
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY p.product_id, p.product_category_name, pct.product_category_name_english
)
SELECT
    product_id,
    category,
    total_revenue,
    units_sold,
    RANK() OVER (ORDER BY total_revenue DESC) AS revenue_rank
FROM product_revenue
ORDER BY total_revenue DESC, product_id
LIMIT 10;

-- Q12: Bottom 10 Products by Revenue (among products with at least one delivered sale)
-- Business Reason: Identify low-performing products for potential discontinuation or review.
WITH product_revenue AS (
    SELECT
        p.product_id,
        COALESCE(pct.product_category_name_english, p.product_category_name, 'unknown') AS category,
        ROUND(SUM(oi.price)::numeric, 2) AS total_revenue,
        COUNT(*) AS units_sold
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation pct
           ON p.product_category_name = pct.product_category_name
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY p.product_id, p.product_category_name, pct.product_category_name_english
)
SELECT
    product_id,
    category,
    total_revenue,
    units_sold,
    RANK() OVER (ORDER BY total_revenue ASC) AS worst_revenue_rank
FROM product_revenue
ORDER BY total_revenue ASC, product_id
LIMIT 10;

-- Q13: High-Freight-Burden Products (freight as % of merchandise revenue)
-- Business Reason: Freight is charged to the customer, not a seller cost, and
-- Olist has no product cost or discount column, so a true margin cannot be
-- computed. This query instead flags products (revenue >= R$1,000) where
-- freight charged is high relative to item price — a conversion and
-- price-competitiveness concern, NOT evidence of lost profit.
WITH product_freight AS (
    SELECT
        p.product_id,
        COALESCE(pct.product_category_name_english, p.product_category_name, 'unknown') AS category,
        ROUND(SUM(oi.price)::numeric, 2) AS total_revenue,
        ROUND(SUM(oi.freight_value)::numeric, 2) AS total_freight_charged,
        ROUND(
            SUM(oi.freight_value) / NULLIF(SUM(oi.price), 0) * 100, 2
        ) AS freight_to_price_pct,
        COUNT(*) AS units_sold
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation pct
           ON p.product_category_name = pct.product_category_name
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY p.product_id, p.product_category_name, pct.product_category_name_english
    HAVING SUM(oi.price) >= 1000
)
SELECT
    product_id,
    category,
    total_revenue,
    total_freight_charged,
    freight_to_price_pct,
    units_sold
FROM product_freight
ORDER BY freight_to_price_pct DESC, total_revenue DESC, product_id
LIMIT 10;

-- Q14: Top Product per Category (ROW_NUMBER)
-- Business Reason: Identify the best-performing product in each category for category management and featured placement.
WITH category_product_sales AS (
    SELECT
        COALESCE(pct.product_category_name_english, p.product_category_name, 'unknown') AS category,
        p.product_id,
        ROUND(SUM(oi.price)::numeric, 2) AS category_product_revenue,
        ROW_NUMBER() OVER (
            PARTITION BY COALESCE(pct.product_category_name_english, p.product_category_name, 'unknown')
            ORDER BY SUM(oi.price) DESC, p.product_id
        ) AS category_rank
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation pct
           ON p.product_category_name = pct.product_category_name
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY 1, p.product_id
)
SELECT
    category,
    product_id,
    category_product_revenue
FROM category_product_sales
WHERE category_rank = 1
ORDER BY category_product_revenue DESC, category;

-- Q15: Product Category Performance Summary
-- Business Reason: Compare categories on revenue, order volume, average item price and revenue per order for assortment planning.
SELECT
    COALESCE(pct.product_category_name_english, p.product_category_name, 'unknown') AS category,
    COUNT(DISTINCT oi.order_id) AS orders_with_category,
    COUNT(DISTINCT p.product_id) AS unique_products_sold,
    COUNT(*) AS units_sold,
    ROUND(SUM(oi.price)::numeric, 2) AS category_revenue,
    ROUND(AVG(oi.price)::numeric, 2) AS avg_price_per_item,
    ROUND(
        (SUM(oi.price) / NULLIF(COUNT(DISTINCT oi.order_id), 0))::numeric, 2
    ) AS category_revenue_per_order,
    ROUND(SUM(oi.freight_value)::numeric, 2) AS total_freight_charged
FROM order_items oi
JOIN products p ON oi.product_id = p.product_id
LEFT JOIN product_category_name_translation pct
       ON p.product_category_name = pct.product_category_name
JOIN orders o ON oi.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY 1
ORDER BY category_revenue DESC, category;

-- ============================================================
-- End of Product Analysis
-- ============================================================
