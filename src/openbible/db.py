"""PostgreSQL connection helper for openbible_local."""

from __future__ import annotations
import os
from contextlib import contextmanager
from pathlib import Path
from typing import Iterator

import psycopg
from psycopg.rows import dict_row
from dotenv import load_dotenv

PROJECT_ROOT = Path(__file__).resolve().parents[2]
load_dotenv(PROJECT_ROOT / ".env")

DEFAULT_DB_URL = "postgresql://localhost/openbible_local"


def get_database_url() -> str:
    return os.environ.get("DATABASE_URL", DEFAULT_DB_URL)


@contextmanager
def get_conn(row_factory=dict_row) -> Iterator[psycopg.Connection]:
    conn = psycopg.connect(get_database_url(), row_factory=row_factory)
    try:
        yield conn
    finally:
        conn.close()
