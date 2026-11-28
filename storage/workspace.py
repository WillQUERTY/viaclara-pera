"""Transactional operational workspace facade coordinating SQLite repository, C++20 RAM snapshot, and analytics."""
from __future__ import annotations

import hashlib
import json
import sqlite3
import threading
import uuid
from contextlib import closing
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from storage.consolidate import ROOT
from storage.cpp_bridge import (
    BUILD_RELEASE,
    build_cpp_graph,
    canonical_hash,
    load_native as _load_native,
)
from storage.db import connect, migrate
from storage.errors import (
    NotFoundError,
    ReferentialIntegrityError,
    RevisionConflictError,
    ValidationError,
    WorkspaceError,
)
from storage.repository import WorkspaceRepository
from storage.statistics import build_histogram, compute_dashboard_statistics

DEFAULT_NATIONAL_DATASET = ROOT / "data/releases/pera_colombia_capitales_v1.json"
MUNICIPAL_NATIONAL_DATASET = ROOT / "data/releases/pera_colombia_municipios_v2.json"

__all__ = [
    "BUILD_RELEASE",
    "DEFAULT_NATIONAL_DATASET",
    "MUNICIPAL_NATIONAL_DATASET",
    "NotFoundError",
    "ReferentialIntegrityError",
    "RevisionConflictError",
    "ValidationError",
    "WorkspaceError",
    "WorkspaceService",
    "_load_native",
    "build_cpp_graph",
    "canonical_hash",
]


