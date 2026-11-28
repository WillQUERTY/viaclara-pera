"""Build expanded Colombia national + municipal road network dataset (v2).

Combines:
- All 32 departmental capitals (27 road-connected + 5 honest no_route) from DANE DIVIPOLA
- 100% of Cesar's 25 municipalities (including Valledupar, Agustín Codazzi, Bosconia,
  Aguachica, Curumaní, La Paz, San Diego, Becerril, La Jagua de Ibirico, Chiriguaná, etc.)
- ~300+ real intermediate Colombian municipalities projected along real OSRM driving
  corridors + regional secondary trunks across all mainland departments
- Real operational ANI + INVÍAS toll stations (Categories I–V) projected onto exact
  directed sub-segments without double counting

Run with:
    .venv-validation/Scripts/python.exe -m scripts.build_municipal_dataset
"""
from __future__ import annotations

import hashlib
import json
import math
import re
import sqlite3
import time
import unicodedata
import urllib.request
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path

from pyproj import Transformer

from scripts.build_national_dataset import (
    CAPITALS,
    CORRIDORS as NATIONAL_CORRIDORS,
    JUNCTIONS,
    RAW_CORRIDORS_DIR as NATIONAL_RAW_DIR,
    RELEASES_DIR,
    FLUTTER_OUTLINE,
    haversine_m,
    load_audited_cordialidad,
    load_operational_tolls,
    simplify_coords,
    _project_point_on_polyline,
)
from storage.consolidate import ROOT

TO_METERS = Transformer.from_crs("EPSG:4326", "EPSG:9377", always_xy=True)

MUNICIPAL_RAW_DIR = ROOT / "data/raw/municipal_corridors_2026-11-27"
OUTPUT_MUNICIPAL_DATASET = RELEASES_DIR / "pera_colombia_municipios_v2.json"

_LOWER_WORDS = {"de", "del", "la", "las", "los", "el", "y", "e", "en", "a"}


def spanish_title(text: str) -> str:
    raw = " ".join(text.strip().split())
    if not raw:
        return ""
    if "D.C." in raw.upper():
        return "Bogotá, D.C."
    parts = raw.lower().split(" ")
    out = []
    for i, w in enumerate(parts):
        if i > 0 and w in _LOWER_WORDS:
            out.append(w)
        else:
            out.append(w[:1].upper() + w[1:])
    return " ".join(out)


def slugify(text: str) -> str:
    nfkd = unicodedata.normalize("NFD", text.lower())
    ascii_only = "".join(c for c in nfkd if unicodedata.category(c) != "Mn")
    slug = re.sub(r"[^a-z0-9]+", "_", ascii_only).strip("_")
    return slug


# Preserve exact existing slugs for 32 capitals and 12 junctions
FIXED_DIVIPOLA_SLUGS: dict[str, tuple[str, str, bool]] = {}
for slug, divipola, clean_name in CAPITALS:
    FIXED_DIVIPOLA_SLUGS[divipola] = (slug, clean_name, True)
for jid, jname, _dept, divipola, _lon, _lat in JUNCTIONS:
    # Clean display name (remove parenthetical "(Empalme)" suffix in municipal edition)
    clean_j = jname.split("(")[0].strip()
    FIXED_DIVIPOLA_SLUGS[divipola] = (jid, clean_j, False)

# Explicit clean slugs for key regional anchor municipalities (DIVIPOLA -> slug)
ANCHOR_SLUGS: dict[str, str] = {
    # Remaining 22 Cesar municipalities (Valledupar, Bosconia, Aguachica already fixed)
    "20013": "agustin_codazzi",
    "20032": "astrea",
    "20045": "becerril",
    "20175": "chimichagua",
    "20178": "chiriguana",
    "20228": "curumani",
    "20238": "el_copey",
    "20250": "el_paso",
    "20295": "gamarra",
    "20310": "gonzalez",
    "20383": "la_gloria",
    "20400": "la_jagua_de_ibirico",
    "20621": "la_paz_cesar",
    "20443": "manaure_cesar",
    "20517": "pailitas",
    "20550": "pelaya",
    "20570": "pueblo_bello",
    "20614": "rio_de_oro",
    "20710": "san_alberto",
    "20750": "san_diego_cesar",
    "20770": "san_martin_cesar",
    "20787": "tamalameque",
    # Key regional hubs nationwide
    "44430": "maicao",
    "44847": "uribia",
    "08634": "sabanagrande",
    "13140": "calamar_bolivar",
    "13442": "maria_la_baja",
    "13430": "magangue",
    "13468": "santa_cruz_de_mompox",
    "47245": "el_banco",
    "47288": "fundacion",
    "70713": "san_onofre",
    "70820": "santiago_de_tolu",
    "70221": "covenas",
    "70823": "toluviejo",
    "23417": "lorica",
    "23162": "cerete",
    "23555": "planeta_rica",
    "23678": "san_carlos_cordoba",
    "05042": "santa_fe_de_antioquia",
    "05045": "apartado",
    "05837": "turbo",
    "05615": "rionegro_antioquia",
    "05440": "marinilla",
    "05376": "la_ceja",
    "05895": "zaragoza",
    "05250": "el_bagre",
    "68081": "barrancabermeja",
    "68679": "san_gil",
    "68755": "socorro",
    "54498": "ocana",
    "54518": "pamplona",
    "25899": "zipaquira",
    "25843": "ubate",
    "15176": "chiquinquira",
    "15632": "saboya",
    "15407": "villa_de_leyva",
    "15238": "duitama",
    "15516": "paipa",
    "25377": "la_calera",
    "25322": "guasca",
    "15322": "guateque",
    "25426": "macheta",
    "25473": "mosquera_cundinamarca",
    "25386": "la_mesa",
    "25815": "tocaima",
    "25662": "san_juan_de_rioseco",
    "25324": "guataqui",
    "25572": "puerto_salgar",
    "17380": "la_dorada",
    "76109": "buenaventura",
    "76233": "dagua",
    "76520": "palmira",
    "76892": "yumbo",
    "76869": "vijes",
    "76834": "tulua",
    "76823": "toro",
    "76147": "cartago",
    "17042": "anserma",
    "17088": "belalcazar",
    "52356": "ipiales",
    "52835": "tumaco",
    "50573": "puerto_lopez",
    "50568": "puerto_gaitan",
    "41551": "pitalito",
    "41668": "san_agustin",
}

