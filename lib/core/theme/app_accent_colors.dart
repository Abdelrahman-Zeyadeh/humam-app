import 'package:flutter/material.dart';

import 'app_colors.dart';

/// باقات ألوان وثيمات التطبيق المتكاملة (الخلفيات، الإطارات، الأزرار، التمييز)
class AppAccentColor {
  const AppAccentColor({
    required this.id,
    required this.label,
    required this.color,
    required this.onColor,
    this.primaryLight = AppColors.navy,
    this.surfaceLight = AppColors.cream,
    this.primaryDark = AppColors.navyDeep,
  });

  final String id;
  final String label;
  final Color color;
  final Color onColor;
  final Color primaryLight;
  final Color surfaceLight;
  final Color primaryDark;
}

const kEmeraldAppAccentColor = AppAccentColor(
  id: 'emerald',
  label: 'الأندلسي الملكي (الزمرد والذهب العتيق)',
  color: Color(0xFF135B4C),
  onColor: Colors.white,
  primaryLight: Color(0xFF135B4C),
  surfaceLight: Color(0xFFF7F3E8), // كريمي صحيفة اليوم v2
  primaryDark: Color(0xFF0B1B18), // أسود زمردي دافئ v2
);

const kGoldAppAccentColor = AppAccentColor(
  id: 'gold',
  label: 'الذهب الأندلسي العاجي',
  color: Color(0xFFC5A059),
  onColor: Colors.white,
  primaryLight: Color(0xFF7A5E2E),
  surfaceLight: Color(0xFFFAF7F0),
  primaryDark: Color(0xFF241C10),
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
