"""Render high-resolution (220 DPI) UML & Architecture diagrams for VíaClara / PERA.

Generates 5 diagrams in docs/uml/:
  1. uml_casos_de_uso.png
  2. uml_secuencia_ruta.png
  3. uml_secuencia_mutacion.png
  4. uml_estados.png
  5. arq_clases_y_despliegue.png

Run with: python -m scripts.render_uml_viaclara
"""
from __future__ import annotations

from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Circle, Ellipse, FancyBboxPatch, Rectangle

ROOT = Path(__file__).resolve().parents[1]
UML_DIR = ROOT / "docs/uml"

# VíaClara · Esmeralda & Ámbar Colombia palette
BG = "#F8F9F5"
INK = "#10322F"
INK_SOFT = "#3B5955"
TEAL = "#08736C"
TEAL_SOFT = "#DFF1EE"
AMBER = "#B45318"
AMBER_SOFT = "#F9E9D5"
DANGER = "#B42318"
DANGER_SOFT = "#FEE4E2"
CARD = "#FFFFFF"
BORDER = "#CBD8D3"
MUTED = "#657B76"

DPI = 220


def _box(
    ax,
    x: float,
    y: float,
    w: float,
    h: float,
    text: str,
    *,
    fc: str = CARD,
    ec: str = INK,
    tc: str = INK,
    fs: float = 9.0,
    bold: bool = False,
    lw: float = 1.5,
    ls: str = "-",
    va: str = "center",
    ha: str = "center",
    pad: float = 0.02,
    rounding: float = 0.08,
):
    patch = FancyBboxPatch(
        (x, y),
        w,
        h,
        boxstyle=f"round,pad={pad},rounding_size={rounding}",
        facecolor=fc,
        edgecolor=ec,
        linewidth=lw,
        linestyle=ls,
        zorder=3,
    )
    ax.add_patch(patch)
    tx = x + w / 2 if ha == "center" else x + 0.14
    ty = y + h / 2 if va == "center" else y + h - 0.16
    ax.text(
        tx,
        ty,
        text,
        ha=ha,
        va=va,
        fontsize=fs,
        color=tc,
        fontweight="bold" if bold else "normal",
        linespacing=1.28,
        zorder=4,
    )
    return patch


def _actor(ax, x: float, y: float, label: str, color: str = INK):
    ax.add_patch(Circle((x, y + 0.56), 0.19, fill=False, ec=color, lw=1.9, zorder=4))
    ax.plot([x, x], [y + 0.37, y - 0.10], color=color, lw=1.9, zorder=4)
    ax.plot([x - 0.30, x + 0.30], [y + 0.20, y + 0.20], color=color, lw=1.9, zorder=4)
    ax.plot([x, x - 0.24], [y - 0.10, y - 0.50], color=color, lw=1.9, zorder=4)
    ax.plot([x, x + 0.24], [y - 0.10, y - 0.50], color=color, lw=1.9, zorder=4)
    ax.text(
        x,
        y - 0.68,
        label,
        ha="center",
        va="top",
        fontsize=9.2,
        fontweight="bold",
        color=color,
        linespacing=1.2,
        zorder=4,
    )


def _header(ax, w: float, top_y: float, title: str, subtitle: str):
    ax.text(
        w / 2,
        top_y,
        title,
        ha="center",
        va="top",
        fontsize=14.5,
        fontweight="bold",
        color=INK,
    )
    ax.text(
        w / 2,
        top_y - 0.36,
        subtitle,
        ha="center",
        va="top",
        fontsize=9.4,
        color=MUTED,
    )


