# Modelo relacional y consolidación de datos de PERA

La base de trabajo es SQLite y está en [data/pera.sqlite3](../data/pera.sqlite3). Consolida la evidencia disponible del piloto sin habilitar todavía cálculos de rutas. El modelo separa la identidad de una entidad, lo que cada fuente afirma, las decisiones revisadas y las versiones publicadas para el motor.

Esta separación permite avanzar con información parcialmente resuelta: la tarifa revisada de Galapa puede conservarse mientras su ubicación sigue en conflicto. Una corrección posterior añade una nueva decisión y mantiene las observaciones y versiones anteriores.

## Carga documental inicial

Estas cantidades describen la primera consolidación documental. La [prueba posterior del grafo dirigido](10_prueba_del_grafo_dirigido.md) añade observaciones OSM y revisiones experimentales sin publicar la red.

| Contenido | Cantidad | Alcance |
|---|---:|---|
| Documentos de origen y revisión | 58 | Rutas relativas, URL original, fecha de captura cuando existe, SHA-256 y tamaño. |
| Registros extraídos y transcripciones | 2.748 | Cada registro conserva su documento, localizador y método de extracción. |
| Unidades territoriales DANE | 1.122 | Código DIVIPOLA de cinco caracteres, departamento y tipo publicado. |
| Coordenadas territoriales | 1.122 | Referencias municipales; no son anclajes de acceso vial aprobados. |
| Ciudades del piloto | 5 | Identidades territoriales, sin nodos de acceso aprobados. |
| Identidades de peaje | 6 | Cinco identificadas entre fuentes y Galapa 02 como candidata separada. |
| Observaciones de ubicación de peajes | 306 | 179 INVÍAS, 125 ANI y dos transcripciones de coordenadas UTPN. |
| Observaciones tarifarias | 5.524 | 1.228 ANI y 4.296 campos de categorías INVÍAS; no son todas tarifas vigentes aceptadas. |
| Tarifas de referencia aceptadas | 5 | Categoría I, únicamente para la fecha revisada 2026-11-27. |
| Observaciones de geometría vial | 73 | 59 del filtro inicial y 14 de la captura por código de tramo; pueden repetir objetos entre capturas. |
| Referencias de combustible transcritas | 4 | CREG, en galón de definición pendiente; ninguna convertida a COP/L. |
| Incidencias abiertas | 13 | Diez usos rechazados y tres pendientes de calidad adicionales. |
| Revisiones publicadas y aristas activas | 0 | Existe un borrador documental con sus nueve verificaciones pendientes. |

Las respuestas históricas de combustible y los contrastes externos de conducción están archivados como documentos; el importador inicial no los convierte en precios actuales ni en aristas del motor.

La [evidencia de carga](evidencia/consolidacion_db_2026-11-27.json) y la [repetición sin duplicados](evidencia/consolidacion_db_repetida_2026-11-27.json) conservan los resultados. La suite tiene 49 pruebas correctas, incluidas 28 de persistencia. La integridad SQLite devuelve `ok` y la revisión de claves foráneas no encuentra errores.

## Relaciones principales

El diagrama resume las relaciones; las tablas de asociación y los campos completos están en las [migraciones SQL](../database/migrations/001_relational_foundation.sql).

```mermaid
erDiagram
    publisher ||--o{ source_dataset : publica
    source_dataset ||--o{ source_document : documenta
    import_batch ||--o{ source_document : incorpora
    source_document ||--o{ source_record : contiene
    source_document ||--o{ review_evidence : respalda
    review ||--o{ review_evidence : consulta
    identifier_namespace ||--o{ station_identifier_assignment : identifica
    toll_station ||--o{ station_identifier_assignment : recibe
    review ||--o{ station_identifier_assignment : evalua
    source_record ||--o| station_observation : origina
    station_identifier_assignment o|--o{ station_observation : vincula
    source_record ||--o{ tariff_observation : informa
    category_scheme ||--o{ tariff_category : define
    toll_station ||--o{ tariff_reference : tiene
    tariff_category ||--o{ tariff_reference : clasifica
    review ||--o{ tariff_reference : acepta
    administrative_area ||--o{ territorial_unit : agrupa
    territorial_unit ||--o{ city : identifica
    territorial_unit ||--o{ territorial_coordinate_observation : referencia
    road_corridor ||--o{ road_feature_observation : agrupa
    fuel_price_observation ||--o{ fuel_price_reference : sustenta
    toll_station ||--o{ toll_rule : condiciona
    routing_dataset ||--o{ routing_revision : versiona
    routing_revision ||--o{ revision_node : congela
    routing_revision ||--o{ revision_edge : congela
    routing_revision ||--o{ revision_city : ancla
    routing_revision ||--o{ revision_station : incluye
    routing_revision ||--o{ revision_tariff_reference : selecciona
    routing_revision ||--o{ revision_check : verifica
    quality_issue ||--o{ quality_issue_event : registra
```

