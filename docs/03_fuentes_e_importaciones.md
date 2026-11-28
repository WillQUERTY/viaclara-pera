# Fuentes de datos e importaciones de PERA

Consulta inicial y auditoría: 27 de noviembre de 2026. Se capturaron respuestas originales y muestras con controles de paginación, conteos y SHA-256. Los resultados están en el [documento 07](07_resolucion_tecnica_de_dudas.md). Esto todavía no constituye un dataset nacional enrutable validado ni una certificación de vigencia de cada registro.

## Fuentes seleccionadas para evaluación

| ID | Información | Fuente y acceso | Uso y límite |
|---|---|---|---|
| S01 | Municipios, códigos y coordenadas | [DANE DIVIPOLA en Datos Abiertos](https://www.datos.gov.co/Mapas-Nacionales/DIVIPOLA-C-digos-municipios/gdxc-w37w) | Base de identidad territorial. La selección de capitales y su vínculo con departamentos necesita un catálogo explícitamente validado. |
| S02 | Red vial y geometrías | [INVÍAS RedVial FeatureServer capa 1](https://hermes2.invias.gov.co/server/rest/services/MapaCarreteras/RedVial/FeatureServer/1) | Candidata para corredores, geometría y referencias viales. Una colección de líneas no es automáticamente un grafo enrutable. |
| S03 | Ubicación de peajes ANI | [ANI DatosAbiertos FeatureServer capa 4](https://aniscopiosig-server.ani.gov.co/arcgisserver/rest/services/OpenData/DatosAbiertos/FeatureServer/4) | Servicio usado en la auditoría: 125 puntos. La capa inicialmente identificada en `sig.ani.gov.co` devolvió cero registros. |
| S04 | Tarifas por categoría ANI | [Tarifas de Peajes ANI](https://www.datos.gov.co/Transporte/Tarifas-de-Peajes-ANI/7gj8-j6i3) | Precios por peaje y categoría; verificar vigencia y correspondencia de identificadores. |
| S05 | Peajes INVÍAS | [Visualización Peajes](https://www.datos.gov.co/Transporte/Peajes/ax36-cggc) y [tabla subyacente](https://www.datos.gov.co/d/68qj-5xux) | Acceso resuelto y 179 filas capturadas. Comprobar la unidad, el administrador y la condición efectiva de cada tarifa. |
| S06 | Precios de combustible | [SICOM consulta de precios](https://www.sicom.gov.co/precios/1) | Referencia pública. La página consultada enlaza tableros; no se ha confirmado una API estable de descarga para PERA. |
| S07 | Cartografía colaborativa opcional | [OpenStreetMap](https://www.openstreetmap.org/copyright) | Posible complemento geométrico o fondo. No valida tarifas ni convierte estimaciones en datos oficiales. |
| S08 | Referencia de combustible por ciudad | [Circular CREG 371 de 2026](https://gestornormativo.creg.gov.co/gestor/entorno/docs/originales/Circular_CREG_371_2026/Circular_CREG_371_2026.pdf) | Referencia desde el 1 de noviembre en trece ciudades, con muestra revisada de Barranquilla y Cartagena. No equivale a una cotización por estación. |

Las fuentes tienen coberturas y administradores distintos. Ninguna se declara suficiente por sí sola para todos los peajes y vías del país. No se asignan valores de tarifa concretos en esta documentación.

## Metadatos comprobados

Los endpoints de metadatos consultados fueron `https://www.datos.gov.co/api/views/{id}.json`.

| Conjunto | Campos observados | Consecuencia de diseño |
|---|---|---|
| `gdxc-w37w` | `cod_dpto`, `dpto`, `cod_mpio`, `nom_mpio`, `tipo_municipio`, `longitud`, `latitud` | Códigos y coordenadas están publicados como texto; el adaptador debe conservar ceros iniciales y convertir coordenadas de forma explícita. |
| `7gj8-j6i3` | `idpeaje`, `peaje`, `ultimofechacambiopeaje`, `idcategoriatarifa`, `valor` | La tabla de tarifas no aporta en esos campos una geometría; requiere conciliación con la fuente geográfica. |
| `ax36-cggc` | Metadatos con atribución INVÍAS y sin columnas tabulares en la respuesta consultada | Es una visualización cuyo `datasetUid` es `68qj-5xux`; las descargas se hacen sobre ese recurso. |
| `68qj-5xux` | `point`, `nombre_peaje`, `sentido`, `categoria_i` y otras categorías, `administrador`, `c_digo_peaje`, `c_digo_tramo`, coordenadas | Recurso tabular descargable comprobado. Los ceros no se convierten automáticamente en gratuidad. |

Los recursos Socrata capturados devolvieron `licenseId: CC_40_BY_SA`. Antes de redistribuir las capturas se debe conservar y comprobar el texto de licencia correspondiente en cada publicación. Se registrará la licencia por fuente, sin aplicar automáticamente una sola licencia a código y datos.

La capa vial INVÍAS consultada declara CRS 9377 y máximo 2000 registros por respuesta; la capa alternativa de peajes ANI usada en la captura declara CRS 4686 y máximo 50 000. La capa ANI inicialmente identificada declaraba 1000, pero devolvió cero objetos. No se interpretan sus coordenadas directamente como WGS84 por conveniencia. La captura pidió y comprobó salida EPSG:4326; la exportación GeoJSON usa orden `[longitud, latitud]`.

Esos máximos son límites de página observados, no el número total de objetos. La captura debe verificar paginación, conteo esperado y bandera de truncamiento del servicio. [INVÍAS](https://hermes2.invias.gov.co/server/rest/services/MapaCarreteras/RedVial/FeatureServer/1), [ANI](https://aniscopiosig-server.ani.gov.co/arcgisserver/rest/services/OpenData/DatosAbiertos/FeatureServer/4).

## Estrategia para construir la red

La primera entrega usará un grafo de corredores curados y verificables. Sus nodos incluyen capitales y puntos intermedios necesarios para representar cruces, alternativas y peajes. No se crea una malla completa conectando todas las capitales por líneas rectas ni por una distancia promedio.

Cada arista representa un tramo dirigido, conserva su geometría cuando está disponible y documenta distancia, tiempo y cobros. Si existen dos sentidos, se registran dos aristas cuando ambos estén respaldados. Un cruce visual de líneas no implica conexión: puentes, túneles y vías a distinto nivel requieren comprobar la topología.

Python propone asociaciones entre un peaje y un tramo usando códigos viales, geometría, sentido y referencias. Un responsable revisa los casos ambiguos. No se acepta automáticamente el peaje más cercano; podría pertenecer a otra calzada o vía.

No se importan matrices de rutas ya resueltas para presentarlas como una búsqueda propia. Un proveedor externo puede servir como referencia de contraste o apoyo de geometría, sujeto a sus condiciones; el recorrido presentado por PERA lo decide C++ sobre la red publicada.

## Importaciones previstas

| Importación | Responsable | Resultado |
|---|---|---|
| Catálogo DANE y selección de capitales | Python | Ciudades con códigos de origen y clasificación revisada. |
| Corredores y geometrías INVÍAS | Python | Nodos, aristas, sentidos y referencias; reporte de componentes desconectados. |
| Ubicación y tarifas ANI | Python | Peajes, categorías locales y tarifas conciliadas. |
| Datos INVÍAS de peajes | Python | Complemento conciliado, sin duplicar estaciones compartidas. |
| Combustible | Python y captura administrativa revisada | Observación de precio con fuente, combustible, unidad, localidad y fecha. Entrada manual permitida e identificada. |
| Archivo canónico PERA JSON | Python; adaptador propio en consola C++ | Recuperación completa de un dataset exportado. |
| CSV de ciudades, tramos, peajes o tarifas | Python | Candidato normalizado con errores por fila y referencias cruzadas verificadas. |
| GeoJSON de corredores o puntos | Python | Geometrías normalizadas y candidato para revisión topológica. |

PDF, Excel, ZIP, archivos ejecutables y scraping general no forman parte del importador de la primera versión. Si una fuente solo entrega un PDF oficial, sus valores pueden transcribirse de forma revisada guardando documento y localizador; no se considera una extracción automática ya resuelta.

Los CSV tendrán UTF-8, encabezados versionados, separador declarado y punto decimal en el formato normalizado. Los adaptadores oficiales pueden reconocer convenciones específicas; no se adivina si `12,800` significa doce coma ocho o doce mil ochocientos.

## Flujo de importación

```mermaid
flowchart LR
    A[Captura original] --> B[Normalizar en Python]
    B --> C[Validar esquema y referencias]
    C --> D[Validar candidato en C++]
    D --> E[Vista previa y revisión]
    E --> F[Publicar nueva revisión]
    C --> G[Reporte de rechazo]
    D --> G
```

1. Registrar URL de origen, identificador de recurso, fecha de captura, términos de uso, tamaño y SHA-256 del contenido. Conservar el original inmutable en `data/raw`.
2. Completar la captura paginada y verificar que no falten páginas antes de declarar una descarga completa.
3. Mapear campos mediante un adaptador identificado; conservar identificadores originales junto con los internos.
4. Normalizar nombres, códigos, coordenadas, unidades y fechas. Los valores faltantes permanecen como faltantes.
5. Conciliar duplicados y vínculos. Una ambigüedad se reporta para revisión; no se resuelve por coincidencia aproximada silenciosa.
6. Validar datos y construir el snapshot candidato en C++. Emitir un reporte de altas, cambios, conflictos, errores y cobertura.
7. Presentar la vista previa. La confirmación se refiere al hash del candidato y a la revisión base; si cambian, la vista previa caduca.
8. Publicar en una transacción según el documento 02. Un lote rechazado no altera el dataset activo.

Las capturas repetidas del mismo contenido y revisión no crean duplicados. Un reintento de publicación usa identificador de operación para reconocer si el primer intento ya se confirmó.

## Precio, tiempo y vigencia

El precio de combustible no se toma del primer número visible en un tablero. Debe conocerse su producto, fecha, cobertura y unidad. Un precio por galón se convierte solo tras identificar el tipo de galón y registrar el factor; no se mezcla con rendimiento en km/L. Las APIs enlazadas por MinEnergía `gjy9-tpph` y `x6id-4v3g` se comprobaron y contienen períodos históricos; no se usan como precio actual. La primera versión admite precio explícito en COP/L y referencias oficiales revisadas como la circular CREG, sin inferir una conversión no confirmada.

El tiempo puede proceder de una fuente documentada o derivarse de distancia y velocidad supuesta. En el segundo caso se etiqueta como estimación y se conserva el método. No se infiere tráfico actual.

La fecha de actualización del portal no reemplaza la vigencia de una tarifa. Si una fuente no informa el intervalo efectivo, `observed_at` y `effective_from` no se igualan sin evidencia. El resultado puede usar la última observación documentada, pero debe indicar `vigencia_no_confirmada`; no afirmar que garantiza la tarifa del día del viaje.

## Cartografía y disponibilidad

OpenStreetMap publica datos bajo ODbL y exige atribución; las obligaciones de redistribuir una base derivada deben evaluarse antes de mezclarla y publicarla. Usar datos OSM y usar sus servidores de teselas son decisiones diferentes. [Licencia OSM](https://www.openstreetmap.org/copyright).

El servidor público `tile.openstreetmap.org` tiene capacidad limitada y prohíbe descarga masiva y precarga de teselas. Una función de mapa sin conexión necesita un proveedor o paquete con permiso para ello. La app debe mostrar atribución y cumplir identificación y caché del proveedor elegido. [Política de teselas](https://operations.osmfoundation.org/policies/tiles/).

## Condiciones para aceptar una fuente

- Identidad del publicador, cobertura, licencia y formato comprobados.
- Una muestra se puede transformar y volver a relacionar con su registro original.
- Paginación y errores del servicio están contemplados.
- Unidades, CRS y vigencia son explícitos o sus límites quedan visibles en el dato.
- Existe un mecanismo local de reproducción sin depender de que la fuente esté disponible durante la demostración.
- La publicación incluye un reporte de cobertura; una importación parcial nunca se etiqueta como cobertura nacional completa.
