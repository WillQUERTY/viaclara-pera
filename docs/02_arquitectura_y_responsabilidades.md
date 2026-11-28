# Arquitectura y responsabilidades de PERA

Estado: diseño inicial para implementación. Ningún módulo mencionado aquí se considera existente por aparecer en el diagrama.

## Componentes y dependencias

```mermaid
flowchart TD
    U[Usuario] --> F[Flutter App principal]
    F <-->|HTTPS y JSON| A[Python FastAPI]
    A --> S[Servicios de aplicación Python]
    S <-->|DTO por pybind11| C[Motor C++ del grafo]
    S <--> D[(SQLite y revisiones)]
    I[Importadores Python] --> V[Validación y preparación]
    V --> S
    O[Fuentes públicas] --> I
    C --> R[Resultados y traza]
    R --> S
    CLI[Consola C++] --> C
    J[Archivo canónico JSON] --> CLI
    S <--> J
```

La app consulta al backend; no importa Python ni carga el módulo `pybind11`. El puente existe entre Python y C++ en el servidor. Los binarios nativos se compilan para su sistema operativo, arquitectura y versión compatible de Python; el `.pyd` del proyecto anterior no se reutiliza como biblioteca Android.

La consola usa el mismo motor C++ y un adaptador de archivo separado. Puede trabajar sobre una copia JSON y exportar cambios. No escribe directamente en la base activa del backend; sus cambios se incorporan por el procedimiento de importación.

## Responsabilidad por operación

| Operación | Responsable | Límite |
|---|---|---|
| Vistas, navegación, formularios, mapa, accesibilidad y estados de pantalla | Flutter | No decide el resultado de una ruta. |
| Formato COP, km, horas y presentación de gráficos | Flutter | No altera totales oficiales del resultado recibido. |
| Historial local de consultas y caché de resultados | Flutter | Conserva revisión y fecha; marca resultados guardados. |
| Descargas oficiales, lectura CSV/JSON/GeoJSON y normalización | Python | Se ejecutan en preparación de datos, nunca dentro de Dijkstra. |
| Transformación de coordenadas y asociación preliminar de peajes | Python | Una cercanía geométrica propone una asociación; no prueba el cobro. |
| Validación de entrada, autenticación y autorización de escrituras | Python | La validación semántica del grafo también se hace en C++. |
| Transacciones, revisiones, auditoría, importación y exportación | Python | Único escritor de la persistencia del backend. |
| Histogramas, medias, medianas y agrupaciones descriptivas | Python | Usa resultados del motor cuando la estadística depende de recorridos. |
| Construcción y almacenamiento del grafo en RAM | C++ | No conoce HTTP, SQL, widgets ni proveedores de datos. |
| Integridad estructural y referencias de nodos y aristas | C++ | Rechaza estructuras inválidas aun si Python las dejó pasar. |
| Dijkstra, reconstrucción del recorrido y conectividad | C++ | Ningún servicio Python lo sustituye en el flujo de producción. |
| Pesos, consumo, costo por tramo, totales y desempate | C++ | Reglas únicas para app y consola. |
| Compatibilidad y evaluación de reglas tarifarias | C++ | Rechaza beneficios dependientes de historia o tiempo que el modelo aún no represente. Python prepara evidencia y DTO declarativos. |
| Eventos de explicación del algoritmo | C++ | Flutter reproduce la traza; no la inventa. |
| Conversión DTO y traducción de excepciones nativas | Adaptador pybind11 | No incorpora reglas de negocio adicionales. |

## Qué se delega a Python

Python recibe la complejidad de integrar fuentes, limpiar texto, interpretar formatos y coordinar servicios. Puede usar herramientas de análisis y geoprocesamiento para preparar el dataset. El dashboard agrupa información de una revisión concreta y distingue estadísticas de tramos, de consultas y de parejas de ciudades.

Cuando una estadística pide distancias mínimas entre ciudades, Python solicita esos recorridos al motor C++ y después calcula los agregados. No calcula un segundo conjunto de rutas con NetworkX o un proveedor externo y lo presenta como resultado del motor.

## Qué permanece en C++

La lista de adyacencia, la cola de prioridad usada por Dijkstra, las comprobaciones del grafo, la reconstrucción por IDs de aristas y las reglas de costos residen en C++. Se pueden usar contenedores estándar de C++ salvo que el profesor exija estructuras auxiliares manuales; esa decisión académica está pendiente.

El motor recibe parámetros explícitos y una referencia a una revisión inmutable. No usa variables globales compartidas para almacenar el vehículo de la última consulta. Dos usuarios pueden consultar perfiles distintos sin contaminar resultados.

La validación de fuentes detectó cobros condicionados al pago de otro peaje y a ventanas de tiempo. El motor no los transforma silenciosamente en pesos estáticos. La primera versión solo habilita la optimización monetaria cuando las reglas relevantes son compatibles; el resto se informa como no soportado o con datos insuficientes. Ver [validación del piloto](08_validacion_de_datos_del_piloto.md).

## Consistencia y concurrencia

La primera versión tiene un único proceso de backend y un solo escritor. No se lanzan varios workers independientes con grafos mutables en memoria. Cada consulta retiene una referencia al snapshot C++ de su revisión hasta terminar.

La sesión de demostración corresponde al espacio de datos compartido de esa instancia, no a un grafo privado por usuario. Inicializarlo vacío requiere permiso administrativo, revisión esperada y una confirmación que indique su efecto sobre todos los clientes. Abrir la app en otro celular no reinicializa el backend ni elimina revisiones o exportaciones anteriores.

