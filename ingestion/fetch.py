"""Download CFPB complaints from the Open Data API, one received-date day per request.

Each day is saved as data/raw/YYYY/complaints_YYYY-MM-DD.csv.gz.
Days already on disk are skipped, so the job can be stopped and restarted (resumable).

Usage:
    python -m ingestion.fetch --start 2024-01-01 --end 2026-11-30
"""
from __future__ import annotations

import argparse
import csv
import gzip
import logging
import time
from collections.abc import Iterator
from datetime import date, timedelta
from pathlib import Path

import requests
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

from ingestion.config import RAW_DIR, setup_logging

API_URL = "https://www.consumerfinance.gov/data-research/consumer-complaints/search/api/v1/"

# The 15 columns observed on 2026-12-12. If the CFPB changes them, we stop loudly
# instead of loading misaligned data (this is our data contract at the door).
EXPECTED_HEADER = [
    "Date received", "Product", "Sub-product", "Issue", "Sub-issue",
    "Company public response", "Company", "State", "ZIP code", "Tags",
    "Submitted via", "Date sent to company", "Company response to consumer",
    "Timely response?", "Complaint ID",
]

PAUSE_SECONDS = 1.0     # politeness: one request at a time, with a gap
MAX_ATTEMPTS = 3        # our own retries, on top of urllib3's, for mid-download drops

log = logging.getLogger("ingestion.fetch")


def days_between(start: date, end: date) -> Iterator[date]:
    """Every date from start to end, both inclusive."""
    day = start
    while day <= end:
        yield day
        day += timedelta(days=1)


def day_path(day: date, raw_dir: Path = RAW_DIR) -> Path:
    return raw_dir / str(day.year) / f"complaints_{day.isoformat()}.csv.gz"


def build_session() -> requests.Session:
    """HTTP session that retries temporary failures with exponential backoff."""
    retry = Retry(
        total=5,
        backoff_factor=2,                       # waits 2, 4, 8, 16... seconds
        status_forcelist=(429, 500, 502, 503, 504),
        allowed_methods=("GET",),
        respect_retry_after_header=True,        # obey the server if it says "wait N seconds"
    )
    session = requests.Session()
    session.mount("https://", HTTPAdapter(max_retries=retry))
    # Keep the library's default User-Agent ("python-requests/x.y"). The CFPB's CDN
    # returned 403 for a custom project User-Agent on 2026-12-12 but accepts the default.
    return session


def check_file(path: Path) -> int:
    """Validate the header and return the number of data rows."""
    with gzip.open(path, "rt", encoding="utf-8", newline="") as f:
        reader = csv.reader(f)
        header = next(reader, None)
        if header != EXPECTED_HEADER:
            raise ValueError(f"Unexpected header in {path.name}: {header}")
        return sum(1 for _ in reader)


def fetch_day(session: requests.Session, day: date, dest: Path) -> int:
    """Download one day to dest. Writes to a .part file first, then renames,
    so a crash never leaves a half-written file that looks complete."""
    params = {
        "format": "csv",
        "no_aggs": "true",
        # date_received_max is INCLUSIVE (tested 2026-12-12), so min = max = one day
        "date_received_min": day.isoformat(),
        "date_received_max": day.isoformat(),
    }
    dest.parent.mkdir(parents=True, exist_ok=True)
    part = dest.with_name(dest.name + ".part")
    with session.get(API_URL, params=params, stream=True, timeout=(10, 300)) as response:
        response.raise_for_status()
        with gzip.open(part, "wb") as out:
            for chunk in response.iter_content(chunk_size=1 << 20):
                out.write(chunk)
    rows = check_file(part)
    part.replace(dest)          # rename is atomic: the file is either complete or absent
    return rows


def fetch_range(start: date, end: date, raw_dir: Path = RAW_DIR) -> None:
    session = build_session()
    days = list(days_between(start, end))
    fetched = skipped = total_rows = 0
    for i, day in enumerate(days, start=1):
        dest = day_path(day, raw_dir)
        if dest.exists():
            skipped += 1
            continue
        for attempt in range(1, MAX_ATTEMPTS + 1):
            try:
                rows = fetch_day(session, day, dest)
                break
            except (requests.RequestException, ValueError, OSError) as exc:
                log.warning("%s attempt %d/%d failed: %s", day, attempt, MAX_ATTEMPTS, exc)
                if attempt == MAX_ATTEMPTS:
                    raise
                time.sleep(10 * attempt)
        fetched += 1
        total_rows += rows
        log.info("[%d/%d] %s: %d rows", i, len(days), day, rows)
        time.sleep(PAUSE_SECONDS)
    log.info("Done. fetched=%d skipped(already on disk)=%d rows_fetched=%d",
             fetched, skipped, total_rows)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--start", type=date.fromisoformat, default=date(2024, 1, 1))
    parser.add_argument("--end", type=date.fromisoformat, default=date(2026, 11, 30),
                        help="inclusive; default is the project snapshot end")
    args = parser.parse_args()
    setup_logging("fetch")
    log.info("Fetching %s to %s into %s", args.start, args.end, RAW_DIR)
    fetch_range(args.start, args.end)


if __name__ == "__main__":
    main()
