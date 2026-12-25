import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/user_prefs.dart';
import '../../core/theme/app_colors.dart';

/// صف حالة موحَّد لأي خانة عبادية مستقلة (أذكار الصباح/المساء/النوم،
/// قيام الليل): عدد أيام السلسلة المتتالية + هل اكتملت اليوم أم لا.
/// نفس الودجت حرفياً بكل الخانات ("زي الثانيات") بدل تصميم منفصل لكل واحدة.
///
/// [dateKey]: يوم منطقي مخصّص (`yyyy-M-d`) بدل اليوم التقويمي — شاشة قيام
/// الليل تمرّره (ليلة أمس المنطقية في ساعات ما بعد منتصف الليل) كي لا
/// يتناقض "تمّ اليوم/لم يُنجَز اليوم" مع زر التسجيل بنفس الشاشة (بند ٥-٤).
class StreakStatusRow extends ConsumerWidget {
  const StreakStatusRow({super.key, required this.category, this.dateKey});
  final String category;
  final String? dateKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(categoryStreakVersionProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final days = userPrefs.activeStreakDaysFor(category);
    final doneToday = dateKey == null
        ? userPrefs.completedTodayFor(category)
        : userPrefs.completedOnFor(category, dateKey!);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          Icon(
            Icons.local_fire_department_outlined,
            size: 16,
            color: themeAccent(context),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              days == 1
                  ? 'يوم واحد متتالٍ في هذا الورد'
                  : days == 2
                      ? 'يومان متتاليان في هذا الورد'
                      : (days >= 3 && days <= 10)
                          ? '$days أيام متتالية في هذا الورد'
                          : '$days يوماً متتالياً في هذا الورد',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: onSurface.withValues(alpha: 0.6),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: (doneToday ? AppColors.teal : onSurface).withValues(
                alpha: 0.12,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  doneToday ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 13,
                  color: doneToday
                      ? AppColors.tealDeep
                      : onSurface.withValues(alpha: 0.5),
                ),
                const SizedBox(width: 4),
                Text(
                  doneToday ? 'أُنجز اليوم' : 'لم يُنجَز اليوم',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: doneToday
                        ? AppColors.tealDeep
                        : onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
