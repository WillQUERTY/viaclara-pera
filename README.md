# PERA · Programa Estadístico de Rutas de Automóviles (Colombia)

**Integrantes (Universidad Popular del Cesar · Estructura de Datos · Parcial 3 · 2026-2):** Donaldo Noriega, William Peñaranda y Edinson Olivero.

PERA modela la red vial terrestre entre las **32 capitales departamentales de Colombia** (27 conectadas por carretera con 56 corredores bidireccionales / 112 aristas dirigidas y 103 estaciones reales de peaje ANI e INVÍAS + 5 capitales sin vía terrestre continua con respuesta explícita `no_route`), conservando además el **piloto forense OSM de La Cordialidad** (`9.358` nodos, `16.533` aristas y `458` restricciones de giro).

## Arquitectura y ejecución rápida

- **Motor C++20 (`core_cpp/`):** multigrafo dirigido con listas de adyacencia explícitas, `MinHeap` binario manual ([min_heap.h](core_cpp/min_heap.h)), Dijkstra multi-criterio (`distance`, `time`, `fuel`, `tolls`, `total_cost`), traza paso a paso, aritmética monetaria entera exacta ([fuel_cost.h](core_cpp/fuel_cost.h)) y consola independiente ([pera_cli.cpp](core_cpp/pera_cli.cpp)).
- **Backend Python + SQLite (`backend/app/`, `storage/workspace.py`):** API FastAPI (`/api/v1/*`), 7 migraciones SQLite `STRICT`, CRUD completo con control de revisión optimista (`409`), import/export JSON canónico, modo sesión vacía vs. cargada y motor de estadísticas descriptivas.
- **App móvil Flutter (`app_flutter/`):** interfaz principal con **4 pestañas**: Planificador y mapa offline (`flutter_map`), Visualizador del grafo y reproductor Dijkstra con simulador de cierre vial, **Dashboard estadístico único** (`fl_chart`) y Gestión CRUD.
- **Paquete de entrega académica (`entrega/`):** generado reproduciblemente con `python -m scripts.build_entrega` (`Parcial_3_DN-WP-EO.cpp`, `Parcial_3_DN-WP-EO.py`, `pera_colombia_capitales_v1.json`, `Especificacion_Tecnica_PERA_DN-WP-EO.docx` con diagramas UML, `identificacion_estudiantes.txt` y `guion_video_10min.md`).

```powershell
# 1. Compilar motor C++20, binding pybind11 y consola pera_cli
cmake --build .local/routing_build --config Release
ctest --test-dir .local/routing_build -C Release --output-on-failure

# 2. Iniciar backend FastAPI (consumido por Flutter)
python -m uvicorn backend.app.main:app --host 127.0.0.1 --port 8765

# 3. Conectar Android (emulador o teléfono USB) y lanzar Flutter
& "$env:LOCALAPPDATA/Android/sdk/platform-tools/adb.exe" reverse tcp:8765 tcp:8765
Set-Location app_flutter; flutter run

# 4. Consola C++ independiente (sin Python ni Flutter)
.\.local\routing_build\Release\pera_cli.exe --load data/releases/pera_colombia_capitales_v1.json --summary
```

Este proyecto vive en `C:\repos\pera_mobile`, separado de `C:\repos\otros_proyectos`. No depende de archivos, binarios, bases de datos ni servicios del proyecto anterior.

## Documentación

| Documento | Qué define |
|---|---|
| [Requisitos y alcance](docs/01_requisitos_y_alcance.md) | Obligaciones del enunciado, experiencia móvil, criterios de aceptación y exclusiones. |
| [Arquitectura y responsabilidades](docs/02_arquitectura_y_responsabilidades.md) | Qué hace Flutter, Python y C++; dependencias permitidas y operación. |
| [Fuentes e importaciones](docs/03_fuentes_e_importaciones.md) | De dónde obtener datos, qué se verificó, cómo normalizarlos y publicarlos. |
| [Modelo y contratos](docs/04_modelo_y_contratos.md) | Entidades, unidades, cálculo de costos, formato de intercambio y API propuesta. |
| [Reglas y verificación](docs/05_reglas_y_verificacion.md) | Qué no puede ocurrir y cómo comprobarlo. |
| [Decisiones y ejecución](docs/06_decisiones_y_ejecucion.md) | Decisiones iniciales, dudas por resolver y orden de construcción. |
| [Resolución técnica de dudas](docs/07_resolucion_tecnica_de_dudas.md) | Hallazgos comprobados, datos capturados, bibliotecas probadas y precisión numérica. |
| [Validación del piloto Caribe](docs/08_validacion_de_datos_del_piloto.md) | Cinco tarifas de referencia, conflictos de ubicación, pruebas de conectividad y usos de datos rechazados. |
| [Modelo relacional y consolidación](docs/09_modelo_relacional_y_consolidacion.md) | Base SQLite implementada, relaciones, evidencia, fechas, revisiones inmutables y carga reproducible. |
| [Prueba del grafo dirigido](docs/10_prueba_del_grafo_dirigido.md) | Captura versionada OSM, exportación desde SQLite, Dijkstra C++, mapa y límites del ensayo de distancia. |
| [Enunciado original](docs/referencias/Parcial_3_EdD_2026-11-17.pdf) | Copia del PDF proporcionado por el usuario. |

## Decisiones principales

- Flutter es el producto principal e incluye mapa, dashboard, gestión y comparación de rutas.
- Python gestiona importaciones, validación externa, persistencia, estadísticas descriptivas y API.
- C++ posee la estructura del grafo, su validación estructural, Dijkstra y los cálculos de cada recorrido.
- Una red canónica genera proyecciones por distancia, combustible y peajes; el tiempo y el costo total también son criterios de consulta.
- Los datos públicos se capturan en versiones reproducibles. Calcular una ruta no descarga datos externos.
- La primera versión usa un backend con un solo proceso y SQLite. La app necesita acceso al backend para cálculos nuevos.
- Se conserva una consola C++ independiente para demostrar el motor con el mismo formato de datos.

Las decisiones iniciales pueden cambiar mediante el registro del documento 06. La cobertura nacional, la actualidad de tarifas y el funcionamiento de las importaciones se demostrarán con datos; no se dan por resueltos por haber identificado una fuente.

La evidencia actual está en [data](data/README.md) y las pruebas aisladas en [spikes](spikes/README.md). El acceso INVÍAS y la compatibilidad de herramientas se comprobaron; el grafo real, la vigencia de todos los cobros y la conexión con un teléfono físico siguen pendientes.

La revisión del piloto ya separa cinco tarifas aceptadas de los campos conflictivos. El conjunto completo sigue sin aprobación para enrutar; [los informes de validación](data/validation/README.md) incluyen la condición que impide publicarlo.

La base [data/pera.sqlite3](data/pera.sqlite3) conserva esa separación. Se reconstruye sin red mediante `python -m scripts.consolidate_database --database .local/reproduccion.sqlite3`; repetir la carga no duplica registros. El [modelo relacional](docs/09_modelo_relacional_y_consolidacion.md) explica su alcance y los controles de publicación.
