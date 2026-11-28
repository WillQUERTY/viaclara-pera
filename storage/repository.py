"""SQLite persistence repository for PERA operational workspace revisions, imports, and queries."""
from __future__ import annotations

import json
import sqlite3
from typing import Any

from storage.db import transaction
from storage.errors import WorkspaceError


class WorkspaceRepository:
    """Encapsulates all SQL reads and transactional writes for workspace_* tables."""

    @staticmethod
    def read_meta(conn: sqlite3.Connection) -> dict[str, Any] | None:
        row = conn.execute("SELECT * FROM workspace_meta WHERE singleton = 1").fetchone()
        return dict(row) if row is not None else None

    @staticmethod
    def read_dataset(conn: sqlite3.Connection) -> tuple[dict[str, Any], dict[str, Any]]:
        meta_row = conn.execute("SELECT * FROM workspace_meta WHERE singleton = 1").fetchone()
        if meta_row is None:
            raise WorkspaceError("Espacio de trabajo no inicializado")
        meta = dict(meta_row)

        nodes = [
            {
                "id": r["id"],
                "name": r["name"],
                "department": r["department"],
                "divipola_code": r["divipola_code"],
                "kind": r["kind"],
                "lon": float(r["lon"]),
                "lat": float(r["lat"]),
                "is_capital": bool(r["is_capital"]),
                "active": bool(r["active"]),
            }
            for r in conn.execute("SELECT * FROM workspace_node ORDER BY id")
        ]

        tolls_by_edge: dict[str, list[dict[str, Any]]] = {}
        for r in conn.execute("SELECT * FROM workspace_edge_toll ORDER BY edge_id, position"):
            tolls_by_edge.setdefault(r["edge_id"], []).append(
                {
                    "passage_id": r["passage_id"],
                    "station_id": r["station_id"],
                    "name": r["name"],
                    "department": r["department"],
                    "source": r["source"],
                    "lon": r["lon"],
                    "lat": r["lat"],
                    "active": bool(r["active"]),
                    "tariffs_cop_cent": json.loads(r["tariffs_json"]),
                }
            )

        edges = [
            {
                "id": r["id"],
                "from": r["from_node"],
                "to": r["to_node"],
                "name": r["name"],
                "corridor_code": r["corridor_code"],
                "source": r["source"],
                "distance_m": int(r["distance_m"]),
                "duration_s": None if r["duration_s"] is None else int(r["duration_s"]),
                "toll_coverage": r["toll_coverage"],
                "unsupported_cost_rule": bool(r["unsupported_cost_rule"]),
                "unsupported_rule_note": r["unsupported_rule_note"],
                "active": bool(r["active"]),
                "geometry": json.loads(r["geometry_json"]) if r["geometry_json"] else None,
                "tolls": tolls_by_edge.get(r["id"], []),
            }
            for r in conn.execute("SELECT * FROM workspace_edge ORDER BY id")
        ]

        forbidden_paths = [
            json.loads(r["edge_ids_json"])
            for r in conn.execute("SELECT edge_ids_json FROM workspace_forbidden_path ORDER BY path_id")
        ]

        dataset = {
            "schema_version": "1.0",
            "dataset_id": meta["dataset_id"],
            "revision_id": meta["revision_id"],
            "created_at": meta["updated_at"],
            "nodes": nodes,
            "edges": edges,
            "forbidden_paths": forbidden_paths,
        }
        return meta, dataset

    @staticmethod
    def write_full_dataset(
        conn: sqlite3.Connection,
        dataset: dict[str, Any],
        *,
        session_mode: str,
        operation: str,
        actor: str,
        summary: str,
        revision_number: int,
        revision_id: str,
        digest: str,
        timestamp: str,
    ) -> None:
        dataset_id = str(dataset.get("dataset_id") or "pera_workspace")
        with transaction(conn):
            conn.execute("DELETE FROM workspace_edge_toll")
            conn.execute("DELETE FROM workspace_forbidden_path")
            conn.execute("DELETE FROM workspace_edge")
            conn.execute("DELETE FROM workspace_node")

            for n in dataset.get("nodes", []):
                conn.execute(
                    """
                    INSERT INTO workspace_node(
                        id, name, department, divipola_code, kind, lon, lat, is_capital, active
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    (
                        n["id"],
                        n.get("name") or n["id"],
                        n.get("department") or "",
                        n.get("divipola_code") or "",
                        n.get("kind") or "city",
                        float(n["lon"]),
                        float(n["lat"]),
                        1 if n.get("is_capital", False) else 0,
                        1 if n.get("active", True) else 0,
                    ),
                )

            for e in dataset.get("edges", []):
                geom = e.get("geometry")
                conn.execute(
                    """
                    INSERT INTO workspace_edge(
                        id, from_node, to_node, name, corridor_code, source,
                        distance_m, duration_s, toll_coverage, unsupported_cost_rule,
                        unsupported_rule_note, active, geometry_json
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    (
                        e["id"],
                        e["from"],
                        e["to"],
                        e.get("name") or e["id"],
                        e.get("corridor_code") or "",
                        e.get("source") or "",
                        int(e["distance_m"]),
                        None if e.get("duration_s") is None else int(e["duration_s"]),
                        e.get("toll_coverage") or "unknown",
                        1 if e.get("unsupported_cost_rule", False) else 0,
                        e.get("unsupported_rule_note") or "",
                        1 if e.get("active", True) else 0,
                        json.dumps(geom, separators=(",", ":")) if geom is not None else None,
                    ),
                )
                for pos, t in enumerate(e.get("tolls", [])):
                    conn.execute(
                        """
                        INSERT INTO workspace_edge_toll(
                            passage_id, edge_id, position, station_id, name,
                            department, source, lon, lat, tariffs_json, active
                        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                        (
                            t["passage_id"],
                            e["id"],
                            pos,
                            t["station_id"],
                            t.get("name") or t["station_id"],
                            t.get("department") or "",
                            t.get("source") or "",
                            t.get("lon"),
                            t.get("lat"),
                            json.dumps(t.get("tariffs_cop_cent") or {}, sort_keys=True),
                            1 if t.get("active", True) else 0,
                        ),
                    )

            for idx, fp in enumerate(dataset.get("forbidden_paths", [])):
                conn.execute(
                    "INSERT INTO workspace_forbidden_path(path_id, edge_ids_json) VALUES (?, ?)",
                    (f"fp-{idx + 1}", json.dumps(fp)),
                )

            conn.execute(
                """
                INSERT INTO workspace_meta(
                    singleton, session_mode, dataset_id, revision_number, revision_id, content_sha256, updated_at
                ) VALUES (1, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(singleton) DO UPDATE SET
                    session_mode=excluded.session_mode,
                    dataset_id=excluded.dataset_id,
                    revision_number=excluded.revision_number,
                    revision_id=excluded.revision_id,
                    content_sha256=excluded.content_sha256,
                    updated_at=excluded.updated_at
                """,
                (session_mode, dataset_id, revision_number, revision_id, digest, timestamp),
            )
            conn.execute(
                """
                INSERT INTO workspace_revision_log(
                    revision_number, revision_id, operation, actor, summary, content_sha256, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                (revision_number, revision_id, operation, actor, summary, digest, timestamp),
            )

    @staticmethod
    def list_revisions(conn: sqlite3.Connection, limit: int = 30) -> list[dict[str, Any]]:
        return [
            dict(r)
            for r in conn.execute(
                "SELECT * FROM workspace_revision_log ORDER BY log_id DESC LIMIT ?",
                (limit,),
            )
        ]

    @staticmethod
    def record_query(
        conn: sqlite3.Connection,
        *,
        revision_number: int,
        origin_id: str,
        destination_id: str,
        vehicle_category: str,
        efficiency_m_per_l: int,
        price_cent_per_l: int,
        best_distance_m: int | None,
        best_duration_s: int | None,
        best_total_cost_cent: int | None,
        status: str,
        queried_at: str,
    ) -> None:
        with transaction(conn):
            conn.execute(
                """
                INSERT INTO workspace_query_log(
                    revision_number, origin_id, destination_id, vehicle_category,
                    efficiency_m_per_l, price_cent_per_l, best_distance_m,
                    best_duration_s, best_total_cost_cent, status, queried_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    revision_number,
                    origin_id,
                    destination_id,
                    vehicle_category,
                    efficiency_m_per_l,
                    price_cent_per_l,
                    best_distance_m,
                    best_duration_s,
                    best_total_cost_cent,
                    status,
                    queried_at,
                ),
            )

    @staticmethod
    def read_query_summary(conn: sqlite3.Connection, limit: int = 10) -> tuple[int, list[dict[str, Any]]]:
        total = int(conn.execute("SELECT COUNT(*) FROM workspace_query_log").fetchone()[0])
        recent = [
            dict(r)
            for r in conn.execute(
                "SELECT origin_id, destination_id, best_distance_m, best_duration_s, "
                "best_total_cost_cent, status, queried_at "
                "FROM workspace_query_log ORDER BY query_id DESC LIMIT ?",
                (limit,),
            )
        ]
        return total, recent

    @staticmethod
    def save_import_candidate(
        conn: sqlite3.Connection,
        *,
        candidate_id: str,
        base_revision: int,
        digest: str,
        payload: dict[str, Any],
        report: dict[str, Any],
        valid: bool,
        created_at: str,
    ) -> None:
        with transaction(conn):
            conn.execute(
                """
                INSERT INTO workspace_import_candidate(
                    candidate_id, base_revision, content_sha256, payload_json, report_json, valid, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    candidate_id,
                    base_revision,
                    digest,
                    json.dumps(payload, ensure_ascii=False),
                    json.dumps(report, ensure_ascii=False),
                    1 if valid else 0,
                    created_at,
                ),
            )

    @staticmethod
    def find_committed_import(conn: sqlite3.Connection, idempotency_key: str) -> sqlite3.Row | None:
        return conn.execute(
            "SELECT candidate_id FROM workspace_import_candidate WHERE committed_key = ?",
            (idempotency_key,),
        ).fetchone()

    @staticmethod
    def find_import_candidate(conn: sqlite3.Connection, candidate_id: str) -> sqlite3.Row | None:
        return conn.execute(
            "SELECT * FROM workspace_import_candidate WHERE candidate_id = ?",
            (candidate_id,),
        ).fetchone()

    @staticmethod
    def mark_import_committed(conn: sqlite3.Connection, candidate_id: str, idempotency_key: str) -> None:
        with transaction(conn):
            conn.execute(
                "UPDATE workspace_import_candidate SET committed_key = ? WHERE candidate_id = ?",
                (idempotency_key, candidate_id),
            )
