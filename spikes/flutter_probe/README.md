# Prueba Flutter de PERA

Prueba aislada de compatibilidad de mapa, gráficos, Riverpod y HTTP. Usa datos sintéticos, no descarga teselas y no consulta una API real. No es la aplicación final.

Desde esta carpeta:

```powershell
flutter pub get
flutter test
flutter analyze
flutter build apk --debug
```

Las versiones están en `pubspec.lock`. La APK se instaló y abrió en el emulador Android `Pixel_9_Pro_2`; la evidencia se guarda en `../../docs/evidencia`. El emulador usado para la prueba fue cerrado al terminar.