## Identidad y correspondencias entre fuentes

Los IDs internos son UUID deterministas independientes de nombres y coordenadas. DIVIPOLA y las claves externas se guardan como texto: `08001` conserva el cero inicial. Los identificadores de ANI, INVÍAS y UTPN pertenecen a espacios separados.

`station_identifier_assignment` relaciona una clave de una fuente con un peaje interno y una revisión. Una corrección usa `supersedes_id`; no modifica la asignación anterior. Cada observación queda vinculada a la asignación concreta utilizada al importarla. Así, corregir una correspondencia no reasigna silenciosamente el historial.

Siete filas INVÍAS carecen de código. Conservan `external_key=NULL`, su registro de origen y una incidencia abierta. No se inventa un código oficial ni se utiliza el nombre como clave primaria. Galapa y Galapa 02 mantienen identidades diferentes.

Las coordenadas de peajes permanecen en `station_observation`. La identidad canónica no tiene una coordenada única que obligue a escoger arbitrariamente entre fuentes. Las ubicaciones utilizables por el motor se fijarán en nodos y pasos de una revisión validada.

La vista `current_toll_station_identity` calcula el estado actual a partir de las correspondencias revisadas. Una candidata puede pasar a identificada mediante una nueva revisión y asignación, sin modificar ni duplicar la identidad del peaje.

## Evidencia y aceptación por campo

`source_document` registra la captura original, mientras `import_batch.recorded_at` registra su consolidación local. Importar hoy un archivo capturado antes no cambia su fecha de observación. Los archivos originales siguen fuera de la base; sus rutas y hashes permiten comprobarlos.

`source_record` conserva el registro recibido como JSON y distingue:

- `native`: registro extraído de una respuesta estructurada.
- `manual_transcription`: dato transcrito de una página o tabla, con su localizador.
- `derived`: resultado de una revisión o transformación local.

Las propiedades operativas se guardan además en columnas y relaciones tipadas. El JSON se reserva para evidencia original, geometrías y condiciones declarativas; las claves, importes, fechas y estados no dependen de interpretar JSON al consultar.

Las observaciones no llevan una aprobación global del peaje. Una `tariff_reference` acepta un importe y una categoría con evidencia, fecha y revisión. La geometría, el sentido de circulación y la aplicación sobre un tramo se comprueban por separado. Las incidencias tienen eventos de apertura o resolución; resolver una no elimina su historia.

## Tarifas, categorías y fechas

Cada `tariff_category` pertenece a un `category_scheme`. El código I del esquema revisado de Ruta Costera y el código I del esquema Caribe son categorías diferentes. La futura clasificación del vehículo deberá mapearse explícitamente a cada esquema.

El importe se guarda en centavos enteros de COP. Por ejemplo, 13.300 COP son 1.330.000 centavos. La contribución FOSEVI ya incluida no se suma otra vez. Un cero observado en la tabla INVÍAS sigue siendo una afirmación de esa fuente; no representa automáticamente una exención aceptada.

Una referencia tarifaria tiene uno de dos alcances excluyentes:

| Alcance | Campos | Uso |
|---|---|---|
| Fecha revisada | `reviewed_for_date` | Se comprobó el importe para ese día. No establece cuándo comenzó o terminó la vigencia. |
| Intervalo efectivo | `effective_from`, `effective_to_exclusive` | La evidencia respalda un intervalo; el extremo final no se incluye. Un final NULL representa intervalo abierto declarado. |