def render_use_cases() -> Path:
    fig, ax = plt.subplots(figsize=(12.8, 8.2), dpi=DPI)
    ax.set_xlim(0, 12.8)
    ax.set_ylim(0, 8.2)
    ax.axis("off")
    fig.patch.set_facecolor(BG)

    _header(
        ax,
        12.8,
        8.0,
        "Diagrama de Casos de Uso (UML) — Sistema VíaClara / PERA",
        "App Android Flutter (Feature-First) · Backend FastAPI Docker (155.133.22.12:8765) · Motor C++20 (pybind11) · SQLite",
    )

    # System boundary
    boundary = FancyBboxPatch(
        (2.45, 0.35),
        7.35,
        6.72,
        boxstyle="round,pad=0.06,rounding_size=0.14",
        facecolor=CARD,
        edgecolor=TEAL,
        linewidth=1.8,
        linestyle="--",
        zorder=1,
    )
    ax.add_patch(boundary)
    ax.text(
        6.12,
        6.88,
        "Sistema VíaClara · PERA (331 destinos · 870 tramos · 135 peajes)",
        ha="center",
        va="center",
        fontsize=10.0,
        fontweight="bold",
        color=TEAL,
        zorder=2,
    )

    # Actors
    _actor(ax, 1.05, 5.05, "Conductor /\nViajero", INK)
    _actor(ax, 1.05, 1.85, "Administrador /\nDocente", AMBER)
    _actor(ax, 11.55, 5.20, "Motor C++20\n(pybind11 · RAM)", TEAL)
    _actor(ax, 11.55, 1.85, "Cartografía\nEsri / Offline", INK_SOFT)

    # Use case ellipses (generous vertical spacing)
    ucs = {
        "UC1": (5.25, 6.10, 4.95, 0.62, "UC1 · Planear viaje y comparar 5 criterios"),
        "UC2": (7.80, 5.15, 3.35, 0.56, "UC2 · Configurar vehículo\n(Cat. I–V, km/L, COP/L)"),
        "UC3": (5.25, 4.25, 4.95, 0.62, "UC3 · Explorar mapa vial (Esri / Offline) y peajes"),
        "UC4": (5.25, 3.35, 4.95, 0.62, "UC4 · Simular cierres y desvíos viales en vivo"),
        "UC5": (5.25, 2.45, 4.95, 0.62, "UC5 · Consultar Dashboard de Peajes y Cobertura"),
        "UC6": (5.25, 1.55, 4.95, 0.62, "UC6 · Gestionar CRUD e Importar/Exportar JSON"),
        "UC7": (5.85, 0.72, 6.20, 0.58, "UC7 · Modo Técnico PERA (Traza Dijkstra, Piloto OSM, Sesión Vacía)"),
    }

    for key, (cx, cy, w, h, label) in ucs.items():
        fc = AMBER_SOFT if key == "UC7" else (TEAL_SOFT if key in ("UC1", "UC4") else "#EFF5F2")
        ec = AMBER if key == "UC7" else INK
        ax.add_patch(Ellipse((cx, cy), w, h, facecolor=fc, edgecolor=ec, lw=1.35, zorder=3))
        ax.text(cx, cy, label, ha="center", va="center", fontsize=8.4, color=INK, fontweight="bold" if key in ("UC1", "UC7") else "normal", zorder=4)

    # <<include>> from UC1 to UC2
    ax.annotate(
        "",
        xy=(7.15, 5.44),
        xytext=(6.45, 5.82),
        arrowprops=dict(arrowstyle="->", color=TEAL, lw=1.3, ls="--"),
        zorder=5,
    )
    ax.text(7.28, 5.76, "«include»", ha="left", va="center", fontsize=8.0, color=TEAL, fontstyle="italic", zorder=5)

    # Left actor: Conductor -> UC1, UC3, UC4, UC5
    for k in ("UC1", "UC3", "UC4", "UC5"):
        cx, cy, w, _, _ = ucs[k]
        ax.plot([1.42, cx - w / 2], [5.10, cy], color=INK_SOFT, lw=1.15, zorder=2)

    # Left actor: Admin / Docente -> UC4, UC5, UC6, UC7
    for k in ("UC4", "UC5", "UC6", "UC7"):
        cx, cy, w, _, _ = ucs[k]
        ax.plot([1.42, cx - w / 2], [1.90, cy], color=AMBER, lw=1.15, zorder=2)

    # Right actor: Motor C++20 -> UC1, UC4, UC6, UC7 (connects cleanly to left shoulder, clear of text)
    for k in ("UC1", "UC4", "UC6", "UC7"):
        cx, cy, w, _, _ = ucs[k]
        ax.plot([cx + w / 2, 11.12], [cy, 5.25], color=TEAL, lw=1.15, ls=":", zorder=2)

    # Right actor: Cartografía Esri / Offline -> UC3
    cx3, cy3, w3, _, _ = ucs["UC3"]
    ax.plot([cx3 + w3 / 2, 11.12], [cy3, 1.95], color=INK_SOFT, lw=1.15, ls=":", zorder=2)

    out = UML_DIR / "uml_casos_de_uso.png"
    fig.savefig(out, bbox_inches="tight", facecolor=BG)
    plt.close(fig)
    return out