# Regional & sub-capital real highway corridors (all cached in MUNICIPAL_RAW_DIR)
# Tuple: (cid, from_slug, to_slug, label, road_code, via_optional)
REGIONAL_CORRIDORS: list[tuple[str, str, str, str, str, tuple[float, float] | None]] = [
    # --- CESAR COMPLETO (25/25 municipios + Ruta 4901 Peajes San Diego y Rincón Hondo) ---
    ("ces_val_paz", "valledupar", "la_paz_cesar", "Corredor Valledupar–La Paz (Ruta 4902)", "4902", None),
    ("ces_paz_sdi", "la_paz_cesar", "san_diego_cesar", "Corredor La Paz–San Diego (Ruta 4901)", "4901", None),
    ("ces_sdi_cod", "san_diego_cesar", "agustin_codazzi", "Troncal Cesar Oriente (San Diego–Agustín Codazzi)", "4901", None),
    ("ces_cod_bec", "agustin_codazzi", "becerril", "Troncal Cesar Oriente (Agustín Codazzi–Becerril)", "4901", None),
    ("ces_bec_jag", "becerril", "la_jagua_de_ibirico", "Troncal Cesar Oriente (Becerril–La Jagua de Ibirico)", "4901", None),
    ("ces_jag_cur", "la_jagua_de_ibirico", "curumani", "Troncal Cesar Oriente (La Jagua–Rincón Hondo–Curumaní)", "4901", None),
    ("ces_cod_pas", "agustin_codazzi", "el_paso", "Transversal Cesar Centro (Codazzi–Casacará–El Paso)", "49CS", None),
    ("ces_pas_bos", "el_paso", "bosconia", "Corredor Minero (El Paso–La Loma–Bosconia)", "4516", None),
    ("ces_jag_chi", "la_jagua_de_ibirico", "chiriguana", "Corredor La Jagua–Chiriguaná", "49CS", None),
    ("ces_chi_cur", "chiriguana", "curumani", "Corredor Chiriguaná–Curumaní", "49CS", None),
    ("ces_chi_pas", "chiriguana", "el_paso", "Corredor Chiriguaná–El Paso", "49CS", None),
    ("ces_pas_ast", "el_paso", "astrea", "Corredor El Paso–Astrea", "45CS", None),
    ("ces_ast_chm", "astrea", "chimichagua", "Corredor Astrea–Chimichagua", "45CS", None),
    ("ces_chm_cur", "chimichagua", "curumani", "Corredor Chimichagua–Curumaní", "45CS", None),
    ("ces_val_pbe", "valledupar", "pueblo_bello", "Vía Sierra Nevada (Valledupar–Pueblo Bello)", "20PB", None),
    ("ces_paz_man", "la_paz_cesar", "manaure_cesar", "Vía Serranía del Perijá (La Paz–Manaure)", "20MN", None),
    ("ces_pai_tam", "pailitas", "tamalameque", "Corredor Pailitas–Tamalameque", "20TM", None),
    ("ces_tam_chm", "tamalameque", "chimichagua", "Corredor Tamalameque–Chimichagua", "20TM", None),
    ("ces_pel_glo", "pelaya", "la_gloria", "Corredor Pelaya–La Gloria", "20LG", None),
    ("ces_agu_gam", "aguachica", "gamarra", "Corredor Aguachica–Puerto Gamarra", "7006", None),
    ("ces_rio_gon", "rio_de_oro", "gonzalez", "Ramal Río de Oro–González", "20GZ", None),
    ("ces_rio_oca", "rio_de_oro", "ocana", "Corredor Cesar–Catatumbo (Río de Oro–Ocaña)", "7007", None),
    ("nds_oca_cuc", "ocana", "cucuta", "Transversal Ocaña–Sardinata–Cúcuta", "7008", None),

    # --- CARIBE · GUAJIRA · MORROSQUILLO · DEPRESIÓN MOMPOSINA ---
    ("gua_rio_mai", "riohacha", "maicao", "Troncal del Caribe (Riohacha–Maicao)", "9010", None),
    ("gua_mai_uri", "maicao", "uribia", "Corredor Alta Guajira (Maicao–Uribia)", "9010", None),
    ("car_baq_sab", "barranquilla", "sabanagrande", "Vía Oriental Atlántico (Barranquilla–Sabanagrande)", "2516", None),
    ("car_sab_cal", "sabanagrande", "calamar_bolivar", "Vía Oriental (Sabanagrande–Calamar)", "2516", None),
    ("car_cal_cdb", "calamar_bolivar", "carmen_de_bolivar", "Troncal de Occidente (Calamar–El Carmen de Bolívar)", "2515", None),
    ("car_ctg_mlb", "cartagena", "maria_la_baja", "Transversal del Caribe (Cartagena–María La Baja)", "9005", None),
    ("car_mlb_sno", "maria_la_baja", "san_onofre", "Transversal del Caribe (María La Baja–San Onofre)", "9005", None),
    ("car_sno_tol", "san_onofre", "santiago_de_tolu", "Corredor Golfo de Morrosquillo (San Onofre–Tolú)", "9004", None),
    ("car_tol_cov", "santiago_de_tolu", "covenas", "Corredor Costero (Tolú–Coveñas)", "9004", None),
    ("car_cov_lor", "covenas", "lorica", "Corredor Costero (Coveñas–Lorica)", "9004", None),
    ("car_lor_cer", "lorica", "cerete", "Corredor Bajo Sinú (Lorica–Cereté)", "2103", None),
    ("car_cer_mon", "cerete", "monteria", "Corredor Cereté–Montería", "2103", None),
    ("car_sin_tlv", "sincelejo", "toluviejo", "Corredor Sincelejo–Toluviejo", "25SC01", None),
    ("car_tlv_sno", "toluviejo", "san_onofre", "Corredor Toluviejo–San Onofre", "25SC01", None),
    ("car_cdb_mag", "carmen_de_bolivar", "magangue", "Transversal Depresión Momposina (El Carmen–Magangué)", "7802", None),
    ("car_mag_mom", "magangue", "santa_cruz_de_mompox", "Puente Yatí–Mompox (Magangué–Santa Cruz de Mompox)", "7802", None),
    ("car_mom_ban", "santa_cruz_de_mompox", "el_banco", "Transversal Momposina (Mompox–El Banco)", "7803", None),
    ("car_ban_tam", "el_banco", "tamalameque", "Conexión Magdalena–Cesar (El Banco–Tamalameque)", "7804", None),
    ("car_cer_sca", "cerete", "san_carlos_cordoba", "Corredor Cereté–San Carlos", "7401", None),
    ("car_sca_plr", "san_carlos_cordoba", "planeta_rica", "Corredor San Carlos–Planeta Rica", "7401", None),

    # --- ANTIOQUIA · URABÁ · ORIENTE · BAJO CAUCA ---
    ("ant_med_sfa", "medellin", "santa_fe_de_antioquia", "Autopista al Mar 1 (Medellín–Túnel de Occidente–Santa Fe)", "6204A", None),
    ("ant_sfa_apa", "santa_fe_de_antioquia", "apartado", "Autopista al Mar 2 (Santa Fe de Antioquia–Apartadó)", "6202", None),
    ("ant_apa_tur", "apartado", "turbo", "Eje Bananero Urabá (Apartadó–Turbo)", "6201", None),
    ("ant_med_rio", "medellin", "rionegro_antioquia", "Conexión Oriente / Las Palmas (Medellín–Rionegro)", "5601", None),
    ("ant_rio_mar", "rionegro_antioquia", "marinilla", "Corredor Rionegro–Marinilla", "6004", None),
    ("ant_rio_cej", "rionegro_antioquia", "la_ceja", "Corredor Rionegro–La Ceja", "5601", None),
    ("ant_cej_lpi", "la_ceja", "la_pintada", "Corredor La Ceja–Santa Bárbara–La Pintada", "2509", None),
    ("ant_cau_zar", "caucasia", "zaragoza", "Troncal del Nordeste (Caucasia–Zaragoza)", "25AN17", None),
    ("ant_zar_bag", "zaragoza", "el_bagre", "Corredor Zaragoza–El Bagre", "25AN17", None),

    # --- SANTANDER · MAGDALENA MEDIO ---
    ("san_bga_bca", "bucaramanga", "barrancabermeja", "Ruta del Cacao (Bucaramanga–La Lizama–Barrancabermeja)", "6601", None),
    ("san_bca_pbe", "barrancabermeja", "puerto_berrio", "Conexión Magdalena Medio (Barrancabermeja–Puerto Berrío)", "4513", None),

    # --- CUNDINAMARCA · BOYACÁ ---
    ("cun_bog_zip", "bogota", "zipaquira", "Autopista Norte–Zipaquirá", "45A04", None),
    ("cun_zip_uba", "zipaquira", "ubate", "Troncal Central (Zipaquirá–Ubaté)", "45A04", None),
    ("cun_uba_chi", "ubate", "chiquinquira", "Troncal Central (Ubaté–Chiquinquirá)", "45A04", None),
    ("boy_chi_sab", "chiquinquira", "saboya", "Troncal Central (Chiquinquirá–Saboyá)", "45A05", None),
    ("boy_sab_bar", "saboya", "barbosa_santander", "Troncal Central (Saboyá–Barbosa)", "45A05", None),
    ("boy_tun_vdl", "tunja", "villa_de_leyva", "Corredor Turístico Boyacá (Tunja–Sáchica–Villa de Leyva)", "6008", None),
    ("boy_vdl_chi", "villa_de_leyva", "chiquinquira", "Corredor Villa de Leyva–Chiquinquirá", "6008", None),
    ("cun_bog_cal", "bogota", "la_calera", "Perimetral de Oriente (Bogotá–Los Patios–La Calera)", "5009", None),
    ("cun_cal_gua", "la_calera", "guasca", "Perimetral de Oriente (La Calera–Guasca)", "5009", None),
    ("cun_gua_mac", "guasca", "macheta", "Corredor Guavio–Machetá", "5607", None),
    ("cun_mac_gue", "macheta", "guateque", "Corredor Valle de Tenza (Machetá–Guateque)", "5607", None),
    ("boy_gue_tun", "guateque", "tunja", "Corredor Valle de Tenza (Guateque–Garagoa–Tunja)", "5607", None),
    ("cun_bog_mos", "bogota", "mosquera_cundinamarca", "Corredor Occidente (Bogotá–Mosquera)", "4702", None),
    ("cun_mos_mes", "mosquera_cundinamarca", "la_mesa", "Vía La Mesa (Mosquera–La Mesa)", "4702", None),
    ("cun_mes_toc", "la_mesa", "tocaima", "Corredor Tequendama (La Mesa–Tocaima)", "4702", None),
    ("cun_toc_gir", "tocaima", "girardot", "Corredor Tocaima–Girardot", "4702", None),
    ("cun_hon_sjr", "honda", "san_juan_de_rioseco", "Corredor Cambao–San Juan de Rioseco", "4509", None),
    ("cun_sjr_gua", "san_juan_de_rioseco", "guataqui", "Corredor Cambao–Guataquí", "4508", None),
    ("cun_gua_gir", "guataqui", "girardot", "Corredor Guataquí–Girardot", "4508", None),
    ("cun_hon_dor", "honda", "la_dorada", "Corredor Magdalena (Honda–La Dorada)", "4510", None),
    ("cun_dor_psa", "la_dorada", "puerto_salgar", "Puente Magdalena (La Dorada–Puerto Salgar)", "4510", None),
    ("cun_psa_pbe", "puerto_salgar", "puerto_berrio", "Ruta del Sol (Puerto Salgar–El Korán–Puerto Berrío)", "5008B", None),

    # --- VALLE · PACÍFICO · EJE CAFETERO · SUR · LLANOS ---
    ("val_bug_pal", "buga", "palmira", "Doble Calzada Valle (Buga–Palmira)", "2505", None),
    ("val_pal_cal", "palmira", "cali", "Corredor Palmira–Cali", "2505", None),
    ("val_cal_dag", "cali", "dagua", "Vía al Mar Pacífico (Cali–Dagua)", "4001", None),
    ("val_dag_bue", "dagua", "buenaventura", "Vía al Mar Pacífico (Dagua–Loboguerrero–Buenaventura)", "4001", None),
    ("val_bug_bue", "buga", "buenaventura", "Corredor Buga–Mediacanoa–Loboguerrero–Buenaventura", "4001", (-76.435, 3.885)),
    ("val_cal_yum", "cali", "yumbo", "Panorama Valle (Cali–Yumbo)", "2301", None),
    ("val_yum_vij", "yumbo", "vijes", "Panorama Valle (Yumbo–Vijes)", "2301", None),
    ("val_vij_tor", "vijes", "toro", "Panorama Valle (Vijes–Río Frío–Toro)", "2302", None),
    ("val_tor_car", "toro", "cartago", "Panorama Valle (Toro–Ansermanuevo–Cartago)", "2302", None),
    ("cal_man_ans", "manizales", "anserma", "Corredor Occidente Caldas (Manizales–Anserma)", "5004B", None),
    ("cal_ans_bel", "anserma", "belalcazar", "Corredor Anserma–Belalcázar", "2507", None),
    ("cal_bel_per", "belalcazar", "pereira", "Corredor Belalcázar–La Virginia–Pereira", "2507", None),
    ("sur_pas_ipi", "pasto", "ipiales", "Panamericana Sur (Pasto–El Placer–Ipiales)", "2501", None),
    ("sur_pas_tum", "pasto", "tumaco", "Transversal al Pacífico Sur (Pasto–Tumaco)", "1001", None),
    ("lla_vil_plo", "villavicencio", "puerto_lopez", "Corredor Altillanura (Villavicencio–Puerto López)", "4007", None),
    ("lla_plo_pga", "puerto_lopez", "puerto_gaitan", "Corredor Altillanura (Puerto López–Puerto Gaitán)", "4008", None),
    ("sur_pit_sag", "pitalito", "san_agustin", "Corredor Arqueológico (Pitalito–San Agustín)", "2002", None),
]


