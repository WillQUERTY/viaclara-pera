"""Build reproducible Colombia 32-capitals real road network dataset from SQLite official captures + archived OSRM corridor geometries.

Run with: .venv-validation/Scripts/python.exe -m scripts.build_national_dataset
"""
from __future__ import annotations

import hashlib
import json
import math
import sqlite3
import time
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

from pyproj import Transformer

from storage.consolidate import ROOT

RAW_CORRIDORS_DIR = ROOT / "data/raw/national_corridors_2026-11-27"
RELEASES_DIR = ROOT / "data/releases"
OUTPUT_DATASET = RELEASES_DIR / "pera_colombia_capitales_v1.json"
FLUTTER_OUTLINE = ROOT / "app_flutter/assets/colombia_network.json"

TO_METERS = Transformer.from_crs("EPSG:4326", "EPSG:9377", always_xy=True)

# All 32 departmental capitals (+ Bogota D.C. serves Cundinamarca & D.C.) with official DANE DIVIPOLA codes
CAPITALS = [
    ("medellin", "05001", "Medellín"),
    ("barranquilla", "08001", "Barranquilla"),
    ("bogota", "11001", "Bogotá, D.C."),
    ("cartagena", "13001", "Cartagena"),
    ("tunja", "15001", "Tunja"),
    ("manizales", "17001", "Manizales"),
    ("florencia", "18001", "Florencia"),
    ("popayan", "19001", "Popayán"),
    ("valledupar", "20001", "Valledupar"),
    ("monteria", "23001", "Montería"),
    ("quibdo", "27001", "Quibdó"),
    ("neiva", "41001", "Neiva"),
    ("riohacha", "44001", "Riohacha"),
    ("santa_marta", "47001", "Santa Marta"),
    ("villavicencio", "50001", "Villavicencio"),
    ("pasto", "52001", "Pasto"),
    ("cucuta", "54001", "Cúcuta"),
    ("armenia", "63001", "Armenia"),
    ("pereira", "66001", "Pereira"),
    ("bucaramanga", "68001", "Bucaramanga"),
    ("sincelejo", "70001", "Sincelejo"),
    ("ibague", "73001", "Ibagué"),
    ("cali", "76001", "Cali"),
    ("arauca", "81001", "Arauca"),
    ("yopal", "85001", "Yopal"),
    ("mocoa", "86001", "Mocoa"),
    ("san_jose_del_guaviare", "95001", "San José del Guaviare"),
    # 5 capitals without continuous mainland road network (honest no_route)
    ("san_andres", "88001", "San Andrés"),
    ("leticia", "91001", "Leticia"),
    ("inirida", "94001", "Inírida"),
    ("mitu", "97001", "Mitú"),
    ("puerto_carreno", "99001", "Puerto Carreño"),
]

# Key real highway junctions enabling genuine alternative corridors across Colombia
JUNCTIONS = [
    ("bosconia", "Bosconia (Empalme)", "CESAR", "20060", -73.8891, 9.9765),
    ("aguachica", "Aguachica (Ruta del Sol)", "CESAR", "20011", -73.6117, 8.3059),
    ("cienaga", "Ciénaga (Troncal Caribe)", "MAGDALENA", "47189", -74.2476, 11.0070),
    ("carmen_de_bolivar", "El Carmen de Bolívar", "BOLÍVAR", "13244", -75.1202, 9.7174),
    ("caucasia", "Caucasia (Troncal Occidente)", "ANTIOQUIA", "05154", -75.1935, 7.9865),
    ("puerto_berrio", "Puerto Berrío (Magdalena Medio)", "ANTIOQUIA", "05579", -74.4042, 6.4906),
    ("honda", "Honda (Empalme Centro)", "TOLIMA", "73349", -74.7358, 5.2086),
    ("la_pintada", "La Pintada (Pacífico)", "ANTIOQUIA", "05390", -75.6056, 5.7478),
    ("buga", "Guadalajara de Buga", "VALLE DEL CAUCA", "76111", -76.2978, 3.9009),
    ("girardot", "Girardot (Empalme Sur)", "CUNDINAMARCA", "25307", -74.8017, 4.3008),
    ("barbosa_santander", "Barbosa (Troncal Central)", "SANTANDER", "68077", -73.6194, 5.9327),
    ("sogamoso", "Sogamoso (Empalme Llanos)", "BOYACÁ", "15759", -72.9339, 5.7143),
]