def render_sequence_route() -> Path:
    fig, ax = plt.subplots(figsize=(12.6, 8.4), dpi=DPI)
    ax.set_xlim(0, 12.6)
    ax.set_ylim(0, 8.4)
    ax.axis("off")
    fig.patch.set_facecolor(BG)

    _header(
        ax,
        12.6,
        8.2,
        "Diagrama de Secuencia (UML) — Consulta Multi-Criterio y Traza Dijkstra",
        "Flujo de extremo a extremo desde VíaClara (Android) hasta el motor nativo C++20 en Docker VPS",
    )

    lifelines = [
        (1.15, "Conductor"),
        (3.55, "VíaClara\n(Flutter App)"),
        (6.20, "FastAPI Router\n(Docker VPS)"),
        (8.90, "Workspace +\nSQLite WAL"),
        (11.40, "Motor C++20\n(MinHeap)"),
    ]
    for lx, title in lifelines:
        _box(ax, lx - 0.92, 6.95, 1.84, 0.62, title, fc=INK, ec=INK, tc="white", fs=8.8, bold=True)
        ax.plot([lx, lx], [6.95, 0.45], color=MUTED, lw=1.2, ls="--", zorder=1)

    # UML Activation bars
    activations = [
        (3.55, 0.72, 6.45, TEAL_SOFT),
        (6.20, 1.25, 5.95, TEAL_SOFT),
        (8.90, 1.82, 5.42, "#EDF2EC"),
        (11.40, 3.05, 4.82, AMBER_SOFT),
    ]
    for lx, y0, y1, fc in activations:
        ax.add_patch(Rectangle((lx - 0.10, y0), 0.20, y1 - y0, facecolor=fc, edgecolor=TEAL, lw=1.0, zorder=2))

    steps = [
        (6.38, 1.15, 3.45, "1. Elige origen, destino y perfil (Cat., km/L, COP/L)", False),
        (5.85, 3.65, 6.10, "2. POST /api/v1/routes/compare (JSON · VPS :8765)", False),
        (5.32, 6.30, 8.80, "3. Valida DTO Pydantic + despacha a ThreadPoolExecutor", False),
        (4.76, 9.00, 11.30, "4. compare_all() [libera GIL · snapshot RAM inmutable]", False),
        (4.12, 11.50, 11.50, "5. BFS subgrafo + 5× Dijkstra MinHeap\n    + Aho-Corasick + fuel_cost_cent (int64)", False),
        (3.18, 11.30, 9.00, "6. RouteResult[5] + peajes cobrados + traza paso a paso", True),
        (2.55, 9.00, 9.00, "7. Ensambla geometrías OSRM y registra\n    consulta en query_log (SQLite)", False),
        (1.92, 8.80, 6.30, "8. Payload tipado + revision_number + sha256", True),
        (1.35, 6.10, 3.65, "9. HTTP 200 JSON (rutas, KPIs, peajes, traza)", True),
        (0.80, 3.45, 1.15, "10. Pinta ruta en mapa Esri/Offline, KPIs e itinerario", True),
    ]

    for y, x1, x2, label, is_ret in steps:
        if x1 == x2:
            ax.annotate(
                "",
                xy=(x1, y - 0.34),
                xytext=(x1, y + 0.08),
                arrowprops=dict(arrowstyle="->", connectionstyle="arc3,rad=-0.75", color=TEAL, lw=1.5),
                zorder=5,
            )
            ax.text(
                x1 - 0.26,
                y - 0.12,
                label,
                ha="right",
                va="center",
                fontsize=8.1,
                color=TEAL,
                fontweight="bold",
                bbox=dict(boxstyle="round,pad=0.22", fc=BG, ec=BORDER, lw=0.8),
                zorder=6,
            )
        else:
            col = AMBER if is_ret else INK
            ax.annotate(
                "",
                xy=(x2, y),
                xytext=(x1, y),
                arrowprops=dict(arrowstyle="->", color=col, lw=1.45, ls="--" if is_ret else "-"),
                zorder=5,
            )
            ax.text(
                (x1 + x2) / 2,
                y + 0.11,
                label,
                ha="center",
                va="bottom",
                fontsize=8.2,
                color=col,
                bbox=dict(boxstyle="round,pad=0.14", fc=BG, ec="none"),
                zorder=6,
            )

    out = UML_DIR / "uml_secuencia_ruta.png"
    fig.savefig(out, bbox_inches="tight", facecolor=BG)
    plt.close(fig)
    return out


