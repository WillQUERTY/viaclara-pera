"""Offline, transactional import of the reviewed pilot capture, not a routing build."""
from __future__ import annotations

import hashlib
import json
import mimetypes
import re
from datetime import datetime, timezone
from decimal import Decimal, InvalidOperation
from pathlib import Path
from urllib.parse import urlsplit
from uuid import NAMESPACE_URL, uuid5

from scripts.source_normalization import dane_coordinate
from storage.db import transaction

ROOT = Path(__file__).resolve().parents[1]
VERSION = "pilot-consolidator/1"
DAY = "2026-11-27"
BASE = "20261127T232103707699Z"
CAPTURES = [BASE, "pilot_20261127T233649015239Z", "pilot_extra_20261127T233900168441Z",
            "routing_reference_20261127T235123443265Z"]
REVIEW = "data/reviews/pilot_caribe_2026-11-27.json"
FACTS = "data/validation/pilot_caribe_2026-11-27/approved_reference_tariffs.json"
REPORT = "data/validation/pilot_caribe_2026-11-27/validation_report.json"
CREG = "docs/evidencia/creg_371_source.json"
FUEL = f"data/staging/{BASE}/creg_reference_sample.json"
STATIONS = [
    ("101", "146", None, "MARAHUACO", "costera"),
    ("104", "147", None, "PUERTO COLOMBIA", "costera"),
    ("106", "148", None, "PAPIROS", "costera"),
    ("102", "141", "54", "BAYUNCA", "caribe"),
    ("122", "140", "57", "GALAPA", "caribe"),
    ("103", "36", None, "GALAPA 02", "costera"),
]


def uid(kind, *parts):
    return str(uuid5(NAMESPACE_URL, "urn:pera:" + kind + ":" + json.dumps(parts, ensure_ascii=False)))


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"), allow_nan=False)


def sha(payload):
    return hashlib.sha256(payload).hexdigest()


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def contained(root, relative):
    path = (root / relative).resolve()
    if not path.is_relative_to(root.resolve()):
        raise ValueError(f"Evidence path escapes project: {relative}")
    return path


def verified_inputs(root):
    """Verify every archived byte before creating any domain rows."""
    entries, fingerprint = [], []
    for capture in CAPTURES:
        manifest_path = f"data/raw/{capture}/manifest.json"
        manifest = read_json(contained(root, manifest_path))
        fingerprint.append((manifest_path, sha(contained(root, manifest_path).read_bytes())))
        entries.extend(manifest["evidence"])
    creg = read_json(contained(root, CREG))
    entries.append(creg)
    for entry in entries:
        payload = contained(root, entry["path"]).read_bytes()
        if sha(payload) != entry["sha256"] or len(payload) != entry["bytes"]:
            raise ValueError(f"Evidence integrity failure: {entry['path']}")
        fingerprint.append((entry["path"], entry["sha256"]))
    for path in [REVIEW, FACTS, REPORT, CREG, FUEL]:
        fingerprint.append((path, sha(contained(root, path).read_bytes())))
    reviewed = read_json(contained(root, REVIEW))
    by_name = {Path(e["path"]).name: e for e in entries}
    for item in reviewed["pdf_reviews"]:
        if by_name[item["source_id"]]["sha256"] != item["reviewed_sha256"]:
            raise ValueError("Reviewed PDF differs from captured PDF")
    for item in read_json(contained(root, FUEL)):
        if item["source_sha256"] != creg["sha256"]:
            raise ValueError("Fuel transcription is attached to a different PDF")
    return entries, sha(canonical(sorted(fingerprint)).encode())


def cents(raw):
    try:
        value = Decimal(str(raw)) * 100
        if not value.is_finite() or value < 0 or value != value.to_integral_value():
            raise ValueError("Amount must be nonnegative exact COP centavos")
        return int(value)
    except InvalidOperation as error:
        raise ValueError("Invalid monetary claim") from error


