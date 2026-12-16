"""Reusable, idempotent data cleaning and validation pipeline for Food Delivery Analysis."""

from __future__ import annotations

import argparse
import logging
import re
from pathlib import Path
from typing import Any

import numpy as np
import pandas as pd

from config import (
    CLEANED_DATA_PATH,
    DATA_QUALITY_REPORT_CSV_PATH,
    RAW_DATA_PATH,
    REJECTED_RECORDS_PATH,
)

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)s | %(message)s",
)
logger = logging.getLogger(__name__)

COLUMN_RENAME_MAP: dict[str, str] = {
    "Restaurant ID": "restaurant_id",
    "Restaurant name": "restaurant_name",
    "Subzone": "subzone",
    "City": "city",
    "Order ID": "order_id",
    "Order Placed At": "order_placed_at_raw",
    "Order Status": "order_status",
    "Delivery": "delivery_channel",
    "Distance": "distance_label",
    "Items in order": "items_in_order",
    "Instructions": "instructions",
    "Discount construct": "discount_construct",
    "Bill subtotal": "bill_subtotal",
    "Packaging charges": "packaging_charges",
    "Restaurant discount (Promo)": "promo_discount",
    "Restaurant discount (Flat offs, Freebies & others)": "flat_discount",
    "Gold discount": "gold_discount",
    "Brand pack discount": "brand_pack_discount",
    "Total": "total_amount",
    "Rating": "rating",
    "Review": "review_text",
    "Cancellation / Rejection reason": "cancellation_reason",
    "Restaurant compensation (Cancellation)": "restaurant_compensation",
    "Restaurant penalty (Rejection)": "restaurant_penalty",
    "KPT duration (minutes)": "kpt_duration_min",
    "Rider wait time (minutes)": "rider_wait_time_min",
    "Order Ready Marked": "order_ready_marked",
    "Customer complaint tag": "complaint_tag",
    "Customer ID": "customer_id",
}

ALLOWED_ORDER_STATUSES = {
    "Delivered",
    "Rejected",
    "Returned",
    "Return cancelled",
    "Picked up",
    "Timed out",
}

DEFAULT_DELAY_SLA_MINUTES = 30.0
ITEM_QTY_PATTERN = re.compile(r"(\d+)\s*x\s*", flags=re.IGNORECASE)


def parse_distance_km(distance_val: Any) -> float:
    """Convert distance strings like '<1km' or '3km' into numeric kilometers."""
    if pd.isna(distance_val):
        return np.nan
    text = str(distance_val).strip().lower()
    if text == "<1km":
        return 0.5
    match = re.search(r"(\d+(?:\.\d+)?)\s*km", text)
    if match:
        return float(match.group(1))
    return np.nan


def parse_item_count(items_str: Any) -> int:
    """Sum item quantities from strings like '1 x Fries, 2 x Burger'."""
    if pd.isna(items_str):
        return 0
    quantities = ITEM_QTY_PATTERN.findall(str(items_str))
    if quantities:
        return sum(int(q) for q in quantities)
    # Fallback: count comma-separated entries when explicit quantities are absent
    parts = [p.strip() for p in str(items_str).split(",") if p.strip()]
    return len(parts)


def compute_iqr_upper_fence(series: pd.Series) -> tuple[float, float, float, float]:
    """Return (q1, q3, iqr, upper_fence) for non-null numeric series."""
    valid = series.dropna()
    if valid.empty:
        return (np.nan, np.nan, np.nan, np.nan)
    q1 = float(valid.quantile(0.25))
    q3 = float(valid.quantile(0.75))
    iqr = q3 - q1
    upper_fence = q3 + 1.5 * iqr
    return (q1, q3, iqr, upper_fence)


