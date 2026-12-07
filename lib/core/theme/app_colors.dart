import 'package:flutter/material.dart';

/// هوية هُمَام البصرية المعتمدة. لا تُغيَّر هذه القيم بلا قرار واعٍ —
/// راجع "تصميم-النظام.md" و"تصميم هُمَام الأولي" (الكانفاس المعتمد) قبل أي تعديل.
abstract final class AppColors {
  // الألوان الأساسية — نظام v2 (صحيفة اليوم)
  static const cream = Color(0xFFF7F3E8); // خلفية شاشات التطبيق العامة
  static const paper = Color(0xFFFFFCF4); // خلفية البطاقات والأوراق الفاتحة
  static const paper2 = Color(0xFFFBF6EA); // تدرّج ثانوي للبطاقات
  static const green = Color(0xFF135B4C); // الأخضر الأساسي للعبادة والقراءة
  static const greenDeep = Color(0xFF0B3D32); // ظل المِحراب وحالات الضغط
  static const greenMid = Color(0xFF1B6B58); // التدرج المتوسط للأخضر
  static const tealSoft = Color(0xFFE3EFE9); // خلفيات الأيقونات الخضراء الفاتحة

  static const gold = Color(0xFFC9A24B); // ذهبي الحدود والزخارف
  static const goldSoft = Color(0xFFE7D2A0);
  static const goldDeep = Color(0xFFA9822F); // نص أو أيقونة ذهبية على فاتح (تباين ≥ ٤٫٥)
  static const goldPale = Color(0xFFF6ECD8); // خلفية الشرائح والشارات الصغيرة

  static const navy = Color(0xFF0B2545); // شريط التطبيق في شاشات الأدوات والكتب
  static const navyDeep = Color(0xFF071A33);
  static const blue = Color(0xFF164B7A);

  // النصوص — نهاري
  static const ink = Color(0xFF1C2B3A); // النص الأساسي
  static const inkSoft = Color(0xFF5D5342); // النص الثانوي الدافئ
  static const inkFaint = Color(0xFF8C7E65); // التسميات الصغيرة الدافئة

  // لمسات محدودة وتوافقية
  static const teal = Color(0xFF2F8F82);
  static const emeraldPrimary = Color(0xFF135B4C);
  static const purple = Color(0xFF6E5B95);
  static const tealDeep = Color(0xFF005B52);
  static const infoBlue = Color(0xFF386892);
  static const line = Color(0xFFDEC99B); // حدود ١px ذهبية دافئة

  // الوضع الليلي — v2 الأسود الزمردي الداكن الدافئ
  static const bgDark = Color(0xFF0B1B18); // خلفية الشاشة الليلية
  static const paperDark = Color(0xFF0B1B18); // للتوافقية مع استخدامات المصحف
  static const surfaceDark = Color(0xFF12251F); // بطاقات وأسطح الوضع الليلي
  static const surface2Dark = Color(0xFF16302A); // أسطح ثانوية بالوضع الليلي
  static const inkOnDark = Color(0xFFF2EDE0); // نص أساسي ليلي عاجي دافئ
  static const inkSoftOnDark = Color(0xFFC4B99E); // نص ثانوي ليلي دافئ
  static const goldOnDark = Color(0xFFD8B96A); // ذهبي ليلي
  static const greenOnDark = Color(0xFF5CC0A4); // أخضر ليلي مريح
  static const lineDark = Color(0xFF2D3E32); // حدود الوضع الليلي الدافئة
}

/// لون تمييز التطبيق **الحالي** — بديل `AppColors.gold` المباشر بكل
/// الودجتات القابلة للتخصيص (أيقونات/شارات/حدود ملوَّنة)، بطلب صاحب
/// المشروع "لون التطبيق لا كامل مش بس الايقونات" (كانت الجولة الأولى مقصورة
/// على `ThemeData.colorScheme.secondary` القياسي — أزرار/مفاتيح/تبويب سفلي
/// فقط، لا هذه الاستخدامات المباشرة الـ٩٠+ بـ٣٠ ملفاً). يقرأ نفس
/// `colorScheme.secondary` المربوط أصلاً بـ`AppTheme.light/dark` حسب اللون
/// المختار بالإعدادات (`app_accent_colors.dart`) — أي `Theme.of(context)`
/// هون يعيد بناء أي ودجت يستخدمه تلقائياً عند تغيّر الثيم (خلافاً لقراءة
/// `AppColors.gold` الثابتة القديمة).
Color themeAccent(BuildContext context) => Theme.of(context).colorScheme.secondary;