class Importer:
    def __init__(self, connection, root, batch_id, now):
        self.c, self.root, self.batch, self.now = connection, root, batch_id, now
        self.docs, self.doc_entries, self.assignments = {}, {}, {}
        self.ani_tariffs = {}

    def put(self, table, **values):
        # Table/column names are internal constants; all input values use bindings.
        columns = ",".join(values)
        self.c.execute(f"INSERT INTO {table}({columns}) VALUES({','.join('?' for _ in values)})",
                       tuple(values.values()))

    def document(self, entry):
        path = entry["path"]
        url = entry.get("source_url", entry.get("url", "urn:pera:local:" + path))
        name = Path(path).name
        if name.startswith("dane_"):
            publisher = "dane"
        elif name.startswith("ani_"):
            publisher = "ani"
        elif name.startswith(("invias_", "roads_", "fuel_")):
            publisher = "minenergia" if name.startswith("fuel_") else "invias"
        elif name.startswith(("papiros_", "caribe_final_")):
            publisher = "mintransporte"
        elif name.startswith("Circular_CREG"):
            publisher = "creg"
        elif url.startswith("urn:pera:"):
            publisher = "pera"
        else:
            publisher = urlsplit(url).netloc
        pub_id = uid("publisher", publisher)
        if not self.c.execute("SELECT 1 FROM publisher WHERE publisher_id=?", (pub_id,)).fetchone():
            self.put("publisher", publisher_id=pub_id, name=publisher, homepage=None)
        source_url = url.split("?", 1)[0]
        resource = re.search(r"/(?:resource|api/views)/([a-z0-9]{4}-[a-z0-9]{4})(?:[/.]|$)", source_url)
        resource_id, license_label, source_name = None, None, source_url
        if resource:
            resource_id = resource.group(1)
            source_url = "https://www.datos.gov.co/resource/" + resource_id + ".json"
            for candidate in self.root.joinpath("data/raw", BASE).glob("*_metadata.json"):
                metadata = read_json(candidate)
                if metadata.get("id") == resource_id:
                    license_label = metadata.get("licenseId")
                    source_name = metadata.get("name", source_name)
                    break
        elif "/FeatureServer/" in source_url:
            source_url = source_url.split("/query", 1)[0]
        # Preserve API dataset identity; queries and pagination belong to documents.
        source_id = uid("source", publisher, source_url)
        if not self.c.execute("SELECT 1 FROM source_dataset WHERE source_id=?", (source_id,)).fetchone():
            self.put("source_dataset", source_id=source_id, publisher_id=pub_id, name=source_name,
                     canonical_url=source_url, external_resource_id=resource_id, license_label=license_label)
        document_id = uid("document", path, entry["sha256"])
        self.put("source_document", document_id=document_id, source_id=source_id, batch_id=self.batch,
                 request_url=url, retrieved_at=entry.get("retrieved_at"), local_recorded_at=self.now,
                 relative_path=path, content_sha256=entry["sha256"], byte_length=entry["bytes"],
                 media_type=mimetypes.guess_type(name)[0] or "application/octet-stream", source_updated_at=None)
        self.docs[name] = document_id
        self.doc_entries[name] = entry
        return document_id

    def record(self, document_id, locator, kind, payload, method="native"):
        record_id = uid("record", document_id, locator, VERSION)
        body = canonical(payload)
        self.put("source_record", record_id=record_id, document_id=document_id, locator=locator,
                 record_kind=kind, extraction_method=method, extractor_version=VERSION,
                 payload_json=body, payload_sha256=sha(body.encode()))
        return record_id

    def review(self, key, verdict, reason, evidence=()):
        review_id = uid("review", self.batch, key)
        self.put("review", review_id=review_id, verdict=verdict, reviewed_on=DAY,
                 reviewer="Codex; consolidación de revisión documental del piloto",
                 reason=reason, report_document_id=self.docs[Path(REVIEW).name])
        for document, locator in evidence:
            self.put("review_evidence", review_id=review_id, document_id=self.docs[document], locator=locator)
        return review_id

    def load_identities(self):
        self.namespaces = {}
        for namespace, publisher in [("ani.station", "ani"), ("invias.station", "invias"), ("utpn.station", "utpn")]:
            pub = uid("publisher", publisher)
            if not self.c.execute("SELECT 1 FROM publisher WHERE publisher_id=?", (pub,)).fetchone():
                self.put("publisher", publisher_id=pub, name=publisher, homepage=None)
            self.put("identifier_namespace", namespace_id=namespace, publisher_id=pub, description=namespace)
        self.stations = {}
        for ani, inv, utpn, name, scheme in STATIONS:
            station = uid("station", "ani", ani)
            self.stations[name] = station
            identified = name != "GALAPA 02"
            self.put("toll_station", station_id=station, display_name=name)
            ani_document = next(doc for doc in self.docs if doc.startswith("ani_peajes_page_") and any(
                str(f["attributes"].get("IdPea")) == ani for f in read_json(
                    contained(self.root, self.doc_entries[doc]["path"]))["features"]))
            evidence = [(ani_document, "IdPea=" + ani),
                        ("invias_peajes_page_000000.json", "c_digo_peaje=" + inv)]
            if utpn:
                evidence.append(("utpn_tariffs.html", "operator id=" + utpn))
            review = self.review("identity:" + ani, "approved" if identified else "pending",
                                 "Identidad entre fuentes del piloto; ubicación y transitabilidad se revisan por separado.",
                                 evidence)
            for namespace, key in [("ani.station", ani), ("invias.station", inv), ("utpn.station", utpn)]:
                if key is None:
                    continue
                assignment = uid("assignment", namespace, key, self.batch)
                self.put("station_identifier_assignment", assignment_id=assignment, namespace_id=namespace,
                         external_key=key, station_id=station, review_id=review, supersedes_id=None)
                self.assignments[(namespace, key)] = assignment

    def rows(self, prefix, features=False):
        for name, document_id in sorted(self.docs.items()):
            if not name.startswith(prefix):
                continue
            data = read_json(contained(self.root, self.doc_entries[name]["path"]))
            rows = data["features"] if features else data
            for index, row in enumerate(rows):
                record = self.record(document_id, f"/{'features/' if features else ''}{index}", prefix, row)
                yield record, row

    def load_observations(self):
        for record, row in self.rows("dane_municipios_page_"):
            code, dep = row["cod_mpio"], row["cod_dpto"]
            if not self.c.execute("SELECT 1 FROM administrative_area WHERE department_code=?", (dep,)).fetchone():
                self.put("administrative_area", department_code=dep, name=row["dpto"])
            self.put("territorial_unit", divipola_code=code, department_code=dep, name=row["nom_mpio"],
                     source_unit_type=row["tipo_municipio"], record_id=record)
            self.put("territorial_coordinate_observation", observation_id=uid("territorial-coordinate", record),
                     divipola_code=code, record_id=record, longitude=float(dane_coordinate(row["longitud"], "longitude")),
                     latitude=float(dane_coordinate(row["latitud"], "latitude")), geometry_crs=4326,
                     use_label="municipality_reference")
        for code, name in [("08001", "Barranquilla"), ("13001", "Cartagena"), ("20001", "Valledupar"),
                           ("44001", "Riohacha"), ("47001", "Santa Marta")]:
            self.put("city", city_id=uid("city", code), territorial_unit_code=code, display_name=name)
        for record, row in self.rows("ani_tarifas_page_"):
            key, category = str(row["idpeaje"]), row["idcategoriatarifa"]
            self.price(record, "ani.station", key, category, row["valor"], row.get("ultimofechacambiopeaje"))
            self.ani_tariffs.setdefault((key, category), []).append(record)
        for record, row in self.rows("invias_peajes_page_"):
            key = str(row["c_digo_peaje"]) if row.get("c_digo_peaje") else None
            coordinates = row.get("point", {}).get("coordinates")
            self.station_observation(record, "invias.station", key, row["nombre_peaje"], coordinates,
                                     row.get("c_digo_tramo"), row.get("sentido"), row.get("sector"))
            for field, value in row.items():
                if field.startswith("categoria_"):
                    self.price(record, "invias.station", key, field, value, None)
        for record, row in self.rows("ani_peajes_page_", features=True):
            a, g = row["attributes"], row.get("geometry") or {}
            coords = [g["x"], g["y"]] if "x" in g and "y" in g else None
            self.station_observation(record, "ani.station", str(a["IdPea"]) if a.get("IdPea") else None, a["Nombre"], coords,
                                     a.get("CodVia"), None, None)
        for prefix in ["invias_corredores_sample_page_", "roads_9006_90A01.json"]:
            for record, row in self.rows(prefix, features=True):
                a = row["attributes"]
                code = a.get("codigotramo")
                corridor = uid("corridor", code) if code else None
                if corridor and not self.c.execute("SELECT 1 FROM road_corridor WHERE corridor_id=?", (corridor,)).fetchone():
                    self.put("road_corridor", corridor_id=corridor, road_code=code, label=code)
                self.put("road_feature_observation", observation_id=uid("road-observation", record), record_id=record,
                         corridor_id=corridor, external_feature_key=str(a["objectid"]), road_code_text=code,
                         route_text=a.get("ruta"), geometry_crs=4326,
                         geometry_json=canonical({"type": "MultiLineString", "coordinates": row["geometry"]["paths"]}),
                         declared_all_shapes_length_m=a.get("Shape__Length"), source_review_label="unreviewed_shape")

    def station_observation(self, record, namespace, key, name, coordinates, road, direction, sector):
        self.put("station_observation", observation_id=uid("station-observation", record), record_id=record,
                 namespace_id=namespace, external_key=key, assignment_id=self.assignments.get((namespace, key)),
                 source_name=name, longitude=coordinates[0] if coordinates else None,
                 latitude=coordinates[1] if coordinates else None, geometry_crs=4326 if coordinates else None,
                 road_code_text=road, direction_text=direction, sector_text=sector)

    def price(self, record, namespace, key, category, raw, changed):
        self.put("tariff_observation", observation_id=uid("tariff-observation", record, category), record_id=record,
                 namespace_id=namespace, external_station_key=key,
                 assignment_id=self.assignments.get((namespace, key)), source_category_code=category,
                 quoted_amount_text=str(raw), amount_cop_cent=cents(raw), change_date_claim=changed,
                 interpretation_state="parsed_claim")

    def load_reviewed(self):
        reviewed = read_json(contained(self.root, REVIEW))
        facts = read_json(contained(self.root, FACTS))
        self.categories = {}
        for scheme in ["costera", "caribe"]:
            scheme_id = "scheme:" + scheme + ":2026"
            self.put("category_scheme", scheme_id=scheme_id, label=scheme,
                     description="Esquema del operador/acto revisado; ningún código implica equivalencia con otro esquema.")
            for code in ["I", "II"] if scheme == "costera" else ["I"]:
                category = uid("category", scheme_id, code)
                self.put("tariff_category", category_id=category, scheme_id=scheme_id, code=code,
                         description="Código literal de la fuente; clasificación del vehículo aún por implementar.")
                self.categories[(scheme, code)] = category
        self.references = []
        for fact in facts:
            ani, inv, operator, name, scheme = next(s for s in STATIONS if s[3] == fact["name"])
            evidence = [(item.split(":")[0], "referencia revisada: " + name) for item in fact["evidence"]
                        if item.split(":")[0] in self.docs]
            review = self.review("tariff:" + ani, "approved",
                                 "Tarifa ordinaria categoría I, FOSEVI incluido, solo fecha revisada; no aprueba arista.",
                                 evidence)
            ref = uid("tariff-reference", self.batch, ani, "I", DAY)
            self.put("tariff_reference", reference_id=ref, station_id=self.stations[name],
                     category_id=self.categories[(scheme, "I")], amount_cop_cent=cents(fact["amount_cop"]),
                     scope_kind="review_date", reviewed_for_date=DAY, effective_from=None,
                     effective_to_exclusive=None, review_id=review, supersedes_id=None)
            for record in self.ani_tariffs.get((ani, "I"), []):
                self.put("tariff_reference_evidence", reference_id=ref, record_id=record)
            # Explicit derived review record, never pretend it is a native operator/PDF row.
            record = self.record(self.docs[Path(FACTS).name], name, "approved_tariff_review", fact, "derived")
            self.put("tariff_reference_evidence", reference_id=ref, record_id=record)
            for document, locator in evidence:
                r = self.record(self.docs[document], name, "tariff_transcription",
                                {"name": name, "category": "I", "amount_cop": fact["amount_cop"],
                                 "review_report": REVIEW}, "manual_transcription")
                self.put("tariff_reference_evidence", reference_id=ref, record_id=r)
            if operator:
                record = self.record(self.docs["utpn_tariffs.html"], "location:" + operator,
                                     "operator_coordinate_review", fact, "manual_transcription")
                self.station_observation(record, "utpn.station", operator, name,
                                         fact["operator_coordinates"], None, None, None)
            self.references.append((ref, self.stations[name]))
        suspension = reviewed["pdf_reviews"][0]
        review = self.review("papiros-suspension", "approved", suspension["finding"],
                             [(suspension["source_id"], "pages 8-9")])
        record = self.record(self.docs[suspension["source_id"]], "articles:8-9",
                             "legal_rule_transcription", suspension, "manual_transcription")
        rule = uid("rule", "papiros-suspension-2026")
        self.put("toll_rule", rule_id=rule, rule_kind="date_suspension",
                 target_station_id=self.stations["PAPIROS"], prerequisite_station_id=None,
                 window_s=None, amount_override_cop_cent=0, effective_from=suspension["interval_start"],
                 effective_to_exclusive=suspension["interval_end_exclusive"], reviewed_for_date=DAY,
                 conditions_json=canonical({"document_number": suspension["document_number"]}), review_id=review)
        self.put("toll_rule_evidence", rule_id=rule, record_id=record)
        for category in ["I", "II"]:
            self.put("toll_rule_category", rule_id=rule, category_id=self.categories[("costera", category)])
        review = self.review("papiros-prior-payment", "pending",
                             "Operador declara beneficio tras pago en Puerto Colombia por 12 h; faltan semántica completa y soporte en C++.",
                             [("rutacostera_tariffs.html", "beneficios/12 horas")])
        record = self.record(self.docs["rutacostera_tariffs.html"], "benefit:puerto-papiros",
                             "conditional_benefit_transcription",
                             {"prior_payment_station": "PUERTO COLOMBIA", "target": "PAPIROS",
                              "window_hours": 12, "review_status": "pending"}, "manual_transcription")
        rule = uid("rule", "puerto-papiros-window")
        self.put("toll_rule", rule_id=rule, rule_kind="prior_payment_window",
                 target_station_id=self.stations["PAPIROS"],
                 prerequisite_station_id=self.stations["PUERTO COLOMBIA"], window_s=43200,
                 amount_override_cop_cent=0, effective_from=None, effective_to_exclusive=None,
                 reviewed_for_date=DAY, conditions_json=canonical({"direction_semantics": "pending",
                     "eligible_categories": "pending", "engine_support": "pending"}), review_id=review)
        self.put("toll_rule_evidence", rule_id=rule, record_id=record)
        for item in reviewed["rejected_uses"] + [
            {"id": "GALAPA_COORDINATES", "use": "Ubicación de Galapa", "reason": "Fuentes separadas por 10178.056 m; no elegir una por conveniencia."},
            {"id": "FUEL_UNITS", "use": "Conversión CREG", "reason": "La unidad gal requiere confirmar su definición antes de convertir a COP/L."},
            {"id": "MISSING_STATION_IDS", "use": "Identificadores INVÍAS ausentes", "reason": "Siete filas no tienen código de peaje; conservar clave externa NULL y registro de origen, sin inventar IDs oficiales."},
        ]:
            review = self.review("issue:" + item["id"], "pending", item["reason"])
            issue = uid("issue", self.batch, item["id"])
            self.put("quality_issue", issue_id=issue, code=item["id"],
                     station_id=self.stations["GALAPA"] if item["id"] == "GALAPA_COORDINATES" else None,
                     description=item["use"] + ": " + item["reason"], review_id=review)
            self.put("quality_issue_event", event_id=uid("issue-event", issue), issue_id=issue,
                     state="open", review_id=review, recorded_at=self.now, supersedes_event_id=None)

    def load_fuel(self):
        for fuel in ["gasolina_motor_corriente", "acpm"]:
            self.put("fuel_type", fuel_type_id=fuel, label=fuel)
        for index, item in enumerate(read_json(contained(self.root, FUEL))):
            record = self.record(self.docs["Circular_CREG_371_2026.pdf"], f"page:3/row:{index}",
                                 "fuel_price_transcription", item, "manual_transcription")
            self.put("fuel_price_observation", observation_id=uid("fuel-observation", record), record_id=record,
                     territorial_unit_code=item["municipality_code"], fuel_type_id=item["fuel"],
                     source_fuel_label=item["fuel"], quoted_amount_text=str(item["price_cop_per_source_unit"]),
                     quoted_amount_cop_cent=cents(item["price_cop_per_source_unit"]),
                     quoted_unit="UNSPECIFIED_GAL", source_period_text=item["effective_from"],
                     normalization_state="pending_units")

    def load_draft(self):
        dataset, revision = uid("routing-dataset", "pilot-caribe"), uid("revision", self.batch)
        self.put("routing_dataset", dataset_id=dataset, name="Piloto Caribe", active_revision_id=None)
        self.put("routing_revision", revision_id=revision, dataset_id=dataset, parent_revision_id=None,
                 status="draft", contract_version="pera-snapshot/1-draft",
                 scope_description="Referencias documentales del piloto; sin topología ni anclajes aprobados.",
                 reviewed_for_date=DAY, content_sha256=None, created_at=self.now)
        for ref, station in self.references:
            name = next(name for name, value in self.stations.items() if value == station)
            self.put("revision_station", revision_id=revision, station_id=station, display_name=name)
            self.put("revision_tariff_reference", revision_id=revision, reference_id=ref, station_id=station)
        for row in self.c.execute("SELECT check_code FROM required_revision_check").fetchall():
            self.put("revision_check", revision_id=revision, check_code=row[0], outcome="pending",
                     validator_version=VERSION, report_document_id=None,
                     details="La consolidación documental no valida una red de rutas.")


