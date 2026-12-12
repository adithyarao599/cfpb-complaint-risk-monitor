"""Unit tests for fetch helpers. No network or database needed."""
from __future__ import annotations

import gzip
import tempfile
import unittest
from datetime import date
from pathlib import Path

from ingestion.fetch import EXPECTED_HEADER, check_file, day_path, days_between


class DaysBetweenTest(unittest.TestCase):
    def test_both_ends_inclusive(self) -> None:
        days = list(days_between(date(2024, 2, 27), date(2024, 3, 1)))
        # 2024 is a leap year, so Feb 29 must appear
        self.assertEqual(days, [date(2024, 2, 27), date(2024, 2, 28), date(2024, 2, 29), date(2024, 3, 1)])

    def test_single_day(self) -> None:
        self.assertEqual(list(days_between(date(2024, 1, 2), date(2024, 1, 2))), [date(2024, 1, 2)])

    def test_end_before_start_is_empty(self) -> None:
        self.assertEqual(list(days_between(date(2024, 1, 2), date(2024, 1, 1))), [])


class DayPathTest(unittest.TestCase):
    def test_file_is_grouped_by_year(self) -> None:
        path = day_path(date(2025, 7, 4), Path("base"))
        self.assertEqual(path, Path("base") / "2025" / "complaints_2025-07-04.csv.gz")


class CheckFileTest(unittest.TestCase):
    def _write(self, text: str) -> Path:
        tmp = Path(tempfile.mkdtemp()) / "day.csv.gz"
        with gzip.open(tmp, "wt", encoding="utf-8", newline="") as f:
            f.write(text)
        return tmp

    def test_counts_rows_when_header_matches(self) -> None:
        row = ",".join(["x"] * 15)
        path = self._write(",".join(EXPECTED_HEADER) + "\n" + row + "\n" + row + "\n")
        self.assertEqual(check_file(path), 2)

    def test_rejects_changed_header(self) -> None:
        path = self._write("Date received,Product\n2024-01-01,Mortgage\n")
        with self.assertRaises(ValueError):
            check_file(path)

    def test_rejects_error_page(self) -> None:
        # e.g. an HTML error page served with status 200
        path = self._write("<html><body>Access denied</body></html>")
        with self.assertRaises(ValueError):
            check_file(path)


if __name__ == "__main__":
    unittest.main()
