"""Load cleaned food delivery data into normalized Oracle Database tables."""

from __future__ import annotations

import argparse
import logging
from datetime import datetime
from pathlib import Path
from typing import Any

import oracledb
import pandas as pd

from config import CLEANED_DATA_PATH, OracleConfig

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)s | %(message)s",
)
logger = logging.getLogger(__name__)


def _to_none_if_na(val: Any) -> Any:
    """Convert pandas NA/NaN values into Python None for Oracle bind variables."""
    return None if pd.isna(val) else val


def _to_nullable_int_flag(val: Any) -> int | None:
    """Convert boolean/float flag to Oracle NUMBER(1) (1, 0, or None)."""
    if pd.isna(val):
        return None
    return 1 if bool(val) else 0


def _to_nullable_float(val: Any) -> float | None:
    """Convert value to Python float or None."""
    if pd.isna(val):
        return None
    return float(val)


def _to_nullable_str(val: Any, max_len: int | None = None) -> str | None:
    """Convert value to trimmed string or None, respecting column VARCHAR2 bounds."""
    if pd.isna(val):
        return None
    text = str(val).strip()
    if not text:
        return None
    return text[:max_len] if max_len else text


def prepare_normalized_payloads(csv_path: Path) -> dict[str, list[tuple[Any, ...]]]:
    """Read cleaned_data.csv and build normalized row tuples for all 4 Oracle tables."""
    if not csv_path.exists():
        raise FileNotFoundError(f"Cleaned dataset not found at: {csv_path}")

    df = pd.read_csv(csv_path)
    df["order_placed_at_dt"] = pd.to_datetime(df["order_placed_at"], format="%Y-%m-%d %H:%M:%S")

    # 1. RESTAURANTS (primary_subzone determined by most frequent order subzone per restaurant_id)
    rest_df = (
        df.groupby(["restaurant_id", "restaurant_name", "city"])["subzone"]
        .agg(lambda s: s.mode().iloc[0])
        .reset_index()
    )
    restaurants_rows = [
        (
            int(row.restaurant_id),
            str(row.restaurant_name),
            str(row.subzone),
            str(row.city),
        )
        for row in rest_df.itertuples(index=False)
    ]

    # 2. CUSTOMERS
    cust_df = (
        df.groupby("customer_id")["order_placed_at_dt"]
        .min()
        .reset_index(name="first_seen_at")
    )
    customers_rows = [
        (str(row.customer_id), row.first_seen_at.to_pydatetime())
        for row in cust_df.itertuples(index=False)
    ]

    # 3. ORDERS
    orders_rows: list[tuple[Any, ...]] = []
    for row in df.itertuples(index=False):
        orders_rows.append(
            (
                int(row.order_id),
                int(row.restaurant_id),
                str(row.customer_id),
                str(row.subzone),
                row.order_placed_at_dt.to_pydatetime(),
                str(row.order_status),
                str(row.delivery_channel),
                str(row.distance_label),
                _to_nullable_float(row.distance_km),
                _to_nullable_str(row.items_in_order, 4000),
                int(row.item_count),
                _to_nullable_str(row.instructions, 2000),
                _to_nullable_str(row.discount_construct, 255),
                float(row.bill_subtotal),
                float(row.packaging_charges),
                float(row.promo_discount),
                float(row.flat_discount),
                float(row.gold_discount),
                float(row.brand_pack_discount),
                float(row.total_discount),
                float(row.total_amount),
                _to_nullable_float(row.kpt_duration_min),
                _to_nullable_float(row.rider_wait_time_min),
                _to_nullable_float(row.fulfillment_duration_min),
                str(row.order_ready_marked),
                _to_nullable_str(row.cancellation_reason, 150),
                _to_nullable_float(row.restaurant_compensation),
                _to_nullable_float(row.restaurant_penalty),
                1 if bool(row.kpt_zero_corrected) else 0,
                _to_nullable_int_flag(row.is_kpt_outlier),
                _to_nullable_int_flag(row.is_rider_wait_outlier),
                _to_nullable_int_flag(row.is_fulfillment_outlier),
                1 if bool(row.is_total_amount_outlier) else 0,
                _to_nullable_int_flag(row.is_delayed_order),
                1 if bool(row.is_repeat_same_minute_order) else 0,
            )
        )

    # 4. RATINGS (only orders with rating, review_text, or complaint_tag)
    feedback_mask = (
        df["rating"].notna()
        | df["review_text"].notna()
        | df["complaint_tag"].notna()
    )
    ratings_df = df.loc[feedback_mask]
    ratings_rows = [
        (
            int(row.order_id),
            _to_nullable_float(row.rating),
            _to_nullable_str(row.review_text, 4000),
            _to_nullable_str(row.complaint_tag, 200),
        )
        for row in ratings_df.itertuples(index=False)
    ]

    return {
        "RESTAURANTS": restaurants_rows,
        "CUSTOMERS": customers_rows,
        "ORDERS": orders_rows,
        "RATINGS": ratings_rows,
    }


