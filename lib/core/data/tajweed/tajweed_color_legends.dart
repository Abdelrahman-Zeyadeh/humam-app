import 'package:flutter/material.dart';

/// عنصر واحد من دليل ألوان التجويد — اللون نفسه + اسم الحكم + شرحه + مثال.
class TajweedColorLegend {
  const TajweedColorLegend({
    required this.color,
    required this.title,
    required this.shortLabel,
    required this.description,
    required this.example,
  });

  final Color color;
  final String title;

  /// اسم مختصر يظهر في شريط الألوان أسفل صفحة المعاينة.
  final String shortLabel;
  final String description;
  final String example;
}

/// **قيم مستخرَجة فعلياً من جدول ألوان (CPAL) خط QCF V4 Tajweed نفسه**
/// (فحص مباشر لملفات V4، لا تخمين) — نفس القيم المستخدمة بخط المصحف
/// الملوّن، فلا يختلف الدليل عن ما يراه المستخدم على الصفحة.
const List<TajweedColorLegend> kTajweedColorLegends = [
  TajweedColorLegend(
    color: Color(0xFFB50000),
    title: 'المد اللازم (٦ حركات)',
    shortLabel: 'لازم',
    description:
        'أحمر غامق — مد لازم كلمي أو حرفي مشبع ٦ حركات، مثل: الضَّالِّينَ، الحَاقَّةُ.',
    example: 'الضَّالِّينَ',
  ),
  TajweedColorLegend(
    color: Color(0xFFF40000),
    title: 'المد المتصل والمنفصل (٤-٥ حركات)',
    shortLabel: 'متصل',
    description:
        'أحمر — مد متصل واجب أو منفصل جائز ٤ إلى ٥ حركات، مثل: جَاءَ، السَّمَاءِ، إِنَّا أَعْطَيْنَاكَ.',
    example: 'جَاءَ',
  ),
  TajweedColorLegend(
    color: Color(0xFFFF7B00),
    title: 'المد الطبيعي والعارض (٢-٤-٦ حركات)',
    shortLabel: 'طبيعي',
    description:
        'برتقالي — مد طبيعي حركتان أو عارض للسكون، مثل: قَالُوا، كِتَابٌ، نَسْتَعِينُ.',
    example: 'قَالُوا',
  ),
  TajweedColorLegend(
    color: Color(0xFF09B000),
    title: 'الغنة والإخفاء والإدغام بغنة (حركتان)',
    shortLabel: 'غنة',
    description:
        'أخضر — إخفاء حقيقي، غنة النون والميم المشددتين، والإدغام بغنة، مثل: مِن شَرِّ، إِنَّ، مَن يَعْمَلْ.',
    example: 'مِن شَرِّ',
  ),
  TajweedColorLegend(
    color: Color(0xFF3F48E6),
    title: 'الإقلاب (قلب النون ميماً)',
    shortLabel: 'إقلاب',
    description:
        'أزرق — قلب النون الساكنة أو التنوين ميماً مخفاة عند حرف الباء، مثل: أَنبِئْهُم، مِن بَعْدِ.',
    example: 'أَنبِئْهُم',
  ),
  TajweedColorLegend(
    color: Color(0xFF2CA4AB),
    title: 'القلقلة (قطب جد)',
    shortLabel: 'قلقلة',
    description:
        'تركواز — اضطراب الحرف الساكن من حروف قطب جد، مثل: الفَلَقْ، أَحَدٌ، يَطْمَعُ.',
    example: 'الفَلَقْ',
  ),
  TajweedColorLegend(
    color: Color(0xFFA5A5A5),
    title: 'الحروف التي لا تُنطق (الساقطة وصلاً)',
    shortLabel: 'ساقط',
    description:
        'رمادي — الحروف المكتوبة التي لا تلفظ عند الوصل كألف الوصل واللام الشمسية، مثل: وَالشَّمْسِ، ادْعُ.',
    example: 'وَالشَّمْسِ',
  ),
];
