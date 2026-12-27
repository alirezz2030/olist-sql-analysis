# SQL Sales Analysis 2 — Olist E-Commerce

A PostgreSQL analytics project on the **real Brazilian E-Commerce Public Dataset by Olist**: nine related tables, two reporting views, 25 business queries and an index benchmark.

Every SQL file in this repository was executed against PostgreSQL 16.4 loaded with the full 1,550,922-row Olist dataset. The outputs in [`results/`](results/) are the actual query results; [`results/verification.md`](results/verification.md) records the 35 executed statements (view DDL, view examples, 25 queries and 6 benchmark steps).

---

## Dataset and scope

- **Source:** [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) on Kaggle (`olistbr/brazilian-ecommerce`), fetched from the Hugging Face mirror `bulutttt/olist-raw-data` by [`scripts/download_data.py`](scripts/download_data.py). Every raw file is checked against its canonical byte size and SHA-256 before use.
- **Raw data is not committed** (~126 MB). `data/raw/` is gitignored and recreated by the downloader. Full provenance and quality notes are in [`data/README.md`](data/README.md).
- **License:** the dataset is listed by Kaggle as **CC BY-NC-SA 4.0**; the repository's MIT license covers the code and documentation.
- **Size:** 99,441 orders, 112,650 order items, 99,441 customer records, 32,951 products, 3,095 sellers, 103,886 payment rows, 99,224 review rows, 71 category translations and 1,000,163 geolocation rows.
- **Period:** purchases from 2016-09-04 to 2018-10-17; delivered orders analysed through purchase-month 2018-08.

### Metric definitions

| Metric | Definition used in this repo |
|---|---|
| Revenue | `SUM(order_items.price)` on **delivered** orders; excludes freight unless stated otherwise |
| Payment value | `order_payments.payment_value`; includes freight and can have multiple rows per order |
| Customer | `customer_unique_id` (Olist `customer_id` is an order-level key) |
| Repeat customer | More than one delivered order |
| Units sold | `COUNT(*)` of item rows; Olist has no quantity column |
| Delivery days | `order_delivered_customer_date - order_purchase_timestamp`, converted to 24-hour days |
| Days vs estimate | `order_delivered_customer_date - order_estimated_delivery_date` in days; positive = late, negative = early |
| Review score | Average of 1–5 scores aggregated to order grain first (some orders have multiple reviews) |
| At-risk customer | Repeat buyer with no delivered order for more than 90 days before the latest delivered purchase in the dataset (2018-08-29), not relative to today's date |

**There is no true profit or margin calculation in this project.** Olist has no product-cost or discount column. Freight is charged to the buyer, so `price - freight` is not seller profit; Q13 instead reports freight burden as a share of item revenue.

---

## Quick start

Requirements: PostgreSQL 13+ (verified on 16.4), Python 3.10+ and `psycopg2-binary`.

```bash
python -m pip install -r requirements.txt

# 1. Download and SHA-256-verify the nine Olist CSVs into data/raw/
python scripts/download_data.py

# 2. Point these at a database where recreating the nine project tables is safe
export PGHOST=localhost PGPORT=5432 PGUSER=postgres PGPASSWORD=your_password PGDATABASE=postgres

# 3. Apply schema.sql, load all CSVs, run views + 25 queries + benchmark
python scripts/run_analysis.py --include-performance
```

On Windows PowerShell set the variables with `$env:PGHOST = "localhost"` etc.; defaults are `localhost:5432`, user `postgres`, database `postgres`.

The runner drops and recreates the nine tables in `schema.sql`, loads the CSVs with `COPY`, runs `ANALYZE`, executes every SQL file, writes one CSV per result set to `results/`, and rewrites `results/verification.md`. It takes roughly 15–25 seconds on a local PostgreSQL instance, depending on disk speed.

If you already have the raw CSVs elsewhere, pass `--data-dir path/to/raw`. To skip the benchmark, omit `--include-performance`.

---

## Repository layout

```text
sql-sales-analysis-2/
├── schema.sql                         # 9 tables, keys, constraints, indexes
├── ER_DIAGRAM.md                      # Mermaid ER diagram, relationships, metric caveats
├── data/
│   └── README.md                      # provenance, row counts, data-quality notes (raw CSVs gitignored)
├── scripts/
│   ├── download_data.py               # download + size/SHA-256 verification
│   └── run_analysis.py                # schema + COPY load + execute + export results
├── views/
│   └── sales_reporting_view.sql       # v_order_details, v_order_summary + two example queries
├── queries/
│   ├── 01_revenue_analysis.sql        # Q1–Q5
│   ├── 02_customer_analysis.sql       # Q6–Q10
│   ├── 03_product_analysis.sql        # Q11–Q15
│   ├── 04_operations_analysis.sql     # Q16–Q20
│   └── 05_advanced_queries.sql        # Q21–Q25
├── performance/
│   └── index_comparison.sql           # before/after EXPLAIN ANALYZE benchmark
├── results/                           # executed result CSVs + verification.md
├── requirements.txt
├── LICENSE                            # MIT (code and docs)
└── README.md
```

