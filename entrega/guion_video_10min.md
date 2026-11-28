# Guion de Video de Sustentación (~10 minutos) — VíaClara / PERA

**Universidad Popular del Cesar · Facultad de Ingenierías y Tecnológicas · Ingeniería de Sistemas**  
**Asignatura:** Estructura de Datos — Parcial 3 (Período 2026-2 · **Grupo 5**)  
**Integrantes:** Donaldo Noriega (`DN`), William Peñaranda (`WP`) y Edinson Olivero (`EO`)  
**Docente:** `adithperez@unicesar.edu.co` · **Entrega:** Martes 1 de diciembre de 2026 · 11:59 a. m.

---

## 1. Requisitos Obligatorios de la Nota 3 del Enunciado

- [ ] **Duración objetivo:** **9:30 a 10:15 minutos** (alrededor de 10 minutos exactos).
- [ ] **Identidad institucional UPC:** mostrar portada inicial y marca de cierre de la **Universidad Popular del Cesar — Programa de Ingeniería de Sistemas** (escudo/colores institucionales, asignatura, Grupo 5, período 2026-2).
- [ ] **Los 3 estudiantes visibles en cámara TODO el tiempo:** grabar con **OBS Studio** o **Google Meet / Zoom en vista lateral fijada**, manteniendo las 3 cámaras visibles en una columna a la derecha mientras el 75 % izquierdo muestra código, celular proyectado (`scrcpy`) y navegador.
- [ ] **Publicación en YouTube:** subir en visibilidad **Oculto / No listado** (o Público) para que el docente pueda revisarlo con el enlace sin iniciar sesión especial.

---

## 2. Preparación Previa (5 minutos antes de pulsar REC)

1. **Verificar VPS en producción:** abrir en el navegador `http://155.133.22.12:8765/api/v1/health` (debe responder `"synchronized": true`, `"active_nodes": 331`) y dejar abierta otra pestaña con Swagger UI (`http://155.133.22.12:8765/docs`).
2. **Preparar el celular con VíaClara (`app-release.apk`):**
   - Confirmar que el celular está conectado a Wi-Fi o datos móviles (sin necesidad de túnel USB) cargando `Valledupar → Barranquilla` con mapa Esri real.
   - Si se graba desde el PC, proyectar la pantalla del celular con `scrcpy` (o compartir pantalla desde el teléfono en Meet/Zoom) junto a las 3 cámaras.
3. **Dejar 4 pestañas listas en el editor (VS Code):**
   - `core_cpp/min_heap.h`
   - `core_cpp/network_engine.h` (estructura `NetworkGraph` y `AdjacencyNode`)
   - `core_cpp/fuel_cost.h`
   - `storage/statistics.py` + `backend/app/routers/routing.py`
4. **Dejar abierto el Word técnico:** `entrega/Especificacion_Tecnica_ViaClara_PERA_DN-WP-EO.docx` en las páginas de los diagramas UML (páginas 10–14).
5. **Dejar la red en estado limpio antes de empezar:** asegurarse de que ningún tramo haya quedado cerrado de ensayos previos (`Rev.` sincronizada con 331 destinos activos).

---

## 3. Escaleta Minuto a Minuto (10:00 exactos)

