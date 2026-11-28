"""Offline validation of real source facts. Never publishes a routable graph.

Geometry reachability is an UNDIRECTED diagnostic, not the production router.
PDF transcriptions are reviewed manually and bound to immutable source hashes.
"""
from __future__ import annotations

import argparse
import hashlib
import heapq
import json
import math
import re
from collections import defaultdict
from datetime import date
from html.parser import HTMLParser
from pathlib import Path

from pyproj import Geod, Transformer

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "data/staging/20261127T232103707699Z"
PILOT = ROOT / "data/raw/pilot_20261127T233649015239Z"
EXTRA = ROOT / "data/raw/pilot_extra_20261127T233900168441Z"
OUTPUT = ROOT / "data/validation/pilot_caribe_2026-11-27"
GEOD = Geod(ellps="WGS84")
PROJECT = Transformer.from_crs(4326, 9377, always_xy=True)


class VisibleText(HTMLParser):
    def __init__(self):
        super().__init__()
        self.hidden = 0
        self.parts = []

    def handle_starttag(self, tag, attrs):
        if tag in {"script", "style"}:
            self.hidden += 1

    def handle_endtag(self, tag):
        if tag in {"script", "style"}:
            self.hidden = max(0, self.hidden - 1)

    def handle_data(self, data):
        if not self.hidden:
            self.parts.append(data)


def visible_text(html):
    parser = VisibleText()
    parser.feed(html)
    return " ".join(" ".join(parser.parts).split())


def peso_amount(text):
    """COP format used in the reviewed operator pages: period as grouping."""
    if not re.fullmatch(r"\$?\s*(?:\d{1,3}(?:\.\d{3})+|\d+)", text):
        raise ValueError("Ambiguous or unsupported operator amount")
    return int(text.replace("$", "").replace(".", "").strip())


def extract_utpn(html):
    """Decode JSON data only. Never execute the embedded JavaScript."""
    code = None
    for match in re.finditer(r'"(?:[^"\\]|\\.)*"', html):
        literal = match[0]
        if "BAYUNCA" in literal and "id_peaje" in literal:
            try:
                candidate = json.loads(literal)
            except ValueError:
                continue
            if isinstance(candidate, str) and "var Markers4" in candidate:
                code = candidate
                break
    if code is None:
        raise ValueError("Operator embedded data layout changed")
    arrays = {}
    for key in ["Markers", "Markers4", "Markers5"]:
        match = re.search(r"\bvar\s+" + key + r"\s*=\s*\[", code)
        if not match:
            raise ValueError(f"Missing operator array {key}")
        arrays[key], _ = json.JSONDecoder().raw_decode(code, code.index("[", match.start()))
    if arrays["Markers4"] != arrays["Markers5"]:
        raise ValueError("Operator duplicated views disagree")
    # Deliberately discard HTML/image tooltips and unrelated personal contacts.
    locations = [{k: row.get(k) for k in ("id", "nombre", "lat", "lng", "ubicacion")}
                 for row in arrays["Markers"] if row.get("nombre") in {"BAYUNCA", "GALAPA"}]
    rates = [{k: row.get(k) for k in ("id", "nombre", "tarifa", "id_peaje")}
             for row in arrays["Markers4"]
             if row.get("nombre") in {"BAYUNCA", "GALAPA"} and row.get("invia", "").strip() == "CAT - I"]
    if len(locations) != 2 or len(rates) != 2:
        raise ValueError("Expected exactly one ordinary category I quote per pilot station")
    return locations, rates


def verify_manifest(folder):
    manifest = json.loads((folder / "manifest.json").read_text(encoding="utf-8"))
    if manifest.get("errors"):
        raise ValueError(f"Capture has errors: {folder.name}")
    for entry in manifest["evidence"]:
        file = (ROOT / entry["path"]).resolve()
        if not file.is_relative_to(ROOT):
            raise ValueError("Evidence outside project")
        payload = file.read_bytes()
        if len(payload) != entry["bytes"] or hashlib.sha256(payload).hexdigest() != entry["sha256"]:
            raise ValueError(f"Altered source: {file}")
    return manifest


