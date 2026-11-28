# Pruebas técnicas de PERA

Estas pruebas resuelven compatibilidad y reglas antes de construir el producto.

- `flutter_probe`: mapa sin teselas, polilínea sintética, barras, Riverpod y prueba HTTP sin red. Se compila en Android; no representa rutas reales.
- `numeric_contract`: módulo C++ llamado desde Python para verificar costos enteros por tramo contra un oráculo Decimal. No implementa el grafo.

Los binarios se generan localmente. El módulo `.pyd` depende de Python 3.12 y Windows x64; no se copia al teléfono. Las versiones Flutter resueltas están en el lockfile de la prueba.
