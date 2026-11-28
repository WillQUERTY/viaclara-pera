"""Archive an OSM road-network extract, including original node IDs and restrictions."""
import argparse
import hashlib
import json
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
QUERY = """[out:json][timeout:40];
way["highway"~"^(motorway|trunk|primary|secondary|tertiary|unclassified|motorway_link|trunk_link|primary_link|secondary_link|tertiary_link)$"](10.30,-75.60,11.10,-74.72)->.roads;
rel(bw.roads)["type"="restriction"]->.restrictions;
(.roads;.restrictions;);
(._;>;);
out meta;
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--endpoint", default="https://overpass-api.de/api/interpreter")
    args = parser.parse_args()
    stamp = datetime.now(timezone.utc)
    folder = ROOT / "data/raw" / ("osm_directed_" + stamp.strftime("%Y%m%dT%H%M%S%fZ"))
    folder.mkdir(parents=True)
    url = args.endpoint + "?" + urllib.parse.urlencode({"data": QUERY})
    manifest = {"capture_id": folder.name, "query": QUERY, "purpose": "directed pilot experiment; source claims, not legal certification",
                "attribution": "© OpenStreetMap contributors", "license": "ODbL-1.0", "evidence": [], "errors": []}
    try:
        request = urllib.request.Request(url, headers={"User-Agent": "PERA-academic-data-validation/1.0", "Accept": "application/json"})
        with urllib.request.urlopen(request, timeout=50) as response:
            payload = response.read()
        target = folder / "network.json"
        target.write_bytes(payload)
        document = json.loads(payload)
        manifest["evidence"].append({"path": target.relative_to(ROOT).as_posix(), "source_url": url,
                                     "retrieved_at": datetime.now(timezone.utc).isoformat(),
                                     "sha256": hashlib.sha256(payload).hexdigest(), "bytes": len(payload),
                                     "source_data_timestamp": document.get("osm3s", {}).get("timestamp_osm_base"),
                                     "remark": document.get("remark")})
        if document.get("remark") or not document.get("elements"):
            raise ValueError("Incomplete or empty Overpass response")
    except Exception as error:
        manifest["errors"].append({"type": type(error).__name__, "message": str(error)})
    (folder / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps({"capture": str(folder), "evidence_count": len(manifest["evidence"]), "errors": manifest["errors"]}))
    if manifest["errors"]:
        raise SystemExit(2)


if __name__ == "__main__":
    main()
