"""Offline proof: archived OSM -> SQLite draft -> snapshot -> native C++ distance routes."""
import argparse
from collections import Counter
import importlib
import json
from pathlib import Path
import sys
import time

from preparation.osm_network import GEOD, build_network, compile_restrictions, read_capture
from storage.consolidate import ROOT, canonical, sha, uid
from storage.db import connect, migrate
from storage.directed_pilot import append_experiment, snapshot

DEFAULT_CAPTURE = ROOT / "data/raw/osm_directed_20261128T003133389101Z"
OUTPUT = ROOT / "data/validation/pilot_caribe_2026-11-27/directed"


def verify_route(snapshot_data, route):
    if not route.found:
        return
    edges = {e["id"]: e for e in snapshot_data["edges"]}
    if len(route.node_ids) != len(route.edge_ids) + 1:
        raise ValueError("Native route node/edge counts differ")
    for i, edge_id in enumerate(route.edge_ids):
        e = edges[edge_id]
        if e["from"] != route.node_ids[i] or e["to"] != route.node_ids[i+1]:
            raise ValueError("Native route is disconnected or traverses an edge backwards")
    if route.distance_m != sum(edges[e]["distance_m"] for e in route.edge_ids):
        raise ValueError("Native distance differs from exact selected-edge sum")
    for forbidden in snapshot_data["forbidden_paths"]:
        if any(list(route.edge_ids[i:i+len(forbidden)]) == forbidden for i in range(len(route.edge_ids)-len(forbidden)+1)):
            raise ValueError("Native route violates a captured turn restriction")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--capture", type=Path, default=DEFAULT_CAPTURE)
    parser.add_argument("--database", type=Path, default=ROOT / "data/pera.sqlite3")
    parser.add_argument("--module-dir", type=Path, default=ROOT / ".local/routing_build/Release")
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()
    sys.path.insert(0, str(args.module_dir.resolve()))
    native = importlib.import_module("pera_routing")
    if native.source_sha256 != sha((ROOT / "core_cpp/routing_graph.cpp").read_bytes()):
        raise ValueError("Native module is stale; rebuild core_cpp first")
    data, entry, manifest = read_capture(args.capture)
    graph = build_network(data)
    patterns, restriction_reviews = compile_restrictions(graph)
    connection = connect(args.database)
    try:
        migrate(connection)
        revision, repeated = append_experiment(connection, graph, patterns, entry)
        exported = snapshot(connection, revision)
        content_hash = sha(canonical(exported).encode())
        expected = connection.execute("SELECT content_sha256 FROM routing_revision WHERE revision_id=?", (revision,)).fetchone()[0]
        if content_hash != expected:
            raise ValueError("Exported snapshot differs from persisted revision hash")
        engine = native.Graph([n["id"] for n in exported["nodes"]],
                              [native.Edge(e["id"], e["from"], e["to"], e["distance_m"]) for e in exported["edges"]],
                              [], exported["forbidden_paths"])
        edge_sources = {uid("graph-edge", e["id"]): e for e in graph["edges"]}
        routes, features = [], []
        for origin, destination in [("cartagena", "barranquilla"), ("barranquilla", "cartagena")]:
            start = uid("graph-node", "osm", graph["anchors"][origin]["node_id"])
            end = uid("graph-node", "osm", graph["anchors"][destination]["node_id"])
            clock = time.perf_counter()
            route = engine.shortest_distance(start, end)
            elapsed = (time.perf_counter() - clock) * 1000
            verify_route(exported, route)
            coords, osm_nodes = [], []
            for edge_id in route.edge_ids:
                edge = edge_sources[edge_id]
                if coords and coords[-1] != edge["geometry"][0]:
                    raise ValueError("Route geometries do not meet at source endpoints")
                coords.extend(edge["geometry"] if not coords else edge["geometry"][1:])
                osm_nodes.extend(edge["node_sequence"] if not osm_nodes else edge["node_sequence"][1:])
            observed = []
            for node_id in osm_nodes:
                n = graph["source_nodes"][int(node_id)]
                if n.get("tags", {}).get("barrier") == "toll_booth":
                    observed.append({"osm_node_id": node_id, "source_name": n["tags"].get("name"),
                                     "coordinate": [n["lon"], n["lat"]], "canonical_station_id": None,
                                     "charge_cop_cent": None, "status": "source_barrier_not_yet_tariff_assignment"})
            measured = GEOD.line_length(*zip(*coords)) if coords else None
            result = {"origin": origin, "destination": destination,
                      "status": "experimental_distance_route" if route.found else "no_path_in_admitted_graph",
                      "distance_m": route.distance_m if route.found else None,
                      "geodesic_geometry_length_m": round(measured, 3) if measured else None,
                      "segment_rounding_difference_m": round(route.distance_m-measured, 3) if measured else None,
                      "duration_s": None, "fuel_cost_cop_cent": None, "toll_cost_cop_cent": None, "total_cost_cop_cent": None,
                      "edge_count": len(route.edge_ids), "settled_states": route.settled_states,
                      "native_elapsed_ms": round(elapsed, 3), "source_toll_barriers": observed,
                      "edge_ids": list(route.edge_ids), "node_ids": list(route.node_ids)}
            routes.append(result)
            if route.found:
                features.append({"type": "Feature", "properties": {k: v for k, v in result.items()
                                 if k not in {"edge_ids", "node_ids", "source_toll_barriers"}},
                                 "geometry": {"type": "LineString", "coordinates": coords}})
        fk = [tuple(r) for r in connection.execute("PRAGMA foreign_key_check")]
        integrity = connection.execute("PRAGMA integrity_check").fetchone()[0]
        report = {"status": "experimental_distance_routes_not_published", "revision_id": revision,
                  "snapshot_sha256": content_hash, "source_sha256": entry["sha256"],
                  "source_data_timestamp": graph["source_data_timestamp"], "source_capture": entry["path"],
                  "attribution": "© OpenStreetMap contributors · ODbL 1.0",
                  "native_module": str(Path(native.__file__).relative_to(ROOT)),
                  "native_core_source_sha256": native.source_sha256,
                  "graph_nodes": len(exported["nodes"]), "directed_edges": len(exported["edges"]),
                  "restriction_relations": len(graph["relations"]), "forbidden_paths": len(patterns),
                  "restriction_results": dict(Counter(r["status"] for r in restriction_reviews)),
                  "exclusion_reasons": dict(Counter(r["reason"] for r in graph["excluded"])),
                  "anchors": graph["anchors"], "routes": routes, "foreign_key_errors": fk,
                  "integrity_check": integrity, "active_revision_id": connection.execute(
                      "SELECT active_revision_id FROM routing_dataset WHERE dataset_id=?", (exported["dataset_id"],)).fetchone()[0],
                  "routable_release_approved": False,
                  "limits": ["Minimum distance only within the admitted road profile and captured extent",
                             "Diagnostic access anchors are common to both directions; not approved city-centre access",
                             "OSM directions/restrictions are source claims, not independent traffic-permission certification",
                             "Conditional ways excluded; passenger-car dimensions and all restrictions not fully modeled",
                             "Toll identity conflicts and complete charge coverage unresolved; monetary totals remain null",
                             "No traffic/time model or production release"]}
        args.output.mkdir(parents=True, exist_ok=True)
        (args.output / "snapshot.json").write_text(canonical(exported) + "\n", encoding="utf-8")
        (args.output / "routes.geojson").write_text(json.dumps({"type": "FeatureCollection", "features": features},
                                                              ensure_ascii=False), encoding="utf-8")
        (args.output / "restriction_reviews.json").write_text(json.dumps(restriction_reviews, indent=2), encoding="utf-8")
        (args.output / "exclusions.json").write_text(json.dumps(graph["excluded"], indent=2), encoding="utf-8")
        (args.output / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(json.dumps({"revision_id": revision, "repeated_import": repeated, "nodes": len(exported["nodes"]),
                          "edges": len(exported["edges"]), "routes": [{k: r[k] for k in
                          ["origin", "destination", "status", "distance_m", "native_elapsed_ms"]} for r in routes],
                          "integrity": integrity, "foreign_key_errors": fk, "routable_release_approved": False}, indent=2))
    finally:
        connection.close()


if __name__ == "__main__":
    main()
