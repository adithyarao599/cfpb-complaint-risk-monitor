"""Post-load data checks for raw.complaints, plus reconciliation against the API.

Usage:
    python -m ingestion.checks                      # row-count and null checks
    python -m ingestion.checks --reconcile          # also compare monthly counts with the API
Exits with code 1 if any check fails, so a script or CI job can stop on it.
"""
from __future__ import annotations

import argparse
import calendar
import logging
import sys
from dataclasses import dataclass
from datetime import date
from pathlib import Path

import psycopg
import requests
from psycopg import sql

from ingestion.config import RAW_DIR, db_conninfo, setup_logging
from ingestion.fetch import API_URL, build_session

# Column -> largest share of rows allowed to be missing.
# 0.0 = must always be filled. issue and company_response get a small tolerance because
# real data has rare gaps (full load 2026-12-12: 6 complaints without an issue, 13 without
# a response). A zero-tolerance rule there would fail on harmless rows and teach people
# to ignore failing checks.
MISSING_TOLERANCE = {
    "complaint_id": 0.0,
    "date_received": 0.0,
    "product": 0.0,
    "issue": 0.001,
    "company": 0.0,
    "submitted_via": 0.0,
    "timely_response": 0.0,
    "company_response": 0.001,
}

log = logging.getLogger("ingestion.checks")


@dataclass
class CheckResult:
    name: str
    passed: bool
    detail: str


def run_checks(conn: psycopg.Connection, schema: str = "raw", raw_dir: Path = RAW_DIR) -> list[CheckResult]:
    s = sql.Identifier(schema)
    results: list[CheckResult] = []

    total = conn.execute(sql.SQL("select count(*) from {}.complaints").format(s)).fetchone()[0]
    results.append(CheckResult("table_not_empty", total > 0, f"{total:,} rows"))

    # Every file's rows should be in the table once. Complaint IDs don't repeat across
    # days, so the table count must equal the sum of rows read from files.
    logged = conn.execute(sql.SQL("select coalesce(sum(rows_in_file), 0) from {}._load_log").format(s)).fetchone()[0]
    results.append(CheckResult("row_count_matches_files", total == logged,
                               f"table {total:,} vs files {logged:,}"))

    # The API writes missing values as the text 'None'; treat that, '' and NULL as missing.
    for col, tolerance in MISSING_TOLERANCE.items():
        missing = conn.execute(sql.SQL(
            "select count(*) from {}.complaints where coalesce(nullif({c}, 'None'), '') = ''"
        ).format(s, c=sql.Identifier(col))).fetchone()[0]
        share = missing / total if total else 0.0
        results.append(CheckResult(f"no_missing_{col}", share <= tolerance,
                                   f"{missing:,} missing ({100 * share:.4f}%, allowed {100 * tolerance:g}%)"))

    bad_ids = conn.execute(sql.SQL(
        "select count(*) from {}.complaints where complaint_id !~ '^[0-9]+$'"
    ).format(s)).fetchone()[0]
    results.append(CheckResult("complaint_id_is_numeric", bad_ids == 0, f"{bad_ids:,} non-numeric"))

    on_disk = {p.name for p in raw_dir.glob("*/complaints_*.csv.gz")}
    in_log = {r[0] for r in conn.execute(sql.SQL("select source_file from {}._load_log").format(s))}
    not_loaded = sorted(on_disk - in_log)
    results.append(CheckResult("all_files_loaded", not not_loaded,
                               f"{len(not_loaded)} not loaded" + (f", e.g. {not_loaded[0]}" if not_loaded else "")))
    return results


def api_count(session: requests.Session, start: date, end: date) -> int:
    params = {"size": 0, "no_aggs": "true",
              "date_received_min": start.isoformat(), "date_received_max": end.isoformat()}
    response = session.get(API_URL, params=params, timeout=(10, 120))
    response.raise_for_status()
    return response.json()["hits"]["total"]["value"]


def reconcile_with_api(conn: psycopg.Connection, schema: str = "raw") -> list[CheckResult]:
    """Compare loaded rows per month with the API's live count for that month.
    Small differences can be real: the CFPB occasionally adds or removes complaints."""
    loaded = dict(conn.execute(sql.SQL(
        "select left(date_received, 7), count(*) from {}.complaints group by 1 order by 1"
    ).format(sql.Identifier(schema))).fetchall())
    session = build_session()
    results = []
    for month, n_loaded in loaded.items():
        year, mon = map(int, month.split("-"))
        first, last = date(year, mon, 1), date(year, mon, calendar.monthrange(year, mon)[1])
        n_api = api_count(session, first, last)
        diff_pct = 100 * (n_loaded - n_api) / n_api if n_api else 0.0
        results.append(CheckResult(f"reconcile_{month}", abs(diff_pct) < 0.1,
                                   f"loaded {n_loaded:,} vs API {n_api:,} ({diff_pct:+.3f}%)"))
    return results


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--reconcile", action="store_true", help="compare monthly counts with the API")
    args = parser.parse_args()
    setup_logging("checks")
    with psycopg.connect(db_conninfo(), autocommit=True) as conn:
        results = run_checks(conn)
        if args.reconcile:
            results += reconcile_with_api(conn)
    for r in results:
        log.info("%s %-32s %s", "PASS" if r.passed else "FAIL", r.name, r.detail)
    failed = [r for r in results if not r.passed]
    log.info("%d checks, %d failed", len(results), len(failed))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
