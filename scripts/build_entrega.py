"""Generate the complete Parcial 3 EdD academic delivery package (entrega/):
- Parcial_3_<INICIALES>.cpp (single self-contained C++20 console + engine file)
- Parcial_3_<INICIALES>.py  (executable Python FastAPI + stats + C++ bridge entry point)
- pera_colombia_capitales_v1.json (canonical real persistence dataset)
- identificacion_estudiantes.txt
- UML diagrams (Use Case, Sequence, State) rendered with matplotlib
- Especificacion_Tecnica_PERA_<INICIALES>.docx (Word specification with embedded UML & Android screenshots)
- guion_video_10min.md

Run with: python -m scripts.build_entrega
"""
from __future__ import annotations

import json
import shutil
from datetime import datetime
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Circle, Ellipse, FancyBboxPatch

from docx import Document
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.shared import Inches, Pt, RGBColor

ROOT = Path(__file__).resolve().parents[1]
ENTREGA = ROOT / "entrega"
UML_DIR = ROOT / "docs/uml"
EVIDENCIA = ROOT / "docs/evidencia"


def load_team() -> dict:
    return json.loads((ROOT / "equipo.json").read_text(encoding="utf-8"))


def _strip_local_includes(text: str) -> str:
    out = []
    for line in text.splitlines():
        s = line.strip()
        if s == "#pragma once":
            continue
        if s.startswith('#include "') and any(
            h in s for h in ("fuel_cost.h", "min_heap.h", "network_engine.h", "json_io.h")
        ):
            continue
        out.append(line)
    return "\n".join(out)


def build_single_cpp(team: dict) -> Path:
    initials = team["iniciales_archivos"]
    names = ", ".join(m["nombre"] for m in team["integrantes"])
    target = ENTREGA / f"Parcial_3_{initials}.cpp"

    header = f"""// ============================================================================
// UNIVERSIDAD POPULAR DEL CESAR · INGENIERÍA DE SISTEMAS · ESTRUCTURA DE DATOS
// PARCIAL 3 (2026-2) · PERA — Programa Estadístico de Rutas de Automóviles
// Integrantes: {names}
// Archivo fuente autocontenido C++20 (sin dependencias externas).
// Compilar:
//   g++ -std=c++20 -O2 Parcial_3_{initials}.cpp -o pera_cli
//   (o en Windows MSVC: cl /std:c++20 /EHsc /utf-8 /O2 Parcial_3_{initials}.cpp)
// Ejecutar interactivo (elegir cargar JSON o iniciar vacío):
//   ./pera_cli
// Ejecutar resumen y ruta directo:
//   ./pera_cli --load pera_colombia_capitales_v1.json --summary
//   ./pera_cli --load pera_colombia_capitales_v1.json --route valledupar barranquilla --eff 12.5 --price 4000
// ============================================================================

"""
    parts = [
        ("core_cpp/fuel_cost.h", "ARITMÉTICA EXACTA DE COMBUSTIBLE (INT64)"),
        ("core_cpp/min_heap.h", "COLA DE PRIORIDAD MANUAL (MIN-HEAP BINARIO)"),
        ("core_cpp/network_engine.h", "ESTRUCTURA DE GRAFO DIRIGIDO Y CONTRATOS"),
        ("core_cpp/network_engine.cpp", "IMPLEMENTACIÓN DIJKSTRA MULTI-CRITERIO Y RESUMEN"),
        ("core_cpp/json_io.h", "SERIALIZADOR Y PARSER JSON CANÓNICO (SIN DEPENDENCIAS)"),
        ("core_cpp/pera_cli.cpp", "CONSOLA INTERACTIVA CRUD, PERSISTENCIA Y COMPARACIÓN"),
    ]
    chunks = [header]
    for rel, title in parts:
        body = _strip_local_includes((ROOT / rel).read_text(encoding="utf-8"))
        chunks.append(f"\n// ==================== {title} ({rel}) ====================\n{body}\n")

    target.write_text("\n".join(chunks), encoding="utf-8")
    return target


