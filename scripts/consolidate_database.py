"""Run: python -m scripts.consolidate_database [--database PATH]. No network access."""
import argparse
import json
from pathlib import Path

from storage.consolidate import ROOT, consolidate
from storage.db import connect, migrate


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--database", type=Path, default=ROOT / "data/pera.sqlite3")
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    connection = connect(args.database)
    try:
        migrate(connection)
        result = consolidate(connection)
        result["database"] = str(args.database.resolve())
        text = json.dumps(result, ensure_ascii=False, indent=2)
        if args.report:
            args.report.parent.mkdir(parents=True, exist_ok=True)
            args.report.write_text(text + "\n", encoding="utf-8")
        print(text)
    finally:
        connection.close()


if __name__ == "__main__":
    main()
