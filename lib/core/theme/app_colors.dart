import 'package:flutter/material.dart';

/// هوية هُمَام البصرية المعتمدة. لا تُغيَّر هذه القيم بلا قرار واعٍ —
/// راجع "تصميم-النظام.md" و"تصميم هُمَام الأولي" (الكانفاس المعتمد) قبل أي تعديل.
abstract final class AppColors {
  // الألوان الأساسية — هوية زمردية متوازنة بطابع أندلسي هادئ
  static const cream = Color(0xFFF3F7F4); // خلفية شاشات التطبيق العامة (عاجي مائل للخضرة الهادئة)
  static const paper = Color(0xFFFFFFFF); // خلفية البطاقات النقية الفاتحة
  static const paper2 = Color(0xFFEDF5F0); // تدرّج ثانوي أخضر ناعم للبطاقات
  static const green = Color(0xFF135B4C); // الأخضر الأساسي للعبادة والقراءة
  static const greenDeep = Color(0xFF0B3D32); // ظل المِحراب وحالات الضغط
  static const greenMid = Color(0xFF1B6B58); // التدرج المتوسط للأخضر
  static const tealSoft = Color(0xFFDDF0E8); // خلفيات الأيقونات الخضراء الفاتحة

  static const gold = Color(0xFFC9A24B); // ذهبي اللمسات والزخارف الهادئة
  static const goldSoft = Color(0xFFE7D2A0);
  static const goldDeep = Color(0xFFA9822F); // نص أو أيقونة ذهبية على فاتح (تباين ≥ ٤٫٥)
  static const goldPale = Color(0xFFE6F0EB); // خلفية الشرائح والشارات الخضراء الفاتحة

  static const navy = Color(0xFF0B2545); // شريط التطبيق في شاشات الأدوات والكتب
  static const navyDeep = Color(0xFF071A33);
  static const blue = Color(0xFF164B7A);

  // النصوص — نهاري
  static const ink = Color(0xFF162823); // النص الأساسي الدافئ
  static const inkSoft = Color(0xFF4B615A); // النص الثانوي الأخضر الهادئ
  static const inkFaint = Color(0xFF748880); // التسميات الصغيرة

  // لمسات محدودة وتوافقية
  static const teal = Color(0xFF2F8F82);
  static const emeraldPrimary = Color(0xFF135B4C);
  static const purple = Color(0xFF6E5B95);
  static const tealDeep = Color(0xFF005B52);
  static const infoBlue = Color(0xFF386892);
  static const line = Color(0xFFC5DDD1); // حدود ١px زمردية ناعمة

  // الوضع الليلي — رمادي فحمي هادئ بمسحة زمردية خفيفة ومريحة للعين
  static const bgDark = Color(0xFF0E1312); // خلفية الشاشة الليلية الهادئة
  static const paperDark = Color(0xFF0E1312); // للتوافقية مع استخدامات المصحف
  static const surfaceDark = Color(0xFF161D1B); // بطاقات وأسطح الوضع الليلي
  static const surface2Dark = Color(0xFF1E2724); // أسطح ثانوية بالوضع الليلي
  static const inkOnDark = Color(0xFFE7ECEA); // نص أساسي ليلي عاجي مريح بلا وهج
  static const inkSoftOnDark = Color(0xFF9BA9A4); // نص ثانوي ليلي هادئ
  static const goldOnDark = Color(0xFFCBB173); // ذهبي مطفأ دافئ
  static const greenOnDark = Color(0xFF4CA88B); // زمردي هادئ مريح للعين
  static const lineDark = Color(0xFF283330); // حدود ١px هادئة للوضع الليلي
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
