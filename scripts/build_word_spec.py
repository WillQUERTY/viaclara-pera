"""Generate the complete, publication-grade Technical Specification Word document (.docx)
for VíaClara / PERA (Parcial 3 — Estructura de Datos — Universidad Popular del Cesar).

Output: entrega/Especificacion_Tecnica_ViaClara_PERA_<INICIALES>.docx

Run with: python -m scripts.build_word_spec
"""
from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path

from docx import Document
from docx.enum.table import WD_TABLE_ALIGNMENT, WD_ALIGN_VERTICAL
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement, parse_xml
from docx.oxml.ns import nsdecls, qn
from docx.shared import Inches, Pt, RGBColor

ROOT = Path(__file__).resolve().parents[1]
ENTREGA = ROOT / "entrega"
UML_DIR = ROOT / "docs/uml"
EVIDENCIA = ROOT / "docs/evidencia"
LOGO_PATH = ROOT / "app_flutter/assets/viaclara_logo.png"

# VíaClara · Esmeralda & Ámbar Colombia visual system
HEX_INK = "10322F"
HEX_TEAL = "08736C"
HEX_TEAL_SOFT = "E3F2F0"
HEX_AMBER = "B45318"
HEX_AMBER_SOFT = "FAF0E4"
HEX_ROW_ALT = "F4F7F5"
HEX_BORDER = "C7D6D1"

RGB_INK = RGBColor(0x10, 0x32, 0x2F)
RGB_TEAL = RGBColor(0x08, 0x73, 0x6C)
RGB_AMBER = RGBColor(0xB4, 0x53, 0x18)
RGB_MUTED = RGBColor(0x5A, 0x6F, 0x6A)
RGB_WHITE = RGBColor(0xFF, 0xFF, 0xFF)


def load_team() -> dict:
    return json.loads((ROOT / "equipo.json").read_text(encoding="utf-8"))


# ---- OOXML styling helpers ----

def _set_cell_bg(cell, hex_color: str) -> None:
    tcPr = cell._tc.get_or_add_tcPr()
    shd = parse_xml(f'<w:shd {nsdecls("w")} w:fill="{hex_color}"/>')
    tcPr.append(shd)


def _set_cell_margins(cell, top=80, bottom=80, left=120, right=120) -> None:
    tcPr = cell._tc.get_or_add_tcPr()
    tcMar = OxmlElement("w:tcMar")
    for side, val in (("top", top), ("bottom", bottom), ("left", left), ("right", right)):
        node = OxmlElement(f"w:{side}")
        node.set(qn("w:w"), str(val))
        node.set(qn("w:type"), "dxa")
        tcMar.append(node)
    tcPr.append(tcMar)


def _set_table_borders(table, border_hex: str = HEX_BORDER) -> None:
    tblPr = table._tbl.tblPr
    borders = parse_xml(
        f'<w:tblBorders {nsdecls("w")}>'
        f'  <w:top w:val="single" w:sz="6" w:space="0" w:color="{border_hex}"/>'
        f'  <w:bottom w:val="single" w:sz="6" w:space="0" w:color="{border_hex}"/>'
        f'  <w:left w:val="none"/>'
        f'  <w:right w:val="none"/>'
        f'  <w:insideH w:val="single" w:sz="4" w:space="0" w:color="{border_hex}"/>'
        f'  <w:insideV w:val="single" w:sz="4" w:space="0" w:color="E1EAE7"/>'
        f'</w:tblBorders>'
    )
    tblPr.append(borders)


def _set_borderless_table(table) -> None:
    tblPr = table._tbl.tblPr
    borders = parse_xml(
        f'<w:tblBorders {nsdecls("w")}>'
        f'  <w:top w:val="none"/><w:bottom w:val="none"/>'
        f'  <w:left w:val="none"/><w:right w:val="none"/>'
        f'  <w:insideH w:val="none"/><w:insideV w:val="none"/>'
        f'</w:tblBorders>'
    )
    tblPr.append(borders)


def _repeat_header_row(row) -> None:
    trPr = row._tr.get_or_add_trPr()
    trPr.append(OxmlElement("w:tblHeader"))


def _prevent_row_split(row) -> None:
    trPr = row._tr.get_or_add_trPr()
    trPr.append(OxmlElement("w:cantSplit"))


def _add_page_number_field(paragraph) -> None:
    for part in ("Página ", "PAGE", " de ", "NUMPAGES"):
        if part in ("PAGE", "NUMPAGES"):
            r = paragraph.add_run()
            r.font.size = Pt(8.5)
            r.font.color.rgb = RGB_MUTED
            fldChar1 = parse_xml(r'<w:fldChar %s w:fldCharType="begin"/>' % nsdecls("w"))
            instr = parse_xml(rf'<w:instrText {nsdecls("w")} xml:space="preserve"> {part} </w:instrText>')
            fldChar2 = parse_xml(r'<w:fldChar %s w:fldCharType="separate"/>' % nsdecls("w"))
            fldChar3 = parse_xml(r'<w:fldChar %s w:fldCharType="end"/>' % nsdecls("w"))
            r._r.extend([fldChar1, instr, fldChar2, fldChar3])
        else:
            r = paragraph.add_run(part)
            r.font.size = Pt(8.5)
            r.font.color.rgb = RGB_MUTED


def _add_h1(doc: Document, text: str) -> None:
    p = doc.add_paragraph()
    p.style = doc.styles["Heading 1"]
    p.paragraph_format.space_before = Pt(14)
    p.paragraph_format.space_after = Pt(6)
    p.paragraph_format.keep_with_next = True
    r = p.add_run(text)
    r.font.name = "Calibri"
    r.font.size = Pt(15)
    r.font.bold = True
    r.font.color.rgb = RGB_INK
    # Subtle teal bottom border under H1
    pPr = p._p.get_or_add_pPr()
    pBdr = parse_xml(
        f'<w:pBdr {nsdecls("w")}>'
        f'  <w:bottom w:val="single" w:sz="10" w:space="4" w:color="{HEX_TEAL}"/>'
        f'</w:pBdr>'
    )
    pPr.append(pBdr)


def _add_h2(doc: Document, text: str) -> None:
    p = doc.add_paragraph()
    p.style = doc.styles["Heading 2"]
    p.paragraph_format.space_before = Pt(11)
    p.paragraph_format.space_after = Pt(4)
    p.paragraph_format.keep_with_next = True
    r = p.add_run(text)
    r.font.name = "Calibri"
    r.font.size = Pt(12)
    r.font.bold = True
    r.font.color.rgb = RGB_TEAL


def _add_body(
    doc: Document,
    text: str,
    *,
    bold_prefix: str | None = None,
    space_after: float = 5.0,
    keep_with_next: bool = False,
) -> None:
    p = doc.add_paragraph()
    p.paragraph_format.space_before = Pt(0)
    p.paragraph_format.space_after = Pt(space_after)
    p.paragraph_format.line_spacing = 1.15
    p.paragraph_format.keep_with_next = keep_with_next
    if bold_prefix:
        rb = p.add_run(bold_prefix)
        rb.bold = True
        rb.font.color.rgb = RGB_INK
    r = p.add_run(text)
    r.font.color.rgb = RGBColor(0x1E, 0x2E, 0x2C)


def _add_bullet(doc: Document, bold_lead: str, text: str) -> None:
    p = doc.add_paragraph(style="List Bullet")
    p.paragraph_format.space_before = Pt(1)
    p.paragraph_format.space_after = Pt(3)
    p.paragraph_format.line_spacing = 1.12
    rb = p.add_run(bold_lead)
    rb.bold = True
    rb.font.color.rgb = RGB_INK
    r = p.add_run(text)
    r.font.color.rgb = RGBColor(0x1E, 0x2E, 0x2C)


