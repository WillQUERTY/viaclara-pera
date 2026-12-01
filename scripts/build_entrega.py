"""Reproducible generator for the VíaClara / PERA Parcial 3 delivery package (entrega/).

Aligned 100% with the 3-tier production architecture (Flutter Android ↔ FastAPI Docker VPS
↔ C++20 pybind11 ↔ SQLite WAL). Re-run after updating equipo.json (e.g., student IDs,
YouTube URL, or repository URL):

    python -m scripts.build_entrega
"""
from __future__ import annotations

import json
import shutil
from pathlib import Path

from scripts.build_word_spec import build_word_specification
from scripts.render_uml_viaclara import render_all as render_uml_all

ROOT = Path(__file__).resolve().parents[1]
ENTREGA = ROOT / "entrega"
MUNICIPAL_DATASET = ROOT / "data/releases/pera_colombia_municipios_v2.json"


def load_team() -> dict:
    return json.loads((ROOT / "equipo.json").read_text(encoding="utf-8"))


def build_identificacion(team: dict) -> Path:
    grupo = team.get("grupo") or "[COMPLETAR NÚMERO DE GRUPO]"
    repo_url = team.get("repositorio_url") or "[COMPLETAR ENLACE GIT / ZIP]"
    yt_url = team.get("youtube_url") or "[COMPLETAR ENLACE YOUTUBE]"
    initials = team["iniciales_archivos"]
    target = ENTREGA / "identificacion_estudiantes.txt"

    member_blocks = []
    for i, m in enumerate(team["integrantes"], 1):
        cid = m.get("identificacion")
        rol = m.get("rol") or "Desarrollo integral del sistema"
        id_line = f"   Identificación / Código : {cid}\n" if cid else ""
        member_blocks.append(
            f"{i}. {m['nombre']} ({m['iniciales']})\n"
            f"{id_line}"
            f"   Rol en el proyecto      : {rol}"
        )

    text = (
        "================================================================================\n"
        f"{team['institucion'].upper()}\n"
        f"{team['facultad'].upper()} · PROGRAMA DE {team['programa'].upper()}\n"
        f"{team['asignatura'].upper()} — {team['evaluacion'].upper()} (PERÍODO {team['periodo']})\n"
        "================================================================================\n\n"
        f"PROYECTO    : {team.get('proyecto', 'VíaClara — PERA')}\n"
        f"GRUPO       : {grupo}\n"
        f"DOCENTE     : {team['docente_correo']}\n"
        f"ASUNTO MAIL : Estructura de datos Parcial 3 Grupo {grupo} {team['periodo']}\n"
        "FECHA LÍMITE: Martes 1 de diciembre de 2026 · 11:59 a. m.\n\n"
        "--------------------------------------------------------------------------------\n"
        f"INTEGRANTES DEL EQUIPO (Iniciales: {initials})\n"
        "--------------------------------------------------------------------------------\n"
        + "\n\n".join(member_blocks)
        + "\n\n"
        "--------------------------------------------------------------------------------\n"
        "ACCESO EN PRODUCCIÓN Y RECURSOS DEL PROYECTO\n"
        "--------------------------------------------------------------------------------\n"
        f"• API REST en producción (Docker VPS) : {team['api_produccion']}/api/v1/health\n"
        f"• Documentación interactiva Swagger   : {team['swagger_docs']}\n"
        f"• Repositorio de código fuente        : {repo_url}\n"
        f"• Video de sustentación YouTube (~10m): {yt_url}\n\n"
        "--------------------------------------------------------------------------------\n"
        "ARCHIVOS INCLUIDOS EN LA ENTREGA\n"
        "--------------------------------------------------------------------------------\n"
        "1. identificacion_estudiantes.txt\n"
        f"2. Especificacion_Tecnica_ViaClara_PERA_{initials}.docx\n"
        "3. pera_colombia_municipios_v2.json (331 destinos · 870 tramos · 135 peajes)\n"
        "4. ViaClara-v2.0.apk (app Android standalone en GitHub Release v2.0 conectada al VPS en producción)\n"
        "================================================================================\n"
    )
    target.write_text(text, encoding="utf-8")
    return target


