"""Capture public source evidence. Does not publish a routable PERA dataset."""
from __future__ import annotations

import hashlib
import json
import re
import unicodedata
import urllib.parse
import urllib.request
from collections import Counter, defaultdict
from datetime import datetime, timezone
from decimal import Decimal, InvalidOperation
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = "https://www.datos.gov.co"
ANI = "https://aniscopiosig-server.ani.gov.co/arcgisserver/rest/services/OpenData/DatosAbiertos/FeatureServer/4"
ANI_LEGACY = "https://sig.ani.gov.co/arcgissrv/rest/services/3_DatosAbiertos/OpenDataICDE/MapServer/0"
ROADS = "https://hermes2.invias.gov.co/server/rest/services/MapaCarreteras/RedVial/FeatureServer/1"
ALLOWED = {"www.datos.gov.co", "sig.ani.gov.co", "hermes2.invias.gov.co", "aniscopiosig-server.ani.gov.co"}
MAX_BYTES = 25 * 1024 * 1024


class AllowedRedirects(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        check_url(newurl)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def check_url(url):
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme != "https" or parsed.hostname not in ALLOWED:
        raise ValueError("Destination outside configured public sources")


def name_key(value):
    normalized = unicodedata.normalize("NFKD", value or "")
    return re.sub(r"[^A-Z0-9]", "", "".join(c for c in normalized if not unicodedata.combining(c)).upper())


def numeric_id(value):
    try:
        number = Decimal(str(value))
        if not number.is_finite() or number < 0 or number != number.to_integral_value():
            return None
        return str(int(number))
    except (InvalidOperation, ValueError, TypeError):
        return None


def main():
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")
    raw = ROOT / "data" / "raw" / stamp
    staging = ROOT / "data" / "staging" / stamp
    raw.mkdir(parents=True)
    staging.mkdir(parents=True)
    evidence = []
    opener = urllib.request.build_opener(AllowedRedirects())

    def capture(label, base, params=None):
        url = base + (("?" + urllib.parse.urlencode(params)) if params else "")
        check_url(url)
        req = urllib.request.Request(url, headers={"User-Agent": "PERA-source-audit/0.1", "Accept": "application/json"})
        observed = datetime.now(timezone.utc).isoformat()
        with opener.open(req, timeout=30) as response:
            check_url(response.url)
            payload = response.read(MAX_BYTES + 1)
            if len(payload) > MAX_BYTES:
                raise ValueError("Response exceeds capture limit")
            headers = {k: response.headers.get(k) for k in ("Content-Type", "ETag", "Last-Modified")}
        path = raw / (label + ".json")
        path.write_bytes(payload)
        evidence.append({"path": str(path.relative_to(ROOT)).replace("\\", "/"), "url": url,
                         "retrieved_at": observed, "sha256": hashlib.sha256(payload).hexdigest(),
                         "bytes": len(payload), "headers": headers})
        result = json.loads(payload)
        if isinstance(result, dict) and "error" in result:
            raise ValueError(f"{label}: source API error {result['error']}")
        return result

    def table(label, resource):
        meta = capture(label + "_metadata", f"{DATA}/api/views/{resource}.json")
        base = f"{DATA}/resource/{resource}.json"
        expected = int(capture(label + "_count", base, {"$select": "count(*) AS count"})[0]["count"])
        rows = []
        for offset in range(0, expected, 1000):
            page = capture(f"{label}_page_{offset:06d}", base,
                           {"$limit": 1000, "$offset": offset, "$order": ":id"})
            rows.extend(page)
        after = capture(label + "_metadata_after", f"{DATA}/api/views/{resource}.json")
        final_count = int(capture(label + "_count_after", base, {"$select": "count(*) AS count"})[0]["count"])
        if len(rows) != expected or final_count != expected or meta.get("rowsUpdatedAt") != after.get("rowsUpdatedAt"):
            raise ValueError(f"{label}: source changed or pagination incomplete")
        (staging / (label + ".json")).write_text(json.dumps(rows, ensure_ascii=False, indent=2), encoding="utf-8")
        return rows, meta

    def layer(label, base, where, sample_limit=None):
        meta = capture(label + "_metadata", base, {"f": "json"})
        id_response = capture(label + "_ids", base + "/query", {"f": "json", "where": where, "returnIdsOnly": "true"})
        ids = sorted(id_response.get("objectIds") or [])
        chosen = ids if sample_limit is None else ids[:sample_limit]
        features = []
        oid = id_response.get("objectIdFieldName") or meta.get("objectIdField")
        for offset in range(0, len(chosen), 100):
            chunk = chosen[offset:offset + 100]
            page = capture(f"{label}_page_{offset:06d}", base + "/query",
                           {"f": "json", "objectIds": ",".join(map(str, chunk)), "outFields": "*",
                            "returnGeometry": "true", "outSR": "4326"})
            actual = [f["attributes"][oid] for f in page.get("features", [])]
            if page.get("exceededTransferLimit") or sorted(actual) != chunk:
                raise ValueError(f"{label}: incomplete object-ID page")
            if page.get("features") and page.get("spatialReference", {}).get("wkid") != 4326:
                raise ValueError(f"{label}: unexpected output CRS")
            features.extend(page.get("features", []))
        after = capture(label + "_ids_after", base + "/query", {"f": "json", "where": where, "returnIdsOnly": "true"})
        if sorted(after.get("objectIds") or []) != ids:
            raise ValueError(f"{label}: identity set changed during capture")
        (staging / (label + ".json")).write_text(json.dumps(features, ensure_ascii=False, indent=2), encoding="utf-8")
        return features, {"matching_count": len(ids), "captured": len(features), "where": where,
                          "complete_identity_set": sample_limit is None, "output_crs": 4326,
                          "source_crs": meta.get("extent", {}).get("spatialReference")}

    summary = {"capture_id": stamp, "status": "audit_only", "errors": [], "datasets": {}}
    try:
        for label, resource in (("dane_municipios", "gdxc-w37w"), ("ani_tarifas", "7gj8-j6i3"),
                                ("invias_peajes", "68qj-5xux")):
            rows, meta = table(label, resource)
            summary["datasets"][label] = {"resource": resource, "rows": len(rows), "license_id": meta.get("licenseId"),
                "rows_updated_at": meta.get("rowsUpdatedAt"), "complete_count_check": True}
        capture("invias_visualization_metadata", f"{DATA}/api/views/ax36-cggc.json")
        summary["ani_legacy_count"] = capture("ani_legacy_count", ANI_LEGACY + "/query",
                                              {"f": "json", "where": "1=1", "returnCountOnly": "true"})
        locations, info = layer("ani_peajes", ANI, "1=1")
        if not locations:
            raise ValueError("Selected ANI location source unexpectedly empty")
        summary["datasets"]["ani_peajes"] = info
        roads, info = layer("invias_corredores_sample", ROADS, "ruta IN ('90','80','88')")
        summary["datasets"]["invias_corredores_sample"] = info
        summary["fuel_sources"] = {}
        for resource, date_field in (("gjy9-tpph", "periodo"), ("x6id-4v3g", "fecharegistro")):
            meta = capture("fuel_" + resource + "_metadata", f"{DATA}/api/views/{resource}.json")
            capture("fuel_" + resource + "_sample", f"{DATA}/resource/{resource}.json", {"$limit": 2, "$order": ":id"})
            latest = capture("fuel_" + resource + "_latest", f"{DATA}/resource/{resource}.json",
                             {"$select": f"max({date_field}) AS latest"})
            summary["fuel_sources"][resource] = {"rows_updated_at": meta.get("rowsUpdatedAt"),
                "latest_observed_period": latest, "approved_as_current": False}

        rates = json.loads((staging / "ani_tarifas.json").read_text(encoding="utf-8"))
        by_id = defaultdict(list)
        for row in rates:
            key = numeric_id(row.get("idpeaje"))
            if key is not None:
                by_id[key].append(row)
        joined = []
        for feature in locations:
            a = feature["attributes"]
            key = numeric_id(a.get("IdPea"))
            matches = by_id.get(key, [])
            exact_name = bool(matches) and name_key(a.get("Nombre")) in {name_key(r.get("peaje")) for r in matches}
            joined.append({"objectid": a.get("OBJECTID"), "idpea_raw": a.get("IdPea"), "normalized_id": key,
                "name": a.get("Nombre"), "rate_names": sorted({r.get("peaje", "") for r in matches}),
                "matched_rate_rows": len(matches), "normalized_name_equal": exact_name,
                "status": "candidate_id_and_name" if exact_name else "review_required",
                "approved_for_routing": False})
        (staging / "ani_join_candidates.json").write_text(json.dumps(joined, ensure_ascii=False, indent=2), encoding="utf-8")
        duplicate_keys = Counter((r.get("idpeaje"), r.get("idcategoriatarifa")) for r in rates)
        summary["ani_join"] = {"locations": len(joined), "locations_with_id_match": sum(x["matched_rate_rows"] > 0 for x in joined),
            "locations_with_id_and_name_match": sum(x["normalized_name_equal"] for x in joined),
            "distinct_rate_tolls": len(by_id), "duplicate_toll_category_keys": sum(v > 1 for v in duplicate_keys.values()),
            "location_id_duplicates": {k: v for k, v in Counter(x["normalized_id"] for x in joined).items() if k is not None and v > 1},
            "rate_change_dates": sorted({r.get("ultimofechacambiopeaje", "") for r in rates})}
        invias = json.loads((staging / "invias_peajes.json").read_text(encoding="utf-8"))
        summary["invias_quality"] = {"zero_category_i": sum(Decimal(r.get("categoria_i", "0")) == 0 for r in invias),
            "missing_category_i": sum("categoria_i" not in r for r in invias),
            "has_effective_date_field": False, "zero_values_approved_as_free": False}
        summary["roads_quality"] = {"captured": len(roads), "review_status_values": dict(Counter(str(f["attributes"].get("revisionestado")) for f in roads)),
            "direction_field_in_source": False, "routable_graph_built": False}
        municipalities = json.loads((staging / "dane_municipios.json").read_text(encoding="utf-8"))
        target_codes = {"08001", "13001", "20001", "44001", "47001"}
        selected = [r for r in municipalities if str(r.get("cod_mpio", "")).zfill(5) in target_codes]
        if len(selected) != len(target_codes):
            raise ValueError("Territorial sample missing expected municipalities")
        (staging / "territorial_sample.json").write_text(json.dumps(selected, ensure_ascii=False, indent=2), encoding="utf-8")
        summary["territorial_sample"] = [{"code": r["cod_mpio"], "name": r["nom_mpio"]} for r in selected]
    except Exception as exc:
        summary["errors"].append(f"{type(exc).__name__}: {exc}")
    finally:
        (raw / "manifest.json").write_text(json.dumps({"capture_id": stamp, "evidence": evidence}, ensure_ascii=False, indent=2), encoding="utf-8")
        (staging / "audit_summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
        print(json.dumps(summary, ensure_ascii=True, indent=2))
        print("REPORT", staging / "audit_summary.json")
    return bool(summary["errors"])


if __name__ == "__main__":
    raise SystemExit(main())
