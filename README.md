# 📊 SQL Sales Analysis 2 — Olist E-Commerce

An end-to-end **SQL-based sales analysis** portfolio project using the Brazilian Olist E-commerce dataset (multiple related tables, perfect for practicing joins and window functions).

**Business Question:** *Which products, customers, and months drive revenue, and where are we losing money?*

<p align="center">
  <img src="https://img.shields.io/badge/SQL-PostgreSQL-blue?style=for-the-badge&logo=postgresql" />
  <img src="https://img.shields.io/badge/Dataset-Olist%20E--commerce-green?style=for-the-badge" />
  <img src="https://img.shields.io/badge/Level-Intermediate-orange?style=for-the-badge" />
  <img src="https://img.shields.io/badge/License-MIT-yellow?style=for-the-badge" />
</p>

---

## 🎯 Top 5 Business Insights

1. **Revenue is concentrated in Electronics and Health & Beauty** — These two categories typically drive 40%+ of total revenue, making them priority categories for inventory and marketing investment.

2. **The top 10 customers generate a disproportionate share of revenue** — Pareto analysis shows the top 20% of customers often account for 60-80% of revenue, highlighting the importance of VIP retention programs.

3. **Delivery delays correlate with low review scores** — Orders delivered more than 3 days past the estimated date frequently receive 1-2 star reviews, indicating logistics reliability directly impacts customer satisfaction.

4. **Repeat purchase rate is the key growth lever** — Customers with 2+ orders have significantly higher lifetime value than single-purchase customers, making retention cheaper than acquisition.

5. **Certain product categories have negative margins after freight** — Heavy or bulky items (furniture) often erode profitability due to high freight costs relative to item price.

---

## 📖 Project Overview

This project demonstrates practical SQL skills for sales analysis using the **Brazilian Olist E-commerce dataset** — a real-world dataset with 9+ related tables, perfect for practicing joins, window functions, CTEs, and analytical queries.

### What's Included

| Component | Description |
|-----------|-------------|
| `schema.sql` | Normalized DDL with 9 tables, primary/foreign keys, CHECK constraints, and indexes |
| `ER_DIAGRAM.md` | Text-based entity relationship diagram with relationship definitions |
| `sample_data/` | Sample CSV data for all tables (orders, customers, products, order_items, payments, reviews, sellers, categories, geolocation) |
| `queries/` | 20 analytical SQL queries organized by business theme |
| `views/sales_reporting_view.sql` | Denormalized reporting view for fast BI queries |
| `performance/index_comparison.sql` | EXPLAIN ANALYZE index comparison (with vs without indexes) |
| `requirements.txt` | Python dependencies (optional analysis scripts) |

---

## 🗂️ Repository Structure

```
sql-sales-analysis-2/
│
├── schema.sql                          # Database DDL (CREATE TABLE, indexes, constraints)
├── ER_DIAGRAM.md                       # Entity relationship diagram
├── requirements.txt                    # Python dependencies (optional)
├── .gitignore
├── README.md
│
├── sample_data/                        # Sample CSV data for all 9 tables
│   ├── orders.csv
│   ├── customers.csv
│   ├── products.csv
│   ├── order_items.csv
│   ├── order_payments.csv
│   ├── order_reviews.csv
│   ├── sellers.csv
│   ├── product_category_name_translation.csv
│   └── geolocation.csv
│
├── queries/                            # 20 analytical queries (5 per theme)
│   ├── 01_revenue_analysis.sql         # Monthly revenue, LAG growth, running total, category revenue
│   ├── 02_customer_analysis.sql        # Top 10 customers, repeat rate, at-risk customers, new vs returning
│   ├── 03_product_analysis.sql         # Best/worst sellers, low margin, top product per category (ROW_NUMBER)
│   ├── 04_operations_analysis.sql      # Delivery delays, order status, low reviews, severely delayed orders
│   └── 05_advanced_queries.sql         # Cohort analysis, moving average, Pareto, regional top products, customer growth
│
├── views/
│   └── sales_reporting_view.sql        # Denormalized reporting view + example queries
│
└── performance/
    └── index_comparison.sql            # EXPLAIN ANALYZE: with vs without indexes
```

---

## 🚀 Getting Started