Publicar cambios sigue este orden:

1. Python prepara el candidato y obtiene un bloqueo de escritura; verifica la revisión esperada.
2. C++ construye y valida un nuevo snapshot, separado del activo.
3. Python guarda datos, auditoría y nueva revisión en una transacción SQLite.
4. Bajo el mismo control de publicación, intercambia la referencia al snapshot y la revisión activa.
5. Responde éxito después de completar la publicación. Las consultas iniciadas antes pueden terminar con la revisión anterior, que debe figurar en su respuesta.

Si falla antes del commit, se descarta el candidato. Si falla después del commit y antes de publicar la RAM, el servicio bloquea nuevas consultas, reconstruye desde la revisión persistida y solo vuelve a estar listo al coincidir ambas versiones. No informa éxito de una operación incompleta. Al arrancar siempre reconstruye y verifica antes de aceptar consultas.

La transacción SQL y el intercambio de memoria no constituyen una transacción distribuida. La revisión y la recuperación explícita cubren ese límite. Las pruebas deben inyectar fallos en esa ventana.

## Ejecución del código nativo

Las operaciones de CPU no se ejecutan directamente en el bucle asíncrono de FastAPI. Se usa un ejecutor con concurrencia acotada; el binding libera el GIL solo durante código C++ que no accede a objetos Python. Liberarlo no vuelve seguro al grafo por sí solo: las consultas leen snapshots inmutables y la publicación está sincronizada. [pybind11](https://pybind11.readthedocs.io/en/stable/advanced/misc.html#global-interpreter-lock-gil), [FastAPI](https://fastapi.tiangolo.com/async/).

Un timeout HTTP no cancela por sí mismo el cálculo nativo. El motor necesita presupuesto de trabajo y cancelación cooperativa; una consulta cancelada nunca modifica la red. La traza tiene un máximo de eventos y declara si fue recortada.

## Organización prevista

```text
pera_mobile/
  app_flutter/             vistas, view models, repositorios y cliente API
  backend/                 API y servicios Python
  core_cpp/                motor, consola y bindings
  storage/                 adaptador SQLite e importador inicial implementados
  database/migrations/     esquema relacional y controles implementados
  data/raw/                capturas originales con procedencia
  data/staging/            candidatos y reportes de validación
  data/releases/           datasets publicados e inmutables
  tests/                   casos compartidos y pruebas de integración
  docs/                    especificación y evidencia
```

Las carpetas de implementación se crearán al comenzar su fase. Flutter separará UI y acceso a datos siguiendo la [guía de arquitectura oficial](https://docs.flutter.dev/app-architecture/guide). El repositorio móvil se comunica con servicios HTTP y conserva modelos separados de los widgets.

La persistencia de preparación ya existe en [data/pera.sqlite3](../data/pera.sqlite3). Su [modelo relacional](09_modelo_relacional_y_consolidacion.md) conserva evidencia y decisiones separadas, con borradores y versiones inmutables. Aún no existe el exportador final hacia C++ ni la coordinación de publicación con RAM.

El [ensayo dirigido](10_prueba_del_grafo_dirigido.md) implementa una exportación parcial de distancia y un motor C++ con restricciones de giro mediante pybind11. Trabaja sobre un borrador experimental y no habilita la publicación de producción ni la API propuesta.

## Dependencias previstas

| Área | Base propuesta | Condición |
|---|---|---|
| Backend | FastAPI, Uvicorn, Pydantic y cliente HTTP con timeout | Fijar versiones al crear el entorno y comprobar instalación limpia. |
| Persistencia | SQLite mediante un adaptador Python | Migraciones y transacciones explícitas; sin dependencia de SQL Server. |
| Importaciones | `csv`, `json`, `decimal`, `hashlib`, `datetime` y cliente HTTP | Geoprocesamiento adicional solo si lo exige el dataset elegido. |
| Geografía | Herramienta de transformación CRS y geometrías por evaluar | Evitar una pila GIS completa si bastan corredores curados. |
| Motor | C++20, CMake y pybind11 | Compilar en el entorno objetivo; no entregar solo un binario local. |
| Consola | Adaptador JSON fuera del motor | Biblioteca de parsing por elegir y fijar con licencia registrada. |
| App | Flutter y cliente HTTP | Paquetes de mapas, gráficos y estado se eligen mediante una prueba pequeña. |

La prueba aislada `spikes/flutter_probe` ya resolvió y verificó `flutter_map`, `latlong2`, `flutter_riverpod`, `http` y `fl_chart`. La prueba `spikes/numeric_contract` comprobó C++20 y pybind11 con el Python instalado. El detalle y las versiones están en el [documento 07](07_resolucion_tecnica_de_dudas.md). Las dependencias de producción y su instalación limpia se fijarán al crear esos módulos.

## Despliegue y límites operativos

El backend puede ejecutarse en un portátil accesible desde el celular por red local o en un servidor. La URL se configura por entorno; `localhost` en un celular físico se refiere al propio celular. En despliegue público se requiere HTTPS y autorización para operaciones de administración. Las credenciales permanecen en el backend.

El cálculo nuevo depende de la conexión app-backend. Cálculo autónomo dentro del teléfono requeriría otro adaptador C++ mediante FFI, nuevos binarios y otra estrategia de datos; queda fuera de la primera versión. No se promete ese comportamiento con la arquitectura actual.
