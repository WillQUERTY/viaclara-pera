# Validación de datos del piloto Caribe

Revisión al 27 de noviembre de 2026, America/Bogota. Alcance: corredores Cartagena–Barranquilla por La Cordialidad, código 9006, y Vía al Mar, código 90A01, para vehículos de categoría I ordinaria.

**Resultado: cinco tarifas de referencia aprobadas y varios usos de datos rechazados. El conjunto todavía no está aprobado como grafo para calcular viajes.** La revisión distingue aprobar un precio, comprobar geometría y demostrar un recorrido transitable; una comprobación no sustituye a las otras.

## Resultados y archivos

| Archivo | Contenido |
|---|---|
| [Informe estructurado](../data/validation/pilot_caribe_2026-11-27/validation_report.json) | Comprobaciones de tarifas, coordenadas, conectividad y condiciones de publicación. |
| [Tarifas de referencia aprobadas](../data/validation/pilot_caribe_2026-11-27/approved_reference_tariffs.json) | Cinco valores de categoría I, con procedencia y límites de uso. |
| [Registro de revisión de fuentes](../data/reviews/pilot_caribe_2026-11-27.json) | Transcripciones revisadas visualmente, hashes y usos rechazados. |
| [Contraste de conducción](../data/validation/pilot_caribe_2026-11-27/driving_reference_report.json) | Cuatro recorridos de un modelo externo, aceptados solo como referencias de validación. |

La aprobación de tarifas se refiere al escenario revisado el 27 de noviembre. No certifica automáticamente otras fechas, categorías, beneficios especiales ni todos los pasos de un recorrido.

## Tarifas contrastadas

| Estación | Categoría I en COP | Evidencia y resultado |
|---|---:|---|
| Bayunca | 12 600 | Resolución 20263040027835, página 17, tabla final al usuario; coincide con recaudador, ANI e INVÍAS. |
| Galapa, carretera 9006 | 13 300 | Misma resolución, página 21; coincide con las tres publicaciones tarifarias. La ubicación del recaudador queda en conflicto. |
| Marahuaco | 22 200 | Coinciden operador Ruta Costera y ANI; referencia observada con alcance de fecha de revisión. |
| Puerto Colombia | 20 700 | Coinciden operador y ANI, bajo el mismo alcance. |
| Papiros | 0 | Suspensión para categorías I y II respaldada por resolución numerada y firmada; no es un cero asumido por ausencia de datos. |

La [resolución de Autopistas del Caribe](../data/raw/pilot_extra_20261127T233900168441Z/caribe_final_20263040027835.pdf) presenta importes finales con FOSEVI y redondeo; no se agrega el aporte una segunda vez. La [resolución de Papiros](../data/raw/pilot_20261127T233649015239Z/papiros_signed_20263040017945.pdf), páginas 8 y 9, respalda doce meses de suspensión desde el 12 de mayo de 2026. El modelo representa ese intervalo como `[2026-05-12, 2027-05-12)` y limita las categorías.

