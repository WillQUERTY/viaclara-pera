"""Check archived external driving-model references, without production routing."""
import json
import math
from pathlib import Path

from validate_pilot_data import GEOD, point_to_segments, PROJECT, verify_manifest

ROOT = Path(__file__).resolve().parents[1]
CAPTURE = ROOT / "data/raw/routing_reference_20261127T235123443265Z"
OSM_NODES = ROOT / "data/raw/osm_station_nodes_normalized_20261127T235341349278Z"
OUTPUT = ROOT / "data/validation/pilot_caribe_2026-11-27"


def check_reference(payload):
    if payload.get("code") != "Ok" or len(payload.get("routes", [])) != 1:
        raise ValueError("Expected one successful reference result")
    route = payload["routes"][0]
    coordinates = route["geometry"]["coordinates"]
    if len(route["legs"]) != 1 or len(coordinates) < 2:
        raise ValueError("Unsupported reference layout")
    if not all(len(c) == 2 and all(math.isfinite(v) for v in c) and -180 <= c[0] <= 180 and -90 <= c[1] <= 90 for c in coordinates):
        raise ValueError("Invalid reference coordinates")
    annotation = route["legs"][0]["annotation"]
    if len(annotation["distance"]) != len(coordinates) - 1:
        raise ValueError("Distance annotations do not align with coordinates")
    if any(not math.isfinite(v) or v < 0 for v in annotation["distance"]):
        raise ValueError("Invalid reference distance")
    if not math.isfinite(route["duration"]) or route["duration"] <= 0:
        raise ValueError("Invalid reference time estimate")
    measured = GEOD.line_length(*zip(*coordinates))
    error = abs(route["distance"] - measured) / measured
    annotation_error = abs(sum(annotation["distance"]) - route["distance"])
    if error > 0.001 or annotation_error > 0.2:
        raise ValueError("Reference reported distance disagrees with its geometry")
    if any(w["distance"] > 25 for w in payload["waypoints"]):
        raise ValueError("Reference snapped too far from requested anchors")
    return {"distance_m": route["distance"], "estimated_duration_s": route["duration"],
            "geodesic_geometry_length_m": round(measured, 3), "distance_geometry_error_percent": round(error * 100, 6),
            "coordinate_count": len(coordinates), "source_data_version": payload.get("data_version"),
            "accepted_as_external_model_reference": True, "accepted_as_current_road_truth": False,
            "time_kind": "external_driving_model_estimate_not_observed_traffic",
            "reference_only": True}


def main():
    manifest = verify_manifest(CAPTURE)
    rows = json.loads((ROOT / "data/staging/20261127T232103707699Z/invias_peajes.json").read_text(encoding="utf-8"))
    records = []
    for evidence in manifest["evidence"]:
        payload = json.loads((ROOT / evidence["path"]).read_text(encoding="utf-8"))
        result = check_reference(payload)
        result["id"] = evidence["id"]
        coords = payload["routes"][0]["geometry"]["coordinates"]
        projected = list(PROJECT.itransform(coords, errcheck=True))
        segments = list(zip(projected, projected[1:]))
        names = ["BAYUNCA", "GALAPA"] if evidence["id"].startswith("cordialidad") else ["MARAHUACO", "PUERTO COLOMBIA", "PAPIROS"]
        result["station_proximity_screen"] = [{"name": name, "distance_to_reference_line_m": round(point_to_segments(
            next(r["point"]["coordinates"] for r in rows if r["nombre_peaje"].upper() == name), segments), 3)} for name in names]
        result["toll_coverage_certified_by_proximity"] = False
        records.append(result)
    node_manifest = json.loads((OSM_NODES / "manifest.json").read_text(encoding="utf-8"))
    node_checks = []
    for entry in node_manifest["evidence"]:
        # Integrity checks cannot require an entirely successful capture: one node is Gone.
        import hashlib
        file = ROOT / entry["path"]
        content = file.read_bytes()
        if hashlib.sha256(content).hexdigest() != entry["sha256"]:
            raise ValueError("Altered OSM node evidence")
        node = json.loads(content)["elements"][0]
        road = "cordialidad" if entry["id"] in {"BAYUNCA", "GALAPA"} else "via_al_mar"
        payload = json.loads((CAPTURE / (road + "_forward.json")).read_text(encoding="utf-8"))
        route = payload["routes"][0]
        point = next(r["point"]["coordinates"] for r in rows if r["nombre_peaje"].upper() == entry["id"])
        coordinates = route["geometry"]["coordinates"]
        i = min(range(len(coordinates)), key=lambda k: GEOD.inv(*point, *coordinates[k])[2])
        error = GEOD.inv(*coordinates[i], node["lon"], node["lat"])[2]
        node_checks.append({"station": entry["id"], "node_id": str(node["id"]),
                            "reference_coordinate_to_node_difference_m": round(error, 3),
                            "osm_node_timestamp": node.get("timestamp"),
                            "index_to_node_join_accepted": error <= 5,
                            "barrier_tag_confirmed": node.get("tags", {}).get("barrier") == "toll_booth"})
    report = {"status": "validated_external_reference_only", "records": records,
              "osm_node_checks": node_checks, "osm_node_capture_errors": node_manifest["errors"],
              "source_version_available": all(r["source_data_version"] is not None for r in records),
              "routable_release_approved": False,
              "limits": ["External driving model, not official traffic or a PERA calculation",
                         "No data_version returned; retrieval date does not establish source freshness",
                         "Station proximity cannot establish complete toll charges",
                         "OSM node identity joins have discrepancies and cannot be imported by index without verification",
                         "Corridors use different physical anchors; totals cannot be ranked as identical origin/destination trips"]}
    OUTPUT.mkdir(parents=True, exist_ok=True)
    (OUTPUT / "driving_reference_report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps({"accepted_external_reference_records": len(records), "source_version_available": report["source_version_available"],
                      "routable_release_approved": False}, indent=2))


if __name__ == "__main__":
    main()