def _add_callout(doc: Document, title: str, body: str, *, amber: bool = False) -> None:
    tbl = doc.add_table(rows=1, cols=1)
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    tbl.autofit = False
    tbl.columns[0].width = Inches(6.5)
    cell = tbl.cell(0, 0)
    cell.width = Inches(6.5)
    bg = HEX_AMBER_SOFT if amber else HEX_TEAL_SOFT
    accent = HEX_AMBER if amber else HEX_TEAL
    _set_cell_bg(cell, bg)
    _set_cell_margins(cell, top=110, bottom=110, left=160, right=140)
    tcPr = cell._tc.get_or_add_tcPr()
    tcPr.append(
        parse_xml(
            f'<w:tcBorders {nsdecls("w")}>'
            f'  <w:left w:val="single" w:sz="24" w:space="0" w:color="{accent}"/>'
            f'  <w:top w:val="none"/><w:right w:val="none"/><w:bottom w:val="none"/>'
            f'</w:tcBorders>'
        )
    )
    _prevent_row_split(tbl.rows[0])
    p = cell.paragraphs[0]
    p.paragraph_format.space_after = Pt(3)
    rt = p.add_run(title)
    rt.bold = True
    rt.font.size = Pt(10)
    rt.font.color.rgb = RGB_AMBER if amber else RGB_TEAL

    p2 = cell.add_paragraph()
    p2.paragraph_format.space_after = Pt(0)
    p2.paragraph_format.line_spacing = 1.13
    rb = p2.add_run(body)
    rb.font.size = Pt(9.5)
    rb.font.color.rgb = RGB_INK

    sp = doc.add_paragraph()
    sp.paragraph_format.space_after = Pt(3)


def _add_styled_table(
    doc: Document,
    headers: list[str],
    rows: list[tuple[str, ...]],
    col_widths: list[float],
    *,
    font_size: float = 9.0,
) -> None:
    tbl = doc.add_table(rows=1 + len(rows), cols=len(headers))
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    tbl.autofit = False
    _set_table_borders(tbl)

    # Header row
    hdr_row = tbl.rows[0]
    _repeat_header_row(hdr_row)
    _prevent_row_split(hdr_row)
    for i, htext in enumerate(headers):
        cell = hdr_row.cells[i]
        cell.width = Inches(col_widths[i])
        cell.vertical_alignment = WD_ALIGN_VERTICAL.CENTER
        _set_cell_bg(cell, HEX_INK)
        _set_cell_margins(cell, top=90, bottom=90, left=100, right=100)
        p = cell.paragraphs[0]
        p.paragraph_format.space_after = Pt(0)
        p.paragraph_format.keep_with_next = True
        r = p.add_run(htext)
        r.bold = True
        r.font.size = Pt(font_size)
        r.font.color.rgb = RGB_WHITE

    # Body rows
    for r_idx, rdata in enumerate(rows):
        row = tbl.rows[r_idx + 1]
        _prevent_row_split(row)
        bg = HEX_ROW_ALT if r_idx % 2 == 1 else "FFFFFF"
        for c_idx, val in enumerate(rdata):
            cell = row.cells[c_idx]
            cell.width = Inches(col_widths[c_idx])
            cell.vertical_alignment = WD_ALIGN_VERTICAL.TOP
            _set_cell_bg(cell, bg)
            _set_cell_margins(cell, top=75, bottom=75, left=100, right=100)
            p = cell.paragraphs[0]
            p.paragraph_format.space_after = Pt(0)
            p.paragraph_format.line_spacing = 1.12
            r = p.add_run(val)
            r.font.size = Pt(font_size)
            if c_idx == 0:
                r.bold = True
                r.font.color.rgb = RGB_INK
            else:
                r.font.color.rgb = RGBColor(0x22, 0x33, 0x31)

    sp = doc.add_paragraph()
    sp.paragraph_format.space_after = Pt(4)


def _add_code_block(doc: Document, code: str) -> None:
    tbl = doc.add_table(rows=1, cols=1)
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    tbl.autofit = False
    cell = tbl.cell(0, 0)
    cell.width = Inches(6.5)
    _set_cell_bg(cell, "F2F5F3")
    _set_cell_margins(cell, top=90, bottom=90, left=130, right=130)
    tcPr = cell._tc.get_or_add_tcPr()
    tcPr.append(
        parse_xml(
            f'<w:tcBorders {nsdecls("w")}>'
            f'  <w:top w:val="single" w:sz="4" w:color="{HEX_BORDER}"/>'
            f'  <w:bottom w:val="single" w:sz="4" w:color="{HEX_BORDER}"/>'
            f'  <w:left w:val="single" w:sz="16" w:color="{HEX_INK}"/>'
            f'  <w:right w:val="single" w:sz="4" w:color="{HEX_BORDER}"/>'
            f'</w:tcBorders>'
        )
    )
    _prevent_row_split(tbl.rows[0])
    p = cell.paragraphs[0]
    p.paragraph_format.space_after = Pt(0)
    p.paragraph_format.line_spacing = 1.08
    r = p.add_run(code.strip("\n"))
    r.font.name = "Consolas"
    r.font.size = Pt(8.5)
    r.font.color.rgb = RGB_INK

    sp = doc.add_paragraph()
    sp.paragraph_format.space_after = Pt(3)


def _add_figure(doc: Document, img_path: Path, caption: str, width_in: float = 6.35) -> None:
    if not img_path.exists():
        _add_body(doc, f"[Imagen no encontrada: {img_path.name}]")
        return
    p_img = doc.add_paragraph()
    p_img.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p_img.paragraph_format.space_before = Pt(4)
    p_img.paragraph_format.space_after = Pt(3)
    p_img.paragraph_format.keep_with_next = True
    p_img.add_run().add_picture(str(img_path), width=Inches(width_in))

    p_cap = doc.add_paragraph()
    p_cap.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p_cap.paragraph_format.space_after = Pt(8)
    rc = p_cap.add_run(caption)
    rc.italic = True
    rc.font.size = Pt(8.8)
    rc.font.color.rgb = RGB_MUTED


def _add_screenshot_pair(
    doc: Document,
    left_path: Path,
    left_cap: str,
    right_path: Path,
    right_cap: str,
) -> None:
    tbl = doc.add_table(rows=2, cols=2)
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    tbl.autofit = False
    _set_borderless_table(tbl)
    _prevent_row_split(tbl.rows[0])
    _prevent_row_split(tbl.rows[1])

    for col_idx, (path, cap) in enumerate(((left_path, left_cap), (right_path, right_cap))):
        c_img = tbl.cell(0, col_idx)
        c_img.width = Inches(3.2)
        _set_cell_margins(c_img, top=40, bottom=40, left=60, right=60)
        p = c_img.paragraphs[0]
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_after = Pt(0)
        if path.exists():
            p.add_run().add_picture(str(path), width=Inches(2.55))

        c_cap = tbl.cell(1, col_idx)
        c_cap.width = Inches(3.2)
        _set_cell_margins(c_cap, top=20, bottom=80, left=60, right=60)
        pc = c_cap.paragraphs[0]
        pc.alignment = WD_ALIGN_PARAGRAPH.CENTER
        pc.paragraph_format.space_after = Pt(0)
        rc = pc.add_run(cap)
        rc.italic = True
        rc.font.size = Pt(8.5)
        rc.font.color.rgb = RGB_MUTED

    sp = doc.add_paragraph()
    sp.paragraph_format.space_after = Pt(4)


