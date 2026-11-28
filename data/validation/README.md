# Resultados de validación de datos

El piloto Caribe distingue hechos de referencia aceptados de un grafo listo para consultas.

- `pilot_caribe_2026-11-27/approved_reference_tariffs.json`: cinco tarifas ordinarias de categoría I revisadas para la fecha indicada. No contiene aristas aprobadas.
- `pilot_caribe_2026-11-27/validation_report.json`: resultados de tarifas, coordenadas, captura y geometrías, con publicación del grafo bloqueada.
- `pilot_caribe_2026-11-27/driving_reference_report.json`: consistencia de cuatro resultados de un modelo externo, con límites de actualidad y de identidad de nodos.
- `pilot_caribe_2026-11-27/directed/report.json`: primer ensayo SQLite → snapshot → C++ sobre una captura OSM versionada; caminos en ambos sentidos con costos y tiempos pendientes.
- `pilot_caribe_2026-11-27/directed/mapa_comparacion.png`: trazados experimentales de distancia y contraste OSRM de objetivo diferente.

Estos archivos no se cargan como `releases`. Los importadores deben comprobar el estado del conjunto y cada capacidad requerida; el nombre de un archivo que contiene `approved` no concede aprobación a otros campos ni a una ruta completa.
