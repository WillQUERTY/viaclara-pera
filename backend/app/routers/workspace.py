"""Workspace lifecycle, health, revisions, session init, and atomic JSON import/export."""
from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, Query

from backend.app.deps import get_workspace
from backend.app.schemas import (
    ImportCommitRequest,
    ImportPreviewRequest,
    SessionInitRequest,
)
from storage.workspace import WorkspaceService

router = APIRouter(prefix="/api/v1", tags=["workspace"])


@router.get("/health")
async def health(workspace: WorkspaceService = Depends(get_workspace)) -> dict[str, Any]:
    return workspace.health()


@router.get("/datasets/current")
async def dataset_current(workspace: WorkspaceService = Depends(get_workspace)) -> dict[str, Any]:
    return workspace.current_dataset_info()


@router.get("/datasets/export")
async def dataset_export(workspace: WorkspaceService = Depends(get_workspace)) -> dict[str, Any]:
    return workspace.export_canonical()


@router.get("/revisions")
async def revisions(
    limit: int = Query(default=30, ge=1, le=200),
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    return {"items": workspace.list_revisions(limit=limit)}


@router.post("/sessions/initialize")
async def initialize_session(
    body: SessionInitRequest,
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    return workspace.initialize_session(
        mode=body.mode,
        payload=body.payload,
        expected_revision=body.expected_revision,
        confirm_reset=body.confirm_reset,
        actor=body.actor,
    )


@router.post("/imports/preview")
async def preview_import(
    body: ImportPreviewRequest,
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    return workspace.preview_import(body.payload)


@router.post("/imports/{candidate_id}/commit")
async def commit_import(
    candidate_id: str,
    body: ImportCommitRequest,
    workspace: WorkspaceService = Depends(get_workspace),
) -> dict[str, Any]:
    return workspace.commit_import(
        candidate_id,
        expected_revision=body.expected_revision,
        idempotency_key=body.idempotency_key,
        actor=body.actor,
    )
