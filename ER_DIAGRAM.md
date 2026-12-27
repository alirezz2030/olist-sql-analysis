# Entity Relationship Diagram — Olist E-Commerce

## ER diagram

```mermaid
erDiagram
    customers ||--o{ orders : "places (customer_id)"
    orders ||--o{ order_items : "contains (order_id)"
    orders ||--o{ order_payments : "paid by (order_id)"
    orders ||--o{ order_reviews : "reviewed by (order_id)"
    products ||--o{ order_items : "sold as (product_id)"
    sellers ||--o{ order_items : "supplies (seller_id)"
    product_category_name_translation ||--o{ products : "translates (product_category_name)"

    customers {
        string customer_id PK
        string customer_unique_id
        int customer_zip_code_prefix
        string customer_city
        string customer_state
    }
    orders {
        string order_id PK
        string customer_id FK
        string order_status
        timestamp order_purchase_timestamp
        timestamp order_delivered_customer_date
        timestamp order_estimated_delivery_date
    }
    order_items {
        string order_id PK, FK
        int order_item_id PK
        string product_id FK
        string seller_id FK
        numeric price
        numeric freight_value
    }
    order_payments {
        string order_id PK, FK
        int payment_sequential PK
        string payment_type
        int payment_installments
        numeric payment_value
    }
    order_reviews {
        string review_id PK
        string order_id PK, FK
        int review_score
    }
    products {
        string product_id PK
        string product_category_name FK
    }
    sellers {
        string seller_id PK
        string seller_state
    }
    product_category_name_translation {
        string product_category_name PK
        string product_category_name_english
    }
```

This project loads the eight tables shown above (550,759 rows). The Kaggle dataset also contains `olist_geolocation_dataset.csv` (1,000,163 rows), which is intentionally **not downloaded or loaded** because no analytical query uses it; skipping it keeps setup and load time low. Geographic breakdowns use `customer_state` and `seller_state`.

## Relationships

| From table | To table | Cardinality | Join key | Notes |
|---|---|---|---|---|
| `customers` | `orders` | 1:N | `customer_id` | `customer_id` is order-level; repeat buyers share `customer_unique_id` |
| `orders` | `order_items` | 1:N | `order_id` | one row per item; no quantity column |
| `orders` | `order_payments` | 1:N | `order_id` | composite PK `(order_id, payment_sequential)` |
| `orders` | `order_reviews` | 1:N | `order_id` | composite PK `(review_id, order_id)`; some orders have multiple reviews |
| `products` | `order_items` | 1:N | `product_id` | 610 products have a NULL category; 2 categories have no English translation |
| `sellers` | `order_items` | 1:N | `seller_id` | one item row per seller per order item |
| `product_category_name_translation` | `products` | 1:N | `product_category_name` | LEFT JOIN; fall back to the Portuguese name or `unknown` |

## Reporting views

| View | Grain | Purpose |
|---|---|---|
| `v_order_details` | one row per order item | item revenue and freight, category/seller attributes, delivery status and days, payment and review values aggregated to order grain first |
| `v_order_summary` | one row per order | order item count, revenue, freight, GMV, payment total, average review score, delivery status and days |

## Metric definitions and caveats

- **Revenue** in queries Q1–Q3, Q5–Q8, Q10–Q12, Q14–Q15, Q21–Q25 is delivered merchandise value: `SUM(order_items.price)` on `order_status = 'delivered'`, excluding freight.
- **Payment value** (Q4, views) includes freight and is reported from `order_payments`; an order can have multiple payment rows.
- **Delivery days** = `(order_delivered_customer_date - order_purchase_timestamp)` in 24-hour days.
- **Days vs estimate** = `(order_delivered_customer_date - order_estimated_delivery_date)` in days; positive = late, negative = early.
- **Customer** means `customer_unique_id`, not the per-order `customer_id`.
- **Repeat customer** = more than one delivered order.
- **Units sold** = `COUNT(*)` of item rows, because Olist has no quantity column.
- **Profit / margin:** not computed. Olist provides neither product cost nor discount, and `price - freight` would be wrong because freight is charged to the buyer.
