# Prueba del grafo dirigido Cartagena Barranquilla

El primer ensayo de distancia ya recorre **captura OSM → borrador SQLite → snapshot JSON → Dijkstra C++ → recorrido y mapa**. Python prepara y persiste la red; la búsqueda se ejecuta en C++ mediante pybind11. No interviene una API de rutas externa durante el cálculo.

La prueba conecta dos accesos de diagnóstico en el área Cartagena–Barranquilla, en ambos sentidos. No representa un viaje entre centros urbanos ni una red aprobada para navegación. El criterio implementado es distancia mínima dentro de la red admitida por el perfil experimental.

## Resultado reproducible

| Comprobación | Resultado |
|---|---|
| Nodos de la revisión | 9.358 |
| Aristas dirigidas | 16.533 |
| Relaciones de restricción capturadas | 678 |
| Secuencias de aristas prohibidas compiladas | 458 |
| Cartagena hacia área de Barranquilla | 111.942 m, 183 aristas |
| Sentido inverso | 112.116 m, 212 aristas |
| Diferencia frente a la longitud geodésica de cada trazado | −4,168 m y −4,674 m; redondeo a metros por arista |
| Integridad SQLite | `ok`, sin errores de claves foráneas |
| Suite Python y binding | 62 pruebas correctas; incluyen 300 consultas comparadas con un oráculo independiente |
| Pruebas C++ independientes de Python | Ejecutable `pera_core_tests` mediante CTest |
| Publicación | Borrador experimental, puntero activo vacío |

La [evidencia de repetición y comprobaciones](evidencia/prueba_grafo_dirigido.json) registra la conservación de filas y del hash del snapshot. Los tiempos locales de búsqueda están en el informe; no constituyen un benchmark de capacidad del servicio.

Artefactos del ensayo:

- [Informe estructurado](../data/validation/pilot_caribe_2026-11-27/directed/report.json).
- [Snapshot exportado desde SQLite](../data/validation/pilot_caribe_2026-11-27/directed/snapshot.json).
- [Trazados GeoJSON](../data/validation/pilot_caribe_2026-11-27/directed/routes.geojson).
- [Mapa de comparación](../data/validation/pilot_caribe_2026-11-27/directed/mapa_comparacion.png).
- [Revisión de restricciones](../data/validation/pilot_caribe_2026-11-27/directed/restriction_reviews.json) y [exclusiones](../data/validation/pilot_caribe_2026-11-27/directed/exclusions.json).

## Fuente y conexiones

La [captura OSM completa](../data/raw/osm_directed_20261128T003133389101Z/manifest.json) contiene 87.717 nodos, 9.421 vías y 678 relaciones. La fecha de base del servicio es `2026-11-28T00:31:15Z`, correspondiente a la tarde del 27 de noviembre en Colombia. Cada objeto conserva su ID, versión y timestamp; el manifiesto conserva consulta, URL, tamaño y SHA-256. Atribución: © OpenStreetMap contributors, ODbL 1.0.

El extracto selecciona vías arteriales, sus enlaces y vías sin clasificación en el rectángulo declarado. Las relaciones incorporan también miembros de otras clases, que el perfil puede excluir. Es una captura acotada, no una garantía de cobertura de todos los caminos posibles.

Dos vías se unen únicamente cuando comparten un ID original de nodo. No se unen por cercanía, cruce visual de líneas o coincidencia de coordenadas. Los vértices intermedios de una misma geometría se comprimen entre cruces, extremos, barreras y anclas. La distancia de cada arista suma los segmentos geodésicos WGS84 y redondea una vez a metros enteros.

Los sentidos proceden de `oneway` y sus excepciones para automóviles. Se aplica el sentido implícito de rotondas y autopistas; una intersección `junction=circular` requiere sentido explícito. Las etiquetas condicionales no soportadas se excluyen. Las barreras sin paso permitido no se atraviesan.