No se admiten referencias actuales solapadas para el mismo peaje y categoría. Una corrección debe señalar la referencia sustituida. Las revisiones históricas conservan el ID y el importe anteriores.

Las cinco referencias actuales están limitadas al 27 de noviembre de 2026. Consultarlas para el día siguiente no devuelve esas cinco tarifas. La suspensión de Papiros sí tiene intervalo documentado: `[2026-05-12, 2027-05-12)`, categorías I y II. Se conserva como regla; la categoría II no recibe un precio ordinario inventado.

Los beneficios por pago anterior se modelan en `toll_rule`, con estación previa, ventana temporal, categorías y condiciones. El beneficio Puerto Colombia → Papiros está registrado como pendiente. Guardarlo no demuestra que el algoritmo C++ lo soporte; la compatibilidad debe verificarse antes de ofrecer un costo mínimo.

## Territorio, geometría y grafo dirigido

`administrative_area` y `territorial_unit` conservan la estructura publicada por DANE. `city` identifica las ciudades seleccionables de la app. `department_capital` exige una revisión explícita y está vacío: la captura municipal no basta para inferir todas las relaciones de capitalidad.

Una coordenada municipal de referencia no es una entrada aprobada a la red. `revision_city` enlazará cada ciudad con un nodo vial de la misma revisión. Los nodos intermedios no necesitan un código DIVIPOLA.

`road_feature_observation` guarda geometrías multipartes de las fuentes. No se suman todas sus líneas como distancia de un viaje ni se convierten automáticamente en conexiones transitables.

El motor recibirá un multigrafo dirigido mediante `revision_node` y `revision_edge`. Cada arista tendrá sus propios extremos y distancia; la arista inversa será independiente. Las claves foráneas compuestas impiden mezclar extremos de revisiones diferentes.

`toll_passage_identity` identifica un movimiento cobrable por un peaje. `revision_toll_passage` lo ubica una vez en una arista y posición de una revisión. Dos movimientos legítimos no se deduplican por compartir peaje. La asignación de pasos deberá comprobarse con sentidos, cobertura y reglas de cobro.

## Combustible y parámetros de consulta

`fuel_price_observation` conserva combustible, ubicación, importe y unidad originales. Las cuatro transcripciones CREG están en `UNSPECIFIED_GAL`: no se convierten silenciosamente a litros. Los informes históricos capturados tampoco se presentan como cotización actual.

`fuel_price_reference` exige una revisión aprobada y una observación con unidad definida. Una aclaración de unidad se incorporará como nueva evidencia y observación; no se reescribe la transcripción anterior.

Rendimiento del vehículo, precio explícito proporcionado por el usuario y fecha de viaje pertenecen a la solicitud de cálculo. No son columnas de una arista ni un precio global compartido por todos los usuarios. El rendimiento se normalizará a m/L enteros y el precio a centavos COP/L según el contrato numérico ya probado.

Esta primera base cubre datos de preparación y revisiones. Perfiles de vehículo, equivalencias de categorías, consultas guardadas, resultados y cuentas de usuario se añadirán por migraciones al implementar sus casos de uso. Cada resultado persistido deberá referenciar la revisión exacta y conservar los parámetros efectivos utilizados.

## Publicación y responsabilidades

`routing_dataset.active_revision_id` solo puede apuntar a una revisión publicada del mismo dataset. Cada revisión pasa por `draft → validated → published`; una versión validada congela sus filas. Las etiquetas de ciudades y peajes se copian a la revisión para conservar su presentación histórica.

Modificar un borrador invalida su hash y sus verificaciones. Para validar se exige hash, al menos dos anclajes de ciudad revisados, aristas activas con distancias y extremos habilitados, evidencia de las referencias seleccionadas y nueve verificaciones aprobadas:

`structure`, `directed_topology`, `anchor_scope`, `distance`, `toll_coverage`, `tariff_applicability`, `time_method`, `cost_rule_support` y `engine_snapshot`.

SQL comprueba relaciones y estados. Los validadores Python y C++ deberán demostrar conectividad, permisos de circulación, geometría, cobertura, aplicabilidad tarifaria y compatibilidad del algoritmo. Marcar una fila como aprobada manualmente no sustituye esa evidencia.

