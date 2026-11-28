# Reglas de integridad y verificación de PERA

Estas reglas son condiciones de aceptación para el desarrollo. Ninguna se declara comprobada mientras no exista su implementación y evidencia de prueba.

## Comportamientos que no pueden ocurrir

| ID | Regla | Comportamiento al detectar una violación |
|---|---|---|
| R01 | No inventar conexiones, distancias, peajes ni vigencias para completar una pantalla. | Marcar dato ausente o consulta no disponible. |
| R02 | No aceptar aristas con referencias inexistentes, distancia no positiva, pesos negativos, NaN o infinito. | Rechazar el candidato sin modificar la red activa. |
| R03 | No recorrer nodos o tramos desactivados ni usar registros de cobro inhabilitados como evidencia de gratuidad. | Recalcular sobre la revisión vigente; la desactivación de datos de peaje invalida la cobertura de costos afectada. |
| R04 | No confundir tarifa desconocida con tarifa cero ni precio por galón con precio por litro. | Mantener ausencia y bloquear afirmaciones de costo mínimo incompletas. |
| R05 | No sumar indicadores de recorridos diferentes como si fueran una sola ruta. | Cada resultado conserva sus aristas y todos sus propios indicadores. |
| R06 | No cobrar dos veces el mismo paso físico por una unión incorrecta de tramos. | Rechazar asociaciones duplicadas; revisar pasos por sentido. |
| R07 | No presentar un cálculo Python, Dart o externo como si lo hubiera producido el motor C++. | Toda ruta de producción y su traza salen del binding del motor. |
| R08 | No cambiar la red en mitad de una consulta. | Cada cálculo usa un snapshot inmutable identificado. |
| R09 | No responder éxito antes de persistir y publicar una mutación. | Recuperar o informar fallo; bloquear consultas si RAM y persistencia difieren. |
| R10 | No sobrescribir cambios recientes desde una pantalla o importación antigua. | Rechazar la revisión obsoleta y pedir actualizar la vista previa. |
| R11 | No publicar parcialmente un lote que se presentó como atómico. | Todo el candidato se acepta o todo se rechaza. |
| R12 | No cargar datos automáticamente tras elegir iniciar vacío. | Mostrar sesión vacía; la carga es una acción separada. |
| R13 | No romper históricos al editar o eliminar identidades. | Referencias estables, revisiones y eliminación controlada. |
| R14 | No representar fallos de red o del motor como ausencia de ruta. | Error recuperable con causa diferenciada. |
| R15 | No mostrar resultados guardados como nuevos ni ocultar su revisión. | Etiqueta de resultado guardado, fecha y revisión. |
| R16 | No usar geometría de un recorrido distinto para dibujar el calculado. | Unir las geometrías de sus aristas o mostrar esquema identificado. |
| R17 | No afirmar cobertura nacional porque una descarga terminó o el catálogo tiene todas las capitales. | Publicar reporte de cobertura, conectividad, faltantes y vigencia. |
| R18 | No borrar nodos o peajes referenciados por cascada silenciosa. | Preferir desactivación; eliminación física solo con dependencias resueltas en el candidato. |
| R19 | No alterar un importe por redondearlo de forma distinta en Flutter o Python. | C++ entrega importes oficiales enteros; presentación conserva esos valores. |
| R20 | No confundir estados simulados de vías con información oficial en tiempo real. | Separar escenario, autor, motivo y fecha de la revisión. |
| R21 | No reinicializar el dataset compartido al conectar un nuevo cliente. | Inicialización administrativa explícita con revisión esperada y efecto compartido visible. |
| R22 | No suponer que todos los cobros son sumas independientes por arista. | Comprobar reglas por fecha, categoría e historia; bloquear criterios monetarios no soportados. |
| R23 | No comparar recorridos con anclas físicas diferentes como si fueran el mismo viaje. | Declarar los accesos y resolver conexiones urbanas antes de ordenar alternativas por costo, tiempo o distancia. |
| R24 | No aceptar una longitud de todas las calzadas o un proyecto entero como distancia de un recorrido. | Reconstruir la secuencia orientada y validar su alcance. |

## Límites iniciales propuestos

Los valores siguientes son límites de admisión de diseño, no mediciones de capacidad ni promesas de rendimiento. Se ajustarán con una prueba en el equipo de demostración antes de fijar la versión 1.0.

| Recurso | Límite inicial |
|---|---|
| Archivo de importación | 25 MiB de contenido sin comprimir. ZIP no admitido. |
| Grafo publicado | 10 000 nodos y 50 000 aristas dirigidas. |
| Cálculos simultáneos | 2 trabajos nativos; cola acotada y rechazo explícito al saturarse. |
| Presupuesto por consulta | 5 segundos de trabajo cooperativamente cancelable; debe medirse y revisarse. |
| Traza visual | 2000 eventos, con indicador de recorte. |
| Descarga de fuente | Timeout, reintentos limitados y tamaño máximo por adaptador; fijar al validar cada fuente. |

Si la red real supera estos límites, se amplían con mediciones o se publica una cobertura de corredores menor, explícita. No se recorta el archivo y se declara importación completa.

## Límites de las importaciones

Se validan extensión, tipo real, tamaño, esquema, codificación y referencias. Un archivo que termina en `.json` puede ser inválido. No se ejecuta código de archivos ni se usa deserialización de objetos Python como formato de intercambio.

