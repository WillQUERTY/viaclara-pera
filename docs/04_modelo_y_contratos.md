# Modelo de datos y contratos de PERA

Estado: contrato propuesto versión 0.1. Los nombres y endpoints se implementarán en fases posteriores. Las unidades internas se indican en cada campo y no dependen de la configuración regional del dispositivo.

La persistencia de preparación ya está implementada en SQLite. El [modelo relacional y sus migraciones](09_modelo_relacional_y_consolidacion.md) son la referencia ejecutable para evidencia, observaciones, tarifas revisadas y revisiones del grafo. La API y el formato final del snapshot aún deben implementarse.

## Grafo y entidades

El motor usa un multigrafo dirigido con listas de adyacencia. Admite varias aristas entre dos nodos para representar corredores alternativos. La reconstrucción de un recorrido conserva IDs de aristas; una lista de ciudades no basta para distinguir esas alternativas.

| Entidad | Campos mínimos | Reglas |
|---|---|---|
| Ciudad | `city_id`, `name`, `divipola_code`, `department_codes`, `is_capital`, `node_id`, `active`, `provenance_ids` | Código territorial como texto. La relación con departamentos se valida explícitamente, incluyendo casos administrativos especiales. |
| Nodo | `node_id`, `kind`, `longitude`, `latitude`, `active`, `provenance_ids` | Puede representar ciudad, cruce o punto de control. Coordenadas normalizadas EPSG:4326. |
| Arista | `edge_id`, `from_node_id`, `to_node_id`, `distance_m`, `duration_s`, `active`, `geometry`, `toll_coverage`, `provenance_ids` | Distancia positiva. Tiempo positivo si se conoce. Una arista inversa es un registro independiente. |
| Paso de peaje | `passage_id`, `edge_id`, `toll_id`, `direction`, `position`, `active` | Identifica un cobro físico al atravesar una arista; no se duplica por segmentar una geometría. |
| Peaje | `toll_id`, `name`, `operator`, `source_keys`, `active`, `provenance_ids` | IDs internos estables y claves externas por publicador. |
| Categoría de tarifa | `category_id`, `source_system`, `source_code`, `description` | Los códigos de dos operadores no se consideran equivalentes sin conciliación. |
| Tarifa | `tariff_id`, `toll_id`, `category_id`, `amount_cop_cent`, `effective_from`, `effective_to`, `observed_at`, `validity_status`, `provenance_ids` | Importe no negativo. Sin solapamientos ambiguos en una misma categoría y alcance temporal. |
| Regla de cobro | `rule_id`, `kind`, `scope`, `categories`, `effective_interval`, `conditions`, `support_status`, `provenance_ids` | Declarativa y versionada; diferencia suspensión por fecha de beneficios por pagos anteriores. Las reglas no soportadas no se evalúan como código importado. |
| Precio de combustible | `price_id`, `fuel_type`, `amount_cop_cent_per_l`, `location_scope`, `observed_at`, `provenance_ids` | Precio positivo; indica si es dato oficial observado o valor ingresado por el usuario. |
| Perfil de consulta | `fuel_type`, `efficiency_km_per_l`, `price_id` o precio explícito, `vehicle_class`, `travel_date` | Rendimiento finito y positivo. La clase se mapea a categorías de tarifa válidas. |
| Procedencia | `provenance_id`, `publisher`, `source_url`, `source_record_id`, `retrieved_at`, `license`, `raw_sha256`, `method` | `method` distingue fuente, transformación, estimación y edición manual. |
| Revisión | `dataset_id`, `revision_id`, `schema_version`, `created_at`, `content_sha256`, `coverage_report`, `parent_revision_id` | Publicación inmutable con vínculo a su predecesora. |

Los nodos intermedios pueden tener IDs internos sin código DIVIPOLA. Eliminar una ciudad no borra por cascada silenciosa tramos o resultados históricos. El documento 05 define las restricciones.

## Unidades y valores ausentes

- Distancia interna: metros enteros. Tiempo: segundos enteros. Combustible: litros calculados; rendimiento de entrada: texto decimal en km/L, con hasta tres decimales, convertido exactamente a `efficiency_m_per_l` entero.
- Dinero: centavos de COP en entero de 64 bits, con límites comprobados antes de multiplicar o sumar. Flutter convierte a pesos para mostrar.
- Coordenadas: números finitos, latitud entre -90 y 90 y longitud entre -180 y 180; GeoJSON usa `[longitud, latitud]`.
- Fechas de observación y auditoría: ISO 8601 con zona. Fecha de viaje: fecha civil interpretada en America/Bogota y declarada en la solicitud.
- `null` significa desconocido. Cero significa cero respaldado por el modelo; no sirve para rellenar campos ausentes.
- `toll_coverage` distingue `verified`, `partial` y `unknown`. Una arista sin peajes solo tiene costo de peajes cero cuando su cobertura está verificada.

