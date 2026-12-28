# Data Provenance — Olist E-Commerce

The raw CSV files are **not committed** to this repository; `scripts/download_data.py` fetches the eight files used by the analysis on demand and verifies both byte size and SHA-256 before use.

## Source

- **Dataset:** [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (`olistbr/brazilian-ecommerce`, Kaggle).
- **Primary download route:** the official Kaggle CLI — `kaggle datasets download olistbr/brazilian-ecommerce`. Configure credentials with either token route: (1) export `KAGGLE_API_TOKEN` with an API token created in Kaggle account settings (API → Create New Token), or (2) use the legacy API key via `KAGGLE_USERNAME` + `KAGGLE_KEY` environment variables or `~/.kaggle/kaggle.json`; interactive `kaggle auth login` also works. See [kaggle.com/docs/api](https://www.kaggle.com/docs/api). The `kaggle` package is in `requirements.txt`.
- **Fallback route:** [bulutttt/olist-raw-data](https://huggingface.co/datasets/bulutttt/olist-raw-data) on Hugging Face, which serves the same canonical CSVs. `scripts/download_data.py` falls back to it automatically if the Kaggle CLI is missing, unauthenticated, fails, or produces files that fail verification. Use `--source kaggle` or `--source mirror` to force one route.
- **Attribution / license:** data is published by Olist; Kaggle lists it under **CC BY-NC-SA 4.0**. Review the source page before commercial use or redistribution. The repository's MIT license covers the code and documentation, not the underlying dataset.
- **Coverage:** orders purchased 2016-09-04 through 2018-10-17; delivered orders in the analysis through 2018-08-29 (purchase-month range 2016-09 to 2018-08). Currency: nominal Brazilian real (BRL, R$).
- **Grain:** one row per order for `orders`, one row per item for `order_items` (Olist has no quantity column), one row per payment sequence for `order_payments`, one row per review for `order_reviews`.

## Files in `data/raw/`

| File | Rows | Grain | Size (bytes) |
|---|---:|---|---:|
| `olist_customers_dataset.csv` | 99,441 | one row per `customer_id` (order-level key) | 9,033,957 |
| `olist_order_items_dataset.csv` | 112,650 | one row per item in an order | 15,438,671 |
| `olist_order_payments_dataset.csv` | 103,886 | one row per payment sequence/installment record | 5,777,138 |
| `olist_order_reviews_dataset.csv` | 99,224 | one row per review; some orders have more than one | 14,451,670 |
| `olist_orders_dataset.csv` | 99,441 | one row per order | 17,654,914 |
| `olist_products_dataset.csv` | 32,951 | one row per product | 2,379,446 |
| `olist_sellers_dataset.csv` | 3,095 | one row per seller | 174,703 |
| `product_category_name_translation.csv` | 71 | one row per category name | 2,613 |
| **Total** | **550,759** | | **64,913,112** |

Full SHA-256 values live in `scripts/download_data.py` and are checked on every download.

### Intentionally omitted: geolocation

The Kaggle dataset also includes `olist_geolocation_dataset.csv` (1,000,163 rows, 61,273,883 bytes, one geolocation point per ZIP prefix with repeated/non-unique rows). It is **not downloaded and not loaded**: no query in this project uses coordinates or ZIP prefixes, and skipping it avoids loading roughly two-thirds of the original dataset's rows. Geographic analyses here use `customer_state` and `seller_state` only. If you need coordinates, download that file directly from Kaggle or the mirror; it is outside this project's schema.

## Data quality notes handled by the schema and queries

- `order_reviews`: 99,224 rows for 98,673 distinct orders and 98,410 distinct `review_id`s. `review_id` alone is not unique, so the schema uses `PRIMARY KEY (review_id, order_id)` and review metrics aggregate to order grain.
- `order_payments`: 2 rows have `payment_installments = 0` (voucher rows), so the schema allows `>= 0` rather than `> 0`. Two payment rows exist for some orders, so payment value is summed separately from item revenue.
- `order_items` has no quantity or cost column. Units are counted as rows (`COUNT(*)`); true profit or margin cannot be computed from this dataset.
- `customer_id` is an order-level key: 99,441 customers map to 96,096 `customer_unique_id`s. All repeat-buyer, cohort, new-vs-returning and Pareto metrics therefore use `customer_unique_id`.
- 8 delivered orders have no `order_delivered_customer_date`; delivery-timing queries and the view examples exclude them. Delivered item revenue in Q1 includes them, so view example revenue is R$1,249.18 lower.
- Item revenue (`SUM(price)`) excludes freight, while payment value includes freight and any payment adjustments; totals can differ. Q13 measures freight relative to item price and says nothing about profit.
- Multi-seller orders: Q5 counts an order in each seller state that supplied an item, and Q17 counts one (seller_state, order_id) pair, so their order counts exceed distinct delivered orders.
- Some delivered orders are missing reviews; review metrics use only orders that have at least one review.
- Q1 monthly revenue has two one-order launch months (2016-09 and 2016-12), and 2016-10 follows a one-order month. `mom_growth_pct` is therefore left blank (`NULL`) whenever the current or previous month has fewer than 30 delivered orders, so thin months do not produce extreme percentages (the 2016-10 +29,777.09% value is not reported); growth resumes in 2017-02.

## Analysis population

| Step | Orders | Notes |
|---|---:|---|
| Raw orders | 99,441 | all statuses |
| `order_status = 'delivered'` | 96,478 | 2,963 non-delivered orders excluded from revenue, customer, product and delivered-delivery queries |
| Delivered with a customer-delivery timestamp | 96,470 | 8 delivered orders lack that timestamp; Q16, Q17, Q20 and the view examples exclude them |