---

## Data model

| Table | Grain | Primary key | Notes |
|---|---|---|---|
| `customers` | one row per `customer_id` | `customer_id` | 99,441 customers map to 96,096 `customer_unique_id`s |
| `sellers` | one row per seller | `seller_id` | 3,095 sellers across 22 states |
| `products` | one row per product | `product_id` | 610 products have no category; 2 categories lack an English translation |
| `product_category_name_translation` | one row per category name | `product_category_name` | Portuguese → English |
| `geolocation` | one row per geolocation point | none (no natural key) | 1,000,163 rows, 19,015 ZIP prefixes; loaded for completeness, not used by the 25 queries |
| `orders` | one row per order | `order_id` | 99,441 orders; 8 statuses |
| `order_items` | one row per item | `(order_id, order_item_id)` | no quantity column; one row = one unit |
| `order_payments` | one row per payment sequence | `(order_id, payment_sequential)` | 2 voucher rows have 0 installments, so the check is `>= 0` |
| `order_reviews` | one row per review | `(review_id, order_id)` | `review_id` alone is not unique; aggregate to `order_id` |

See [`ER_DIAGRAM.md`](ER_DIAGRAM.md) for the diagram and join keys.

---

## Queries

### `queries/01_revenue_analysis.sql` — revenue

| # | Question | Output |
|---:|---|---|
| Q1 | Monthly delivered merchandise revenue, orders and MoM growth | `01_revenue_analysis_01.csv` |
| Q2 | Cumulative delivered revenue by month | `01_revenue_analysis_02.csv` |
| Q3 | Revenue, orders, average item price and revenue share by English category | `01_revenue_analysis_03.csv` |
| Q4 | Payment value, orders and share by payment type (payment-row grain, includes freight) | `01_revenue_analysis_04.csv` |
| Q5 | Delivered revenue by seller state; orders can span seller states | `01_revenue_analysis_05.csv` |

### `queries/02_customer_analysis.sql` — customers (all at `customer_unique_id` grain)

| # | Question | Output |
|---:|---|---|
| Q6 | Top 10 customers by delivered merchandise revenue, with order count and average order value | `02_customer_analysis_01.csv` |
| Q7 | Purchase-frequency buckets and customer share | `02_customer_analysis_02.csv` |
| Q8 | Repeat-purchase rate: share of buyers with more than one delivered order | `02_customer_analysis_03.csv` |
| Q9 | Top 100 repeat buyers (2+ delivered orders) with no order for 90+ days before 2018-08-29, ranked by historical value | `02_customer_analysis_04.csv` |
| Q10 | Monthly new vs returning buyers | `02_customer_analysis_05.csv` |

### `queries/03_product_analysis.sql` — products

| # | Question | Output |
|---:|---|---|
| Q11 | Top 10 products by delivered merchandise revenue and units sold (`COUNT(*)`) | `03_product_analysis_01.csv` |
| Q12 | Bottom 10 products by revenue among products with at least one delivered sale | `03_product_analysis_02.csv` |
| Q13 | High-freight-burden products (revenue ≥ R$1,000): freight charged as % of item revenue — **not** a margin metric | `03_product_analysis_03.csv` |
| Q14 | Top product in each category by revenue (`ROW_NUMBER`) | `03_product_analysis_04.csv` |
| Q15 | Category summary: orders, unique products, units, revenue, average item price, revenue per order, freight | `03_product_analysis_05.csv` |

### `queries/04_operations_analysis.sql` — delivery operations

| # | Question | Output |
|---:|---|---|
| Q16 | On-time vs late delivered orders (with both dates), average days early/late and maximum days late | `04_operations_analysis_01.csv` |
| Q17 | Average, minimum and maximum deliver-to-customer days by **seller state**; one row per (seller state, order) pair | `04_operations_analysis_02.csv` |
| Q18 | Order count, share and item value by status (all orders, order grain) | `04_operations_analysis_03.csv` |
| Q19 | Top 100 highest-value delivered orders with an average review score of 1–2 stars | `04_operations_analysis_04.csv` |
| Q20 | Top 20 most delayed delivered orders: delivered more than 3 days after the estimate | `04_operations_analysis_05.csv` |

