"""Pure-Python descriptive statistics engine feeding the Flutter analytics dashboard."""
from __future__ import annotations

import math
import statistics as py_stats
from typing import Any


def build_histogram(values: list[float], bins: int = 6, unit: str = "") -> list[dict[str, Any]]:
    if not values:
        return []
    lo, hi = min(values), max(values)
    if math.isclose(lo, hi):
        return [{"label": f"{lo:.0f} {unit}".strip(), "min": lo, "max": hi, "count": len(values)}]
    width = (hi - lo) / bins
    counts = [0] * bins
    for v in values:
        idx = min(bins - 1, int((v - lo) / width))
        counts[idx] += 1
    out = []
    for i, c in enumerate(counts):
        a = lo + i * width
        b = lo + (i + 1) * width
        out.append({"label": f"{a:.0f}-{b:.0f}", "min": round(a, 2), "max": round(b, 2), "count": c})
    return out


def compute_dashboard_statistics(
    *,
    meta: dict[str, Any],
    dataset: dict[str, Any],
    nodes_by_id: dict[str, dict[str, Any]],
    cpp_summary: Any,
    category: str,
    total_queries: int,
    recent_queries: list[dict[str, Any]],
    generated_at: str,
) -> dict[str, Any]:
    active_edges = [
        e
        for e in dataset["edges"]
        if e["active"] and nodes_by_id[e["from"]]["active"] and nodes_by_id[e["to"]]["active"]
    ]

    # Undirected unique corridor view (avoid double-counting fwd/rev in descriptive charts)
    seen_pairs = set()
    unique_corridors = []
    for e in active_edges:
        pair_key = (tuple(sorted((e["from"], e["to"]))), e.get("corridor_code", ""), e["name"])
        if pair_key in seen_pairs:
            continue
        seen_pairs.add(pair_key)
        unique_corridors.append(e)

    distances_km = [e["distance_m"] / 1000.0 for e in unique_corridors]
    durations_min = [e["duration_s"] / 60.0 for e in unique_corridors if e.get("duration_s") is not None]
    excluded_durations = len(unique_corridors) - len(durations_min)

    unique_stations: dict[str, dict[str, Any]] = {}
    for e in active_edges:
        for t in e.get("tolls", []):
            if not t.get("active", True):
                continue
            unique_stations.setdefault(t["station_id"], t)

    tariff_cop: list[float] = []
    excluded_tariffs = 0
    dept_counts: dict[str, int] = {}
    for st in unique_stations.values():
        dept = st.get("department") or "Sin departamento"
        dept_counts[dept] = dept_counts.get(dept, 0) + 1
        amt = (st.get("tariffs_cop_cent") or {}).get(category)
        if amt is not None:
            tariff_cop.append(amt / 100.0)
        else:
            excluded_tariffs += 1

    top_departments = [
        {"label": dept, "count": cnt}
        for dept, cnt in sorted(dept_counts.items(), key=lambda kv: (-kv[1], kv[0]))[:10]
    ]

    corridor_toll_bars = []
    for e in unique_corridors:
        t_sum = 0
        complete = e["toll_coverage"] == "verified"
        for t in e.get("tolls", []):
            if not t.get("active", True) or category not in (t.get("tariffs_cop_cent") or {}):
                complete = False
                break
            t_sum += int(t["tariffs_cop_cent"][category])
        if complete and t_sum > 0:
            corridor_toll_bars.append(
                {
                    "edge_id": e["id"],
                    "label": f"{nodes_by_id[e['from']]['name']}–{nodes_by_id[e['to']]['name']}",
                    "corridor": e["name"],
                    "toll_cop": round(t_sum / 100.0, 2),
                    "distance_km": round(e["distance_m"] / 1000.0, 1),
                    "tolls_count": len(e.get("tolls", [])),
                }
            )
    corridor_toll_bars.sort(key=lambda x: (-x["toll_cop"], x["label"]))

    depts_covered = len(
        {n["department"] for n in dataset["nodes"] if n.get("active", True) and n.get("department")}
    )

    return {
        "dataset_id": meta["dataset_id"],
        "revision_number": meta["revision_number"],
        "revision_id": meta["revision_id"],
        "generated_at": generated_at,
        "vehicle_category": category,
        "network_summary": {
            "total_nodes": cpp_summary.total_nodes,
            "active_nodes": cpp_summary.active_nodes,
            "total_capitals": cpp_summary.total_capitals,
            "active_capitals": cpp_summary.active_capitals,
            "active_municipalities": max(0, cpp_summary.active_nodes - cpp_summary.active_capitals),
            "departments_covered": depts_covered,
            "road_connected_capitals": cpp_summary.road_connected_capitals,
            "unconnected_capitals": cpp_summary.active_capitals - cpp_summary.road_connected_capitals,
            "total_edges": cpp_summary.total_edges,
            "active_edges": cpp_summary.active_edges,
            "unique_corridors": len(unique_corridors),
            "unique_toll_stations": len(unique_stations),
            "total_toll_passages": cpp_summary.total_toll_passages,
            "weakly_connected_components": cpp_summary.weakly_connected_components,
        },
        "distance_stats": {
            "population": "Corredores bidireccionales activos únicos",
            "unit": "km",
            "count": len(distances_km),
            "excluded_null": 0,
            "min": round(min(distances_km), 2) if distances_km else None,
            "max": round(max(distances_km), 2) if distances_km else None,
            "mean": round(py_stats.mean(distances_km), 2) if distances_km else None,
            "median": round(py_stats.median(distances_km), 2) if distances_km else None,
            "stdev": round(py_stats.stdev(distances_km), 2) if len(distances_km) >= 2 else None,
            "histogram": build_histogram(distances_km, bins=6, unit="km"),
        },
        "toll_stats": {
            "population": f"Estaciones de peaje únicas activas (Categoría {category})",
            "unit": "COP",
            "count": len(tariff_cop),
            "excluded_null": excluded_tariffs,
            "min": round(min(tariff_cop), 2) if tariff_cop else None,
            "max": round(max(tariff_cop), 2) if tariff_cop else None,
            "mean": round(py_stats.mean(tariff_cop), 2) if tariff_cop else None,
            "median": round(py_stats.median(tariff_cop), 2) if tariff_cop else None,
            "stdev": round(py_stats.stdev(tariff_cop), 2) if len(tariff_cop) >= 2 else None,
            "histogram": build_histogram(tariff_cop, bins=6, unit="COP"),
        },
        "duration_stats": {
            "population": "Corredores bidireccionales activos con tiempo estimado",
            "unit": "min",
            "count": len(durations_min),
            "excluded_null": excluded_durations,
            "mean": round(py_stats.mean(durations_min), 1) if durations_min else None,
            "median": round(py_stats.median(durations_min), 1) if durations_min else None,
        },
        "bars_tolls_by_department": {
            "population": "Estaciones únicas activas agrupadas por departamento/fuente",
            "unit": "estaciones",
            "items": top_departments,
        },
        "bars_costliest_corridors": {
            "population": f"Top corredores con mayor costo acumulado de peajes (Cat. {category})",
            "unit": "COP",
            "items": corridor_toll_bars[:8],
        },
        "query_stats": {
            "population": "Consultas de ruta ejecutadas en esta instancia",
            "total_queries": total_queries,
            "recent": recent_queries,
        },
    }