| Bloque | Tiempo | Duración | Responsable | Qué se muestra en pantalla |
|---|---|---|---|---|
| **1. Portada UPC y Arquitectura Real** | 0:00 – 1:20 | 1:20 | **Donaldo Noriega** | Portada UPC + Diagrama de Clases y Despliegue (`arq_clases_y_despliegue.png`) |
| **2. Motor Nativo C++20 y API Docker VPS** | 1:20 – 3:15 | 1:55 | **Donaldo Noriega** | `min_heap.h`, `network_engine.h`, `fuel_cost.h` + `/api/v1/health` y Swagger `/docs` |
| **3. Demo VíaClara: Viaje, Municipios y Mapas** | 3:15 – 5:20 | 2:05 | **William Peñaranda** | Pantalla del celular (pestaña **Viaje**): Codazzi, Barranquilla (2 rutas), Offline, Leticia |
| **4. Desvíos en Vivo y Modo Técnico PERA** | 5:20 – 7:05 | 1:45 | **William Peñaranda** | Pestaña **Desvíos** (cierre vial) + **Modo Técnico** (Dijkstra paso a paso + Piloto OSM) |
| **5. Dashboard Peajes (Python) y CRUD / Sesión Vacía** | 7:05 – 8:55 | 1:50 | **Edinson Olivero** | Pestaña **Peajes** (`fl_chart`), `storage/statistics.py` + Pestaña **Ajustes** (CRUD, JSON, T18) |
| **6. Word UML, Pruebas y Cierre UPC** | 8:55 – 10:00 | 1:05 | **Todos (cierra Edinson/Donaldo)** | `Especificacion_Tecnica_ViaClara_PERA_DN-WP-EO.docx` (UML + tabla pruebas) + cierre UPC |

---

## 4. Guion Detallado y Parlamentos Guía

### Bloque 1 · Portada Institucional UPC y Arquitectura Real (`0:00 – 1:20` · Donaldo Noriega)
- **En pantalla:** Portada del documento Word (escudo/título **Universidad Popular del Cesar · Grupo 5**) y luego el diagrama `arq_clases_y_despliegue.png`.
- **Qué explicar (guía hablada):**
  > *"Buenos días profesor Adith Pérez. Somos Donaldo Noriega, William Peñaranda y Edinson Olivero, del Grupo 5 de Estructura de Datos de la Universidad Popular del Cesar, período 2026-2. Hoy presentamos **VíaClara**, nuestra implementación en producción del proyecto **PERA** — Programa Estadístico de Rutas de Automóviles en Colombia."*
  >
  > *"Aprovechando la libertad creativa y arquitectónica del parcial, en lugar de entregar dos scripts de consola desconectados, diseñamos un sistema integrado en tres capas reales: un **motor nativo de grafos en C++20** integrado vía `pybind11`, un **backend modular en Python con FastAPI y SQLite** desplegado 24/7 en un contenedor **Docker en un servidor VPS** (`155.133.22.12:8765`), y una **aplicación móvil Android en Flutter** que cualquier conductor puede instalar y usar desde cualquier red sin cable USB."*
  >
  > *"Además, fuimos más allá de las 32 capitales: integramos **331 destinos reales** en los **33 departamentos** (las 32 capitales más 299 municipios, incluyendo los **25 municipios del Cesar**), **870 tramos dirigidos** con trazados reales OSRM y **135 estaciones oficiales de peaje ANI e INVÍAS**."*

---

### Bloque 2 · Motor Nativo C++20 y API Docker en Producción (`1:20 – 3:15` · Donaldo Noriega)
- **En pantalla:**
  1. Abrir `core_cpp/network_engine.h` (mostrar `AdjacencyNode` y `adj_out_` / `adj_in_`).
  2. Abrir `core_cpp/min_heap.h` (mostrar `push`, `pop`, `sift_up`, `sift_down`).
  3. Abrir `core_cpp/fuel_cost.h` (mostrar el cálculo entero `int64` en centavos de COP).
  4. Cambiar al navegador: `http://155.133.22.12:8765/api/v1/health` y `http://155.133.22.12:8765/docs`.
