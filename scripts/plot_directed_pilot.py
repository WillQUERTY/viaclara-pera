"""Render archived experimental routes and the earlier independent model contrast."""
import hashlib
import json
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.collections import LineCollection

ROOT = Path(__file__).resolve().parents[1]
DIRECTED = ROOT / "data/validation/pilot_caribe_2026-11-27/directed"
REFERENCE = ROOT / "data/raw/routing_reference_20261127T235123443265Z"


def main():
    report = json.loads((DIRECTED / "report.json").read_text(encoding="utf-8"))
    routes = json.loads((DIRECTED / "routes.geojson").read_text(encoding="utf-8"))["features"]
    manifest = json.loads((REFERENCE / "manifest.json").read_text(encoding="utf-8"))
    raw = json.loads((ROOT / report["source_capture"]).read_text(encoding="utf-8"))
    nodes = {e["id"]: e for e in raw["elements"] if e["type"] == "node"}
    lines = []
    for e in raw["elements"]:
        if e["type"] == "way" and e.get("tags", {}).get("ref") in {"90", "90A", "90A-01"}:
            lines.append([(nodes[n]["lon"], nodes[n]["lat"]) for n in e["nodes"]])
    plt.rcParams.update({"font.family": "DejaVu Sans", "font.size": 10})
    fig, axes = plt.subplots(1, 2, figsize=(13, 8.5))
    fig.patch.set_facecolor("#f5f7fa")
    comparisons = []
    titles = ["Cartagena → área de Barranquilla", "Área de Barranquilla → Cartagena"]
    for i, (ax, feature, route, name) in enumerate(zip(axes, routes, report["routes"],
                                                     ["cordialidad_forward", "cordialidad_reverse"])):
        evidence = next(e for e in manifest["evidence"] if e["id"] == name)
        payload = (ROOT / evidence["path"]).read_bytes()
        if hashlib.sha256(payload).hexdigest() != evidence["sha256"]:
            raise ValueError("External contrast archive changed")
        reference = json.loads(payload)
        ref_route = reference["routes"][0]
        coords = feature["geometry"]["coordinates"]
        contrast = ref_route["geometry"]["coordinates"]
        ax.set_facecolor("white")
        ax.add_collection(LineCollection(lines, colors="#c9d1db", linewidths=.45, alpha=.65))
        ax.plot(*zip(*contrast), color="#d88628", lw=2.2, ls="--",
                label=f"OSRM · perfil rápido: {ref_route['distance']/1000:.2f} km", zorder=3)
        ax.plot(*zip(*coords), color="#126878", lw=2,
                label=f"PERA · menor distancia: {route['distance_m']/1000:.2f} km", zorder=4)
        for key in ["cartagena", "barranquilla"]:
            x, y = report["anchors"][key]["coordinate"]
            ax.scatter([x],[y], s=40, c="#132d41", edgecolors="white", zorder=6)
            ax.annotate("Acceso Cartagena" if key == "cartagena" else "Acceso área\nBarranquilla",
                        (x, y), xytext=(8, -16) if key == "cartagena" else (-8, 10), textcoords="offset points",
                        fontsize=9, color="#132d41", ha="left" if key == "cartagena" else "right")
        for barrier in route["source_toll_barriers"]:
            x,y = barrier["coordinate"]
            ax.scatter([x],[y], marker="s", s=30, color="#903f5b", zorder=6)
            ax.annotate((barrier["source_name"] or "Caseta OSM").replace("Peaje ", "") + " (OSM)",
                        (x,y), xytext=(-8,10), textcoords="offset points",
                        fontsize=8, ha="right", color="#903f5b")
        all_points = coords + contrast
        ax.set_xlim(min(c[0] for c in all_points)-.07, max(c[0] for c in all_points)+.06)
        ax.set_ylim(min(c[1] for c in all_points)-.05, max(c[1] for c in all_points)+.05)
        ax.set_aspect(1/0.982)
        ax.grid(alpha=.2)
        ax.set_xlabel("Longitud WGS84")
        ax.set_ylabel("Latitud WGS84")
        ax.set_title(titles[i], fontsize=12, fontweight="bold", pad=12)
        ax.legend(loc="lower right", fontsize=9, framealpha=.95)
        comparisons.append({"origin": route["origin"], "destination": route["destination"],
                            "native_distance_m": route["distance_m"], "external_distance_m": ref_route["distance"],
                            "difference_m": round(route["distance_m"]-ref_route["distance"],3),
                            "absolute_relative_difference_percent": round(abs(route["distance_m"]-ref_route["distance"])/ref_route["distance"]*100,4),
                            "external_source_sha256": evidence["sha256"], "external_source_data_version": reference.get("data_version"),
                            "native_objective": "shortest_distance_in_admitted_graph",
                            "external_objective": "OSRM route service: fastest/profile weighting",
                            "external_weight_name": ref_route.get("weight_name"),
                            "comparison_is_same_objective": False,
                            "result": "different_objectives_no_distance_equality_expected",
                            "limits": "Not an independent validation of shortest distance. External network version absent; endpoints are nearby source nodes, not identical coordinates.",
                            "service_documentation": "https://project-osrm.org/docs/v5.24.0/api/#route-service"})
    fig.suptitle("PERA · primer ensayo de rutas dirigidas", fontsize=19, fontweight="bold", color="#132d41", y=.97)
    fig.text(.5,.925, "SQLite → snapshot → Dijkstra C++ · accesos de diagnóstico comunes a ida y regreso",
             ha="center", fontsize=11, color="#475569")
    fig.text(.5,.055,"Experimento de distancia. Peajes, tiempos y permisos pendientes de revisión. No apto para navegación.",
             ha="center", fontsize=10, color="#903f5b")
    fig.text(.5,.025,"Datos: © OpenStreetMap contributors, ODbL 1.0 · red capturada " + report["source_data_timestamp"]
             + "\nContraste externo archivado, sin versión de red declarada · trazados sin mapa base",
             ha="center", fontsize=8, color="#475569")
    fig.subplots_adjust(left=.07,right=.98,top=.87,bottom=.12,wspace=.22)
    fig.savefig(DIRECTED / "mapa_comparacion.png", dpi=150, facecolor=fig.get_facecolor())
    plt.close(fig)
    (DIRECTED / "external_comparison.json").write_text(json.dumps({
        "independent_shortest_distance_validation": "not_established_by_a_fastest_route_reference",
        "comparisons": comparisons}, indent=2)+"\n", encoding="utf-8")
    print(json.dumps({"map":str(DIRECTED / "mapa_comparacion.png"),"comparisons": comparisons}, indent=2))


if __name__ == "__main__":
    main()