def _fetch_existing_keys(cursor: oracledb.Cursor, query: str) -> set[Any]:
    """Fetch existing primary/unique keys to make batch loads idempotent."""
    cursor.execute(query)
    return {row[0] for row in cursor.fetchall()}


def _batch_insert(
    cursor: oracledb.Cursor,
    sql: str,
    rows: list[tuple[Any, ...]],
    batch_size: int,
    table_name: str,
) -> int:
    """Insert rows in fixed batches and return number of rows inserted."""
    if not rows:
        logger.info("%s: 0 new rows to insert.", table_name)
        return 0

    inserted = 0
    for start in range(0, len(rows), batch_size):
        chunk = rows[start : start + batch_size]
        cursor.executemany(sql, chunk)
        inserted += len(chunk)
    logger.info("%s: inserted %d rows.", table_name, inserted)
    return inserted


def connect_oracle(cfg: OracleConfig) -> oracledb.Connection:
    """Establish an Oracle connection in Thin mode (or mTLS wallet if configured)."""
    connect_kwargs: dict[str, Any] = {
        "user": cfg.user,
        "password": cfg.password,
        "dsn": cfg.dsn,
    }
    if cfg.config_dir:
        connect_kwargs["config_dir"] = cfg.config_dir
    if cfg.wallet_location:
        connect_kwargs["wallet_location"] = cfg.wallet_location
    if cfg.wallet_password:
        connect_kwargs["wallet_password"] = cfg.wallet_password

    return oracledb.connect(**connect_kwargs)