| Componente | Responsabilidad |
|---|---|
| Python | Descargar y archivar; verificar hashes; extraer, normalizar y conciliar; escribir transacciones; gestionar revisiones; exportar el contrato; servir API y estadísticas. |
| C++ | Validar y mantener el snapshot en RAM, ejecutar rutas y costos, comprobar límites numéricos y compatibilidad de reglas. No descarga fuentes ni escribe SQLite. |
| Flutter | Capturar parámetros, mostrar mapas y resultados y solicitar operaciones al backend. No abre la base del servidor ni reproduce las decisiones tarifarias. |
| SQLite | Persistir evidencia y decisiones; aplicar claves foráneas, restricciones y estados; conservar las referencias de cada revisión. |

La vista `active_graph_edge` devuelve cero filas actualmente. El exportador final, la API y el motor aún no están implementados. El cambio de revisión en SQLite y el intercambio del snapshot en RAM necesitarán la recuperación descrita en el documento 02; no son una transacción distribuida.

## Cargas futuras y migraciones

Una nueva captura se añade como documento y registros nuevos. Las coincidencias de claves se revisan; las discrepancias se conservan. Al resolver un campo se añade una revisión y el hecho aceptado correspondiente. Las correcciones usan enlaces de sustitución y los problemas resueltos reciben un nuevo evento.

Para modificar una red publicada se crea un borrador nuevo que copia las identidades y selecciona sus referencias. Se aplican cambios, se verifican los nueve controles, se prepara el snapshot C++ y se activa mediante el protocolo de publicación. No se editan las filas publicadas.

El importador incluido carga únicamente la captura revisada de este piloto. Repetir exactamente sus entradas no añade filas. Si cambian sus entradas después de cargarlo, se detiene y exige un importador incremental explícito; no reemplaza hechos existentes por conveniencia.

Las migraciones SQL están numeradas y registradas con SHA-256. Una migración aplicada no se edita: se añade la siguiente. Se usa transacción explícita y reversión completa ante fallos. SQLite aplica tipos `STRICT` y el adaptador activa las claves foráneas en cada conexión. Véanse [STRICT](https://www.sqlite.org/stricttables.html) y [claves foráneas](https://www.sqlite.org/foreignkeys.html).

SQLite permite consultas concurrentes y una escritura a la vez; es adecuado para el backend inicial de un proceso. El [modo WAL](https://www.sqlite.org/wal.html) y el tiempo de espera no lo convierten en una base de escritura distribuida. Un traslado a PostgreSQL requerirá adaptar migraciones, disparadores y operación, aunque las identidades y relaciones puedan conservarse.

## Reproducción y comprobaciones

Desde `C:\repos\pera_mobile`, sin acceso a internet:

```powershell
python -m scripts.consolidate_database --database .local/reproduccion.sqlite3
python -m scripts.consolidate_database --database .local/reproduccion.sqlite3
.venv-validation/Scripts/python.exe -m unittest discover -s tests -v
```

La consolidación usa únicamente bibliotecas estándar de Python y SQLite 3.37 o posterior. El entorno de validación también contiene las dependencias de los validadores geográficos anteriores.

Las pruebas comprueban integridad, cargas repetidas, interrupciones, hashes alterados, dinero negativo o fraccionario, categorías separadas, ubicaciones conflictivas, fechas e intervalos, correcciones sin pérdida histórica, claves de otra revisión, invalidación de verificaciones y congelación de versiones publicadas. Sus grafos sintéticos solo existen en bases temporales de prueba.

Para inspeccionar con DB Browser for SQLite u otra herramienta, abrir la base sin editar sus tablas de evidencia. Para respaldar una base en uso se empleará la [API de backup de SQLite](https://www.sqlite.org/backup.html); copiar solo el archivo principal con escrituras activas puede omitir contenido del WAL. Los archivos originales de `data/raw` y los documentos referenciados forman parte del respaldo reproducible.

El primer borrador dirigido y la exportación experimental de distancia ya se comprobaron en el [documento 10](10_prueba_del_grafo_dirigido.md). Permanecen pendientes los accesos definitivos, la conciliación de casetas, los tiempos y las condiciones para publicar una revisión de producción.