El importador de usuario recibe archivos, no URLs arbitrarias. Los conectores oficiales usan destinos permitidos y verifican redirecciones. El nombre del archivo no determina una ruta de escritura fuera de staging. Los archivos originales no sobrescriben binarios ni configuración del servidor.

Pydantic valida el contrato externo con conversiones explícitas y restricciones. Los adaptadores de fuentes transforman primero sus formatos al formato canónico; no se depende de conversiones silenciosas para aceptar un campo ambiguo. [Modo estricto de Pydantic](https://docs.pydantic.dev/latest/concepts/strict_mode/).

## Casos de prueba obligatorios

| Caso | Escenario | Resultado esperado |
|---|---|---|
| T01 | Grafo pequeño con tres recorridos: el más corto, rápido y barato son distintos. | Cada criterio elige el recorrido esperado y todos sus indicadores corresponden a sus propias aristas. |
| T02 | Dos aristas paralelas entre los mismos nodos con peajes diferentes. | Conserva `edge_id` y selecciona la alternativa correcta por criterio. |
| T03 | Una vía solo permite A hacia B. | No crea automáticamente el recorrido B hacia A. |
| T04 | Grafo desconectado con ciudades existentes. | `no_route`; no devuelve una distancia inventada ni costo cero. |
| T05 | Rendimiento cero, negativo, NaN o precio inválido. | Error de validación antes del cálculo. |
| T06 | Origen igual a destino, ciudad activa existente. | Recorrido vacío y cuatro totales cero. |
| T07 | Falta tarifa en una alternativa relevante. | Costo mínimo `insufficient_data`; una consulta por distancia puede ser `partial`, con importe afectado `null`. |
| T08 | Desactivar un tramo usado por la mejor ruta. | La siguiente revisión cambia el recorrido o indica que no hay ruta. |
| T09 | Peaje situado junto a dos calzadas. | Asociación ambigua queda pendiente; no cobra por proximidad solamente. |
| T10 | Paso físico duplicado al segmentar un corredor. | El candidato se rechaza y la revisión activa no cambia. |
| T11 | Moneda en frontera de redondeo y trayecto de varios tramos. | App y consola suman exactamente los centavos definidos por arista. |
| T12 | CSV con coma ambigua, referencia huérfana o ID repetido conflictivo. | Reporte por registro y publicación rechazada, sin cambios parciales. |
| T13 | Descarga ArcGIS mayor que una página. | Conteo y paginación completos; truncamiento provoca error o estado de captura incompleta. |
| T14 | Repetir importación y reintentar su commit por fallo de red. | No duplica entidades ni revisiones de la misma operación confirmada. |
| T15 | Exportar y cargar el archivo en backend y consola. | Conserva identidades, conectividad y resultados de consulta. |
| T16 | Fallo antes del commit y entre commit y publicación en RAM. | Conservación o recuperación coherente, nunca éxito aparente ni consultas con estado mixto. |
| T17 | Consulta concurrente con una publicación y dos perfiles de vehículo. | Cada respuesta usa una revisión completa y su propio perfil. |
| T18 | Seleccionar modo vacío teniendo una exportación disponible. | No hay carga automática. |
| T19 | App sin backend y mapa sin teselas. | Estados diferenciados; historial marcado como guardado; sin nuevos resultados ficticios. |
| T20 | Edición con revisión antigua o eliminación de objeto referenciado. | Conflicto explícito y datos activos conservados. |
| T21 | Traza muy grande y cancelación de cálculo. | Traza acotada; cancelación sin mutar datos ni dejar trabajo ilimitado. |
| T22 | Dataset con pesos empatados. | Resultado determinista y válido; no exige inventar alternativas diferentes. |
| T23 | Desactivar la tarifa o el registro de un peaje existente. | El tramo no pasa a ser gratuito; el criterio de costo informa datos insuficientes hasta revisar la cobertura. |
| T24 | Un segundo celular abre la app mientras hay datos activos. | Consulta la revisión existente sin reinicializar el espacio compartido. |
| T25 | Un peaje depende del pago anterior y de una ventana temporal no soportada. | `unsupported_cost_rule` o `insufficient_data`; no afirma costo mínimo usando suma estática. |
| T26 | Fuentes coinciden en tarifa pero sus coordenadas difieren diez kilómetros. | Aprueba solo el hecho tarifario que tenga evidencia y mantiene la ubicación conflictiva fuera del grafo. |

Las pruebas del motor utilizan grafos sintéticos con respuesta comprobable. El conjunto de datos reales necesita además revisión de una muestra de corredores, sus sentidos, geometrías y cobros. Un contraste externo no sustituye la prueba del algoritmo.

## Estadísticas y evidencia académica

Todo histograma declara qué cuenta: tramos, rutas consultadas o parejas de ciudades. No se llama “histograma de viajes de Colombia” a consultas de un grupo de prueba. Los valores nulos se excluyen con conteo visible y no se transforman en cero.

Para sustentar la integración, la evidencia incluirá una solicitud de la app, respuesta identificada del motor, ejecución equivalente en consola y la revisión de datos usada. La explicación visual reproduce eventos reales del algoritmo, aunque la reproducción se anime posteriormente en Flutter.

## Verificación de entrega

Se ejecutará una instalación limpia en el entorno objetivo, la prueba app-backend-motor, recuperación desde archivo y una demostración sin internet público con backend local. El video y Word solo declararán funciones verificadas. Los resultados y datos simulados conservarán esa etiqueta.