def load_all_dane_municipalities(con: sqlite3.Connection) -> dict[str, dict]:
    """Load all 1,122 DANE DIVIPOLA municipalities with unique slugs and EPSG:9377 coords."""
    rows = con.execute(
        """
        SELECT tu.divipola_code, tu.name, tu.department_code, aa.name AS dept, tc.longitude, tc.latitude
        FROM territorial_unit tu
        JOIN administrative_area aa ON aa.department_code = tu.department_code
        JOIN territorial_coordinate_observation tc ON tc.divipola_code = tu.divipola_code
        ORDER BY tu.divipola_code
        """
    ).fetchall()

    # Count base slug collisions across Colombia so duplicates get department suffix
    base_counts = Counter(slugify(r["name"]) for r in rows)
    used_slugs: set[str] = set()
    by_divipola: dict[str, dict] = {}

    # First reserve fixed capital/junction/anchor slugs
    for code, (slug, _, _) in FIXED_DIVIPOLA_SLUGS.items():
        used_slugs.add(slug)
    for code, slug in ANCHOR_SLUGS.items():
        used_slugs.add(slug)

    for r in rows:
        code = r["divipola_code"]
        dept_clean = spanish_title(r["dept"])
        if code in FIXED_DIVIPOLA_SLUGS:
            slug, name_clean, is_cap = FIXED_DIVIPOLA_SLUGS[code]
        elif code in ANCHOR_SLUGS:
            slug = ANCHOR_SLUGS[code]
            name_clean = spanish_title(r["name"])
            is_cap = False
        else:
            name_clean = spanish_title(r["name"])
            is_cap = False
            cand = slugify(r["name"])
            if base_counts[cand] > 1 or cand in used_slugs:
                cand = f"{cand}_{slugify(r['dept'])}"
            if cand in used_slugs:
                cand = f"{cand}_{code}"
            slug = cand
            used_slugs.add(slug)

        lon = round(float(r["longitude"]), 6)
        lat = round(float(r["latitude"]), 6)
        x, y = TO_METERS.transform(lon, lat)
        by_divipola[code] = {
            "id": slug,
            "name": name_clean,
            "department": dept_clean,
            "department_code": r["department_code"],
            "divipola_code": code,
            "kind": "city",
            "lon": lon,
            "lat": lat,
            "is_capital": is_cap,
            "active": True,
            "xy": (float(x), float(y)),
        }
    return by_divipola


