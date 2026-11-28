"""Shared FastAPI dependencies and bounded native execution pool."""
from __future__ import annotations

import asyncio
from concurrent.futures import ThreadPoolExecutor
from typing import Any, Callable, TypeVar

from fastapi import Request

from storage.workspace import WorkspaceService

T = TypeVar("T")

# Bounded executor so native C++ computations never block FastAPI's event loop.
NATIVE_EXECUTOR = ThreadPoolExecutor(max_workers=2, thread_name_prefix="pera-cpp")


async def run_native(fn: Callable[[], T]) -> T:
    loop = asyncio.get_running_loop()
    return await loop.run_in_executor(NATIVE_EXECUTOR, fn)


def get_workspace(request: Request) -> WorkspaceService:
    return request.app.state.workspace


def get_pilot(request: Request) -> Any:
    if request.app.state.pilot_engine is None:
        from backend.pilot_api import Pilot

        request.app.state.pilot_engine = Pilot()
    return request.app.state.pilot_engine
