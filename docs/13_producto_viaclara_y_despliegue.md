# 13 · Expansión Municipal, Producto VíaClara y Despliegue en Producción (Docker VPS)

**Fecha:** 28 de noviembre de 2026 · **Versión del sistema:** `v2.0` (`feat/red-municipal-colombia`)  
**Cierre documental:** Este documento completa la serie técnica `docs/01..12`, registrando la evolución final desde el baseline académico de 32 capitales (`v1.0-parcial3-estable`) hasta el producto comercial **VíaClara** desplegado en producción.

---

## 1. Expansión Nacional a 331 Destinos (Capitales + Municipios)

A partir de las fuentes oficiales ya capturadas (DANE DIVIPOLA `gdxc-w37w`, ANI capa 4 + tarifas `7gj8-j6i3`, INVÍAS `68qj-5xux`) y los trazados reales por carretera archivados mediante `scripts/build_municipal_dataset.py`, se generó el dataset canónico [pera_colombia_municipios_v2.json](../data/releases/pera_colombia_municipios_v2.json):

| Métrica | Baseline `v1.0` (32 capitales) | Producción `v2.0` (Red Municipal) |
|---|---|---|
| Localidades activas (`nodes`) | 32 capitales + 12 empalmes | **331 destinos** (32 capitales + 299 municipios) |
| Departamentos cubiertos | 33 | **33** (incluyendo **25/25 municipios del Cesar**) |
| Aristas dirigidas (`edges`) | 112 (`56` corredores) | **870** (`435` corredores OSRM reales, `146.962` vértices a ~6,5 m, `0` fallbacks) |
| Estaciones reales de peaje | 103 (`258` pasos) | **135** (`368` pasos, incl. San Diego \$7.400 y Rincón Hondo \$14.700) |
| Capitales sin vía terrestre (`no_route`) | 5 | **5** (Leticia, San Andrés, Inírida, Mitú, Puerto Carreño) |
| Tiempo Dijkstra C++20 (5 criterios) | ~0,12 ms | **0,21 – 0,44 ms** |

- La migración SQLite `007_operational_network.sql` se mantuvo intacta (`kind="city"`, `session_mode="national_default"`), preservando compatibilidad total con las 7 migraciones `STRICT` y las 66 pruebas unitarias heredadas.
- El endpoint `POST /api/v1/sessions/initialize` soporta `national_municipal` (331 destinos), `national_default` (32 capitales), `empty` (T18 sin datos) y `custom`.

---

## 2. Refactorización Arquitectónica en Capas

Para garantizar mantenibilidad, testabilidad y cero acoplamiento accidental entre capas:

- **Storage (`storage/`):** dividido en `paths.py` (resolución de `ROOT` desacoplada de scripts ETL), `errors.py`, `cpp_bridge.py`, `repository.py`, `statistics.py` y fachada transaccional `workspace.py`.
- **FastAPI (`backend/app/`):** dividido en `deps.py` (`NATIVE_EXECUTOR = ThreadPoolExecutor(max_workers=2)`), `schemas.py`, `routers/{workspace,network,routing,pilot}.py` y fábrica `main.py` con soporte de variable de entorno `PERA_DB_PATH`.
- **Flutter (`app_flutter/lib/`):** reorganizado a **Feature-First + Riverpod**:
  - `core/{theme/pera_theme.dart, utils/formatters.dart}`
  - `data/{api/pera_api.dart, models/{network,routing,analytics,workspace,models}.dart}`
  - `state/pera_controller.dart` (`TripConfig` centralizado, secuencia `_compareSeq` anti respuestas desordenadas, `tabIndexProvider`, `mapTilesDefaultProvider`, `technicalMode`, `useMapTiles`, cierre de cliente `ref.onDispose(api.close)`).
  - `features/{planner,graph,dashboard,management}/` con todos los modales y diálogos encapsulados en widgets `Stateful` dedicados (previniendo definitivamente la aserción `_dependents.isEmpty`).

---

## 3. Evolución a Producto: VíaClara + Modo Técnico (PERA · Parcial 3)

La interfaz evolucionó de un laboratorio técnico a un producto orientado al conductor colombiano bajo la marca **VíaClara** (*"Peajes y rutas de Colombia"*), con identidad visual **Esmeralda & Ámbar** e ícono propio en las 5 densidades Android (`mdpi`–`xxxhdpi`):

