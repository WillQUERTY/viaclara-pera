"""PERA FastAPI backend serving the C++ multi-criteria engine, SQLite workspace, and descriptive statistics.

Run with:
    python -m uvicorn backend.app.main:app --host 127.0.0.1 --port 8765
"""
from __future__ import annotations

import asyncio
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Any

from fastapi import FastAPI, Query, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from backend.app.schemas import (
    EdgeCreate,
    EdgePatch,
    ImportCommitRequest,
    ImportPreviewRequest,
    NodeCreate,
    NodePatch,
    RouteCompareRequest,
    SessionInitRequest,
    TollPayload,
)
from storage.consolidate import ROOT
from storage.workspace import (
    DEFAULT_NATIONAL_DATASET,
    MUNICIPAL_NATIONAL_DATASET,
    WorkspaceError,
    WorkspaceService,
)

# Bounded executor so native C++ computations never block FastAPI's event loop (docs/02).
_NATIVE_EXECUTOR = ThreadPoolExecutor(max_workers=2, thread_name_prefix="pera-cpp")


def create_app(
    *,
    db_path: Path | str = ROOT / "data/pera.sqlite3",
    default_dataset_path: Path | str | None = None,
    auto_load_default: bool = True,
) -> FastAPI:
    if default_dataset_path is None:
        default_dataset_path = (
            MUNICIPAL_NATIONAL_DATASET
            if MUNICIPAL_NATIONAL_DATASET.exists()
            else DEFAULT_NATIONAL_DATASET
        )
    app = FastAPI(
        title="PERA API · Programa Estadístico de Rutas de Automóviles",
        version="2.0.0",
        description="Backend Python/FastAPI conectado al motor de grafos C++20 (pybind11) y SQLite.",
    )
    app.add_middleware(
        CORSMiddleware,
        allow_origins=["*"],
        allow_methods=["*"],
        allow_headers=["*"],
    )

    workspace = WorkspaceService(
        db_path=db_path,
        default_dataset_path=default_dataset_path,
        auto_load_default=auto_load_default,
    )
    app.state.workspace = workspace
    app.state.pilot_engine = None

    def get_pilot():
        if app.state.pilot_engine is None:
            from backend.pilot_api import Pilot
            app.state.pilot_engine = Pilot()
        return app.state.pilot_engine

    @app.exception_handler(WorkspaceError)
    async def workspace_error_handler(_request: Request, exc: WorkspaceError):
        return JSONResponse(
            status_code=exc.status_code,
            content={"error": str(exc), "code": exc.__class__.__name__},
        )

    # --- Health & Dataset Lifecycle ---

    @app.get("/api/v1/health")
    async def health() -> dict[str, Any]:
        return workspace.health()

    @app.get("/api/v1/datasets/current")
    async def dataset_current() -> dict[str, Any]:
        return workspace.current_dataset_info()

    @app.get("/api/v1/datasets/export")
    async def dataset_export() -> dict[str, Any]:
        return workspace.export_canonical()

    @app.get("/api/v1/revisions")
    async def revisions(limit: int = Query(default=30, ge=1, le=200)) -> dict[str, Any]:
        return {"items": workspace.list_revisions(limit=limit)}

    @app.post("/api/v1/sessions/initialize")
    async def initialize_session(body: SessionInitRequest) -> dict[str, Any]:
        return workspace.initialize_session(
            mode=body.mode,
            payload=body.payload,
            expected_revision=body.expected_revision,
            confirm_reset=body.confirm_reset,
            actor=body.actor,
        )

    # --- Cities & Nodes CRUD ---

    @app.get("/api/v1/cities")
    async def list_cities(
        only_capitals: bool = Query(default=True),
        only_active: bool = Query(default=False),
    ) -> dict[str, Any]:
        return workspace.list_nodes(only_capitals=only_capitals, only_active=only_active)

    @app.get("/api/v1/nodes")
    async def list_nodes(
        only_capitals: bool = Query(default=False),
        only_active: bool = Query(default=False),
    ) -> dict[str, Any]:
        return workspace.list_nodes(only_capitals=only_capitals, only_active=only_active)

    @app.post("/api/v1/nodes", status_code=201)
    async def create_node(body: NodeCreate) -> dict[str, Any]:
        data = body.model_dump(exclude={"expected_revision"})
        return workspace.create_node(data, expected_revision=body.expected_revision)

    @app.patch("/api/v1/nodes/{node_id}")
    async def update_node(node_id: str, body: NodePatch) -> dict[str, Any]:
        patch = body.model_dump(exclude={"expected_revision"}, exclude_unset=True)
        return workspace.update_node(node_id, patch, expected_revision=body.expected_revision)

    @app.delete("/api/v1/nodes/{node_id}")
    async def delete_node(
        node_id: str, expected_revision: int | None = Query(default=None)
    ) -> dict[str, Any]:
        return workspace.delete_node(node_id, expected_revision=expected_revision)

    # --- Edges / Routes CRUD ---

    @app.get("/api/v1/edges")
    async def list_edges(include_geometry: bool = Query(default=False)) -> dict[str, Any]:
        return workspace.list_edges(include_geometry=include_geometry)

    @app.post("/api/v1/edges", status_code=201)
    async def create_edge(body: EdgeCreate) -> dict[str, Any]:
        data = body.model_dump(by_alias=True, exclude={"expected_revision"})
        for t in data.get("tolls", []):
            t.pop("expected_revision", None)
        return workspace.create_edge(data, expected_revision=body.expected_revision)

    @app.patch("/api/v1/edges/{edge_id}")
    async def update_edge(edge_id: str, body: EdgePatch) -> dict[str, Any]:
        patch = body.model_dump(exclude={"expected_revision"}, exclude_unset=True)
        return workspace.update_edge(edge_id, patch, expected_revision=body.expected_revision)

    @app.delete("/api/v1/edges/{edge_id}")
    async def delete_edge(
        edge_id: str, expected_revision: int | None = Query(default=None)
    ) -> dict[str, Any]:
        return workspace.delete_edge(edge_id, expected_revision=expected_revision)

    # --- Tolls CRUD ---

    @app.get("/api/v1/tolls")
    async def list_tolls() -> dict[str, Any]:
        return workspace.list_tolls()

    @app.post("/api/v1/edges/{edge_id}/tolls", status_code=201)
    async def upsert_toll(edge_id: str, body: TollPayload) -> dict[str, Any]:
        data = body.model_dump(exclude={"expected_revision"})
        return workspace.upsert_toll(edge_id, data, expected_revision=body.expected_revision)

    @app.delete("/api/v1/tolls/{passage_id}")
    async def delete_toll(
        passage_id: str, expected_revision: int | None = Query(default=None)
    ) -> dict[str, Any]:
        return workspace.delete_toll(passage_id, expected_revision=expected_revision)

    # --- Multi-Criteria Route Comparison (Native C++ via bounded executor) ---

    @app.post("/api/v1/routes/compare")
    async def compare_routes(body: RouteCompareRequest) -> dict[str, Any]:
        loop = asyncio.get_running_loop()
        return await loop.run_in_executor(
            _NATIVE_EXECUTOR,
            lambda: workspace.compare_routes(
                origin=body.origin,
                destination=body.destination,
                efficiency_m_per_l=body.efficiency_m_per_l,
                price_cent_per_l=body.price_cent_per_l,
                vehicle_category=body.vehicle_category,
                criteria=body.criteria,
                include_trace=body.include_trace,
                max_trace_events=body.max_trace_events,
            ),
        )

    # --- Descriptive Statistics for Flutter Dashboard ---

    @app.get("/api/v1/statistics")
    async def statistics(
        category: str = Query(default="I", pattern="^(I|II|III|IV|V)$"),
    ) -> dict[str, Any]:
        return workspace.statistics(category=category)

    # --- Imports Preview & Atomic Commit ---

    @app.post("/api/v1/imports/preview")
    async def preview_import(body: ImportPreviewRequest) -> dict[str, Any]:
        return workspace.preview_import(body.payload)

    @app.post("/api/v1/imports/{candidate_id}/commit")
    async def commit_import(candidate_id: str, body: ImportCommitRequest) -> dict[str, Any]:
        return workspace.commit_import(
            candidate_id,
            expected_revision=body.expected_revision,
            idempotency_key=body.idempotency_key,
            actor=body.actor,
        )

    # --- Forensic OSM Pilot (9,358 nodes · La Cordialidad) ---

    @app.get("/api/v1/pilot/cordialidad/{direction}")
    async def pilot_cordialidad(
        direction: str,
        m_per_l: int | None = Query(default=None, ge=100, le=1_000_000),
        cent_per_l: int | None = Query(default=None, ge=1, le=10_000_000),
    ) -> dict[str, Any]:
        if direction not in ("ida", "vuelta"):
            return JSONResponse(status_code=400, content={"error": "Sentido inválido (use ida o vuelta)"})
        if (m_per_l is None) != (cent_per_l is None):
            return JSONResponse(status_code=400, content={"error": "Envíe m_per_l y cent_per_l juntos"})
        loop = asyncio.get_running_loop()
        return await loop.run_in_executor(
            _NATIVE_EXECUTOR,
            lambda: get_pilot().route(direction, m_per_l, cent_per_l),
        )

    # Retro-compatible routes for previous pilot URLs
    @app.get("/pilot/trip")
    async def legacy_pilot_trip(
        origin: str,
        destination: str,
        m_per_l: int | None = Query(default=None, ge=100, le=1_000_000),
        cent_per_l: int | None = Query(default=None, ge=1, le=10_000_000),
    ):
        mapping = {("cartagena", "barranquilla"): "ida", ("barranquilla", "cartagena"): "vuelta"}
        direction = mapping.get((origin, destination))
        if direction is None:
            return JSONResponse(status_code=400, content={"error": "Seleccione dos ciudades distintas del corredor"})
        if (m_per_l is None) != (cent_per_l is None):
            return JSONResponse(status_code=400, content={"error": "Se requieren rendimiento y precio"})
        loop = asyncio.get_running_loop()
        return await loop.run_in_executor(
            _NATIVE_EXECUTOR,
            lambda: get_pilot().route(direction, m_per_l, cent_per_l),
        )

    @app.get("/pilot/{direction}")
    async def legacy_pilot_dir(direction: str):
        if direction not in ("ida", "vuelta"):
            return JSONResponse(status_code=404, content={"error": "Ruta desconocida"})
        loop = asyncio.get_running_loop()
        return await loop.run_in_executor(_NATIVE_EXECUTOR, lambda: get_pilot().route(direction))

    return app


app = create_app()
