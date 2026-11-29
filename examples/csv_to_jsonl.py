"""Convert a training CSV with a step column and numeric metric columns."""

import argparse
import csv
import json
import math
from pathlib import Path
import sys


def convert(source):
    reader = csv.DictReader(source)
    fields = reader.fieldnames or []
    if "step" not in fields or len(fields) < 2 or len(set(fields)) != len(fields) or "" in fields:
        raise ValueError("CSV needs a unique step column and at least one named metric.")

    seen_steps = set()
    rows = []
    for row in reader:
        try:
            if None in row or None in row.values():
                raise ValueError("column count differs from the header")
            step = int(row["step"])
            if not 0 <= step <= 2147483647 or step in seen_steps:
                raise ValueError("step must be a unique nonnegative 32-bit integer")
            metrics = {
                name: float(row[name])
                for name in fields
                if name != "step" and row[name].strip()
            }
            if not metrics or not all(math.isfinite(value) for value in metrics.values()):
                raise ValueError("each row needs finite metrics")
        except ValueError as error:
            raise ValueError(f"CSV line {reader.line_num}: {error}") from error
        seen_steps.add(step)
        rows.append(json.dumps({"step": step, "metrics": metrics}, ensure_ascii=False, allow_nan=False))
    if not rows:
        raise ValueError("CSV has no training steps.")
    return "\n".join(rows) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    if args.source.resolve() == args.destination.resolve():
        parser.error("input and output need distinct paths")
    try:
        with args.source.open(encoding="utf-8-sig", newline="") as source:
            result = convert(source)
        with args.destination.open("x", encoding="utf-8", newline="\n") as destination:
            destination.write(result)
    except (OSError, ValueError, csv.Error) as error:
        print(error, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
