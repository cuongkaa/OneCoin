import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPalette {
  // Primary Aqua-Pastel Brand (Inspired by Reference Design System)
  static const Color primary = Color(0xFF5BC0CB);
  static const Color primaryDark = Color(0xFF3E9FA9);
  static const Color primarySoft = Color(0xFFECFAFB);
  static const Color mintSurface = Color(0xFFDDF4F6);
  static const Color mintBorder = Color(0xFF9FE0E8);
  static const Color fabSlate = Color(0xFF3E5C6B);

  // Neutral Surfaces
  static const Color lightBg = Color(0xFFF7FAF9);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFE5EEF0);
  static const Color darkBg = Color(0xFF0E1722);
  static const Color darkCard = Color(0xFF162332);
  static const Color darkBorder = Color(0xFF243548);

  // Text Colors
  static const Color textPrimaryLight = Color(0xFF1E293B);
  static const Color textSecondaryLight = Color(0xFF64748B);
  static const Color textPrimaryDark = Color(0xFFF8FAFC);
  static const Color textSecondaryDark = Color(0xFF94A3B8);

  // Semantic Financial Accents
  static const Color income = Color(0xFF38A169);
  static const Color expense = Color(0xFFE56B6F);
  static const Color warning = Color(0xFFF59E0B);
  static const Color aiAccent = Color(0xFF5BC0CB);
  static const Color info = Color(0xFF3B82F6);
}

class ThemeProvider extends ChangeNotifier {
  bool _isDarkMode = false;

  bool get isDarkMode => _isDarkMode;

  ThemeProvider() {
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    _isDarkMode = prefs.getBool('isDarkMode') ?? false;
    notifyListeners();
  }

  Future<void> toggleTheme(bool value) async {
    _isDarkMode = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isDarkMode', value);
    notifyListeners();
  }

  ThemeData get themeData => _isDarkMode ? _darkTheme : _lightTheme;

  // ── Light Theme (Aqua-Pastel Minimalist) ──
  static final ThemeData _lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    primaryColor: AppPalette.primary,
    scaffoldBackgroundColor: AppPalette.lightBg,
    cardColor: AppPalette.lightCard,
    dividerColor: AppPalette.lightBorder,
    colorScheme: const ColorScheme.light(
      primary: AppPalette.primary,
      secondary: AppPalette.fabSlate,
      surface: AppPalette.lightCard,
      onSurface: AppPalette.textPrimaryLight,
      surfaceContainerHighest: Color(0xFFEEF6F7),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppPalette.lightBg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppPalette.textPrimaryLight,
      elevation: 0,
      centerTitle: false,
      iconTheme: IconThemeData(color: AppPalette.textPrimaryLight),
      titleTextStyle: TextStyle(
        color: AppPalette.textPrimaryLight,
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
    ),
    bottomAppBarTheme: const BottomAppBarThemeData(
      color: AppPalette.lightCard,
      surfaceTintColor: Colors.transparent,
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: AppPalette.primaryDark,
      unselectedLabelColor: AppPalette.textSecondaryLight,
      indicatorColor: AppPalette.primary,
      dividerColor: Colors.transparent,
      labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
      unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w500, fontSize: 13.5),
    ),
    iconTheme: const IconThemeData(color: AppPalette.textPrimaryLight),
    listTileTheme: const ListTileThemeData(
      iconColor: AppPalette.textSecondaryLight,
    ),
    textTheme: const TextTheme(
      bodyLarge: TextStyle(color: AppPalette.textPrimaryLight),
      bodyMedium: TextStyle(color: AppPalette.textPrimaryLight),
      bodySmall: TextStyle(color: AppPalette.textSecondaryLight),
      titleLarge: TextStyle(
        color: AppPalette.textPrimaryLight,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: TextStyle(
        color: AppPalette.textPrimaryLight,
        fontWeight: FontWeight.w600,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppPalette.lightBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppPalette.lightBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppPalette.primary, width: 1.6),
      ),
      labelStyle: const TextStyle(color: AppPalette.textSecondaryLight),
    ),
    visualDensity: VisualDensity.adaptivePlatformDensity,
  );

  // ── Dark Theme (Deep Ocean Slate) ──
  static final ThemeData _darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    primaryColor: AppPalette.primary,
    scaffoldBackgroundColor: AppPalette.darkBg,
    cardColor: AppPalette.darkCard,
    dividerColor: AppPalette.darkBorder,
    colorScheme: const ColorScheme.dark(
      primary: Color(0xFF6CD1DC),
      secondary: Color(0xFF94BAC8),
      surface: AppPalette.darkCard,
      onSurface: AppPalette.textPrimaryDark,
      surfaceContainerHighest: Color(0xFF1F3044),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppPalette.darkBg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppPalette.textPrimaryDark,
      elevation: 0,
      centerTitle: false,
      iconTheme: IconThemeData(color: AppPalette.textPrimaryDark),
      titleTextStyle: TextStyle(
        color: AppPalette.textPrimaryDark,
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
    ),
    bottomAppBarTheme: const BottomAppBarThemeData(
      color: AppPalette.darkCard,
      surfaceTintColor: Colors.transparent,
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: Color(0xFF6CD1DC),
      unselectedLabelColor: AppPalette.textSecondaryDark,
      indicatorColor: Color(0xFF6CD1DC),
      dividerColor: Colors.transparent,
      labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
      unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w500, fontSize: 13.5),
    ),
    iconTheme: const IconThemeData(color: AppPalette.textPrimaryDark),
    listTileTheme: const ListTileThemeData(
      iconColor: AppPalette.textSecondaryDark,
      textColor: AppPalette.textPrimaryDark,
    ),
    textTheme: const TextTheme(
      bodyLarge: TextStyle(color: AppPalette.textPrimaryDark),
      bodyMedium: TextStyle(color: AppPalette.textPrimaryDark),
      bodySmall: TextStyle(color: AppPalette.textSecondaryDark),
      titleLarge: TextStyle(
        color: AppPalette.textPrimaryDark,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: TextStyle(
        color: AppPalette.textPrimaryDark,
        fontWeight: FontWeight.w600,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppPalette.darkBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppPalette.darkBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFF6CD1DC), width: 1.6),
      ),
      labelStyle: const TextStyle(color: AppPalette.textSecondaryDark),
    ),
    visualDensity: VisualDensity.adaptivePlatformDensity,
  );
}
