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
