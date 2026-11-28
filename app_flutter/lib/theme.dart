import 'package:flutter/material.dart';

class PeraColors {
  static const ink = Color(0xff163c3a);
  static const inkSoft = Color(0xff3c5954);
  static const teal = Color(0xff08736c);
  static const tealSoft = Color(0xffd7ebe8);
  static const gold = Color(0xffa2491a);
  static const goldSoft = Color(0xfff4e4cc);
  static const paper = Color(0xfffaf9f4);
  static const surface = Color(0xffffffff);
  static const sage = Color(0xffedf2ec);
  static const border = Color(0xffd5dfd8);
  static const danger = Color(0xffb42318);
  static const dangerSoft = Color(0xfffee4e2);
  static const mapBg = Color(0xffe8eddf);
  static const mapRoad = Color(0xffb8c6b7);
}

ThemeData buildPeraTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: PeraColors.teal,
    surface: PeraColors.paper,
    primary: PeraColors.teal,
    secondary: PeraColors.gold,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: PeraColors.paper,
    cardTheme: CardThemeData(
      color: PeraColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: PeraColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: PeraColors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PeraColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PeraColors.border),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PeraColors.teal,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}

String formatCop(int? cents) {
  if (cents == null) return 'N/D';
  final neg = cents < 0;
  final abs = neg ? -cents : cents;
  final pesos = abs ~/ 100;
  final rem = abs % 100;
  final grouped = pesos.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]}.',
  );
  final dec = rem == 0 ? '' : ',${rem.toString().padLeft(2, '0')}';
  return '${neg ? '-' : ''}\$ $grouped$dec';
}

String formatCopDouble(double? pesos) {
  if (pesos == null) return 'N/D';
  return formatCop((pesos * 100).round());
}

String formatKm(int metres) =>
    '${(metres / 1000.0).toStringAsFixed(1).replaceAll('.', ',')} km';

String formatDuration(int? seconds) {
  if (seconds == null) return 'N/D';
  final mins = (seconds / 60).round();
  final h = mins ~/ 60;
  final m = mins % 60;
  if (h == 0) return '$m min';
  return '$h h $m min';
}

int? parseScaledDecimal(String raw, int digits, int low, int high) {
  final parts = raw.trim().replaceAll(',', '.').split('.');
  if (parts.length > 2 ||
      parts.any((p) => !RegExp(r'^[0-9]+$').hasMatch(p)) ||
      (parts.length == 2 && parts.last.length > digits)) {
    return null;
  }
  final value = int.tryParse(
    parts.first + (parts.length == 2 ? parts.last : '').padRight(digits, '0'),
  );
  return value != null && value >= low && value <= high ? value : null;
}

String criterionLabel(String key) {
  switch (key) {
    case 'distance':
      return 'Más corta';
    case 'time':
      return 'Más rápida';
    case 'total_cost':
      return 'Más económica';
    case 'fuel':
      return 'Menor combustible';
    case 'tolls':
      return 'Menos peajes';
    default:
      return key;
  }
}

String statusLabel(String status) {
  switch (status) {
    case 'ok':
      return 'Cobertura completa';
    case 'partial':
      return 'Datos parciales';
    case 'no_route':
      return 'Sin ruta terrestre';
    case 'insufficient_data':
      return 'Datos insuficientes';
    case 'unsupported_cost_rule':
      return 'Regla especial no soportada';
    default:
      return status;
  }
}
