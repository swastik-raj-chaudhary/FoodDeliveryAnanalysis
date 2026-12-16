"""Centralized configuration and path management for Food Delivery Analysis."""

from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path

try:
    from dotenv import load_dotenv as _load_dotenv
except ImportError:  # Fallback if notebook runs under a system kernel without python-dotenv
    def _load_dotenv(dotenv_path: Path) -> bool:
        for raw_line in dotenv_path.read_text(encoding="utf-8").splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, val = line.split("=", 1)
            os.environ.setdefault(key.strip(), val.strip().strip('"').strip("'"))
        return True

PROJECT_ROOT = Path(__file__).resolve().parent.parent
_ENV_PATH = PROJECT_ROOT / ".env"

if _ENV_PATH.exists():
    _load_dotenv(_ENV_PATH)

DATASET_DIR = PROJECT_ROOT / "dataset"
REPORTS_DIR = PROJECT_ROOT / "reports"
SCREENSHOTS_DIR = PROJECT_ROOT / "screenshots"
SQL_DIR = PROJECT_ROOT / "sql"

RAW_DATA_PATH = DATASET_DIR / "raw_data.csv"
CLEANED_DATA_PATH = DATASET_DIR / "cleaned_data.csv"
REJECTED_RECORDS_PATH = DATASET_DIR / "rejected_records.csv"
DATA_QUALITY_REPORT_CSV_PATH = DATASET_DIR / "data_quality_report.csv"


@dataclass(frozen=True)
class OracleConfig:
    """Oracle database connection settings loaded from environment variables."""

    user: str
    password: str
    dsn: str
    config_dir: str | None = None
    wallet_location: str | None = None
    wallet_password: str | None = None
    batch_size: int = 1000

    @classmethod
    def from_env(cls) -> "OracleConfig":
        """Load and validate Oracle credentials from environment variables."""
        user = os.getenv("ORACLE_USER", "").strip()
        password = os.getenv("ORACLE_PASSWORD", "").strip()
        dsn = os.getenv("ORACLE_DSN", "").strip()

        missing = [
            name
            for name, val in (
                ("ORACLE_USER", user),
                ("ORACLE_PASSWORD", password),
                ("ORACLE_DSN", dsn),
            )
            if not val
        ]
        if missing:
            raise EnvironmentError(
                f"Missing required Oracle environment variables: {', '.join(missing)}. "
                "Copy .env.example to .env and configure your credentials."
            )

        batch_size = int(os.getenv("BATCH_SIZE", "1000"))
        if batch_size <= 0:
            raise ValueError("BATCH_SIZE must be a positive integer.")

        return cls(
            user=user,
            password=password,
            dsn=dsn,
            config_dir=os.getenv("ORACLE_CONFIG_DIR") or None,
            wallet_location=os.getenv("ORACLE_WALLET_LOCATION") or None,
            wallet_password=os.getenv("ORACLE_WALLET_PASSWORD") or None,
            batch_size=batch_size,
        )