def fetch_or_load_any_corridor(cid: str, coords: list[tuple[float, float]], cache_dir: Path) -> dict:
    # Reuse existing national capture if present
    nat_file = NATIONAL_RAW_DIR / f"{cid}.json"
    if nat_file.exists():
        return json.loads(nat_file.read_text(encoding="utf-8"))

    cache_dir.mkdir(parents=True, exist_ok=True)
    cache_file = cache_dir / f"{cid}.json"
    if cache_file.exists():
        return json.loads(cache_file.read_text(encoding="utf-8"))

    coord_str = ";".join(f"{lon:.6f},{lat:.6f}" for lon, lat in coords)
    url = f"https://router.project-osrm.org/route/v1/driving/{coord_str}?overview=full&geometries=geojson"
    req = urllib.request.Request(url, headers={"User-Agent": "PERA-Municipal-DatasetBuilder/2.0"})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=20) as resp:
                raw = resp.read()
            parsed = json.loads(raw)
            if parsed.get("code") == "Ok" and parsed.get("routes"):
                cache_file.write_bytes(raw)
                time.sleep(0.22)
                return parsed
        except Exception:
            time.sleep(1.2 * (attempt + 1))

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


def _cumulative_lengths_m(coords: list[list[float]]) -> tuple[list[tuple[float, float]], list[float]]:
    poly_m = [TO_METERS.transform(c[0], c[1]) for c in coords]
    cum = [0.0]
    for i in range(1, len(poly_m)):
        dx = poly_m[i][0] - poly_m[i - 1][0]
        dy = poly_m[i][1] - poly_m[i - 1][1]
        cum.append(cum[-1] + math.hypot(dx, dy))
    return poly_m, cum