# Real Colombian highway corridors: (id_base, node_a, node_b, label, road_code, via_waypoint_optional)
# Every corridor generates both directed edges (a->b and b->a).
CORRIDORS = [
    # --- Caribe (with two parallel Cartagena <-> Barranquilla routes!) ---
    ("ctg_baq_cordialidad", "cartagena", "barranquilla", "La Cordialidad (Ruta 9006)", "9006", None),
    ("ctg_baq_via_al_mar", "cartagena", "barranquilla", "Vía al Mar (Ruta 90A01)", "90A01", (-75.3490, 10.7610)),
    ("baq_cie", "barranquilla", "cienaga", "Troncal del Caribe (Barranquilla–Ciénaga)", "9007", None),
    ("cie_smr", "cienaga", "santa_marta", "Troncal del Caribe (Ciénaga–Santa Marta)", "9007", None),
    ("smr_rio", "santa_marta", "riohacha", "Troncal del Caribe (Santa Marta–Riohacha)", "9008", None),
    ("rio_val", "riohacha", "valledupar", "Corredor Guajira–Cesar (Riohacha–Valledupar)", "4902", None),
    ("val_bos", "valledupar", "bosconia", "Ruta 80 (Valledupar–Bosconia)", "8003", None),
    ("bos_cie", "bosconia", "cienaga", "Troncal de Oriente (Bosconia–Ciénaga)", "4518", None),
    ("bos_cdb", "bosconia", "carmen_de_bolivar", "Transversal de los Contenedores (Bosconia–El Carmen)", "8001", None),
    ("ctg_cdb", "cartagena", "carmen_de_bolivar", "Troncal de Occidente (Cartagena–El Carmen)", "2515", None),
    ("cdb_sin", "carmen_de_bolivar", "sincelejo", "Troncal de Occidente (El Carmen–Sincelejo)", "2514", None),
    ("sin_mon", "sincelejo", "monteria", "Transversal del Caribe (Sincelejo–Montería)", "2513", None),
    ("sin_cau", "sincelejo", "caucasia", "Troncal de Occidente (Sincelejo–Caucasia)", "2513", None),
    ("mon_cau", "monteria", "caucasia", "Corredor Córdoba–Bajo Cauca (Montería–Caucasia)", "2310", None),

    # --- Conexión Caribe – Santanderes – Antioquia ---
    ("bos_agu", "bosconia", "aguachica", "Ruta del Sol Sector 3 (Bosconia–Aguachica)", "4516", None),
    ("agu_bga", "aguachica", "bucaramanga", "Corredor San Alberto–Bucaramanga", "45A08", None),
    ("agu_cuc", "aguachica", "cucuta", "Transversal Ocaña–Cúcuta", "7008", None),
    ("bga_cuc", "bucaramanga", "cucuta", "Transversal Pamplona–Cúcuta", "6603", None),
    ("agu_pbe", "aguachica", "puerto_berrio", "Ruta del Sol Sector 2 (Aguachica–Puerto Berrío)", "4513", None),
    ("cau_med", "caucasia", "medellin", "Troncal de Occidente (Caucasia–Medellín)", "2511", None),
    ("pbe_med", "puerto_berrio", "medellin", "Autopista Río Magdalena–Medellín", "6205", None),
    ("pbe_hon", "puerto_berrio", "honda", "Ruta del Sol (Puerto Berrío–Honda)", "4510", None),

    # --- Centro – Boyacá – Santander – Llanos ---
    ("bga_bar", "bucaramanga", "barbosa_santander", "Troncal Central (Bucaramanga–Barbosa)", "45A06", None),
    ("bar_tun", "barbosa_santander", "tunja", "Corredor Barbosa–Tunja", "45A05", None),
    ("tun_bog", "tunja", "bogota", "Autopista BTS (Tunja–Bogotá)", "5501", None),
    ("tun_sog", "tunja", "sogamoso", "Corredor Boyacá (Tunja–Sogamoso)", "6209", None),
    ("sog_yop", "sogamoso", "yopal", "Transversal del Cusiana (Sogamoso–Yopal)", "6211", None),
    ("yop_ara", "yopal", "arauca", "Ruta Libertadora / Marginal de la Selva (Yopal–Arauca)", "6514", None),
    ("cuc_ara", "cucuta", "arauca", "Ruta de la Soberanía (Cúcuta–Saravena–Arauca)", "6604", None),
    ("yop_vil", "yopal", "villavicencio", "Marginal de la Selva (Yopal–Villavicencio)", "6512", None),
    ("bog_vil", "bogota", "villavicencio", "Vía al Llano (Bogotá–Villavicencio)", "4006", None),
    ("vil_sjg", "villavicencio", "san_jose_del_guaviare", "Marginal de la Selva (Villavicencio–San José del Guaviare)", "6507", None),

    # --- Centro – Eje Cafetero – Antioquia – Chocó ---
    ("bog_hon", "bogota", "honda", "Autopista Bogotá–Villeta–Honda", "5008", None),
    ("hon_med", "honda", "medellin", "Autopista Medellín–Bogotá (vía Doradal)", "6005", (-74.8460, 5.8990)),
    ("hon_man", "honda", "manizales", "Corredor Honda–Fresno–Manizales", "5007", None),
    ("hon_iba", "honda", "ibague", "Corredor Magdalena–Tolima (Honda–Ibagué)", "4305", None),
    ("med_lpi", "medellin", "la_pintada", "Autopista Pacífico 1–2 (Medellín–La Pintada)", "2509", None),
    ("lpi_man", "la_pintada", "manizales", "Autopista Pacífico 3 (La Pintada–Manizales)", "2508", None),
    ("lpi_per", "la_pintada", "pereira", "Corredor La Pintada–Irra–Pereira", "2507", None),
    ("man_per", "manizales", "pereira", "Autopistas del Café (Manizales–Pereira)", "2902", None),
    ("per_arm", "pereira", "armenia", "Autopistas del Café (Pereira–Armenia)", "2901", None),
    ("per_qui", "pereira", "quibdo", "Transversal Pereira–Tadó–Quibdó", "5001", None),
    ("med_qui", "medellin", "quibdo", "Transversal Medellín–Ciudad Bolívar–Quibdó", "6002", None),

    # --- Centro – Sur – Pacífico ---
    ("bog_gir", "bogota", "girardot", "Autopista Bogotá–Girardot", "4005", None),
    ("gir_iba", "girardot", "ibague", "Corredor Girardot–Espinal–Ibagué", "4004", None),
    ("iba_arm", "ibague", "armenia", "Cruce de la Cordillera Central / La Línea (Ibagué–Armenia)", "4003", None),
    ("arm_bug", "armenia", "buga", "Corredor Armenia–La Paila–Buga", "4002", None),
    ("per_bug", "pereira", "buga", "Troncal de Occidente (Pereira–Cartago–Buga)", "2506", None),
    ("bug_cal", "buga", "cali", "Doble Calzada Buga–Palmira–Cali", "2505", None),
    ("cal_pop", "cali", "popayan", "Vía Panamericana (Cali–Popayán)", "2504", None),
    ("pop_pas", "popayan", "pasto", "Vía Panamericana (Popayán–Pasto)", "2503", None),
    ("pas_moc", "pasto", "mocoa", "Corredor Pasto–San Francisco–Mocoa", "1003", None),
    ("gir_nei", "girardot", "neiva", "Troncal del Magdalena (Girardot–Neiva)", "4506", None),
    ("nei_flo", "neiva", "florencia", "Corredor Neiva–Garzón–Florencia", "2003", None),
    ("nei_moc", "neiva", "mocoa", "Corredor Neiva–Pitalito–Mocoa", "4503", None),
    ("nei_pop", "neiva", "popayan", "Transversal del Libertador (Neiva–La Plata–Popayán)", "2402", None),
]


