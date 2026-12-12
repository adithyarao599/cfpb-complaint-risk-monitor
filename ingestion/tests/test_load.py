"""Integration tests for the loader and checks, against the Docker Postgres.

They use a separate schema (test_raw) that is dropped afterwards, so the real
raw.complaints table is never touched. Skipped if the database is not running.

Fixture: fixtures/sample_complaints.csv holds 5 real rows copied unchanged from the
CFPB API export for 2024-01-02. Tests that need an "updated" or duplicated row
build it in code from those real rows and say so.
"""
from __future__ import annotations

import csv
import gzip
import io
import shutil
import tempfile
import unittest
from pathlib import Path

import psycopg

from ingestion.checks import run_checks
from ingestion.config import db_conninfo
from ingestion.load import create_tables, load_file

FIXTURE = Path(__file__).parent / "fixtures" / "sample_complaints.csv"
SCHEMA = "test_raw"


def database_available() -> bool:
    try:
        with psycopg.connect(db_conninfo(), connect_timeout=3):
            return True
    except (psycopg.Error, KeyError):
        return False


@unittest.skipUnless(database_available(), "Postgres is not running (docker compose up -d)")
class LoaderTest(unittest.TestCase):
    def setUp(self) -> None:
        self.conn = psycopg.connect(db_conninfo(), autocommit=True)
        self.conn.execute(f"drop schema if exists {SCHEMA} cascade")
        create_tables(self.conn, SCHEMA)
        self.tmp = Path(tempfile.mkdtemp())
        with FIXTURE.open(encoding="utf-8", newline="") as f:
            self.rows = list(csv.reader(f))

    def tearDown(self) -> None:
        self.conn.execute(f"drop schema if exists {SCHEMA} cascade")
        self.conn.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def write_day(self, rows: list[list[str]], name: str = "complaints_2024-01-02.csv.gz") -> Path:
        path = self.tmp / "2024" / name
        path.parent.mkdir(parents=True, exist_ok=True)
        buffer = io.StringIO()
        csv.writer(buffer, lineterminator="\n").writerows(rows)
        with gzip.open(path, "wt", encoding="utf-8", newline="") as f:
            f.write(buffer.getvalue())
        return path

    def count(self) -> int:
        return self.conn.execute(f"select count(*) from {SCHEMA}.complaints").fetchone()[0]

    def test_load_counts_every_row(self) -> None:
        rows_read = load_file(self.conn, self.write_day(self.rows), SCHEMA)
        self.assertEqual(rows_read, 5)
        self.assertEqual(self.count(), 5)

    def test_loading_twice_does_not_duplicate(self) -> None:
        path = self.write_day(self.rows)
        load_file(self.conn, path, SCHEMA)
        load_file(self.conn, path, SCHEMA)
        self.assertEqual(self.count(), 5)

    def test_reload_updates_changed_values(self) -> None:
        load_file(self.conn, self.write_day(self.rows), SCHEMA)
        # Simulated CFPB revision (edited in code, not real data): first complaint's response changes.
        changed = [r[:] for r in self.rows]
        changed[1][12] = "Closed with monetary relief"
        load_file(self.conn, self.write_day(changed), SCHEMA)
        value = self.conn.execute(
            f"select company_response from {SCHEMA}.complaints where complaint_id = %s", [changed[1][14]]
        ).fetchone()[0]
        self.assertEqual(value, "Closed with monetary relief")
        self.assertEqual(self.count(), 5)

    def test_duplicate_id_inside_one_file_is_kept_once(self) -> None:
        load_file(self.conn, self.write_day(self.rows + [self.rows[1]]), SCHEMA)
        self.assertEqual(self.count(), 5)

    def test_checks_pass_on_clean_load(self) -> None:
        load_file(self.conn, self.write_day(self.rows), SCHEMA)
        failed = [r for r in run_checks(self.conn, SCHEMA, self.tmp) if not r.passed]
        self.assertEqual(failed, [])

    def test_checks_catch_missing_company(self) -> None:
        # Simulated bad data (edited in code): company written as the API's 'None'.
        bad = [r[:] for r in self.rows]
        bad[2][6] = "None"
        load_file(self.conn, self.write_day(bad), SCHEMA)
        failed = {r.name for r in run_checks(self.conn, SCHEMA, self.tmp) if not r.passed}
        self.assertEqual(failed, {"no_missing_company"})

    def test_checks_fail_when_missing_responses_exceed_tolerance(self) -> None:
        # Simulated bad data (edited in code): 1 of 5 responses missing = 20%, above the 0.1% tolerance.
        bad = [r[:] for r in self.rows]
        bad[3][12] = "None"
        load_file(self.conn, self.write_day(bad), SCHEMA)
        failed = {r.name for r in run_checks(self.conn, SCHEMA, self.tmp) if not r.passed}
        self.assertEqual(failed, {"no_missing_company_response"})

    def test_checks_catch_unloaded_file(self) -> None:
        load_file(self.conn, self.write_day(self.rows), SCHEMA)
        self.write_day(self.rows, name="complaints_2024-01-03.csv.gz")   # on disk, never loaded
        failed = {r.name for r in run_checks(self.conn, SCHEMA, self.tmp) if not r.passed}
        self.assertEqual(failed, {"all_files_loaded"})


if __name__ == "__main__":
    unittest.main()
