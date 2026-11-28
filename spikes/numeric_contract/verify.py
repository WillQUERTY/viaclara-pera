"""Independent Decimal oracle for the C++ technical probe; no production routing."""
import argparse
import importlib
import json
import random
import sys
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--module-dir", required=True)
    args = parser.parse_args()
    sys.path.insert(0, str(Path(args.module_dir).resolve()))
    native = importlib.import_module("pera_numeric_probe")
    cases = [(1, 200, 100), (1, 200, 99), (1, 200, 101),
             (100_000, 12_000, 400_000), (0, 100, 1),
             (5_000_000, 100, 10_000_000)]
    rng = random.Random(20261127)
    cases.extend((rng.randrange(0, 5_000_001), rng.randrange(100, 1_000_001),
                  rng.randrange(1, 10_000_001)) for _ in range(1000))
    for distance, efficiency, price in cases:
        expected = int((Decimal(distance) * Decimal(price) / Decimal(efficiency)).quantize(Decimal(1), rounding=ROUND_HALF_UP))
        actual = native.fuel_cost_cent(distance, efficiency, price)
        if actual != expected:
            raise AssertionError((distance, efficiency, price, actual, expected))
    invalid = [(-1, 100, 1), (5_000_001, 100, 1), (1, 0, 1), (1, 99, 1),
               (1, 1_000_001, 1), (1, 100, 0), (1, 100, 10_000_001)]
    for case in invalid:
        try:
            native.fuel_cost_cent(*case)
        except ValueError:
            continue
        raise AssertionError(f"Accepted invalid bounds: {case}")
    print(json.dumps({"native_module": native.__file__, "decimal_comparisons": len(cases),
                      "invalid_cases_rejected": len(invalid), "status": "passed"}, indent=2))


if __name__ == "__main__":
    main()