def independent_station_ids(first, second, max_distance_m=25):
    distance = GEOD.inv(first[0], first[1], second[0], second[1])[2]
    return distance <= max_distance_m, distance


def geometry_audit(features, code, origin_feature, destination_feature):
    selected = [f for f in features if f["attributes"]["codigotramo"] == code]
    graph = defaultdict(list)
    all_length = 0.0
    projected_segments = []
    for feature in selected:
        for path in feature["geometry"]["paths"]:
            projected = list(PROJECT.itransform(path, errcheck=True))
            for a, b, pa, pb in zip(path, path[1:], projected, projected[1:]):
                if not all(math.isfinite(v) for v in (*a, *b, *pa, *pb)):
                    raise ValueError("Nonfinite geometry")
                x, y = tuple(round(v, 8) for v in a), tuple(round(v, 8) for v in b)
                length = GEOD.inv(*a, *b)[2]
                graph[x].append((y, length))
                graph[y].append((x, length))
                projected_segments.append((pa, pb))
                all_length += length
    unseen = set(graph)
    components = []
    while unseen:
        stack = [unseen.pop()]
        component = set(stack)
        while stack:
            for neighbor, _ in graph[stack.pop()]:
                if neighbor in unseen:
                    unseen.remove(neighbor)
                    component.add(neighbor)
                    stack.append(neighbor)
        components.append(component)
    by_id = {f["attributes"]["objectid"]: f for f in features}
    origin = tuple(round(v, 8) for v in by_id[origin_feature]["geometry"]["paths"][0][0])
    destination = tuple(round(v, 8) for v in by_id[destination_feature]["geometry"]["paths"][0][0])
    distances = {origin: 0}
    queue = [(0, origin)]
    while queue:
        distance, node = heapq.heappop(queue)
        if distance != distances[node]:
            continue
        if node == destination:
            break
        for neighbor, weight in graph[node]:
            candidate = distance + weight
            if candidate < distances.get(neighbor, math.inf):
                distances[neighbor] = candidate
                heapq.heappush(queue, (candidate, neighbor))
    result = {"road_code": code, "feature_ids": sorted(f["attributes"]["objectid"] for f in selected),
              "coordinate_vertices": len(graph), "component_sizes": sorted(map(len, components), reverse=True),
              "all_geometries_length_m": round(all_length, 3),
              "origin_reference": {"feature": origin_feature, "path": 0, "vertex": 0, "coordinates": origin},
              "destination_reference": {"feature": destination_feature, "path": 0, "vertex": 0, "coordinates": destination},
              "reference_anchors_connected_undirected": destination in distances,
              "undirected_distance_candidate_m": round(distances[destination], 3) if destination in distances else None,
              "driving_directions_validated": False, "routing_approved": False,
              "method": "WGS84 geodesic segments; coordinates rounded to 8 decimals; no gap snapping or invented connections"}
    if len(components) > 1:
        anchor_components = [next(c for c in components if anchor in c) for anchor in [origin, destination]]
        result["reference_anchor_component_sizes"] = list(map(len, anchor_components))
        # A gap is reported for inspection; this never adds an edge.
        if anchor_components[0] is not anchor_components[1]:
            ends = [[point for point in component if len({v for v, _ in graph[point]}) == 1]
                    for component in anchor_components]
            pairs = [(GEOD.inv(*a, *b)[2], a, b) for a in ends[0] for b in ends[1]]
            if pairs:
                gap, a, b = min(pairs)
                result["closest_dangling_endpoints_between_anchor_components"] = {
                    "distance_m": round(gap, 3), "from": a, "to": b, "automatically_connected": False}
    return result, projected_segments


def point_to_segments(point, segments):
    x, y = PROJECT.transform(*point, errcheck=True)
    best = math.inf
    for (ax, ay), (bx, by) in segments:
        dx, dy = bx - ax, by - ay
        denominator = dx * dx + dy * dy
        t = max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / denominator)) if denominator else 0
        best = min(best, math.hypot(x - ax - t * dx, y - ay - t * dy))
    return best