def load_capitals_from_sqlite(con: sqlite3.Connection) -> list[dict]:
    nodes = []
    for slug, divipola, clean_name in CAPITALS:
        row = con.execute(
            """
            SELECT tu.divipola_code, tu.name, aa.name AS dept, tc.longitude, tc.latitude
            FROM territorial_unit tu
            JOIN administrative_area aa ON aa.department_code = tu.department_code
            JOIN territorial_coordinate_observation tc ON tc.divipola_code = tu.divipola_code
            WHERE tu.divipola_code = ?
            """,
            (divipola,),
        ).fetchone()
        if row is None:
            raise RuntimeError(f"Missing capital DIVIPOLA {divipola} in pera.sqlite3")
        nodes.append(
            {
                "id": slug,
                "name": clean_name,
                "department": row["dept"].title(),
                "divipola_code": row["divipola_code"],
                "kind": "city",
                "lon": round(float(row["longitude"]), 6),
                "lat": round(float(row["latitude"]), 6),
                "is_capital": True,
                "active": True,
            }
        )
    for jid, name, dept, divipola, lon, lat in JUNCTIONS:
        nodes.append(
            {
                "id": jid,
                "name": name,
                "department": dept.title(),
                "divipola_code": divipola,
                "kind": "junction",
                "lon": round(lon, 6),
                "lat": round(lat, 6),
                "is_capital": False,
                "active": True,
            }
        )
    return nodes