def build_single_py(team: dict) -> Path:
    initials = team["iniciales_archivos"]
    names = ", ".join(m["nombre"] for m in team["integrantes"])
    target = ENTREGA / f"Parcial_3_{initials}.py"

    content = f'''r"""
UNIVERSIDAD POPULAR DEL CESAR · INGENIERÍA DE SISTEMAS · ESTRUCTURA DE DATOS
PARCIAL 3 (2026-2) · PERA — Programa Estadístico de Rutas de Automóviles
Integrantes: {names}

Programa ejecutable Python que coordina:
  1. Motor nativo C++20 (pybind11 · pera_routing.NetworkGraph + MinHeap + Dijkstra).
  2. Persistencia SQLite (7 migraciones STRICT) + importación/exportación JSON canónica.
  3. Estadísticas descriptivas reales (histogramas, barras, exclusión de nulos) servidas al
     dashboard único en Flutter.
  4. API REST FastAPI (http://127.0.0.1:8765) para la app móvil Android Flutter.

Ejecución desde la raíz del proyecto (C:/repos/pera_mobile):
  python entrega/Parcial_3_{initials}.py              # Menú interactivo (cargar datos o vacío)
  python entrega/Parcial_3_{initials}.py --serve      # Inicia el servidor FastAPI para Flutter
  python entrega/Parcial_3_{initials}.py --stats      # Imprime resumen estadístico descriptivo
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from storage.workspace import DEFAULT_NATIONAL_DATASET, WorkspaceService


def print_descriptive_report(ws: WorkspaceService, category: str = "I") -> None:
    st = ws.statistics(category=category)
    ns = st["network_summary"]
    ds = st["distance_stats"]
    ts = st["toll_stats"]
    print("\\n================ PERA · ESTADÍSTICAS DESCRIPTIVAS (PYTHON) ================")
    print(f"Dataset / Revisión        : {{st['dataset_id']}} (Rev. #{{st['revision_number']}})")
    print(f"Capitales activas         : {{ns['active_capitals']}} (conectadas: {{ns['road_connected_capitals']}}, sin vía: {{ns['unconnected_capitals']}})")
    print(f"Corredores / Aristas      : {{ns['unique_corridors']}} corredores ({{ns['active_edges']}} aristas dirigidas)")
    print(f"Estaciones de peaje       : {{ns['unique_toll_stations']}} únicas ({{ns['total_toll_passages']}} pasos)")
    print(f"Distancia por corredor    : min={{ds['min']}} km | media={{ds['mean']}} km | mediana={{ds['median']}} km | max={{ds['max']}} km (n={{ds['count']}}, null={{ds['excluded_null']}})")
    print(f"Tarifa peaje Cat. {{category}}       : min=${{ts['min']}} | media=${{ts['mean']}} | mediana=${{ts['median']}} | max=${{ts['max']}} (n={{ts['count']}}, null={{ts['excluded_null']}})")
    print("\\nHistograma de distancias (km):")
    for b in ds["histogram"]:
        bar = "#" * b["count"]
        print(f"  {{b['label']:>12s}} km | {{bar}} ({{b['count']}})")
    print("\\nTop departamentos por número de peajes:")
    for item in st["bars_tolls_by_department"]["items"][:8]:
        bar = "#" * item["count"]
        print(f"  {{item['label']:<22s}} | {{bar}} ({{item['count']}})")
    print("===========================================================================\\n")


def serve_api(host: str, port: int, auto_load_default: bool) -> None:
    import uvicorn
    from backend.app.main import create_app

    app = create_app(auto_load_default=auto_load_default)
    print(f"Iniciando PERA FastAPI en http://{{host}}:{{port}} (motor C++20 + SQLite)")
    uvicorn.run(app, host=host, port=port)


def main() -> None:
    parser = argparse.ArgumentParser(description="PERA · Programa Python (Parcial 3 EdD)")
    parser.add_argument("--serve", action="store_true", help="Iniciar API FastAPI para la app Flutter")
    parser.add_argument("--empty", action="store_true", help="Iniciar sesión vacía sin precargar datos")
    parser.add_argument("--stats", action="store_true", help="Mostrar estadísticas descriptivas en consola")
    parser.add_argument("--export", type=str, default=None, help="Exportar dataset activo a JSON")
    parser.add_argument("--host", type=str, default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8765)
    args = parser.parse_args()

    if args.serve:
        serve_api(args.host, args.port, auto_load_default=not args.empty)
        return

    if args.stats or args.export:
        ws = WorkspaceService(auto_load_default=not args.empty)
        if args.stats:
            print_descriptive_report(ws)
        if args.export:
            Path(args.export).write_text(
                json.dumps(ws.export_canonical(), indent=2, ensure_ascii=False), encoding="utf-8"
            )
            print(f"Exportado en {{args.export}}")
        return

    print("PERA · Programa Python (Integración C++20 + SQLite + API Flutter)")
    print("1. Iniciar servidor FastAPI con la red real de 32 capitales de Colombia")
    print("2. Iniciar servidor FastAPI en sesión vacía (sin datos)")
    print("3. Mostrar estadísticas descriptivas y prueba de ruta Valledupar -> Barranquilla")
    opt = input("Seleccione opción [1]: ").strip() or "1"
    if opt == "1":
        serve_api(args.host, args.port, auto_load_default=True)
    elif opt == "2":
        ws = WorkspaceService(auto_load_default=False)
        rev = ws.health()["revision_number"]
        if ws.health()["active_nodes"] > 0:
            ws.initialize_session(mode="empty", expected_revision=rev, confirm_reset=True)
        serve_api(args.host, args.port, auto_load_default=False)
    else:
        ws = WorkspaceService(auto_load_default=True)
        print_descriptive_report(ws)
        cmp = ws.compare_routes(
            origin="valledupar",
            destination="barranquilla",
            efficiency_m_per_l=12500,
            price_cent_per_l=400000,
            vehicle_category="I",
        )
        print("Comparación Valledupar -> Barranquilla (12,5 km/L · $4.000/L · Cat I):")
        for r in cmp["results"]:
            print(
                f"  [{{r['criterion']:<10s}}] {{r['status']:<7s}} | {{r['distance_m']/1000:6.1f}} km | "
                f"peajes=${{(r['toll_cost_cent'] or 0)/100:,.0f}} | total=${{(r['total_cost_cent'] or 0)/100:,.2f}} | "
                f"{{' -> '.join(r['node_names'])}}"
            )


if __name__ == "__main__":
    main()
'''
    target.write_text(content, encoding="utf-8")
    return target