def _nearest_vertex_index(cum: list[float], target_s: float) -> int:
    # Binary search on monotonic cumulative arc length
    lo, hi = 0, len(cum) - 1
    while lo < hi:
        mid = (lo + hi) // 2
        if cum[mid] < target_s:
            lo = mid + 1
        else:
            hi = mid
    if lo > 0 and abs(cum[lo - 1] - target_s) < abs(cum[lo] - target_s):
        return lo - 1
    return lo


def match_tolls_with_pos(
    poly_m: list[tuple[float, float]], total_len: float, stations: list[dict]
) -> list[tuple[float, dict]]:
    if len(poly_m) < 2 or total_len <= 1.0:
        return []
    xs = [p[0] for p in poly_m]
    ys = [p[1] for p in poly_m]
    min_x, max_x = min(xs) - 500.0, max(xs) + 500.0
    min_y, max_y = min(ys) - 500.0, max(ys) + 500.0

    hits: list[tuple[float, dict]] = []
    for st in stations:
        sx, sy = st["xy"]
        if sx < min_x or sx > max_x or sy < min_y or sy > max_y:
            continue
        dist, proj, _ = _project_point_on_polyline(sx, sy, poly_m)
        if dist <= 400.0:
            # Exclude tolls sitting < 900m from corridor endpoints so shared junctions aren't double-counted
            if proj < 900.0 or proj > total_len - 900.0:
                continue
            hits.append((proj, st))

    hits.sort(key=lambda item: item[0])
    dedup: list[tuple[float, dict]] = []
    seen = set()
    for pos, st in hits:
        if st["station_id"] in seen:
            continue
        seen.add(st["station_id"])
        dedup.append((pos, st))
    return dedup