def load_to_oracle(csv_path: Path = CLEANED_DATA_PATH, dry_run: bool = False) -> None:
    """Load normalized payloads into Oracle Database with rollback & count verification."""
    payloads = prepare_normalized_payloads(csv_path)
    logger.info(
        "Prepared payloads | RESTAURANTS=%d, CUSTOMERS=%d, ORDERS=%d, RATINGS=%d",
        len(payloads["RESTAURANTS"]),
        len(payloads["CUSTOMERS"]),
        len(payloads["ORDERS"]),
        len(payloads["RATINGS"]),
    )

    if dry_run:
        logger.info("Dry run enabled: skipping Oracle connection and database writes.")
        return

    cfg = OracleConfig.from_env()
    logger.info("Connecting to Oracle DSN=%s as user=%s", cfg.dsn, cfg.user)

    with connect_oracle(cfg) as conn:
        try:
            with conn.cursor() as cursor:
                existing_restaurants = _fetch_existing_keys(
                    cursor, "SELECT restaurant_id FROM RESTAURANTS"
                )
                existing_customers = _fetch_existing_keys(
                    cursor, "SELECT customer_id FROM CUSTOMERS"
                )
                existing_orders = _fetch_existing_keys(
                    cursor, "SELECT order_id FROM ORDERS"
                )
                existing_ratings = _fetch_existing_keys(
                    cursor, "SELECT order_id FROM RATINGS"
                )

                new_restaurants = [
                    r for r in payloads["RESTAURANTS"] if r[0] not in existing_restaurants
                ]
                new_customers = [
                    c for c in payloads["CUSTOMERS"] if c[0] not in existing_customers
                ]
                new_orders = [
                    o for o in payloads["ORDERS"] if o[0] not in existing_orders
                ]
                new_ratings = [
                    rt for rt in payloads["RATINGS"] if rt[0] not in existing_ratings
                ]

                _batch_insert(
                    cursor,
                    """
                    INSERT INTO RESTAURANTS (restaurant_id, restaurant_name, primary_subzone, city)
                    VALUES (:1, :2, :3, :4)
                    """,
                    new_restaurants,
                    cfg.batch_size,
                    "RESTAURANTS",
                )
                _batch_insert(
                    cursor,
                    """
                    INSERT INTO CUSTOMERS (customer_id, first_seen_at)
                    VALUES (:1, :2)
                    """,
                    new_customers,
                    cfg.batch_size,
                    "CUSTOMERS",
                )
                _batch_insert(
                    cursor,
                    """
                    INSERT INTO ORDERS (
                        order_id, restaurant_id, customer_id, subzone, order_placed_at,
                        order_status, delivery_channel, distance_label, distance_km,
                        items_in_order, item_count, instructions, discount_construct,
                        bill_subtotal, packaging_charges, promo_discount, flat_discount,
                        gold_discount, brand_pack_discount, total_discount, total_amount,
                        kpt_duration_min, rider_wait_time_min, fulfillment_duration_min,
                        order_ready_marked, cancellation_reason, restaurant_compensation,
                        restaurant_penalty, kpt_zero_corrected, is_kpt_outlier,
                        is_rider_wait_outlier, is_fulfillment_outlier, is_total_amount_outlier,
                        is_delayed_order, is_repeat_same_minute_order
                    ) VALUES (
                        :1, :2, :3, :4, :5,
                        :6, :7, :8, :9,
                        :10, :11, :12, :13,
                        :14, :15, :16, :17,
                        :18, :19, :20, :21,
                        :22, :23, :24,
                        :25, :26, :27,
                        :28, :29, :30,
                        :31, :32, :33,
                        :34, :35
                    )
                    """,
                    new_orders,
                    cfg.batch_size,
                    "ORDERS",
                )
                _batch_insert(
                    cursor,
                    """
                    INSERT INTO RATINGS (order_id, rating, review_text, complaint_tag)
                    VALUES (:1, :2, :3, :4)
                    """,
                    new_ratings,
                    cfg.batch_size,
                    "RATINGS",
                )

            conn.commit()
            logger.info("Transaction committed successfully.")

            # Post-load verification
            with conn.cursor() as cursor:
                for table_name in ("RESTAURANTS", "CUSTOMERS", "ORDERS", "RATINGS"):
                    cursor.execute(f"SELECT COUNT(*) FROM {table_name}")
                    db_count = cursor.fetchone()[0]
                    logger.info("Verification | %-12s DB rows = %d", table_name, db_count)

        except Exception as exc:
            conn.rollback()
            logger.exception("Oracle load failed; transaction rolled back: %s", exc)
            raise


def main() -> None:
    parser = argparse.ArgumentParser(description="Load cleaned Food Delivery data to Oracle.")
    parser.add_argument(
        "--csv",
        type=Path,
        default=CLEANED_DATA_PATH,
        help="Path to cleaned_data.csv",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Validate data conversions and payload counts without connecting to Oracle.",
    )
    args = parser.parse_args()
    load_to_oracle(csv_path=args.csv, dry_run=args.dry_run)


if __name__ == "__main__":
    main()