def _draw_box(ax, x, y, w, h, text, fc="#EDF2EC", ec="#163C3A", tc="#163C3A", fs=9.5, bold=False):
    box = FancyBboxPatch(
        (x, y), w, h, boxstyle="round,pad=0.02,rounding_size=0.03",
        facecolor=fc, edgecolor=ec, linewidth=1.6,
    )
    ax.add_patch(box)
    ax.text(
        x + w / 2, y + h / 2, text, ha="center", va="center",
        fontsize=fs, color=tc, fontweight="bold" if bold else "normal",
    )


def render_uml_diagrams() -> dict[str, Path]:
    UML_DIR.mkdir(parents=True, exist_ok=True)
    out = {}

    # 1. UML Use Case Diagram
    fig, ax = plt.subplots(figsize=(11, 7), dpi=180)
    ax.set_xlim(0, 11)
    ax.set_ylim(0, 7)
    ax.axis("off")
    fig.patch.set_facecolor("#FAF9F4")

    ax.text(5.5, 6.65, "Diagrama de Casos de Uso (UML) — Sistema PERA", ha="center",
            fontsize=14, fontweight="bold", color="#163C3A")
    # System boundary
    boundary = FancyBboxPatch((2.4, 0.4), 6.2, 5.85, boxstyle="round,pad=0.05",
                              facecolor="#FFFFFF", edgecolor="#08736C", linewidth=1.8, linestyle="--")
    ax.add_patch(boundary)
    ax.text(5.5, 6.02, "PERA (Flutter · FastAPI · Motor C++20 · Consola C++)", ha="center",
            fontsize=10, fontweight="bold", color="#08736C")

    def draw_actor(x, y, label):
        ax.add_patch(Circle((x, y + 0.55), 0.18, fill=False, ec="#163C3A", lw=1.8))
        ax.plot([x, x], [y + 0.37, y - 0.1], color="#163C3A", lw=1.8)
        ax.plot([x - 0.28, x + 0.28], [y + 0.2, y + 0.2], color="#163C3A", lw=1.8)
        ax.plot([x, x - 0.22], [y - 0.1, y - 0.48], color="#163C3A", lw=1.8)
        ax.plot([x, x + 0.22], [y - 0.1, y - 0.48], color="#163C3A", lw=1.8)
        ax.text(x, y - 0.72, label, ha="center", va="top", fontsize=9.5, fontweight="bold", color="#163C3A")

    draw_actor(1.1, 4.4, "Usuario\nViajero")
    draw_actor(1.1, 1.8, "Administrador\n/ Docente")
    draw_actor(9.8, 3.3, "Motor C++20\n(pybind11 / CLI)")

    use_cases = [
        (5.5, 5.35, "UC1 · Elegir sesión (Cargar red Colombia / Vacía)"),
        (5.5, 4.55, "UC2 · Calcular y comparar rutas (5 criterios + vehículo)"),
        (5.5, 3.75, "UC3 · Inspeccionar mapa, peajes y fuentes reales"),
        (5.5, 2.95, "UC4 · Reproducir traza Dijkstra y simular cierre vial"),
        (5.5, 2.15, "UC5 · Consultar Dashboard estadístico (Flutter / Python)"),
        (5.5, 1.35, "UC6 · Gestionar CRUD (ciudades, rutas, peajes) e Import/Export"),
    ]
    for cx, cy, label in use_cases:
        ell = Ellipse((cx, cy), 5.3, 0.56, facecolor="#EDF2EC", edgecolor="#163C3A", lw=1.3)
        ax.add_patch(ell)
        ax.text(cx, cy, label, ha="center", va="center", fontsize=8.8, color="#163C3A")

    # Associations
    for cy in (5.35, 4.55, 3.75, 2.95, 2.15):
        ax.plot([1.45, 2.85], [4.4, cy], color="#3C5954", lw=1.1)
    for cy in (5.35, 2.95, 2.15, 1.35):
        ax.plot([1.45, 2.85], [1.8, cy], color="#A2491A", lw=1.1)
    for cy in (4.55, 2.95, 1.35):
        ax.plot([8.15, 9.4], [cy, 3.3], color="#08736C", lw=1.2, ls=":")

    p_uc = UML_DIR / "uml_casos_de_uso.png"
    fig.savefig(p_uc, bbox_inches="tight")
    plt.close(fig)
    out["use_case"] = p_uc

    # 2. UML Sequence Diagram
    fig, ax = plt.subplots(figsize=(11, 7.2), dpi=180)
    ax.set_xlim(0, 11)
    ax.set_ylim(0, 7.2)
    ax.axis("off")
    fig.patch.set_facecolor("#FAF9F4")
    ax.text(5.5, 6.85, "Diagrama de Secuencia (UML) — Consulta Multi-Criterio y Traza Dijkstra",
            ha="center", fontsize=13.5, fontweight="bold", color="#163C3A")

    lifelines = [
        (1.1, "Usuario"),
        (3.1, "Flutter App"),
        (5.3, "FastAPI\n(Python)"),
        (7.6, "Workspace +\nSQLite"),
        (9.8, "Motor C++20\n(MinHeap)"),
    ]
    for lx, title in lifelines:
        _draw_box(ax, lx - 0.85, 6.0, 1.7, 0.55, title, fc="#163C3A", ec="#163C3A", tc="white", fs=9, bold=True)
        ax.plot([lx, lx], [6.0, 0.5], color="#6B7C76", lw=1.2, ls="--")

    msgs = [
        (5.55, 1.1, 3.1, "1. Elige origen, destino, km/L, COP/L, Cat."),
        (5.05, 3.1, 5.3, "2. POST /api/v1/routes/compare (JSON)"),
        (4.55, 5.3, 7.6, "3. Valida DTO Pydantic y obtiene snapshot inmutable"),
        (4.00, 7.6, 9.8, "4. compare_all() [libera GIL · 5 criterios]"),
        (3.40, 9.8, 9.8, "5. BFS subgrafo + Dijkstra MinHeap + fuel_cost_cent()"),
        (2.85, 9.8, 7.6, "6. Retorna RouteResult[] + traza + peajes exactos", True),
        (2.30, 7.6, 7.6, "7. Ensambla geometrías y registra log de consulta"),
        (1.75, 7.6, 5.3, "8. Respuesta tipada + revision_number", True),
        (1.20, 5.3, 3.1, "9. HTTP 200 JSON (rutas, costos, traza, fuentes)", True),
        (0.70, 3.1, 1.1, "10. Renderiza mapa, KPIs y reproductor Dijkstra", True),
    ]
    for item in msgs:
        y, x1, x2, label = item[0], item[1], item[2], item[3]
        ret = item[4] if len(item) > 4 else False
        if x1 == x2:
            ax.annotate("", xy=(x1 + 0.05, y - 0.2), xytext=(x1 + 0.05, y + 0.1),
                        arrowprops=dict(arrowstyle="->", connectionstyle="arc3,rad=-0.8", color="#08736C", lw=1.4))
            ax.text(x1 - 0.15, y - 0.05, label, ha="right", va="center", fontsize=8.3,
                    color="#08736C", fontweight="bold",
                    bbox=dict(boxstyle="round,pad=0.2", fc="#FAF9F4", ec="none"))
        else:
            ax.annotate("", xy=(x2, y), xytext=(x1, y),
                        arrowprops=dict(arrowstyle="->", color="#A2491A" if ret else "#163C3A",
                                        lw=1.4, ls="--" if ret else "-"))
            ax.text((x1 + x2) / 2, y + 0.12, label, ha="center", va="bottom", fontsize=8.3,
                    color="#A2491A" if ret else "#163C3A")

    p_seq = UML_DIR / "uml_secuencia.png"
    fig.savefig(p_seq, bbox_inches="tight")
    plt.close(fig)
    out["sequence"] = p_seq

    # 3. UML State Diagram
    fig, ax = plt.subplots(figsize=(12, 6.8), dpi=180)
    ax.set_xlim(0, 12)
    ax.set_ylim(0, 6.8)
    ax.axis("off")
    fig.patch.set_facecolor("#FAF9F4")
    ax.text(6.0, 6.45, "Diagrama de Estados (UML) — Ciclo de Vida de Sesión y Revisión de Red",
            ha="center", fontsize=13.5, fontweight="bold", color="#163C3A")

    ax.add_patch(Circle((0.55, 3.85), 0.15, color="#163C3A"))
    _draw_box(ax, 1.15, 3.35, 2.35, 1.0, "Sesión Vacía\n(0 nodos · rev 0)", fc="#F4E4CC", ec="#A2491A", tc="#163C3A", fs=9, bold=True)
    _draw_box(ax, 4.75, 3.35, 2.65, 1.0, "Candidato / Vista Previa\n(Validación Python + C++)", fc="#EDF2EC", ec="#08736C", tc="#163C3A", fs=9, bold=True)
    _draw_box(ax, 8.75, 3.35, 2.85, 1.0, "Publicado y Sincronizado\n(SQLite == Snapshot RAM)", fc="#163C3A", ec="#163C3A", tc="white", fs=9, bold=True)
    _draw_box(ax, 4.65, 0.95, 2.85, 1.0, "Rechazado / Conflicto\n(HTTP 422 / 409 · Sin cambios)", fc="#FEE4E2", ec="#B42318", tc="#B42318", fs=8.8, bold=True)
    _draw_box(ax, 8.65, 0.85, 3.05, 1.15, "Consulta Evaluada C++\n(ok | partial | no_route |\ninsufficient | unsupported)", fc="#D7EBE8", ec="#08736C", tc="#163C3A", fs=8.8, bold=True)

    # Horizontal & vertical transitions with generous spacing
    ax.annotate("", xy=(1.13, 3.85), xytext=(0.72, 3.85), arrowprops=dict(arrowstyle="->", color="#163C3A", lw=1.5))
    ax.text(0.85, 4.10, "inicio", ha="center", fontsize=8.2, color="#163C3A")

    ax.annotate("", xy=(4.73, 3.85), xytext=(3.52, 3.85), arrowprops=dict(arrowstyle="->", color="#163C3A", lw=1.5))
    ax.text(4.12, 4.02, "cargar JSON /\nColombia / alta", ha="center", va="bottom", fontsize=8.0, color="#163C3A")

    ax.annotate("", xy=(8.73, 3.68), xytext=(7.42, 3.68), arrowprops=dict(arrowstyle="->", color="#163C3A", lw=1.5))
    ax.text(8.08, 3.38, "commit atómico", ha="center", va="top", fontsize=8.0, color="#163C3A")

    ax.annotate("", xy=(7.42, 4.08), xytext=(8.73, 4.08), arrowprops=dict(arrowstyle="->", color="#08736C", lw=1.5))
    ax.text(8.08, 4.22, "CRUD / cierre\ntramo / import", ha="center", va="bottom", fontsize=8.0, color="#08736C")

    ax.annotate("", xy=(6.07, 1.98), xytext=(6.07, 3.33), arrowprops=dict(arrowstyle="->", color="#B42318", lw=1.5))
    ax.text(6.07, 2.68, "error esquema / C++ /\nrev. obsoleta", ha="center", va="center", fontsize=8.0, color="#B42318",
            bbox=dict(boxstyle="round,pad=0.2", fc="#FAF9F4", ec="none"))

    ax.annotate("", xy=(10.18, 2.02), xytext=(10.18, 3.33), arrowprops=dict(arrowstyle="->", color="#163C3A", lw=1.5))
    ax.text(10.18, 2.68, "POST /routes/compare", ha="center", va="center", fontsize=8.2, color="#163C3A",
            bbox=dict(boxstyle="round,pad=0.2", fc="#FAF9F4", ec="none"))

    # Clean overhead arc for reset to empty session (never touches middle box!)
    ax.annotate("", xy=(2.32, 4.38), xytext=(10.18, 4.38),
                arrowprops=dict(arrowstyle="->", connectionstyle="arc3,rad=0.22", color="#A2491A", lw=1.5, ls="--"))
    ax.text(6.25, 5.75, "POST /sessions/initialize (mode='empty', confirm_reset=true)", ha="center",
            fontsize=8.4, color="#A2491A", fontweight="bold",
            bbox=dict(boxstyle="round,pad=0.2", fc="#FAF9F4", ec="none"))

    p_st = UML_DIR / "uml_estados.png"
    fig.savefig(p_st, bbox_inches="tight")
    plt.close(fig)
    out["state"] = p_st
    return out


