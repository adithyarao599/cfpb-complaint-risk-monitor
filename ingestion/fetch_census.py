"""Build the state population seed from official U.S. Census Bureau files.

Sources (public domain, U.S. Census Bureau):
  * State codes: https://www2.census.gov/geo/docs/reference/state.txt
    (FIPS code -> USPS abbreviation -> name)
  * Population: Vintage 2025 state population estimates,
    https://www2.census.gov/programs-surveys/popest/datasets/2020-2025/state/totals/NST-EST2025-ALLDATA.csv

The script downloads both files, checks they are really CSV (the Census site
can answer 200 with an HTML "Request Rejected" page), checks that the 50 states
plus DC add up to the published U.S. total, and writes
dbt_project/seeds/census_states.csv.

Usage:
    python -m ingestion.fetch_census
"""

from __future__ import annotations

import argparse
import csv
import io
import logging
from pathlib import Path

import requests

from ingestion.config import PROJECT_ROOT, setup_logging

STATE_CODES_URL = "https://www2.census.gov/geo/docs/reference/state.txt"
POPULATION_URL = (
    "https://www2.census.gov/programs-surveys/popest/datasets/"
    "2020-2025/state/totals/NST-EST2025-ALLDATA.csv"
)
VINTAGE = "2025"
SEED_PATH = PROJECT_ROOT / "dbt_project" / "seeds" / "census_states.csv"

STATE_SUMMARY_LEVEL = "040"  # Census summary level for states (incl. DC and PR)
NATION_SUMMARY_LEVEL = "010"
PUERTO_RICO_FIPS = "72"

log = logging.getLogger(__name__)


def download_text(session: requests.Session, url: str, expected_start: str) -> str:
    """Download a text file and fail loudly if it is not what we expect."""
    response = session.get(url, timeout=60)
    response.raise_for_status()
    text = response.content.decode("utf-8-sig")
    if not text.startswith(expected_start):
        raise ValueError(
            f"{url} did not start with {expected_start!r}; "
            f"got {text[:80]!r} (maybe an HTML error page)"
        )
    return text


def parse_state_codes(text: str) -> dict[str, tuple[str, str]]:
    """Map FIPS code -> (USPS code, state name) from the pipe-delimited file."""
    reader = csv.DictReader(io.StringIO(text), delimiter="|")
    return {row["STATE"]: (row["STUSAB"], row["STATE_NAME"]) for row in reader}


def parse_population(text: str) -> tuple[list[dict[str, str]], dict[str, str]]:
    """Return (state rows, nation row) from the Census population file."""
    rows = list(csv.DictReader(io.StringIO(text)))
    states = [r for r in rows if r["SUMLEV"] == STATE_SUMMARY_LEVEL]
    nation = next(r for r in rows if r["SUMLEV"] == NATION_SUMMARY_LEVEL)
    return states, nation


def check_totals(states: list[dict[str, str]], nation: dict[str, str]) -> None:
    """The 50 states plus DC (Puerto Rico excluded) must equal the U.S. total."""
    for year in ("2024", "2025"):
        column = f"POPESTIMATE{year}"
        state_sum = sum(int(r[column]) for r in states if r["STATE"] != PUERTO_RICO_FIPS)
        if state_sum != int(nation[column]):
            raise ValueError(f"{column}: states sum to {state_sum}, U.S. row says {nation[column]}")
        log.info("%s: 50 states + DC sum to %s = U.S. total", column, f"{state_sum:,}")


def build_seed_rows(
    states: list[dict[str, str]], codes: dict[str, tuple[str, str]]
) -> list[dict[str, str]]:
    """One row per Census state code; population left blank where Census
    publishes no estimate (American Samoa, Guam, etc.)."""
    population = {r["STATE"]: r for r in states}
    seed = []
    for fips, (usps, name) in codes.items():
        pop = population.get(fips)
        if pop is not None and pop["NAME"] != name:
            raise ValueError(f"FIPS {fips}: name mismatch {name!r} vs {pop['NAME']!r}")
        seed.append(
            {
                "state_code": usps,
                "state_fips": fips,
                "state_name": name,
                "population_2024": pop["POPESTIMATE2024"] if pop else "",
                "population_2025": pop["POPESTIMATE2025"] if pop else "",
                "census_vintage": VINTAGE if pop else "",
            }
        )
    missing = set(population) - set(codes)
    if missing:
        raise ValueError(f"Population rows with no state code: {sorted(missing)}")
    return sorted(seed, key=lambda row: row["state_code"])


def write_seed(rows: list[dict[str, str]], path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    log.info("Wrote %d rows to %s", len(rows), path)


def main() -> None:
    argparse.ArgumentParser(description=__doc__).parse_args()
    setup_logging("fetch_census")
    session = requests.Session()
    codes = parse_state_codes(download_text(session, STATE_CODES_URL, "STATE|STUSAB"))
    states, nation = parse_population(download_text(session, POPULATION_URL, "SUMLEV,"))
    check_totals(states, nation)
    write_seed(build_seed_rows(states, codes), SEED_PATH)


if __name__ == "__main__":
    main()
