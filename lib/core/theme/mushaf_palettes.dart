import 'package:flutter/material.dart';

import 'app_colors.dart';

/// لوحة ألوان صفحة المصحف: خلفية/نص لكل من الوضعين الفاتح والداكن.
class MushafColorPalette {
  const MushafColorPalette({
    required this.id,
    required this.label,
    required this.bgLight,
    required this.fgLight,
    required this.bgDark,
    required this.fgDark,
  });

  final String id;
  final String label;
  final Color bgLight;
  final Color fgLight;
  final Color bgDark;
  final Color fgDark;

  Color bg(bool isDark) => isDark ? bgDark : bgLight;
  Color fg(bool isDark) => isDark ? fgDark : fgLight;
}

/// لون خط موحَّد للوضع الداكن **بكل الباقات الثابتة** — أبيض عاجي ناعم
/// مريح للعين بلا وهج قاسٍ وبلا أي قلب لوني بني أو غريب.
const Color kMushafNightFg = Color(0xFFE6EBE9);

/// اللوحات الثابتة المتاحة (٤ ألوان هادئة للمصحف)
const List<MushafColorPalette> kMushafPalettes = [
  MushafColorPalette(
    id: 'cream',
    label: 'أبيض دافئ',
    bgLight: AppColors.cream,
    fgLight: AppColors.ink,
    bgDark: AppColors.surfaceDark,
    fgDark: kMushafNightFg,
  ),
  MushafColorPalette(
    id: 'sage',
    label: 'أخضر هادئ',
    bgLight: Color(0xFFDFEBDC),
    fgLight: Color(0xFF233528),
    bgDark: Color(0xFF1A2420),
    fgDark: kMushafNightFg,
  ),
  MushafColorPalette(
    id: 'sepia',
    label: 'ورق عتيق',
    bgLight: Color(0xFFF1E2C4),
    fgLight: Color(0xFF261D12),
    bgDark: Color(0xFF1E170E),
    fgDark: kMushafNightFg,
  ),
  MushafColorPalette(
    id: 'amoled',
    label: 'أسود ليلي',
    bgLight: Color(0xFFF7F8F9),
    fgLight: Color(0xFF111215),
    bgDark: Color(0xFF000000),
    fgDark: Color(0xFFFFFFFF),
  ),
];

MushafColorPalette mushafPaletteById(String id, {String? accentId}) {
  return switch (id) {
    'cream' || 'default' || 'theme' => kMushafPalettes[0],
    'sage' || 'mint' => kMushafPalettes[1],
    'sepia' || 'sand' || 'rose' => kMushafPalettes[2],
    'amoled' || 'slate' || 'charcoal' => kMushafPalettes[3],
    _ => kMushafPalettes.firstWhere(
        (p) => p.id == id,
        orElse: () => kMushafPalettes.first,
      ),
  };
}