def summary(connection):
    tables = ["source_document", "source_record", "territorial_unit", "territorial_coordinate_observation",
              "city", "toll_station", "station_observation", "tariff_observation", "tariff_reference",
              "road_feature_observation", "fuel_price_observation", "fuel_price_reference", "quality_issue",
              "revision_node", "revision_edge"]
    counts = {table: connection.execute(f"SELECT count(*) FROM {table}").fetchone()[0] for table in tables}
    return {"counts": counts,
            "schema_migrations": [dict(row) for row in connection.execute(
                "SELECT version,filename,sha256 FROM schema_migration ORDER BY version")],
            "approved_reference_tariffs": connection.execute("SELECT count(*) FROM current_approved_tariff_reference").fetchone()[0],
            "published_revisions": connection.execute("SELECT count(*) FROM routing_revision WHERE status='published'").fetchone()[0],
            "active_graph_edges": connection.execute("SELECT count(*) FROM active_graph_edge").fetchone()[0],
            "foreign_key_errors": [tuple(row) for row in connection.execute("PRAGMA foreign_key_check")],
            "integrity_check": connection.execute("PRAGMA integrity_check").fetchone()[0]}


def consolidate(connection, root=ROOT):
    root = Path(root)
    entries, digest = verified_inputs(root)
    existing = connection.execute("SELECT batch_id FROM import_batch WHERE input_sha256=? AND importer_version=?",
                                  (digest, VERSION)).fetchone()
    if existing:
        return {"already_imported": True, "input_sha256": digest, **summary(connection)}
    if connection.execute("SELECT 1 FROM import_batch LIMIT 1").fetchone():
        raise ValueError("Pilot inputs changed. Use an explicit reviewed incremental import; do not replace existing facts.")
    batch, now = uid("batch", digest, VERSION), datetime.now(timezone.utc).isoformat()
    with transaction(connection):
        importer = Importer(connection, root, batch, now)
        importer.put("import_batch", batch_id=batch, input_sha256=digest, importer_version=VERSION, recorded_at=now)
        for entry in entries:
            importer.document(entry)
        for path in [REVIEW, FACTS, REPORT]:
            payload = contained(root, path).read_bytes()
            importer.document({"path": path, "sha256": sha(payload), "bytes": len(payload)})
        importer.load_identities()
        importer.load_observations()
        importer.load_reviewed()
        importer.load_fuel()
        importer.load_draft()
        if connection.execute("PRAGMA foreign_key_check").fetchone():
            raise ValueError("Foreign key validation failed")
    return {"already_imported": False, "input_sha256": digest, **summary(connection)}
