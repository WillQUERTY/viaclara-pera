"""CRUD endpoints for cities/nodes, directed road edges, and toll passages."""
from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, Query

from backend.app.deps import get_workspace
from backend.app.schemas import (
    EdgeCreate,
    EdgePatch,
    NodeCreate,
    NodePatch,
    TollPayload,
)
from storage.workspace import WorkspaceService

router = APIRouter(prefix="/api/v1", tags=["network"])


@router.get("/cities")
async def list_cities(
    only_capitals: bool = Query(default=True),
    only_active: bool = Query(default=False),
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    return workspace.list_nodes(only_capitals=only_capitals, only_active=only_active)


@router.get("/nodes")
async def list_nodes(
    only_capitals: bool = Query(default=False),
    only_active: bool = Query(default=False),
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    return workspace.list_nodes(only_capitals=only_capitals, only_active=only_active)


@router.post("/nodes", status_code=201)
async def create_node(
    body: NodeCreate,
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    data = body.model_dump(exclude={"expected_revision"})
    return workspace.create_node(data, expected_revision=body.expected_revision)


@router.patch("/nodes/{node_id}")
async def update_node(
    node_id: str,
    body: NodePatch,
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    patch = body.model_dump(exclude={"expected_revision"}, exclude_unset=True)
    return workspace.update_node(node_id, patch, expected_revision=body.expected_revision)


@router.delete("/nodes/{node_id}")
async def delete_node(
    node_id: str,
    expected_revision: int | None = Query(default=None),
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    return workspace.delete_node(node_id, expected_revision=expected_revision)


@router.get("/edges")
async def list_edges(
    include_geometry: bool = Query(default=False),
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    return workspace.list_edges(include_geometry=include_geometry)


@router.post("/edges", status_code=201)
async def create_edge(
    body: EdgeCreate,
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    data = body.model_dump(by_alias=True, exclude={"expected_revision"})
    for t in data.get("tolls", []):
        t.pop("expected_revision", None)
    return workspace.create_edge(data, expected_revision=body.expected_revision)


@router.patch("/edges/{edge_id}")
async def update_edge(
    edge_id: str,
    body: EdgePatch,
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    patch = body.model_dump(exclude={"expected_revision"}, exclude_unset=True)
    return workspace.update_edge(edge_id, patch, expected_revision=body.expected_revision)


@router.delete("/edges/{edge_id}")
async def delete_edge(
    edge_id: str,
    expected_revision: int | None = Query(default=None),
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    return workspace.delete_edge(edge_id, expected_revision=expected_revision)


@router.get("/tolls")
async def list_tolls(workspace: WorkspaceService = Depends(get_workspace)) -> dict[str, Any]:
    return workspace.list_tolls()


@router.post("/edges/{edge_id}/tolls", status_code=201)
async def upsert_toll(
    edge_id: str,
    body: TollPayload,
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    data = body.model_dump(exclude={"expected_revision"})
    return workspace.upsert_toll(edge_id, data, expected_revision=body.expected_revision)


@router.delete("/tolls/{passage_id}")
async def delete_toll(
    passage_id: str,
    expected_revision: int | None = Query(default=None),
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    return workspace.delete_toll(passage_id, expected_revision=expected_revision)
