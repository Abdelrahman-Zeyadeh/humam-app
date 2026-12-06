import 'package:flutter/material.dart';

import 'app_colors.dart';

/// مكوّنات واجهة هادئة مشتركة بين شاشات "أدواتي/الدروس/الإذاعات" — وُحِّدت
/// هون بدل تكرار نفس الأشكال بكل شاشة بقيم متقاربة لكن مختلفة (كانت
/// الشاشات الثلاث خليطاً من حقول رمادية وشرائح ملوّنة وبطاقات محدَّبة).
/// الفكرة: سطح أبيض دافئ + حدّ شعري واحد + مساحة تنفّس أكبر، وأيقونة
/// التمييز الحالية للتطبيق (`themeAccent`) للإجراءات فقط — لا ألوان
/// تصنيفات صاخبة بكل صف.
abstract final class SoftUi {
  static Color surface(BuildContext context) =>
      Theme.of(context).cardTheme.color ??
      (Theme.of(context).brightness == Brightness.dark
          ? AppColors.surfaceDark
          : AppColors.paper);

  static Color hairline(BuildContext context) =>
      Theme.of(context).dividerTheme.color ??
      (Theme.of(context).brightness == Brightness.dark
          ? AppColors.lineDark
          : AppColors.line);

  static Color muted(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

  static const double radius = 18;
}

/// حقل بحث موحَّد — سطح أبيض بلا حدود ثقيلة، شفافية هادئة للنص الإرشادي.
/// يقرأ حالة [controller] ليعرض زر المسح تلقائياً بدل تكرار منطق
/// `setState` بعشر شاشات.
class SoftSearchField extends StatelessWidget {
  const SoftSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.onSubmitted,
    this.margin = const EdgeInsets.fromLTRB(16, 10, 16, 4),
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  /// يُستدعى عند ضغط «بحث» على لوحة المفاتيح — يستخدمه سجل البحث ليحفظ
  /// الاستعلام عند التنفيذ فقط، لا مع كل حرف يُكتب.
  final ValueChanged<String>? onSubmitted;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: margin,
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          return TextField(
            controller: controller,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                fontSize: 12.5,
                color: onSurface.withValues(alpha: 0.45),
              ),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 20,
                color: onSurface.withValues(alpha: 0.4),
              ),
              suffixIcon: value.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      tooltip: 'مسح البحث',
                      onPressed: () {
                        controller.clear();
                        onChanged('');
                      },
                    ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 11,
              ),
              filled: true,
              fillColor: SoftUi.surface(context),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: SoftUi.hairline(context)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: themeAccent(context).withValues(alpha: 0.55),
                  width: 1.2,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// شريحة تصفية واحدة الشكل (مختارة = لون التمييز، عادية = سطح + حدّ شعري).
/// استُبدل بها `ChoiceChip` الملوّن لكل فئة، فكانت الصفحة تشبه لوحة ألوان
/// مزدحمة قبل أي محتوى.
class SoftPill extends StatelessWidget {
  const SoftPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final fg = selected ? Colors.white : onSurface.withValues(alpha: 0.72);

    return Material(
      color: selected ? accent : SoftUi.surface(context),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? accent : SoftUi.hairline(context),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// عنوان قسم موحَّد: نص صغير ثقيل + عدّاد اختياري بلون التمييز.
class SoftSectionTitle extends StatelessWidget {
  const SoftSectionTitle({
    super.key,
    required this.title,
    this.count,
    this.icon,
    this.trailing,
    this.margin = const EdgeInsets.fromLTRB(16, 14, 16, 8),
  });

  final String title;
  final String? count;
  final IconData? icon;
  final Widget? trailing;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: margin,
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: onSurface.withValues(alpha: 0.55)),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: onSurface.withValues(alpha: 0.85),
              ),
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 6),
            Text(
              count!,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: themeAccent(context),
              ),
            ),
          ],
          if (trailing != null) ...[
            const SizedBox(width: 6),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// حاوية صفوف مجمَّعة بفواصل شعرية — تحدّ بصرياً واحد بدل حدّ حول كل صف.
class SoftGroup extends StatelessWidget {
  const SoftGroup({super.key, required this.children, this.margin});

  final List<Widget> children;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final visible = children.where((w) => w is! SizedBox).toList();
    if (visible.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: margin,
      child: Material(
        color: SoftUi.surface(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SoftUi.radius),
          side: BorderSide(color: SoftUi.hairline(context)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < visible.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 0.7,
                  thickness: 0.7,
                  indent: 14,
                  endIndent: 14,
                  color: SoftUi.hairline(context),
                ),
              visible[i],
            ],
          ],
        ),
      ),
    );
  }
}
