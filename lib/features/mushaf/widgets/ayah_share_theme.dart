import 'package:flutter/material.dart';

/// ألوان مشتركة بين مكوّنات نافذة "مشاركة الآية" بنمط الأندلسي الهادئ المتناسق.
class AyahShareColors {
  AyahShareColors._();

  static const primaryGreen = Color(0xFF135B4C);
  static const parchmentBg = Color(0xFFF7F3E8);
  static const parchmentCard = Color(0xFFFFFCF4);
  static const borderTan = Color(0xFFE7DECB);
  static const goldMushaf = Color(0xFFC9A24B);
}

/// قوالب الخلفيات المتوازنة لبطاقة المصحف الشريف عند المشاركة.
enum MushafShareBgTheme {
  parchment(
    label: 'مصحف أصيل',
    iconColor: Color(0xFFFFFBF2),
  ),
  whiteMarble(
    label: 'ورق ناصع',
    iconColor: Color(0xFFFCFCFA),
  ),
  emerald(
    label: 'زمرد هادئ',
    iconColor: Color(0xFF0E3328),
  ),
  amber(
    label: 'عنبر دافئ',
    iconColor: Color(0xFF2B1A0E),
  ),
  royalNight(
    label: 'ليل مذهب',
    iconColor: Color(0xFF14181F),
  );

  const MushafShareBgTheme({required this.label, required this.iconColor});
  final String label;
  final Color iconColor;

  bool get isDark => this != parchment && this != whiteMarble;

  Color get textColor =>
      isDark ? const Color(0xFFF4EFE4) : const Color(0xFF1E1912);

  Color get frameBorderColor {
    switch (this) {
      case parchment:
        return const Color(0xFFC9A24B);
      case whiteMarble:
        return const Color(0xFFB59656);
      case emerald:
        return const Color(0xFFD8B96A);
      case amber:
        return const Color(0xFFE0C070);
      case royalNight:
        return const Color(0xFFD4AF57);
    }
  }

  Color get bannerBgColor {
    switch (this) {
      case parchment:
        return const Color(0xFFF1E8D6);
      case whiteMarble:
        return const Color(0xFFF3EFE7);
      case emerald:
        return const Color(0x22D8B96A);
      case amber:
        return const Color(0x28E0C070);
      case royalNight:
        return const Color(0x22D4AF57);
    }
  }

  Color get bannerBorderColor {
    switch (this) {
      case parchment:
        return const Color(0xFFB59452);
      case whiteMarble:
        return const Color(0xFFC5AC79);
      case emerald:
      case amber:
      case royalNight:
        return frameBorderColor.withValues(alpha: 0.6);
    }
  }

  Color get bannerTextColor {
    return isDark ? const Color(0xFFF5DF9E) : const Color(0xFF5D4312);
  }

  Color get endCircleColor {
    return isDark ? frameBorderColor : const Color(0xFF8D703A);
  }

  Decoration get backgroundDecoration {
    switch (this) {
      case parchment:
        return const BoxDecoration(color: Color(0xFFFFFBF2));
      case whiteMarble:
        return const BoxDecoration(color: Color(0xFFFCFCFA));
      case emerald:
        return const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0A241D), Color(0xFF0F352B), Color(0xFF081D17)],
          ),
        );
      case amber:
        return const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1F1209), Color(0xFF2E1B0E), Color(0xFF170D06)],
          ),
        );
      case royalNight:
        return const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF10141A), Color(0xFF171D26), Color(0xFF0D1015)],
          ),
        );
    }
  }
}