1. **`Viaje`:** mapa vial real **Esri World Street Map** (`NetworkTileProvider` persistente para carga instantánea desde el primer arranque) con botón flotante **`Mapa` / `Offline`** (respaldo vectorial `assets/colombia_network.json`), categorías humanas (`Auto`, `2E`, `3–4E`, `5E`, `6+E`), comparación de 5 criterios, KPI de Gasolina/Peajes, botón directo `¿Cierre en la vía? Simular desvío` e itinerario ordenado.
2. **`Desvíos`:** simulador de cierres viales arriba con nombres legibles de ciudades, mapa topológico interactivo de Colombia y traza de Dijkstra plegada por defecto.
3. **`Peajes`:** Dashboard estadístico descriptivo alimentado por Python (`fl_chart`), tarifas por tipo de vehículo, corredores más costosos, peajes por departamento y distancias.
4. **`Ajustes` y `Modo Técnico · PERA (Parcial 3)`:** cambio entre *Colombia Completa* y *Principales Capitales*, respaldos JSON, CRUD (`Destinos`, `Tramos`, `Peajes`) y acordeón discreto de **Modo Técnico** que habilita en toda la app los indicadores C++20, revisiones SQLite, reproducción Dijkstra abierta, acceso al **Piloto OSM La Cordialidad**, inicio en **sesión vacía (`T18`)** y configuración de servidor.

---

## 4. Despliegue Productivo en Docker VPS y APK Standalone

- **Contenedor Docker multi-etapa ([Dockerfile](../Dockerfile)):**
  - *Etapa 1 (`cpp-builder`):* compila `core_cpp/` con `g++` C++20 + CMake + `pybind11` sobre `python:3.12-slim` y ejecuta `ctest --output-on-failure` durante la construcción de la imagen.
  - *Etapa 2 (`runtime`):* imagen mínima sin compiladores, usuario no-root (`viaclara`, `uid 1000`), `uvicorn --workers 1` para paridad atómica RAM↔SQLite, volumen persistente `/opt/viaclara-api/var/pera.sqlite3`, `HEALTHCHECK` cada 30 s y límite de memoria `512 MB` (consumo real **~100 MB RAM** con 146.962 vértices en memoria).
- **Servidor VPS (`155.133.22.12:8765`):**
  - Verificado públicamente desde Internet en `/`, `/api/v1/health`, `/docs`, `/api/v1/statistics`, `/api/v1/pilot/cordialidad/ida` y `POST /api/v1/routes/compare`.
  - Aislado completamente en su propio contenedor no-root y puerto dedicado (`:8765`), sin interferir con otros servicios previos del servidor.
- **App Android Release:**
  - `defaultPeraApiUrl` apunta a `http://155.133.22.12:8765`, respaldado por `app_flutter/android/app/src/main/res/xml/network_security_config.xml` (cleartext permitido únicamente para `155.133.22.12`, `127.0.0.1` y `10.0.2.2`; HTTPS obligatorio para todo otro destino).
  - Compilado como `app_flutter/build/app/outputs/flutter-apk/app-release.apk` (`53,6 MB`), operando sin PC ni cable USB.

---

## 5. Verificación Final Consolidada

- **C++20 `CTest`:** `1/1` OK tanto en Windows MSVC como en Linux `g++` dentro de Docker.
- **Python `unittest` (`.venv-validation`):** `66/66` OK.
- **FastAPI `pytest` (`test_api_v1.py` + `test_workspace_persistence.py`):** `7/7` OK.
- **Flutter:** `flutter analyze --no-pub` (`0` issues), `flutter test --no-pub` (`3/3` OK), APK Release construido y prueba de campo de 6 minutos en Xiaomi `23117RA68G` (Impeller Vulkan) con `0` errores Flutter y `0` respuestas HTTP 4xx/5xx en 70 peticiones.
- **Documentación y paquete `entrega/`:** 5 diagramas UML/arquitectura a `220 DPI` inspeccionados visualmente, especificación técnica Word de 20 páginas validada mediante renderizado real en Microsoft Word, guion de video de 10 minutos (UPC · Grupo 5) y `pera_colombia_municipios_v2.json` con paridad SHA-256 exacta frente al VPS.
