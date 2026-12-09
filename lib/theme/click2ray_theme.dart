import 'package:flutter/material.dart';

/// Lightweight dark neon identity for Click2Ray.
abstract final class Click2RayTheme {
  static const Color background = Color(0xFF07111D);
  static const Color surface = Color(0xFF102233);
  static const Color surfaceRaised = Color(0xFF142B3E);
  static const Color border = Color(0xFF20384B);
  static const Color cyan = Color(0xFF21B6D7);
  static const Color cyanBright = Color(0xFF48D8F0);
  static const Color mint = Color(0xFF54E0B0);
  static const Color text = Color(0xFFEAF6FC);

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(seedColor: cyan, brightness: Brightness.dark, surface: surface);
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      dividerColor: border,
      appBarTheme: const AppBarTheme(
        backgroundColor: background, foregroundColor: text,
        centerTitle: false, elevation: 0, scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: surface, elevation: 1, shadowColor: const Color(0x3348D8F0),
        surfaceTintColor: Colors.transparent, margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0x3321B6D7)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface, surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: border)),
        titleTextStyle: const TextStyle(color: text, fontSize: 18, fontWeight: FontWeight.w800),
        contentTextStyle: const TextStyle(color: Color(0xFFD4E3EC), height: 1.5),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: const Color(0xFF0B1B29),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: cyan, width: 1.4)),
        labelStyle: const TextStyle(color: Color(0xFF9BB4C5)),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: cyanBright, textColor: text,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: cyan, foregroundColor: const Color(0xFF04131E),
          disabledBackgroundColor: surfaceRaised, disabledForegroundColor: Colors.white38,
          elevation: 0, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: cyanBright, side: const BorderSide(color: Color(0x6648D8F0)),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: cyanBright),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? Colors.white : const Color(0xFF9BB4C5)),
        trackColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? cyan.withOpacity(.55) : border),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? cyan : Colors.transparent),
        side: const BorderSide(color: Color(0xFF7390A3)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceRaised, contentTextStyle: const TextStyle(color: text),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF091725), indicatorColor: cyan.withOpacity(.20),
        elevation: 0, height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? cyanBright : const Color(0xFF91A9B9),
        )),
      ),
      dividerTheme: const DividerThemeData(color: border, thickness: 1, space: 1),
    );
  }
}
