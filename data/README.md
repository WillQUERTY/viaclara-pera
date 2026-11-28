# Datos de preparación de PERA

`raw` conserva respuestas originales de fuentes públicas y un manifiesto con URL, captura UTC, SHA-256 y tamaño. `staging` contiene uniones candidatas y muestras derivadas. No hay todavía una carpeta `releases` ni un dataset aprobado para calcular rutas.

Captura de referencia: [20261127T232103707699Z](staging/20261127T232103707699Z/audit_summary.json). La captura anterior se conserva porque documenta que el servicio ANI inicialmente consultado devolvió cero ubicaciones.

Las capturas DANE, ANI tarifaria e INVÍAS tabular incluyen metadatos de licencia y atribución. Los servicios ArcGIS tienen su propia metadata. Debe comprobarse la condición de redistribución de cada fuente antes de empaquetar datos para entrega pública. El código de preparación no cambia la licencia de los datos originales.

No se mezclan estas capturas con datos sintéticos de los tests. `approved_for_routing: false`, `approved_for_engine: false` y los estados de revisión se conservan; estar en staging no habilita un registro para cotizar viajes.

La carpeta [validation](validation/README.md) contiene la revisión del piloto Caribe: hechos tarifarios aceptados y motivos por los que todavía no se publica un grafo. `reviews` guarda las transcripciones revisadas y sus hashes. Las capturas `routing_reference` son contrastes externos y no resultados calculados por PERA.

[pera.sqlite3](pera.sqlite3) consolida la captura revisada: 1.122 unidades territoriales, 306 observaciones de ubicación de peajes, 5.524 observaciones tarifarias, cinco tarifas aceptadas y 73 observaciones de geometría vial. Las cuatro transcripciones CREG siguen sin conversión a litros. No hay revisión publicada ni aristas activas.

Las [migraciones](../database/migrations/001_relational_foundation.sql), el [importador](../storage/consolidate.py) y el [modelo documentado](../docs/09_modelo_relacional_y_consolidacion.md) permiten reconstruir la base. Los originales se conservan fuera de SQLite con hashes y rutas registradas. No se mezclan las bases sintéticas de tests con esta base.

La base incorpora además revisiones experimentales de una red dirigida OSM. El [ensayo de distancia](../docs/10_prueba_del_grafo_dirigido.md) exporta un snapshot desde SQLite y calcula caminos en C++; el puntero activo sigue vacío y los costos/tiempos siguen pendientes. Las cantidades anteriores describen la carga documental inicial.
