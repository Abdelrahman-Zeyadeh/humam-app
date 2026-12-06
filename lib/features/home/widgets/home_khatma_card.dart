import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/khatma_prefs.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../khatma/khatma_screen.dart';
import '../../mushaf/mushaf_screen.dart';

/// بطاقة «وِرد الختمة» بتصميم صحيفة اليوم v2
class HomeKhatmaCard extends ConsumerWidget {
  const HomeKhatmaCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(khatmaVersionProvider);
    final showCard = ref.watch(showHomeKhatmaCardProvider);
    if (!showCard) {
      return const SizedBox.shrink();
    }

    final khatmaPrefs = ref.watch(khatmaPrefsProvider);
    final plans = khatmaPrefs.activePlans;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (plans.isEmpty) {
      return const SizedBox.shrink();
    }

    final plan = plans.first;
    final percent = (plan.progress * 100).clamp(0, 100).toInt();
    final resumePage = plan.resumePage;
    final pagesRemaining = (plan.activePortionEndPage - resumePage + 1).clamp(0, 604);

    return AppCard(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // رأس البطاقة
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1B3830) : AppColors.tealSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.menu_book_rounded,
                      color: AppColors.green,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'وِرد الختمة',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'الخطة الحالية · ${toArabicDigits(plan.targetDays)} يومًا',
                        style: TextStyle(
                          fontSize: 10,
                          color: isDark ? AppColors.inkSoftOnDark : AppColors.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF2E2718) : AppColors.goldPale,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'خطة ${toArabicDigits(plan.targetDays)} يوم',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: AppColors.goldDeep,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () {
                      ref.read(showHomeKhatmaCardProvider.notifier).set(false);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم إخفاء بطاقة الختمة من الواجهة الرئيسية'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.visibility_off_outlined,
                        size: 16,
                        color: (isDark ? AppColors.inkSoftOnDark : AppColors.inkSoft).withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),

          // محتوى التقدم والصفحة
          Row(
            children: [
              // نسبة الإنجاز في حلقة دائرية
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 52,
                    height: 52,
                    child: CircularProgressIndicator(
                      value: plan.progress.clamp(0.0, 1.0),
                      strokeWidth: 5,
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFFE7DECB),
                      valueColor: const AlwaysStoppedAnimation<Color>(AppColors.green),
                    ),
                  ),
                  Text(
                    '${toArabicDigits(percent)}٪',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: AppColors.green,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RichText(
                      text: TextSpan(
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: isDark ? AppColors.inkOnDark : AppColors.ink,
                        ),
                        children: [
                          TextSpan(text: 'صفحة ${toArabicDigits(resumePage)} '),
                          TextSpan(
                            text: 'من ٦٠٤',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? AppColors.inkSoftOnDark : AppColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      pagesRemaining > 0
                          ? 'متبقّي ${toArabicDigits(pagesRemaining)} صفحات لورد اليوم'
                          : 'أكملت وردك اليوم، جزاك الله خيراً',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? AppColors.inkSoftOnDark : AppColors.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: plan.progress.clamp(0.0, 1.0),
                        minHeight: 5,
                        backgroundColor: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : const Color(0xFFE7DECB),
                        valueColor: const AlwaysStoppedAnimation<Color>(AppColors.green),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // أزرار الفعل المباشر
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => MushafScreen(
                        initialPage: resumePage,
                        khatmaPracticeMode: true,
                        khatmaPlanId: plan.id,
                        wirdTargetPage: plan.activePortionEndPage,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.menu_book_rounded, size: 16),
                  label: Text('تابع من صفحة ${toArabicDigits(resumePage)}'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const KhatmaScreen()),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.green,
                  side: BorderSide(
                    color: isDark ? AppColors.lineDark : AppColors.line,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('الخطة'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