Las reglas siguen la documentación de [oneway](https://wiki.openstreetmap.org/wiki/Key:oneway), [intersecciones circulares](https://wiki.openstreetmap.org/wiki/Tag:junction%3Dcircular) y [restricciones de giro](https://wiki.openstreetmap.org/wiki/Relation:restriction). La interpretación experimental de datos OSM no certifica permisos reales de circulación, dimensiones del vehículo ni restricciones no registradas.

## Anclas y restricciones de giro

Se mantienen las coordenadas solicitadas del diagnóstico previo por La Cordialidad y se selecciona un nodo real de la nueva captura:

| Acceso | Nodo OSM | Coordenada del nodo | Separación de la solicitud |
|---|---|---|---:|
| Cartagena | 1962597241 | −75,4488968; 10,4072086 | 4,132 m |
| Área de Barranquilla | 1014175776 | −74,8336974; 10,9420362 | 13,381 m |

Ambos sentidos usan exactamente los mismos dos nodos físicos. La separación de la solicitud no se añade como un segmento vial inventado. Las revisiones de los anclajes siguen pendientes: deben comprobarse acceso urbano, municipio efectivo y alcance de la ciudad seleccionable.

De las 678 relaciones, 451 generan alguna prohibición dentro del grafo admitido y 227 no tienen una transición aplicable en ese subgrafo. Las 458 prohibiciones resultantes incluyen pares de aristas y secuencias de tres aristas para restricciones con vía intermedia. Las 58 relaciones con vía intermedia de esta captura son prohibiciones de retorno; otros tipos con vía intermedia se rechazan explícitamente hasta implementarlos y probarlos. Las relaciones originales se conservan, incluso cuando no producen una prohibición aplicable.

El motor incorpora un autómata de prefijos de secuencias prohibidas. Dijkstra conserva como estado el nodo y el historial relevante para las restricciones: llegar al mismo nodo por otra vía puede habilitar una continuación diferente. Así se evita el error de tratar todas las llegadas a un cruce como equivalentes.

Las pruebas comparan 300 consultas en 100 grafos aleatorios con un oráculo Python de Bellman–Ford sobre historial explícito. Ese cálculo es exclusivamente una prueba; las búsquedas del ensayo real se realizan en C++.

## Diferencia entre distancia y ruta rápida

El mapa contrasta los recorridos de PERA con las respuestas OSRM archivadas anteriormente. PERA busca distancia mínima; el servicio `route` de OSRM busca una ruta rápida según su perfil y el resultado capturado declara peso `routability`. No se espera igualdad de trazado o distancia entre ambos objetivos. [Documentación oficial de OSRM](https://project-osrm.org/docs/v5.24.0/api/#route-service).

| Sentido | PERA distancia mínima en el subgrafo | Contraste OSRM archivado |
|---|---:|---:|
| Cartagena hacia Barranquilla | 111,942 km | 120,299 km |
| Barranquilla hacia Cartagena | 112,116 km | 118,559 km |

La selección de PERA incluye vías secundarias y tramos urbanos; no obliga a permanecer en una sola carretera nacional. El contraste OSRM no valida independientemente el óptimo de distancia de PERA: el objetivo y el perfil difieren, el servicio no declaró versión de su red y sus coordenadas de ajuste no son idénticas a los nuevos nodos.

La [comparación estructurada](../data/validation/pilot_caribe_2026-11-27/directed/external_comparison.json) conserva esas diferencias. Aún falta una comprobación independiente de transitabilidad del recorrido concreto y del alcance de accesos.

## Peajes y límites que bloquean publicación

En la ida se atraviesan nodos OSM etiquetados Bayunca y Baranoa; en la vuelta aparecen las casetas del sentido opuesto. Se registran como observaciones de barreras, sin asignarlas automáticamente a tarifas.

La nueva fuente etiqueta **Baranoa** cerca del punto que ANI/INVÍAS asocian a **Galapa**, y **Juan Mina** cerca de la coordenada publicada por UTPN para Galapa. Esta es evidencia adicional de un problema de correspondencias; no resuelve por sí sola qué denominación oficial corresponde a cada caseta.

La migración 005 incorpora procedencia OSM por arista, perfil de preparación y secuencias prohibidas. El importador añade las observaciones de casetas sin fusionarlas con identidades canónicas y abre una incidencia de conciliación. Los precios aceptados anteriormente permanecen intactos.

Los totales de peajes, combustible, costo total y tiempo son `null`. Todas las aristas del ensayo conservan cobertura de peajes `unknown`; las verificaciones de publicación permanecen pendientes. Un disparador impide validar o publicar una revisión marcada como experimental, aunque alguien intente marcar verificaciones como aprobadas.

La base conserva los borradores anteriores. Cambiar el código/perfil de preparación genera una revisión nueva; repetir exactamente la misma preparación reutiliza la revisión sin duplicar sus filas. No cambia `active_revision_id`.

## Reproducción

Desde `C:\repos\pera_mobile`:

```powershell
$peraPybindDir = python -m pybind11 --cmakedir
cmake -S core_cpp -B .local/routing_build -G "Visual Studio 18 2026" -A x64 "-Dpybind11_DIR=$peraPybindDir" "-DPython_EXECUTABLE=C:/Users/<usuario>/AppData/Local/Programs/Python/Python312/python.exe"
cmake --build .local/routing_build --config Release
ctest --test-dir .local/routing_build -C Release --output-on-failure
.venv-validation/Scripts/python.exe -m scripts.probe_directed_pilot
.venv-validation/Scripts/python.exe -m unittest discover -s tests -v
python -m scripts.plot_directed_pilot
```

La prueba usa la captura archivada y no requiere internet. Primero debe existir la carga documental inicial descrita en el documento 09. En otra máquina se adapta el generador y la ruta de Python. El entorno de compilación usa [requirements-native-build.txt](../requirements-native-build.txt); la preparación usa [requirements-validation.txt](../requirements-validation.txt). El gráfico utiliza [requirements-plotting.txt](../requirements-plotting.txt) en el intérprete que lo ejecuta; no forma parte de las dependencias del motor.

Para una captura nueva se usa `scripts.capture_directed_pilot`, con el endpoint explícito y respetando sus condiciones. Se preservaron también los intentos fallidos. Las consultas de rutas del ensayo no descargan datos.

El siguiente avance es revisar las correspondencias de casetas y los accesos, verificar la transitabilidad de los tramos seleccionados y definir el modelo de tiempos. Con esas decisiones se podrá construir una revisión apta para la API y el primer flujo Flutter; el experimento actual todavía no constituye ese producto.