def render_sequence_mutation() -> Path:
    fig, ax = plt.subplots(figsize=(12.6, 8.6), dpi=DPI)
    ax.set_xlim(0, 12.6)
    ax.set_ylim(0, 8.6)
    ax.axis("off")
    fig.patch.set_facecolor(BG)

    _header(
        ax,
        12.6,
        8.4,
        "Diagrama de Secuencia (UML) — Cierre Vial / CRUD Atómico y Control Optimista",
        "Garantía de paridad atómica RAM ↔ SQLite, validación previa en C++20 y rechazo HTTP 409/422 sin corrupción",
    )

    lifelines = [
        (1.15, "Usuario /\nAdmin"),
        (3.55, "VíaClara\n(Desvíos/Ajustes)"),
        (6.20, "FastAPI Router\n(network.py)"),
        (8.90, "WorkspaceService\n+ SQLite"),
        (11.40, "Validador C++20\n(NetworkGraph)"),
    ]
    for lx, title in lifelines:
        _box(ax, lx - 0.92, 7.15, 1.84, 0.62, title, fc=INK, ec=INK, tc="white", fs=8.6, bold=True)
        ax.plot([lx, lx], [7.15, 0.45], color=MUTED, lw=1.2, ls="--", zorder=1)

    # Initial messages before alt block
    pre_msgs = [
        (6.62, 1.15, 3.55, "1. Pulsa 'Cerrar vía' / Edita peaje o destino", False),
        (6.08, 3.55, 6.20, "2. PATCH /api/v1/edges/{id} (expected_revision=rN)", False),
        (5.54, 6.20, 8.90, "3. Adquiere RLock y verifica expected_revision == rN", False),
        (5.00, 8.90, 11.40, "4. build_cpp_graph(candidato) [antes de escribir disco]", False),
    ]
    for y, x1, x2, label, is_ret in pre_msgs:
        ax.annotate("", xy=(x2, y), xytext=(x1, y), arrowprops=dict(arrowstyle="->", color=INK, lw=1.45), zorder=5)
        ax.text((x1 + x2) / 2, y + 0.11, label, ha="center", va="bottom", fontsize=8.2, color=INK, bbox=dict(boxstyle="round,pad=0.12", fc=BG, ec="none"), zorder=6)

    # UML alt combined fragment frame
    alt_box = Rectangle((2.30, 0.58), 10.12, 4.06, facecolor="none", edgecolor=TEAL, lw=1.6, zorder=2)
    ax.add_patch(alt_box)
    # alt tag
    _box(ax, 2.34, 4.26, 0.72, 0.34, "alt", fc=TEAL, ec=TEAL, tc="white", fs=8.6, bold=True, pad=0.01, rounding=0.04)
    ax.text(3.20, 4.43, "[Revisión vigente y grafo C++20 estructuralmente válido]", ha="left", va="center", fontsize=8.4, fontweight="bold", color=TEAL, bbox=dict(boxstyle="round,pad=0.14", fc=BG, ec="none"), zorder=6)

    # Divider line inside alt
    ax.plot([2.30, 12.42], [2.15, 2.15], color=DANGER, lw=1.3, ls="--", zorder=3)
    ax.text(3.20, 1.91, "[Conflicto de revisión (rN obsoleta), integridad R18 o grafo inválido]", ha="left", va="center", fontsize=8.4, fontweight="bold", color=DANGER, bbox=dict(boxstyle="round,pad=0.14", fc=BG, ec="none"), zorder=6)

    ok_msgs = [
        (3.92, 11.40, 8.90, "5a. Nuevo snapshot C++20 válido", True, TEAL),
        (3.36, 8.90, 8.90, "6a. BEGIN IMMEDIATE → escribe rev r(N+1) + auditoría\n      → COMMIT SQLite → swap atómico RAM", False, TEAL),
        (2.74, 8.90, 6.20, "7a. Retorna revisión r(N+1) sincronizada", True, TEAL),
        (2.38, 6.20, 3.55, "8a. HTTP 200 → VíaClara recalcula desvío automático", True, TEAL),
    ]
    for y, x1, x2, label, is_ret, col in ok_msgs:
        if x1 == x2:
            ax.annotate("", xy=(x1 + 0.05, y - 0.30), xytext=(x1 + 0.05, y + 0.08),
                        arrowprops=dict(arrowstyle="->", connectionstyle="arc3,rad=-0.7", color=col, lw=1.4), zorder=5)
            ax.text(x1 - 0.18, y - 0.10, label, ha="right", va="center", fontsize=8.0, color=col, fontweight="bold",
                    bbox=dict(boxstyle="round,pad=0.2", fc=TEAL_SOFT, ec=TEAL, lw=0.7), zorder=6)
        else:
            ax.annotate("", xy=(x2, y), xytext=(x1, y),
                        arrowprops=dict(arrowstyle="->", color=col, lw=1.45, ls="--" if is_ret else "-"), zorder=5)
            ax.text((x1 + x2) / 2, y + 0.09, label, ha="center", va="bottom", fontsize=8.1, color=col,
                    bbox=dict(boxstyle="round,pad=0.12", fc=BG, ec="none"), zorder=6)

    err_msgs = [
        (1.42, 11.40, 8.90, "5b. Error validación / rev. obsoleta", True, DANGER),
        (0.90, 8.90, 3.55, "6b. HTTP 409 Conflict o 422 · conserva snapshot rN sin cambios", True, DANGER),
    ]
    for y, x1, x2, label, is_ret, col in err_msgs:
        ax.annotate("", xy=(x2, y), xytext=(x1, y),
                    arrowprops=dict(arrowstyle="->", color=col, lw=1.45, ls="--"), zorder=5)
        ax.text((x1 + x2) / 2, y + 0.10, label, ha="center", va="bottom", fontsize=8.2, color=col,
                bbox=dict(boxstyle="round,pad=0.12", fc=DANGER_SOFT, ec="none"), zorder=6)

    out = UML_DIR / "uml_secuencia_mutacion.png"
    fig.savefig(out, bbox_inches="tight", facecolor=BG)
    plt.close(fig)
    return out


