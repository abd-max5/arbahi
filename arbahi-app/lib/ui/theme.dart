import 'package:flutter/material.dart';

class ArbahiColors {
  static const green900 = Color(0xFF053B27);
  static const green800 = Color(0xFF0B5D3B); // الأخضر الداكن الأساسي
  static const green600 = Color(0xFF15803D);
  static const profit = Color(0xFF16A34A);
  static const loss = Color(0xFFDC2626);
  static const warning = Color(0xFFD97706);
  static const surfaceLight = Color(0xFFF5F7F6);
  static const surfaceDark = Color(0xFF0E1512);
  static const cardDark = Color(0xFF16201B);

  static Color forValue(num v) => v < 0 ? loss : profit;
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: ArbahiColors.green800,
    brightness: b,
    primary: dark ? const Color(0xFF4ADE80) : ArbahiColors.green800,
    surface: dark ? ArbahiColors.surfaceDark : ArbahiColors.surfaceLight,
    error: ArbahiColors.loss,
  );
  final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: b,
      fontFamily: 'PlexArabic');
  final text = base.textTheme;
  final card = dark ? ArbahiColors.cardDark : Colors.white;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: dark ? Colors.white12 : const Color(0xFFE2E8E5)),
  );
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: dark ? Colors.white10 : const Color(0xFFE8EDEA)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
          borderSide: BorderSide(color: scheme.primary, width: 1.6)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: card,
      indicatorColor: scheme.primary.withValues(alpha: 0.14),
      labelTextStyle: WidgetStatePropertyAll(
          text.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
    ),
  );
}
