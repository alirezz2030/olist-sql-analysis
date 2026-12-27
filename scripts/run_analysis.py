#!/usr/bin/env python3
"""Load the Olist dataset into PostgreSQL and execute every SQL file.

What it does, in order:
  1. runs schema.sql (drops and recreates all nine tables)
  2. verifies the nine raw CSV files exist in --data-dir (default data/raw)
  3. loads all nine CSVs with COPY
  4. runs views/sales_reporting_view.sql
  5. runs every queries/*.sql file in sorted order
  6. optionally runs performance/index_comparison.sql (--include-performance)
  7. writes each result set to results/<file>_<nn>.csv and a manifest to
     results/verification.md

Get the data first with:
    python scripts/download_data.py

Then run against a PostgreSQL database where recreating these nine tables is safe:
    PGHOST=localhost PGPORT=5432 PGUSER=postgres PGPASSWORD=... PGDATABASE=postgres \
        python scripts/run_analysis.py --include-performance

On Windows PowerShell set the variables with $env:PGHOST = "localhost" etc.
"""
from __future__ import annotations

import argparse
import csv
import os
import re
import sys
import time
from pathlib import Path

import psycopg2

ROOT = Path(__file__).resolve().parent.parent

# Load order respects foreign keys. Column names follow schema.sql; COPY maps
# CSV fields by position, so source header spellings such as "lenght" are fine.
DATA_FILES = [
    (
        "customers",
        "olist_customers_dataset.csv",
        ["customer_id", "customer_unique_id", "customer_zip_code_prefix", "customer_city", "customer_state"],
    ),
    (
        "sellers",
        "olist_sellers_dataset.csv",
        ["seller_id", "seller_zip_code_prefix", "seller_city", "seller_state"],
    ),
    (
        "products",
        "olist_products_dataset.csv",
        [
            "product_id", "product_category_name", "product_name_length",
            "product_description_length", "product_photos_qty", "product_weight_g",
            "product_length_cm", "product_height_cm", "product_width_cm",
        ],
    ),
    (
        "product_category_name_translation",
        "product_category_name_translation.csv",
        ["product_category_name", "product_category_name_english"],
    ),
    (
        "geolocation",
        "olist_geolocation_dataset.csv",
        [
            "geolocation_zip_code_prefix", "geolocation_lat", "geolocation_lng",
            "geolocation_city", "geolocation_state",
        ],
    ),
    (
        "orders",
        "olist_orders_dataset.csv",
        [
            "order_id", "customer_id", "order_status", "order_purchase_timestamp",
            "order_approved_at", "order_delivered_carrier_date",
            "order_delivered_customer_date", "order_estimated_delivery_date",
        ],
    ),
    (
        "order_items",
        "olist_order_items_dataset.csv",
        ["order_id", "order_item_id", "product_id", "seller_id", "shipping_limit_date", "price", "freight_value"],
    ),
    (
        "order_payments",
        "olist_order_payments_dataset.csv",
        ["order_id", "payment_sequential", "payment_type", "payment_installments", "payment_value"],
    ),
    (
        "order_reviews",
        "olist_order_reviews_dataset.csv",
        [
            "review_id", "order_id", "review_score", "review_comment_title",
            "review_comment_message", "review_creation_date", "review_answer_timestamp",
        ],
    ),
]


def strip_comments(sql: str) -> str:
    sql = re.sub(r"/\*.*?\*/", " ", sql, flags=re.S)
    return re.sub(r"--[^\n]*", "", sql)


def split_statements(sql: str) -> list[str]:
    """Split a SQL script into statements, preserving comments for labels."""
    statements: list[str] = []
    buf: list[str] = []
    i = 0
    n = len(sql)
    in_single = False
    in_line_comment = False
    in_block_comment = False
    while i < n:
        ch = sql[i]
        nxt = sql[i + 1] if i + 1 < n else ""
        if in_line_comment:
            buf.append(ch)
            if ch == "\n":
                in_line_comment = False
            i += 1
            continue
        if in_block_comment:
            buf.append(ch)
            if ch == "*" and nxt == "/":
                buf.append(nxt)
                in_block_comment = False
                i += 2
            else:
                i += 1
            continue
        if in_single:
            buf.append(ch)
            if ch == "'":
                if nxt == "'":
                    buf.append(nxt)
                    i += 2
                    continue
                in_single = False
            i += 1
            continue
        if ch == "-" and nxt == "-":
            in_line_comment = True
            buf.append(ch)
            buf.append(nxt)
            i += 2
            continue
        if ch == "/" and nxt == "*":
            in_block_comment = True
            buf.append(ch)
            buf.append(nxt)
            i += 2
            continue
        if ch == "'":
            in_single = True
            buf.append(ch)
            i += 1
            continue
        if ch == ";":
            stmt = "".join(buf).strip()
            if strip_comments(stmt).strip():
                statements.append(stmt)
            buf = []
            i += 1
            continue
        buf.append(ch)
        i += 1
    tail = "".join(buf).strip()
    if tail and strip_comments(tail).strip():
        statements.append(tail)
    return statements


def statement_label(statement: str, fallback: str) -> str:
    """Use a leading `-- description` comment as a readable label."""
    for line in statement.splitlines():
        line = line.strip()
        if not line:
            continue
        if line.startswith("--"):
            text = line[2:].strip()
            if text and not set(text) <= {"=", "-"}:
                return text
            continue
        break
    return fallback