- **Qué explicar (guía hablada):**
  > *"En el núcleo C++20 (`core_cpp/`) resolvemos el modelamiento con un **multigrafo dirigido por listas de adyacencia explícitas** (`AdjacencyNode`). Frente a una matriz de adyacencia O(V²), esto mantiene la memoria en O(V + E) y soporta corredores paralelos y peajes en un solo sentido."*
  >
  > *"En lugar de duplicar tres grafos que puedan desincronizarse al editar datos, mantenemos una **única red canónica** y proyectamos cinco criterios de peso sobre Dijkstra: **distancia, tiempo, gasolina, peajes y costo total**. La cola de prioridad es un **`MinHeap` binario implementado manualmente** en `min_heap.h` con complejidad O(log n), sin depender de `std::priority_queue`."*
  >
  > *"También incluimos un **autómata Aho-Corasick** para restricciones de giro, un **filtro BFS previo** que impide reportar mínimos falsos cuando faltan tarifas, y **aritmética monetaria entera exacta en `int64`** (`fuel_cost.h`) sin errores de punto flotante. En el grafo de 331 destinos los 5 recorridos tardan entre **0,21 y 0,44 milisegundos**."*
  >
  > *"Como ven aquí en vivo en `155.133.22.12:8765/api/v1/health`, el motor C++20 corre compilado en Linux dentro de Docker con solo **44 MB de RAM**, con `synchronized: true` verificando por SHA-256 que la memoria RAM y SQLite están 100 % sincronizados. Y aquí en `/docs` están todos los endpoints REST documentados en Swagger. Ahora le doy paso a William para la demostración en vivo de VíaClara."*

---

### Bloque 3 · Demo VíaClara: Viaje, Municipios, Peajes y Mapas (`3:15 – 5:20` · William Peñaranda)
- **En pantalla:** Celular Android corriendo **VíaClara** (`Viaje`).
- **Acciones exactas en vivo:**
  1. Mostrar la ruta inicial **`Valledupar → Barranquilla`** en el mapa real **Esri World Street Map** con relieve de la Sierra Nevada y los 6 peajes numerados.
  2. Tocar **`Menos peajes`** en la barra de criterios para demostrar en vivo que el grafo cambia a otra ruta real (`vía Riohacha–Santa Marta`, `470,9 km`, `5 peajes`, `\$ 56.200`) frente a **`Más económica`** (`vía Bosconia–Ciénaga`, `305,7 km`, `6 peajes`, `\$ 64.400`, total `\$ 162.215,04`).
  3. Tocar el chip **`Valledupar → Codazzi`**: mostrar la cobertura municipal del Cesar (`63,5 km`, `1 h 5 min`, peaje real **San Diego** `\$ 7.400`, total `\$ 27.712,64`).
  4. Pulsar el botón flotante **`Mapa` → `Offline`** (y volver a **`Mapa`**) para demostrar que el mapa funciona incluso sin conexión usando la red vectorial local.
  5. Tocar **`Editar`** en el perfil del vehículo, cambiar la categoría de **`Auto`** a **`3–4E`** (o ajustar `km/L`), pulsar **`Aplicar y recalcular`** y mostrar la actualización inmediata de peajes y gasolina (luego volver a `Auto`).
  6. Elegir **`Bogotá → Leticia`** (o `San Andrés`) para demostrar la respuesta honesta **`Sin ruta terrestre` (`no_route`)** sin inventar enlaces falsos.
- **Qué explicar (guía hablada):**
  > *"Gracias Donaldo. Aquí tenemos **VíaClara** instalada directamente en Android consumiendo la API del servidor en tiempo real. Al abrir `Valledupar → Barranquilla`, vemos el relieve real de la Sierra Nevada, los 6 cobros de peaje numerados y el costo total exacto: `\$ 162.215,04`. Si toco **Menos peajes**, el motor C++20 encuentra automáticamente una segunda ruta real por Riohacha y Santa Marta ahorrando en peajes (`\$ 56.200`), aunque sube la gasolina y el tiempo."*
  >
  > *"Como incluimos los 25 municipios del Cesar, si selecciono **Valledupar → Agustín Codazzi** vemos el trazado exacto por La Paz y San Diego con su peaje real de `\$ 7.400`. Además, con un toque cambiamos entre mapa detallado en línea y modo **Offline** sin conexión. Si editamos el vehículo a camión de 3–4 ejes, se recalculan gasolina y tarifas oficiales al instante. Y si consultamos **Bogotá → Leticia**, el grafo responde con honestidad `Sin ruta terrestre`."*

---

