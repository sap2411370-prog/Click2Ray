import 'package:flutter/material.dart';

/// Click2Ray visual system: deep navy surfaces, restrained cyan light and mint status.
abstract final class Click2RayTheme {
  static const Color background = Color(0xFF07111D);
  static const Color surface = Color(0xFF0D1D2B);
  static const Color surfaceRaised = Color(0xFF142B3E);
  static const Color border = Color(0xFF20384B);
  static const Color cyan = Color(0xFF21B6D7);
  static const Color cyanBright = Color(0xFF62DDF0);
  static const Color mint = Color(0xFF54E0B0);
  static const Color text = Color(0xFFEAF6FC);
  static const Color muted = Color(0xFF9BB4C5);

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: cyan,
      brightness: Brightness.dark,
      surface: surface,
    ).copyWith(
      primary: cyan,
      secondary: mint,
      tertiary: cyanBright,
      surface: surface,
      onSurface: text,
      outline: border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      dividerColor: border,
      splashColor: cyan.withOpacity(.08),
      highlightColor: cyan.withOpacity(.05),
      iconTheme: const IconThemeData(color: cyanBright, size: 22),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(color: text, fontWeight: FontWeight.w900, letterSpacing: -.4),
        headlineMedium: TextStyle(color: text, fontWeight: FontWeight.w900),
        titleLarge: TextStyle(color: text, fontWeight: FontWeight.w800),
        titleMedium: TextStyle(color: text, fontWeight: FontWeight.w700),
        bodyLarge: TextStyle(color: text, height: 1.45),
        bodyMedium: TextStyle(color: Color(0xFFD4E3EC), height: 1.4),
        bodySmall: TextStyle(color: muted, height: 1.35),
        labelLarge: TextStyle(fontWeight: FontWeight.w800, letterSpacing: .1),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(color: text, fontSize: 18, fontWeight: FontWeight.w900),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 1,
        shadowColor: const Color(0x3348D8F0),
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0x3321B6D7)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: border),
        ),
        titleTextStyle: const TextStyle(color: text, fontSize: 18, fontWeight: FontWeight.w800),
        contentTextStyle: const TextStyle(color: Color(0xFFD4E3EC), height: 1.5),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF0B1B29),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: cyan, width: 1.4)),
        labelStyle: const TextStyle(color: muted),
        hintStyle: const TextStyle(color: Color(0xFF6F899A)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: cyanBright,
        textColor: text,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 3),
        minLeadingWidth: 34,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: cyan,
          foregroundColor: const Color(0xFF04131E),
          disabledBackgroundColor: surfaceRaised,
          disabledForegroundColor: Colors.white38,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: cyanBright,
          side: const BorderSide(color: Color(0x6648D8F0)),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: cyanBright),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? Colors.white : muted),
        trackColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? cyan.withOpacity(.55) : border),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? cyan : Colors.transparent),
        side: const BorderSide(color: Color(0xFF7390A3)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceRaised,
        contentTextStyle: const TextStyle(color: text),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF091725),
        indicatorColor: cyan.withOpacity(.20),
        elevation: 0,
        height: 70,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? cyanBright : muted,
          size: states.contains(WidgetState.selected) ? 23 : 21,
        )),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? cyanBright : muted,
        )),
      ),
      dividerTheme: const DividerThemeData(color: border, thickness: 1, space: 1),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: cyanBright,
        linearTrackColor: Color(0x3321B6D7),
        circularTrackColor: Color(0x3321B6D7),
      ),
    );
  }
}
