"""Transactional operational workspace, SQLite persistence, and immutable C++ NetworkGraph manager."""
from __future__ import annotations

import hashlib
import importlib
import json
import math
import sqlite3
import statistics as py_stats
import sys
import threading
import uuid
from contextlib import closing
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from storage.consolidate import ROOT
from storage.db import connect, migrate, transaction

BUILD_RELEASE = ROOT / ".local/routing_build/Release"
DEFAULT_NATIONAL_DATASET = ROOT / "data/releases/pera_colombia_capitales_v1.json"
MUNICIPAL_NATIONAL_DATASET = ROOT / "data/releases/pera_colombia_municipios_v2.json"


class WorkspaceError(Exception):
    status_code = 400


class RevisionConflictError(WorkspaceError):
    status_code = 409


class ReferentialIntegrityError(WorkspaceError):
    status_code = 409


class NotFoundError(WorkspaceError):
    status_code = 404


class ValidationError(WorkspaceError):
    status_code = 422


def _now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _load_native():
    if str(BUILD_RELEASE) not in sys.path:
        sys.path.insert(0, str(BUILD_RELEASE))
    return importlib.import_module("pera_routing")


def canonical_hash(dataset: dict[str, Any]) -> str:
    """Deterministic SHA-256 over semantic network content (excluding revision metadata)."""
    normalized = {
        "schema_version": dataset.get("schema_version", "1.0"),
        "nodes": sorted(dataset.get("nodes", []), key=lambda n: n["id"]),
        "edges": sorted(
            [
                {
                    **e,
                    "tolls": sorted(e.get("tolls", []), key=lambda t: t["passage_id"]),
                }
                for e in dataset.get("edges", [])
            ],
            key=lambda e: e["id"],
        ),
        "forbidden_paths": sorted(dataset.get("forbidden_paths", [])),
    }
    raw = json.dumps(normalized, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    return hashlib.sha256(raw).hexdigest()


def build_cpp_graph(dataset: dict[str, Any]):
    """Validate and compile an immutable C++ NetworkGraph snapshot from canonical dict."""
    native = _load_native()
    c_nodes = []
    for n in dataset.get("nodes", []):
        obj = native.NetworkNode()
        obj.id = str(n["id"])
        obj.name = str(n.get("name") or n["id"])
        obj.department = str(n.get("department") or "")
        obj.divipola_code = str(n.get("divipola_code") or "")
        obj.kind = str(n.get("kind") or "city")
        obj.lon = float(n["lon"])
        obj.lat = float(n["lat"])
        obj.is_capital = bool(n.get("is_capital", False))
        obj.active = bool(n.get("active", True))
        c_nodes.append(obj)

    c_edges = []
    for e in dataset.get("edges", []):
        obj = native.NetworkEdge()
        obj.id = str(e["id"])
        obj.from_node = str(e["from"])
        obj.to_node = str(e["to"])
        obj.name = str(e.get("name") or e["id"])
        obj.corridor_code = str(e.get("corridor_code") or "")
        obj.source = str(e.get("source") or "")
        obj.distance_m = int(e["distance_m"])
        obj.duration_s = None if e.get("duration_s") is None else int(e["duration_s"])
        cov = str(e.get("toll_coverage") or "unknown")
        if not hasattr(native.TollCoverage, cov):
            raise ValidationError(f"Cobertura de peaje inválida: {cov}")
        obj.toll_coverage = getattr(native.TollCoverage, cov)
        obj.unsupported_cost_rule = bool(e.get("unsupported_cost_rule", False))
        obj.unsupported_rule_note = str(e.get("unsupported_rule_note") or "")
        obj.active = bool(e.get("active", True))
        c_tolls = []
        for t in e.get("tolls", []):
            to = native.TollCharge()
            to.passage_id = str(t["passage_id"])
            to.station_id = str(t["station_id"])
            to.name = str(t.get("name") or t["station_id"])
            to.source = str(t.get("source") or "")
            to.active = bool(t.get("active", True))
            to.tariffs_cop_cent = {str(k): int(v) for k, v in (t.get("tariffs_cop_cent") or {}).items() if v is not None}
            c_tolls.append(to)
        obj.tolls = c_tolls
        c_edges.append(obj)

    try:
        return native.NetworkGraph(c_nodes, c_edges, dataset.get("forbidden_paths", []))
    except Exception as exc:
        raise ValidationError(f"Validación estructural C++ rechazada: {exc}") from exc


class _Snapshot:
    def __init__(self, meta: dict[str, Any], dataset: dict[str, Any], cpp_graph: Any):
        self.meta = meta
        self.dataset = dataset
        self.cpp_graph = cpp_graph
        self.nodes_by_id = {n["id"]: n for n in dataset["nodes"]}
        self.edges_by_id = {e["id"]: e for e in dataset["edges"]}
        self.tolls_by_passage = {
            t["passage_id"]: {**t, "edge_id": e["id"]}
            for e in dataset["edges"]
            for t in e.get("tolls", [])
        }


class WorkspaceService:
    def __init__(
        self,
        db_path: Path | str = ROOT / "data/pera.sqlite3",
        default_dataset_path: Path | str = DEFAULT_NATIONAL_DATASET,
        auto_load_default: bool = True,
    ):
        self.db_path = Path(db_path)
        self.default_dataset_path = Path(default_dataset_path)
        self._lock = threading.RLock()
        self._snapshot: _Snapshot | None = None
        self.native = _load_native()
        self._startup(auto_load_default=auto_load_default)

    def _connect(self) -> sqlite3.Connection:
        return connect(self.db_path)

    def _startup(self, auto_load_default: bool) -> None:
        with self._lock:
            with closing(self._connect()) as conn:
                migrate(conn)
                meta = conn.execute("SELECT * FROM workspace_meta WHERE singleton = 1").fetchone()
                if meta is None:
                    if auto_load_default and self.default_dataset_path.exists():
                        ds = json.loads(self.default_dataset_path.read_text(encoding="utf-8"))
                        self._write_full_dataset(
                            conn,
                            ds,
                            session_mode="national_default",
                            operation="startup_load_national",
                            actor="system",
                            summary="Carga inicial automática de la red nacional de 32 capitales",
                            revision_number=1,
                        )
                    else:
                        empty_ds = self._empty_dataset()
                        self._write_full_dataset(
                            conn,
                            empty_ds,
                            session_mode="empty",
                            operation="startup_empty",
                            actor="system",
                            summary="Inicio de sesión vacía sin datos precargados",
                            revision_number=0,
                        )
                self._snapshot = self._reload_snapshot_from_db(conn)

    @staticmethod
    def _empty_dataset() -> dict[str, Any]:
        return {
            "schema_version": "1.0",
            "dataset_id": "pera_empty_session",
            "revision_id": "rev-0",
            "created_at": _now_iso(),
            "attribution": "Sesión vacía iniciada por el usuario",
            "nodes": [],
            "edges": [],
            "forbidden_paths": [],
        }

    def _read_dataset_from_db(self, conn: sqlite3.Connection) -> tuple[dict[str, Any], dict[str, Any]]:
        meta_row = conn.execute("SELECT * FROM workspace_meta WHERE singleton = 1").fetchone()
        if meta_row is None:
            raise WorkspaceError("Espacio de trabajo no inicializado")
        meta = dict(meta_row)

        nodes = []
        for r in conn.execute("SELECT * FROM workspace_node ORDER BY id"):
            nodes.append(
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
            )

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

        edges = []
        for r in conn.execute("SELECT * FROM workspace_edge ORDER BY id"):
            edges.append(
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
            )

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

    def _reload_snapshot_from_db(self, conn: sqlite3.Connection) -> _Snapshot:
        meta, dataset = self._read_dataset_from_db(conn)
        cpp_graph = build_cpp_graph(dataset)
        return _Snapshot(meta, dataset, cpp_graph)

    def _write_full_dataset(
        self,
        conn: sqlite3.Connection,
        dataset: dict[str, Any],
        *,
        session_mode: str,
        operation: str,
        actor: str,
        summary: str,
        revision_number: int,
    ) -> _Snapshot:
        # Step 1: Validate in C++ BEFORE touching SQLite (R02 / R09)
        cpp_graph = build_cpp_graph(dataset)
        digest = canonical_hash(dataset)
        now = _now_iso()
        dataset_id = str(dataset.get("dataset_id") or "pera_workspace")
        rev_id = f"rev-{revision_number}-{digest[:8]}"

        with transaction(conn):
            conn.execute("DELETE FROM workspace_edge_toll")
            conn.execute("DELETE FROM workspace_forbidden_path")
            conn.execute("DELETE FROM workspace_edge")
            conn.execute("DELETE FROM workspace_node")

            for n in dataset.get("nodes", []):
                conn.execute(
                    """
                    INSERT INTO workspace_node(id, name, department, divipola_code, kind, lon, lat, is_capital, active)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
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
                INSERT INTO workspace_meta(singleton, session_mode, dataset_id, revision_number, revision_id, content_sha256, updated_at)
                VALUES (1, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(singleton) DO UPDATE SET
                    session_mode=excluded.session_mode,
                    dataset_id=excluded.dataset_id,
                    revision_number=excluded.revision_number,
                    revision_id=excluded.revision_id,
                    content_sha256=excluded.content_sha256,
                    updated_at=excluded.updated_at
                """,
                (session_mode, dataset_id, revision_number, rev_id, digest, now),
            )
            conn.execute(
                """
                INSERT INTO workspace_revision_log(revision_number, revision_id, operation, actor, summary, content_sha256, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                (revision_number, rev_id, operation, actor, summary, digest, now),
            )

        meta, persisted_ds = self._read_dataset_from_db(conn)
        return _Snapshot(meta, persisted_ds, cpp_graph)

    def _check_expected_revision(self, expected_revision: int | None) -> _Snapshot:
        assert self._snapshot is not None
        if expected_revision is not None and expected_revision != self._snapshot.meta["revision_number"]:
            raise RevisionConflictError(
                f"Conflicto de revisión: esperada {expected_revision}, actual {self._snapshot.meta['revision_number']}"
            )
        return self._snapshot

    def _mutate(
        self,
        mutator,
        *,
        expected_revision: int | None,
        operation: str,
        summary: str,
        actor: str = "user",
        session_mode: str | None = None,
    ) -> dict[str, Any]:
        with self._lock:
            snap = self._check_expected_revision(expected_revision)
            candidate = json.loads(json.dumps(snap.dataset))
            mutator(candidate)
            next_rev = int(snap.meta["revision_number"]) + 1
            mode = session_mode or snap.meta["session_mode"]
            if mode == "empty" and (candidate["nodes"] or candidate["edges"]):
                mode = "custom"
            with closing(self._connect()) as conn:
                new_snap = self._write_full_dataset(
                    conn,
                    candidate,
                    session_mode=mode,
                    operation=operation,
                    actor=actor,
                    summary=summary,
                    revision_number=next_rev,
                )
            self._snapshot = new_snap
            return dict(new_snap.meta)

    # --- Health & Session ---

    def health(self) -> dict[str, Any]:
        with self._lock:
            snap = self._snapshot
            assert snap is not None
            with closing(self._connect()) as conn:
                db_meta = dict(conn.execute("SELECT * FROM workspace_meta WHERE singleton = 1").fetchone())
            ram_sha = snap.meta["content_sha256"]
            db_sha = db_meta["content_sha256"]
            synced = ram_sha == db_sha and snap.meta["revision_number"] == db_meta["revision_number"]
            summary = snap.cpp_graph.summary("I")
            return {
                "status": "ok" if synced else "degraded",
                "engine_contract_version": self.native.contract_version,
                "session_mode": snap.meta["session_mode"],
                "dataset_id": snap.meta["dataset_id"],
                "revision_number": snap.meta["revision_number"],
                "revision_id": snap.meta["revision_id"],
                "ram_sha256": ram_sha,
                "db_sha256": db_sha,
                "synchronized": synced,
                "active_nodes": summary.active_nodes,
                "active_capitals": summary.active_capitals,
                "active_municipalities": max(0, summary.active_nodes - summary.active_capitals),
                "road_connected_capitals": summary.road_connected_capitals,
                "active_edges": summary.active_edges,
                "unique_toll_stations": summary.unique_toll_stations,
            }

    def initialize_session(
        self,
        *,
        mode: str,
        payload: dict[str, Any] | None = None,
        expected_revision: int | None = None,
        confirm_reset: bool = False,
        actor: str = "user",
    ) -> dict[str, Any]:
        with self._lock:
            snap = self._check_expected_revision(expected_revision)
            has_existing_data = bool(snap.dataset["nodes"] or snap.dataset["edges"])
            if has_existing_data and not confirm_reset:
                raise RevisionConflictError(
                    "Reemplazar el dataset activo requiere confirm_reset=true y la revisión esperada"
                )

            db_session_mode = mode
            if mode == "empty":
                ds = self._empty_dataset()
                summary_text = "Sesión reinicializada vacía (sin datos precargados)"
            elif mode == "national_default":
                if not DEFAULT_NATIONAL_DATASET.exists():
                    raise NotFoundError("Dataset nacional de 32 capitales no encontrado")
                ds = json.loads(DEFAULT_NATIONAL_DATASET.read_text(encoding="utf-8"))
                summary_text = "Carga de la red nacional de 32 capitales de Colombia"
            elif mode == "national_municipal":
                if not MUNICIPAL_NATIONAL_DATASET.exists():
                    raise NotFoundError("Dataset nacional municipal no encontrado")
                ds = json.loads(MUNICIPAL_NATIONAL_DATASET.read_text(encoding="utf-8"))
                db_session_mode = "national_default"
                summary_text = "Carga de la red nacional ampliada (32 capitales + municipios de Colombia)"
            elif mode == "custom":
                if not isinstance(payload, dict):
                    raise ValidationError("Se requiere payload JSON canónico para modo custom")
                ds = payload
                summary_text = f"Carga de dataset personalizado ({ds.get('dataset_id', 'custom')})"
            else:
                raise ValidationError(f"Modo de sesión no soportado: {mode}")

            next_rev = int(snap.meta["revision_number"]) + 1
            with closing(self._connect()) as conn:
                new_snap = self._write_full_dataset(
                    conn,
                    ds,
                    session_mode=db_session_mode,
                    operation=f"session_init_{mode}",
                    actor=actor,
                    summary=summary_text,
                    revision_number=next_rev,
                )
            self._snapshot = new_snap
            return self.health()

    def current_dataset_info(self) -> dict[str, Any]:
        with self._lock:
            snap = self._snapshot
            assert snap is not None
            s = snap.cpp_graph.summary("I")
            return {
                **snap.meta,
                "summary": {
                    "total_nodes": s.total_nodes,
                    "active_nodes": s.active_nodes,
                    "total_capitals": s.total_capitals,
                    "active_capitals": s.active_capitals,
                    "road_connected_capitals": s.road_connected_capitals,
                    "total_edges": s.total_edges,
                    "active_edges": s.active_edges,
                    "verified_toll_edges": s.verified_toll_edges,
                    "timed_edges": s.timed_edges,
                    "total_toll_passages": s.total_toll_passages,
                    "unique_toll_stations": s.unique_toll_stations,
                    "weakly_connected_components": s.weakly_connected_components,
                },
            }

    def list_revisions(self, limit: int = 30) -> list[dict[str, Any]]:
        with closing(self._connect()) as conn:
            return [
                dict(r)
                for r in conn.execute(
                    "SELECT * FROM workspace_revision_log ORDER BY log_id DESC LIMIT ?", (limit,)
                )
            ]

    # --- CRUD: Nodes / Cities ---

    def list_nodes(self, only_capitals: bool = False, only_active: bool = False) -> dict[str, Any]:
        with self._lock:
            snap = self._snapshot
            assert snap is not None
            connected_ids = set()
            for e in snap.dataset["edges"]:
                if e["active"] and snap.nodes_by_id[e["from"]]["active"] and snap.nodes_by_id[e["to"]]["active"]:
                    connected_ids.add(e["from"])
                    connected_ids.add(e["to"])

            items = []
            for n in snap.dataset["nodes"]:
                if only_capitals and not n["is_capital"]:
                    continue
                if only_active and not n["active"]:
                    continue
                items.append({**n, "road_connected": n["id"] in connected_ids})
            return {"revision_number": snap.meta["revision_number"], "items": items}

    def create_node(self, node: dict[str, Any], expected_revision: int | None = None) -> dict[str, Any]:
        def apply(ds):
            if any(n["id"] == node["id"] for n in ds["nodes"]):
                raise RevisionConflictError(f"Ya existe el nodo {node['id']}")
            ds["nodes"].append(node)

        meta = self._mutate(
            apply,
            expected_revision=expected_revision,
            operation="create_node",
            summary=f"Alta de nodo/ciudad {node['id']} ({node.get('name', '')})",
        )
        return {"revision_number": meta["revision_number"], "item": node}

    def update_node(self, node_id: str, patch: dict[str, Any], expected_revision: int | None = None) -> dict[str, Any]:
        updated: dict[str, Any] = {}

        def apply(ds):
            target = next((n for n in ds["nodes"] if n["id"] == node_id), None)
            if target is None:
                raise NotFoundError(f"Nodo no encontrado: {node_id}")
            for key in ("name", "department", "divipola_code", "kind", "lon", "lat", "is_capital", "active"):
                if key in patch and patch[key] is not None:
                    target[key] = patch[key]
            updated.update(target)

        meta = self._mutate(
            apply,
            expected_revision=expected_revision,
            operation="update_node",
            summary=f"Actualización de nodo {node_id}",
        )
        return {"revision_number": meta["revision_number"], "item": updated}

    def delete_node(self, node_id: str, expected_revision: int | None = None) -> dict[str, Any]:
        def apply(ds):
            if not any(n["id"] == node_id for n in ds["nodes"]):
                raise NotFoundError(f"Nodo no encontrado: {node_id}")
            refs = [e["id"] for e in ds["edges"] if e["from"] == node_id or e["to"] == node_id]
            if refs:
                raise ReferentialIntegrityError(
                    f"No se puede eliminar {node_id}: está referenciado por {len(refs)} tramo(s). "
                    "Desactívelo o elimine primero los tramos asociados."
                )
            ds["nodes"] = [n for n in ds["nodes"] if n["id"] != node_id]

        meta = self._mutate(
            apply,
            expected_revision=expected_revision,
            operation="delete_node",
            summary=f"Eliminación controlada de nodo {node_id}",
        )
        return {"revision_number": meta["revision_number"], "deleted_id": node_id}

    # --- CRUD: Edges / Routes ---

    def list_edges(self, include_geometry: bool = False) -> dict[str, Any]:
        with self._lock:
            snap = self._snapshot
            assert snap is not None
            items = []
            for e in snap.dataset["edges"]:
                item = dict(e)
                if not include_geometry:
                    item.pop("geometry", None)
                items.append(item)
            return {"revision_number": snap.meta["revision_number"], "items": items}

    def create_edge(self, edge: dict[str, Any], expected_revision: int | None = None) -> dict[str, Any]:
        def apply(ds):
            if any(e["id"] == edge["id"] for e in ds["edges"]):
                raise RevisionConflictError(f"Ya existe el tramo {edge['id']}")
            ds["edges"].append(edge)

        meta = self._mutate(
            apply,
            expected_revision=expected_revision,
            operation="create_edge",
            summary=f"Alta de tramo {edge['id']} ({edge['from']} -> {edge['to']})",
        )
        return {"revision_number": meta["revision_number"], "item": edge}

    def update_edge(self, edge_id: str, patch: dict[str, Any], expected_revision: int | None = None) -> dict[str, Any]:
        updated: dict[str, Any] = {}

        def apply(ds):
            target = next((e for e in ds["edges"] if e["id"] == edge_id), None)
            if target is None:
                raise NotFoundError(f"Tramo no encontrado: {edge_id}")
            for key in (
                "name", "corridor_code", "source", "distance_m", "duration_s",
                "toll_coverage", "unsupported_cost_rule", "unsupported_rule_note", "active", "geometry", "tolls",
            ):
                if key in patch:
                    if patch[key] is None and key not in ("duration_s", "geometry"):
                        continue
                    target[key] = patch[key]
            updated.update(target)

        meta = self._mutate(
            apply,
            expected_revision=expected_revision,
            operation="update_edge",
            summary=f"Actualización de tramo {edge_id}",
        )
        return {"revision_number": meta["revision_number"], "item": updated}

    def delete_edge(self, edge_id: str, expected_revision: int | None = None) -> dict[str, Any]:
        def apply(ds):
            if not any(e["id"] == edge_id for e in ds["edges"]):
                raise NotFoundError(f"Tramo no encontrado: {edge_id}")
            ds["edges"] = [e for e in ds["edges"] if e["id"] != edge_id]
            ds["forbidden_paths"] = [fp for fp in ds["forbidden_paths"] if edge_id not in fp]

        meta = self._mutate(
            apply,
            expected_revision=expected_revision,
            operation="delete_edge",
            summary=f"Eliminación de tramo {edge_id}",
        )
        return {"revision_number": meta["revision_number"], "deleted_id": edge_id}

    # --- CRUD: Tolls ---

    def list_tolls(self) -> dict[str, Any]:
        with self._lock:
            snap = self._snapshot
            assert snap is not None
            items = []
            for e in snap.dataset["edges"]:
                for t in e.get("tolls", []):
                    items.append({**t, "edge_id": e["id"], "edge_name": e["name"], "from": e["from"], "to": e["to"]})
            return {"revision_number": snap.meta["revision_number"], "items": items}

    def upsert_toll(self, edge_id: str, toll: dict[str, Any], expected_revision: int | None = None) -> dict[str, Any]:
        def apply(ds):
            edge = next((e for e in ds["edges"] if e["id"] == edge_id), None)
            if edge is None:
                raise NotFoundError(f"Tramo no encontrado: {edge_id}")
            tolls = edge.setdefault("tolls", [])
            idx = next((i for i, t in enumerate(tolls) if t["passage_id"] == toll["passage_id"]), None)
            if idx is None:
                tolls.append(toll)
            else:
                tolls[idx] = toll

        meta = self._mutate(
            apply,
            expected_revision=expected_revision,
            operation="upsert_toll",
            summary=f"Alta/edición de peaje {toll['passage_id']} en {edge_id}",
        )
        return {"revision_number": meta["revision_number"], "item": {**toll, "edge_id": edge_id}}

    def delete_toll(self, passage_id: str, expected_revision: int | None = None) -> dict[str, Any]:
        def apply(ds):
            found = False
            for e in ds["edges"]:
                before = len(e.get("tolls", []))
                e["tolls"] = [t for t in e.get("tolls", []) if t["passage_id"] != passage_id]
                if len(e["tolls"]) != before:
                    found = True
            if not found:
                raise NotFoundError(f"Paso de peaje no encontrado: {passage_id}")

        meta = self._mutate(
            apply,
            expected_revision=expected_revision,
            operation="delete_toll",
            summary=f"Eliminación de paso de peaje {passage_id}",
        )
        return {"revision_number": meta["revision_number"], "deleted_id": passage_id}

    # --- Routing & Comparison (C++ Engine) ---

    def compare_routes(
        self,
        *,
        origin: str,
        destination: str,
        efficiency_m_per_l: int,
        price_cent_per_l: int,
        vehicle_category: str = "I",
        criteria: list[str] | None = None,
        include_trace: bool = False,
        max_trace_events: int = 2000,
        log_query: bool = True,
    ) -> dict[str, Any]:
        with self._lock:
            snap = self._snapshot
            assert snap is not None

        if not snap.dataset["nodes"]:
            raise ValidationError("La sesión actual está vacía. Cargue un dataset o agregue ciudades.")
        if origin not in snap.nodes_by_id or destination not in snap.nodes_by_id:
            raise ValidationError("Ciudad de origen o destino no encontrada en la revisión activa")
        if not snap.nodes_by_id[origin]["active"] or not snap.nodes_by_id[destination]["active"]:
            raise ValidationError("La ciudad de origen o destino está desactivada")

        crit_names = criteria or ["distance", "time", "fuel", "tolls", "total_cost"]
        crit_enums = []
        for c in crit_names:
            if not hasattr(self.native.Criterion, c):
                raise ValidationError(f"Criterio no válido: {c}")
            crit_enums.append(getattr(self.native.Criterion, c))

        profile = self.native.VehicleProfile(int(efficiency_m_per_l), int(price_cent_per_l), str(vehicle_category))

        try:
            native_results = snap.cpp_graph.compare_all(
                origin,
                destination,
                profile,
                crit_enums,
                bool(include_trace),
                int(max_trace_events),
            )
        except Exception as exc:
            raise ValidationError(str(exc)) from exc

        results_payload = []
        for r in native_results:
            coords: list[list[float]] = []
            schematic = False
            edge_details = []
            for eid in r.edge_ids:
                ed = snap.edges_by_id[eid]
                geom = ed.get("geometry")
                if geom and len(geom) >= 2:
                    seg = geom
                else:
                    schematic = True
                    na, nb = snap.nodes_by_id[ed["from"]], snap.nodes_by_id[ed["to"]]
                    seg = [[na["lon"], na["lat"]], [nb["lon"], nb["lat"]]]
                if coords and coords[-1] == seg[0]:
                    coords.extend(seg[1:])
                else:
                    coords.extend(seg)
                edge_details.append(
                    {
                        "id": eid,
                        "from": ed["from"],
                        "from_name": snap.nodes_by_id[ed["from"]]["name"],
                        "to": ed["to"],
                        "to_name": snap.nodes_by_id[ed["to"]]["name"],
                        "name": ed["name"],
                        "corridor_code": ed["corridor_code"],
                        "distance_m": ed["distance_m"],
                        "duration_s": ed["duration_s"],
                        "source": ed["source"],
                        "toll_coverage": ed["toll_coverage"],
                    }
                )

            charged_tolls = []
            for ct in r.charged_tolls:
                tmeta = snap.tolls_by_passage.get(ct.passage_id, {})
                charged_tolls.append(
                    {
                        "passage_id": ct.passage_id,
                        "station_id": ct.station_id,
                        "name": ct.name,
                        "edge_id": ct.edge_id,
                        "amount_cop_cent": ct.amount_cop_cent,
                        "department": tmeta.get("department", ""),
                        "source": tmeta.get("source", ""),
                        "lon": tmeta.get("lon"),
                        "lat": tmeta.get("lat"),
                    }
                )

            results_payload.append(
                {
                    "criterion": r.criterion.name,
                    "status": r.status.name,
                    "message": r.message,
                    "node_ids": list(r.node_ids),
                    "node_names": [snap.nodes_by_id[nid]["name"] for nid in r.node_ids],
                    "edge_ids": list(r.edge_ids),
                    "edges": edge_details,
                    "charged_tolls": charged_tolls,
                    "distance_m": r.distance_m,
                    "duration_s": r.duration_s,
                    "fuel_liters": r.fuel_liters,
                    "fuel_cost_cent": r.fuel_cost_cent,
                    "toll_cost_cent": r.toll_cost_cent,
                    "total_cost_cent": r.total_cost_cent,
                    "settled_states": r.settled_states,
                    "coordinates": coords,
                    "schematic": schematic,
                    "warnings": list(r.warnings),
                    "trace_truncated": r.trace_truncated,
                    "trace": [
                        {
                            "step": ev.step,
                            "kind": ev.kind,
                            "node_id": ev.node_id,
                            "node_name": snap.nodes_by_id[ev.node_id]["name"] if ev.node_id in snap.nodes_by_id else ev.node_id,
                            "edge_id": ev.edge_id,
                            "accumulated_weight": ev.accumulated_weight,
                        }
                        for ev in r.trace
                    ],
                }
            )

        # Check whether distinct criteria produced identical routes
        unique_paths = {tuple(item["edge_ids"]) for item in results_payload if item["edge_ids"]}
        by_crit = {item["criterion"]: item for item in results_payload}

        if log_query:
            best_d = by_crit.get("distance")
            best_t = by_crit.get("time")
            best_c = by_crit.get("total_cost")
            overall_status = best_d["status"] if best_d else results_payload[0]["status"]
            with closing(self._connect()) as conn:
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
                            snap.meta["revision_number"],
                            origin,
                            destination,
                            vehicle_category,
                            efficiency_m_per_l,
                            price_cent_per_l,
                            best_d["distance_m"] if best_d and best_d["status"] in ("ok", "partial") else None,
                            best_t["duration_s"] if best_t and best_t["status"] in ("ok", "partial") else None,
                            best_c["total_cost_cent"] if best_c and best_c["status"] in ("ok", "partial") else None,
                            overall_status,
                            _now_iso(),
                        ),
                    )

        return {
            "dataset_id": snap.meta["dataset_id"],
            "revision_number": snap.meta["revision_number"],
            "revision_id": snap.meta["revision_id"],
            "engine_version": self.native.contract_version,
            "calculated_at": _now_iso(),
            "origin": snap.nodes_by_id[origin],
            "destination": snap.nodes_by_id[destination],
            "profile": {
                "efficiency_m_per_l": efficiency_m_per_l,
                "price_cent_per_l": price_cent_per_l,
                "vehicle_category": vehicle_category,
            },
            "distinct_route_count": len(unique_paths),
            "results": results_payload,
        }

    # --- Export & Preview/Commit Import (T14, T15, F08) ---

    def export_canonical(self) -> dict[str, Any]:
        with self._lock:
            assert self._snapshot is not None
            return json.loads(json.dumps(self._snapshot.dataset))

    def preview_import(self, payload: dict[str, Any]) -> dict[str, Any]:
        with self._lock:
            snap = self._snapshot
            assert snap is not None
            base_rev = int(snap.meta["revision_number"])

        errors: list[str] = []
        valid = True
        if not isinstance(payload, dict):
            valid = False
            errors.append("El archivo JSON debe tener un objeto raíz")
        else:
            if payload.get("schema_version") != "1.0":
                valid = False
                errors.append(f"schema_version no soportada: {payload.get('schema_version')!r} (esperada '1.0')")
            try:
                build_cpp_graph(payload)
            except Exception as exc:
                valid = False
                errors.append(str(exc))

        digest = canonical_hash(payload) if valid else hashlib.sha256(
            json.dumps(payload, default=str, sort_keys=True).encode("utf-8")
        ).hexdigest()
        cand_id = f"cand-{uuid.uuid4().hex[:12]}"
        report = {
            "valid": valid,
            "errors": errors,
            "nodes_count": len(payload.get("nodes", [])) if isinstance(payload, dict) else 0,
            "edges_count": len(payload.get("edges", [])) if isinstance(payload, dict) else 0,
            "tolls_count": sum(len(e.get("tolls", [])) for e in payload.get("edges", [])) if isinstance(payload, dict) else 0,
            "current_nodes_count": len(snap.dataset["nodes"]),
            "current_edges_count": len(snap.dataset["edges"]),
        }

        with closing(self._connect()) as conn:
            with transaction(conn):
                conn.execute(
                    """
                    INSERT INTO workspace_import_candidate(
                        candidate_id, base_revision, content_sha256, payload_json, report_json, valid, created_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?)
                    """,
                    (
                        cand_id,
                        base_rev,
                        digest,
                        json.dumps(payload, ensure_ascii=False),
                        json.dumps(report, ensure_ascii=False),
                        1 if valid else 0,
                        _now_iso(),
                    ),
                )

        return {
            "candidate_id": cand_id,
            "base_revision": base_rev,
            "content_sha256": digest,
            "valid": valid,
            "report": report,
        }

    def commit_import(
        self,
        candidate_id: str,
        *,
        expected_revision: int | None = None,
        idempotency_key: str | None = None,
        actor: str = "user",
    ) -> dict[str, Any]:
        with self._lock:
            with closing(self._connect()) as conn:
                if idempotency_key:
                    prev = conn.execute(
                        "SELECT candidate_id FROM workspace_import_candidate WHERE committed_key = ?",
                        (idempotency_key,),
                    ).fetchone()
                    if prev is not None:
                        return {**self.health(), "idempotent_replay": True}

                row = conn.execute(
                    "SELECT * FROM workspace_import_candidate WHERE candidate_id = ?", (candidate_id,)
                ).fetchone()
                if row is None:
                    raise NotFoundError(f"Candidato de importación no encontrado: {candidate_id}")
                if not row["valid"]:
                    raise ValidationError("No se puede publicar un candidato de importación inválido")

                snap = self._check_expected_revision(expected_revision)
                if int(row["base_revision"]) != int(snap.meta["revision_number"]):
                    raise RevisionConflictError(
                        f"La vista previa caducó: base {row['base_revision']} != revisión actual {snap.meta['revision_number']}"
                    )

                payload = json.loads(row["payload_json"])
                next_rev = int(snap.meta["revision_number"]) + 1
                new_snap = self._write_full_dataset(
                    conn,
                    payload,
                    session_mode="custom",
                    operation="import_commit",
                    actor=actor,
                    summary=f"Publicación de importación {candidate_id}",
                    revision_number=next_rev,
                )
                if idempotency_key:
                    with transaction(conn):
                        conn.execute(
                            "UPDATE workspace_import_candidate SET committed_key = ? WHERE candidate_id = ?",
                            (idempotency_key, candidate_id),
                        )
            self._snapshot = new_snap
            return {**self.health(), "idempotent_replay": False}

    # --- Descriptive Statistics (Python Engine -> Flutter Dashboard) ---

    @staticmethod
    def _histogram(values: list[float], bins: int = 6, unit: str = "") -> list[dict[str, Any]]:
        if not values:
            return []
        lo, hi = min(values), max(values)
        if math.isclose(lo, hi):
            return [{"label": f"{lo:.0f} {unit}".strip(), "min": lo, "max": hi, "count": len(values)}]
        width = (hi - lo) / bins
        counts = [0] * bins
        for v in values:
            idx = min(bins - 1, int((v - lo) / width))
            counts[idx] += 1
        out = []
        for i, c in enumerate(counts):
            a = lo + i * width
            b = lo + (i + 1) * width
            out.append({"label": f"{a:.0f}-{b:.0f}", "min": round(a, 2), "max": round(b, 2), "count": c})
        return out

    def statistics(self, category: str = "I") -> dict[str, Any]:
        with self._lock:
            snap = self._snapshot
            assert snap is not None

        cpp_sum = snap.cpp_graph.summary(category)
        active_edges = [
            e for e in snap.dataset["edges"]
            if e["active"] and snap.nodes_by_id[e["from"]]["active"] and snap.nodes_by_id[e["to"]]["active"]
        ]

        # Undirected unique corridor view (avoid double-counting fwd/rev in descriptive charts)
        seen_pairs = set()
        unique_corridors = []
        for e in active_edges:
            pair_key = (tuple(sorted((e["from"], e["to"]))), e.get("corridor_code", ""), e["name"])
            if pair_key in seen_pairs:
                continue
            seen_pairs.add(pair_key)
            unique_corridors.append(e)

        distances_km = [e["distance_m"] / 1000.0 for e in unique_corridors]
        durations_min = [e["duration_s"] / 60.0 for e in unique_corridors if e.get("duration_s") is not None]
        excluded_durations = len(unique_corridors) - len(durations_min)

        # Unique active toll stations for tariff distribution & department bar chart
        unique_stations: dict[str, dict[str, Any]] = {}
        for e in active_edges:
            for t in e.get("tolls", []):
                if not t.get("active", True):
                    continue
                unique_stations.setdefault(t["station_id"], t)

        tariff_cop: list[float] = []
        excluded_tariffs = 0
        dept_counts: dict[str, int] = {}
        for st in unique_stations.values():
            dept = st.get("department") or "Sin departamento"
            dept_counts[dept] = dept_counts.get(dept, 0) + 1
            amt = (st.get("tariffs_cop_cent") or {}).get(category)
            if amt is not None:
                tariff_cop.append(amt / 100.0)
            else:
                excluded_tariffs += 1

        top_departments = [
            {"label": dept, "count": cnt}
            for dept, cnt in sorted(dept_counts.items(), key=lambda kv: (-kv[1], kv[0]))[:10]
        ]

        corridor_toll_bars = []
        for e in unique_corridors:
            t_sum = 0
            complete = e["toll_coverage"] == "verified"
            for t in e.get("tolls", []):
                if not t.get("active", True) or category not in (t.get("tariffs_cop_cent") or {}):
                    complete = False
                    break
                t_sum += int(t["tariffs_cop_cent"][category])
            if complete and t_sum > 0:
                corridor_toll_bars.append(
                    {
                        "edge_id": e["id"],
                        "label": f"{snap.nodes_by_id[e['from']]['name']}–{snap.nodes_by_id[e['to']]['name']}",
                        "corridor": e["name"],
                        "toll_cop": round(t_sum / 100.0, 2),
                        "distance_km": round(e["distance_m"] / 1000.0, 1),
                        "tolls_count": len(e.get("tolls", [])),
                    }
                )
        corridor_toll_bars.sort(key=lambda x: (-x["toll_cop"], x["label"]))

        with closing(self._connect()) as conn:
            q_total = conn.execute("SELECT COUNT(*) FROM workspace_query_log").fetchone()[0]
            q_recent = [
                dict(r)
                for r in conn.execute(
                    "SELECT origin_id, destination_id, best_distance_m, best_duration_s, best_total_cost_cent, status, queried_at "
                    "FROM workspace_query_log ORDER BY query_id DESC LIMIT 10"
                )
            ]

        return {
            "dataset_id": snap.meta["dataset_id"],
            "revision_number": snap.meta["revision_number"],
            "revision_id": snap.meta["revision_id"],
            "generated_at": _now_iso(),
            "vehicle_category": category,
            "network_summary": {
                "total_nodes": cpp_sum.total_nodes,
                "active_nodes": cpp_sum.active_nodes,
                "total_capitals": cpp_sum.total_capitals,
                "active_capitals": cpp_sum.active_capitals,
                "active_municipalities": max(0, cpp_sum.active_nodes - cpp_sum.active_capitals),
                "departments_covered": len({n["department"] for n in snap.dataset["nodes"] if n.get("active", True) and n.get("department")}),
                "road_connected_capitals": cpp_sum.road_connected_capitals,
                "unconnected_capitals": cpp_sum.active_capitals - cpp_sum.road_connected_capitals,
                "total_edges": cpp_sum.total_edges,
                "active_edges": cpp_sum.active_edges,
                "unique_corridors": len(unique_corridors),
                "unique_toll_stations": len(unique_stations),
                "total_toll_passages": cpp_sum.total_toll_passages,
                "weakly_connected_components": cpp_sum.weakly_connected_components,
            },
            "distance_stats": {
                "population": "Corredores bidireccionales activos únicos",
                "unit": "km",
                "count": len(distances_km),
                "excluded_null": 0,
                "min": round(min(distances_km), 2) if distances_km else None,
                "max": round(max(distances_km), 2) if distances_km else None,
                "mean": round(py_stats.mean(distances_km), 2) if distances_km else None,
                "median": round(py_stats.median(distances_km), 2) if distances_km else None,
                "stdev": round(py_stats.stdev(distances_km), 2) if len(distances_km) >= 2 else None,
                "histogram": self._histogram(distances_km, bins=6, unit="km"),
            },
            "toll_stats": {
                "population": f"Estaciones de peaje únicas activas (Categoría {category})",
                "unit": "COP",
                "count": len(tariff_cop),
                "excluded_null": excluded_tariffs,
                "min": round(min(tariff_cop), 2) if tariff_cop else None,
                "max": round(max(tariff_cop), 2) if tariff_cop else None,
                "mean": round(py_stats.mean(tariff_cop), 2) if tariff_cop else None,
                "median": round(py_stats.median(tariff_cop), 2) if tariff_cop else None,
                "stdev": round(py_stats.stdev(tariff_cop), 2) if len(tariff_cop) >= 2 else None,
                "histogram": self._histogram(tariff_cop, bins=6, unit="COP"),
            },
            "duration_stats": {
                "population": "Corredores bidireccionales activos con tiempo estimado",
                "unit": "min",
                "count": len(durations_min),
                "excluded_null": excluded_durations,
                "mean": round(py_stats.mean(durations_min), 1) if durations_min else None,
                "median": round(py_stats.median(durations_min), 1) if durations_min else None,
            },
            "bars_tolls_by_department": {
                "population": "Estaciones únicas activas agrupadas por departamento/fuente",
                "unit": "estaciones",
                "items": top_departments,
            },
            "bars_costliest_corridors": {
                "population": f"Top corredores con mayor costo acumulado de peajes (Cat. {category})",
                "unit": "COP",
                "items": corridor_toll_bars[:8],
            },
            "query_stats": {
                "population": "Consultas de ruta ejecutadas en esta instancia",
                "total_queries": q_total,
                "recent": q_recent,
            },
        }
