# Decisiones y ejecución de PERA

Registro inicial: 27 de noviembre de 2026. Este documento distingue decisiones adoptadas para orientar el desarrollo de opciones que todavía requieren evidencia.

Actualización técnica del mismo día: el [documento 07](07_resolucion_tecnica_de_dudas.md) contiene las pruebas y capturas realizadas. Se inició la fase 1 y se hicieron pruebas de compatibilidad sin construir todavía el producto final.

La [validación del piloto Caribe](08_validacion_de_datos_del_piloto.md) ya aprobó cinco tarifas de referencia, detectó conflictos de coordenadas y completó pruebas geométricas y un contraste externo. El grafo de viajes sigue sin aprobación; el validador bloquea su publicación.

## Decisiones iniciales

| ID | Decisión | Motivo y consecuencia |
|---|---|---|
| D01 | Proyecto independiente en `C:\repos\pera_mobile`. | Aislar dominio, dependencias, datos y entregas del proyecto anterior. No se migran sus entidades de investigación. |
| D02 | Flutter es la interfaz principal. | El usuario prioriza creatividad y experiencia móvil. Gestión, mapa y dashboard forman parte del producto. |
| D03 | Conservar integración Python y C++ mediante pybind11. | Reutilizar el enfoque ya trabajado; ambas tecnologías tienen responsabilidades demostrables. |
| D04 | Motor de grafo y rutas en C++. | Una sola implementación de estructura, algoritmo, costos y explicación para app y consola. |
| D05 | Datos y servicios en Python. | Facilitar importaciones, conciliación, persistencia y análisis descriptivo. |
| D06 | Red canónica con proyecciones ponderadas. | Cumplir la intención de los tres grafos sin duplicar mantenimiento. |
| D07 | SQLite de trabajo y JSON de intercambio. | Reducir instalación y permitir entregar un archivo recuperable. SQL Server no es requisito del nuevo dominio. |
| D08 | Snapshots inmutables y un proceso de backend. | Consistencia durante consultas y publicación; varios workers requieren un diseño posterior. |
| D09 | Dataset por capturas versionadas y corredores curados. | Demostración reproducible sin descargar fuentes durante las consultas. La cobertura se medirá. |
| D10 | Consola C++ con adaptador JSON independiente. | Evidenciar el motor sin Flutter ni Python durante su ejecución. |
| D11 | El motor se ejecuta en el backend en la primera versión. | La app necesita conexión al servidor para cálculos nuevos. El modo autónomo en el teléfono requeriría otro diseño. |
| D12 | Usar `68qj-5xux` para descargar peajes INVÍAS y la capa 4 de DatosAbiertos ANI para esta captura. | La visualización INVÍAS y el servicio ANI inicialmente identificado no eran las fuentes descargables adecuadas para esta auditoría. |
| D13 | Rendimiento exacto en m/L y costo entero por cociente y resto. | Prueba nativa con 1006 comparaciones correctas; se elimina la ambigüedad de redondear dinero mediante punto flotante. |
| D14 | Adoptar las bibliotecas Flutter comprobadas en el documento 07. | Mapa, gráficos, estado y HTTP compilaron juntos y pasaron sus pruebas; el lockfile conserva las versiones. |
| D15 | Combustible de consulta explícito en COP/L y referencias oficiales revisadas. | Las APIs públicas inspeccionadas son históricas; una referencia por galón se conserva sin convertir hasta confirmar la unidad. |
| D16 | Aprobar datos por campo y uso, con fuente y fecha de revisión. | Una tarifa puede ser válida aunque la coordenada de esa publicación sea conflictiva. |
| D17 | Habilitar costos estáticos solo para reglas compatibles. | Los datos reales incluyen beneficios entre peajes; el motor debe declarar los casos aún no soportados. |
| D18 | Consolidar evidencia y hechos revisados desde ahora en SQLite, con migraciones y correcciones anexas. | La base inicial ya conserva observaciones separadas de tarifas aceptadas y de revisiones publicadas; no se fuerza una coordenada única ni se inventan vigencias. Modelo y pruebas en el documento 09. |
| D19 | Ensayar distancia en una red OSM capturada, dirigida y con restricciones de giro. | El flujo SQLite → snapshot → C++ ya calcula caminos entre accesos comunes; la revisión experimental no puede publicarse y no calcula costos ni tiempos. Evidencia en el documento 10. |

Cambiar una decisión exige registrar fecha, decisión reemplazada, motivo, contratos afectados y comprobaciones necesarias. No se agregan servicios o lenguajes por defecto si no resuelven una necesidad concreta.

## Puntos por resolver

