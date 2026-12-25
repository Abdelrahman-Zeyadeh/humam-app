import 'package:flutter/material.dart';
import 'app_accent_colors.dart';
import 'app_colors.dart';

const String _kCairoFamily = 'IBMPlexSansArabic';

abstract final class AppTheme {
  static ThemeData light({AppAccentColor accent = kDefaultAppAccentColor}) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.light(
        primary: accent.primaryLight,
        onPrimary: Colors.white,
        secondary: accent.color,
        onSecondary: accent.onColor,
        surface: accent.surfaceLight,
        onSurface: AppColors.ink,
        error: const Color(0xFFB3261E),
        onError: Colors.white,
      ),
      scaffoldBackgroundColor: accent.surfaceLight,
      fontFamily: _kCairoFamily,
    );

    return base.copyWith(
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: accent.surfaceLight,
        foregroundColor: accent.primaryLight,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: accent.primaryLight),
        titleTextStyle: TextStyle(
          fontFamily: _kCairoFamily,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: accent.primaryLight,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: AppColors.paper,
        selectedItemColor: accent.color,
        unselectedItemColor: AppColors.inkSoft,
        selectedLabelStyle: const TextStyle(
          fontFamily: _kCairoFamily,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: const TextStyle(
          fontFamily: _kCairoFamily,
          fontSize: 10,
          fontWeight: FontWeight.w500,
        ),
        type: BottomNavigationBarType.fixed,
        elevation: 4,
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.line,
        space: 1,
      ),
      cardTheme: base.cardTheme.copyWith(
        color: AppColors.paper,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.paper,
        elevation: 8,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.line),
        ),
        iconColor: AppColors.ink,
        textStyle: const TextStyle(
          fontFamily: _kCairoFamily,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: AppColors.ink,
        ),
      ),
    );
  }

  static ThemeData dark({
    AppAccentColor accent = kDefaultAppAccentColor,
    bool isAmoled = false,
  }) {
    final bgColor = isAmoled ? Colors.black : accent.primaryDark;
    final surfaceColor = isAmoled ? const Color(0xFF101010) : AppColors.surfaceDark;
    final darkAccent = accent.colorDark;
    final cardBorder = isAmoled
        ? const BorderSide(color: Color(0xFF222222))
        : const BorderSide(color: AppColors.lineDark);

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.dark(
        primary: darkAccent,
        onPrimary: const Color(0xFF0A1411),
        secondary: darkAccent,
        onSecondary: const Color(0xFF0A1411),
        surface: surfaceColor,
        onSurface: AppColors.inkOnDark,
        error: const Color(0xFFCF6679),
        onError: Colors.black,
      ),
      scaffoldBackgroundColor: bgColor,
      fontFamily: _kCairoFamily,
    );

    return base.copyWith(
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: bgColor,
        foregroundColor: AppColors.inkOnDark,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: const TextStyle(
          fontFamily: _kCairoFamily,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.inkOnDark,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: surfaceColor,
        selectedItemColor: darkAccent,
        unselectedItemColor: AppColors.inkSoftOnDark,
        selectedLabelStyle: const TextStyle(
          fontFamily: _kCairoFamily,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: const TextStyle(
          fontFamily: _kCairoFamily,
          fontSize: 10,
          fontWeight: FontWeight.w500,
        ),
        type: BottomNavigationBarType.fixed,
        elevation: 6,
      ),
      dividerTheme: DividerThemeData(
        color: isAmoled ? const Color(0xFF1F1F1F) : AppColors.lineDark,
        space: 1,
      ),
      cardTheme: base.cardTheme.copyWith(
        color: surfaceColor,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: cardBorder,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surfaceColor,
        elevation: 10,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: cardBorder,
        ),
        iconColor: AppColors.inkOnDark,
        textStyle: const TextStyle(
          fontFamily: _kCairoFamily,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: AppColors.inkOnDark,
        ),
      ),
    );
  }
}
