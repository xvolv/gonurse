import 'package:flutter/material.dart';

/// GoNurse brand colours, taken from the app icon.
abstract final class Brand {
  /// The red cross: the main brand colour.
  static const red = Color(0xFFD12824);
  static const redDark = Color(0xFF9E1B18);

  /// The brown background: the second colour.
  static const brown = Color(0xFFBA7749);
  static const brownDark = Color(0xFF7A4A2A);

  /// The book pages: warm cream for surfaces.
  static const cream = Color(0xFFF8D9B4);
  static const paper = Color(0xFFFFFAF5);
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final base = ColorScheme.fromSeed(
    seedColor: Brand.red,
    brightness: brightness,
  );
  final colors = base.copyWith(
    primary: dark ? const Color(0xFFFF8A80) : Brand.red,
    onPrimary: dark ? const Color(0xFF5C0A08) : Colors.white,
    primaryContainer: dark ? const Color(0xFF5C1412) : const Color(0xFFFDE3E1),
    onPrimaryContainer: dark ? const Color(0xFFFFDAD6) : Brand.redDark,
    secondary: dark ? const Color(0xFFE0AE88) : Brand.brown,
    onSecondary: dark ? const Color(0xFF3A2212) : Colors.white,
    secondaryContainer: dark
        ? const Color(0xFF4A3020)
        : const Color(0xFFFBE9D7),
    onSecondaryContainer: dark ? const Color(0xFFF8D9B4) : Brand.brownDark,
    surface: dark ? const Color(0xFF1C1614) : Brand.paper,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: colors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF2A1E1A) : Brand.red,
      foregroundColor: dark ? colors.onSurface : Colors.white,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: dark ? colors.onSurface : Colors.white,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: dark ? const Color(0xFF261D1A) : Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: dark ? const Color(0xFF4A3A33) : const Color(0xFFEAD7C6),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant),
  );
}
