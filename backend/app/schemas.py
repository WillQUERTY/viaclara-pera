"""Strict Pydantic v2 request schemas for PERA /api/v1."""
from __future__ import annotations

from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field


class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class SessionInitRequest(StrictModel):
    mode: Literal["empty", "national_default", "national_municipal", "custom"]
    payload: dict[str, Any] | None = None
    expected_revision: int | None = None
    confirm_reset: bool = False
    actor: str = "mobile_user"


class NodeCreate(StrictModel):
    id: str = Field(min_length=1, max_length=80)
    name: str = Field(min_length=1, max_length=140)
    department: str = Field(default="", max_length=120)
    divipola_code: str = Field(default="", max_length=16)
    kind: Literal["city", "junction", "toll_control", "other"] = "city"
    lon: float = Field(ge=-180.0, le=180.0)
    lat: float = Field(ge=-90.0, le=90.0)
    is_capital: bool = False
    active: bool = True
    expected_revision: int | None = None


class NodePatch(StrictModel):
    name: str | None = Field(default=None, min_length=1, max_length=140)
    department: str | None = Field(default=None, max_length=120)
    divipola_code: str | None = Field(default=None, max_length=16)
    kind: Literal["city", "junction", "toll_control", "other"] | None = None
    lon: float | None = Field(default=None, ge=-180.0, le=180.0)
    lat: float | None = Field(default=None, ge=-90.0, le=90.0)
    is_capital: bool | None = None
    active: bool | None = None
    expected_revision: int | None = None


class TollPayload(StrictModel):
    passage_id: str = Field(min_length=1, max_length=120)
    station_id: str = Field(min_length=1, max_length=80)
    name: str = Field(min_length=1, max_length=140)
    department: str = Field(default="", max_length=120)
    source: str = Field(default="edicion_manual", max_length=240)
    lon: float | None = Field(default=None, ge=-180.0, le=180.0)
    lat: float | None = Field(default=None, ge=-90.0, le=90.0)
    active: bool = True
    tariffs_cop_cent: dict[str, int] = Field(default_factory=dict)
    expected_revision: int | None = None


class EdgeCreate(StrictModel):
    id: str = Field(min_length=1, max_length=120)
    from_node: str = Field(alias="from", min_length=1, max_length=80)
    to_node: str = Field(alias="to", min_length=1, max_length=80)
    name: str = Field(min_length=1, max_length=180)
    corridor_code: str = Field(default="", max_length=32)
    source: str = Field(default="edicion_manual", max_length=240)
    distance_m: int = Field(gt=0, le=5_000_000)
    duration_s: int | None = Field(default=None, gt=0, le=50_000_000)
    toll_coverage: Literal["unknown", "partial", "verified"] = "verified"
    unsupported_cost_rule: bool = False
    unsupported_rule_note: str = ""
    active: bool = True
    geometry: list[list[float]] | None = None
    tolls: list[TollPayload] = Field(default_factory=list)
    expected_revision: int | None = None

    model_config = ConfigDict(extra="forbid", populate_by_name=True)


class EdgePatch(StrictModel):
    name: str | None = Field(default=None, min_length=1, max_length=180)
    corridor_code: str | None = Field(default=None, max_length=32)
    source: str | None = Field(default=None, max_length=240)
    distance_m: int | None = Field(default=None, gt=0, le=5_000_000)
    duration_s: int | None = Field(default=None, gt=0, le=50_000_000)
    toll_coverage: Literal["unknown", "partial", "verified"] | None = None
    unsupported_cost_rule: bool | None = None
    unsupported_rule_note: str | None = None
    active: bool | None = None
    geometry: list[list[float]] | None = None
    expected_revision: int | None = None


class RouteCompareRequest(StrictModel):
    origin: str = Field(min_length=1, max_length=80)
    destination: str = Field(min_length=1, max_length=80)
    efficiency_m_per_l: int = Field(default=12500, ge=100, le=1_000_000)
    price_cent_per_l: int = Field(default=400000, ge=1, le=10_000_000)
    vehicle_category: Literal["I", "II", "III", "IV", "V"] = "I"
    criteria: list[Literal["distance", "time", "fuel", "tolls", "total_cost"]] | None = None
    include_trace: bool = False
    max_trace_events: int = Field(default=2000, ge=1, le=5000)


class ImportPreviewRequest(StrictModel):
    payload: dict[str, Any]


class ImportCommitRequest(StrictModel):
    expected_revision: int | None = None
    idempotency_key: str | None = Field(default=None, max_length=120)
    actor: str = "mobile_user"