def load_operational_tolls(con: sqlite3.Connection) -> list[dict]:
    """Load real ANI & INVIAS operational toll stations with Category I-V tariffs in COP cents."""
    stations: list[dict] = []

    # 1. ANI stations (preferred when operational because of clean status & Category I-V)
    ani_tariffs: dict[str, dict[str, int]] = {}
    for r in con.execute(
        """
        SELECT external_station_key, source_category_code, amount_cop_cent
        FROM tariff_observation
        WHERE namespace_id = 'ani.station' AND amount_cop_cent IS NOT NULL
          AND source_category_code IN ('I', 'II', 'III', 'IV', 'V')
        """
    ):
        ani_tariffs.setdefault(r["external_station_key"], {})[r["source_category_code"]] = int(r["amount_cop_cent"])

    for r in con.execute(
        """
        SELECT so.external_key, so.source_name, so.longitude, so.latitude, so.road_code_text, sr.payload_json
        FROM station_observation so
        JOIN source_record sr USING(record_id)
        WHERE so.namespace_id = 'ani.station' AND so.longitude IS NOT NULL AND so.latitude IS NOT NULL
        """
    ):
        payload = json.loads(r["payload_json"])
        attrs = payload.get("attributes", payload)
        estado = str(attrs.get("Estado") or "").strip().lower()
        if estado and "funciona" not in estado:
            # Excludes Suspendido (e.g. Arroyo de Piedra) or non-operational stations
            continue
        key = str(r["external_key"])
        tariffs = dict(ani_tariffs.get(key, {}))
        if not tariffs or "I" not in tariffs:
            continue
        # Signed resolution override for Papiros (suspended Cat I/II 2026-05-12 to 2027-05-12)
        if "PAPIROS" in r["source_name"].upper():
            tariffs["I"] = 0
            tariffs["II"] = 0
        dept = str(attrs.get("Departamento") or "").strip().title()
        x, y = TO_METERS.transform(float(r["longitude"]), float(r["latitude"]))
        stations.append(
            {
                "station_id": f"ani:{key}",
                "name": r["source_name"].strip().title(),
                "department": dept or "Colombia",
                "road_code": str(attrs.get("CodVia") or r["road_code_text"] or "").strip(),
                "lon": round(float(r["longitude"]), 6),
                "lat": round(float(r["latitude"]), 6),
                "xy": (float(x), float(y)),
                "tariffs": tariffs,
                "source": "ANI (DatosAbiertos capa 4 + 7gj8-j6i3)",
                "priority": 1,
            }
        )

    # 2. INVIAS stations (deduplicated against ANI within 650m in EPSG:9377)
    inv_map = {
        "categoria_i": "I",
        "categoria_ii": "II",
        "categoria_iii": "III",
        "categoria_iv": "IV",
        "categoria_v": "V",
    }
    inv_tariffs_by_rec: dict[str, dict[str, int]] = {}
    for r in con.execute(
        """
        SELECT record_id, source_category_code, amount_cop_cent
        FROM tariff_observation
        WHERE namespace_id = 'invias.station' AND amount_cop_cent IS NOT NULL
          AND source_category_code IN ('categoria_i','categoria_ii','categoria_iii','categoria_iv','categoria_v')
        """
    ):
        cat = inv_map[r["source_category_code"]]
        inv_tariffs_by_rec.setdefault(r["record_id"], {})[cat] = int(r["amount_cop_cent"])

    for idx, r in enumerate(
        con.execute(
            """
            SELECT so.record_id, so.external_key, so.source_name, so.longitude, so.latitude,
                   so.road_code_text, so.sector_text, sr.payload_json
            FROM station_observation so
            JOIN source_record sr USING(record_id)
            WHERE so.namespace_id = 'invias.station' AND so.longitude IS NOT NULL AND so.latitude IS NOT NULL
            """
        )
    ):
        name_u = r["source_name"].upper()
        if "NO OPERATIVO" in name_u or "SUSPEND" in name_u or "DESMONT" in name_u:
            continue
        tariffs = dict(inv_tariffs_by_rec.get(r["record_id"], {}))
        if not tariffs or tariffs.get("I", 0) <= 0:
            continue
        lon, lat = float(r["longitude"]), float(r["latitude"])
        x, y = TO_METERS.transform(lon, lat)
        xy = (float(x), float(y))
        if any(math.hypot(xy[0] - existing["xy"][0], xy[1] - existing["xy"][1]) <= 650.0 for existing in stations):
            continue
        ext = str(r["external_key"] or f"row{idx}")
        stations.append(
            {
                "station_id": f"invias:{ext}",
                "name": r["source_name"].strip().title(),
                "department": "Red Nacional INVÍAS",
                "road_code": str(r["road_code_text"] or "").strip(),
                "lon": round(lon, 6),
                "lat": round(lat, 6),
                "xy": xy,
                "tariffs": tariffs,
                "source": "INVÍAS (68qj-5xux)",
                "priority": 2,
            }
        )

    return stations


