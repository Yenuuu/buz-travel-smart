import 'package:flutter/material.dart';

class AppTheme {
  static const Color primaryColor = Color(0xFF006A67);

  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryColor,
      primary: primaryColor,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: primaryColor,
      foregroundColor: Colors.white,
      centerTitle: true,
    ),
    // You can add Google Fonts here if needed, but the user said "or default font"
  );
}