Desactivar un registro de peaje, paso o tarifa por problemas de datos no significa que el cobro físico desapareció. Las aristas afectadas pierden cobertura de costos completa hasta revisar sus vínculos. Una exención o retiro real del cobro requiere una modificación respaldada que vuelva a validar la cobertura. El cierre de una vía se representa desactivando su arista, no borrando su tarifa.

## Pesos y reglas de cálculo

Para una arista `e`, con rendimiento `r` en km/L y precio `p` en centavos COP/L:

```text
distance_km(e) = distance_m(e) / 1000
fuel_l(e) = distance_km(e) / r
fuel_cost_cent(e) = round_half_up(fuel_l(e) * p)
toll_cost_cent(e) = suma de tarifas de los pasos cobrables de e
total_cost_cent(e) = fuel_cost_cent(e) + toll_cost_cent(e)
```

El redondeo monetario ocurre una vez por arista a centavos, usando redondeo de mitades hacia arriba para valores no negativos. Los totales del recorrido suman esos importes enteros; no se vuelve a calcular combustible multiplicando la distancia total si eso cambia el redondeo. Los litros se muestran con precisión limitada, conservando precisión interna suficiente. La prueba técnica ya verificó aritmética entera mediante cociente y resto sobre `distance_m * price_cent_per_l / efficiency_m_per_l`, sin punto flotante para decidir centavos. Los límites y su evidencia están en el [documento 07](07_resolucion_tecnica_de_dudas.md); el motor completo comprobará también los acumulados.

| Criterio | Peso de Dijkstra |
|---|---|
| `distance` | `distance_m` |
| `time` | `duration_s` |
| `fuel` | `fuel_cost_cent` |
| `tolls` | `toll_cost_cent` |
| `total_cost` | `total_cost_cent` |

Todos los pesos deben ser finitos y no negativos. Las proyecciones no mantienen copias editables separadas de la red. Los criterios combustible y peajes permiten demostrar las tres vistas recomendadas por el enunciado; la comparación principal móvil usa distancia, tiempo y costo total.

La suma estática de peajes y Dijkstra con peso monetario fijo solo son válidos cuando el costo es aditivo para la fecha, categoría y alcance consultados. La [validación real](08_validacion_de_datos_del_piloto.md) encontró descuentos dependientes del pago anterior y del tiempo. Se debe comprobar compatibilidad del modelo antes de calcular: un caso no soportado devuelve `unsupported_cost_rule` o `insufficient_data`. No se elimina esa alternativa y se declara otro recorrido como mínimo global. Una ampliación que represente historia y tiempo requiere demostrar su corrección antes de habilitarse.

El motor ordena el procesamiento por IDs estables y no reemplaza un predecesor por otro con peso igual. Debe devolver el mismo recorrido para la misma revisión y parámetros. No promete enumerar todas las rutas óptimas ni rutas alternativas diferentes entre sí.

Origen igual a destino devuelve recorrido vacío con totales cero, después de validar que la ciudad exista y esté activa. Si origen y destino son distintos, una búsqueda sin recorrido no devuelve una ruta de costo cero.

Un mismo peaje puede tener dos sentidos con cobros distintos. No se deduplica todo el resultado por `toll_id`: si un recorrido cruza legítimamente dos pasos cobrables, ambos cuentan. La red asigna cada paso físico una sola vez para impedir duplicados por segmentación.

## Datos insuficientes

Para afirmar un mínimo bajo un criterio, todos los tramos potencialmente utilizables entre origen y destino deben tener el peso requerido. En términos del grafo dirigido, se revisan las aristas activas alcanzables desde origen y desde las que puede alcanzarse destino. Una tarifa o tiempo desconocido en ese conjunto impide afirmar un óptimo global de costo o tiempo, respectivamente.

La consulta de distancia puede ser válida aunque falten tarifas. En ese caso devuelve la distancia y el recorrido, pero los totales afectados son `null` y el estado es `partial`. Nunca omite un peaje desconocido para declarar una ruta más barata.

