import 'package:flutter/material.dart';

class AppTheme {
  static const Color primary = Color(0xFF14171A);
  static const Color accent = Color(0xFF0F62FE);
  static const Color liveGreen = Color(0xFF0E7C47);
  static const Color background = Color(0xFFF4F4F0);
  static const Color cardBg = Colors.white;
  static const Color textMain = Color(0xFF14171A);
  static const Color textMuted = Color(0xFF5C636A);

  static const Color darkBg = Color(0xFF111317);
  static const Color darkCard = Color(0xFF1A1D23);
  static const Color darkBorder = Color(0xFF2C313A);
  static const Color darkText = Color(0xFFF2F4F8);
  static const Color darkMuted = Color(0xFF9AA2AC);

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: Brightness.light,
        surface: cardBg,
      ),
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1,
        titleTextStyle: TextStyle(
          color: primary,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        iconTheme: IconThemeData(color: primary),
      ),
      cardTheme: CardTheme(
        color: cardBg,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFDCDCD4), width: 1),
        ),
      ),
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF4D8BFF),
        brightness: Brightness.dark,
        surface: darkCard,
      ),
      scaffoldBackgroundColor: darkBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: darkCard,
        elevation: 0,
        scrolledUnderElevation: 1,
        titleTextStyle: TextStyle(
          color: darkText,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        iconTheme: IconThemeData(color: darkText),
      ),
      cardTheme: CardTheme(
        color: darkCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: darkBorder, width: 1),
        ),
      ),
    );
  }
}
