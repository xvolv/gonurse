import 'package:flutter/material.dart';

/// GoNurse brand colours, taken from the app icon.
abstract final class Brand {
  /// The red cross: the main brand colour.
  static const red = Color(0xFFD12824);
  static const redDark = Color(0xFF9E1B18);

  /// The brown background: the second colour.
  static const brown = Color(0xFFBA7749);
  static const brownDark = Color(0xFF7A4A2A);

  /// The book pages: warm cream.
  static const cream = Color(0xFFF8D9B4);
  static const paper = Color(0xFFFFFAF5);
}

/// Design rule: no rounded corners anywhere.
const sharp = RoundedRectangleBorder();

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
        : const Color(0xFFFBEBDB),
    onSecondaryContainer: dark ? Brand.cream : Brand.brownDark,
    surface: dark ? const Color(0xFF1C1614) : Brand.paper,
    outlineVariant: dark ? const Color(0xFF4A3A33) : const Color(0xFFE8D6C6),
  );
  final cardColor = dark ? const Color(0xFF261D1A) : Colors.white;
  final onBar = dark ? colors.onSurface : Colors.white;
  final buttonText = const TextStyle(fontSize: 16, fontWeight: FontWeight.w600);

  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: colors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF2A1E1A) : Brand.red,
      foregroundColor: onBar,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      shape: const Border(),
      titleTextStyle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: onBar,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: cardColor,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      indicatorShape: sharp,
      indicatorColor: colors.primaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? colors.primary
              : colors.onSurfaceVariant,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? colors.primary
              : colors.onSurfaceVariant,
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      shape: sharp,
      backgroundColor: colors.primary,
      foregroundColor: colors.onPrimary,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: cardColor,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        textStyle: buttonText,
        shape: sharp,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        textStyle: buttonText,
        shape: sharp,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: buttonText, shape: sharp),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(shape: sharp),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(shape: sharp),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(shape: sharp),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: colors.primary, width: 2),
      ),
    ),
    dialogTheme: const DialogThemeData(shape: sharp),
    popupMenuTheme: const PopupMenuThemeData(shape: sharp),
    menuTheme: const MenuThemeData(
      style: MenuStyle(shape: WidgetStatePropertyAll(sharp)),
    ),
    snackBarTheme: const SnackBarThemeData(
      shape: sharp,
      behavior: SnackBarBehavior.fixed,
    ),
    chipTheme: const ChipThemeData(shape: sharp),
    checkboxTheme: const CheckboxThemeData(shape: sharp),
    bottomSheetTheme: const BottomSheetThemeData(
      shape: sharp,
      showDragHandle: false,
    ),
    listTileTheme: const ListTileThemeData(shape: sharp),
    badgeTheme: BadgeThemeData(backgroundColor: colors.primary),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: colors.inverseSurface),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      linearTrackColor: Colors.transparent,
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 1),
    splashFactory: InkRipple.splashFactory,
  );
}