Si hay conexión topológica pero faltan pesos para optimizar, se devuelve `insufficient_data`, con las carencias. Si no hay conexión en la revisión activa, se devuelve `no_route`, cuyo significado es “sin ruta en la red registrada”, no una afirmación absoluta sobre la geografía del país.

## Formato canónico de intercambio

La importación completa usa JSON UTF-8 con `schema_version`. El objeto raíz contiene:

```json
{
  "schema_version": "1.0",
  "dataset_id": "ejemplo-estructural",
  "revision_id": "ejemplo-vacio",
  "created_at": "2026-11-27T12:00:00-05:00",
  "provenance": [],
  "cities": [],
  "nodes": [],
  "edges": [],
  "tolls": [],
  "toll_passages": [],
  "tariff_categories": [],
  "tariffs": [],
  "fuel_prices": []
}
```

Este ejemplo vacío ilustra la forma y no contiene datos reales. El esquema formal JSON Schema y ejemplos poblados se crearán en la fase de contratos. No se aceptarán automáticamente versiones mayores desconocidas. Un archivo exportado debe poder cargarse en la consola y recuperarse por el backend preservando semántica e IDs.

El hash de contenido usa una serialización canónica definida en implementación, excluyendo el propio hash. Se documentarán orden, representación numérica y campos incluidos; el hash de bytes originales y el hash semántico normalizado son conceptos separados.

## API propuesta

Prefijo previsto: `/api/v1`. Los métodos son contratos de diseño, no rutas ya implementadas.

| Método y recurso | Función |
|---|---|
| `GET /health` | Estado de proceso, disponibilidad del motor y coincidencia entre revisiones de RAM y persistencia. |
| `GET /datasets/current` | Revisión activa, cobertura y advertencias del dataset. |
| `GET /cities` | Catálogo filtrable de ciudades activas. |
| `POST /route-comparisons` | Resultados independientes para los criterios solicitados. |
| `GET /statistics` | Agregados con revisión, población, filtros, unidades y exclusiones. |
| `POST /imports/preview` | Analiza un archivo y crea un candidato con reporte; no publica. |
| `POST /imports/{candidate_id}/commit` | Publica el candidato exacto con revisión base e identificador de operación. |
| `GET /datasets/export` | Archivo canónico de una revisión. |
| `POST /sessions/initialize` | En modo de demostración, elige dataset o sesión vacía; una sustitución requiere revisión y confirmación explícitas. |
| `POST/PATCH/DELETE /cities`, `/edges`, `/tolls`, `/tariffs` | Operaciones administrativas sujetas a revisión esperada e integridad referencial. |

Toda operación administrativa requiere autorización en despliegue compartido. Las mutaciones usan control de revisión equivalente a `If-Match`; una revisión obsoleta produce conflicto. Reintentar un commit usa la misma clave de idempotencia.

La comparación recibe origen, destino, criterios, perfil, fecha y revisión esperada opcional. Cada resultado incluye `criterion`, `status`, `edge_ids`, totales con unidades, pasos de peaje, advertencias y geometría. La respuesta común incluye `dataset_id`, `revision_id`, `engine_version`, `calculated_at`, parámetros efectivos y, cuando se pide, traza con indicador de recorte.

Los estados de dominio son `ok`, `partial`, `no_route`, `insufficient_data` y `unsupported_cost_rule`. Solicitudes inválidas usan errores HTTP de validación; conflictos de revisión usan 409; motor no disponible usa 503. Un fallo de infraestructura no se representa como `no_route`.

## Contrato Python y C++

Las operaciones mínimas previstas son construir un snapshot validado, consultar una ruta, obtener un resumen y generar una traza opcional. Se pasan DTO tipados y parámetros explícitos; se devuelven valores o estructuras inmutables, nunca direcciones de memoria como IDs de aplicación.

C++ no expone punteros prestados cuya vida termine al publicar otra revisión. Los errores de integridad, datos insuficientes y límites tienen códigos diferenciados. El adaptador traduce los fallos y conserva su causa; no convierte toda excepción en una lista vacía.

## Compatibilidad y dependencias permitidas

- Flutter depende del contrato HTTP, no de clases internas de Python.
- Python depende del contrato del binding, no de cabeceras privadas ni del almacenamiento interno del grafo.
- El motor C++ depende de tipos del dominio y biblioteca estándar; los adaptadores de consola y pybind11 viven fuera de su núcleo.
- CSV y GeoJSON son entradas de preparación. El formato canónico JSON es la frontera de recuperación y entrega.
- Los cambios incompatibles exigen nueva versión de contrato y adaptación explícita de consumidores.