def build_word_doc(team: dict, uml_paths: dict[str, Path]) -> Path:
    initials = team["iniciales_archivos"]
    target = ENTREGA / f"Especificacion_Tecnica_PERA_{initials}.docx"
    doc = Document()

    style = doc.styles["Normal"]
    style.font.name = "Calibri"
    style.font.size = Pt(10.5)

    # Cover Page
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r = p.add_run(
        f"{team['institucion'].upper()}\n"
        f"{team['facultad'].upper()}\n"
        f"PROGRAMA DE {team['programa'].upper()}\n\n"
    )
    r.bold = True
    r.font.size = Pt(13)
    r.font.color.rgb = RGBColor(0x16, 0x3C, 0x3A)

    p2 = doc.add_paragraph()
    p2.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r2 = p2.add_run("PERA\nPrograma Estadístico de Rutas de Automóviles en Colombia\n")
    r2.bold = True
    r2.font.size = Pt(20)
    r2.font.color.rgb = RGBColor(0x08, 0x73, 0x6C)

    p3 = doc.add_paragraph()
    p3.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r3 = p3.add_run("Documento de Especificación Técnica, Diseño de Estructuras de Datos y UML\n\n")
    r3.italic = True
    r3.font.size = Pt(12)

    p4 = doc.add_paragraph()
    p4.alignment = WD_ALIGN_PARAGRAPH.CENTER
    names_block = "\n".join(m["nombre"] for m in team["integrantes"])
    p4.add_run(
        f"Integrantes:\n{names_block}\n\n"
        f"Asignatura: {team['asignatura']} · {team['evaluacion']} ({team['periodo']})\n"
        f"Grupo: {team['grupo'] or '[Confirmar número de grupo]'}\n"
        f"Fecha de elaboración: {datetime.now().strftime('%d/%m/%Y')}\n"
    )
    doc.add_page_break()

    # Section 1: Problem & Scope
    doc.add_heading("1. Descripción del Problema y Trazabilidad del Enunciado", level=1)
    doc.add_paragraph(
        "El Programa Estadístico de Rutas de Automóviles (PERA) modela la red vial terrestre entre las "
        "32 capitales departamentales de Colombia (27 conectadas por carretera y 5 insulares o sin conexión "
        "terrestre continua: San Andrés, Leticia, Inírida, Mitú y Puerto Carreño), permitiendo calcular y "
        "comparar tiempo estimado, distancia, consumo y costo de combustible, peajes reales por categoría "
        "y costo total del viaje."
    )
    doc.add_paragraph(
        "Arquitectura elegida: aplicación móvil Android en Flutter como producto principal (incluyendo "
        "mapa interactivo sin conexión, visualizador paso a paso de Dijkstra, dashboard estadístico único "
        "y gestión CRUD), respaldada por un backend FastAPI en Python encargado de la persistencia SQLite, "
        "las estadísticas descriptivas y la orquestación de datos, integrado mediante pybind11 con un motor "
        "de grafos en C++20 y acompañado de una consola C++ independiente autocontenida."
    )

    # Traceability table
    rows = [
        ("Rutas entre capitales de Colombia con datos reales",
         "32 capitales DANE DIVIPOLA + 12 empalmes viales, 112 aristas dirigidas, 258 pasos de peaje en 103 estaciones reales ANI e INVÍAS, más piloto forense OSM de 9.358 nodos en La Cordialidad."),
        ("Estructura de grafos y tres proyecciones",
         "Multigrafo dirigido con listas de adyacencia explícitas en C++20 y MinHeap binario propio. Una red canónica genera proyecciones por distancia, combustible y peajes, además de tiempo y costo total."),
        ("Programas en C++ y Python con iniciales",
         f"Parcial_3_{initials}.cpp (consola C++20 autocontenida) y Parcial_3_{initials}.py (backend FastAPI + puente pybind11 + estadísticas), además del proyecto Flutter completo."),
        ("Gestión CRUD (ingresar, editar, desactivar, eliminar)",
         "Operaciones completas sobre ciudades/nodos, tramos/rutas y peajes/tarifas con control de revisión optimista (HTTP 409) y protección contra borrado en cascada (R18). Nota sobre punto 5: la frase sobre grupos/investigadores/productos del enunciado se documenta como remanente ajeno al dominio vial y no se mezcla artificialmente en PERA."),
        ("Estadísticas descriptivas y Dashboard",
         "Resumen descriptivo nativo en consola C++ y dashboard único en Flutter (fl_chart) con histogramas de distancias y tarifas y diagramas de barras, alimentados directamente por el motor estadístico Python (/api/v1/statistics)."),
        ("Persistencia en archivo y modo vacío vs. cargado",
         "Archivo canónico pera_colombia_capitales_v1.json (schema_version 1.0) compartido entre backend Python y consola C++, con opción explícita de iniciar sin datos o cargar archivo."),
    ]
    tbl = doc.add_table(rows=1, cols=2)
    tbl.style = "Light Grid Accent 1"
    tbl.rows[0].cells[0].text = "Requisito del Parcial 3"
    tbl.rows[0].cells[1].text = "Implementación verificada en PERA"
    for req, impl in rows:
        row = tbl.add_row().cells
        row[0].text = req
        row[1].text = impl

    # Section 2: Data Structures & Algorithms
    doc.add_heading("2. Diseño de Estructuras de Datos y Estrategia Algorítmica", level=1)
    doc.add_paragraph(
        "• Multigrafo dirigido con listas de adyacencia (core_cpp/network_engine.h): cada nodo almacena su lista "
        "determinista de aristas salientes (AdjacencyNode{edge_index, to_node_index}) y entrantes, admitiendo "
        "corredores paralelos entre las mismas ciudades (por ejemplo, Cartagena ↔ Barranquilla por La Cordialidad "
        "y por Vía al Mar) y sentidos independientes.\n"
        "• Cola de prioridad MinHeap implementada manualmente (core_cpp/min_heap.h): montículo binario con "
        "operaciones O(log n) push/pop/sift_up/sift_down sin depender de std::priority_queue.\n"
        "• Autómata de prefijos Aho-Corasick para restricciones de giro: garantiza que secuencias de aristas "
        "prohibidas (como las 458 restricciones del piloto OSM) se respeten preservando el estado de llegada.\n"
        "• Validación previa del subgrafo relevante (BFS directo e inverso): impide declarar un mínimo global "
        "de costo o tiempo cuando faltan tarifas o existen reglas no aditivas en alternativas alcanzables "
        "(retorna insufficient_data o unsupported_cost_rule en lugar de asumir tarifa cero).\n"
        "• Aritmética monetaria entera exacta (core_cpp/fuel_cost.h): distancias en metros enteros, rendimiento "
        "en m/L y dinero en centavos de COP (int64_t) con redondeo mitad-hacia-arriba por arista sin punto flotante.\n"
        "• Modelo relacional SQLite (7 migraciones STRICT): separa evidencia cruda/observaciones (001–006) "
        "del espacio de trabajo editable con revisiones atómicas (007), asegurando sincronización RAM ↔ disco."
    )

    # Section 3: UML Diagrams
    doc.add_heading("3. Diagramas UML del Sistema", level=1)
    for title, key in [
        ("3.1 Diagrama de Casos de Uso (UML)", "use_case"),
        ("3.2 Diagrama de Secuencia (UML)", "sequence"),
        ("3.3 Diagrama de Estados (UML)", "state"),
    ]:
        doc.add_heading(title, level=2)
        doc.add_picture(str(uml_paths[key]), width=Inches(6.2))
        doc.paragraphs[-1].alignment = WD_ALIGN_PARAGRAPH.CENTER

    # Section 4: Real Data & Verification Results
    doc.add_heading("4. Fuentes Reales, Evidencia Visual y Verificación", level=1)
    doc.add_paragraph(
        "Fuentes oficiales capturadas y archivadas con hash SHA-256 (operación 100 % sin internet durante la "
        "sustentación): DANE DIVIPOLA (gdxc-w37w, 1.122 municipios), ANI DatosAbiertos capa 4 (125 estaciones) y "
        "tarifas (7gj8-j6i3, 1.228 filas), INVÍAS Peajes (68qj-5xux, 179 filas), resoluciones firmadas "
        "20263040027835 (Autopistas del Caribe) y 20263040017945 (suspensión Papiros), Circular CREG 371 de 2026 "
        "y geometrías viales OpenStreetMap / OSRM archivadas localmente."
    )
    doc.add_paragraph(
        "Ejemplo verificado en motor C++ y consola (Valledupar → Barranquilla · 12,5 km/L · $4.000/L · Cat. I):\n"
        "• Más corta / rápida / costo total (vía Bosconia–Ciénaga): 305,7 km · 4 h 12 min · 6 peajes ($64.400) · Total $162.215,04.\n"
        "• Menor costo en peajes (vía Riohacha–Santa Marta): 470,9 km · 6 h 27 min · 5 peajes ($56.200) · Total $206.892,48.\n"
        "• Cartagena ↔ Barranquilla auditado (La Cordialidad): 111,94 km ida ($61.721,44) y 112,12 km vuelta ($61.777,12), peajes Bayunca ($12.600) + Galapa ($13.300) = $25.900.\n"
        "• Bogotá → Leticia / San Andrés / Inírida / Mitú / Puerto Carreño: estado explícito no_route (sin inventar conexiones)."
    )

    # Embed real Android screenshots if present
    shots = [
        ("Pantalla de Rutas y Comparación Multi-Criterio (Android)", EVIDENCIA / "flutter_v2_rutas.png"),
        ("Visualizador de Grafo y Traza Dijkstra paso a paso (Android)", EVIDENCIA / "flutter_v2_grafo.png"),
        ("Dashboard Estadístico Único en Flutter con fl_chart (Android)", EVIDENCIA / "flutter_v2_dashboard.png"),
        ("Gestión CRUD, Sesión Vacía e Import/Export (Android)", EVIDENCIA / "flutter_v2_gestion.png"),
    ]
    embedded_any = False
    for caption, img_path in shots:
        if img_path.exists():
            embedded_any = True
            doc.add_heading(caption, level=2)
            doc.add_picture(str(img_path), width=Inches(2.8))
            doc.paragraphs[-1].alignment = WD_ALIGN_PARAGRAPH.CENTER
    if not embedded_any:
        for caption, img_path in [
            ("Evidencia piloto Android · Ida", EVIDENCIA / "flutter_piloto_gasto_ida.png"),
            ("Evidencia piloto Android · Vuelta", EVIDENCIA / "flutter_piloto_gasto_vuelta.png"),
        ]:
            if img_path.exists():
                doc.add_heading(caption, level=2)
                doc.add_picture(str(img_path), width=Inches(2.8))
                doc.paragraphs[-1].alignment = WD_ALIGN_PARAGRAPH.CENTER

    doc.save(str(target))
    return target


