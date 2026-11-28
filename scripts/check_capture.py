"""Verify archived captures offline and normalize the territorial sample."""
import argparse
import hashlib
import json
from pathlib import Path

from source_normalization import dane_coordinate

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("capture_id")
    args = parser.parse_args()
    if not args.capture_id.isalnum():
        raise ValueError("Expected capture identifier")
    manifest_path = ROOT / "data/raw" / args.capture_id / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    for entry in manifest["evidence"]:
        path = (ROOT / entry["path"]).resolve()
        if not path.is_relative_to(ROOT):
            raise ValueError("Evidence path outside project")
        payload = path.read_bytes()
        if hashlib.sha256(payload).hexdigest() != entry["sha256"] or len(payload) != entry["bytes"]:
            raise ValueError(f"Evidence changed: {path}")
    stage = ROOT / "data/staging" / args.capture_id
    source = json.loads((stage / "territorial_sample.json").read_text(encoding="utf-8"))
    normalized = [{"source_municipality_code": row["cod_mpio"], "name": row["nom_mpio"],
                   "longitude": str(dane_coordinate(row["longitud"], "longitude")),
                   "latitude": str(dane_coordinate(row["latitud"], "latitude")),
                   "approved_as_road_access_point": False} for row in source]
    (stage / "territorial_sample_normalized.json").write_text(json.dumps(normalized, ensure_ascii=False, indent=2), encoding="utf-8")
    result = {"capture_id": args.capture_id, "verified_original_responses": len(manifest["evidence"]),
              "normalized_municipalities": len(normalized), "published_routable_dataset": False}
    (stage / "integrity_check.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