def build_word_specification(team: dict | None = None) -> Path:
    team = team or load_team()
    initials = team["iniciales_archivos"]
    grupo = team.get("grupo") or "[COMPLETAR]"
    ENTREGA.mkdir(parents=True, exist_ok=True)
    target = ENTREGA / f"Especificacion_Tecnica_ViaClara_PERA_{initials}.docx"

    doc = Document()

    # Page layout: US Letter, 0.9" left/right, 0.85" top/bottom
    section = doc.sections[0]
    section.page_width = Inches(8.5)
    section.page_height = Inches(11.0)
    section.left_margin = Inches(0.95)
    section.right_margin = Inches(0.95)
    section.top_margin = Inches(0.85)
    section.bottom_margin = Inches(0.85)
    section.different_first_page_header_footer = True

    # Normal style defaults
    normal = doc.styles["Normal"]
    normal.font.name = "Calibri"
    normal.font.size = Pt(10.0)
    normal.font.color.rgb = RGBColor(0x1E, 0x2E, 0x2C)

    # Running Header & Footer (pages 2+)
    hdr = section.header
    hp = hdr.paragraphs[0]
    hp.alignment = WD_ALIGN_PARAGRAPH.RIGHT
    hr = hp.add_run(
        f"VíaClara · PERA — Especificación Técnica  |  UPC · Estructura de Datos · Grupo {grupo} ({team['periodo']})"
    )
    hr.font.size = Pt(8.5)
    hr.font.color.rgb = RGB_MUTED

    ftr = section.footer
    fp = ftr.paragraphs[0]
    fp.alignment = WD_ALIGN_PARAGRAPH.CENTER
    fr = fp.add_run("Donaldo Noriega · William Peñaranda · Edinson Olivero   |   ")
    fr.font.size = Pt(8.5)
    fr.font.color.rgb = RGB_MUTED
    _add_page_number_field(fp)

    # =========================================================================
    # PORTADA INSTITUCIONAL UPC
    # =========================================================================
    p_upc = doc.add_paragraph()
    p_upc.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p_upc.paragraph_format.space_before = Pt(10)
    p_upc.paragraph_format.space_after = Pt(14)
    r_upc = p_upc.add_run(
        f"{team['institucion'].upper()}\n"
        f"{team['facultad'].upper()}\n"
        f"PROGRAMA DE {team['programa'].upper()}"
    )
    r_upc.bold = True
    r_upc.font.size = Pt(12.5)
    r_upc.font.color.rgb = RGB_INK

    if LOGO_PATH.exists():
        p_logo = doc.add_paragraph()
        p_logo.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p_logo.paragraph_format.space_after = Pt(10)
        p_logo.add_run().add_picture(str(LOGO_PATH), width=Inches(1.15))

    p_brand = doc.add_paragraph()
    p_brand.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p_brand.paragraph_format.space_after = Pt(4)
    r_brand = p_brand.add_run("VíaClara — PERA")
    r_brand.bold = True
    r_brand.font.size = Pt(24)
    r_brand.font.color.rgb = RGB_TEAL

    p_sub = doc.add_paragraph()
    p_sub.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p_sub.paragraph_format.space_after = Pt(18)
    r_sub = p_sub.add_run(
        "Programa Estadístico de Rutas de Automóviles en Colombia\n"
        "Documento de Especificación Técnica, Diseño de Estructuras de Datos,\n"
        "Arquitectura en Producción y Diagramas UML"
    )
    r_sub.italic = True
    r_sub.font.size = Pt(12)
    r_sub.font.color.rgb = RGB_INK

    # Institutional metadata card table
    members_lines = "\n".join(
        f"• {m['nombre']} ({m['iniciales']})"
        + (f" — ID: {m['identificacion']}" if m.get("identificacion") else "")
        for m in team["integrantes"]
    )
    _add_styled_table(
        doc,
        ["Campo", "Detalle del Proyecto"],
        [
            ("Asignatura y Evaluación", f"{team['asignatura']} · {team['evaluacion']} (Período {team['periodo']})"),
            ("Grupo", f"Grupo {grupo}  ·  Asunto de entrega: Estructura de datos Parcial 3 Grupo {grupo} 2026-2"),
            ("Integrantes (DN-WP-EO)", members_lines),
            ("Docente", team["docente_correo"]),
            ("Cobertura Vial Real", "331 destinos en 33 departamentos (32 capitales + 299 municipios, 25/25 Cesar) · 870 aristas dirigidas · 135 estaciones reales de peaje ANI/INVÍAS + Piloto OSM La Cordialidad (9.358 nodos)"),
            ("API en Producción (VPS)", f"{team['api_produccion']}  |  Swagger UI: {team['swagger_docs']}"),
            ("Repositorio y Video", f"GitHub: {team.get('repositorio_url') or '[COMPLETAR]'}\nYouTube: {team.get('youtube_url') or '[COMPLETAR]'}"),
            ("Versión y Fecha", f"v2.0 (Producción VíaClara + Docker VPS) · {datetime.now().strftime('%d/%m/%Y')}"),
        ],
        [2.05, 4.45],
        font_size=9.2,
    )

    doc.add_page_break()

    # =========================================================================
    # SECCIÓN 1: RESUMEN EJECUTIVO Y LIBERTADES ARQUITECTÓNICAS
    # =========================================================================
    _add_h1(doc, "1. Resumen Ejecutivo, Control Documental y Decisiones Arquitectónicas")
    _add_body(
        doc,
        "VíaClara (implementación de producto del Programa Estadístico de Rutas de Automóviles — PERA) es un "
        "sistema integral de ingeniería para modelar, optimizar, analizar y gestionar la red vial terrestre "
        "real de Colombia. A partir de una red canónica verificada de 331 localidades en los 33 departamentos "
        "(32 capitales departamentales y 299 municipios intermedios, incluyendo los 25 municipios del Cesar), "
        "870 tramos dirigidos con geometría real OSRM y 135 estaciones oficiales de peaje ANI/INVÍAS, el sistema "
        "calcula y compara rutas óptimas según cinco criterios independientes (distancia, tiempo estimado, "
        "consumo de gasolina, costo de peajes y costo total del viaje) con aritmética monetaria entera exacta.",
    )

    _add_h2(doc, "1.1 Justificación de Libertades Arquitectónicas frente al Enunciado")
    _add_callout(
        doc,
        "Decisión Arquitectónica Principal (Integración Real en 3 Capas en Producción)",
        "Aprovechando la libertad creativa y de herramientas otorgada por el enunciado del Parcial 3, el equipo "
        "decidió trascender el enfoque de dos scripts de consola aislados y construir una plataforma real "
        "cliente-servidor de grado comercial donde C++20, Python y Flutter cumplen cada uno su responsabilidad "
        "natural sin duplicar lógica ni sacrificar rigor académico:\n"
        "• Motor Nativo C++20 (core_cpp/ compilado con CMake e integrado vía pybind11): posee las estructuras de "
        "datos fundamentales (multigrafo dirigido por listas de adyacencia explícitas, cola de prioridad MinHeap "
        "binaria manual, autómata Aho-Corasick de restricciones de giro, filtro BFS, Dijkstra multi-criterio y "
        "aritmética entera int64 de combustible). Ningún servicio Python reemplaza a C++ en el enrutamiento.\n"
        "• Backend Modular Python / FastAPI + SQLite (backend/app/, storage/): orquesta la validación DTO "
        "(Pydantic), el CRUD transaccional con control optimista (HTTP 409), la persistencia en SQLite (7 "
        "migraciones STRICT en modo WAL), la importación/exportación JSON canónica y el motor de estadísticas "
        "descriptivas (/api/v1/statistics), todo desplegado en un contenedor Docker aislado (155.133.22.12:8765).\n"
        "• Producto Móvil Android en Flutter (VíaClara): consume en vivo la API del VPS desde cualquier red "
        "Wi-Fi o 4G/5G (sin depender de depuración USB), presentando un mapa vial real interactivo (Esri World "
        "Street Map con respaldo vectorial Offline en 1 toque), simulador de cierres y desvíos viales, Dashboard "
        "estadístico de peajes (fl_chart alimentado por Python) y un Modo Técnico (PERA · Parcial 3) discreto "
        "en Ajustes que expone el reproductor paso a paso de Dijkstra, el Piloto Forense OSM La Cordialidad "
        "(9.358 nodos) y el inicio en sesión vacía sin datos precargados.",
        amber=False,
    )

    _add_h2(doc, "1.2 Control de Versiones del Sistema")
    _add_styled_table(
        doc,
        ["Versión", "Hito / Tag Git", "Resumen de Evolución Verificada"],
        [
            ("v0.1 – v0.9", "Piloto Forense Caribe", "Auditoría de fuentes DANE/ANI/INVÍAS/CREG, base SQLite (migraciones 001–006) y grafo dirigido OSM de La Cordialidad (9.358 nodos, 16.533 aristas, 458 restricciones de giro)."),
            ("v1.0", "v1.0-parcial3-estable (main)", "Motor multi-criterio C++20 con MinHeap manual, red de 32 capitales (112 aristas, 103 peajes), CRUD FastAPI, migración 007 y corrección definitiva de ciclo de vida en modales Flutter."),
            ("v1.5", "feat/red-municipal-colombia", "Expansión nacional a 331 localidades (32 capitales + 299 municipios, 25/25 Cesar), 870 aristas OSRM, 135 peajes oficiales y refactorización a Flutter Feature-First + FastAPI/storage modular."),
            ("v2.0 (Actual)", "Producción VíaClara + Docker VPS", "Rediseño comercial VíaClara con identidad propia, mapa Esri en vivo + Offline, trazados OSRM de calle (~6,5 m; 146.962 vértices), Modo Técnico PERA, Docker VPS en 155.133.22.12:8765 (~100 MB RAM) y APK Release."),
        ],
        [1.05, 1.75, 3.70],
        font_size=8.8,
    )

    # =========================================================================
    # SECCIÓN 2: ESPECIFICACIÓN DE REQUISITOS (SRS — IEEE 830)
    # =========================================================================
    _add_h1(doc, "2. Especificación de Requisitos (SRS) y Trazabilidad del Taller")

    _add_h2(doc, "2.1 Matriz de Trazabilidad frente al Enunciado (Parcial_3_EdD_2026-11-17.pdf)")
    _add_styled_table(
        doc,
        ["ID", "Exigencia del Enunciado", "Cumplimiento Verificado en VíaClara / PERA"],
        [
            ("E01", "Modelar rutas entre capitales de Colombia con datos reales.", "Superado: 32 capitales DANE DIVIPOLA + 299 municipios (331 destinos en 33 departamentos, 25/25 Cesar). 27 capitales conectadas por carretera y 5 insulares/selváticas (Leticia, San Andrés, Inírida, Mitú, Puerto Carreño) con respuesta explícita no_route."),
            ("E02", "Gestionar información de rutas, distancias, costos y peajes.", "870 aristas dirigidas con distancias/duraciones reales OSRM y 368 pasos en 135 estaciones reales ANI/INVÍAS con tarifas por categoría I–V, más CRUD completo desde app y API REST."),
            ("E03", "Diseñar estructura de datos basada en grafos (se recomiendan 3 grafos).", "Multigrafo dirigido con listas de adyacencia explícitas en C++20 (core_cpp/network_engine.h) y MinHeap manual (min_heap.h). Una red canónica única genera 5 proyecciones ponderadas (distancia, tiempo, gasolina, peajes y costo total) sin inconsistencias."),
            ("E04", "Programas integrados en C++ y Python.", "Integración productiva real: motor nativo C++20 compilado e invocado desde Python/FastAPI vía pybind11 (liberando el GIL) dentro de contenedor Docker en VPS, consumido por Flutter."),
            ("E05", "Editar, ingresar, eliminar y desactivar cualquier dato.", "CRUD atómico sobre Destinos (nodos), Tramos (aristas dirigidas) y Peajes (tarifas por categoría), con activación/desactivación en vivo (cierre vial), control optimista HTTP 409 y protección referencial R18."),
            ("E06", "Punto 5 del PDF (productos, grupos e investigadores).", "Clarificación transparente: dicha frase es un remanente editorial de otro enunciado académico. En VíaClara/PERA las operaciones de alta, edición, desactivación, validación y eliminación se implementan rigurosamente sobre las entidades del dominio vial (destinos, tramos, peajes y categorías tarifarias I–V)."),
            ("E07", "Estadísticas descriptivas y Dashboard (histogramas, barras y mapa).", "Motor estadístico en Python (storage/statistics.py, /api/v1/statistics) calcula mínimo, promedio, mediana, máximo, desviación estándar, histogramas, conteo de nulos excluidos y rankings; VíaClara los renderiza en la pestaña Peajes (fl_chart) junto al mapa interactivo Esri/Offline en Viaje."),
            ("E08", "Calcular tiempo, distancia, combustible y peajes entre dos ciudades.", "POST /api/v1/routes/compare devuelve simultáneamente los 5 criterios óptimos con desglose de litros, gasolina exacta en COP, lista ordenada de peajes cobrados, duración y distancia."),
            ("E09", "Persistencia en archivo y decisión de cargar datos o iniciar vacío.", "Archivo canónico pera_colombia_municipios_v2.json (schema_version 1.0) adjunto, con Exportar/Importar JSON con vista previa y botón 'Iniciar vacío (sin datos precargados)' (T18) en Modo Técnico."),
            ("E10", "Especificación técnica Word con UML (Casos de Uso, Secuencia, Estado).", "Este documento completo con 5 diagramas UML/arquitectura a 220 DPI y capturas reales de la app."),
            ("E11", "Video (~10 min, UPC, 3 integrantes visibles) e identificación.", "Guion sincronizado minuto a minuto (guion_video_10min.md), identificacion_estudiantes.txt y correo listo para Grupo 5."),
        ],
        [0.48, 2.22, 3.80],
        font_size=8.5,
    )

    _add_h2(doc, "2.2 Requisitos Funcionales (RF)")
    _add_styled_table(
        doc,
        ["ID", "Módulo", "Descripción Funcional", "Criterio de Aceptación"],
        [
            ("RF-01", "Viaje", "Selección de origen/destino con búsqueda insensible a acentos sobre 331 localidades activas e intercambio rápido.", "Filtra por nombre/departamento; distingue capital vs. municipio; rechaza nodos inactivos."),
            ("RF-02", "Viaje", "Configuración de perfil vehicular: categoría tarifaria (I a V), rendimiento (km/L) y precio del combustible (COP/L).", "Validación numérica estricta; recálculo automático al aplicar cambios sin pérdida de estado."),
            ("RF-03", "Viaje", "Comparación simultánea de 5 criterios (Más económica, Más corta, Más rápida, Menor gasolina, Menos peajes).", "Muestra si existen rutas distintas reales (p. ej. Valledupar→Barranquilla: 2 opciones) y nunca fabrica alternativas."),
            ("RF-04", "Viaje", "Visualización cartográfica en mapa vial real (Esri World Street Map) con marcadores numerados de peajes y modo Offline.", "Carga teselas reales al abrir; 1 toque conmuta al respaldo vectorial colombia_network.json sin red."),
            ("RF-05", "Viaje", "Itinerario vertical ordenado tramo por tramo con peajes exactos, tarifas y acceso a viajes recientes.", "Coincide 100 % con los edge_ids y charged_tolls retornados por C++20."),
            ("RF-06", "Desvíos", "Simulador en vivo de cierres viales sobre tramos de la ruta actual y reapertura inmediata.", "Al cerrar un tramo, actualiza SQLite+RAM (rev N+1) y recalcula automáticamente el mejor desvío."),
            ("RF-07", "Desvíos / Técnico", "Mapa topológico interactivo de la red vial y reproductor paso a paso de la traza real de Dijkstra (MinHeap).", "Reproduce nodos evaluados y aristas relajadas emitidas por C++20 con controles Play/Pausa/Paso/Velocidad."),
            ("RF-08", "Peajes", "Dashboard estadístico nacional por categoría vehicular (Auto, 2E, 3–4E, 5E, 6+E).", "Muestra % cobertura, histograma de tarifas, corredores más costosos, peajes por depto e histograma de distancias."),
            ("RF-09", "Ajustes", "Gestión CRUD completa sobre Destinos, Tramos y Peajes, más cambio entre Colombia Completa (331) y 32 Capitales.", "Toda mutación válida incrementa revision_number; mutación inválida o rev. obsoleta devuelve 422/409."),
            ("RF-10", "Ajustes", "Exportación e importación JSON canónica con vista previa de errores y confirmación atómica idempotente.", "Preview valida contra C++20 antes de publicar; idempotency_key evita duplicación de commits."),
            ("RF-11", "Modo Técnico", "Inicio de sesión vacía sin autocarga (T18) y consulta del Piloto Forense OSM La Cordialidad (ida/vuelta).", "Con 0 nodos muestra estado vacío honesto; Piloto OSM devuelve 111,94 km / $25.900 exactos auditados."),
            ("RF-12", "API REST", "Exposición de endpoints versionados (/api/v1/*) y documentación Swagger interactiva en producción.", "GET /api/v1/health confirma synchronized=true y paridad SHA-256 RAM==SQLite."),
        ],
        [0.58, 0.90, 2.52, 2.50],
        font_size=8.3,
    )

    _add_h2(doc, "2.3 Requisitos No Funcionales (RNF)")
    _add_styled_table(
        doc,
        ["ID", "Atributo", "Especificación Verificada"],
        [
            ("RNF-01", "Exactitud Monetaria", "Aritmética 100 % entera en int64_t (metros, m/L y centavos de COP) con redondeo mitad-hacia-arriba por arista y protección de desbordamiento en 128 bits. Cero deriva de punto flotante."),
            ("RNF-02", "Rendimiento", "Cálculo simultáneo de los 5 criterios de Dijkstra en C++20 en 0,21–0,44 ms sobre 331 nodos / 870 aristas sin bloquear el event loop de FastAPI (ThreadPoolExecutor + liberación del GIL)."),
            ("RNF-03", "Consistencia Atómica", "Paridad verificable por SHA-256 entre el snapshot inmutable en RAM y SQLite WAL. Ningún error estructural puede persistirse en disco porque C++20 valida el grafo antes del BEGIN IMMEDIATE."),
            ("RNF-04", "Resiliencia Offline/Online", "Si falla la descarga de teselas Esri o el usuario activa 'Offline', el mapa vectorial local garantiza continuidad visual de la ruta y los peajes."),
            ("RNF-05", "Estabilidad Móvil", "Cero fugas de controladores ni errores _dependents.isEmpty: todos los modales y diálogos encapsulan sus TextEditingController en widgets Stateful dedicados; 0 excepciones en 6 min de uso real en Xiaomi Vulkan."),
            ("RNF-06", "Aislamiento y Eficiencia", "Contenedor Docker no-root (uid 1000) limitado a 512 MB (consumo real ~100 MB RAM con 146.962 vértices en memoria, < 1 % CPU), aislado en su propio puerto dedicado (:8765) dentro del servidor VPS."),
            ("RNF-07", "Seguridad de Red Android", "network_security_config.xml restringe tráfico HTTP plano exclusivamente a 155.133.22.12, 127.0.0.1 y 10.0.2.2, manteniendo HTTPS obligatorio para todo otro destino (incluyendo teselas Esri)."),
            ("RNF-08", "Trazabilidad y Honestidad", "El motor distingue explícitamente ok, partial, no_route, insufficient_data y unsupported_cost_rule; jamás sustituye tarifas faltantes por $0 ni inventa vías terrestres inexistentes."),
        ],
        [0.65, 1.35, 4.50],
        font_size=8.5,
    )

    doc.add_page_break()

    # =========================================================================
    # SECCIÓN 3: DISEÑO DE ESTRUCTURAS DE DATOS Y ALGORITMOS (C++20)
    # =========================================================================
    _add_h1(doc, "3. Diseño de Estructuras de Datos y Estrategia Algorítmica (C++20)")

    _add_h2(doc, "3.1 Multigrafo Dirigido con Listas de Adyacencia (core_cpp/network_engine.h)")
    _add_body(
        doc,
        "La red vial colombiana es inherentemente dispersa (grado medio ≈ 2,63 corredores por municipio) y "
        "dirigida (muchos peajes tienen cobro unidireccional o sentidos independientes, y dos ciudades pueden "
        "conectarse por corredores paralelos como Cartagena ↔ Barranquilla por La Cordialidad o por Vía al Mar). "
        "Por ello, NetworkGraph almacena un multigrafo dirigido inmutable mediante listas de adyacencia "
        "contiguas indexadas por entero:",
    )
    _add_bullet(doc, "Nodos (vector<NetworkNode>): ", "almacena id, nombre, departamento, código DANE DIVIPOLA, coordenadas (lon, lat), bandera is_capital y estado active, más una tabla hash id_to_index_ para resolución O(1).")
    _add_bullet(doc, "Aristas dirigidas (vector<NetworkEdge>): ", "almacena origen, destino, código de corredor, distancia entera distance_m, duración opcional duration_s, cobertura de peaje (verified, verified_zero, unknown), bandera unsupported_cost_rule y el vector ordenado de pasos de peaje TollCharge (con mapa tarifas I–V en centavos).")
    _add_bullet(doc, "Listas de adyacencia explícitas (adj_out_ y adj_in_): ", "vectores de AdjacencyNode{edge_index, to_node_index}. Elegir lista de adyacencia frente a matriz de adyacencia reduce el consumo de memoria de O(V²) a O(V + E): en los 331 destinos pasa de 109.561 celdas a 870 entradas, y en el Piloto Forense OSM de 9.358 nodos evita una matriz impracticable de 87,5 millones de celdas.")

    _add_h2(doc, "3.2 Red Canónica Única y 5 Proyecciones de Costo")
    _add_body(
        doc,
        "El enunciado recomienda modelar tres grafos (distancia, combustible y peajes). Para evitar duplicación "
        "de datos y desincronización al editar un tramo o cerrar una vía, VíaClara mantiene una única red "
        "canónica en memoria desde la cual Dijkstra proyecta dinámicamente el peso entero no negativo de cada "
        "arista según el criterio solicitado: distance (metros), time (segundos), fuel (centavos de gasolina), "
        "tolls (centavos de peajes según categoría I–V) y total_cost (fuel + tolls). Así, editar una tarifa "
        "o desactivar un corredor actualiza instantáneamente las cinco proyecciones de forma atómica.",
    )

    _add_h2(doc, "3.3 Cola de Prioridad MinHeap Binaria Manual (core_cpp/min_heap.h)")
    _add_body(
        doc,
        "En lugar de delegar la estructura central a std::priority_queue, el motor implementa un montículo "
        "binario mínimo genérico (MinHeap<T>) sobre un arreglo contiguo std::vector<T> con aritmética de "
        "índices padre = (i - 1) / 2, hijo_izq = 2*i + 1 e hijo_der = 2*i + 2, garantizando inserción (push "
        "+ sift_up) y extracción del mínimo (pop + sift_down) en tiempo estricto O(log n) con excelente "
        "localidad de caché L1.",
    )
    _add_code_block(
        doc,
        """template <typename T>
class MinHeap {
  std::vector<T> data_;
  void sift_up(std::size_t idx) {
    while (idx > 0) {
      std::size_t parent = (idx - 1) / 2;
      if (!(data_[idx] < data_[parent])) break;
      std::swap(data_[idx], data_[parent]);
      idx = parent;
    }
  }
  // pop() reemplaza la raíz por back() y restaura el invariante con sift_down() en O(log n)
};""",
    )

    _add_h2(doc, "3.4 Autómata Aho-Corasick, Filtro BFS del Subgrafo y Contrato Numérico Exacto")
    _add_bullet(doc, "Autómata de prefijos Aho-Corasick (restricciones de giro): ", "compila secuencias prohibidas de aristas (como las 458 restricciones reales del Piloto OSM La Cordialidad) en un autómata finito determinista. Dijkstra opera sobre el espacio de estados (nodo, estado_autómata), impidiendo transiciones que completen un giro prohibido sin perder optimalidad.")
    _add_bullet(doc, "Validación BFS previa del subgrafo relevante: ", "antes de optimizar criterios monetarios o de tiempo, dos recorridos BFS (directo desde origen sobre adj_out_ e inverso desde destino sobre adj_in_) identifican únicamente los tramos que pertenecen a algún camino posible origen→destino. Si algún tramo alcanzable carece de tarifas verificadas o posee reglas no aditivas, el motor reporta honestamente insufficient_data o unsupported_cost_rule.")
    _add_bullet(doc, "Contrato numérico entero exacto (core_cpp/fuel_cost.h): ", "toda distancia se expresa en metros enteros, el rendimiento en m/L (ej. 12,5 km/L = 12.500 m/L) y el dinero en centavos de COP (int64_t). El costo de gasolina de cada arista aplica redondeo mitad-hacia-arriba exacto en 128 bits sin usar float/double:")
    _add_code_block(
        doc,
        """// Redondeo exacto mitad-hacia-arriba por arista (sin error binario de punto flotante):
fuel_cost_cent = (distance_m * price_cent_per_l + efficiency_m_per_l / 2) / efficiency_m_per_l;""",
    )

    _add_h2(doc, "3.5 Complejidad Algorítmica (Big-O) y Rendimiento Real Medido")
    _add_styled_table(
        doc,
        ["Operación / Estructura", "Complejidad Temporal", "Espacial", "Medición Real (331 loc. / 870 aristas)"],
        [
            ("Construcción y validación de NetworkGraph", "O(V + E + R)", "O(V + E + R)", "< 2,5 ms al publicar nueva revisión"),
            ("Inserción / Extracción en MinHeap manual", "O(log S)", "O(S)", "Operaciones en nanosegundos sobre vector contiguo"),
            ("Filtro de subgrafo relevante (BFS doble)", "O(V + E)", "O(V + E)", "< 0,05 ms por consulta"),
            ("Dijkstra Multi-Criterio (1 criterio / 5 criterios)", "O((S + E') log S)", "O(S)", "0,21 – 0,44 ms para los 5 criterios completos"),
            ("Piloto OSM Forense (9.358 nodos · 458 giros)", "O((S + E') log S)", "O(S)", "< 15 ms (auditado contra oráculo Bellman-Ford)"),
            ("Resumen descriptivo y estadísticas Python", "O(V + E + T log T)", "O(V + E + T)", "< 8 ms por consulta /api/v1/statistics"),
        ],
        [2.25, 1.35, 0.90, 2.00],
        font_size=8.4,
    )
    _add_body(
        doc,
        "Donde V = nodos activos, E = aristas dirigidas, R = longitud total de restricciones prohibidas, "
        "S = estados alcanzables (nodo × estado Aho-Corasick) y T = pasos de peaje activos.",
        space_after=6.0,
    )

    doc.add_page_break()

    # =========================================================================
    # SECCIÓN 4: ARQUITECTURA, MODELO DE DATOS Y DESPLIEGUE EN PRODUCCIÓN
    # =========================================================================
    _add_h1(doc, "4. Arquitectura del Software, Persistencia y Despliegue")

    _add_h2(doc, "4.1 Arquitectura Modular en 3 Capas")
    _add_styled_table(
        doc,
        ["Capa / Tecnología", "Módulos Reales en el Repositorio", "Responsabilidades Estrictas"],
        [
            ("Móvil Android\n(Flutter · Dart · Riverpod)", "app_flutter/lib/:\n• core/{theme, utils}\n• data/{api, models}\n• state/pera_controller.dart\n• features/{planner, graph, dashboard, management}/", "UX comercial VíaClara (Viaje, Desvíos, Peajes, Ajustes + Modo Técnico), mapas Esri/Offline, gráficas fl_chart, manejo seguro de ciclo de vida y protección anti race-condition (_compareSeq). Nunca calcula rutas localmente."),
            ("API & Analítica\n(Python 3.12 · FastAPI)", "backend/app/:\n• main.py, deps.py, schemas.py\n• routers/{workspace,network,routing,pilot}.py\nstorage/:\n• paths, errors, cpp_bridge, repository, statistics, workspace", "Validación Pydantic, control de concurrencia (RLock + expected_revision 409), ejecutor nativo acotado (ThreadPoolExecutor), persistencia SQLite, import/export JSON y cálculo descriptivo de histogramas/rankings."),
            ("Motor Nativo\n(C++20 · pybind11)", "core_cpp/:\n• min_heap.h, fuel_cost.h\n• network_engine.{h,cpp}\n• routing_graph.{h,cpp}, routing_bindings.cpp, trip_metrics.cpp", "Estructura de grafo en RAM, validación estructural, Dijkstra multi-criterio, traza paso a paso, autómata de giros y verificación SHA-256 de código fuente del piloto."),
        ],
        [1.45, 2.35, 2.70],
        font_size=8.4,
    )

    _add_h2(doc, "4.2 Persistencia SQLite (7 Migraciones STRICT) y Diccionario JSON Canónico")
    _add_body(
        doc,
        "La base de datos SQLite en modo WAL (PRAGMA foreign_keys=ON, synchronous=FULL) separa limpiamente "
        "las tablas de auditoría de fuentes y del Piloto Caribe (migraciones 001 a 006) del espacio operativo "
        "editable (migración 007_operational_network.sql: workspace_meta, workspace_node, workspace_edge, "
        "workspace_toll_passage, workspace_revision_log, workspace_import_candidate y workspace_query_log). "
        "Para intercambio y entrega (Nota 9), el sistema utiliza el archivo JSON canónico "
        "pera_colombia_municipios_v2.json (schema_version: '1.0'):",
    )
    _add_styled_table(
        doc,
        ["Sección JSON", "Campos Principales", "Restricciones e Integridad"],
        [
            ("Raíz", "schema_version ('1.0'), dataset_id, revision_id, created_at, attribution, nodes[], edges[], forbidden_paths[]", "Hash SHA-256 canónico determinista (70f67544805a790f…) idéntico entre disco, RAM y VPS."),
            ("nodes[] (331)", "id, name, department, divipola_code (5 dígitos DANE), kind ('city'), lon, lat, is_capital, active", "IDs únicos; 32 capitales + 299 municipios en 33 departamentos; no se permite eliminar si tiene tramos (R18)."),
            ("edges[] (870)", "id, from, to, name, corridor_code, source, distance_m (>0), duration_s, toll_coverage, unsupported_cost_rule, active, geometry[][], tolls[]", "from y to deben existir en nodes[]; sin bucles; geometría real OSRM a precisión de calle (~6,5 m; 146.962 vértices en [lon, lat], 0 fallbacks)."),
            ("tolls[] (368 pasos / 135 est.)", "passage_id, station_id, name, department, source ('ANI'|'INVÍAS'), lon, lat, active, tariffs_cop_cent {'I'..'V'}", "Tarifas enteras no negativas en centavos de COP por categoría; ausencia explícita de tarifa ≠ $0."),
        ],
        [1.35, 2.65, 2.50],
        font_size=8.4,
    )

    _add_h2(doc, "4.3 Catálogo de Endpoints REST Públicos (/api/v1/*)")
    _add_styled_table(
        doc,
        ["Método y Ruta", "Router", "Función Principal"],
        [
            ("GET /  y  GET /api/v1/health", "main / workspace", "Banner informativo y estado de sincronización RAM ↔ SQLite, revisión y conteos activos."),
            ("GET /api/v1/datasets/current  |  /export", "workspace", "Resumen del dataset activo y descarga íntegra del JSON canónico v1.0."),
            ("GET /api/v1/revisions", "workspace", "Historial auditable de revisiones y mutaciones registradas en SQLite."),
            ("POST /api/v1/sessions/initialize", "workspace", "Cambia modo de sesión: national_municipal (331), national_default (32), empty (T18) o custom."),
            ("POST /api/v1/imports/preview  |  /{id}/commit", "workspace", "Valida lote JSON contra C++20 antes de publicar y realiza commit atómico idempotente."),
            ("GET/POST/PATCH/DELETE /api/v1/nodes[/{id}]", "network", "CRUD completo de destinos (capitales y municipios) con control optimista 409 y protección R18."),
            ("GET/POST/PATCH/DELETE /api/v1/edges[/{id}]", "network", "CRUD de tramos dirigidos y activación/desactivación instantánea (simulación de cierre vial)."),
            ("GET /api/v1/tolls · POST /edges/{id}/tolls · DELETE /tolls/{pid}", "network", "Consulta, alta/edición de tarifas I–V y eliminación controlada de pasos de peaje."),
            ("POST /api/v1/routes/compare", "routing", "Ejecuta Dijkstra multi-criterio (5 criterios) en C++20 con perfil vehicular y traza opcional."),
            ("GET /api/v1/statistics?category=I..V", "routing", "Motor descriptivo Python: cobertura, histogramas, barras por depto y corredores más costosos."),
            ("GET /api/v1/pilot/cordialidad/{ida|vuelta}", "pilot", "Piloto Forense OSM de 9.358 nodos y 458 restricciones (Bayunca + Galapa = $25.900 auditado)."),
        ],
        [2.45, 0.95, 3.10],
        font_size=8.2,
    )

    _add_h2(doc, "4.4 Despliegue Productivo en Docker VPS y APK Standalone")
    _add_body(
        doc,
        "Para eliminar la dependencia de depuración local por cable USB (adb reverse), el backend se desplegó "
        "en el servidor Ubuntu 22.04 LTS (155.133.22.12:8765) mediante un Dockerfile multi-etapa reproducible: "
        "la etapa 1 (cpp-builder) compila core_cpp/ con g++ C++20 + CMake + pybind11 y ejecuta CTest sobre "
        "Linux x86_64; la etapa 2 (runtime) genera una imagen ligera python:3.12-slim bajo usuario sin "
        "privilegios (viaclara, uid 1000) con un único worker de Uvicorn (--workers 1) para garantizar paridad "
        "estricta entre el snapshot C++20 en RAM y el volumen SQLite WAL (/opt/viaclara-api/var/pera.sqlite3). "
        "El contenedor consume ~100 MB de RAM (límite 512 MB), incluye HEALTHCHECK automático y convive de "
        "forma 100 % aislada en su puerto dedicado (:8765) respecto a otros servicios del servidor. Por su "
        "parte, la app Android VíaClara apunta por defecto a http://155.133.22.12:8765 protegida mediante "
        "network_security_config.xml y se compiló como APK Release independiente (53,6 MB).",
    )

    doc.add_page_break()

    # =========================================================================
    # SECCIÓN 5: DIAGRAMAS UML Y DE ARQUITECTURA
    # =========================================================================
    _add_h1(doc, "5. Diagramas UML y de Arquitectura del Sistema")
    _add_body(
        doc,
        "En cumplimiento de la Nota 2 (literales a, b y c) del enunciado, se presentan los diagramas UML de "
        "Casos de Uso, Secuencia (flujo de consulta multi-criterio y flujo de mutación atómica) y Estados, "
        "complementados con el diagrama de Clases C++20 y Topología de Despliegue en producción.",
    )

    uml_specs = [
        (
            "5.1 Diagrama de Casos de Uso (UML)",
            UML_DIR / "uml_casos_de_uso.png",
            "Figura 1. Diagrama de Casos de Uso UML de VíaClara / PERA: actores externos, casos de uso principales (UC1–UC7) y relación «include» de configuración vehicular.",
            "Modela las interacciones del Conductor/Viajero (planeación de rutas, mapas Esri/Offline, simulación de desvíos y consulta de peajes) y del Administrador/Docente (gestión CRUD, importación/exportación JSON y acceso al Modo Técnico PERA), evidenciando la delegación computacional hacia el motor C++20.",
        ),
        (
            "5.2 Diagrama de Secuencia (UML) — Consulta Multi-Criterio y Traza Dijkstra",
            UML_DIR / "uml_secuencia_ruta.png",
            "Figura 2. Diagrama de Secuencia UML para POST /api/v1/routes/compare desde Android hasta el motor C++20 en Docker VPS.",
            "Detalla cómo VíaClara envía el perfil vehicular a FastAPI, cómo el backend valida los parámetros y despacha el cálculo al ThreadPoolExecutor liberando el GIL de Python, cómo C++20 ejecuta el BFS y los 5 recorridos de Dijkstra sobre MinHeap retornando peajes y traza exacta, y cómo se registra la consulta en SQLite.",
        ),
        (
            "5.3 Diagrama de Secuencia (UML) — Cierre Vial / CRUD Atómico y Control Optimista",
            UML_DIR / "uml_secuencia_mutacion.png",
            "Figura 3. Diagrama de Secuencia UML (fragmento alt) para mutaciones CRUD, cierres viales y control de concurrencia optimista (HTTP 409).",
            "Ilustra la regla crítica de seguridad transaccional: toda modificación pasa primero por el validador estructural C++20 antes de abrir BEGIN IMMEDIATE en SQLite. Si la revisión esperada está obsoleta o existe un error de integridad (R18), el sistema responde HTTP 409/422 manteniendo intacta la revisión anterior.",
        ),
        (
            "5.4 Diagrama de Estados (UML) — Ciclo de Vida de Revisión y Evaluación C++20",
            UML_DIR / "uml_estados.png",
            "Figura 4. Diagrama de Estados UML de sesión/revisión (Sesión Vacía r0 ↔ Candidato ↔ Publicado RAM==SQLite) y estados de evaluación del motor.",
            "Describe las transiciones formales entre sesión vacía (requisito T18 sin autocarga), vista previa/candidato, estado publicado sincronizado y estado rechazado, junto al estado compuesto de evaluación C++20 con sus 5 salidas explícitas.",
        ),
        (
            "5.5 Diagrama de Clases C++20 (UML) y Topología de Despliegue en Producción",
            UML_DIR / "arq_clases_y_despliegue.png",
            "Figura 5. Estructuras internas de core_cpp/ (UML Clases) y despliegue productivo Android APK ↔ Docker viaclara-api (155.133.22.12:8765).",
            "Resume los tipos y métodos exactos del núcleo C++20 (NetworkGraph, AdjacencyNode, MinHeap<T>, AhoCorasick, VehicleProfile y RouteResult) y muestra su empaquetamiento real dentro del contenedor Docker aislado en el servidor VPS.",
        ),
    ]

    for idx, (heading, img, cap, desc) in enumerate(uml_specs):
        if idx > 0:
            doc.add_page_break()
        _add_h2(doc, heading)
        _add_body(doc, desc, space_after=6.0, keep_with_next=True)
        _add_figure(doc, img, cap, width_in=6.45)

    doc.add_page_break()

    # =========================================================================
    # SECCIÓN 6: FUENTES REALES, CASOS VERIFICADOS Y EVIDENCIA VISUAL
    # =========================================================================
    _add_h1(doc, "6. Fuentes Oficiales, Casos Reales Verificados y Evidencia Visual")

    _add_h2(doc, "6.1 Fuentes Oficiales Auditadas y Hallazgos Reales Resueltos")
    _add_styled_table(
        doc,
        ["Fuente Oficial / Geográfica", "Cobertura Integrada", "Hallazgos Reales Documentados y Resueltos"],
        [
            ("DANE DIVIPOLA (gdxc-w37w)", "1.122 municipios capturados; 331 nodos viales activos (32 capitales + 299 municipios, 25/25 Cesar).", "Normalización de acentos, códigos de 5 dígitos y separación explícita de las 5 capitales sin carretera continua."),
            ("ANI DatosAbiertos (capa 4 + tarifas 7gj8-j6i3)", "125 estaciones y 1.228 filas tarifarias conciliadas con resoluciones 2026.", "Se documentó que Arroyo de Piedra está suspendido/no operó (excluido) y que el peaje Galapa figura en OSM como 'Baranoa' (conciliado por PR 101+651)."),
            ("INVÍAS Peajes (68qj-5xux) y Resoluciones 2026", "179 filas INVÍAS + Res. 20263040027835 (Autopistas del Caribe) y Res. 20263040017945 (Papiros).", "135 estaciones únicas vigentes integradas (incluyendo San Diego $7.400 y Rincón Hondo $14.700 en el Cesar) y tarifa $0 verificada en Papiros."),
            ("Circular CREG 371 de 2026", "Precios de referencia de gasolina corriente por ciudad (ej. $16.000/gal ≈ $4.000/L editable).", "El usuario ajusta libremente el precio por litro y rendimiento de su vehículo en cada viaje."),
            ("OSRM + OpenStreetMap (versionado local)", "435 corredores bidireccionales reales (870 aristas, 0 fallbacks) + Piloto OSM La Cordialidad (9.358 nodos).", "Trazados reales por carretera archivados localmente; el cálculo de rutas en producción nunca depende de descargas externas."),
        ],
        [1.75, 2.05, 2.70],
        font_size=8.3,
    )

    _add_h2(doc, "6.2 Casos Numéricos Reales Verificados (12,5 km/L · $4.000/L · Auto Cat. I)")
    _add_styled_table(
        doc,
        ["Recorrido", "Criterio / Modalidad", "Distancia y Tiempo", "Peajes Cobrados", "Costo Total (COP)"],
        [
            ("Valledupar → Agustín Codazzi", "Ruta óptima municipal (vía La Paz–San Diego)", "63,5 km · 1 h 5 min", "1 cobro (San Diego: $7.400)", "$ 27.712,64"),
            ("Valledupar → Barranquilla", "Más económica / rápida (vía Bosconia–Ciénaga)", "305,7 km · 4 h 12 min", "6 cobros ($ 64.400)", "$ 162.215,04"),
            ("Valledupar → Barranquilla", "Menos peajes (alternativa real vía Riohacha–Sta. Marta)", "470,9 km · 6 h 27 min", "5 cobros ($ 56.200)", "$ 206.892,48"),
            ("Cartagena → Barranquilla", "Piloto Forense OSM La Cordialidad (ida · 183 aristas)", "111,9 km · 1 h 21 min", "2 cobros (Bayunca + Galapa = $25.900)", "$ 61.721,44"),
            ("Barranquilla → Cartagena", "Piloto Forense OSM La Cordialidad (vuelta · 212 aristas)", "112,1 km · 1 h 21 min", "2 cobros (Galapa + Bayunca = $25.900)", "$ 61.777,12"),
            ("Bogotá → Leticia (o San Andrés)", "Validación de conectividad territorial", "0 km (sin vía terrestre)", "N/A", "Estado: no_route"),
        ],
        [1.55, 1.85, 1.05, 1.15, 0.90],
        font_size=8.2,
    )

    _add_h2(doc, "6.3 Evidencia Visual Real de VíaClara en Android")
    _add_body(
        doc,
        "Las siguientes capturas corresponden a la ejecución real de VíaClara sobre Android consumiendo la red "
        "municipal de 331 destinos y el motor C++20:",
        space_after=4.0,
        keep_with_next=True,
    )

    _add_screenshot_pair(
        doc,
        EVIDENCIA / "vc_viaje_first_load.png",
        "Captura 1. Pestaña Viaje: Valledupar → Barranquilla en mapa Esri real, 2 opciones de ruta y KPI exacto ($162.215,04).",
        EVIDENCIA / "vc_codazzi_esri.png",
        "Captura 2. Cobertura municipal real: Valledupar → Agustín Codazzi (63,5 km · peaje San Diego $7.400 · $27.712,64).",
    )
    _add_screenshot_pair(
        doc,
        EVIDENCIA / "vc_codazzi_offline.png",
        "Captura 3. Conmutación en 1 toque a modo Offline usando la red vectorial local sin conexión.",
        EVIDENCIA / "vc_viaje_kpi.png",
        "Captura 4. Desglose de Gasolina/Peajes, botón de desvío e itinerario tramo por tramo con cobros en orden.",
    )
    _add_screenshot_pair(
        doc,
        EVIDENCIA / "vc_desvios.png",
        "Captura 5. Pestaña Desvíos: simulador de cierres viales en vivo y grafo interactivo de Colombia.",
        EVIDENCIA / "vc_peajes.png",
        "Captura 6. Pestaña Peajes: Dashboard estadístico alimentado por Python (cobertura, histogramas y rankings).",
    )
    _add_screenshot_pair(
        doc,
        EVIDENCIA / "vc_ajustes.png",
        "Captura 7. Pestaña Ajustes: estado de la red (331 destinos), switch de mapa en línea, datasets y respaldos JSON.",
        EVIDENCIA / "vc_modo_tecnico.png",
        "Captura 8. Modo Técnico · PERA (Parcial 3): controles C++20, estado RAM↔SQLite, Piloto OSM y sesión vacía (T18).",
    )

    doc.add_page_break()

    # =========================================================================
    # SECCIÓN 7: VERIFICACIÓN Y MATRIZ DE PRUEBAS
    # =========================================================================
    _add_h1(doc, "7. Verificación, Calidad y Pruebas Automatizadas")
    _add_styled_table(
        doc,
        ["Suite de Verificación", "Entorno", "Resultado", "Alcance Comprobado"],
        [
            ("CTest C++20 (pera_core_tests)", "Windows MSVC y Linux g++ (Docker)", "1/1 OK (ambos SO)", "MinHeap manual, NetworkGraph multi-criterio (T01–T08, T11, T21–T25), autómata Aho-Corasick, fuel_cost int64 y JSON round-trip."),
            ("Python unittest (.venv-validation)", "Python 3.12", "66/66 OK", "Validación de fuentes reales, 7 migraciones SQLite STRICT, idempotencia, 300 consultas contra oráculo Bellman-Ford, cierre vial (T08) y sesión vacía (T18)."),
            ("FastAPI pytest (test_api_v1 + workspace)", "Python 3.12 · TestClient", "7/7 OK", "Endpoints /health, /nodes, /routes/compare con traza, /statistics, CRUD + HTTP 409 Conflict + protección R18, importación idempotente y Piloto OSM."),
            ("Flutter Static Analysis & Widget Tests", "Flutter SDK 3.12", "0 issues · 3/3 OK", "Navegación de las 4 pestañas de VíaClara, activación de Modo Técnico, Piloto OSM, sesión vacía (T18) y regresión de modales/redimensionado."),
            ("Prueba en Teléfono Físico", "Xiaomi 23117RA68G (arm64 · Vulkan)", "0 errores · 70 req", "6 minutos continuos de uso real (rutas municipales, edición de vehículo, desvíos, peajes, CRUD); 0 excepciones Flutter y 0 HTTP 4xx/5xx."),
            ("Producción Pública Docker VPS", "Ubuntu 22.04 · 155.133.22.12:8765", "Up (healthy) · 200 OK", "Verificado desde Internet sin túnel USB: /health, /docs, /statistics, /pilot/cordialidad/ida y /routes/compare (~100 MB RAM, contenedor aislado)."),
        ],
        [1.55, 1.30, 1.00, 2.65],
        font_size=8.3,
    )

    # =========================================================================
    # SECCIÓN 8: GUÍA RÁPIDA DE ACCESO Y EVALUACIÓN
    # =========================================================================
    _add_h1(doc, "8. Guía Rápida de Instalación, Acceso y Evaluación Docente")
    _add_bullet(doc, "1. Probar la app móvil Android (sin PC ni USB): ", "instalar el archivo ViaClara-v2.0.apk (53,6 MB, disponible en el Release v2.0 de GitHub) en cualquier teléfono Android. Al abrirse, la app se conecta automáticamente a http://155.133.22.12:8765 sobre Wi-Fi o datos móviles. Para inspeccionar las herramientas académicas del Parcial 3, entrar a Ajustes → Modo Técnico · PERA (Parcial 3).")
    _add_bullet(doc, "2. Inspeccionar y probar la API REST en vivo: ", "abrir http://155.133.22.12:8765/docs (Swagger UI interactivo) o verificar el estado sincronizado en http://155.133.22.12:8765/api/v1/health.")
    _add_bullet(doc, "3. Verificar el archivo de persistencia real: ", "inspeccionar entrega/pera_colombia_municipios_v2.json (331 destinos, 870 aristas, 135 peajes) o importarlo desde Ajustes → Importar archivo tras iniciar una sesión vacía.")
    _add_bullet(doc, "4. Despliegue reproducible propio mediante Docker: ", "desde la raíz del repositorio ejecutar el siguiente comando para compilar C++20, pasar CTest y levantar la API en el puerto 8765:")
    _add_code_block(
        doc,
        """docker build -t viaclara-api:latest .
docker run -d --name viaclara-api --restart unless-stopped -p 8765:8765 -v ./var:/app/var viaclara-api:latest""",
    )

    doc.save(str(target))
    return target


def main() -> None:
    path = build_word_specification()
    doc = Document(str(path))
    h1s = [p.text for p in doc.paragraphs if p.style.name == "Heading 1"]
    print(f"Documento Word generado: {path}")
    print(f"  Tamaño   : {path.stat().st_size / 1024:.1f} KB")
    print(f"  Párrafos : {len(doc.paragraphs)}")
    print(f"  Tablas   : {len(doc.tables)}")
    print(f"  Imágenes : {len(doc.inline_shapes)}")
    print("  Secciones H1:")
    for h in h1s:
        print("   -", h)


if __name__ == "__main__":
    main()