Se contrastó también el documento del Ministerio con campos `RAD_S` sin completar. Se conserva como borrador y se rechaza como autoridad final; no reemplaza al acto numerado firmado. Los hashes vinculan la transcripción con el archivo revisado. Las páginas de [Ruta Costera](https://rutacostera.co/peajes/) y del [recaudador nacional](https://utpeajesnacionales.com.co/peajes-y-tarifas/) se preservaron como capturas originales.

## Coordenadas y atributos conflictivos

| Dato | Comprobación | Decisión |
|---|---|---|
| Punto de Bayunca | Recaudador e INVÍAS difieren aproximadamente 8,14 m; ANI coincide con INVÍAS. | Pasa la comprobación de consistencia espacial. No basta para demostrar cada cobro. |
| Punto de Galapa | Recaudador e INVÍAS difieren aproximadamente 10 178 m; ANI coincide con INVÍAS. | Ubicación en conflicto; no trasladar automáticamente el punto del recaudador al grafo. |
| Sector de Bayunca en INVÍAS | El registro contiene `Los Llanos - Tarazá`; el acto firmado sitúa la estación en Bayunca–Clemencia. | Rechazar ese campo descriptivo y conservar ambos valores con procedencia. |
| Galapa y Galapa 02 | Tienen distinta ubicación, código vial, identidad y precio. | Mantener estaciones distintas; no fusionar por nombre parecido. |

Los puntos gubernamentales quedan a unos 1–23 m de alguna geometría de su corredor. Esta cercanía es una comprobación geométrica, no una prueba suficiente de que el vehículo atraviese una caseta cobrable ni de que lo haga en determinado sentido.

El umbral de 25 m compara dos publicaciones del mismo punto. No se usa para conectar extremos de carreteras, unir calzadas, decidir descuentos ni certificar cobertura de peajes.

## Cobertura del filtro y topología

Se repitió la captura seleccionando `codigotramo IN ('9006','90A01')`. Esto recuperó 14 objetos y permitió comprobar el conteo. El filtro anterior por `ruta` había omitido el objeto 560: tiene código 90A01 y `ruta` en blanco. Se rechaza interpretar los 59 objetos de la primera captura como cobertura completa de estos corredores.

La inspección de las geometrías usa coordenadas EPSG:4326, longitudes geodésicas WGS84 y coordenadas redondeadas a ocho decimales para identificar coincidencias. No añade segmentos para cerrar huecos. La proyección EPSG:9377 se utiliza para medir cercanía a líneas, con orden de ejes explícito. Los vértices de dibujo no son automáticamente los vértices que tendrá el grafo C++.

| Comprobación geométrica | Carretera 9006 | Carretera 90A01 |
|---|---:|---:|
| Objetos capturados | 3 | 11 |
| Vértices de coordenadas | 60 837 | 16 055 |
| Componentes sin orientación | 3 | 2 |
| Longitud de todas las líneas | 150,605 km | 147,619 km |
| Anclas de diagnóstico conectadas sin orientación | Sí | No |

Las anclas son puntos de los objetos oficiales señalados en el informe; todavía no son puntos canónicos de origen y destino aprobados para las ciudades. En Vía al Mar, el ancla seleccionada en el objeto 287 pertenece a un componente separado del ancla de Cartagena. Los extremos colgantes más próximos de esos componentes distan unos 16,36 m. Ese resultado no demuestra que falte una carretera real: puede revelar un ramal, una unión ausente en la captura o una elección de ancla inadecuada. Se rechaza cerrarlo por proximidad.

La suma de líneas incluye calzadas paralelas, accesos y enlaces. Se rechaza usarla como longitud de un viaje. La conexión sin orientación tampoco demuestra permiso de circulación, acceso correcto a puentes o giros permitidos.

El [operador del proyecto](https://rutacostera.co/conoce-la-ruta/) distingue una longitud nominal de corredor de 109,9 km para 90A01 y otra carretera de 36,7 km. Usar los 146,6 km del proyecto completo como distancia de Vía al Mar queda rechazado. La longitud nominal tampoco se convierte automáticamente en distancia exacta entre centros urbanos.

## Contraste independiente de recorridos

Se consultó OSRM con perfil `driving`, sin forzar los puntos de peaje como paradas, entre las anclas declaradas de cada corredor. Se respetó el límite de una petición por segundo del servidor de demostración. El servicio se utilizó para contrastar datos; no sustituye al futuro motor C++ y no se incorporó a consultas de producción. [API](https://project-osrm.org/docs/v5.24.0/api/), [condiciones del servidor de prueba](https://github.com/Project-OSRM/osrm-backend/wiki/Demo-server).

| Recorrido de referencia | Distancia del modelo | Tiempo estimado del modelo |
|---|---:|---:|
| Cordialidad, Cartagena hacia Barranquilla | 120,299 km | 5 197,4 s |
| Cordialidad, sentido inverso | 118,559 km | 5 067,6 s |
| Vía al Mar, Cartagena hacia Barranquilla | 115,496 km | 6 460,8 s |
| Vía al Mar, sentido inverso | 112,025 km | 6 301,2 s |

Las longitudes reportadas concuerdan con las geometrías del modelo dentro del 0,001 %. Los puntos iniciales y finales se ajustaron a la red del servicio menos de 3 m. Se acepta esa consistencia interna para crear casos de contraste. Los tiempos son estimaciones del modelo, no mediciones de tráfico real.

Se rechazan tres usos de estos resultados:

- Igualar ida y regreso por comodidad. Los resultados son diferentes para las anclas consultadas.
- Comparar ambos corredores como viajes con idénticos puntos físicos: cada corredor usa accesos distintos y faltan las conexiones urbanas comunes.
- Presentarlos como verdad vial actual o como resultados de PERA. No se devolvió `data_version`; la fecha de descarga no prueba la fecha de la red.

La cercanía del recorrido externo a estaciones conocidas tampoco certifica que la lista de cobros esté completa. Se intentó contrastar IDs de sus anotaciones con nodos de OSM: hubo diferencias de coordenadas y un identificador normalizado devolvió `Gone`. La correspondencia por índice no se acepta para importar el grafo. No se atribuye el problema a una causa única sin comprobarla.

## Regla de costo que exige un cambio de modelo

La publicación de Ruta Costera describe beneficios por pago previo, sentido y ventanas temporales. En esos casos el costo del siguiente peaje depende de la historia del viaje, no solo de una arista.

La primera versión del motor podrá optimizar costos estáticos cuando la combinación de fecha, vehículo y corredor lo permita. Para reglas que dependan del historial debe devolver `unsupported_cost_rule` o `insufficient_data` hasta implementar y verificar un modelo que las represente. No puede sumar todas las tarifas, omitir beneficios o eliminar alternativas silenciosamente y afirmar que obtuvo el costo mínimo global.

Esta limitación se incorporó a los documentos de arquitectura y contratos. Python prepara evidencia y reglas declarativas; C++ valida si el criterio es compatible y evalúa las reglas soportadas. No se desplaza la búsqueda de rutas a Python para resolver este caso por fuera del motor.

## Condición de publicación

El validador mantiene `routable_release_approved: false`. La orden `--require-routable` termina con código 2 para impedir publicar el conjunto como red aprobada.

Para cerrar esa condición se requiere:

1. Elegir y documentar anclas físicas comunes de las ciudades y sus accesos al corredor.
2. Obtener o reconstruir una topología dirigida con fuente identificable; revisar los enlaces y los IDs, sin inferirlos del orden de las líneas.
3. Verificar el recorrido ordenado, la distancia por sentido y todos sus pasos cobrables.
4. Declarar cómo se estima el tiempo y qué limitaciones tiene.
5. Comprobar que las reglas tarifarias de la fecha y categoría estén soportadas por el modelo de costo.

La siguiente preparación debe usar una fuente de red dirigida con versión o captura reproducible de sus objetos. Las capturas actuales y el contraste OSRM sirven para detectar errores y verificar resultados, pero no reemplazan ese conjunto dirigido. No se genera una carpeta `releases` a partir de estos informes.

## Reproducción y pruebas

Desde la raíz del proyecto:

```powershell
python -m venv .venv-validation
.venv-validation/Scripts/python.exe -m pip install -r requirements-validation.txt
.venv-validation/Scripts/python.exe scripts/validate_pilot_data.py
.venv-validation/Scripts/python.exe scripts/validate_driving_references.py
.venv-validation/Scripts/python.exe -m unittest discover -s tests -v
.venv-validation/Scripts/python.exe scripts/validate_pilot_data.py --require-routable
```

Los análisis se repiten sobre capturas archivadas, sin conexión. Las transcripciones de PDF se revisaron visualmente y quedan vinculadas a SHA-256; no se presentan como un extractor PDF automático. Pasaron 21 pruebas, incluyendo tarifas ambiguas, borrador frente a resolución final, vencimiento de la suspensión, conflicto de coordenadas, geometría y tiempo inconsistentes, y bloqueo de publicación incompleta. El código 2 del último comando es el resultado esperado para este conjunto.
