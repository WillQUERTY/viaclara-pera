"""PERA FastAPI application factory composing domain routers, middleware, and error handlers.

Run with:
    python -m uvicorn backend.app.main:app --host 127.0.0.1 --port 8765
"""
from __future__ import annotations

import os
from pathlib import Path

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from backend.app.routers import network, pilot, routing, workspace as workspace_router
from storage.paths import ROOT
from storage.workspace import (
    DEFAULT_NATIONAL_DATASET,
    MUNICIPAL_NATIONAL_DATASET,
    WorkspaceError,
    WorkspaceService,
)


def _default_db_path() -> Path:
    env_path = os.environ.get("PERA_DB_PATH")
    return Path(env_path) if env_path else ROOT / "data/pera.sqlite3"


def create_app(
    *,
    db_path: Path | str | None = None,
    default_dataset_path: Path | str | None = None,
    auto_load_default: bool = True,
) -> FastAPI:
    resolved_db = _default_db_path() if db_path is None else Path(db_path)
    if default_dataset_path is None:
        default_dataset_path = (
            MUNICIPAL_NATIONAL_DATASET
            if MUNICIPAL_NATIONAL_DATASET.exists()
            else DEFAULT_NATIONAL_DATASET
        )

    app = FastAPI(
        title="VíaClara · PERA API (Rutas y Peajes de Colombia)",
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
        db_path=resolved_db,
        default_dataset_path=default_dataset_path,
        auto_load_default=auto_load_default,
    )
    app.state.pilot_engine = None

    @app.get("/", tags=["health"])
    def root_banner():
        return {
            "app": "VíaClara API",
            "engine": "PERA C++20",
            "health": "/api/v1/health",
            "docs": "/docs",
        }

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