### `queries/05_advanced_queries.sql` — cohorts, concentration, ranking

| # | Question | Output |
|---:|---|---|
| Q21 | Cohort activity by acquisition month and year-aware months since first delivered order | `05_advanced_queries_01.csv` |
| Q22 | Monthly revenue with a 3-month moving average | `05_advanced_queries_02.csv` |
| Q23 | Revenue concentration at top 1%, 5%, 10%, 20%, 50% and all customers | `05_advanced_queries_03.csv` |
| Q24 | Products with `DENSE_RANK <= 5` by delivered revenue in each customer state; ties can add a 6th row | `05_advanced_queries_04.csv` |
| Q25 | Monthly active buyers (`customer_unique_id`) and MoM growth | `05_advanced_queries_05.csv` |

### Views and benchmark

- `views/sales_reporting_view.sql` creates `v_order_details` (order-item grain) and `v_order_summary` (order grain). Payment and review subqueries aggregate to order grain before joining, so they cannot duplicate item rows. Two example queries produce `sales_reporting_view_03.csv` and `sales_reporting_view_04.csv`; they exclude the 8 delivered orders lacking a customer-delivery timestamp.
- `performance/index_comparison.sql` drops and recreates `idx_customers_unique_id`, running `EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)` twice per state for one repeat buyer's delivered orders.

---

## Verified findings (actual Olist data)

All numbers below come from the committed CSVs in `results/`.

### Revenue and mix

- **96,478 delivered orders** (97.02% of 99,441 orders) produced **R$13,221,498.11** of merchandise revenue across 23 purchase months (2016-09 to 2018-08). The peak month is **2017-11** at R$987,765.37 from 7,289 orders; 2018-08 is R$838,576.64. Months 2016-09 and 2016-12 contain only one order each, so their MoM percentages are not meaningful.
- **Credit card** accounts for **78.46%** of delivered payment value (R$12,101,094.88 across 74,304 orders), **boleto** 17.96% and **voucher** 2.22%. Total payment value (R$15,422,461.77) exceeds item revenue because it includes freight and payment adjustments.
- **health_beauty** is the largest category by item revenue (R$1,233,131.72, 9.33%), followed by watches_gifts (8.82%), bed_bath_table (7.74%), sports_leisure (7.22%) and computers_accessories (6.72%). The top five account for 39.83% of revenue; 74 category labels appear, including `unknown` for products with no category.
- **São Paulo (SP)** sellers generate **64.36%** of seller-state item revenue (R$8,509,511.46). Seller states in Q5 sum to 96,994 order counts versus 96,478 delivered orders because multi-seller orders are counted once per seller state.

### Customers

- **93,358** unique buyers made at least one delivered purchase. Only **2,801 (3.00%)** were repeat buyers; **90,557 (97.00%)** made a single purchase. The 2–3 purchase bucket holds 2,754 buyers (2.95%), 4–5 holds 37 (0.04%) and 6+ holds 10 (0.01%).
- The highest-revenue customer (`0a0a92112bd4c708ca5fde585afaa872`) spent **R$13,440.00 in a single order**. Single-order buyers dominate the top of the revenue ranking (9 of the top 10 have one order).
- **Revenue concentration is moderate, not 80/20:** the top 1% of buyers account for 11.47% of revenue, the top 5% for 29.13%, the top 10% for 41.10%, and the **top 20% for 56.62%**. Reaching 80% of revenue requires roughly the top half of buyers (top 50% = 83.31%).
- Q9 lists 100 repeat buyers inactive for 90+ days. The largest historical value among them is R$7,388.00 (2 delivered orders, last order 2017-04-01, 514 days before the 2018-08-29 snapshot).
- Monthly active buyers are mostly new: summing Q10 gives 93,358 new-buyer months versus 1,836 returning-buyer months. The cohort table (Q21, 219 rows) is dominated by month 0; the 2017-01 cohort had 717 buyers in month 0 and only 1–5 buyers in any later month (with some months absent).

### Products

- The top product by delivered item revenue is `bb50f2e236e5eea0100680137654686c` (health_beauty): **R$63,560.00** from 194 units. The second is `6cdd53843498f92890544667809f1595` (health_beauty, R$53,652.30).
- Q13's highest freight-to-price ratio among products with revenue ≥ R$1,000 is **170.95%** (`bc3c6d2a621414f2e1df7a8a32a2828e`, signaling_and_security: R$1,050.00 item revenue, R$1,794.96 freight charged, 6 units). This reflects Olist's freight charges on low-priced items; it is not evidence of lost profit.
- Q14 returns 74 category leaders. Q24 returns 136 state-product rows across 27 customer states: every state has 5 rank positions, and Piauí (PI) has 6 rows because of a tie at rank 5.

