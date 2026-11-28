import 'package:flutter/material.dart';

class PeraColors {
  static const ink = Color(0xff123230);
  static const inkSoft = Color(0xff4a635e);
  static const inkMuted = Color(0xff728782);
  static const teal = Color(0xff08736c);
  static const tealLight = Color(0xff14968c);
  static const tealSoft = Color(0xffdff0ed);
  static const gold = Color(0xffb45318);
  static const goldSoft = Color(0xfff7ead7);
  static const paper = Color(0xfff6f7f3);
  static const surface = Color(0xffffffff);
  static const sage = Color(0xffeef3ef);
  static const border = Color(0xffdce4df);
  static const danger = Color(0xffb42318);
  static const dangerSoft = Color(0xfffee4e2);
  static const mapBg = Color(0xffe9efe2);
  static const mapRoad = Color(0xffbccab9);
  static const graphBg = Color(0xff0d2220);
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
    appBarTheme: const AppBarTheme(
      backgroundColor: PeraColors.paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: PeraColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: PeraColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: PeraColors.sage,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PeraColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PeraColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PeraColors.teal, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PeraColors.teal,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: PeraColors.ink,
        side: const BorderSide(color: PeraColors.border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: PeraColors.surface,
      selectedColor: PeraColors.tealSoft,
      side: const BorderSide(color: PeraColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: PeraColors.ink,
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

String formatCopCompact(double? pesos) {
  if (pesos == null) return 'N/D';
  if (pesos >= 1000) {
    final k = pesos / 1000.0;
    final txt = k == k.roundToDouble()
        ? k.toStringAsFixed(0)
        : k.toStringAsFixed(1).replaceAll('.', ',');
    return '\$$txt k';
  }
  return '\$${pesos.toStringAsFixed(0)}';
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
      return 'Combustible';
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
