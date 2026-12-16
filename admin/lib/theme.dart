import 'package:flutter/material.dart';

/// The admin app is monochrome: black, white and greys only. In charts,
/// white means it grew and black means it fell (see stats_screen.dart).
abstract final class Mono {
  static const black = Color(0xFF000000);
  static const white = Color(0xFFFFFFFF);
}

/// Design rule: no rounded corners anywhere.
const sharp = RoundedRectangleBorder();

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final ink = dark ? Mono.white : Mono.black;
  final paper = dark ? const Color(0xFF0A0A0A) : Mono.white;
  final colors = ColorScheme(
    brightness: brightness,
    primary: ink,
    onPrimary: paper,
    primaryContainer: dark ? const Color(0xFF2A2A2A) : const Color(0xFFEDEDED),
    onPrimaryContainer: ink,
    secondary: dark ? const Color(0xFFBDBDBD) : const Color(0xFF424242),
    onSecondary: paper,
    secondaryContainer: dark
        ? const Color(0xFF222222)
        : const Color(0xFFF2F2F2),
    onSecondaryContainer: ink,
    // Problems are shown in plain ink (bold), not in colour.
    error: ink,
    onError: paper,
    surface: paper,
    onSurface: dark ? const Color(0xFFF2F2F2) : const Color(0xFF111111),
    onSurfaceVariant: dark ? const Color(0xFF9E9E9E) : const Color(0xFF616161),
    outline: dark ? const Color(0xFF757575) : const Color(0xFF8A8A8A),
    outlineVariant: dark ? const Color(0xFF2E2E2E) : const Color(0xFFE0E0E0),
    surfaceContainerHighest: dark
        ? const Color(0xFF1E1E1E)
        : const Color(0xFFF4F4F4),
    inverseSurface: ink,
    onInverseSurface: paper,
  );
  final cardColor = dark ? const Color(0xFF141414) : Mono.white;
  final onBar = ink;
  final buttonText = const TextStyle(fontSize: 16, fontWeight: FontWeight.w600);

  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: colors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: paper,
      foregroundColor: onBar,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      shape: Border(bottom: BorderSide(color: colors.outlineVariant)),
      titleTextStyle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: onBar,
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
