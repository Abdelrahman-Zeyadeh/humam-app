import 'package:flutter/material.dart';

import 'app_colors.dart';

/// باقات ألوان وثيمات التطبيق المتكاملة (الخلفيات، الإطارات، الأزرار، التمييز)
class AppAccentColor {
  const AppAccentColor({
    required this.id,
    required this.label,
    required this.color,
    required this.colorDark,
    required this.onColor,
    this.primaryLight = AppColors.navy,
    this.surfaceLight = AppColors.cream,
    this.primaryDark = AppColors.navyDeep,
  });

  final String id;
  final String label;
  final Color color;
  final Color colorDark;
  final Color onColor;
  final Color primaryLight;
  final Color surfaceLight;
  final Color primaryDark;
}

const kEmeraldAppAccentColor = AppAccentColor(
  id: 'emerald',
  label: 'الأندلسي المتوازن (الأبيض والزمردي)',
  color: AppColors.green,
  colorDark: AppColors.greenOnDark,
  onColor: Colors.white,
  primaryLight: AppColors.green,
  surfaceLight: AppColors.cream,
  primaryDark: AppColors.bgDark,
);

const kGoldAppAccentColor = AppAccentColor(
  id: 'gold',
  label: 'الذهب الأندلسي العاجي',
  color: Color(0xFF916E2B), // تباين >= 4.5:1 مع النص الأبيض بالوضع النهاري
  colorDark: Color(0xFFD4B675), // ذهبي مطفأ دافئ للوضع الليلي
  onColor: Colors.white,
  primaryLight: Color(0xFF7A5E2E),
  surfaceLight: Color(0xFFFAF7F0),
  primaryDark: Color(0xFF14110D),
);

const kDefaultAppAccentColor = kEmeraldAppAccentColor;

const List<AppAccentColor> kAppAccentColors = [
  kEmeraldAppAccentColor,
  kGoldAppAccentColor,
];

const String kDefaultAccentColorId = 'emerald';

AppAccentColor appAccentColorById(String id) => kAppAccentColors.firstWhere(
  (c) => c.id == id,
  orElse: () => kDefaultAppAccentColor,
);