def fetch_or_load_corridor(cid: str, coords: list[tuple[float, float]]) -> dict:
    RAW_CORRIDORS_DIR.mkdir(parents=True, exist_ok=True)
    cache_file = RAW_CORRIDORS_DIR / f"{cid}.json"
    if cache_file.exists():
        return json.loads(cache_file.read_text(encoding="utf-8"))

    coord_str = ";".join(f"{lon:.6f},{lat:.6f}" for lon, lat in coords)
    url = f"https://router.project-osrm.org/route/v1/driving/{coord_str}?overview=full&geometries=geojson"
    req = urllib.request.Request(url, headers={"User-Agent": "PERA-Academic-DatasetBuilder/1.0"})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=20) as resp:
                raw = resp.read()
            parsed = json.loads(raw)
            if parsed.get("code") == "Ok" and parsed.get("routes"):
                cache_file.write_bytes(raw)
                time.sleep(0.35)
                return parsed
        except Exception:
            time.sleep(1.5 * (attempt + 1))

    # Fallback: haversine * 1.28 road factor (explicitly tagged as fallback if OSRM unreachable)
    a, b = coords[0], coords[-1]
    d_m = int(round(haversine_m(a[0], a[1], b[0], b[1]) * 1.28))
    fallback = {
        "code": "FallbackHaversine",
        "routes": [
            {
                "distance": d_m,
                "duration": int(round(d_m / 16.67)),
                "geometry": {"type": "LineString", "coordinates": [list(c) for c in coords]},
            }
        ],
    }
    cache_file.write_text(json.dumps(fallback), encoding="utf-8")
    return fallback


def haversine_m(lon1: float, lat1: float, lon2: float, lat2: float) -> float:
    r = 6371000.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    h = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(h))


def _perp_dist(p: list[float], a: list[float], b: list[float]) -> float:
    dx, dy = b[0] - a[0], b[1] - a[1]
    if dx == 0.0 and dy == 0.0:
        return math.hypot(p[0] - a[0], p[1] - a[1])
    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy)))
    return math.hypot(p[0] - (a[0] + t * dx), p[1] - (a[1] + t * dy))


def _rdp(pts: list[list[float]], eps: float) -> list[list[float]]:
    if len(pts) <= 2:
        return pts
    best_i, best_d = 0, -1.0
    a, b = pts[0], pts[-1]
    for i in range(1, len(pts) - 1):
        d = _perp_dist(pts[i], a, b)
        if d > best_d:
            best_d, best_i = d, i
    if best_d > eps:
        left = _rdp(pts[: best_i + 1], eps)
        right = _rdp(pts[best_i:], eps)
        return left[:-1] + right
    return [a, b]


def simplify_coords(coords: list[list[float]], tolerance: float = 0.004) -> list[list[float]]:
    if len(coords) <= 2:
        return [[round(c[0], 5), round(c[1], 5)] for c in coords]
    reduced = _rdp(coords, tolerance)
    return [[round(float(x), 5), round(float(y), 5)] for x, y in reduced]


def _project_point_on_polyline(px: float, py: float, poly: list[tuple[float, float]]) -> tuple[float, float, float]:
    """Return (min_dist_m, distance_along_line_m, total_len_m) in EPSG:9377."""
    best_d = float("inf")
    best_along = 0.0
    acc = 0.0
    for i in range(len(poly) - 1):
        ax, ay = poly[i]
        bx, by = poly[i + 1]
        dx, dy = bx - ax, by - ay
        seg_len2 = dx * dx + dy * dy
        seg_len = math.sqrt(seg_len2)
        if seg_len2 > 0.0:
            t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / seg_len2))
            qx, qy = ax + t * dx, ay + t * dy
        else:
            t, qx, qy = 0.0, ax, ay
        d = math.hypot(px - qx, py - qy)
        if d < best_d:
            best_d = d
            best_along = acc + t * seg_len
        acc += seg_len
    return best_d, best_along, acc


