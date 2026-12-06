import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/data/user/user_prefs.dart';
import '../../../core/data/user/user_repository.dart'
    show UserCategories, UserRepository;
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../mushaf/mushaf_screen.dart';
import '../../mushaf/mushaf_settings.dart' show qiyamSessionProvider;
import '../../prayer/prayer_times_service.dart'
    show isWithinQiyamWindow, qiyamLogicalDay;

final _todayQiyamAyahCountProvider = FutureProvider<int>((ref) {
  ref.watch(categoryStreakVersionProvider);
  final loc = ref.watch(locationPrefsProvider);
  final dateKey = UserRepository.dateKeyFor(
    qiyamLogicalDay(
      lat: loc.lat,
      lon: loc.lon,
      methodKey: loc.calculationMethod,
    ),
  );
  return ref.watch(userPrefsProvider).qiyamAyahCountFor(dateKey);
});

/// بطاقة تفاعلية مخصصة لتحديد وتسجيل ركعات قيام الليل والوتر
/// تتيح للمستخدم تحديد عدد الركعات (٢، ٤، ٦، ٨، ١٠) + الشفع والوتر
/// وتسجيل القيام بسلاسة دون تكرار
class QiyamRakatTracker extends ConsumerStatefulWidget {
  const QiyamRakatTracker({super.key});

  @override
  ConsumerState<QiyamRakatTracker> createState() => _QiyamRakatTrackerState();
}

class _QiyamRakatTrackerState extends ConsumerState<QiyamRakatTracker> {
  int _rakatCount = 4;
  bool _includeWitr = true;

  @override
  Widget build(BuildContext context) {
    ref.watch(categoryStreakVersionProvider);
    final prefs = ref.watch(userPrefsProvider);
    final loc = ref.watch(locationPrefsProvider);

    final locked = !isWithinQiyamWindow(
      lat: loc.lat,
      lon: loc.lon,
      methodKey: loc.calculationMethod,
    );

    final qiyamDay = qiyamLogicalDay(
      lat: loc.lat,
      lon: loc.lon,
      methodKey: loc.calculationMethod,
    );
    final qiyamDayKey = UserRepository.dateKeyFor(qiyamDay);
    final loggedToday = prefs.completedOnFor(UserCategories.qiyam, qiyamDayKey);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    final totalRakat = _rakatCount + (_includeWitr ? 3 : 0);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131D28) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: isDark ? 0.25 : 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // العنوان الرئيسي
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.nights_stay_rounded,
                  color: AppColors.goldDeep,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ركعات قيام الليل والوتر',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: onSurface,
                      ),
                    ),
                    Text(
                      loggedToday
                          ? 'تم تسجيل قيام الليلة بفضل الله'
                          : 'حدّد عدد الركعات التي نويتها أو صليتها الليلة',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
              if (loggedToday)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E8B57).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFF2E8B57).withValues(alpha: 0.4),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_rounded, size: 14, color: Color(0xFF2E8B57)),
                      SizedBox(width: 4),
                      Text(
                        'تم التسجيل',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2E8B57),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),

          if (!loggedToday) ...[
            // أزرار اختيار ركعات القيام
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final count in [2, 4, 6, 8, 10])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _rakatCount = count);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _rakatCount == count
                                ? AppColors.tealDeep
                                : (isDark
                                    ? const Color(0xFF1B2836)
                                    : const Color(0xFFF5EFE6)),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _rakatCount == count
                                  ? AppColors.tealDeep
                                  : AppColors.gold.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Text(
                            '${toArabicDigits(count)} ركعات',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _rakatCount == count
                                  ? Colors.white
                                  : onSurface.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            // خيار الشفع والوتر
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _includeWitr = !_includeWitr);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: _includeWitr
                      ? AppColors.gold.withValues(alpha: 0.12)
                      : (isDark ? const Color(0xFF1B2836) : const Color(0xFFF7F5F0)),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _includeWitr
                        ? AppColors.goldDeep
                        : AppColors.line.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _includeWitr
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      color: _includeWitr ? AppColors.goldDeep : onSurface.withValues(alpha: 0.4),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'إضافة الشفع والوتر (٣ ركعات)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _includeWitr ? AppColors.goldDeep : onSurface.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
                    Text(
                      'المجموع: ${toArabicDigits(totalRakat)} ركعة',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: _includeWitr ? AppColors.goldDeep : onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // زر تسجيل القيام أو شارة الإتمام
          if (loggedToday)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF2E8B57).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF2E8B57).withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_rounded,
                    color: Color(0xFF2E8B57),
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '«اللَّهُمَّ تَقَبَّلْ قِيَامَكَ وَصَلَاتَكَ وَطَاعَتَكَ»\nتم تثبيت إنجاز الليلة في سلسلة استمرارك المباركة.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        fontWeight: FontWeight.w600,
                        color: onSurface.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            AppPrimaryButton(
              icon: locked ? Icons.lock_outline : Icons.check_circle_outline_rounded,
              label: locked
                  ? 'وقت القيام يبدأ بعد صلاة العشاء'
                  : 'سجّل صلاة الليلة (${toArabicDigits(totalRakat)} ركعة)',
              onPressed: locked
                  ? null
                  : () async {
                      HapticFeedback.mediumImpact();
                      await prefs.bumpCategoryStreakIfNewDay(
                        UserCategories.qiyam,
                        onDay: qiyamDay,
                      );
                      ref.read(categoryStreakVersionProvider.notifier).bump();
                    },
            ),

          const SizedBox(height: 10),

          Consumer(
            builder: (context, ref, _) {
              final countAsync = ref.watch(_todayQiyamAyahCountProvider);
              final count = countAsync.value ?? 0;
              if (count == 0) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'قرأت ${toArabicDigits(count)} آية بجلسات القيام الليلة المباركة ✨',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.tealDeep,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
            },
          ),

          // زر فتح المصحف بوضع تتبع قيام الليل
          OutlinedButton.icon(
            icon: const Icon(Icons.menu_book_outlined, size: 18),
            label: const Text('اقرأ من المصحف (تتبّع عدد الآيات)'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () {
              ref.read(qiyamSessionProvider.notifier).start();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const MushafScreen(qiyamSessionMode: true),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