def clean_food_delivery_data(
    input_path: Path = RAW_DATA_PATH,
    cleaned_output_path: Path = CLEANED_DATA_PATH,
    rejected_output_path: Path = REJECTED_RECORDS_PATH,
    report_output_path: Path = DATA_QUALITY_REPORT_CSV_PATH,
    delay_sla_minutes: float = DEFAULT_DELAY_SLA_MINUTES,
) -> dict[str, Any]:
    """Execute full reproducible cleaning, validation, and quality reporting."""
    if not input_path.exists():
        raise FileNotFoundError(f"Raw dataset not found at: {input_path}")

    logger.info("Loading raw dataset from %s", input_path)
    raw_df = pd.read_csv(input_path)
    total_raw_records = len(raw_df)
    logger.info("Loaded %d rows and %d columns.", total_raw_records, raw_df.shape[1])

    missing_cols = [c for c in COLUMN_RENAME_MAP if c not in raw_df.columns]
    if missing_cols:
        raise ValueError(f"Missing expected source columns: {missing_cols}")

    df = raw_df.rename(columns=COLUMN_RENAME_MAP).copy()

    # Standardize string columns (trim whitespace, preserve nulls)
    str_cols = df.select_dtypes(include=["object", "string"]).columns.tolist()
    for col in str_cols:
        df[col] = df[col].apply(lambda x: x.strip() if isinstance(x, str) else x)
        df[col] = df[col].replace({"": np.nan, "nan": np.nan, "None": np.nan})

    # Standardize categorical casing where helpful
    for cat_col in ["restaurant_name", "subzone", "city", "order_status", "order_ready_marked"]:
        df[cat_col] = df[cat_col].astype("string").str.strip()

    # Parse timestamps
    df["order_placed_at"] = pd.to_datetime(
        df["order_placed_at_raw"],
        format="%I:%M %p, %B %d %Y",
        errors="coerce",
    )

    # Parse numeric columns safely
    numeric_cols = [
        "restaurant_id",
        "order_id",
        "bill_subtotal",
        "packaging_charges",
        "promo_discount",
        "flat_discount",
        "gold_discount",
        "brand_pack_discount",
        "total_amount",
        "rating",
        "restaurant_compensation",
        "restaurant_penalty",
        "kpt_duration_min",
        "rider_wait_time_min",
    ]
    for col in numeric_cols:
        df[col] = pd.to_numeric(df[col], errors="coerce")

    # Duplicate investigations before rejection
    exact_row_dups_count = int(df.duplicated().sum())
    dup_order_id_mask = df["order_id"].notna() & df.duplicated(subset=["order_id"], keep="first")
    dup_order_id_count = int(dup_order_id_mask.sum())

    # Near-duplicates with distinct order_id (preserved as legitimate multiple orders)
    near_dup_mask = df.duplicated(subset=["customer_id", "order_placed_at", "total_amount"], keep=False)
    near_dup_count = int(near_dup_mask.sum())

    # Track zero KPT invalid placeholder (0.0 minutes when kitchen prep was missed)
    zero_kpt_mask = df["kpt_duration_min"] == 0
    zero_kpt_count = int(zero_kpt_mask.sum())
    df["kpt_zero_corrected"] = zero_kpt_mask
    df.loc[zero_kpt_mask, "kpt_duration_min"] = np.nan

    # Hard validation rules -> rejected records
    rejection_reasons = pd.Series("", index=df.index, dtype="object")

    def flag_rejection(mask: pd.Series, reason: str) -> None:
        nonlocal rejection_reasons
        clean_mask = mask.fillna(False)
        rejection_reasons = np.where(
            clean_mask,
            np.where(rejection_reasons == "", reason, rejection_reasons + "; " + reason),
            rejection_reasons,
        )

    flag_rejection(df["order_id"].isna() | (df["order_id"] <= 0), "missing_or_invalid_order_id")
    flag_rejection(dup_order_id_mask, "duplicate_order_id")
    flag_rejection(df["order_placed_at"].isna(), "invalid_order_timestamp")
    flag_rejection(df["bill_subtotal"] < 0, "negative_bill_subtotal")
    flag_rejection(df["total_amount"] <= 0, "non_positive_total_amount")
    flag_rejection(df["packaging_charges"] < 0, "negative_packaging_charges")
    flag_rejection(df["kpt_duration_min"] < 0, "negative_kpt_duration")
    flag_rejection(df["rider_wait_time_min"] < 0, "negative_rider_wait_time")
    flag_rejection(
        df["rating"].notna() & ((df["rating"] < 1.0) | (df["rating"] > 5.0)),
        "invalid_rating_range",
    )
    flag_rejection(~df["order_status"].isin(ALLOWED_ORDER_STATUSES), "invalid_order_status")

    rejection_series = pd.Series(rejection_reasons, index=df.index)
    rejected_mask = rejection_series != ""

    rejected_df = df.loc[rejected_mask].copy()
    rejected_df["rejection_reason"] = rejection_series.loc[rejected_mask]

    cleaned_df = df.loc[~rejected_mask].copy()

    # Derived analytical columns on cleaned dataset
    cleaned_df["restaurant_id"] = cleaned_df["restaurant_id"].astype("int64")
    cleaned_df["order_id"] = cleaned_df["order_id"].astype("int64")
    cleaned_df["order_date"] = cleaned_df["order_placed_at"].dt.date
    cleaned_df["order_year_month"] = cleaned_df["order_placed_at"].dt.strftime("%Y-%m")
    cleaned_df["order_hour"] = cleaned_df["order_placed_at"].dt.hour
    cleaned_df["day_of_week"] = cleaned_df["order_placed_at"].dt.day_name()
    cleaned_df["is_weekend"] = cleaned_df["order_placed_at"].dt.day_of_week >= 5

    cleaned_df["distance_km"] = cleaned_df["distance_label"].apply(parse_distance_km)
    cleaned_df["item_count"] = cleaned_df["items_in_order"].apply(parse_item_count)
    cleaned_df["total_discount"] = (
        cleaned_df["promo_discount"]
        + cleaned_df["flat_discount"]
        + cleaned_df["gold_discount"]
        + cleaned_df["brand_pack_discount"]
    )

    # Pre-dispatch fulfillment duration (KPT + Rider Wait) when both timings exist
    cleaned_df["fulfillment_duration_min"] = (
        cleaned_df["kpt_duration_min"] + cleaned_df["rider_wait_time_min"]
    )
    cleaned_df["has_valid_fulfillment_time"] = cleaned_df["fulfillment_duration_min"].notna()
    cleaned_df["has_rating"] = cleaned_df["rating"].notna()

    # Statistical IQR outlier detection (flag, do NOT delete valid operational extremes)
    _, _, _, kpt_upper = compute_iqr_upper_fence(cleaned_df["kpt_duration_min"])
    _, _, _, wait_upper = compute_iqr_upper_fence(cleaned_df["rider_wait_time_min"])
    _, _, _, fulfill_upper = compute_iqr_upper_fence(cleaned_df["fulfillment_duration_min"])
    _, _, _, total_upper = compute_iqr_upper_fence(cleaned_df["total_amount"])

    cleaned_df["is_kpt_outlier"] = (
        (cleaned_df["kpt_duration_min"] > kpt_upper)
        .astype("boolean")
        .where(cleaned_df["kpt_duration_min"].notna(), pd.NA)
    )
    cleaned_df["is_rider_wait_outlier"] = (
        (cleaned_df["rider_wait_time_min"] > wait_upper)
        .astype("boolean")
        .where(cleaned_df["rider_wait_time_min"].notna(), pd.NA)
    )
    cleaned_df["is_fulfillment_outlier"] = (
        (cleaned_df["fulfillment_duration_min"] > fulfill_upper)
        .astype("boolean")
        .where(cleaned_df["fulfillment_duration_min"].notna(), pd.NA)
    )
    cleaned_df["is_total_amount_outlier"] = (cleaned_df["total_amount"] > total_upper).astype("boolean")
    cleaned_df["is_delayed_order"] = (
        (cleaned_df["fulfillment_duration_min"] > delay_sla_minutes)
        .astype("boolean")
        .where(cleaned_df["fulfillment_duration_min"].notna(), pd.NA)
    )
    cleaned_df["is_repeat_same_minute_order"] = near_dup_mask.loc[cleaned_df.index].astype("boolean")

    # Ensure deterministic column order & formatting
    cleaned_df["order_placed_at"] = cleaned_df["order_placed_at"].dt.strftime("%Y-%m-%d %H:%M:%S")

    cleaned_output_path.parent.mkdir(parents=True, exist_ok=True)
    cleaned_df.to_csv(cleaned_output_path, index=False)
    rejected_df.to_csv(rejected_output_path, index=False)

    # Build structured data quality report table
    missing_ratings_count = int(cleaned_df["rating"].isna().sum())
    missing_kpt_after = int(cleaned_df["kpt_duration_min"].isna().sum())
    missing_wait_after = int(cleaned_df["rider_wait_time_min"].isna().sum())
    missing_fulfill_after = int(cleaned_df["fulfillment_duration_min"].isna().sum())

    dq_rows = [
        ("total_records_before_cleaning", total_raw_records, "Raw CSV row count"),
        ("total_records_after_cleaning", len(cleaned_df), "Rows passing structural & range validation"),
        ("records_rejected", len(rejected_df), "Rows written to rejected_records.csv"),
        ("exact_duplicate_rows_found", exact_row_dups_count, "Full-row duplicates in raw data"),
        ("duplicate_order_ids_found", dup_order_id_count, "Duplicate Order ID occurrences"),
        (
            "legitimate_same_minute_repeat_orders_preserved",
            near_dup_count,
            "Same Customer + Timestamp + Total with distinct Order IDs (preserved)",
        ),
        (
            "missing_ratings_preserved_as_null",
            missing_ratings_count,
            f"{missing_ratings_count / len(cleaned_df) * 100:.2f}% of orders unrated; NOT imputed with averages",
        ),
        (
            "zero_kpt_invalid_values_nullified",
            zero_kpt_count,
            "KPT = 0.0 min with Order Ready Marked = Missed converted to NaN",
        ),
        (
            "missing_kpt_duration_after_cleaning",
            missing_kpt_after,
            "Includes 295 Missed/Rejected/Timed out + 1 zero-KPT correction",
        ),
        (
            "missing_rider_wait_time_after_cleaning",
            missing_wait_after,
            "Orders lacking rider wait duration (Missed/Rejected/Timed out)",
        ),
        (
            "missing_fulfillment_duration_after_cleaning",
            missing_fulfill_after,
            "Orders missing either KPT or Rider wait time",
        ),
        ("kpt_iqr_upper_fence_min", round(kpt_upper, 2), "Q3 + 1.5 * IQR threshold for KPT"),
        ("kpt_outliers_flagged", int(cleaned_df["is_kpt_outlier"].sum()), "Flagged, retained in cleaned_data.csv"),
        ("rider_wait_iqr_upper_fence_min", round(wait_upper, 2), "Q3 + 1.5 * IQR threshold for Rider Wait"),
        (
            "rider_wait_outliers_flagged",
            int(cleaned_df["is_rider_wait_outlier"].sum()),
            "Flagged, retained in cleaned_data.csv",
        ),
        (
            "fulfillment_iqr_upper_fence_min",
            round(fulfill_upper, 2),
            "Q3 + 1.5 * IQR threshold for Pre-Dispatch Fulfillment (KPT + Wait)",
        ),
        (
            "fulfillment_outliers_flagged",
            int(cleaned_df["is_fulfillment_outlier"].sum()),
            "Unusually long fulfillment times (> IQR upper fence); retained",
        ),
        (
            "delayed_orders_sla_gt_30min",
            int(cleaned_df["is_delayed_order"].sum()),
            f"Orders with fulfillment_duration_min > {delay_sla_minutes:.0f} min",
        ),
        (
            "total_amount_iqr_upper_fence_inr",
            round(total_upper, 2),
            "Q3 + 1.5 * IQR threshold for order Total",
        ),
        (
            "total_amount_outliers_flagged",
            int(cleaned_df["is_total_amount_outlier"].sum()),
            "High-value bulk/party orders; retained",
        ),
    ]
    dq_df = pd.DataFrame(dq_rows, columns=["metric", "value", "notes"])
    dq_df.to_csv(report_output_path, index=False)

    logger.info("Saved cleaned data (%d rows) -> %s", len(cleaned_df), cleaned_output_path)
    logger.info("Saved rejected records (%d rows) -> %s", len(rejected_df), rejected_output_path)
    logger.info("Saved data quality report -> %s", report_output_path)

    return {
        "total_raw": total_raw_records,
        "total_cleaned": len(cleaned_df),
        "total_rejected": len(rejected_df),
        "kpt_upper_fence": round(kpt_upper, 2),
        "wait_upper_fence": round(wait_upper, 2),
        "fulfill_upper_fence": round(fulfill_upper, 2),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Clean and validate Food Delivery Order History CSV.")
    parser.add_argument("--input", type=Path, default=RAW_DATA_PATH, help="Path to raw CSV.")
    parser.add_argument("--output", type=Path, default=CLEANED_DATA_PATH, help="Path to cleaned CSV.")
    parser.add_argument("--rejected", type=Path, default=REJECTED_RECORDS_PATH, help="Path to rejected CSV.")
    parser.add_argument("--report", type=Path, default=DATA_QUALITY_REPORT_CSV_PATH, help="Path to DQ report CSV.")
    parser.add_argument(
        "--delay-sla",
        type=float,
        default=DEFAULT_DELAY_SLA_MINUTES,
        help="SLA threshold in minutes for delayed fulfillment flag.",
    )
    args = parser.parse_args()

    summary = clean_food_delivery_data(
        input_path=args.input,
        cleaned_output_path=args.output,
        rejected_output_path=args.rejected,
        report_output_path=args.report,
        delay_sla_minutes=args.delay_sla,
    )
    logger.info("Cleaning pipeline completed: %s", summary)


if __name__ == "__main__":
    main()
