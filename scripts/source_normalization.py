"""Validated helpers for preparation probes, never production route calculation."""
import re
from decimal import Decimal


def dane_coordinate(raw, axis):
    if axis not in {"latitude", "longitude"}:
        raise ValueError("Unknown coordinate axis")
    if not isinstance(raw, str) or not re.fullmatch(r"[+-]?\d+(?:[.,]\d+)?", raw.strip()):
        raise ValueError("Expected DANE decimal coordinate text")
    number = Decimal(raw.strip().replace(",", "."))
    limit = Decimal(90 if axis == "latitude" else 180)
    if abs(number) > limit:
        raise ValueError("Coordinate outside axis bounds")
    return number


def efficiency_m_per_l(raw):
    if not isinstance(raw, str) or not re.fullmatch(r"\d+(?:\.\d+)?", raw):
        raise ValueError("Expected exact km/L decimal string")
    scaled = Decimal(raw) * 1000
    if scaled != scaled.to_integral_value() or not 100 <= scaled <= 1_000_000:
        raise ValueError("Supported efficiency: 0.1..1000 km/L, precision 0.001")
    return int(scaled)