def render_states() -> Path:
    fig, ax = plt.subplots(figsize=(13.6, 7.6), dpi=DPI)
    ax.set_xlim(0, 13.6)
    ax.set_ylim(0, 7.6)
    ax.axis("off")
    fig.patch.set_facecolor(BG)

    _header(
        ax,
        13.6,
        7.4,
        "Diagrama de Estados (UML) — Ciclo de Vida de Revisión y Evaluación C++20",
        "Estados de persistencia transaccional (SQLite ↔ RAM) y clasificación explícita de resultados de ruta",
    )

    # Initial pseudostate
    ax.add_patch(Circle((0.48, 4.45), 0.16, color=INK, zorder=4))
    ax.annotate("", xy=(1.02, 4.45), xytext=(0.66, 4.45), arrowprops=dict(arrowstyle="->", color=INK, lw=1.6), zorder=4)
    ax.text(0.75, 4.74, "inicio", ha="center", fontsize=8.3, color=INK)

    # Top row main lifecycle states with generous gaps (1.55 wide each!)
    _box(ax, 1.05, 3.85, 2.55, 1.20, "Sesión Vacía\n(0 destinos · rev. 0)\n[T18 sin autocarga]", fc=AMBER_SOFT, ec=AMBER, tc=INK, fs=8.7, bold=True)
    _box(ax, 5.18, 3.85, 2.95, 1.20, "Candidato / Vista Previa\n(Validación DTO Python\n+ NetworkGraph C++20)", fc=TEAL_SOFT, ec=TEAL, tc=INK, fs=8.7, bold=True)
    _box(ax, 9.72, 3.85, 3.35, 1.20, "Publicado y Sincronizado\n(RAM SHA-256 == SQLite WAL)\n[331 dest. / 32 cap. / custom]", fc=INK, ec=INK, tc="white", fs=8.7, bold=True)

    # Bottom-left rejected state
    _box(ax, 5.12, 1.00, 3.08, 1.25, "Rechazado / Conflicto\n(HTTP 409 Conflict / 422)\n[Revisión anterior intacta]", fc=DANGER_SOFT, ec=DANGER, tc=DANGER, fs=8.6, bold=True)

    # Bottom-right composite state for C++20 evaluation outcomes
    comp = FancyBboxPatch(
        (9.35, 0.50),
        3.95,
        2.38,
        boxstyle="round,pad=0.04,rounding_size=0.12",
        facecolor="#EAF5F3",
        edgecolor=TEAL,
        linewidth=1.5,
        linestyle="-",
        zorder=2,
    )
    ax.add_patch(comp)
    ax.text(11.32, 2.66, "Consulta Evaluada en C++20 (5 criterios)", ha="center", va="center", fontsize=8.8, fontweight="bold", color=TEAL, zorder=4)
    sub_outcomes = [
        (9.52, 1.96, 1.72, 0.46, "ok · cobertura total", CARD, TEAL),
        (11.40, 1.96, 1.72, 0.46, "partial · aviso", CARD, AMBER),
        (9.52, 1.34, 1.72, 0.46, "no_route (Leticia)", AMBER_SOFT, AMBER),
        (11.40, 1.34, 1.72, 0.46, "insufficient_data", DANGER_SOFT, DANGER),
        (10.02, 0.70, 2.62, 0.46, "unsupported_cost_rule", DANGER_SOFT, DANGER),
    ]
    for sx, sy, sw, sh, slbl, sfc, sec in sub_outcomes:
        _box(ax, sx, sy, sw, sh, slbl, fc=sfc, ec=sec, tc=INK, fs=7.8, bold=True, lw=1.1, rounding=0.06)

    # Transitions
    ax.annotate("", xy=(5.14, 4.45), xytext=(3.64, 4.45), arrowprops=dict(arrowstyle="->", color=INK, lw=1.55), zorder=5)
    ax.text(4.39, 4.62, "cargar Colombia /\nimportar JSON", ha="center", va="bottom", fontsize=7.9, color=INK)

    ax.annotate("", xy=(9.68, 4.24), xytext=(8.17, 4.24), arrowprops=dict(arrowstyle="->", color=INK, lw=1.55), zorder=5)
    ax.text(8.92, 4.06, "commit atómico", ha="center", va="top", fontsize=7.9, color=INK)

    ax.annotate("", xy=(8.17, 4.68), xytext=(9.68, 4.68), arrowprops=dict(arrowstyle="->", color=TEAL, lw=1.55), zorder=5)
    ax.text(8.92, 4.82, "CRUD / cierre\nvial / import", ha="center", va="bottom", fontsize=7.9, color=TEAL)

    # Candidate -> Rejected
    ax.annotate("", xy=(6.66, 2.30), xytext=(6.66, 3.81), arrowprops=dict(arrowstyle="->", color=DANGER, lw=1.55), zorder=5)
    ax.text(6.66, 3.06, "error esquema / C++ /\nrev. obsoleta / R18", ha="center", va="center", fontsize=8.0, color=DANGER,
            bbox=dict(boxstyle="round,pad=0.18", fc=BG, ec="none"), zorder=6)

    # Published -> Evaluated
    ax.annotate("", xy=(11.32, 2.92), xytext=(11.32, 3.81), arrowprops=dict(arrowstyle="->", color=INK, lw=1.55), zorder=5)
    ax.text(11.32, 3.38, "POST /routes/compare", ha="center", va="center", fontsize=8.2, color=INK, fontweight="bold",
            bbox=dict(boxstyle="round,pad=0.16", fc=BG, ec="none"), zorder=6)

    # Overhead dashed arc: Published -> Empty session
    ax.annotate(
        "",
        xy=(2.32, 5.10),
        xytext=(11.35, 5.10),
        arrowprops=dict(arrowstyle="->", connectionstyle="arc3,rad=0.16", color=AMBER, lw=1.55, ls="--"),
        zorder=5,
    )
    ax.text(
        6.84,
        6.35,
        "Modo Técnico → POST /api/v1/sessions/initialize (mode='empty', confirm_reset=true)",
        ha="center",
        va="center",
        fontsize=8.4,
        color=AMBER,
        fontweight="bold",
        bbox=dict(boxstyle="round,pad=0.22", fc=BG, ec=AMBER_SOFT, lw=1.0),
        zorder=6,
    )

    out = UML_DIR / "uml_estados.png"
    fig.savefig(out, bbox_inches="tight", facecolor=BG)
    plt.close(fig)
    return out


