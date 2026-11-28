# Requisitos y alcance de PERA

Versión 0.1. Fecha: 27 de noviembre de 2026. Base: [enunciado del Parcial 3](referencias/Parcial_3_EdD_2026-11-17.pdf), páginas 1 y 2, y decisiones del usuario en esta conversación.

## Objetivo y experiencia principal

Una persona selecciona dos ciudades, configura su vehículo y compara recorridos según distancia, tiempo estimado y costo de combustible más peajes. Puede inspeccionar el recorrido, sus fuentes y sus supuestos. La app también permite gestionar la red y consultar estadísticas descriptivas.

Flutter es la interfaz principal del proyecto. La integración entre C++ y Python se conserva por decisión del usuario. La libertad creativa descrita por el usuario permite orientar la solución hacia una experiencia móvil completa.

## Trazabilidad del enunciado

| ID | Exigencia del PDF | Resultado verificable previsto |
|---|---|---|
| E01 | Modelar rutas entre capitales departamentales de Colombia. | Catálogo territorial y reporte de cobertura; cada pareja consultada obtiene ruta o una causa explícita de no disponibilidad. |
| E02 | Gestionar rutas y peajes con datos reales. | Alta, consulta, modificación, desactivación y eliminación controlada, con fuente y vigencia. |
| E03 | Utilizar una estructura de grafos. | Lista de adyacencia implementada en C++ e inspección de nodos, aristas y recorrido. |
| E04 | Gestionar distancias y costos; se recomiendan tres grafos. | Tres proyecciones consultables: distancia, combustible y peajes, derivadas de la misma red. La recomendación no se presenta como obligación literal. |
| E05 | Desarrollar programas en C/C++ y Python. | Consola C++ y backend Python ejecutables, fuentes y guía reproducible. La integración sigue el enfoque autorizado por el usuario. |
| E06 | Editar y modificar cualquier dato. | Edición de campos del dominio y configuraciones. IDs, auditoría y revisiones son controlados; una corrección de identidad usa migración explícita. |
| E07 | En C presentar un resumen. | Consola con conteos, cobertura, consulta de rutas y desglose numérico. |
| E08 | En Python presentar dashboard, histogramas y barras; mapa como bono. | Python calcula estadísticas y las sirve a Flutter, donde se muestran dashboard, histogramas, barras y mapa. La interpretación de “dashboard en Python” queda registrada como punto académico por aclarar. |
| E09 | Calcular tiempo, distancia, combustible y peajes entre dos ciudades. | Resultado por recorrido, con unidades, perfil del vehículo, fecha de cálculo y versión del dataset. |
| E10 | Persistencia en archivo y elección de cargar datos o empezar vacío. | Exportación e importación JSON; selección explícita al iniciar una sesión de demostración. SQLite es la persistencia de trabajo. |
| E11 | Entregar fuentes C++ y Python identificadas con iniciales. | Paquete con fuentes, dependencias, comandos de ejecución y nombres adaptados al grupo. Dos envoltorios vacíos no bastan como evidencia. |
| E12 | Documento Word con diseño, estrategia, documentación y UML. | Documento final con casos de uso, secuencia y estados, derivado de esta especificación. Aún no generado. |
| E13 | Video de unos diez minutos, integrantes visibles e identidad UPC. | Guion y grabación que demuestren cada requisito. Aún no generados. |
| E14 | Archivo con identificación de estudiantes. | Archivo de entrega con datos confirmados por el equipo. No asumir integrantes del proyecto anterior. |

El punto 5 de la página 1 menciona productos, categorías, grupos e investigadores. Parece un remanente de otro enunciado y requiere aclaración. No se agregan esas entidades a PERA por esa frase sin resolver su intención.

El PDF indica entrega el martes 1 de diciembre a las 11:59 a. m. y asunto de correo con período 2026-2. Se interpreta como 1 de diciembre de 2026; la zona de trabajo es America/Bogota. Las indicaciones de envío, publicación de video y entrega se registran como requisitos del documento, sin ejecutarlas por esta tarea.

## Funciones de la primera versión

| ID | Función | Criterio de aceptación |
|---|---|---|
| F01 | Elegir datos iniciales. | La sesión vacía no carga automáticamente un dataset de ejemplo. |
| F02 | Seleccionar origen y destino. | Solo admite ciudades activas; distingue ciudad inválida, red vacía, falta de datos y falta de conexión. |
| F03 | Configurar vehículo. | Rendimiento positivo, tipo de combustible, precio con unidad y fecha, y categoría de peaje explícita. |
| F04 | Comparar rutas. | Calcula al menos menor distancia, menor tiempo estimado y menor costo total cuando los datos permiten esos criterios. |
| F05 | Inspeccionar resultado. | Muestra tramos ordenados, cuatro indicadores, peajes cobrados, fuentes, fecha y revisión. |
| F06 | Mostrar mapa y grafo. | La geometría corresponde al recorrido calculado. Sin geometría, usa representación esquemática identificada como tal. |
| F07 | Gestionar datos. | Una modificación válida genera nueva revisión; una inválida conserva la anterior. |
| F08 | Importar y exportar. | Incluye vista previa, errores por registro, confirmación del lote concreto y exportación recuperable. |
| F09 | Consultar dashboard. | Histogramas y barras incluyen unidades, filtros, población y cantidad de registros excluidos. |
| F10 | Explicar algoritmo. | Una consulta puede mostrar la secuencia real de exploración generada por C++, con límite de eventos. |
| F11 | Consultar procedencia. | Cada dato publicado distingue fuente oficial, dato colaborativo, derivación o cambio manual. |

Una comparación puede producir el mismo recorrido para varios criterios. La app lo indica y no fabrica alternativas. El costo mínimo de combustible, con precio y rendimiento constantes, puede coincidir con la distancia mínima.

## Límites de la primera versión

- Plataforma inicial propuesta: Android. iOS se evaluará después de comprobar disponibilidad de herramientas y dispositivo de prueba.
- Red vial curada para el alcance académico. El catálogo incluye las capitales, pero su presencia no demuestra conectividad vial ni cobertura completa.
- Viajes terrestres por los tramos registrados. No se inventan enlaces para unir componentes desconectados.
- Tiempos y consumos estimados, con método y supuestos. No hay tráfico en vivo, navegación giro a giro ni garantía de estado actual de las vías.
- Sin optimización de paradas de combustible, carga eléctrica, transporte multimodal ni rutas de carga especial.
- Precio por litro constante durante cada consulta. Perfiles de rendimiento por tramo quedan para una ampliación.
- Operación sin internet público posible con dataset local y backend accesible en la red local. Sin acceso al backend, Flutter solo consulta resultados guardados; no calcula nuevas rutas.
- El fondo cartográfico es una dependencia separada. Un mapa que no descarga teselas no debe impedir mostrar los resultados numéricos ni el grafo.
- Los resultados administrativos simulados se identifican como escenario y no como estado oficial vigente.

## Evidencia de terminación

La versión se considera demostrable cuando una instalación limpia puede cargar el archivo entregado o iniciar vacía; la app consulta al motor C++; los casos de verificación del documento 05 pasan; y la entrega incluye trazabilidad de datos y fuentes. La documentación, el video y la consola deben describir la misma versión del sistema.