def write_csv(path: Path, headers, rows) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as fh:
        writer = csv.writer(fh)
        writer.writerow(headers)
        for row in rows:
            writer.writerow(["" if v is None else v for v in row])


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", default=str(ROOT / "data" / "raw"))
    parser.add_argument("--results-dir", default=str(ROOT / "results"))
    parser.add_argument("--include-performance", action="store_true",
                        help="also execute performance/index_comparison.sql")
    parser.add_argument("--only", nargs="*", help="limit execution to these SQL files (still reloads data)")
    args = parser.parse_args()

    data_dir = Path(args.data_dir)
    missing = [csv_name for _, csv_name, _ in DATA_FILES if not (data_dir / csv_name).is_file()]
    if missing:
        print("Missing raw data files in " + str(data_dir) + ":", file=sys.stderr)
        for name in missing:
            print("  - " + name, file=sys.stderr)
        print("Run `python scripts/download_data.py` first.", file=sys.stderr)
        return 2

    conn = psycopg2.connect(
        host=os.environ.get("PGHOST", "localhost"),
        port=int(os.environ.get("PGPORT", "5432")),
        user=os.environ.get("PGUSER", "postgres"),
        password=os.environ.get("PGPASSWORD", ""),
        dbname=os.environ.get("PGDATABASE", "postgres"),
    )
    conn.autocommit = True
    cur = conn.cursor()
    # Keep plans deterministic and avoid parallel-worker variance in local runs.
    cur.execute("SET max_parallel_workers_per_gather = 0")

    t0 = time.time()
    print("==> Applying schema.sql")
    for stmt in split_statements((ROOT / "schema.sql").read_text(encoding="utf-8")):
        cur.execute(stmt)

    print("==> Loading Olist CSVs")
    counts: dict[str, int] = {}
    for table, csv_name, columns in DATA_FILES:
        start = time.time()
        with (data_dir / csv_name).open("r", encoding="utf-8", newline="") as fh:
            cur.copy_expert(
                f"COPY {table} ({', '.join(columns)}) FROM STDIN WITH (FORMAT csv, HEADER true)",
                fh,
            )
        cur.execute(f"SELECT COUNT(*) FROM {table}")
        counts[table] = cur.fetchone()[0]
        print(f"    {table:<32} {counts[table]:>9,} rows  ({time.time() - start:.1f}s)")
    print(f"    load finished in {time.time() - t0:.1f}s")
    print("==> Analyzing tables (planner statistics)")
    for table, _, _ in DATA_FILES:
        cur.execute(f"ANALYZE {table}")

    results_dir = Path(args.results_dir)
    results_dir.mkdir(parents=True, exist_ok=True)
    manifest_lines: list[str] = []
    total_statements = 0

    if args.only:
        files = [Path(p) for p in args.only]
    else:
        files = [ROOT / "views" / "sales_reporting_view.sql"] + sorted((ROOT / "queries").glob("*.sql"))
        if args.include_performance:
            files.append(ROOT / "performance" / "index_comparison.sql")

    for f in files:
        rel = f.resolve().relative_to(ROOT).as_posix()
        statements = split_statements(f.read_text(encoding="utf-8"))
        print(f"==> {rel} ({len(statements)} statements)")
        for idx, stmt in enumerate(statements, start=1):
            label = statement_label(stmt, f"{f.stem} #{idx}")
            try:
                cur.execute(stmt)
            except Exception:
                print(f"    FAILED at statement {idx}: {label}", file=sys.stderr)
                print(stmt[:1000], file=sys.stderr)
                raise
            total_statements += 1
            if cur.description is None:
                manifest_lines.append(f"| `{rel}` | {idx} | {label.replace('|', '/')} | DDL | — |")
                print(f"    [{idx}] {label} -> DDL applied")
                continue
            headers = [d[0] for d in cur.description]
            rows = cur.fetchall()
            out_name = f"{f.stem}_{idx:02d}.csv"
            write_csv(results_dir / out_name, headers, rows)
            manifest_lines.append(f"| `{rel}` | {idx} | {label.replace('|', '/')} | {len(rows)} | `{out_name}` |")
            print(f"    [{idx}] {label} -> {len(rows)} rows")

    cur.execute("SELECT version()")
    version = cur.fetchone()[0]
    summary = [
        "# Verification Summary",
        "",
        "Generated by `scripts/run_analysis.py` against a live PostgreSQL database",
        "loaded with the nine canonical Olist CSVs (size + SHA-256 verified by",
        "`scripts/download_data.py`). Every statement listed below executed without error.",
        "",
        f"- Database engine: {version}",
        f"- Statements executed successfully: {total_statements}",
        "- Loaded row counts: " + ", ".join(f"`{t}`={n:,}" for t, n in counts.items()),
        "- Note: timings inside any `EXPLAIN ANALYZE` output are machine-dependent; result values are deterministic for this dataset.",
        "",
        "## Executed statements",
        "",
        "| File | # | Statement | Rows / type | Output |",
        "|---|---:|---|---:|---|",
        *manifest_lines,
        "",
        "Each CSV in this directory is the unedited result set returned by the query.",
        "",
    ]
    (results_dir / "verification.md").write_text("\n".join(summary), encoding="utf-8")
    print(f"\nAll {total_statements} statements succeeded. Results written to {results_dir}")
    cur.close()
    conn.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