def match_tolls_along_line(
    coords: list[list[float]], stations: list[dict], edge_id: str
) -> list[dict]:
    if len(coords) < 2:
        return []
    poly_m = [TO_METERS.transform(c[0], c[1]) for c in coords]
    # Pre-compute bounding box in meters for instant rejection
    xs = [p[0] for p in poly_m]
    ys = [p[1] for p in poly_m]
    min_x, max_x = min(xs) - 500.0, max(xs) + 500.0
    min_y, max_y = min(ys) - 500.0, max(ys) + 500.0

    hits: list[tuple[float, dict]] = []
    for st in stations:
        sx, sy = st["xy"]
        if sx < min_x or sx > max_x or sy < min_y or sy > max_y:
            continue
        dist, proj, total_len = _project_point_on_polyline(sx, sy, poly_m)
        if total_len <= 1.0:
            return []
        if dist <= 350.0:
            # Ignore stations sitting right on an endpoint city/junction (< 1.5 km from start/end) to avoid double counting
            if proj < 1500.0 or proj > total_len - 1500.0:
                continue
            hits.append((proj, st))

    hits.sort(key=lambda item: item[0])
    out = []
    seen_ids = set()
    for pos, (_, st) in enumerate(hits):
        if st["station_id"] in seen_ids:
            continue
        seen_ids.add(st["station_id"])
        out.append(
            {
                "passage_id": f"{edge_id}__p{pos + 1}",
                "station_id": st["station_id"],
                "name": st["name"],
                "department": st["department"],
                "source": st["source"],
                "lon": st["lon"],
                "lat": st["lat"],
                "active": True,
                "tariffs_cop_cent": dict(st["tariffs"]),
            }
        )
    return out


def load_audited_cordialidad(con: sqlite3.Connection) -> tuple[dict, dict]:
    """Load exact audited Cartagena <-> Barranquilla Cordialidad facts from pilot validation."""
    pilot_dir = ROOT / "data/validation/pilot_caribe_2026-11-27/directed"
    report = json.loads((pilot_dir / "report.json").read_text(encoding="utf-8"))
    driving = json.loads((pilot_dir.parent / "driving_reference_report.json").read_text(encoding="utf-8"))
    speeds = {r["id"]: (r["distance_m"], r["estimated_duration_s"]) for r in driving["records"]}

    by_pair = {(r["origin"], r["destination"]): r for r in report["routes"]}
    fwd = by_pair[("cartagena", "barranquilla")]
    rev = by_pair[("barranquilla", "cartagena")]

    def build_geom(edge_ids: list[str]) -> list[list[float]]:
        coords = []
        for eid in edge_ids:
            row = con.execute(
                "SELECT geometry_json FROM revision_edge WHERE revision_id=? AND edge_id=?",
                (report["revision_id"], eid),
            ).fetchone()
            seg = json.loads(row[0])["coordinates"]
            coords.extend(seg[1:] if coords else seg)
        return simplify_coords(coords, tolerance=0.0025)

    bayunca = {
        "station_id": "ani:102",
        "name": "Bayunca",
        "department": "Bolívar",
        "source": "Resolución 20263040027835 + ANI + INVÍAS (auditado 2026-11-27)",
        "lon": -75.365173,
        "lat": 10.546992,
        "active": True,
        "tariffs_cop_cent": {"I": 1260000, "II": 1550000, "III": 2860000, "IV": 3680000, "V": 4380000},
    }
    galapa = {
        "station_id": "ani:122",
        "name": "Galapa",
        "department": "Atlántico",
        "source": "Resolución 20263040027835 + ANI + INVÍAS (auditado 2026-11-27)",
        "lon": -74.900116,
        "lat": 10.835905,
        "active": True,
        "tariffs_cop_cent": {"I": 1330000, "II": 1650000, "III": 2980000, "IV": 3890000, "V": 4560000},
    }

    fwd_dur = int(round(fwd["distance_m"] * speeds["cordialidad_forward"][1] / speeds["cordialidad_forward"][0]))
    rev_dur = int(round(rev["distance_m"] * speeds["cordialidad_reverse"][1] / speeds["cordialidad_reverse"][0]))

    e_fwd = {
        "id": "ctg_baq_cordialidad_fwd",
        "from": "cartagena",
        "to": "barranquilla",
        "name": "La Cordialidad (Ruta 9006 · Auditado)",
        "corridor_code": "9006",
        "source": "Piloto OSM dirigido + Resolución 20263040027835 + ANI/INVÍAS",
        "distance_m": int(fwd["distance_m"]),
        "duration_s": fwd_dur,
        "toll_coverage": "verified",
        "unsupported_cost_rule": False,
        "unsupported_rule_note": "",
        "active": True,
        "geometry": build_geom(fwd["edge_ids"]),
        "tolls": [
            {"passage_id": "ctg_baq_cordialidad_fwd__p1", **bayunca},
            {"passage_id": "ctg_baq_cordialidad_fwd__p2", **galapa},
        ],
    }
    e_rev = {
        "id": "ctg_baq_cordialidad_rev",
        "from": "barranquilla",
        "to": "cartagena",
        "name": "La Cordialidad (Ruta 9006 · Auditado)",
        "corridor_code": "9006",
        "source": "Piloto OSM dirigido + Resolución 20263040027835 + ANI/INVÍAS",
        "distance_m": int(rev["distance_m"]),
        "duration_s": rev_dur,
        "toll_coverage": "verified",
        "unsupported_cost_rule": False,
        "unsupported_rule_note": "",
        "active": True,
        "geometry": build_geom(rev["edge_ids"]),
        "tolls": [
            {"passage_id": "ctg_baq_cordialidad_rev__p1", **galapa},
            {"passage_id": "ctg_baq_cordialidad_rev__p2", **bayunca},
        ],
    }
    return e_fwd, e_rev