def build_email_template(team: dict) -> Path:
    grupo = team.get("grupo") or "[COMPLETAR]"
    repo_url = team.get("repositorio_url") or "[PEGAR ENLACE DEL REPOSITORIO AQUÍ]"
    yt_url = team.get("youtube_url") or "[PEGAR ENLACE DE YOUTUBE AQUÍ]"
    initials = team["iniciales_archivos"]
    target = ENTREGA / "plantilla_correo_entrega.txt"

    members = "\n".join(
        f"- {m['nombre']} ({m['iniciales']})"
        + (f" — ID: {m['identificacion']}" if m.get("identificacion") else "")
        for m in team["integrantes"]
    )
    names_inline = ", ".join(m["nombre"] for m in team["integrantes"][:-1]) + f" y {team['integrantes'][-1]['nombre']}"

    text = f"""PARA   : {team['docente_correo']}
ASUNTO : Estructura de datos Parcial 3 Grupo {grupo} {team['periodo']}

Estimado profesor Adith Pérez,

Reciba un cordial saludo. Por medio del presente correo hacemos entrega formal del Parcial 3 de la asignatura Estructura de Datos (período {team['periodo']}), correspondiente al proyecto VíaClara — PERA (Programa Estadístico de Rutas de Automóviles en Colombia).

Integrantes del grupo ({initials}):
{members}

Resumen de nuestra solución arquitectónica:
Aprovechando la libertad creativa y de herramientas del parcial, construimos una arquitectura completa en tres capas integradas:
1. Motor de grafos nativo en C++20 (core_cpp/) con multigrafo dirigido por listas de adyacencia explícitas, cola de prioridad MinHeap manual, Dijkstra multi-criterio (distancia, tiempo, combustible, peajes y costo total), autómata Aho-Corasick de restricciones de giro y aritmética monetaria entera exacta (int64), integrado directamente con Python vía pybind11.
2. Backend modular en Python / FastAPI (backend/app/ + storage/) con persistencia en SQLite (7 migraciones STRICT), analítica descriptiva real y despliegue productivo en contenedor Docker accesible públicamente en:
   - Estado del servicio : {team['api_produccion']}/api/v1/health
   - Documentación API   : {team['swagger_docs']}
3. Aplicación móvil Android en Flutter (VíaClara) conectada a la API en producción, cubriendo 331 destinos reales de Colombia (32 capitales + 299 municipios, incluyendo los 25 municipios del Cesar), 870 tramos dirigidos y 135 estaciones reales de peaje ANI/INVÍAS, además de un Modo Técnico (PERA · Parcial 3) dentro de Ajustes que expone el reproductor paso a paso de Dijkstra, el Piloto Forense OSM La Cordialidad (9.358 nodos) y el inicio en sesión vacía sin datos precargados.

Enlaces de revisión:
- Video de sustentación en YouTube (~10 min): {yt_url}
- Repositorio del proyecto: {repo_url}
- Descarga directa APK Android (GitHub Release v2.0): {repo_url}/releases/tag/v2.0-viaclara-produccion

Archivos adjuntos:
1. identificacion_estudiantes.txt
2. Especificacion_Tecnica_ViaClara_PERA_{initials}.docx
3. pera_colombia_municipios_v2.json (persistencia de datos reales utilizados)

(El instalador Android ViaClara-v2.0.apk de 53,6 MB está disponible para descarga directa en el enlace de GitHub Release v2.0 arriba indicado.)

Quedamos atentos a sus comentarios.

Atentamente,
{names_inline}
Programa de Ingeniería de Sistemas — Universidad Popular del Cesar
"""
    target.write_text(text, encoding="utf-8")
    return target


def main() -> None:
    ENTREGA.mkdir(parents=True, exist_ok=True)
    team = load_team()

    # 1. Sync canonical municipal dataset (331 destinations)
    json_dst = ENTREGA / MUNICIPAL_DATASET.name
    shutil.copy2(MUNICIPAL_DATASET, json_dst)

    # 2. Render all 5 UML & Architecture diagrams (220 DPI)
    uml_paths = render_uml_all()

    # 3. Build complete technical specification Word document
    docx_path = build_word_specification(team)

    # 4. Regenerate team identification & ready-to-send email template
    id_path = build_identificacion(team)
    mail_path = build_email_template(team)

    print("Paquete de entrega VíaClara / PERA generado en:", ENTREGA)
    print(f"  Diagramas UML ({len(uml_paths)}): docs/uml/")
    for p in (id_path, mail_path, json_dst, docx_path, ENTREGA / "guion_video_10min.md"):
        if p.exists():
            print(f"  - {p.name:54s} ({p.stat().st_size / 1024:7.1f} KB)")


if __name__ == "__main__":
    main()