def _uml_class_box(ax, x: float, y: float, w: float, h: float, title: str, attrs: list[str], methods: list[str], accent: str = INK):
    # Outer box
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.01,rounding_size=0.06", facecolor=CARD, edgecolor=accent, lw=1.4, zorder=3))
    # Header bar
    hdr_h = 0.42
    ax.add_patch(FancyBboxPatch((x, y + h - hdr_h), w, hdr_h, boxstyle="round,pad=0.01,rounding_size=0.05", facecolor=accent, edgecolor=accent, lw=1.2, zorder=4))
    ax.text(x + w / 2, y + h - hdr_h / 2, title, ha="center", va="center", fontsize=8.5, fontweight="bold", color="white", zorder=5)

    body_h = h - hdr_h
    mid_y = y + body_h * 0.48
    ax.plot([x, x + w], [mid_y, mid_y], color=BORDER, lw=1.0, zorder=4)

    ax.text(x + 0.10, y + h - hdr_h - 0.10, "\n".join(attrs), ha="left", va="top", fontsize=7.4, color=INK, linespacing=1.28, family="monospace", zorder=5)
    ax.text(x + 0.10, mid_y - 0.08, "\n".join(methods), ha="left", va="top", fontsize=7.4, color=INK_SOFT, linespacing=1.28, family="monospace", zorder=5)