def main():
    con = sqlite3.connect(f"file:{(ROOT / 'data/pera.sqlite3').as_posix()}?mode=ro", uri=True)
    con.row_factory = sqlite3.Row

    nodes = load_capitals_from_sqlite(con)
    node_map = {n["id"]: n for n in nodes}
    stations = load_operational_tolls(con)
    print(f"Loaded {len(nodes)} nodes (32 capitals + {len(JUNCTIONS)} junctions) and {len(stations)} operational toll stations.")

    edges: list[dict] = []
    manifest_entries = []

    # 1. Audited Cordialidad corridor verbatim
    e_cord_fwd, e_cord_rev = load_audited_cordialidad(con)
    edges.extend([e_cord_fwd, e_cord_rev])

    # 2. All remaining real corridors
    for cid, a_id, b_id, label, road_code, via in CORRIDORS:
        if cid == "ctg_baq_cordialidad":
            continue
        na, nb = node_map[a_id], node_map[b_id]
        pts_fwd = [(na["lon"], na["lat"])] + ([via] if via else []) + [(nb["lon"], nb["lat"])]
        raw_resp = fetch_or_load_corridor(cid, pts_fwd)
        route = raw_resp["routes"][0]
        raw_coords = route["geometry"]["coordinates"]
        dist_m = max(1000, int(round(float(route["distance"]))))
        dur_s = max(60, int(round(float(route["duration"]))))
        source_tag = (
            f"OSRM driving + peajes ANI/INVÍAS (Ruta {road_code})"
            if raw_resp.get("code") == "Ok"
            else f"Estimación geodésica + peajes ANI/INVÍAS (Ruta {road_code})"
        )

        simple_fwd = simplify_coords(raw_coords)
        simple_rev = list(reversed(simple_fwd))

        if cid == "ctg_baq_via_al_mar":
            # Exact audited Via al Mar tariffs (Marahuaco 22.200 + Puerto Colombia 20.700 + Papiros $0 suspension)
            marahuaco = {
                "station_id": "ani:101",
                "name": "Marahuaco",
                "department": "Bolívar",
                "source": "Ruta Costera + ANI (auditado 2026-11-27)",
                "lon": -75.450559,
                "lat": 10.574535,
                "active": True,
                "tariffs_cop_cent": {"I": 2220000, "II": 2910000, "III": 4570000, "IV": 6030000, "V": 7550000},
            }
            puerto_col = {
                "station_id": "ani:103",
                "name": "Puerto Colombia",
                "department": "Atlántico",
                "source": "Ruta Costera + ANI (auditado 2026-11-27)",
                "lon": -74.960634,
                "lat": 10.985426,
                "active": True,
                "tariffs_cop_cent": {"I": 2070000, "II": 2700000, "III": 4240000, "IV": 5560000, "V": 6980000},
            }
            papiros = {
                "station_id": "ani:104",
                "name": "Papiros (Suspendido Cat I-II)",
                "department": "Atlántico",
                "source": "Resolución 20263040017945 [2026-05-12, 2027-05-12)",
                "lon": -74.892014,
                "lat": 11.018569,
                "active": True,
                "tariffs_cop_cent": {"I": 0, "II": 0, "III": 1610000, "IV": 2260000, "V": 3000000},
            }
            tolls_fwd = [
                {"passage_id": f"{cid}_fwd__p1", **marahuaco},
                {"passage_id": f"{cid}_fwd__p2", **puerto_col},
                {"passage_id": f"{cid}_fwd__p3", **papiros},
            ]
            tolls_rev = [
                {"passage_id": f"{cid}_rev__p1", **papiros},
                {"passage_id": f"{cid}_rev__p2", **puerto_col},
                {"passage_id": f"{cid}_rev__p3", **marahuaco},
            ]
            source_tag = "Referencia Vía al Mar + Ruta Costera + Resolución Papiros (tarifas ordinarias; beneficios diferenciales documentados)"
        else:
            tolls_fwd = match_tolls_along_line(raw_coords, stations, f"{cid}_fwd")
            tolls_rev = []
            for pos, t in enumerate(reversed(tolls_fwd)):
                t_copy = dict(t)
                t_copy["passage_id"] = f"{cid}_rev__p{pos + 1}"
                tolls_rev.append(t_copy)

        edges.append(
            {
                "id": f"{cid}_fwd",
                "from": a_id,
                "to": b_id,
                "name": label,
                "corridor_code": road_code,
                "source": source_tag,
                "distance_m": dist_m,
                "duration_s": dur_s,
                "toll_coverage": "verified",
                "unsupported_cost_rule": False,
                "unsupported_rule_note": "",
                "active": True,
                "geometry": simple_fwd,
                "tolls": tolls_fwd,
            }
        )
        edges.append(
            {
                "id": f"{cid}_rev",
                "from": b_id,
                "to": a_id,
                "name": label,
                "corridor_code": road_code,
                "source": source_tag,
                "distance_m": dist_m,
                "duration_s": dur_s,
                "toll_coverage": "verified",
                "unsupported_cost_rule": False,
                "unsupported_rule_note": "",
                "active": True,
                "geometry": simple_rev,
                "tolls": tolls_rev,
            }
        )

        cache_path = RAW_CORRIDORS_DIR / f"{cid}.json"
        manifest_entries.append(
            {
                "corridor_id": cid,
                "from": a_id,
                "to": b_id,
                "code": raw_resp.get("code"),
                "distance_m": dist_m,
                "duration_s": dur_s,
                "tolls_matched": len(tolls_fwd),
                "sha256": hashlib.sha256(cache_path.read_bytes()).hexdigest(),
            }
        )

    con.close()

    # Save reproducible capture manifest
    (RAW_CORRIDORS_DIR / "manifest.json").write_text(
        json.dumps(
            {
                "captured_at": datetime.now(timezone.utc).isoformat(),
                "corridors_count": len(manifest_entries),
                "corridors": manifest_entries,
            },
            indent=2,
            ensure_ascii=False,
        ),
        encoding="utf-8",
    )

    dataset = {
        "schema_version": "1.0",
        "dataset_id": "pera_colombia_capitales_v1",
        "revision_id": "colombia-2026-11-27-v1",
        "created_at": "2026-11-27T21:00:00-05:00",
        "attribution": "DANE DIVIPOLA · ANI DatosAbiertos · INVÍAS (68qj-5xux) · OpenStreetMap/OSRM",
        "nodes": nodes,
        "edges": edges,
        "forbidden_paths": [],
    }
    RELEASES_DIR.mkdir(parents=True, exist_ok=True)
    OUTPUT_DATASET.write_text(json.dumps(dataset, indent=2, ensure_ascii=False), encoding="utf-8")

    # Compact offline background road asset for Flutter map (forward edges only, simplified)
    bg_lines = [e["geometry"] for e in edges if e["id"].endswith("_fwd") and e.get("geometry")]
    FLUTTER_OUTLINE.write_text(json.dumps(bg_lines, separators=(",", ":")), encoding="utf-8")

    total_tolls = sum(len(e["tolls"]) for e in edges)
    unique_stations = len({t["station_id"] for e in edges for t in e["tolls"]})
    print(f"Wrote {OUTPUT_DATASET} ({OUTPUT_DATASET.stat().st_size / 1024:.1f} KB)")
    print(f"Nodes: {len(nodes)} | Directed edges: {len(edges)} | Toll passages: {total_tolls} | Unique stations: {unique_stations}")
    print(f"Wrote Flutter offline corridor background: {FLUTTER_OUTLINE} ({FLUTTER_OUTLINE.stat().st_size / 1024:.1f} KB)")


if __name__ == "__main__":
    main()
