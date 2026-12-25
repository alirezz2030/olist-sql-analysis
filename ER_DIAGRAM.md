# Entity Relationship Diagram — Olist E-commerce

## Tables and Relationships

```text
                           ┌─────────────────────┐
                           │   customers         │
                           ├─────────────────────┤
                           │ customer_id   PK    │
                           │ customer_unique_id  │
                           │ customer_city       │
                           │ customer_state      │
                           └──────────┬──────────┘
                                      │ 1:N
                          ┌───────────▼───────────┐
                          │     orders            │
                          ├─────────────────────┤
                          │ order_id      PK    │
                          │ customer_id   FK    │
                          │ order_status        │
                          │ order_purchase_timestamp │
                          │ order_delivered_customer_date │
                          └──────────┬──────────┘
                                     │ 1:N
                ┌────────────────────┼────────────────────┐
                │                    │                    │
   ┌────────────▼────────┐ ┌────────▼────────┐ ┌──────────▼──────────┐
   │   order_items       │ │ order_payments  │ │  order_reviews    │
   ├─────────────────────┤ ├─────────────────┤ ├───────────────────┤
   │ order_id      FK    │ │ order_id    FK  │ │ review_id   PK    │
   │ order_item_id   PK  │ │ payment_type    │ │ order_id      FK  │
   │ product_id      FK  │ │ payment_value   │ │ review_score    │
   │ seller_id       FK  │ │ payment_installments│ review_creation_date│
   │ price               │ └─────────────────┘ └───────────────────┘
   │ freight_value       │
   └──────────┬──────────┘
              │ N:1
   ┌──────────▼──────────┐
   │     products        │
   ├─────────────────────┤
   │ product_id    PK    │
   │ product_category_name│
   │ product_weight_g    │
   └──────────┬──────────┘
              │ N:1
   ┌──────────▼──────────┐
   │ product_category_name_translation │
   ├───────────────────────────────────┤
   │ product_category_name    PK       │
   │ product_category_name_english     │
   └───────────────────────────────────┘

   ┌──────────▲──────────┐
   │              │ N:1   │
   │              │       │
   ┌─────────────▼─────────┐
   │     sellers           │
   ├───────────────────────┤
   │ seller_id       PK    │
   │ seller_city           │
   │ seller_state          │
   └───────────────────────┘

   ┌───────────────────────┐
   │     geolocation       │
   ├───────────────────────┤
   │ geolocation_zip_code_prefix│
   │ geolocation_city            │
   │ geolocation_state           │
   └───────────────────────┘
```

## Key Relationships

| From Table | To Table | Relationship | Join Key |
|------------|----------|--------------|----------|
| customers | orders | 1:N | `customer_id` |
| orders | order_items | 1:N | `order_id` |
| orders | order_payments | 1:N | `order_id` |
| orders | order_reviews | 1:N | `order_id` |
| order_items | products | N:1 | `product_id` |
| order_items | sellers | N:1 | `seller_id` |
| products | product_category_name_translation | N:1 | `product_category_name` |
| customers | geolocation | N:1 | `customer_zip_code_prefix` |
| sellers | geolocation | N:1 | `seller_zip_code_prefix` |

## Business Meaning

- **Orders** are the central fact table — every order links to one customer and can have many items, payments, and reviews.
- **Order Items** connect orders to products and sellers — this is where revenue is calculated (`price × quantity`).
- **Payments** track how customers paid (credit card, boleto, voucher, etc.) and in how many installments.
- **Reviews** capture customer satisfaction (1-5 stars) linked to each order.
- **Geolocation** links zip code prefixes to cities/states for both customers and sellers.