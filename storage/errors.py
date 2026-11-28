"""Domain exception hierarchy for PERA operational workspace."""
from __future__ import annotations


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