### Bloque 4 · Desvíos en Vivo y Modo Técnico PERA (`5:20 – 7:05` · William Peñaranda)
- **En pantalla:** Pestaña **Desvíos** y luego **Ajustes → Modo Técnico · PERA (Parcial 3)**.
- **Acciones exactas en vivo:**
  1. Con **`Valledupar → Barranquilla`** seleccionado, tocar **`¿Cierre en la vía? Simular desvío`** (o pestaña **Desvíos**).
  2. Pulsar **`Cerrar vía`** en `Valledupar → Bosconia`: mostrar cómo aparece arriba la alerta roja **`Vías cerradas actualmente`** y el desvío se recalcula en el acto en el grafo y en el mapa. Pulsar **`Reabrir`** para restaurar el tramo (dejar la red limpia).
  3. Ir a **Ajustes**, desplegar **`Modo Técnico · PERA (Parcial 3)`** y activar **`Mostrar controles técnicos en toda la app`**.
  4. Abrir **`Piloto OSM Forense · La Cordialidad`**: mostrar **Cartagena → B/quilla** (`111,9 km`, Bayunca `\$ 12.600` + Galapa `\$ 13.300` = `\$ 25.900`, total `\$ 61.721,44`) y cambiar a **B/quilla → Cartagena** (orden inverso de peajes). Cerrar el modal.
  5. Volver a **Desvíos** y presionar **Play** en el reproductor de **Dijkstra (`MinHeap`)** mostrando en vivo la animación de nodos evaluados y aristas relajadas emitidas directamente por C++20.
- **Qué explicar (guía hablada):**
  > *"En la pestaña **Desvíos**, un conductor puede simular un derrumbe o cierre real: al cerrar `Valledupar → Bosconia`, se ejecuta una mutación atómica en SQLite + RAM y C++20 recalcula el desvío inmediato; al reabrirlo, vuelve a la ruta principal."*
  >
  > *"Para que la app luzca como un producto limpio sin perder ninguna herramienta académica del parcial, creamos el **Modo Técnico (PERA · Parcial 3)** en Ajustes. Al activarlo podemos abrir el **Piloto Forense OSM de La Cordialidad** —con 9.358 nodos, 16.533 aristas y 458 restricciones de giro auditadas contra resoluciones 2026— y, en **Desvíos**, reproducir paso a paso la traza real de relajación del algoritmo **Dijkstra** generada por nuestro `MinHeap` en C++20. Le cedo la palabra a Edinson."*

---

### Bloque 5 · Dashboard de Peajes (Python), CRUD y Sesión Vacía (`7:05 – 8:55` · Edinson Olivero)
- **En pantalla:** Pestaña **Peajes**, breve vistazo a `storage/statistics.py`, y pestaña **Ajustes** (`General`, `Destinos`, `Tramos`, `Peajes`).
- **Acciones exactas en vivo:**
  1. En **Peajes**, mostrar la tarjeta de cobertura (`84 %` capitales conectadas + 299 municipios, `331 destinos`, `435 corredores`, `135 peajes`), el histograma de tarifas y el ranking de corredores más costosos y peajes por departamento.
  2. Cambiar el selector de vehículo de **`Auto`** a **`3–4E`** mostrando que las métricas e histogramas se recalculan en vivo desde el endpoint Python `/api/v1/statistics?category=III`.
  3. Mostrar brevemente `storage/statistics.py` en el editor confirmando que Python hace toda la estadística descriptiva (mínimo, promedio, mediana, máximo, desviación estándar, histogramas y conteo explícito de nulos excluidos sin reemplazar `null` por `0`).
  4. Volver a la app en **Ajustes**:
     - Mostrar el cambio rápido entre **Colombia Completa (331)** y **Principales Capitales (32)**.
     - Entrar a sub-pestañas **`Destinos`**, **`Tramos`** y **`Peajes`**: mostrar el formulario **`Nuevo`** / **`Editar tarifa`** y explicar la protección referencial `R18` (no deja borrar una capital con tramos activos) y el control de revisión optimista `HTTP 409`.
     - Pulsar **`Exportar respaldo`** (muestra el toast confirmando copia del JSON canónico) y señalar **`Importar archivo`** (con vista previa validada en C++20 antes del commit).
     - En **`Modo Técnico`**, señalar **`Iniciar vacío (sin datos precargados)`** explicando cómo cumple la Nota 10 del enunciado (sesión `rev. 0` sin autocarga, verificada también en pruebas automatizadas `T18`). *(Recomendación: no vaciar el VPS en vivo si el profesor va a entrar luego, o si se muestra, recargar inmediatamente `Colombia Completa` antes de terminar!)*
