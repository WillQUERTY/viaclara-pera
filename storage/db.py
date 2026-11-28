from __future__ import annotations

import hashlib
import re
import sqlite3
from contextlib import contextmanager
from datetime import date
from pathlib import Path

MIGRATIONS = Path(__file__).resolve().parents[1] / "database/migrations"


def connect(path: str | Path) -> sqlite3.Connection:
    if sqlite3.sqlite_version_info < (3, 37, 0):
        raise RuntimeError("SQLite >= 3.37 is required for STRICT tables")
    if str(path) != ":memory:":
        Path(path).parent.mkdir(parents=True, exist_ok=True)
    connection = sqlite3.connect(path, timeout=5, isolation_level=None)
    connection.row_factory = sqlite3.Row
    connection.execute("PRAGMA foreign_keys=ON")
    connection.execute("PRAGMA busy_timeout=5000")
    connection.execute("PRAGMA synchronous=FULL")
    if str(path) != ":memory:":
        connection.execute("PRAGMA journal_mode=WAL")
    if connection.execute("PRAGMA foreign_keys").fetchone()[0] != 1:
        connection.close()
        raise RuntimeError("Foreign key enforcement unavailable")
    return connection


@contextmanager
def transaction(connection):
    if connection.in_transaction:
        raise RuntimeError("Nested transactions must be explicit savepoints")
    connection.execute("BEGIN IMMEDIATE")
    try:
        yield connection
        connection.commit()
    except BaseException:
        connection.rollback()
        raise


def migrate(connection, directory: Path = MIGRATIONS):
    connection.execute("""CREATE TABLE IF NOT EXISTS schema_migration(
        version INTEGER PRIMARY KEY,
        filename TEXT NOT NULL,
        sha256 TEXT NOT NULL,
        applied_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
    ) STRICT""")
    files = sorted(directory.glob("[0-9][0-9][0-9]_*.sql"))
    if any(not re.fullmatch(r"[0-9]{3}_[a-z0-9_]+\.sql", file.name) for file in files):
        raise RuntimeError("Invalid migration filename")
    known_versions = {int(file.name[:3]) for file in files}
    if len(known_versions) != len(files):
        raise RuntimeError("Duplicate migration version")
    applied = {row["version"]: row for row in connection.execute("SELECT * FROM schema_migration")}
    if set(applied) - known_versions:
        raise RuntimeError("Database has migrations unknown to this application")
    for file in files:
        version = int(file.name[:3])
        payload = file.read_bytes()
        digest = hashlib.sha256(payload).hexdigest()
        if version in applied:
            if applied[version]["sha256"] != digest or applied[version]["filename"] != file.name:
                raise RuntimeError(f"Applied migration changed: {file.name}")
            continue
        # executescript commits pending transactions. Own the entire transaction here.
        if connection.in_transaction:
            raise RuntimeError("Migrations cannot run inside another transaction")
        statement = (
            "BEGIN IMMEDIATE;\n" + payload.decode("utf-8") +
            f"\nINSERT INTO schema_migration(version,filename,sha256) VALUES({version},'{file.name}','{digest}');\nCOMMIT;"
        )
        try:
            connection.executescript(statement)
        except BaseException:
            connection.rollback()
            raise


def tariff_references_on(connection, day: str):
    """Reviewed references only; never establishes complete route toll coverage."""
    if date.fromisoformat(day).isoformat() != day:
        raise ValueError("Expected ISO calendar date")
    return list(connection.execute("""
        SELECT * FROM current_approved_tariff_reference
        WHERE (scope_kind='review_date' AND reviewed_for_date=?)
           OR (scope_kind='effective_interval' AND effective_from<=?
               AND (effective_to_exclusive IS NULL OR ?<effective_to_exclusive))
        ORDER BY display_name, scheme_id, category_code
    """, (day, day, day)))
