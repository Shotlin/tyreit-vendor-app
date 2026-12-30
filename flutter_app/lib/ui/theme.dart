import 'package:flutter/material.dart';

/// The customer app's colours, used calmly.
class C {
  static const red = Color(0xFFE0301E),
      redDeep = Color(0xFFB92013),
      maroon = Color(0xFF4B0D16),
      blush = Color(0xFFFFE1DA),
      butter = Color(0xFFFFF6E3),
      marigold = Color(0xFFFFB52E),
      mint = Color(0xFFD6EDE1),
      leaf = Color(0xFF13794A),
      rubber = Color(0xFF1A1614),
      mute = Color(0xFF6E4A47),
      line = Color(0xFFEBDCC3),
      white = Color(0xFFFFFFFF);
}

/// One text style for the whole app. [w] is weight 100–800.
TextStyle ts(double size, {double w = 500, Color? c, double? h, bool tab = false}) => TextStyle(
    fontFamily: 'Anek',
    fontFamilyFallback: const ['AnekExt', 'AnekDeva'],
    fontSize: size,
    height: h ?? (size >= 28 ? 1.05 : 1.3),
    leadingDistribution: TextLeadingDistribution.even,
    color: c,
    letterSpacing: size >= 28 ? -.6 : 0,
    fontWeight: w >= 700 ? FontWeight.w700 : w >= 600 ? FontWeight.w600 : FontWeight.w500,
    fontVariations: [FontVariation('wght', w)],
    fontFeatures: tab ? const [FontFeature.tabularFigures()] : null);

ThemeData theme() => ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: C.butter,
    fontFamily: 'Anek',
    colorScheme: ColorScheme.fromSeed(seedColor: C.red, primary: C.red, surface: C.butter, onSurface: C.maroon),
    textTheme: const TextTheme().apply(bodyColor: C.maroon),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: C.red, selectionHandleColor: C.red),
    inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: C.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        hintStyle: ts(18, c: const Color(0xFF9C807A)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: C.line, width: 2)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: C.line, width: 2)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: C.red, width: 2))));
