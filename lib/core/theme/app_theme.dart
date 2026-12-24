import 'package:flutter/material.dart';

/// FReduce brand palette — matching the presentation deck:
/// Deep forest green, sage green, amber gold, terracotta & warm cream.
class AppTheme {
  static const Color forestGreen = Color(0xFF1F4A33);
  static const Color forestDark = Color(0xFF163826);
  static const Color sageGreen = Color(0xFF5B9E63);
  static const Color softSage = Color(0xFFE6F0E7);
  static const Color amberGold = Color(0xFFD49E3B);
  static const Color amberSoft = Color(0xFFFCF3E0);
  static const Color terracotta = Color(0xFFB85A3A);
  static const Color terracottaSoft = Color(0xFFFAEAE4);
  static const Color warmCream = Color(0xFFF7F4EC);
  static const Color cardColor = Colors.white;
  static const Color inkPrimary = Color(0xFF14241B);
  static const Color inkSecondary = Color(0xFF516258);

  // Backwards-compatible aliases
  static const Color primaryGreen = forestGreen;
  static const Color primaryGreenLight = sageGreen;
  static const Color primaryGreenDark = forestDark;
  static const Color surfaceColor = warmCream;
  static const Color textPrimary = inkPrimary;
  static const Color textSecondary = inkSecondary;
  static const Color accentAmber = amberGold;
  static const Color accentRed = terracotta;

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: forestGreen,
      primary: forestGreen,
      onPrimary: Colors.white,
      secondary: sageGreen,
      onSecondary: Colors.white,
      tertiary: amberGold,
      surface: warmCream,
      onSurface: inkPrimary,
      error: terracotta,
    );

    final textTheme = const TextTheme(
      headlineLarge: TextStyle(
        color: inkPrimary,
        fontSize: 28,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
      ),
      headlineMedium: TextStyle(
        color: inkPrimary,
        fontSize: 24,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
      ),
      headlineSmall: TextStyle(
        color: inkPrimary,
        fontSize: 22,
        fontWeight: FontWeight.w700,
      ),
      titleLarge: TextStyle(
        color: inkPrimary,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
      titleMedium: TextStyle(
        color: inkPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
      titleSmall: TextStyle(
        color: inkPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: TextStyle(
        color: inkPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.4,
      ),
      bodyMedium: TextStyle(
        color: inkPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.4,
      ),
      bodySmall: TextStyle(
        color: inkSecondary,
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        height: 1.35,
      ),
      labelLarge: TextStyle(
        color: inkPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
      labelMedium: TextStyle(
        color: inkSecondary,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
      ),
      labelSmall: TextStyle(
        color: inkSecondary,
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: warmCream,
      appBarTheme: const AppBarTheme(
        backgroundColor: warmCream,
        foregroundColor: inkPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: forestGreen,
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: forestGreen),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFE4E0D5)),
        ),
        margin: const EdgeInsets.symmetric(vertical: 7),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFD5D0C3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFD5D0C3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: forestGreen, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: terracotta, width: 1.5),
        ),
        labelStyle: const TextStyle(color: inkSecondary, fontSize: 15),
        hintStyle: const TextStyle(color: inkSecondary, fontSize: 14.5),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: forestGreen,
          foregroundColor: Colors.white,
          minimumSize: const Size(double.infinity, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          elevation: 0,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: forestGreen,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: forestGreen,
          minimumSize: const Size(double.infinity, 50),
          side: const BorderSide(color: forestGreen, width: 1.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: softSage,
        selectedColor: forestGreen,
        labelStyle: const TextStyle(
          color: forestGreen,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }
}