- **Qué explicar (guía hablada):**
  > *"Gracias William. En la pestaña **Peajes** tenemos el **Dashboard estadístico descriptivo**: todas las estadísticas —mínimo, promedio, mediana, máximo, histogramas de tarifas y distancias, y rankings por departamento y corredor— se calculan en **Python** (`storage/statistics.py`) respetando los valores nulos sin convertirlos en cero, y se visualizan en Flutter con `fl_chart`. Al cambiar la categoría a 3–4 ejes, toda la estadística nacional se actualiza al instante."*
  >
  > *"En **Ajustes** gestionamos todo el ciclo CRUD sobre **Destinos, Tramos y Peajes** con respaldo en SQLite (7 migraciones `STRICT`). Cabe aclarar que el punto 5 del enunciado menciona productos, grupos e investigadores como remanente de otro taller; nosotros documentamos ese hallazgo y aplicamos todas las operaciones de inserción, edición, desactivación, validación y eliminación controlada sobre nuestras entidades viales reales, con control de concurrencia optimista (`409`) y protección referencial."*
  >
  > *"Finalmente, contamos con **Exportar respaldo** e **Importar archivo** en formato JSON canónico (`pera_colombia_municipios_v2.json`) y, dentro de Modo Técnico, el botón **Iniciar vacío** para decidir si arrancar con datos cargados o desde cero."*

---

### Bloque 6 · Documento Técnico UML, Pruebas y Cierre UPC (`8:55 – 10:00` · Todos)
- **En pantalla:** Desplazarse rápido por las páginas 10–14 (`5 diagramas UML`) y página 20 (`Tabla de pruebas`) de `Especificacion_Tecnica_ViaClara_PERA_DN-WP-EO.docx`, terminando en la portada institucional UPC.
- **Qué explicar (guía hablada):**
  > **Edinson / William:** *"En el documento Word de especificación técnica entregamos la trazabilidad completa del taller, la complejidad Big-O, el diccionario de datos, los diagramas UML de Casos de Uso, Secuencia de consulta y mutación, Estados, Clases C++20 y Despliegue, junto con la matriz de verificación: `CTest` en Windows y Linux, **66 pruebas unitarias en Python**, **7 pruebas de API FastAPI**, **3 pruebas de widgets en Flutter** y una prueba continua de 6 minutos en un teléfono físico con **0 errores**."*
  >
  > **Donaldo (cierre conjunto):** *"Profesor, el APK Release adjunto y la API en `155.133.22.12:8765/docs` quedan activos para que pueda probar **VíaClara** directamente desde su celular o navegador. Muchas gracias por su atención — Grupo 5, Ingeniería de Sistemas, Universidad Popular del Cesar."*

---

## 5. Checklist de Publicación en YouTube y Envío Final

- [ ] Revisar que el video exportado dure entre **9:30 y 10:15 min** y que el audio de los 3 integrantes sea nítido.
- [ ] Confirmar que **Donaldo, William y Edinson** aparecen visibles en cámara durante todo el video y que se ve la identidad institucional de la **Universidad Popular del Cesar**.
- [ ] Subir a YouTube con título: `VíaClara (PERA) — Estructura de Datos Parcial 3 Grupo 5 (2026-2) · UPC`.
- [ ] Configurar visibilidad en **Oculto (No listado)** y probar el enlace en una ventana de incógnito.
- [ ] Pegar el enlace de YouTube y los IDs estudiantiles en `entrega/identificacion_estudiantes.txt` y `entrega/plantilla_correo_entrega.txt`.
- [ ] Enviar correo a `adithperez@unicesar.edu.co` con asunto exacto: `Estructura de datos Parcial 3 Grupo 5 2026-2` antes del **martes 1 de diciembre de 2026 a las 11:59 a. m.**
