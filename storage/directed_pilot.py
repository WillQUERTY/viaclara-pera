"""Append a source-attributed experimental revision; never change the active pointer."""
from datetime import datetime, timezone
import json
from pathlib import Path

from preparation.osm_network import HIGHWAYS, VERSION
from storage.consolidate import ROOT, Importer, canonical, sha, uid
from storage.db import transaction


def snapshot(connection, revision):
    row = connection.execute("SELECT * FROM routing_revision WHERE revision_id=?", (revision,)).fetchone()
    if row is None:
        raise ValueError("Unknown revision")
    nodes = [dict(r) for r in connection.execute(
        "SELECT node_id AS id,longitude,latitude FROM revision_node WHERE revision_id=? AND active=1 ORDER BY node_id", (revision,))]
    edges = [dict(r) for r in connection.execute(
        """SELECT edge_id AS id,from_node_id AS "from",to_node_id AS "to",distance_m,toll_coverage
        FROM revision_edge WHERE revision_id=? AND active=1 ORDER BY edge_id""", (revision,))]
    patterns = []
    for path in connection.execute("SELECT path_id FROM revision_forbidden_path WHERE revision_id=? ORDER BY path_id", (revision,)):
        steps = connection.execute("""SELECT position,edge_id FROM revision_forbidden_path_step
            WHERE revision_id=? AND path_id=? ORDER BY position""", (revision, path[0])).fetchall()
        if len(steps) < 2 or [s["position"] for s in steps] != list(range(len(steps))):
            raise ValueError("Incomplete forbidden path")
        patterns.append([s["edge_id"] for s in steps])
    cities = [dict(r) for r in connection.execute("""SELECT city_id,node_id,display_name FROM revision_city
        WHERE revision_id=? ORDER BY city_id""", (revision,))]
    return {"contract_version": row["contract_version"], "revision_id": revision, "dataset_id": row["dataset_id"],
            "experimental_only": True, "supported_criterion": "distance", "nodes": nodes, "edges": edges,
            "forbidden_paths": patterns, "cities": cities}


