# VíaClara — PERA · Rutas, Peajes y Combustible en Colombia

**Universidad Popular del Cesar · Ingeniería de Sistemas · Estructura de Datos · Parcial 3 (Grupo 5 · 2026-2)**  
**Integrantes (`DN-WP-EO`):** Donaldo Noriega, William Peñaranda y Edinson Olivero.

**VíaClara** (implementación de producto del *Programa Estadístico de Rutas de Automóviles — PERA*) modela y optimiza la red vial terrestre real de Colombia con **331 destinos** en los **33 departamentos** (**32 capitales departamentales + 299 municipios**, incluyendo los **25 municipios del Cesar**), **870 aristas dirigidas** (`435` corredores bidireccionales OSRM reales con `146.962` vértices a precisión de calle ~6,5 m, `0` fallbacks) y **135 estaciones oficiales de peaje ANI/INVÍAS** (`368` pasos con tarifas por categorías `I`–`V`). Las 5 capitales sin vía terrestre continua (*Leticia, San Andrés, Inírida, Mitú y Puerto Carreño*) responden explícitamente `no_route`. Además, conserva el **Piloto Forense OSM de La Cordialidad** (`9.358` nodos, `16.533` aristas y `458` restricciones de giro auditadas).

## Arquitectura Real en 3 Capas (Producción)

- **App móvil Android (`app_flutter/` — Flutter Feature-First + Riverpod):** producto **VíaClara** con 4 pestañas (**`Viaje`**, **`Desvíos`**, **`Peajes`** y **`Ajustes`**), mapa vial real **Esri World Street Map** con modo **Offline** en 1 toque (`assets/colombia_network.json`), simulador en vivo de cierres viales, Dashboard estadístico (`fl_chart`), CRUD completo y un acordeón discreto **`Modo Técnico · PERA (Parcial 3)`** en *Ajustes* (traza paso a paso de Dijkstra, Piloto OSM La Cordialidad, diagnóstico `RAM ↔ SQLite` e inicio en sesión vacía `T18`).
- **Backend y Analítica (`backend/app/`, `storage/` — Python 3.12 + FastAPI + SQLite WAL):** routers modulares (`workspace`, `network`, `routing`, `pilot`), `storage/` en capas (`paths`, `errors`, `cpp_bridge`, `repository`, `statistics`, `workspace`), 7 migraciones SQLite `STRICT`, control optimista (`HTTP 409`), protección referencial (`R18`) y motor descriptivo `/api/v1/statistics`.
- **Motor Nativo de Grafos (`core_cpp/` — C++20 + `pybind11`):** multigrafo dirigido con listas de adyacencia explícitas (`AdjacencyNode`), cola de prioridad **`MinHeap<T>` manual** ([min_heap.h](core_cpp/min_heap.h)), Dijkstra multi-criterio (`distance`, `time`, `fuel`, `tolls`, `total_cost`) en `0,21–0,44 ms`, autómata Aho-Corasick de restricciones de giro y aritmética monetaria entera exacta `int64` ([fuel_cost.h](core_cpp/fuel_cost.h)).
- **Despliegue Productivo en Docker VPS (`Dockerfile`, `docker-compose.yml`):** contenedor `viaclara-api` corriendo en `http://155.133.22.12:8765` (Swagger UI en `http://155.133.22.12:8765/docs`), ~100 MB RAM, consumido directamente por el APK Release de **VíaClara** desde cualquier red Wi-Fi o 4G/5G sin cable USB.

## Acceso en Producción y Ejecución Local

- **Salud del servidor VPS:** http://155.133.22.12:8765/api/v1/health
- **Documentación interactiva Swagger:** http://155.133.22.12:8765/docs
- **Video de sustentación (YouTube):** https://www.youtube.com/watch?v=AK8-U6qYZ1M
- **Descarga directa APK Android (`ViaClara-v2.0.apk`):** https://github.com/WillQUERTY/viaclara-pera/releases/tag/v2.0-viaclara-produccion

```powershell
# 1. Despliegue reproducible con Docker (compila C++20, corre CTest y levanta la API en :8765)
docker build -t viaclara-api:latest .
docker run -d --name viaclara-api --restart unless-stopped -p 8765:8765 -v ./var:/app/var viaclara-api:latest

# 2. Ejecución local de pruebas (C++, Python, FastAPI y Flutter)
ctest --test-dir .local/routing_build -C Release --output-on-failure
.\.venv-validation\Scripts\python.exe -m unittest discover -s tests -p "test_*.py"
python -m pytest tests/test_api_v1.py tests/test_workspace_persistence.py
Set-Location app_flutter; flutter analyze --no-pub; flutter test --no-pub

# 3. Regenerar el paquete académico completo en entrega/ (tras editar equipo.json)
python -m scripts.build_entrega
```

