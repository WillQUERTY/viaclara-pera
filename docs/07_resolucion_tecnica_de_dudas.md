# Resolución técnica de dudas de PERA

Fecha: 27 de noviembre de 2026. Alcance: comprobar fuentes y herramientas, cerrar decisiones de precisión y documentar límites comprobados. Las pruebas están en `spikes`; todavía no constituyen el motor de rutas ni la aplicación final.

## Estado de los puntos técnicos

| Punto | Resultado | Qué queda |
|---|---|---|
| P04 Red vial | Se capturaron 59 objetos de las rutas 80, 88 y 90, con geometría solicitada y recibida en EPSG:4326. | La fuente no trae un campo explícito de sentido y 58 objetos dicen `No Revisado`. Falta construir y revisar la topología; no hay todavía un grafo real aprobado. |
| P05 Peajes ANI | Se encontró un servicio oficial operativo y se contrastaron sus 125 ubicaciones con 1228 filas tarifarias. Hay 117 coincidencias por ID y nombre normalizado. | Ocho ubicaciones sin tarifa asociada; revisar vigencia, categorías y cobro por sentido antes de usarlas en rutas. |
| P06 Recurso INVÍAS | Resuelto el acceso: `ax36-cggc` es la visualización y `68qj-5xux` contiene la tabla descargable. Se capturaron 179 filas. | Validar tarifas y estado operativo por registro. La tabla abarca varios administradores, no solo INVÍAS. |
| P07 Combustible | Las APIs públicas históricas fueron comprobadas y descartadas como precio actual. Se encontró una referencia oficial de noviembre de 2026 y se definió un ingreso manual trazable para la primera versión. | Automatización actual de SICOM no confirmada; conversión de la unidad de la referencia requiere confirmar la definición de galón. |
| P08 Herramientas Android | Flutter, Dart, SDK Android, compilación APK e inicio de la app en emulador comprobados. | Dispositivo físico y conexión con el futuro backend requieren una prueba posterior. |
| P09 Bibliotecas | Mapa, gráficos, estado y HTTP probados con dependencias resueltas y lockfile. | Configurar y comprobar el proveedor de teselas y su caché al activar el fondo cartográfico. |
| P11 Precisión | Cálculo monetario entero implementado en una prueba C++ y llamado desde Python; pasó 1006 comparaciones con Decimal y siete rechazos de límites inválidos. | Medir el rendimiento del grafo cuando exista. Los límites de consultas del documento 05 siguen siendo de diseño. |

P01, P02, P03 y P10 siguen dependiendo del criterio académico o de datos del equipo. Ninguna prueba técnica sustituye esas aclaraciones.

## Evidencia de datos capturados

Captura de referencia: `20261127T232103707699Z`.

| Fuente | Captura | Control realizado |
|---|---|---|
| DANE `gdxc-w37w` | 1122 municipios | Paginación completa por conteo y comprobación de fecha de actualización antes y después. |
| ANI `7gj8-j6i3` | 1228 filas, 129 IDs de peaje distintos | Sin claves repetidas peaje/categoría en esta captura. Las fechas de cambio no son uniformes. |
| INVÍAS `68qj-5xux` | 179 filas | Captura completa por conteo; nueve valores de categoría I son cero y no se aprobaron como gratuidad. |
| ANI geográfico alternativo | 125 ubicaciones | Recuperación por IDs y verificación de las páginas; 117 coincidencias candidatas con tarifas. |
| INVÍAS vial, filtro rutas 80, 88 y 90 | 59 objetos | Captura completa del filtro; no equivale a cobertura nacional ni a conectividad verificada. |

El [resumen de auditoría](../data/staging/20261127T232103707699Z/audit_summary.json), los [candidatos de conciliación](../data/staging/20261127T232103707699Z/ani_join_candidates.json) y el [manifiesto de respuestas originales](../data/raw/20261127T232103707699Z/manifest.json) permiten revisar los resultados. Las 34 respuestas originales pasaron verificación SHA-256 y tamaño. La comprobación de conteos y IDs reduce el riesgo de páginas omitidas; no convierte fuentes externas en una transacción conjunta ni garantiza que sus atributos no cambien durante la captura.