def _now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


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
    """Thread-safe coordinator maintaining atomic parity between SQLite and the immutable C++20 graph."""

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
        self._repo = WorkspaceRepository()
        self._startup(auto_load_default=auto_load_default)

    def _connect(self) -> sqlite3.Connection:
        return connect(self.db_path)

    def _startup(self, auto_load_default: bool) -> None:
        with self._lock:
            with closing(self._connect()) as conn:
                migrate(conn)
                meta = self._repo.read_meta(conn)
                if meta is None:
                    if auto_load_default and self.default_dataset_path.exists():
                        ds = json.loads(self.default_dataset_path.read_text(encoding="utf-8"))
                        self._commit_dataset(
                            conn,
                            ds,
                            session_mode="national_default",
                            operation="startup_load_national",
                            actor="system",
                            summary="Carga inicial automática de la red nacional de Colombia",
                            revision_number=1,
                        )
                    else:
                        self._commit_dataset(
                            conn,
                            self._empty_dataset(),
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

    def _reload_snapshot_from_db(self, conn: sqlite3.Connection) -> _Snapshot:
        meta, dataset = self._repo.read_dataset(conn)
        cpp_graph = build_cpp_graph(dataset)
        return _Snapshot(meta, dataset, cpp_graph)

    def _commit_dataset(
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
        # Validate in C++20 BEFORE modifying SQLite so invalid state can never be persisted.
        cpp_graph = build_cpp_graph(dataset)
        digest = canonical_hash(dataset)
        now = _now_iso()
        rev_id = f"rev-{revision_number}-{digest[:8]}"
        self._repo.write_full_dataset(
            conn,
            dataset,
            session_mode=session_mode,
            operation=operation,
            actor=actor,
            summary=summary,
            revision_number=revision_number,
            revision_id=rev_id,
            digest=digest,
            timestamp=now,
        )
        meta, persisted_ds = self._repo.read_dataset(conn)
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
                new_snap = self._commit_dataset(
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
                db_meta = self._repo.read_meta(conn) or {}
            ram_sha = snap.meta["content_sha256"]
            db_sha = db_meta.get("content_sha256", "")
            synced = ram_sha == db_sha and snap.meta["revision_number"] == db_meta.get("revision_number")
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
                new_snap = self._commit_dataset(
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
            return self._repo.list_revisions(conn, limit=limit)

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
                "toll_coverage", "unsupported_cost_rule", "unsupported_rule_note",
                "active", "geometry", "tolls",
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
            items = [
                {**t, "edge_id": e["id"], "edge_name": e["name"], "from": e["from"], "to": e["to"]}
                for e in snap.dataset["edges"]
                for t in e.get("tolls", [])
            ]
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

    # --- Routing & Comparison (C++20 Engine) ---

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

        results_payload = [self._serialize_route_outcome(snap, r) for r in native_results]
        unique_paths = {tuple(item["edge_ids"]) for item in results_payload if item["edge_ids"]}
        by_crit = {item["criterion"]: item for item in results_payload}

        if log_query:
            best_d = by_crit.get("distance")
            best_t = by_crit.get("time")
            best_c = by_crit.get("total_cost")
            overall_status = best_d["status"] if best_d else results_payload[0]["status"]
            with closing(self._connect()) as conn:
                self._repo.record_query(
                    conn,
                    revision_number=snap.meta["revision_number"],
                    origin_id=origin,
                    destination_id=destination,
                    vehicle_category=vehicle_category,
                    efficiency_m_per_l=efficiency_m_per_l,
                    price_cent_per_l=price_cent_per_l,
                    best_distance_m=best_d["distance_m"] if best_d and best_d["status"] in ("ok", "partial") else None,
                    best_duration_s=best_t["duration_s"] if best_t and best_t["status"] in ("ok", "partial") else None,
                    best_total_cost_cent=(
                        best_c["total_cost_cent"] if best_c and best_c["status"] in ("ok", "partial") else None
                    ),
                    status=overall_status,
                    queried_at=_now_iso(),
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

    @staticmethod
    def _serialize_route_outcome(snap: _Snapshot, r: Any) -> dict[str, Any]:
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

        return {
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

    # --- Export & Preview/Commit Import ---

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

        digest = (
            canonical_hash(payload)
            if valid
            else hashlib.sha256(json.dumps(payload, default=str, sort_keys=True).encode("utf-8")).hexdigest()
        )
        cand_id = f"cand-{uuid.uuid4().hex[:12]}"
        report = {
            "valid": valid,
            "errors": errors,
            "nodes_count": len(payload.get("nodes", [])) if isinstance(payload, dict) else 0,
            "edges_count": len(payload.get("edges", [])) if isinstance(payload, dict) else 0,
            "tolls_count": (
                sum(len(e.get("tolls", [])) for e in payload.get("edges", [])) if isinstance(payload, dict) else 0
            ),
            "current_nodes_count": len(snap.dataset["nodes"]),
            "current_edges_count": len(snap.dataset["edges"]),
        }

        with closing(self._connect()) as conn:
            self._repo.save_import_candidate(
                conn,
                candidate_id=cand_id,
                base_revision=base_rev,
                digest=digest,
                payload=payload,
                report=report,
                valid=valid,
                created_at=_now_iso(),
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
                    prev = self._repo.find_committed_import(conn, idempotency_key)
                    if prev is not None:
                        return {**self.health(), "idempotent_replay": True}

                row = self._repo.find_import_candidate(conn, candidate_id)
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
                new_snap = self._commit_dataset(
                    conn,
                    payload,
                    session_mode="custom",
                    operation="import_commit",
                    actor=actor,
                    summary=f"Publicación de importación {candidate_id}",
                    revision_number=next_rev,
                )
                if idempotency_key:
                    self._repo.mark_import_committed(conn, candidate_id, idempotency_key)
            self._snapshot = new_snap
            return {**self.health(), "idempotent_replay": False}

    # --- Descriptive Statistics ---

    _histogram = staticmethod(build_histogram)

    def statistics(self, category: str = "I") -> dict[str, Any]:
        with self._lock:
            snap = self._snapshot
            assert snap is not None
        cpp_sum = snap.cpp_graph.summary(category)
        with closing(self._connect()) as conn:
            q_total, q_recent = self._repo.read_query_summary(conn, limit=10)
        return compute_dashboard_statistics(
            meta=snap.meta,
            dataset=snap.dataset,
            nodes_by_id=snap.nodes_by_id,
            cpp_summary=cpp_sum,
            category=category,
            total_queries=q_total,
            recent_queries=q_recent,
            generated_at=_now_iso(),
        )
