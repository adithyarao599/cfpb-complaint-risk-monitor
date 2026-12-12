"""Load downloaded day files into raw.complaints, idempotently.

Idempotent = running it twice gives the same table as running it once.
Each file is bulk-copied into a temporary table, then upserted on complaint_id:
new complaints are inserted, existing ones are updated with the latest values
(the CFPB updates complaints, e.g. "In progress" -> "Closed with explanation").

Usage:
    python -m ingestion.load            # load files not yet loaded
    python -m ingestion.load --force    # reload every file (still no duplicates)
"""
from __future__ import annotations

import argparse
import gzip
import logging
from pathlib import Path

import psycopg
from psycopg import sql

from ingestion.config import RAW_DIR, db_conninfo, setup_logging

# Raw column names, in the same order as the CSV header (see fetch.EXPECTED_HEADER).
# Values stay as text in raw: typing and cleaning happen in dbt staging.
COLUMNS = [
    "date_received", "product", "sub_product", "issue", "sub_issue",
    "company_public_response", "company", "state", "zip_code", "tags",
    "submitted_via", "date_sent_to_company", "company_response",
    "timely_response", "complaint_id",
]

log = logging.getLogger("ingestion.load")


def create_tables(conn: psycopg.Connection, schema: str = "raw") -> None:
    columns = sql.SQL(",\n    ").join(
        sql.SQL("{} text").format(sql.Identifier(c)) for c in COLUMNS if c != "complaint_id"
    )
    conn.execute(sql.SQL("create schema if not exists {}").format(sql.Identifier(schema)))
    conn.execute(sql.SQL("""
        create table if not exists {schema}.complaints (
            complaint_id text primary key,
            {columns},
            _source_file text not null,
            _loaded_at timestamptz not null default now()
        )""").format(schema=sql.Identifier(schema), columns=columns))
    conn.execute(sql.SQL("""
        create table if not exists {schema}._load_log (
            source_file text primary key,
            rows_in_file integer not null,
            loaded_at timestamptz not null default now()
        )""").format(schema=sql.Identifier(schema)))


def load_file(conn: psycopg.Connection, path: Path, schema: str = "raw") -> int:
    """Load one gzip CSV in a single transaction. Returns rows in the file."""
    col_list = sql.SQL(", ").join(map(sql.Identifier, COLUMNS))
    updates = sql.SQL(", ").join(
        sql.SQL("{c} = excluded.{c}").format(c=sql.Identifier(c))
        for c in COLUMNS if c != "complaint_id"
    )
    with conn.transaction():
        conn.execute(sql.SQL(
            "create temp table _incoming ({}) on commit drop"
        ).format(sql.SQL(", ").join(sql.SQL("{} text").format(sql.Identifier(c)) for c in COLUMNS)))

        # COPY streams the file straight into Postgres: far faster than row-by-row INSERTs.
        with conn.cursor() as cur:
            with cur.copy(sql.SQL(
                "copy _incoming ({}) from stdin with (format csv, header true)"
            ).format(col_list)) as copy:
                with gzip.open(path, "rb") as f:
                    while chunk := f.read(1 << 20):
                        copy.write(chunk)
        rows = conn.execute("select count(*) from _incoming").fetchone()[0]

        # distinct on: if one file repeats an ID, keep one copy (an upsert cannot
        # touch the same row twice in one statement).
        conn.execute(sql.SQL("""
            insert into {schema}.complaints ({cols}, _source_file)
            select distinct on (complaint_id) {cols}, %s
            from _incoming
            order by complaint_id
            on conflict (complaint_id) do update
            set {updates}, _source_file = excluded._source_file, _loaded_at = now()
        """).format(schema=sql.Identifier(schema), cols=col_list, updates=updates), [path.name])

        conn.execute(sql.SQL("""
            insert into {schema}._load_log (source_file, rows_in_file) values (%s, %s)
            on conflict (source_file) do update
            set rows_in_file = excluded.rows_in_file, loaded_at = now()
        """).format(schema=sql.Identifier(schema)), [path.name, rows])
    return rows


def already_loaded(conn: psycopg.Connection, schema: str = "raw") -> set[str]:
    rows = conn.execute(sql.SQL("select source_file from {}._load_log").format(sql.Identifier(schema)))
    return {r[0] for r in rows}


def load_all(raw_dir: Path = RAW_DIR, force: bool = False, schema: str = "raw") -> None:
    # Only finished files: in-progress downloads end in .part and don't match.
    files = sorted(raw_dir.glob("*/complaints_*.csv.gz"))
    # autocommit=True: each `with conn.transaction()` block in load_file is then a real
    # BEGIN ... COMMIT per file. Without it, psycopg keeps one long transaction open and
    # the blocks become savepoints: nothing is committed until the very end.
    with psycopg.connect(db_conninfo(), autocommit=True) as conn:
        create_tables(conn, schema)
        done = set() if force else already_loaded(conn, schema)
        todo = [f for f in files if f.name not in done]
        log.info("%d files on disk, %d already loaded, %d to load", len(files), len(done), len(todo))
        total = 0
        for i, path in enumerate(todo, start=1):
            rows = load_file(conn, path, schema)
            total += rows
            if i % 25 == 0 or i == len(todo):
                log.info("[%d/%d] loaded %s (%d rows), %d rows this run", i, len(todo), path.name, rows, total)
        count = conn.execute(sql.SQL("select count(*) from {}.complaints").format(sql.Identifier(schema))).fetchone()[0]
        log.info("Done. rows read this run=%d, rows now in %s.complaints=%d", total, schema, count)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--force", action="store_true", help="reload files already in the load log")
    args = parser.parse_args()
    setup_logging("load")
    load_all(force=args.force)


if __name__ == "__main__":
    main()
