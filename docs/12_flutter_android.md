# PERA en Android

En el piloto, elige Cartagena o el área de Barranquilla como origen o destino. Al cambiar una ciudad, la otra queda como extremo opuesto del corredor. El mapa admite desplazamiento y zoom. Los círculos numerados corresponden a la lista de peajes en orden de paso. Las tarifas son de categoría I ordinaria y corresponden al 27/11/2026.

## Ejecutar en el equipo del proyecto

En una terminal abierta en `C:\repos\pera_mobile`, inicia el servicio. Si el módulo nativo ya está compilado, basta con la segunda orden.

```powershell
cmake --build .local/routing_build --config Release
python -m backend.pilot_api
```

Con un emulador Android iniciado o un teléfono con depuración USB, abre otra terminal en la misma carpeta. El túnel conecta el puerto local del dispositivo con el servidor en el equipo. Para varios dispositivos, usa el mismo identificador con `adb -s` y `flutter run -d`.

```powershell
& "$env:LOCALAPPDATA/Android/sdk/platform-tools/adb.exe" reverse tcp:8765 tcp:8765
Set-Location app_flutter
flutter pub get
flutter run
```

El APK de demostración está en `app_flutter/build/app/outputs/flutter-apk/app-debug.apk`. También puede instalarse con `adb install -r` seguido de la ruta al APK. El servidor y el túnel deben estar disponibles para consultar los recorridos. Para otro servidor se puede indicar `--dart-define=PERA_API=https://servidor` al compilar.

## Consulta

Los endpoints `GET /pilot/ida` y `GET /pilot/vuelta` están limitados a los dos trayectos con cobertura revisada. Python abre la base en modo lectura y prepara el grafo del piloto. Cada petición ejecuta la búsqueda en C++, comprueba sus aristas contra la revisión y ensambla su geometría. El motor nativo recorre las aristas de llegada asociadas a las casetas y devuelve en orden los pasos y el total en centavos de COP. Python valida ambos contra la auditoría antes de responder.

El mapa se dibuja con la geometría devuelta y una capa local simplificada de las vías principales, secundarias y troncales del extracto OSM del piloto. La pantalla puede dibujarse sin un proveedor externo de teselas. La cartografía se atribuye a [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).

La [auditoría de cobertura](../data/validation/pilot_caribe_2026-11-27/directed/official_toll_coverage.json) fija la revisión y los importes. El servicio requiere los archivos de esa revisión, SQLite y el binding nativo compilado para la versión de Python del equipo.

## Estimar el viaje

Ingresa el rendimiento en km/L y el precio del combustible en COP/L, sin separador de miles. Se admite coma o punto decimal. **Calcular gasto** muestra los litros estimados, el costo de combustible, los peajes y el total para el sentido elegido. El precio lo proporciona quien consulta.

Flutter consulta `GET /pilot/trip` con `origin` y `destination`. Los parámetros opcionales `m_per_l` y `cent_per_l` se envían juntos. C++ utiliza la distancia de cada arista, redondea el combustible al centavo por arista y suma los peajes auditados. Los litros se calculan con la distancia total y se redondean solo para mostrarlos.

Para la duración usamos la velocidad media modelada por OSRM para cada sentido de La Cordialidad. Tomamos la distancia y la duración de la [referencia local capturada](../data/validation/pilot_caribe_2026-11-27/driving_reference_report.json) y aplicamos esa media a las distancias del trazado de PERA. Las anclas de los recorridos de referencia difieren de las del piloto. Esta estimación de conducción excluye paradas y esperas adicionales y carece de ajuste por tráfico en vivo.
