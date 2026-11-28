r"""
UNIVERSIDAD POPULAR DEL CESAR · INGENIERÍA DE SISTEMAS · ESTRUCTURA DE DATOS
PARCIAL 3 (2026-2) · PERA — Programa Estadístico de Rutas de Automóviles
Integrantes: Donaldo Noriega, William Peñaranda, Edinson Olivero

Programa ejecutable Python que coordina:
  1. Motor nativo C++20 (pybind11 · pera_routing.NetworkGraph + MinHeap + Dijkstra).
  2. Persistencia SQLite (7 migraciones STRICT) + importación/exportación JSON canónica.
  3. Estadísticas descriptivas reales (histogramas, barras, exclusión de nulos) servidas al
     dashboard único en Flutter.
  4. API REST FastAPI (http://127.0.0.1:8765) para la app móvil Android Flutter.

Ejecución desde la raíz del proyecto (C:/repos/pera_mobile):
  python entrega/Parcial_3_DN-WP-EO.py              # Menú interactivo (cargar datos o vacío)
  python entrega/Parcial_3_DN-WP-EO.py --serve      # Inicia el servidor FastAPI para Flutter
  python entrega/Parcial_3_DN-WP-EO.py --stats      # Imprime resumen estadístico descriptivo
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
    print("\n================ PERA · ESTADÍSTICAS DESCRIPTIVAS (PYTHON) ================")
    print(f"Dataset / Revisión        : {st['dataset_id']} (Rev. #{st['revision_number']})")
    print(f"Capitales activas         : {ns['active_capitals']} (conectadas: {ns['road_connected_capitals']}, sin vía: {ns['unconnected_capitals']})")
    print(f"Corredores / Aristas      : {ns['unique_corridors']} corredores ({ns['active_edges']} aristas dirigidas)")
    print(f"Estaciones de peaje       : {ns['unique_toll_stations']} únicas ({ns['total_toll_passages']} pasos)")
    print(f"Distancia por corredor    : min={ds['min']} km | media={ds['mean']} km | mediana={ds['median']} km | max={ds['max']} km (n={ds['count']}, null={ds['excluded_null']})")
    print(f"Tarifa peaje Cat. {category}       : min=${ts['min']} | media=${ts['mean']} | mediana=${ts['median']} | max=${ts['max']} (n={ts['count']}, null={ts['excluded_null']})")
    print("\nHistograma de distancias (km):")
    for b in ds["histogram"]:
        bar = "#" * b["count"]
        print(f"  {b['label']:>12s} km | {bar} ({b['count']})")
    print("\nTop departamentos por número de peajes:")
    for item in st["bars_tolls_by_department"]["items"][:8]:
        bar = "#" * item["count"]
        print(f"  {item['label']:<22s} | {bar} ({item['count']})")
    print("===========================================================================\n")


def serve_api(host: str, port: int, auto_load_default: bool) -> None:
    import uvicorn
    from backend.app.main import create_app

    app = create_app(auto_load_default=auto_load_default)
    print(f"Iniciando PERA FastAPI en http://{host}:{port} (motor C++20 + SQLite)")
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
            print(f"Exportado en {args.export}")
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
                f"  [{r['criterion']:<10s}] {r['status']:<7s} | {r['distance_m']/1000:6.1f} km | "
                f"peajes=${(r['toll_cost_cent'] or 0)/100:,.0f} | total=${(r['total_cost_cent'] or 0)/100:,.2f} | "
                f"{' -> '.join(r['node_names'])}"
            )


if __name__ == "__main__":
    main()
