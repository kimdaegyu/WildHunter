"""Serialize all Excel (.xlsx) data sheets into UTF-8 CSV .txt files for Rojo StringValues.

Default workflow:
  1. Edit *.xlsx under src/ReplicatedStorage/Shared/Table/
  2. Run: python scripts/sync_tables.py
  3. Rojo syncs the generated *.txt files as StringValues read by ReplicatedStorage.Core.TableData.
"""

import argparse
import csv
from datetime import date, time, timedelta
from decimal import Decimal
from pathlib import Path
from tempfile import TemporaryDirectory

from openpyxl import load_workbook
from openpyxl.utils.datetime import to_excel

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_TABLE_DIR = ROOT / "src" / "ReplicatedStorage" / "Shared" / "Table"


def cell_text(cell, epoch) -> str:
    value = cell.value
    if cell.data_type == "e":
        raise ValueError(f"{cell.coordinate}: Excel error {value}")
    if value is None:
        return ""
    if isinstance(value, (date, time, timedelta)):
        value = to_excel(value, epoch)
    if isinstance(value, float):
        normalized = format(Decimal(str(value)), "f")
        if "." in normalized:
            normalized = normalized.rstrip("0").rstrip(".")
        return normalized
    return str(value).strip()


def serialize_workbook(path: Path, target: Path) -> None:
    book = load_workbook(path, read_only=True, data_only=True)
    formulas = load_workbook(path, read_only=True, data_only=False)
    try:
        with target.open("w", encoding="utf-8", newline="") as stream:
            writer = csv.writer(stream, lineterminator="\n")
            headers = None
            for values, originals in zip(book.worksheets[0].rows, formulas.worksheets[0].rows):
                row = []
                for cell, original in zip(values, originals):
                    if original.data_type == "f" and cell.value is None:
                        raise ValueError(f"{original.coordinate}: formula has no cached value (save in Excel)")
                    row.append(cell_text(cell, book.epoch))
                if headers is None:
                    while row and not row[-1]:
                        row.pop()
                    if not row or "" in row or len(set(row)) != len(row):
                        raise ValueError("Expected unique, non-empty headers in row 1")
                    headers = row
                    writer.writerow(row)
                elif any(row):
                    if any(row[len(headers):]):
                        raise ValueError("Found data in a column without a header")
                    writer.writerow(row[:len(headers)])
            if headers is None:
                raise ValueError("Workbook has no header row")
    finally:
        book.close()
        formulas.close()


def sync(source: Path, output: Path, check_only: bool = False) -> int:
    if not source.is_dir():
        raise ValueError(f"Missing workbook directory: {source}")
    inputs = sorted(p for p in source.glob("*.xlsx") if not p.name.startswith("~$"))
    output.mkdir(parents=True, exist_ok=True)

    drift: list[str] = []
    with TemporaryDirectory(dir=output.parent) as staging:
        stage = Path(staging)
        for path in inputs:
            try:
                serialize_workbook(path, stage / (path.stem + ".txt"))
            except Exception as exc:
                raise ValueError(f"{path.name}: {exc}") from exc

        expected_names = {path.stem + ".txt" for path in inputs}
        for name in sorted(expected_names):
            generated = stage / name
            dest = output / name
            if not dest.exists() or dest.read_bytes() != generated.read_bytes():
                if check_only:
                    drift.append(f"out-of-date: {name}")
                else:
                    generated.replace(dest)

        for dest in sorted(output.glob("*.txt")):
            if dest.name not in expected_names:
                if check_only:
                    drift.append(f"stale-file: {dest.name}")
                else:
                    dest.unlink()

    if check_only:
        if drift:
            print("FAIL [sync_tables] serialized .txt files are out of sync with .xlsx:")
            for item in drift:
                print(f"  - {item}")
            print("Run: python scripts/sync_tables.py")
            return 1
        return 0

    print(f"Synced {len(inputs)} Excel workbook(s) -> {output.relative_to(ROOT)}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=DEFAULT_TABLE_DIR)
    parser.add_argument("--output", type=Path, default=DEFAULT_TABLE_DIR)
    parser.add_argument("--check", action="store_true", help="Verify .txt outputs match .xlsx without modifying files.")
    args = parser.parse_args()
    return sync(args.source, args.output, check_only=args.check)


if __name__ == "__main__":
    raise SystemExit(main())