def append_experiment(connection, graph, patterns, entry):
    profile = {"version": VERSION, "highways": sorted(HIGHWAYS), "mode": "passenger_car_distance_experiment",
               "directions": "oneway tags; roundabout/motorway implicit one-way; otherwise OSM two-way default",
               "joins": "shared source node IDs only", "distance": "WGS84 geodesic, half-up integer metres per compressed edge",
               "conditional_access": "exclude affected ways", "unknown_barriers": "block",
               "access": "motorcar > motor_vehicle > vehicle > access; public defaults for selected highways",
               "physical_dimensions_fully_supported": False, "toll_coverage_verified": False}
    code_hashes = {file: sha((ROOT / file).read_bytes()) for file in
                   ["preparation/osm_network.py", "storage/directed_pilot.py"]}
    digest = sha(canonical({"source": entry["sha256"], "profile": profile, "preparation_code": code_hashes}).encode())
    batch, revision = uid("directed-batch", digest), uid("directed-revision", digest)
    if connection.execute("SELECT 1 FROM routing_revision WHERE revision_id=?", (revision,)).fetchone():
        return revision, True
    now = datetime.now(timezone.utc).isoformat()
    node_id = lambda n: uid("graph-node", "osm", str(n))
    edge_id = lambda e: uid("graph-edge", e)
    with transaction(connection):
        writer = Importer(connection, ROOT, batch, now)
        put = writer.put
        put("import_batch", batch_id=batch, input_sha256=digest, importer_version=VERSION, recorded_at=now)
        publisher = uid("publisher", "osm")
        if not connection.execute("SELECT 1 FROM publisher WHERE publisher_id=?", (publisher,)).fetchone():
            put("publisher", publisher_id=publisher, name="OpenStreetMap contributors", homepage="https://www.openstreetmap.org")
        source = uid("source", "osm-directed-pilot")
        if not connection.execute("SELECT 1 FROM source_dataset WHERE source_id=?", (source,)).fetchone():
            put("source_dataset", source_id=source, publisher_id=publisher, name="OSM road objects, Caribe pilot",
                canonical_url="https://www.openstreetmap.org", external_resource_id=None, license_label="ODbL-1.0")
        document = uid("document", entry["path"], entry["sha256"])
        if not connection.execute("SELECT 1 FROM source_document WHERE document_id=?", (document,)).fetchone():
            put("source_document", document_id=document, source_id=source, batch_id=batch,
                request_url=entry["source_url"], retrieved_at=entry["retrieved_at"], local_recorded_at=now,
                relative_path=entry["path"], content_sha256=entry["sha256"], byte_length=entry["bytes"],
                media_type="application/json", source_updated_at=graph["source_data_timestamp"])
        records = {}
        def record(kind, item):
            key = (kind, str(item["id"]))
            if key not in records:
                rid = uid("osm-record", document, kind, item["id"], item["version"])
                if not connection.execute("SELECT 1 FROM source_record WHERE record_id=?", (rid,)).fetchone():
                    payload = canonical(item)
                    put("source_record", record_id=rid, document_id=document, locator=f"{kind}/{item['id']}/v{item['version']}",
                        record_kind="osm_" + kind, extraction_method="native", extractor_version=VERSION,
                        payload_json=payload, payload_sha256=sha(payload.encode()))
                records[key] = rid
            return records[key]
        dataset = uid("routing-dataset", "pilot-caribe")
        if not connection.execute("SELECT 1 FROM routing_dataset WHERE dataset_id=?", (dataset,)).fetchone():
            raise ValueError("Consolidate reviewed pilot facts before appending a network")
        parent = connection.execute("SELECT revision_id FROM routing_revision WHERE dataset_id=? ORDER BY created_at LIMIT 1", (dataset,)).fetchone()[0]
        put("routing_revision", revision_id=revision, dataset_id=dataset, parent_revision_id=parent, status="draft",
            contract_version="pera-distance-experiment/1", scope_description="OSM arterial network; diagnostic accesses Cartagena-Barranquilla; distance only.",
            reviewed_for_date="2026-11-27", content_sha256=None, created_at=now)
        profile_id = uid("preparation-profile", sha(canonical(profile).encode()))
        if not connection.execute("SELECT 1 FROM preparation_profile WHERE profile_id=?", (profile_id,)).fetchone():
            put("preparation_profile", profile_id=profile_id, definition_json=canonical(profile),
                content_sha256=sha(canonical(profile).encode()))
        put("revision_preparation_profile", revision_id=revision, profile_id=profile_id,
            source_data_timestamp=graph["source_data_timestamp"], experimental_only=1)
        for node in graph["nodes"]:
            key = node_id(node["id"])
            if not connection.execute("SELECT 1 FROM graph_node_identity WHERE node_id=?", (key,)).fetchone():
                put("graph_node_identity", node_id=key, kind="other")
            put("revision_node", revision_id=revision, node_id=key, longitude=node["longitude"], latitude=node["latitude"],
                active=1, evidence_record_id=record("node", graph["source_nodes"][int(node["id"])]))
        for edge in graph["edges"]:
            key = edge_id(edge["id"])
            if not connection.execute("SELECT 1 FROM graph_edge_identity WHERE edge_id=?", (key,)).fetchone():
                put("graph_edge_identity", edge_id=key)
            source_record = record("way", graph["source_ways"][int(edge["way_id"])])
            put("revision_edge", revision_id=revision, edge_id=key, from_node_id=node_id(edge["from"]),
                to_node_id=node_id(edge["to"]), corridor_id=None, distance_m=edge["distance_m"], duration_s=None,
                duration_kind="unknown", active=1, toll_coverage="unknown",
                geometry_json=canonical({"type": "LineString", "coordinates": edge["geometry"]}), evidence_record_id=source_record)
            put("revision_osm_edge", revision_id=revision, edge_id=key, osm_way_id=edge["way_id"],
                osm_way_version=edge["way_version"], start_index=edge["source_segment_indices"][0],
                end_index=edge["source_segment_indices"][1], direction=int(edge["id"].rsplit(":", 1)[1]))
        for key, anchor in graph["anchors"].items():
            review = uid("review", revision, "anchor", key)
            put("review", review_id=review, verdict="pending", reviewed_on="2026-11-27", reviewer=VERSION,
                reason="Anclaje de diagnóstico a nodo OSM, no acceso urbano definitivo aprobado.", report_document_id=document)
            put("review_evidence", review_id=review, document_id=document, locator="node/" + anchor["node_id"])
            put("revision_city", revision_id=revision, city_id=uid("city", anchor["divipola"]),
                node_id=node_id(anchor["node_id"]), display_name=anchor["label"], review_id=review)
        for pattern in patterns:
            path = uid("forbidden-path", pattern["relation_id"], pattern["edge_ids"])
            relation = next(r for r in graph["relations"] if str(r["id"]) == pattern["relation_id"])
            put("revision_forbidden_path", revision_id=revision, path_id=path,
                source_relation_id=pattern["relation_id"], evidence_record_id=record("relation", relation))
            for index, edge in enumerate(pattern["edge_ids"]):
                put("revision_forbidden_path_step", revision_id=revision, path_id=path, position=index, edge_id=edge_id(edge))
        # Preserve all relation records, including those with no admitted transition.
        for relation in graph["relations"]:
            record("relation", relation)
        namespace = "osm.node"
        if not connection.execute("SELECT 1 FROM identifier_namespace WHERE namespace_id=?", (namespace,)).fetchone():
            put("identifier_namespace", namespace_id=namespace, publisher_id=publisher, description="Original OSM node ID; no station merge inferred")
        toll_records = []
        for node in graph["source_nodes"].values():
            if node.get("tags", {}).get("barrier") != "toll_booth":
                continue
            rid = record("node", node)
            observation = uid("osm-station-observation", document, node["id"], node["version"])
            if not connection.execute("SELECT 1 FROM station_observation WHERE observation_id=?", (observation,)).fetchone():
                put("station_observation", observation_id=observation, record_id=rid, namespace_id=namespace,
                    external_key=str(node["id"]), assignment_id=None, source_name=node.get("tags", {}).get("name", ""),
                    longitude=node["lon"], latitude=node["lat"], geometry_crs=4326,
                    road_code_text=None, direction_text=None, sector_text=None)
            toll_records.append(rid)
        review = uid("review", revision, "toll-identities")
        put("review", review_id=review, verdict="pending", reviewed_on="2026-11-27", reviewer=VERSION,
            reason="OSM etiqueta Baranoa junto al punto gubernamental Galapa y Juan Mina junto al punto UTPN; no conciliar por cercanía/nombre.",
            report_document_id=document)
        issue = uid("issue", revision, "osm-toll-identities")
        put("quality_issue", issue_id=issue, code="OSM_TOLL_IDENTITY_REVIEW", station_id=None,
            description="Conciliar nodos de casetas por sentido y nombres con la evidencia oficial antes de asignar tarifas.",
            review_id=review)
        put("quality_issue_event", event_id=uid("issue-event", issue), issue_id=issue, state="open", review_id=review,
            recorded_at=now, supersedes_event_id=None)
        for rid in toll_records:
            put("quality_issue_record", issue_id=issue, record_id=rid)
        for code in connection.execute("SELECT check_code FROM required_revision_check").fetchall():
            put("revision_check", revision_id=revision, check_code=code[0], outcome="pending",
                validator_version=VERSION, report_document_id=None, details="Experimento dirigido; no se habilita publicación.")
        body = canonical(snapshot(connection, revision))
        connection.execute("UPDATE routing_revision SET content_sha256=? WHERE revision_id=?", (sha(body.encode()), revision))
    return revision, False
