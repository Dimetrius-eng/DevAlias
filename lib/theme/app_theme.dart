import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const Color ink = Color(0xFF0B1026);
  static const Color surface = Color(0xFF171E3B);
  static const Color mint = Color(0xFF51D6B5);
  static const Color coral = Color(0xFFFFA23A);
  static const Color cloud = Color(0xFF2468B3);
  static const Color textPrimary = Color(0xFF18213F);

  static ThemeData get light => _theme(Brightness.light, cloud);
  static ThemeData get dark => _theme(Brightness.dark, ink);

  static ThemeData _theme(Brightness brightness, Color background) {
    final isDark = brightness == Brightness.dark;
    final colors = ColorScheme.fromSeed(seedColor: mint, brightness: brightness)
        .copyWith(
          primary: isDark ? mint : const Color(0xFFFF8A00),
          secondary: isDark ? coral : const Color(0xFF86BEFF),
          surface: isDark ? surface : const Color(0xFF3B7FC7),
          onPrimary: Colors.white,
          onSecondary: Colors.white,
          onSurface: isDark ? null : Colors.white,
          onSurfaceVariant: isDark ? null : const Color(0xFFD8E9FF),
        );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: colors.onSurface,
        centerTitle: true,
      ),
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          fontSize: 34,
          height: 1.05,
          fontWeight: FontWeight.w800,
          color: colors.onSurface,
        ),
        headlineSmall: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          color: colors.onSurface,
        ),
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: colors.onSurface,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          height: 1.45,
          color: colors.onSurface,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.4,
          color: colors.onSurface.withValues(alpha: .72),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          foregroundColor: isDark ? ink : Colors.white,
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          side: BorderSide(color: colors.primary.withValues(alpha: .5)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: isDark ? mint : const Color(0xFFFFC166),
        ),
      ),
    );
  }
}