El servicio ANI inicialmente registrado en `sig.ani.gov.co/.../3_DatosAbiertos/OpenDataICDE/MapServer/0` devolvió cero registros en esta consulta. Para esta captura se reemplazó por [ANI DatosAbiertos capa 4](https://aniscopiosig-server.ani.gov.co/arcgisserver/rest/services/OpenData/DatosAbiertos/FeatureServer/4), que mantiene `IdPea`, nombre y geometría. La primera captura incompleta para conciliación se conserva como evidencia histórica, sin usarla como dataset activo.

Las ocho ubicaciones sin correspondencia tarifaria son Río Bogotá, Corzo, Los Garzones 2, El Contadero, Niquía, Los Garzones 1, Las Flores y La Esperanza. Un ID ausente no autoriza asignar la tarifa de otro peaje por parecido de nombre.

La tabla INVÍAS contiene 50 filas con administrador `1`, 102 con `2`, 20 con `3`, una con `4`, una con `5` y cinco sin ese dato. Se conserva la codificación original; su interpretación se valida contra el diccionario del servicio antes de fusionar fuentes. No se suman sus 179 filas a las 125 ubicaciones ANI como si todas fueran estaciones diferentes.

## Municipios y coordenadas

Se seleccionaron Barranquilla, Cartagena de Indias, Valledupar, Riohacha y Santa Marta por código DANE como muestra territorial. La fuente entrega coordenadas con coma decimal. El adaptador específico convierte ese formato, conserva el código como texto y rechaza separadores ambiguos y coordenadas fuera de rango.

La [muestra normalizada](../data/staging/20261127T232103707699Z/territorial_sample_normalized.json) conserva números decimales como texto exacto en staging. Sus puntos son referencias municipales; todavía no están aprobados como accesos a la red vial. No se asume que representan el centro de la ciudad ni un cruce utilizable.

## Decisión sobre combustible

El Ministerio de Minas y Energía enlaza [precio mes combustible](https://www.datos.gov.co/Minas-y-Energ-a/precio-mes-combustible/gjy9-tpph) y [Precios Combustibles 2017-1](https://www.datos.gov.co/Econom-a-y-Finanzas/Precios-Combustibles-2017-1-/x6id-4v3g) desde su [catálogo oficial](https://www.minenergia.gov.co/es/ministerio/gestion/gestion-informacion/datos-abiertos/). En la consulta directa, el primer conjunto llega a período 2022 y el segundo a fecha de registro 13 de mayo de 2018. Tener API no los hace adecuados para cotizar un viaje de 2026.

La [Circular CREG 371 de 2026](https://gestornormativo.creg.gov.co/gestor/entorno/docs/originales/Circular_CREG_371_2026/Circular_CREG_371_2026.pdf) publica referencias desde el 1 de noviembre para trece ciudades. Se conservó el [PDF original](referencias/Circular_CREG_371_2026.pdf), su [hash y procedencia](evidencia/creg_371_source.json) y una [muestra transcrita](../data/staging/20261127T232103707699Z/creg_reference_sample.json) de Barranquilla y Cartagena, revisando visualmente la página 3.

Esas referencias tienen alcance por ciudad y no representan el precio de cualquier estación. La muestra mantiene la unidad `gal` del documento y no se convierte silenciosamente a litros. Para calcular en la primera versión se admite un precio explícito en COP/L, con origen y fecha. Cuando se incorpore una referencia por galón, el operador debe especificar su definición y conservar el factor de conversión. No se rellena Valledupar, Riohacha o Santa Marta con el promedio de las trece ciudades.

## Decisión de precisión numérica

El núcleo recibirá distancia en metros enteros, rendimiento en metros por litro enteros y precio en centavos COP por litro enteros. El formulario permite rendimiento en km/L con hasta tres decimales y lo convierte exactamente a m/L. Esta representación elimina la dependencia de números binarios de punto flotante para decidir el redondeo monetario.

```text
numerador = distancia_m * precio_centavos_por_litro
cociente, resto = división_entera(numerador, rendimiento_m_por_litro)
costo_centavos = cociente + (2 * resto >= rendimiento_m_por_litro)
```

Se redondea por arista y después se suman centavos. La prueba admite distancia de 0 a 5 000 000 m, rendimiento de 100 a 1 000 000 m/L y precio de 1 a 10 000 000 centavos/L. El numerador no supera `5e13`, dentro de `int64`. El grafo exigirá distancia positiva en sus aristas; el cero del contrato numérico permite el caso trivial origen igual a destino.

Estos límites son decisiones iniciales del producto. El motor completo deberá comprobar también sumas de recorrido y límites de tarifas. La prueba numérica no implementa Dijkstra ni mide capacidad del backend. [Código C++ de prueba](../spikes/numeric_contract/numeric_probe.cpp), [resultado](evidencia/numeric_contract_result.json).

## Herramientas y selección Flutter

Se comprobó Flutter 3.44.6, Dart 3.12.2, Android SDK 36.1.0, Python 3.12.7, MSVC y pybind11 3.1.0. `flutter doctor` no reportó incidencias. Hay un AVD `Pixel_9_Pro_2`; la comprobación inicial no detectó teléfono Android físico. [Diagnóstico](evidencia/flutter_doctor.txt).

| Función | Selección probada | Evidencia |
|---|---|---|
| Mapa y polilínea | `flutter_map` 8.3.2 y `latlong2` 0.10.1 | Construcción del widget sin teselas y sin red. |
| Gráficos | `fl_chart` 1.3.1 | Construcción de barras en el mismo test. |
| Estado | `flutter_riverpod` 3.5.0 | Proveedor consumido por la vista de prueba, sin generación de código. |
| HTTP | `http` 1.6.0 | Respuesta controlada con MockClient; no implica conexión con el futuro backend. |

El [lockfile](../spikes/flutter_probe/pubspec.lock) fija las versiones resueltas. Pasaron dos tests y `flutter analyze`; se generó una APK debug con las bibliotecas. [Resultado de compilación](evidencia/flutter_probe_result.json).

La APK se instaló y abrió correctamente en el AVD `Pixel_9_Pro_2`, arrancado sin ventana y en modo de solo lectura para esta prueba. Se comprobó el proceso de la app, se revisó su pantalla y no aparecieron errores de nivel E en la consulta de logs de ese proceso. El emulador se cerró al terminar. [Ejecución Android](evidencia/android_runtime_probe.json), [captura de pantalla](evidencia/android_probe.png). Esto no prueba todavía una conexión real con el backend.

Se mantiene `flutter_map` por permitir separar dibujo y proveedor cartográfico. El fondo se configurará por entorno. Las pruebas actuales no consumen teselas públicas, no prueban su caché y no autorizan precarga de mapas. [Documentación del mapa](https://docs.fleaflet.dev/).

## Reproducción

Desde `C:\repos\pera_mobile`:

```powershell
python scripts/audit_sources.py
python scripts/check_capture.py 20261127T232103707699Z
python -m unittest discover -s tests -v

$peraPybindDir = python -m pybind11 --cmakedir
cmake -S spikes/numeric_contract -B .local/numeric_build -G "Visual Studio 18 2026" -A x64 "-Dpybind11_DIR=$peraPybindDir" "-DPython_EXECUTABLE=C:/Users/<usuario>/AppData/Local/Programs/Python/Python312/python.exe"
cmake --build .local/numeric_build --config Release
python spikes/numeric_contract/verify.py --module-dir .local/numeric_build/Release

Set-Location spikes/flutter_probe
flutter pub get
flutter test
flutter analyze
flutter build apk --debug
```

En otro equipo se adapta la ruta del intérprete y el generador CMake. La auditoría de fuentes genera una captura nueva; `check_capture` verifica la captura archivada indicada sin acceder a internet. Un fallo del servicio externo se registra como error, conserva la evidencia ya descargada y no publica un dataset.

## Siguiente decisión basada en esta evidencia

Preparar un grafo pequeño de corredores revisados antes de aumentar cobertura. La geometría vial capturada sirve de apoyo, pero el sentido, la unión de tramos y los cobros necesitan evidencia adicional. El código de producción se construirá después de definir ese conjunto verificable y formalizar el esquema de intercambio.
