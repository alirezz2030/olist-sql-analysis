# Data Provenance — Olist E-Commerce

The raw CSV files are **not committed** to this repository; `scripts/download_data.py` fetches them on demand and verifies both byte size and SHA-256 before use.

## Source

- **Dataset:** [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (`olistbr/brazilian-ecommerce`, Kaggle).
- **Mirror used by the downloader:** [bulutttt/olist-raw-data](https://huggingface.co/datasets/bulutttt/olist-raw-data), which serves the canonical CSVs.
- **Attribution / license:** data is published by Olist; Kaggle lists it under **CC BY-NC-SA 4.0**. Review the source page before commercial use or redistribution. The repository's MIT license covers the code and documentation, not the underlying dataset.
- **Coverage:** orders purchased 2016-09-04 through 2018-10-17; delivered orders in the analysis through 2018-08-29 (purchase-month range 2016-09 to 2018-08). Currency: nominal Brazilian real (BRL, R$).
- **Grain:** one row per order for `orders`, one row per item for `order_items` (Olist has no quantity column), one row per payment sequence for `order_payments`, one row per review for `order_reviews`.

## Files in `data/raw/`

| File | Rows | Grain | Size (bytes) |
|---|---:|---|---:|
| `olist_customers_dataset.csv` | 99,441 | one row per `customer_id` (order-level key) | 9,033,957 |
| `olist_geolocation_dataset.csv` | 1,000,163 | one geolocation point per ZIP prefix; rows are not unique | 61,273,883 |
| `olist_order_items_dataset.csv` | 112,650 | one row per item in an order | 15,438,671 |
| `olist_order_payments_dataset.csv` | 103,886 | one row per payment sequence/installment record | 5,777,138 |
| `olist_order_reviews_dataset.csv` | 99,224 | one row per review; some orders have more than one | 14,451,670 |
| `olist_orders_dataset.csv` | 99,441 | one row per order | 17,654,914 |
| `olist_products_dataset.csv` | 32,951 | one row per product | 2,379,446 |
| `olist_sellers_dataset.csv` | 3,095 | one row per seller | 174,703 |
| `product_category_name_translation.csv` | 71 | one row per category name | 2,613 |
| **Total** | **1,550,922** | | **126,186,995** |

Full SHA-256 values live in `scripts/download_data.py` and are checked on every download.

## Data quality notes handled by the schema and queries

- `order_reviews`: 99,224 rows for 98,673 distinct orders and 98,410 distinct `review_id`s. `review_id` alone is not unique, so the schema uses `PRIMARY KEY (review_id, order_id)` and review metrics aggregate to order grain.
- `order_payments`: 2 rows have `payment_installments = 0` (voucher rows), so the schema allows `>= 0` rather than `> 0`. Two payment rows exist for some orders, so payment value is summed separately from item revenue.
- `order_items` has no quantity or cost column. Units are counted as rows (`COUNT(*)`); true profit or margin cannot be computed from this dataset.
- `customer_id` is an order-level key: 99,441 customers map to 96,096 `customer_unique_id`s. All repeat-buyer, cohort, new-vs-returning and Pareto metrics therefore use `customer_unique_id`.
- `geolocation` rows are not unique by ZIP prefix (1,000,163 rows; 19,015 distinct ZIP prefixes), so the table has no primary key and rows are loaded as-is. It is loaded for completeness but is not used by the 25 analytical queries.
- 8 delivered orders have no `order_delivered_customer_date`; delivery-timing queries and the view examples exclude them. Delivered item revenue in Q1 includes them, so view example revenue is R$1,249.18 lower.
- Item revenue (`SUM(price)`) excludes freight, while payment value includes freight and any payment adjustments; totals can differ. Q13 measures freight relative to item price and says nothing about profit.
- Multi-seller orders: Q5 counts an order in each seller state that supplied an item, and Q17 counts one (seller_state, order_id) pair, so their order counts exceed distinct delivered orders.
- Some delivered orders are missing reviews; review metrics use only orders that have at least one review.

## Analysis population

| Step | Orders | Notes |
|---|---:|---|
| Raw orders | 99,441 | all statuses |
| `order_status = 'delivered'` | 96,478 | 2,963 non-delivered orders excluded from revenue, customer, product and delivered-delivery queries |
| Delivered with a customer-delivery timestamp | 96,470 | 8 delivered orders lack that timestamp; Q16, Q17, Q20 and the view examples exclude them |