| ID | Punto | Cómo se resuelve | Trabajo que puede continuar |
|---|---|---|---|
| P01 | Interpretación de “dashboard en Python” con visualización en Flutter. | Confirmar criterio de evaluación; si exige una vista Python, añadir una vista delgada que reutilice servicios y estadísticas, manteniendo Flutter como interfaz principal. | Motor, contratos, importaciones y app. |
| P02 | Punto del enunciado que menciona grupos e investigadores. | Aclarar el remanente; no trasladarlo automáticamente a PERA. | Modelo de rutas. |
| P03 | Estructuras auxiliares manuales o contenedores estándar permitidos. | Confirmar qué debe implementarse desde cero para la sustentación. | Contrato del motor y casos sintéticos. |
| P04 | Parcial: revisión geométrica y cuatro contrastes de conducción completados. | Resolver anclas comunes, topología dirigida, distancias de recorrido y fuente versionada; el filtro inicial omitió un objeto por `ruta` vacía. | Preparación y validación de la red. |
| P05 | Parcial: cinco tarifas de categoría I contrastadas con operador y actos firmados para el piloto. | Resolver discrepancia de ubicación de Galapa, lista de pasos por sentido y reglas dependientes del historial; mantener los ocho casos generales sin correspondencia. | Catálogo tarifario revisado y preparación de pasos. |
| P06 | Resuelto el recurso INVÍAS: tabla `68qj-5xux`, 179 filas. | Mantener `ax36-cggc` como referencia de visualización y usar la tabla para descargas; revisar registros antes de publicar. | Captura e importador tabular. |
| P07 | Resuelta la política inicial; automatización actual SICOM pendiente. | Precio COP/L explícito y referencia CREG revisada. Las APIs históricas no se usan como actuales; confirmar galón antes de convertir referencias. | Perfil y cálculo con precio documentado. |
| P08 | Herramientas, APK y ejecución en emulador Android comprobadas. | Probar teléfono físico y conexión app-backend al existir la API. | Implementación móvil. |
| P09 | Bibliotecas seleccionadas y probadas; fondo cartográfico pendiente. | Configurar proveedor, atribución y caché; ya se comprobó dibujo sin teselas. | Resultados numéricos, mapa y grafo. |
| P10 | Nombres de entrega, integrantes y grupo. | Recibir datos actuales del equipo. No se copian integrantes anteriores por suposición. | Implementación y documentación técnica. |
| P11 | Precisión resuelta en prueba C++/Python; capacidad del grafo pendiente. | Integrar el contrato numérico probado y medir tiempos cuando exista el motor de rutas. | Motor, contratos y pruebas. |

Los puntos académicos se presentan para aclaración cuando corresponda; no son una solicitud de permiso para continuar trabajo independiente.

## Fases de construcción

| Fase | Trabajo | Evidencia para avanzar |
|---|---|---|
| 0 | Documentación y aislamiento. | Base documental creada y enlazada. |
| 1 | Validar fuentes y esquema. | Muestra real con procedencia, catálogo de capitales revisado, reporte de huecos, JSON Schema y ejemplos válidos e inválidos. |
| 2 | Motor y consola C++. | Dijkstra, pesos, errores, costos y traza sobre grafos sintéticos; carga del formato canónico; pruebas T01-T08, T11 y T22 pertinentes. |
| 3 | API y persistencia Python. | Binding, sesiones, importaciones con vista previa, revisiones y recuperación; pruebas de consistencia y fallos. |
| 4 | Primer flujo móvil completo. | Android selecciona ciudades, consulta al motor y muestra recorrido y costos; misma consulta comprobada en consola. |
| 5 | Experiencia y cobertura. | Mapa, comparación, dashboard, gestión, explicación visual y ampliación de corredores con datos revisados. |
| 6 | Entrega reproducible. | Instalación limpia, dataset, fuentes, Word UML, video y archivos de identificación confirmados. |

El primer corte funcional debe recorrer Flutter → Python → C++ → Flutter. La carga nacional se amplía después de validar el modelo con una muestra; una interfaz terminada sin datos y contratos coherentes no es evidencia suficiente.

## Riesgos concretos y respuesta

| Riesgo | Respuesta prevista |
|---|---|
| Datos incompletos o peajes sin vigencia comprobada. | Mostrar cobertura y carencias; bloquear afirmaciones de costo mínimo cuando falten pesos relevantes. |
| Servicio público caído durante la sustentación. | Usar captura local publicada; ninguna consulta depende de descargar fuentes. |
| Desacuerdo entre estado RAM y archivo/base. | Revisión única, publicación controlada, salud no lista y recuperación antes de servir nuevas consultas. |
| App no alcanza al backend desde el dispositivo. | Configuración por entorno y prueba temprana con teléfono físico. |
| Mapa disponible pero recorrido incorrecto. | Geometría derivada de IDs de arista y contraste de muestras; separar dibujo y algoritmo. |
| Ampliar demasiado la primera entrega. | Priorizar flujo completo, datos trazables y evidencias de los requisitos antes de navegación o cálculo autónomo en el teléfono. |

## Próximo trabajo concreto

El [ensayo dirigido](10_prueba_del_grafo_dirigido.md) ya calcula distancia con C++ desde un snapshot exportado de SQLite. El siguiente avance es revisar accesos definitivos, permisos de los tramos seleccionados y correspondencias de casetas, y definir el modelo de tiempos antes de publicar una revisión para la API. La coincidencia de ID y nombre todavía no prueba que un peaje se cobre sobre una arista concreta. Los casos de algoritmo con respuestas conocidas se mantienen en bases sintéticas temporales separadas.
