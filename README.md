# Olist SQL Analysis — PostgreSQL E-Commerce Analytics

A PostgreSQL analytics project on the **real Brazilian E-Commerce Public Dataset by Olist**: eight related tables, two reporting views, 25 business queries and an index benchmark.

Every SQL file in this repository was executed against PostgreSQL 16.4 loaded with all 550,759 rows from the eight Olist tables this project uses (the original dataset's ninth file, the unused 1,000,163-row geolocation CSV, is intentionally skipped). The outputs in [`results/`](results/) are the actual query results; [`results/verification.md`](results/verification.md) records the 35 executed statements (view DDL, view examples, 25 queries and 6 benchmark steps).

Companion project on the same dataset: **[Olist Delivery Risk](https://github.com/alirezz2030/olist-delivery-risk)** — route-level late-delivery analysis. See [Related project](#related-project-olist-delivery-risk) for how the two repos divide the work without duplicating queries.

---

## Dataset and scope

- **Source:** [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) on Kaggle (`olistbr/brazilian-ecommerce`). [`scripts/download_data.py`](scripts/download_data.py) tries the official **Kaggle CLI** first (`kaggle datasets download olistbr/brazilian-ecommerce`) and automatically falls back to the Hugging Face mirror `bulutttt/olist-raw-data` if the CLI is unavailable, unauthenticated, or fails verification. Every raw file is checked against its canonical byte size and SHA-256 before use.
- **Not loaded — geolocation:** the Kaggle dataset also contains `olist_geolocation_dataset.csv` (1,000,163 rows, 61.3 MB). No query uses it, so it is neither downloaded nor loaded; skipping it cuts the download roughly in half and keeps load time low.
- **Raw data is not committed** (~65 MB for the eight files). `data/raw/` is gitignored and recreated by the downloader. Full provenance and quality notes are in [`data/README.md`](data/README.md).
- **License:** the dataset is listed by Kaggle as **CC BY-NC-SA 4.0**; the repository's MIT license covers the code and documentation.
- **Size:** 99,441 orders, 112,650 order items, 99,441 customer records, 32,951 products, 3,095 sellers, 103,886 payment rows, 99,224 review rows and 71 category translations — 550,759 rows across eight tables.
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
| Late order (this repo, Q16) | Delivered timestamp is later than the estimated delivery timestamp; the companion project uses a calendar-date comparison |
| MoM revenue growth (Q1) | Month-over-month revenue change, shown **only when both the current and previous month have at least 30 delivered orders**; otherwise blank (`NULL`) in the CSV |
| Review score | Average of 1–5 scores aggregated to order grain first (some orders have multiple reviews) |
| At-risk customer | Repeat buyer with no delivered order for more than 90 days before the latest delivered purchase in the dataset (2018-08-29), not relative to today's date |

**There is no true profit or margin calculation in this project.** Olist has no product-cost or discount column. Freight is charged to the buyer, so `price - freight` is not seller profit; Q13 instead reports freight burden as a share of item revenue.

---

## Related project: Olist Delivery Risk

[`alirezz2030/olist-delivery-risk`](https://github.com/alirezz2030/olist-delivery-risk) is a companion repository built on the same Olist dataset. It asks a different question: *which delivery routes cause late orders, and how much revenue is at risk?*

- **This repo (`olist-sql-analysis`)** covers the broad sales picture: revenue, customers, products, order status, overall delivery timing vs. estimate (Q16), delivery days by seller state (Q17), high-value 1–2 star orders (Q19) and the most delayed individual orders (Q20).
- **Olist Delivery Risk** goes deep on delivery routes (primary seller state → customer state), late GMV at risk, excess late GMV above the marketplace baseline, seller-handoff vs. carrier-leg failure, review impact and a 10-route pilot. Route-level late-GMV ranking and failure-stage attribution are deliberately kept there rather than duplicated here.
- **Why the headline late rates differ:** Q16 reports **8.11%** of delivered orders arriving after the estimated *timestamp*, while Olist Delivery Risk headlines **6.77%** using a *calendar-date* comparison (delivery date later than promised date). Both are correct for their definition; the companion project reports 8.11% as its timestamp-rule sensitivity.

---

## Quick start

Requirements: Docker with Compose v2 (tested with Docker Desktop 27.5.1 / Compose v2.32.4) **or** any PostgreSQL 13+ (verified on 16.4), plus Python 3.10+. `requirements.txt` installs `psycopg2-binary` and the Kaggle CLI.

After cloning the repo, it runs in **two commands** once the Python dependencies are installed:

```bash
# One-time dependency install
python -m pip install -r requirements.txt

# 1) Start PostgreSQL 16.4 in Docker (postgres/postgres, database postgres, port 5432)
docker compose up -d --wait

# 2) Download missing CSVs if needed, load 8 tables, run views + 25 queries + benchmark
python scripts/run_analysis.py --include-performance
```

No `.env` or manual `PG*` variables are needed: the runner defaults to `localhost:5432`, user `postgres`, password `postgres`, database `postgres`, which match [`docker-compose.yml`](docker-compose.yml). If you use your own PostgreSQL instance instead, set `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD` and `PGDATABASE` as needed.

What happens on first run:

- `run_analysis.py` notices the raw CSVs are missing and calls [`scripts/download_data.py`](scripts/download_data.py). The downloader first tries the Kaggle CLI (`kaggle datasets download olistbr/brazilian-ecommerce`); if that is unavailable, unauthenticated or fails checksum verification, it automatically downloads the same eight files from the Hugging Face mirror. About 65 MB is fetched and every file is size- and SHA-256-verified.
- To use the Kaggle route, configure credentials with either token format supported by the Kaggle CLI: (1) create an API token in Kaggle account settings (API → Create New Token) and export it as `KAGGLE_API_TOKEN`, or (2) use the legacy API key via `KAGGLE_USERNAME` + `KAGGLE_KEY` environment variables or `~/.kaggle/kaggle.json`. Interactive `kaggle auth login` is also supported; see [kaggle.com/docs/api](https://www.kaggle.com/docs/api). Without credentials the mirror fallback works out of the box.
- The runner drops and recreates the eight tables in `schema.sql`, loads the CSVs with `COPY`, runs `ANALYZE`, executes every SQL file, writes one CSV per result set to `results/`, and rewrites `results/verification.md`. It takes roughly 10–20 seconds on a local PostgreSQL instance, depending on disk speed.
- It also retries the database connection for up to 30 seconds, so a plain `docker compose up -d` works too.

Useful options:

```bash
# Fetch/verify data only (Kaggle CLI primary, Hugging Face fallback)
python scripts/download_data.py

# Force a specific download route
python scripts/download_data.py --source mirror
python scripts/download_data.py --source kaggle

# Already have the raw CSVs elsewhere?
python scripts/run_analysis.py --data-dir path/to/raw --include-performance

# Skip the index benchmark
python scripts/run_analysis.py

# Stop PostgreSQL (keeps data) / stop and delete the database volume
docker compose down
docker compose down -v
```

If port 5432 is already in use, publish another port and point the runner at it:

```bash
POSTGRES_PORT=5433 docker compose up -d --wait
PGPORT=5433 python scripts/run_analysis.py --include-performance
```

On Windows PowerShell set environment variables with `$env:PGPORT = "5433"` (or `$env:POSTGRES_PORT = "5433"`) before the command.

---

## Repository layout

```text
olist-sql-analysis/
├── schema.sql                         # 8 tables, keys, constraints, indexes
├── docker-compose.yml                 # PostgreSQL 16.4 for the two-command quick start
├── ER_DIAGRAM.md                      # Mermaid ER diagram, relationships, metric caveats
├── data/
│   └── README.md                      # provenance, row counts, data-quality notes (raw CSVs gitignored)
├── scripts/
│   ├── download_data.py               # Kaggle CLI primary + Hugging Face fallback; size/SHA-256 checks
│   └── run_analysis.py                # auto-download + schema + COPY load + execute + export results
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
| `orders` | one row per order | `order_id` | 99,441 orders; 8 statuses |
| `order_items` | one row per item | `(order_id, order_item_id)` | no quantity column; one row = one unit |
| `order_payments` | one row per payment sequence | `(order_id, payment_sequential)` | 2 voucher rows have 0 installments, so the check is `>= 0` |
| `order_reviews` | one row per review | `(review_id, order_id)` | `review_id` alone is not unique; aggregate to `order_id` |

The Kaggle dataset's ninth file, `olist_geolocation_dataset.csv` (1,000,163 rows, 19,015 ZIP prefixes), is **not downloaded or loaded**: no query uses it and skipping it reduces setup time and size. See [`ER_DIAGRAM.md`](ER_DIAGRAM.md) for the diagram and join keys.

---

## Queries

### `queries/01_revenue_analysis.sql` — revenue

| # | Question | Output |
|---:|---|---|
| Q1 | Monthly delivered merchandise revenue, orders and MoM growth; **MoM is blank when the current or previous month has fewer than 30 orders** | `01_revenue_analysis_01.csv` |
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
| Q16 | On-time vs late delivered orders (late = delivered timestamp after estimate), average days early/late and maximum days late | `04_operations_analysis_01.csv` |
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
- Route-level delivery risk (seller state → customer state, late GMV at risk, handoff vs. carrier failure) is covered in the companion [Olist Delivery Risk](https://github.com/alirezz2030/olist-delivery-risk) project rather than duplicated here.

---

## Verified findings (actual Olist data)

All numbers below come from the committed CSVs in `results/`.

### Revenue and mix

- **96,478 delivered orders** (97.02% of 99,441 orders) produced **R$13,221,498.11** of merchandise revenue across 23 purchase months (2016-09 to 2018-08). The peak month is **2017-11** at R$987,765.37 from 7,289 orders; 2018-08 is R$838,576.64. Months 2016-09 and 2016-12 contain only one order each, and 2016-10 follows a one-order month. Q1 now leaves `mom_growth_pct` blank whenever the current or previous month has fewer than 30 orders, so the misleading **2016-10 (+29,777.09%)**, 2016-12 (−99.97%) and 2017-01 (+1,025,573.03%) values are not reported in `results/01_revenue_analysis_01.csv`; the first reported MoM growth is **2017-02 at +109.51%**.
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

- Of 96,470 delivered orders with both delivery and estimate timestamps, **88,644 (91.89%) arrived on or before the estimate** and **7,826 (8.11%) were late** (Q16, timestamp comparison). Late orders arrived an average of **9.55 days** after the estimate; on-time orders arrived an average of **13.01 days** before it. The most delayed order was **188.98 days** late (Q20; order value R$144.99). The companion project's 6.77% headline uses a calendar-date definition, as explained in [Related project](#related-project-olist-delivery-risk).
- Customer-state delivery averages (view example, order grain) range from **8.76 days** in SP (40,494 orders, 94.11% on time) and 11.99 days in PR to **29.39 days** in RR (41 orders) and 24.54 days in AL (397 orders, 76.07% on time). Small states in the far north have small samples. Route-level late risk is analysed in the companion project.
- By **seller state** (Q17), SP sellers serve 68,635 order-state pairs at an average of 12.35 delivery days; Amazonas (AM) has only 3 orders at 47.84 days and is not comparable. Multi-seller orders count once per seller state and share the same delivery duration.
- **Order status:** delivered 96,478 (97.02%), shipped 1,107 (1.11%), canceled 625 (0.63%), unavailable 609 (0.61%), invoiced 314 (0.32%), processing 301 (0.30%), created 5, approved 2. Q18 uses orders, not item rows, so percentages sum to 100%.
- **Q19** surfaces the 100 highest-value delivered orders with average review scores of 1–2 stars. The top order is the same **R$13,440.00** order that tops Q6: 8 items, top-priced category `fixed_telephony`, average review score 1.0, delivered 18.12 days after purchase. In total the 100 orders are worth **R$212,746.57**; 83 have a 1.00 average score and 17 have 2.00, all are worth at least R$1,000, and their most common top-priced categories are `auto` (19), `computers_accessories` (10), `sports_leisure` (10) and `watches_gifts` (8). The query shows association, not a cause-and-effect link between delivery time and reviews.

### Index benchmark (machine-dependent)

In the recorded run (`results/index_comparison_03.csv` vs `_06.csv`), the warm-cache lookup of one repeat buyer's 15 delivered orders took:

| Plan | Access path | Execution time |
|---|---|---:|
| Without `idx_customers_unique_id` | Seq Scan on `customers` (99,441 rows) | 5.646 ms |
| With `idx_customers_unique_id` | Index Scan using `idx_customers_unique_id` on `customers` (17 rows) | 0.181 ms |

That is roughly **31× faster** for this selective lookup on this machine, with planning time included separately in the plan files. Timings vary by hardware and cache; full-table aggregates such as monthly revenue normally use sequential scans even when indexes exist.

---

## Recommendations

These are the three highest-leverage actions suggested by the verified results. They are descriptive priorities to validate with controlled pilots, not causal estimates.

1. **Make retention the first growth lever.** **97.00% of buyers (90,557 of 93,358) purchased only once**, and just **2,801 (3.00%) were repeat buyers** (Q7, Q8); monthly cohorts are dominated by new buyers, and the highest-value customer spent R$13,440.00 in a single order. With 97% of the base buying once, a small lift in second purchases compounds more than optimising the top of the revenue ranking.
   - **Actions:** launch a post-purchase lifecycle (onboarding, replenishment reminders for consumables such as health_beauty and bed_bath_table, and a time-boxed second-purchase incentive); build a win-back campaign for dormant repeat buyers from Q9's 100-name list (historical value up to R$7,388.00 each); and track Q8 repeat-purchase rate plus 30/60/90-day second-purchase cohorts monthly.
2. **Treat late delivery as a revenue and satisfaction risk — close the 8.11% late gap.** **7,826 of 96,470 delivered orders arrived late, averaging 9.55 days late** (Q16). Delivery is also the natural service-recovery trigger behind the high-value 1–2 star orders in Q19.
   - **Actions:** send proactive delay notifications and prioritise support for predicted-late orders; review carrier SLAs and transit buffers on the weakest customer-state lanes (e.g., AL: 23.93% late, 76.07% on time); reserve peak-season capacity; and target the concrete route-level pilot in [Olist Delivery Risk](https://github.com/alirezz2030/olist-delivery-risk) instead of duplicating route analysis here.
   - **Track:** late-order share and average days late (Q16), on-time share by customer state, and review scores on late orders.
3. **Protect high-value detractors with a service-recovery queue.** The **100 highest-value delivered orders rated 1–2 stars are worth R$212,746.57** (Q19), led by the R$13,440.00 `fixed_telephony` order with a 1.0 score; 83 of the 100 average 1.00 star. Every one is worth at least R$1,000, so each is worth a human touch.
   - **Actions:** route these orders to senior support within 24–48 hours with refund/replacement/credit authority; record a root-cause tag (delay, damage, incomplete delivery, product issue) and feed it back to sellers and carriers; then measure recovery and whether recovered buyers return. Because Q19 is observational, test the outreach rather than assuming late delivery caused every low score.
   - **Track:** recovered-order rate, review/CSAT change after contact, and repeat-purchase rate among recovered buyers.

---

## Verification

`python scripts/run_analysis.py --include-performance` completed with **35 of 35 statements** succeeding on PostgreSQL 16.4 (run through the provided Docker Compose PostgreSQL 16.4 service):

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
- Q1 blanks MoM growth for months where the current or previous month has fewer than 30 orders, so thin launch/December months show no growth rate rather than a noisy percentage.
- Late delivery has two defensible definitions: Q16 uses timestamp comparison (8.11% late); the companion Olist Delivery Risk project uses calendar-date comparison (6.77% late).
- The 1,000,163-row geolocation CSV from the Kaggle dataset is not downloaded or loaded because no query uses it; geographic breakdowns in this repo use customer or seller state, not coordinates.
- Benchmark timings are hardware- and cache-dependent and should be re-measured on the target machine.

---

## Data citation

Olist. *Brazilian E-Commerce Public Dataset by Olist*. Kaggle, 2018. https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce (CC BY-NC-SA 4.0).

## Author

**Alireza** — [github.com/alirezz2030](https://github.com/alirezz2030) · [linkedin.com/in/narimannamjo](https://www.linkedin.com/in/narimannamjo)

Code and documentation released under the [MIT License](LICENSE). The Olist dataset remains under its own CC BY-NC-SA 4.0 terms.