### Delivery and reviews

- Of 96,470 delivered orders with both delivery and estimate timestamps, **88,644 (91.89%) arrived on or before the estimate** and **7,826 (8.11%) were late**. Late orders arrived an average of **9.55 days** after the estimate; on-time orders arrived an average of **13.01 days** before it. The most delayed order was **188.98 days** late (Q20; order value R$144.99).
- Customer-state delivery averages (view example, order grain) range from **8.76 days** in SP (40,494 orders, 94.11% on time) and 11.99 days in PR to **29.39 days** in RR (41 orders) and 24.54 days in AL (397 orders, 76.07% on time). Small states in the far north have small samples.
- By **seller state** (Q17), SP sellers serve 68,635 order-state pairs at an average of 12.35 delivery days; Amazonas (AM) has only 3 orders at 47.84 days and is not comparable. Multi-seller orders count once per seller state and share the same delivery duration.
- **Order status:** delivered 96,478 (97.02%), shipped 1,107 (1.11%), canceled 625 (0.63%), unavailable 609 (0.61%), invoiced 314 (0.32%), processing 301 (0.30%), created 5, approved 2. Q18 uses orders, not item rows, so percentages sum to 100%.
- **Q19** surfaces the 100 highest-value delivered orders with average review scores of 1–2 stars. The top order is the same **R$13,440.00** order that tops Q6: 8 items, top-priced category `fixed_telephony`, average review score 1.0, delivered 18.12 days after purchase. In total the 100 orders are worth R$212,746.57. The query shows association, not a cause-and-effect link between delivery time and reviews.

### Index benchmark (machine-dependent)

In the recorded run (`results/index_comparison_03.csv` vs `_06.csv`), the warm-cache lookup of one repeat buyer's 15 delivered orders took:

| Plan | Access path | Execution time |
|---|---|---:|
| Without `idx_customers_unique_id` | Seq Scan on `customers` (99,441 rows) | 5.059 ms |
| With `idx_customers_unique_id` | Bitmap Index Scan + Bitmap Heap Scan on `customers` (17 rows) | 0.151 ms |

That is roughly **33× faster** for this selective lookup on this machine, with planning time included separately in the plan files. Timings vary by hardware and cache; full-table aggregates such as monthly revenue normally use sequential scans even when indexes exist.

---

## Verification

`python scripts/run_analysis.py --include-performance` completed with **35 of 35 statements** succeeding on PostgreSQL 16.4:

- 2 `CREATE OR REPLACE VIEW` statements and 2 view example queries
- 25 analytical queries (Q1–Q25) across 5 files
- 6 benchmark statements (drop index, 2 no-index plans, create index, 2 indexed plans)

Loaded row counts and every output file are recorded in [`results/verification.md`](results/verification.md). The runner sets `max_parallel_workers_per_gather = 0` for reproducible local plans and uses `ANALYZE` after loading.

---

## Limitations

- The dataset covers 2016–2018 and reflects Olist's marketplace at that time; results are descriptive, not causal or predictive.
- No product cost, discount, marketing spend or refund amount exists in the data, so profitability, ROI and true margin cannot be calculated.
- Revenue is item price excluding freight; payment value includes freight. The two are reported separately and are not interchangeable.
- Review text is sparse and mostly Portuguese; this project uses review scores only, not sentiment analysis.
- The 8 delivered orders without a customer-delivery timestamp are excluded from delivery-timing queries and view examples, while Q1 revenue still includes them. This explains the R$1,249.18 difference between Q1 monthly revenue and the monthly view example (R$13,221,498.11 vs R$13,220,248.93).
- Q9's "at-risk" label is relative to the dataset's latest delivered purchase (2018-08-29), not the current date, and is restricted to repeat buyers.
- Q5 and Q17 count multi-seller orders in each seller state involved; their order counts therefore exceed distinct delivered orders.
- Q24 uses `DENSE_RANK`, so ties can produce more than five rows for a state (PI has 6).
- The 1,000,163-row `geolocation` table is loaded for schema completeness but no analytical query uses it.
- Benchmark timings are hardware- and cache-dependent and should be re-measured on the target machine.

---

## Data citation

Olist. *Brazilian E-Commerce Public Dataset by Olist*. Kaggle, 2018. https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce (CC BY-NC-SA 4.0).

## Author

**Alireza** — [github.com/alirezz2030](https://github.com/alirezz2030) · [linkedin.com/in/narimannamjo](https://www.linkedin.com/in/narimannamjo)

Code and documentation released under the [MIT License](LICENSE). The Olist dataset remains under its own CC BY-NC-SA 4.0 terms.
