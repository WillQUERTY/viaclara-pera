"""Forensic OSM Cordialidad pilot endpoints (9,358 nodes, 16,533 edges, 458 turn restrictions)."""
from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, Query
from fastapi.responses import JSONResponse

from backend.app.deps import get_pilot, run_native

router = APIRouter(tags=["pilot"])


@router.get("/api/v1/pilot/cordialidad/{direction}")
async def pilot_cordialidad(
    direction: str,
    m_per_l: int | None = Query(default=None, ge=100, le=1_000_000),
    cent_per_l: int | None = Query(default=None, ge=1, le=10_000_000),
    pilot: Any = Depends(get_pilot),
) -> Any:
    if direction not in ("ida", "vuelta"):
        return JSONResponse(status_code=400, content={"error": "Sentido inválido (use ida o vuelta)"})
    if (m_per_l is None) != (cent_per_l is None):
        return JSONResponse(status_code=400, content={"error": "Envíe m_per_l y cent_per_l juntos"})
    return await run_native(lambda: pilot.route(direction, m_per_l, cent_per_l))


@router.get("/pilot/trip")
async def legacy_pilot_trip(
    origin: str,
    destination: str,
    m_per_l: int | None = Query(default=None, ge=100, le=1_000_000),
    cent_per_l: int | None = Query(default=None, ge=1, le=10_000_000),
    pilot: Any = Depends(get_pilot),
) -> Any:
    mapping = {("cartagena", "barranquilla"): "ida", ("barranquilla", "cartagena"): "vuelta"}
    direction = mapping.get((origin, destination))
    if direction is None:
        return JSONResponse(status_code=400, content={"error": "Seleccione dos ciudades distintas del corredor"})
    if (m_per_l is None) != (cent_per_l is None):
        return JSONResponse(status_code=400, content={"error": "Se requieren rendimiento y precio"})
    return await run_native(lambda: pilot.route(direction, m_per_l, cent_per_l))


@router.get("/pilot/{direction}")
async def legacy_pilot_dir(
    direction: str,
    pilot: Any = Depends(get_pilot),
) -> Any:
    if direction not in ("ida", "vuelta"):
        return JSONResponse(status_code=404, content={"error": "Ruta desconocida"})
    return await run_native(lambda: pilot.route(direction))