def build_identificacion(team: dict) -> Path:
    target = ENTREGA / "identificacion_estudiantes.txt"
    lines = [
        f"INSTITUCIÓN : {team['institucion']}",
        f"FACULTAD    : {team['facultad']}",
        f"PROGRAMA    : {team['programa']}",
        f"ASIGNATURA  : {team['asignatura']} — {team['evaluacion']} ({team['periodo']})",
        f"GRUPO       : {team['grupo'] or '[COMPLETAR NÚMERO DE GRUPO]'}",
        f"ASUNTO MAIL : Estructura de datos Parcial 3 Grupo {team['grupo'] or '#'} 2026-2",
        f"DESTINO     : {team['docente_correo']}",
        "",
        "INTEGRANTES:",
    ]
    for i, m in enumerate(team["integrantes"], 1):
        cid = m.get("identificacion") or "[COMPLETAR DOCUMENTO / CÓDIGO]"
        lines.append(f"  {i}. {m['nombre']} ({m['iniciales']}) — ID: {cid}")
    target.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return target


def build_video_script(team: dict) -> Path:
    initials = team["iniciales_archivos"]
    m1, m2, m3 = [m["nombre"] for m in team["integrantes"]]
    target = ENTREGA / "guion_video_10min.md"
    script = f"""# Guion de Video de Sustentación (10 minutos) — PERA

**Requisitos del enunciado:** duración ~10 minutos, identidad institucional **Universidad Popular del Cesar (UPC)** visible, **los 3 integrantes ({m1}, {m2}, {m3}) visibles en cámara durante todo el video**, carga en YouTube accesible para el docente (`adithperez@unicesar.edu.co`).

| Minuto | Responsable | Qué se muestra en pantalla | Puntos clave a explicar |
|---|---|---|---|
| **0:00 – 1:15** | {m1} | Portada institucional UPC + arquitectura general (`Flutter ↔ FastAPI ↔ C++20 ↔ SQLite`) | Presentación del equipo, objetivo de PERA, por qué Flutter es la interfaz principal, cómo Python gestiona datos/estadísticas y C++ ejecuta los grafos. |
| **1:15 – 3:00** | {m1} | Código `Parcial_3_{initials}.cpp` (`MinHeap`, `NetworkGraph`, `fuel_cost.h`) + ejecución en terminal | Mostrar la lista de adyacencia y el `MinHeap` manual; arrancar `pera_cli` en **modo vacío** y luego cargar `pera_colombia_capitales_v1.json`; enseñar el **resumen descriptivo en C++** y la ruta *Valledupar → Barranquilla*. |
| **3:00 – 4:45** | {m2} | App Android (pestaña **Rutas**) + **Piloto OSM La Cordialidad** | Probar *Valledupar → Barranquilla* mostrando que *Menos peajes* elige otra ruta real (vía Riohacha–Santa Marta, $56.200) frente a *Costo total* (vía Bosconia, $162.215,04); probar *Bogotá → Leticia* (`Sin ruta terrestre`) y abrir el modal **Piloto OSM** (9.358 nodos, 458 giros prohibidos, Bayunca + Galapa auditados). |
| **4:45 – 6:30** | {m2} | App Android (pestaña **Grafo**) | Reproducir la **traza paso a paso real de Dijkstra** generada en C++; luego pulsar **Cerrar tramo** sobre un corredor activo y mostrar el recálculo instantáneo en una nueva revisión. |
| **6:30 – 8:00** | {m3} | App Android (pestaña **Dashboard**) + `Parcial_3_{initials}.py` | Explicar que las estadísticas descriptivas (histogramas de distancias y tarifas, barras por departamento y corredores más costosos, conteos de nulos excluidos) se calculan en Python y se visualizan en el dashboard único de Flutter con `fl_chart`. Cambiar categoría `I → III`. |
| **8:00 – 9:20** | {m3} | App Android (pestaña **Gestión**) | Demostrar CRUD completo (editar tarifa de un peaje, intentar borrar una capital referenciada mostrando protección de integridad `409`, crear/desactivar tramo), **Exportar JSON**, **Iniciar vacío** y **reimportar con vista previa**. |
| **9:20 – 10:00** | Todos | Documento Word UML + resumen de pruebas (`CTest`, `66+` Python, `Flutter`) | Mostrar los diagramas UML (Casos de Uso, Secuencia, Estado), operación 100 % offline sin internet público y cierre institucional UPC. |
"""
    target.write_text(script, encoding="utf-8")
    return target


def main() -> None:
    ENTREGA.mkdir(parents=True, exist_ok=True)
    team = load_team()
    cpp_path = build_single_cpp(team)
    py_path = build_single_py(team)
    json_dst = ENTREGA / "pera_colombia_capitales_v1.json"
    shutil.copy2(ROOT / "data/releases/pera_colombia_capitales_v1.json", json_dst)
    uml_paths = render_uml_diagrams()
    docx_path = build_word_doc(team, uml_paths)
    id_path = build_identificacion(team)
    script_path = build_video_script(team)

    print("Paquete de entrega generado en:", ENTREGA)
    for p in (cpp_path, py_path, json_dst, docx_path, id_path, script_path):
        print(f"  - {p.name:48s} ({p.stat().st_size / 1024:6.1f} KB)")


if __name__ == "__main__":
    main()
