import 'package:flutter/material.dart';

/// Click2Ray visual system: charcoal surfaces, gold actions and crisp white text.
abstract final class Click2RayTheme {
  static const Color background = Color(0xFF101113);
  static const Color surface = Color(0xFF191A1D);
  static const Color surfaceRaised = Color(0xFF242529);
  static const Color border = Color(0xFF38393D);
  static const Color gold = Color(0xFFFFC21A);
  static const Color goldBright = Color(0xFFFFD65A);
  static const Color goldDeep = Color(0xFFE5A900);
  static const Color success = Color(0xFF53C98B);
  static const Color danger = Color(0xFFFF6B6B);
  static const Color text = Color(0xFFF7F7F5);
  static const Color muted = Color(0xFFAAA9A3);

  // Compatibility aliases for legacy widgets; values now follow the new brand.
  static const Color cyan = gold;
  static const Color cyanBright = goldBright;
  static const Color mint = success;

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: gold,
      brightness: Brightness.dark,
      surface: surface,
    ).copyWith(
      primary: gold,
      onPrimary: const Color(0xFF171717),
      secondary: goldBright,
      onSecondary: const Color(0xFF171717),
      tertiary: success,
      error: danger,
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
      splashColor: gold.withOpacity(.10),
      highlightColor: gold.withOpacity(.06),
      iconTheme: const IconThemeData(color: goldBright, size: 22),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(color: text, fontWeight: FontWeight.w900, letterSpacing: -.4),
        headlineMedium: TextStyle(color: text, fontWeight: FontWeight.w900),
        titleLarge: TextStyle(color: text, fontWeight: FontWeight.w800),
        titleMedium: TextStyle(color: text, fontWeight: FontWeight.w700),
        bodyLarge: TextStyle(color: text, height: 1.45),
        bodyMedium: TextStyle(color: Color(0xFFE0DFDA), height: 1.4),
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
        shadowColor: const Color(0x33FFC21A),
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0x553C3522)),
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
        contentTextStyle: const TextStyle(color: Color(0xFFE0DFDA), height: 1.5),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF151619),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: gold, width: 1.5)),
        labelStyle: const TextStyle(color: muted),
        hintStyle: const TextStyle(color: Color(0xFF77766F)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: goldBright,
        textColor: text,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 3),
        minLeadingWidth: 34,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: gold,
          foregroundColor: const Color(0xFF171717),
          disabledBackgroundColor: surfaceRaised,
          disabledForegroundColor: Colors.white38,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          textStyle: const TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: goldBright,
          side: const BorderSide(color: Color(0x887A641F)),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: goldBright),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? const Color(0xFF171717) : muted),
        trackColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? gold : border),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? gold : Colors.transparent),
        checkColor: WidgetStateProperty.all(const Color(0xFF171717)),
        side: const BorderSide(color: Color(0xFF88877F)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceRaised,
        contentTextStyle: const TextStyle(color: text),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF151619),
        indicatorColor: gold.withOpacity(.18),
        elevation: 0,
        height: 70,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? goldBright : muted,
          size: states.contains(WidgetState.selected) ? 23 : 21,
        )),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? goldBright : muted,
        )),
      ),
      dividerTheme: const DividerThemeData(color: border, thickness: 1, space: 1),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: goldBright,
        linearTrackColor: Color(0x33FFC21A),
        circularTrackColor: Color(0x33FFC21A),
      ),
    );
  }
}
