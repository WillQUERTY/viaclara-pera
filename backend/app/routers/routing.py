"""Multi-criteria C++20 route comparison and descriptive Python analytics endpoints."""
from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, Query

from backend.app.deps import get_workspace, run_native
from backend.app.schemas import RouteCompareRequest
from storage.workspace import WorkspaceService

router = APIRouter(prefix="/api/v1", tags=["routing"])


@router.post("/routes/compare")
async def compare_routes(
    body: RouteCompareRequest,
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    return await run_native(
        lambda: workspace.compare_routes(
            origin=body.origin,
            destination=body.destination,
            efficiency_m_per_l=body.efficiency_m_per_l,
            price_cent_per_l=body.price_cent_per_l,
            vehicle_category=body.vehicle_category,
            criteria=body.criteria,
            include_trace=body.include_trace,
            max_trace_events=body.max_trace_events,
        )
    )


@router.get("/statistics")
async def statistics(
    category: str = Query(default="I", pattern="^(I|II|III|IV|V)$"),
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    return workspace.statistics(category=category)