def publishable(checks):
    required = {"connectivity", "driving_directions", "distance", "toll_coverage", "tariffs", "time_method", "cost_model"}
    return all(checks.get(key) == "approved" for key in required)


def exemption_covers(review, category, travel_date):
    return (review.get("publication_type") == "numbered_signed_resolution"
            and category in review.get("categories", [])
            and date.fromisoformat(review["interval_start"]) <= date.fromisoformat(travel_date)
            < date.fromisoformat(review["interval_end_exclusive"]))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--require-routable", action="store_true")
    args = parser.parse_args()
    manifests = [verify_manifest(ROOT / "data/raw/20261127T232103707699Z"), verify_manifest(PILOT), verify_manifest(EXTRA)]
    review = json.loads((ROOT / "data/reviews/pilot_caribe_2026-11-27.json").read_text(encoding="utf-8"))
    registry = {entry.get("id", Path(entry["path"]).name): entry for manifest in manifests for entry in manifest["evidence"]}
    for item in review["pdf_reviews"]:
        evidence = registry[item["source_id"]]
        if evidence["sha256"] != item["reviewed_sha256"]:
            raise ValueError("PDF changed since visual review")
    exemption = next(r for r in review["pdf_reviews"] if r["source_id"] == "papiros_signed_20263040017945.pdf")
    if not exemption_covers(exemption, "I", review["as_of"]):
        raise ValueError("Papiros zero tariff not supported for review date/category")
    html = (PILOT / "rutacostera_tariffs.html").read_text(encoding="utf-8")
    costera = visible_text(html)
    operator_locations, utpn_rates = extract_utpn((EXTRA / "utpn_tariffs.html").read_text(encoding="utf-8"))
    invias = json.loads((BASE / "invias_peajes.json").read_text(encoding="utf-8"))
    ani = json.loads((BASE / "ani_tarifas.json").read_text(encoding="utf-8"))
    accepted = []
    for name, price in [("Marahuaco", 22200), ("Puerto Colombia", 20700), ("Papiros", 0)]:
        pattern = r"Peaje " + name + r"\s+I\)\s+Autos\s+(\$\s*[\d.]+)"
        match = re.search(pattern, costera)
        if not match or peso_amount(match[1]) != price:
            raise ValueError(f"Operator quote changed for {name}")
        tariff = next(r for r in ani if r["peaje"] == name.upper() and r["idcategoriatarifa"] == "I")
        if int(tariff["valor"]) != price:
            raise ValueError("ANI/operator tariff disagreement")
        accepted.append({"name": name.upper(), "category": "I", "amount_cop": price, "fosevi_already_included": True,
                         "reviewed_for_date": review["as_of"], "status": "approved_reference_tariff",
                         "approved_as_routable_edge": False,
                         "evidence": ["rutacostera_tariffs.html", "ani_tarifas"] + (["papiros_signed_20263040017945.pdf:8-9"] if price == 0 else [])})
    document_amounts = {r["name"]: r["amount_cop"] for r in review["caribe_category_I"]}
    for row in utpn_rates:
        name, price = row["nombre"], int(row["tarifa"])
        if document_amounts[name] != price:
            raise ValueError("Operator amount disagrees with reviewed signed resolution")
        matched_ani = next(r for r in ani if r["peaje"] == name and r["idcategoriatarifa"] == "I")
        matched_invias = next(r for r in invias if r["nombre_peaje"].upper() == name)
        if int(matched_ani["valor"]) != price or int(matched_invias["categoria_i"]) != price:
            raise ValueError("Ordinary toll tariff cross-source conflict")
        location = next(r for r in operator_locations if r["nombre"] == name)
        agrees, displacement = independent_station_ids(matched_invias["point"]["coordinates"],
                                                       (float(location["lng"]), float(location["lat"])))
        accepted.append({"name": name, "category": "I", "amount_cop": price, "fosevi_already_included": True,
                         "reviewed_for_date": review["as_of"], "status": "approved_reference_tariff",
                         "operator_id": location["id"], "invias_id": matched_invias["c_digo_peaje"],
                         "cross_source_location_difference_m": round(displacement, 3),
                         "coordinate_comparison_status": "approved_consistency_screen" if agrees else "pending_coordinate_conflict",
                         "operator_coordinates": [float(location["lng"]), float(location["lat"])],
                         "invias_coordinates": matched_invias["point"]["coordinates"],
                         "both_toll_directions_stated_by_invias": "Ambos sentidos" in matched_invias.get("sentido", ""),
                         "approved_as_routable_edge": False,
                         "evidence": ["utpn_tariffs.html", "caribe_final_20263040027835.pdf", "ani_tarifas", "invias_peajes"]})
    payload = json.loads((EXTRA / "roads_9006_90A01.json").read_text(encoding="utf-8"))
    expected = json.loads((EXTRA / "roads_9006_90A01_count.json").read_text(encoding="utf-8"))["count"]
    features = payload["features"]
    if payload.get("exceededTransferLimit") or len(features) != expected or payload.get("spatialReference", {}).get("wkid") != 4326:
        raise ValueError("Incomplete geometry capture or unexpected CRS")
    geometry = []
    corridor_segments = {}
    for code, first, last in [("9006", 513, 248), ("90A01", 424, 287)]:
        item, segments = geometry_audit(features, code, first, last)
        geometry.append(item)
        corridor_segments[code] = segments
    location_checks = []
    for name in ["BAYUNCA", "GALAPA", "MARAHUACO", "PUERTO COLOMBIA", "PAPIROS"]:
        row = next(r for r in invias if r["nombre_peaje"].upper() == name)
        location_checks.append({"name": name, "road_code": row["c_digo_tramo"],
                                "distance_to_corridor_geometry_m": round(point_to_segments(row["point"]["coordinates"], corridor_segments[row["c_digo_tramo"]]), 3),
                                "meaning": "geometric consistency only; not proof of charge by direction"})
    original_roads = json.loads((BASE / "invias_corredores_sample.json").read_text(encoding="utf-8"))
    original_ids = {f["attributes"]["objectid"] for f in original_roads}
    omitted = [f["attributes"]["objectid"] for f in features if f["attributes"]["objectid"] not in original_ids]
    omitted_records = [{k: f["attributes"].get(k) for k in ["objectid", "ruta", "codigotramo", "sector"]}
                       for f in features if f["attributes"]["objectid"] in omitted]
    gate = {"connectivity": "pending", "driving_directions": "pending", "distance": "pending",
            "toll_coverage": "pending", "tariffs": "approved", "time_method": "pending", "cost_model": "pending"}
    report = {"reviewed_for_date": review["as_of"], "scope": "Cartagena-Barranquilla corridors 9006 and 90A01; ordinary category I",
              "status": "partially_validated_not_routable", "approved_tariff_count": len(accepted),
              "reference_tariffs": accepted, "geometry": geometry, "station_geometry_checks": location_checks,
              "initial_filter_omitted_feature_ids": omitted, "rejected_uses": review["rejected_uses"],
              "initial_filter_omitted_records": omitted_records,
              "route_publication_gate": gate, "routable_release_approved": publishable(gate),
              "source_manifests": [str((f / "manifest.json").relative_to(ROOT)).replace("\\", "/") for f in [PILOT, EXTRA]],
              "blocking_conditions": ["Resolve and verify selected reference anchors and missing geometry connections",
                                      "Validate driving directions independently of polyline order",
                                      "Reconstruct ordered traversals and confirm complete toll coverage",
                                      "Establish driving-distance evidence and an explicitly estimated or observed time method",
                                      "Confirm that supported vehicle/category has no unmodelled history-dependent toll rule"]}
    OUTPUT.mkdir(parents=True, exist_ok=True)
    (OUTPUT / "validation_report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    (OUTPUT / "approved_reference_tariffs.json").write_text(json.dumps(accepted, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps({k: report[k] for k in ["status", "approved_tariff_count", "routable_release_approved", "initial_filter_omitted_feature_ids"]}, indent=2))
    print("REPORT", OUTPUT / "validation_report.json")
    return 2 if args.require_routable and not report["routable_release_approved"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
