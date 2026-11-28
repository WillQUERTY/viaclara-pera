"""PERA FastAPI application factory composing domain routers, middleware, and error handlers.

Run with:
    python -m uvicorn backend.app.main:app --host 127.0.0.1 --port 8765
"""
from __future__ import annotations

from pathlib import Path

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from backend.app.routers import network, pilot, routing, workspace as workspace_router
from storage.consolidate import ROOT
from storage.workspace import (
    DEFAULT_NATIONAL_DATASET,
    MUNICIPAL_NATIONAL_DATASET,
    WorkspaceError,
    WorkspaceService,
)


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
        version="2.1.0",
        description="Backend modular Python/FastAPI conectado al motor de grafos C++20 (pybind11) y SQLite.",
    )
    app.add_middleware(
        CORSMiddleware,
        allow_origins=["*"],
        allow_methods=["*"],
        allow_headers=["*"],
    )

    app.state.workspace = WorkspaceService(
        db_path=db_path,
        default_dataset_path=default_dataset_path,
        auto_load_default=auto_load_default,
    )
    app.state.pilot_engine = None

    @app.exception_handler(WorkspaceError)
    async def workspace_error_handler(_request: Request, exc: WorkspaceError):
        return JSONResponse(
            status_code=exc.status_code,
            content={"error": str(exc), "code": exc.__class__.__name__},
        )

    app.include_router(workspace_router.router)
    app.include_router(network.router)
    app.include_router(routing.router)
    app.include_router(pilot.router)

    return app


app = create_app()