def render_classes_and_deployment() -> Path:
    fig, ax = plt.subplots(figsize=(13.2, 8.8), dpi=DPI)
    ax.set_xlim(0, 13.2)
    ax.set_ylim(0, 8.8)
    ax.axis("off")
    fig.patch.set_facecolor(BG)

    _header(
        ax,
        13.2,
        8.6,
        "Estructuras de Datos C++20 (UML Clases) y Arquitectura de Despliegue",
        "Diseño interno del motor nativo (core_cpp/) y topología productiva Android VíaClara ↔ Docker VPS",
    )

    # Top container: UML Class Diagram (C++20 Core)
    top_frame = FancyBboxPatch((0.25, 4.15), 12.7, 3.65, boxstyle="round,pad=0.04,rounding_size=0.12", facecolor="#FFFFFF", edgecolor=BORDER, lw=1.3, zorder=1)
    ax.add_patch(top_frame)
    ax.text(0.45, 7.62, "A. Estructuras de Datos y Clases Principales del Motor Nativo (core_cpp/ · C++20)", ha="left", va="center", fontsize=9.5, fontweight="bold", color=TEAL, zorder=2)

    _uml_class_box(
        ax, 0.45, 4.38, 3.45, 2.95, "NetworkGraph",
        [
            "- nodes: vector<NetworkNode>",
            "- edges: vector<NetworkEdge>",
            "- adj_out: vector<vector<AdjacencyNode>>",
            "- adj_in:  vector<vector<AdjacencyNode>>",
            "- automaton: AhoCorasick",
        ],
        [
            "+ shortest_path(o, d, prof, crit)",
            "+ compare_all(o, d, prof, crits[5])",
            "+ summary(category): NetworkSummary",
            "- relevant_subgraph_bfs(o, d)",
        ],
        accent=INK,
    )

    _uml_class_box(
        ax, 4.35, 5.90, 2.65, 1.43, "AdjacencyNode",
        ["+ edge_index: int32_t", "+ to_node_index: int32_t"],
        ["// Lista adyacencia O(1)"],
        accent=TEAL,
    )

    _uml_class_box(
        ax, 4.35, 4.38, 2.65, 1.32, "MinHeap<T> (Manual)",
        ["- data: vector<T>"],
        ["+ push(x) O(log V)", "+ pop()   O(log V)"],
        accent=AMBER,
    )

    _uml_class_box(
        ax, 7.45, 5.90, 2.50, 1.43, "AhoCorasick",
        ["- next: map<int, int>", "- terminal: vector<bool>"],
        ["+ step(state, edge_id)"],
        accent=INK_SOFT,
    )

    _uml_class_box(
        ax, 7.45, 4.38, 2.50, 1.32, "VehicleProfile & Fuel",
        ["+ eff_m_per_l: int64_t", "+ price_cent_l: int64_t"],
        ["+ fuel_cost_cent() exacto"],
        accent=TEAL,
    )

    _uml_class_box(
        ax, 10.30, 4.38, 2.45, 2.95, "RouteResult (DTO)",
        [
            "+ criterion: Criterion",
            "+ status: RouteStatus",
            "+ distance_m: int64_t",
            "+ fuel/toll/total_cent",
            "+ trace: vector<TraceEvent>",
        ],
        [
            "// Expuesto vía pybind11",
            "// Sin punto flotante",
            "// en cálculos monetarios",
        ],
        accent=INK,
    )

    # UML composition/usage lines
    ax.annotate("", xy=(4.32, 6.55), xytext=(3.92, 6.55), arrowprops=dict(arrowstyle="->", color=TEAL, lw=1.4), zorder=5)
    ax.annotate("", xy=(4.32, 5.02), xytext=(3.92, 5.02), arrowprops=dict(arrowstyle="->", color=AMBER, lw=1.4), zorder=5)
    ax.annotate("", xy=(7.42, 6.55), xytext=(7.02, 6.55), arrowprops=dict(arrowstyle="->", color=INK_SOFT, lw=1.2, ls="--"), zorder=5)
    ax.annotate("", xy=(7.42, 5.02), xytext=(7.02, 5.02), arrowprops=dict(arrowstyle="->", color=TEAL, lw=1.2, ls="--"), zorder=5)
    ax.annotate("", xy=(10.28, 5.85), xytext=(9.97, 5.85), arrowprops=dict(arrowstyle="->", color=INK, lw=1.4), zorder=5)

    # Bottom container: Production Deployment Architecture
    bot_frame = FancyBboxPatch((0.25, 0.30), 12.7, 3.55, boxstyle="round,pad=0.04,rounding_size=0.12", facecolor="#FFFFFF", edgecolor=BORDER, lw=1.3, zorder=1)
    ax.add_patch(bot_frame)
    ax.text(0.45, 3.66, "B. Topología Real de Despliegue en Producción (Android APK ↔ Docker VPS 155.133.22.12)", ha="left", va="center", fontsize=9.5, fontweight="bold", color=TEAL, zorder=2)

    # Android Device node
    _box(ax, 0.45, 0.58, 3.25, 2.82, "", fc="#F4F8F6", ec=INK, lw=1.6, rounding=0.10)
    ax.text(2.07, 3.20, "Dispositivo Android (APK Release)", ha="center", va="center", fontsize=8.8, fontweight="bold", color=INK, zorder=4)
    _box(ax, 0.65, 2.15, 2.85, 0.80, "VíaClara · Flutter Feature-First\nViaje · Desvíos · Peajes · Ajustes", fc=TEAL_SOFT, ec=TEAL, tc=INK, fs=8.0, bold=True)
    _box(ax, 0.65, 1.32, 2.85, 0.68, "Riverpod (PeraController)\nnetwork_security_config.xml", fc=CARD, ec=BORDER, tc=INK_SOFT, fs=7.8)
    _box(ax, 0.65, 0.72, 2.85, 0.46, "Mapa Esri Online ↔ Offline JSON", fc=AMBER_SOFT, ec=AMBER, tc=INK, fs=7.8, bold=True)

    # Network arrow Android <-> VPS
    ax.annotate("", xy=(4.75, 2.15), xytext=(3.75, 2.15), arrowprops=dict(arrowstyle="<->", color=TEAL, lw=2.0), zorder=5)
    ax.text(4.25, 2.52, "HTTP / JSON\n:8765", ha="center", va="center", fontsize=8.0, fontweight="bold", color=TEAL)
    ax.text(4.25, 1.72, "Wi-Fi / 4G / 5G\n(sin USB)", ha="center", va="center", fontsize=7.6, color=MUTED)

    # VPS Host box
    _box(ax, 4.80, 0.52, 7.95, 2.94, "", fc="#F6F9F8", ec=INK, lw=1.6, rounding=0.10)
    ax.text(8.77, 3.28, "VPS Ubuntu 22.04 LTS (155.133.22.12 · 4 vCPU · 8 GB RAM)", ha="center", va="center", fontsize=8.8, fontweight="bold", color=INK, zorder=4)

    # Docker container viaclara-api
    _box(ax, 5.02, 0.72, 5.45, 2.34, "", fc=TEAL_SOFT, ec=TEAL, lw=1.5, ls="--", rounding=0.08)
    ax.text(7.74, 2.88, "Docker: viaclara-api (Python 3.12 · uid 1000 · ~100 MB RAM)", ha="center", va="center", fontsize=8.1, fontweight="bold", color=TEAL, zorder=4)

    _box(ax, 5.18, 1.86, 2.32, 0.80, "Uvicorn (1 worker)\nFastAPI modular\n(4 routers + Pydantic)", fc=CARD, ec=INK, tc=INK, fs=7.6, bold=True)
    _box(ax, 7.98, 1.86, 2.32, 0.80, "pybind11 (.so Linux)\npera_routing + pera_trip\n(C++20 · GIL libre)", fc=INK, ec=INK, tc="white", fs=7.6, bold=True)
    _box(ax, 5.18, 0.88, 5.12, 0.78, "storage/ (repository · cpp_bridge · statistics · workspace)\nVolumen SQLite WAL: /opt/viaclara-api/var/pera.sqlite3 (7 migraciones)", fc=CARD, ec=TEAL, tc=INK, fs=7.1)

    ax.annotate("", xy=(7.95, 2.26), xytext=(7.53, 2.26), arrowprops=dict(arrowstyle="<->", color=AMBER, lw=1.8), zorder=5)

    # Isolation note box on right of VPS
    _box(ax, 10.68, 0.72, 1.88, 2.34, "Aislamiento\nTotal\n\nContenedor Docker\nindependiente:\n• Usuario no-root\n  (uid 1000)\n• Límite 512 MB\n• Puerto dedicado\n  :8765", fc="#FFFDF8", ec=BORDER, tc=INK_SOFT, fs=7.4, lw=1.2)

    out = UML_DIR / "arq_clases_y_despliegue.png"
    fig.savefig(out, bbox_inches="tight", facecolor=BG)
    plt.close(fig)
    return out


def render_all() -> dict[str, Path]:
    UML_DIR.mkdir(parents=True, exist_ok=True)
    return {
        "use_case": render_use_cases(),
        "sequence_route": render_sequence_route(),
        "sequence_mutation": render_sequence_mutation(),
        "state": render_states(),
        "classes_deploy": render_classes_and_deployment(),
    }


def main() -> None:
    paths = render_all()
    print("Diagramas UML y arquitectura generados (220 DPI):")
    for key, p in paths.items():
        print(f"  - {key:<18s}: {p.name} ({p.stat().st_size / 1024:.1f} KB)")


if __name__ == "__main__":
    main()