> El baseline estable anterior de 32 capitales se conserva en la rama `main` bajo el tag `v1.0-parcial3-estable`.

## Paquete de Entrega Académica (`entrega/`)

| Archivo | Propósito (Parcial 3 · Grupo 5) |
|---|---|
| [Especificacion_Tecnica_ViaClara_PERA_DN-WP-EO.docx](entrega/Especificacion_Tecnica_ViaClara_PERA_DN-WP-EO.docx) | Especificación técnica completa (20 páginas, SRS, estructuras C++20 + Big-O, 5 diagramas UML a 220 DPI, 8 capturas reales de VíaClara y matriz de pruebas). |
| [pera_colombia_municipios_v2.json](entrega/pera_colombia_municipios_v2.json) | Persistencia canónica real (`schema_version 1.0`, 331 destinos, 870 tramos, 135 peajes). |
| [identificacion_estudiantes.txt](entrega/identificacion_estudiantes.txt) | Identificación institucional UPC del Grupo 5 (`DN-WP-EO`), roles y recursos. |
| [plantilla_correo_entrega.txt](entrega/plantilla_correo_entrega.txt) | Correo listo para enviar a `adithperez@unicesar.edu.co` con el asunto exigido. |
| [guion_video_10min.md](entrega/guion_video_10min.md) | Guion sincronizado minuto a minuto (~10 min, identidad UPC, 3 cámaras visibles). |

## Documentación Técnica (`docs/`)

| Documento | Qué define |
|---|---|
| [01 · Requisitos y alcance](docs/01_requisitos_y_alcance.md) | Obligaciones del enunciado, experiencia móvil, criterios de aceptación y exclusiones. |
| [02 · Arquitectura y responsabilidades](docs/02_arquitectura_y_responsabilidades.md) | Separación de responsabilidades entre Flutter, Python y C++, y consistencia. |
| [03 · Fuentes e importaciones](docs/03_fuentes_e_importaciones.md) | Fuentes oficiales DANE, ANI, INVÍAS y CREG, normalización y publicación. |
| [04 · Modelo y contratos](docs/04_modelo_y_contratos.md) | Entidades, unidades enteras exactas, cálculo de costos y contratos de API. |
| [05 · Reglas y verificación](docs/05_reglas_y_verificacion.md) | Invariantes que no pueden romperse y matriz de pruebas de verificación. |
| [06 · Decisiones y ejecución](docs/06_decisiones_y_ejecucion.md) | Decisiones iniciales y registro evolutivo de construcción. |
| [07 · Resolución técnica de dudas](docs/07_resolucion_tecnica_de_dudas.md) | Spikes verificados, paquetes probados y contrato numérico `int64`. |
| [08 · Validación del piloto Caribe](docs/08_validacion_de_datos_del_piloto.md) | Tarifas de referencia auditadas, conflictos reales (Galapa, Arroyo de Piedra, Papiros). |
| [09 · Modelo relacional y consolidación](docs/09_modelo_relacional_y_consolidacion.md) | Base SQLite `STRICT`, migraciones, evidencia y carga reproducible. |
| [10 · Prueba del grafo dirigido](docs/10_prueba_del_grafo_dirigido.md) | Captura OSM La Cordialidad, Dijkstra C++20 con Aho-Corasick y oráculo Bellman-Ford. |
| [11 · Casetas del recorrido](docs/11_casetas_del_recorrido.md) | Auditoría caseta por caseta (Bayunca + Galapa = \$25.900). |
| [12 · Flutter Android](docs/12_flutter_android.md) | Integración inicial de la app Android y pruebas en emulador. |
| [13 · Producto VíaClara y Despliegue VPS](docs/13_producto_viaclara_y_despliegue.md) | Expansión a 331 destinos, arquitectura modular, producto VíaClara, Modo Técnico y Docker VPS. |
| [Enunciado original](docs/referencias/Parcial_3_EdD_2026-11-17.pdf) | PDF oficial del Parcial 3 (Universidad Popular del Cesar). |
