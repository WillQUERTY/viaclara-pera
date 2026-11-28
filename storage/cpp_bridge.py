"""Bridge between canonical Python datasets and the native C++20 pera_routing engine."""
from __future__ import annotations

import hashlib
import importlib
import json
import sys
from typing import Any

from storage.consolidate import ROOT
from storage.errors import ValidationError

BUILD_RELEASE = ROOT / ".local/routing_build/Release"


def load_native():
    if str(BUILD_RELEASE) not in sys.path:
        sys.path.insert(0, str(BUILD_RELEASE))
    return importlib.import_module("pera_routing")


def canonical_hash(dataset: dict[str, Any]) -> str:
    """Deterministic SHA-256 over semantic network content (excluding revision metadata)."""
    normalized = {
        "schema_version": dataset.get("schema_version", "1.0"),
        "nodes": sorted(dataset.get("nodes", []), key=lambda n: n["id"]),
        "edges": sorted(
            [
                {
                    **e,
                    "tolls": sorted(e.get("tolls", []), key=lambda t: t["passage_id"]),
                }
                for e in dataset.get("edges", [])
            ],
            key=lambda e: e["id"],
        ),
        "forbidden_paths": sorted(dataset.get("forbidden_paths", [])),
    }
    raw = json.dumps(
        normalized, sort_keys=True, separators=(",", ":"), ensure_ascii=False
    ).encode("utf-8")
    return hashlib.sha256(raw).hexdigest()


def build_cpp_graph(dataset: dict[str, Any]):
    """Validate and compile an immutable C++20 NetworkGraph snapshot from canonical dict."""
    native = load_native()
    c_nodes = []
    for n in dataset.get("nodes", []):
        obj = native.NetworkNode()
        obj.id = str(n["id"])
        obj.name = str(n.get("name") or n["id"])
        obj.department = str(n.get("department") or "")
        obj.divipola_code = str(n.get("divipola_code") or "")
        obj.kind = str(n.get("kind") or "city")
        obj.lon = float(n["lon"])
        obj.lat = float(n["lat"])
        obj.is_capital = bool(n.get("is_capital", False))
        obj.active = bool(n.get("active", True))
        c_nodes.append(obj)

    c_edges = []
    for e in dataset.get("edges", []):
        obj = native.NetworkEdge()
        obj.id = str(e["id"])
        obj.from_node = str(e["from"])
        obj.to_node = str(e["to"])
        obj.name = str(e.get("name") or e["id"])
        obj.corridor_code = str(e.get("corridor_code") or "")
        obj.source = str(e.get("source") or "")
        obj.distance_m = int(e["distance_m"])
        obj.duration_s = None if e.get("duration_s") is None else int(e["duration_s"])
        cov = str(e.get("toll_coverage") or "unknown")
        if not hasattr(native.TollCoverage, cov):
            raise ValidationError(f"Cobertura de peaje inválida: {cov}")
        obj.toll_coverage = getattr(native.TollCoverage, cov)
        obj.unsupported_cost_rule = bool(e.get("unsupported_cost_rule", False))
        obj.unsupported_rule_note = str(e.get("unsupported_rule_note") or "")
        obj.active = bool(e.get("active", True))
        c_tolls = []
        for t in e.get("tolls", []):
            to = native.TollCharge()
            to.passage_id = str(t["passage_id"])
            to.station_id = str(t["station_id"])
            to.name = str(t.get("name") or t["station_id"])
            to.source = str(t.get("source") or "")
            to.active = bool(t.get("active", True))
            to.tariffs_cop_cent = {
                str(k): int(v)
                for k, v in (t.get("tariffs_cop_cent") or {}).items()
                if v is not None
            }
            c_tolls.append(to)
        obj.tolls = c_tolls
        c_edges.append(obj)

    try:
        return native.NetworkGraph(c_nodes, c_edges, dataset.get("forbidden_paths", []))
    except Exception as exc:
        raise ValidationError(f"Validación estructural C++ rechazada: {exc}") from exc