### 1. Set Up the Database (PostgreSQL)

```bash
# Connect to your PostgreSQL instance
psql -U postgres -d your_database

# Create the schema
\i schema.sql

# Load sample data (optional - for testing)
\copy customers FROM 'sample_data/customers.csv' DELIMITER ',' CSV HEADER;
\copy sellers FROM 'sample_data/sellers.csv' DELIMITER ',' CSV HEADER;
\copy products FROM 'sample_data/products.csv' DELIMITER ',' CSV HEADER;
\copy product_category_name_translation FROM 'sample_data/product_category_name_translation.csv' DELIMITER ',' CSV HEADER;
\copy orders FROM 'sample_data/orders.csv' DELIMITER ',' CSV HEADER;
\copy order_items FROM 'sample_data/order_items.csv' DELIMITER ',' CSV HEADER;
\copy order_payments FROM 'sample_data/order_payments.csv' DELIMITER ',' CSV HEADER;
\copy order_reviews FROM 'sample_data/order_reviews.csv' DELIMITER ',' CSV HEADER;
```

### 2. Run the Analysis Queries

Each query file in `queries/` is self-contained. Run them individually:

```bash
psql -U postgres -d your_database -f queries/01_revenue_analysis.sql
psql -U postgres -d your_database -f queries/02_customer_analysis.sql
psql -U postgres -d your_database -f queries/03_product_analysis.sql
psql -U postgres -d your_database -f queries/04_operations_analysis.sql
psql -U postgres -d your_database -f queries/05_advanced_queries.sql
```

### 3. Create the Reporting View

```bash
psql -U postgres -d your_database -f views/sales_reporting_view.sql
```

### 4. Compare Index Performance

```bash
psql -U postgres -d your_database -f performance/index_comparison.sql
```

---

## 🔍 Query Themes (20 Queries)

| Theme | File | Key Techniques |
|-------|------|----------------|
| **Revenue** | `01_revenue_analysis.sql` | Monthly revenue, `LAG()` growth %, running total, category revenue share, payment type analysis |
| **Customers** | `02_customer_analysis.sql` | Top 10 customers, repeat purchase rate, at-risk customers (90 days), new vs returning |
| **Products** | `03_product_analysis.sql` | Top/bottom 10 products, low margin products, `ROW_NUMBER()` top product per category |
| **Operations** | `04_operations_analysis.sql` | Delivery delays vs estimate, delivery days by state, order status distribution, low review analysis |
| **Advanced** | `05_advanced_queries.sql` | Customer cohorts, 3-month moving average, Pareto analysis, `DENSE_RANK()` regional products, MoM customer growth |

Every query includes comments explaining the **business reason** for running it.

---

## 🛠️ Technologies Used

- **SQL** (PostgreSQL dialect)
- **Database Design**: Normalized schema (3NF), primary/foreign keys, CHECK constraints, GENERATED columns
- **Advanced SQL**: CTEs, window functions (`LAG`, `ROW_NUMBER`, `DENSE_RANK`, `RANK`, `SUM() OVER`), running totals, moving averages, cohort analysis, Pareto analysis
- **Performance**: Index design, `EXPLAIN ANALYZE` comparison
- **Python** (optional): pandas, numpy, matplotlib for further EDA

---

## 👤 Author

**Alireza** — Data Analyst / SQL Enthusiast

GitHub: [github.com/alirezz2030](https://github.com/alirezz2030)  
LinkedIn: [linkedin.com/in/narimannamjo](https://www.linkedin.com/in/narimannamjo)

---

## 🔗 Share

If you found this project useful, feel free to share it:

[![Share on LinkedIn](https://img.shields.io/badge/Share%20on-LinkedIn-blue?style=for-the-badge&logo=linkedin)](https://www.linkedin.com/shareArticle?mini=true&url=https://github.com/alirezz2030/sql-sales-analysis-2&title=SQL%20Sales%20Analysis%202&summary=An%20end-to-end%20SQL-based%20sales%20analysis%20portfolio%20project%20using%20the%20Brazilian%20Olist%20E-commerce%20dataset%20with%2020%20analytical%20queries.&source=https://github.com/alirezz2030)

---

## 📄 License

This project is open-source and available under the **MIT License**.