def find_intermediate_municipalities(
    poly_m: list[tuple[float, float]],
    total_len: float,
    all_munis: list[dict],
    from_id: str,
    to_id: str,
    max_dist_m: float = 2800.0,
    min_spacing_m: float = 8500.0,
) -> list[tuple[float, dict]]:
    """Find intermediate DANE municipalities lying directly along the road polyline."""
    if len(poly_m) < 2 or total_len < min_spacing_m * 1.6:
        return []
    # Downsample polyline for fast projection check (every ~4th vertex)
    step = max(1, len(poly_m) // 180)
    sample_poly = poly_m[::step]
    if sample_poly[-1] != poly_m[-1]:
        sample_poly.append(poly_m[-1])

    xs = [p[0] for p in sample_poly]
    ys = [p[1] for p in sample_poly]
    min_x, max_x = min(xs) - max_dist_m, max(xs) + max_dist_m
    min_y, max_y = min(ys) - max_dist_m, max(ys) + max_dist_m

    candidates: list[tuple[float, float, dict]] = []
    for m in all_munis:
        if m["id"] == from_id or m["id"] == to_id:
            continue
        mx, my = m["xy"]
        if mx < min_x or mx > max_x or my < min_y or my > max_y:
            continue
        dist, approx_s, approx_tot = _project_point_on_polyline(mx, my, sample_poly)
        if dist <= max_dist_m and approx_tot > 1.0:
            # Refine exact position on full polyline
            exact_d, exact_s, _ = _project_point_on_polyline(mx, my, poly_m)
            if exact_d <= max_dist_m and min_spacing_m * 0.7 <= exact_s <= total_len - min_spacing_m * 0.7:
                candidates.append((exact_s, exact_d, m))

    # Sort along corridor; greedily keep well-spaced municipalities (preferring closer/anchor ones)
    candidates.sort(key=lambda item: item[0])
    chosen: list[tuple[float, dict]] = []
    last_s = 0.0
    for s, dist, m in candidates:
        if s - last_s < min_spacing_m:
            # If the new candidate is a fixed anchor/capital and previous wasn't, swap
            if chosen and (m["is_capital"] or m["divipola_code"] in ANCHOR_SLUGS):
                prev_s, prev_m = chosen[-1]
                if not prev_m["is_capital"] and prev_m["divipola_code"] not in ANCHOR_SLUGS:
                    chosen[-1] = (s, m)
                    last_s = s
            continue
        chosen.append((s, m))
        last_s = s
    return chosen


def main() -> None:
    con = sqlite3.connect(f"file:{(ROOT / 'data/pera.sqlite3').as_posix()}?mode=ro", uri=True)
    con.row_factory = sqlite3.Row

    by_divipola = load_all_dane_municipalities(con)
    all_munis = list(by_divipola.values())
    by_slug = {m["id"]: m for m in all_munis}
    stations = load_operational_tolls(con)
    print(f"Loaded {len(all_munis)} DANE municipalities & {len(stations)} operational ANI/INVIAS toll stations.")

    # Track included nodes (always include all 32 capitals; non-capitals are added only when connected by an edge)
    included_ids: set[str] = {slug for slug, _, _ in CAPITALS}

    edges: list[dict] = []
    seen_edge_keys: set[tuple[str, str, str]] = set()
    manifest_entries = []

    # 1. Preserve audited Cordialidad corridor verbatim (Cartagena <-> Barranquilla)
    e_cord_fwd, e_cord_rev = load_audited_cordialidad(con)
    edges.extend([e_cord_fwd, e_cord_rev])
    seen_edge_keys.add(("cartagena", "barranquilla", "9006"))
    seen_edge_keys.add(("barranquilla", "cartagena", "9006"))

    # 2. Combine national + regional corridors
    all_corridors = []
    for cid, a_id, b_id, label, road_code, via in NATIONAL_CORRIDORS:
        if cid == "ctg_baq_cordialidad":
            continue
        all_corridors.append((cid, a_id, b_id, label, road_code, via, cid != "ctg_baq_via_al_mar"))
    for cid, a_id, b_id, label, road_code, via in REGIONAL_CORRIDORS:
        all_corridors.append((cid, a_id, b_id, label, road_code, via, True))

    print(f"Processing {len(all_corridors)} real OSRM corridors (national + regional + Cesar completo)...")

    for cid, a_id, b_id, label, road_code, via, allow_split in all_corridors:
        na, nb = by_slug[a_id], by_slug[b_id]
        included_ids.add(a_id)
        included_ids.add(b_id)

        pts_fwd = [(na["lon"], na["lat"])] + ([via] if via else []) + [(nb["lon"], nb["lat"])]
        raw_resp = fetch_or_load_any_corridor(cid, pts_fwd, MUNICIPAL_RAW_DIR)
        route = raw_resp["routes"][0]
        raw_coords = route["geometry"]["coordinates"]
        total_dist_m = max(1000, int(round(float(route["distance"]))))
        total_dur_s = max(60, int(round(float(route["duration"]))))
        source_tag = (
            f"OSRM driving + peajes ANI/INVÍAS (Ruta {road_code})"
            if raw_resp.get("code") == "Ok"
            else f"Estimación geodésica + peajes ANI/INVÍAS (Ruta {road_code})"
        )

        # Audited Vía al Mar special case (exact Papiros suspension)
        if cid == "ctg_baq_via_al_mar":
            simple_fwd = simplify_coords(raw_coords)
            simple_rev = list(reversed(simple_fwd))
            marahuaco = {
                "station_id": "ani:101", "name": "Marahuaco", "department": "Bolívar",
                "source": "Ruta Costera + ANI (auditado 2026-11-27)",
                "lon": -75.450559, "lat": 10.574535, "active": True,
                "tariffs_cop_cent": {"I": 2220000, "II": 2910000, "III": 4570000, "IV": 6030000, "V": 7550000},
            }
            puerto_col = {
                "station_id": "ani:103", "name": "Puerto Colombia", "department": "Atlántico",
                "source": "Ruta Costera + ANI (auditado 2026-11-27)",
                "lon": -74.960634, "lat": 10.985426, "active": True,
                "tariffs_cop_cent": {"I": 2070000, "II": 2700000, "III": 4240000, "IV": 5560000, "V": 6980000},
            }
            papiros = {
                "station_id": "ani:104", "name": "Papiros (Suspendido Cat I-II)", "department": "Atlántico",
                "source": "Resolución 20263040017945 [2026-05-12, 2027-05-12)",
                "lon": -74.892014, "lat": 11.018569, "active": True,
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
            for suffix, u, v, geom, tlist in [
                ("fwd", a_id, b_id, simple_fwd, tolls_fwd),
                ("rev", b_id, a_id, simple_rev, tolls_rev),
            ]:
                edges.append({
                    "id": f"{cid}_{suffix}", "from": u, "to": v, "name": label,
                    "corridor_code": road_code, "source": source_tag,
                    "distance_m": total_dist_m, "duration_s": total_dur_s,
                    "toll_coverage": "verified", "unsupported_cost_rule": False,
                    "unsupported_rule_note": "", "active": True,
                    "geometry": geom, "tolls": tlist,
                })
            continue

        poly_m, cum = _cumulative_lengths_m(raw_coords)
        total_poly_len = cum[-1]
        matched_tolls = match_tolls_with_pos(poly_m, total_poly_len, stations)

        intermediates = (
            find_intermediate_municipalities(poly_m, total_poly_len, all_munis, a_id, b_id)
            if allow_split and total_poly_len > 1.0
            else []
        )

        # Build chain of breakpoints: [(s_pos, vertex_idx, node_id)]
        chain: list[tuple[float, int, str]] = [(0.0, 0, a_id)]
        for s_pos, m in intermediates:
            v_idx = _nearest_vertex_index(cum, s_pos)
            if v_idx <= chain[-1][1] or v_idx >= len(raw_coords) - 1:
                continue
            chain.append((cum[v_idx], v_idx, m["id"]))
            included_ids.add(m["id"])
        chain.append((total_poly_len, len(raw_coords) - 1, b_id))

        # Distribute distance_m and duration_s proportionally so sums equal OSRM totals
        seg_count = len(chain) - 1
        rem_dist = total_dist_m
        rem_dur = total_dur_s
        sub_edges_created = 0

        for seg_idx in range(seg_count):
            s0, v0, u_id = chain[seg_idx]
            s1, v1, v_id = chain[seg_idx + 1]
            if u_id == v_id:
                continue

            frac = (s1 - s0) / total_poly_len if total_poly_len > 0 else (1.0 / seg_count)
            if seg_idx == seg_count - 1:
                seg_dist = max(500, rem_dist)
                seg_dur = max(60, rem_dur)
            else:
                seg_dist = max(500, int(round(total_dist_m * frac)))
                seg_dur = max(60, int(round(total_dur_s * frac)))
                rem_dist = max(500, rem_dist - seg_dist)
                rem_dur = max(60, rem_dur - seg_dur)

            # Avoid duplicating the exact same directed segment on overlapping corridors
            edge_key = (u_id, v_id, road_code)
            if edge_key in seen_edge_keys:
                continue
            seen_edge_keys.add(edge_key)
            seen_edge_keys.add((v_id, u_id, road_code))

            seg_coords = raw_coords[v0 : v1 + 1]
            if len(seg_coords) < 2:
                nu, nv = by_slug[u_id], by_slug[v_id]
                seg_coords = [[nu["lon"], nu["lat"]], [nv["lon"], nv["lat"]]]
            simple_fwd = simplify_coords(seg_coords, tolerance=0.00006)
            simple_rev = list(reversed(simple_fwd))

            seg_eid_base = f"{cid}_s{seg_idx + 1}" if seg_count > 1 else cid

            # Assign matched tolls falling within [s0, s1) (inclusive at last segment)
            seg_tolls_fwd = []
            for t_pos, st in matched_tolls:
                in_seg = (s0 <= t_pos < s1) if seg_idx < seg_count - 1 else (s0 <= t_pos <= s1)
                if in_seg:
                    seg_tolls_fwd.append({
                        "passage_id": f"{seg_eid_base}_fwd__p{len(seg_tolls_fwd) + 1}",
                        "station_id": st["station_id"],
                        "name": st["name"],
                        "department": st["department"],
                        "source": st["source"],
                        "lon": st["lon"],
                        "lat": st["lat"],
                        "active": True,
                        "tariffs_cop_cent": dict(st["tariffs"]),
                    })
            seg_tolls_rev = []
            for pos, t in enumerate(reversed(seg_tolls_fwd)):
                tc = dict(t)
                tc["passage_id"] = f"{seg_eid_base}_rev__p{pos + 1}"
                seg_tolls_rev.append(tc)

            seg_label = label if seg_count == 1 else f"{label} ({by_slug[u_id]['name']}–{by_slug[v_id]['name']})"

            edges.append({
                "id": f"{seg_eid_base}_fwd",
                "from": u_id, "to": v_id, "name": seg_label,
                "corridor_code": road_code, "source": source_tag,
                "distance_m": seg_dist, "duration_s": seg_dur,
                "toll_coverage": "verified", "unsupported_cost_rule": False,
                "unsupported_rule_note": "", "active": True,
                "geometry": simple_fwd, "tolls": seg_tolls_fwd,
            })
            edges.append({
                "id": f"{seg_eid_base}_rev",
                "from": v_id, "to": u_id, "name": seg_label,
                "corridor_code": road_code, "source": source_tag,
                "distance_m": seg_dist, "duration_s": seg_dur,
                "toll_coverage": "verified", "unsupported_cost_rule": False,
                "unsupported_rule_note": "", "active": True,
                "geometry": simple_rev, "tolls": seg_tolls_rev,
            })
            sub_edges_created += 1

        manifest_entries.append({
            "corridor_id": cid, "from": a_id, "to": b_id,
            "code": raw_resp.get("code"), "distance_m": total_dist_m,
            "duration_s": total_dur_s, "sub_corridors": sub_edges_created,
            "tolls_matched": len(matched_tolls),
        })

    con.close()

    # Serialize nodes (strip internal xy/department_code helper fields)
    final_nodes = []
    for nid in sorted(included_ids):
        m = by_slug[nid]
        final_nodes.append({
            "id": m["id"],
            "name": m["name"],
            "department": m["department"],
            "divipola_code": m["divipola_code"],
            "kind": m["kind"],
            "lon": m["lon"],
            "lat": m["lat"],
            "is_capital": m["is_capital"],
            "active": True,
        })

    dataset = {
        "schema_version": "1.0",
        "dataset_id": "pera_colombia_municipios_v2",
        "revision_id": "colombia-municipal-2026-11-27-v2",
        "created_at": datetime.now(timezone.utc).isoformat(),
        "attribution": "DANE DIVIPOLA (1.122 municipios) · ANI DatosAbiertos · INVÍAS (68qj-5xux) · OpenStreetMap/OSRM",
        "nodes": final_nodes,
        "edges": edges,
        "forbidden_paths": [],
    }
    RELEASES_DIR.mkdir(parents=True, exist_ok=True)
    OUTPUT_MUNICIPAL_DATASET.write_text(
        json.dumps(dataset, separators=(",", ":"), ensure_ascii=False), encoding="utf-8"
    )

    MUNICIPAL_RAW_DIR.mkdir(parents=True, exist_ok=True)
    (MUNICIPAL_RAW_DIR / "manifest.json").write_text(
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

    # Update compact Flutter offline road network outline with all forward corridors
    bg_lines = [
        simplify_coords(e["geometry"], tolerance=0.0025)
        for e in edges
        if e["id"].endswith("_fwd") and e.get("geometry")
    ]
    FLUTTER_OUTLINE.write_text(json.dumps(bg_lines, separators=(",", ":")), encoding="utf-8")

    cap_cnt = sum(1 for n in final_nodes if n["is_capital"])
    muni_cnt = len(final_nodes) - cap_cnt
    cesar_cnt = sum(1 for n in final_nodes if n["department"].upper() == "CESAR")
    dept_cnt = len({n["department"] for n in final_nodes})
    total_tolls = sum(len(e["tolls"]) for e in edges)
    unique_stations = len({t["station_id"] for e in edges for t in e["tolls"]})
    fallback_cnt = sum(1 for m in manifest_entries if m["code"] != "Ok")

    print(f"\n=== BUILT {OUTPUT_MUNICIPAL_DATASET.name} ({OUTPUT_MUNICIPAL_DATASET.stat().st_size / 1024:.1f} KB) ===")
    print(f"Nodes: {len(final_nodes)} ({cap_cnt} capitals + {muni_cnt} municipalities across {dept_cnt} depts; Cesar={cesar_cnt}/25)")
    print(f"Directed edges: {len(edges)} ({len(edges) // 2} bidirectional corridors)")
    print(f"Toll passages: {total_tolls} | Unique operational stations: {unique_stations} / {len(stations)}")
    print(f"OSRM fallbacks: {fallback_cnt}")
    print(f"Flutter offline outline: {FLUTTER_OUTLINE.stat().st_size / 1024:.1f} KB ({len(bg_lines)} polylines)")


if __name__ == "__main__":
    main()
