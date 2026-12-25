import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/data/user/khatma_prefs.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../khatma/khatma_screen.dart';
import '../../mushaf/mushaf_screen.dart';

/// بطاقة «وِرد الختمة» المنسدلة (قابلة للفتح والإغلاق بسلاسة) بتصميم أندلسي ذهبي
class HomeKhatmaCard extends ConsumerStatefulWidget {
  const HomeKhatmaCard({super.key});

  @override
  ConsumerState<HomeKhatmaCard> createState() => _HomeKhatmaCardState();
}

class _HomeKhatmaCardState extends ConsumerState<HomeKhatmaCard> {
  static const String _kExpandedPrefKey = 'home_khatma_card_expanded';
  bool _expanded = true;

  @override
  void initState() {
    super.initState();
    _loadExpandedState();
  }

  Future<void> _loadExpandedState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(_kExpandedPrefKey);
      if (saved != null && mounted && saved != _expanded) {
        setState(() => _expanded = saved);
      }
    } catch (_) {}
  }

  Future<void> _toggleExpanded() async {
    final next = !_expanded;
    setState(() => _expanded = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kExpandedPrefKey, next);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(khatmaVersionProvider);
    final showCard = ref.watch(showHomeKhatmaCardProvider);
    if (!showCard) {
      return const SizedBox.shrink();
    }

    final khatmaPrefs = ref.watch(khatmaPrefsProvider);
    final plans = khatmaPrefs.activePlans;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    if (plans.isEmpty) {
      return const SizedBox.shrink();
    }

    final plan = plans.first;
    final percent = (plan.progress * 100).clamp(0, 100).toInt();
    final resumePage = plan.resumePage;
    final pagesRemaining = (plan.activePortionEndPage - resumePage + 1).clamp(
      0,
      604,
    );

    void openReading() {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => MushafScreen(
            initialPage: resumePage,
            khatmaPracticeMode: true,
            khatmaPlanId: plan.id,
            wirdTargetPage: plan.activePortionEndPage,
          ),
        ),
      );
    }

    return AppCard(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. الرأس المنسدل القابل للنقر للفتح والطي
          InkWell(
            onTap: _toggleExpanded,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1B3830)
                          : AppColors.tealSoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: goldColor.withValues(alpha: 0.35),
                        width: 0.8,
                      ),
                    ),
                    child: Icon(
                      Icons.menu_book_rounded,
                      color: isDark ? AppColors.greenOnDark : AppColors.green,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'وِرد الختمة',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF2E2718)
                                    : AppColors.goldPale,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _expanded
                                    ? 'خطة ${toArabicDigits(plan.targetDays)} يوم'
                                    : '${toArabicDigits(percent)}٪',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: goldColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          _expanded
                              ? 'الخطة الحالية · ${toArabicDigits(plan.targetDays)} يومًا'
                              : 'صفحة ${toArabicDigits(resumePage)} من ٦٠٤ · متبقي ${toArabicDigits(pagesRemaining)} ص',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: isDark
                                ? AppColors.inkSoftOnDark
                                : AppColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!_expanded) ...[
                    FilledButton(
                      onPressed: openReading,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 30),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        textStyle: const TextStyle(
                          fontFamily: 'IBMPlexSansArabic',
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      child: const Text('تابع'),
                    ),
                    const SizedBox(width: 4),
                  ] else ...[
                    InkWell(
                      onTap: () {
                        ref.read(showHomeKhatmaCardProvider.notifier).set(false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'تم إخفاء بطاقة الختمة من الواجهة الرئيسية',
                            ),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Icon(
                          Icons.visibility_off_outlined,
                          size: 16,
                          color: (isDark
                                  ? AppColors.inkSoftOnDark
                                  : AppColors.inkSoft)
                              .withValues(alpha: 0.65),
                        ),
                      ),
                    ),
                  ],
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: goldColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: goldColor,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 2. المحتوى المنسدل (التفاصيل + الأزرار)
          AnimatedCrossFade(
            firstChild: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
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
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                AppColors.green,
                              ),
                            ),
                          ),
                          Text(
                            '${toArabicDigits(percent)}٪',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: isDark
                                  ? AppColors.greenOnDark
                                  : AppColors.green,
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
                                  fontFamily: 'IBMPlexSansArabic',
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: isDark
                                      ? AppColors.inkOnDark
                                      : AppColors.ink,
                                ),
                                children: [
                                  TextSpan(
                                    text: 'صفحة ${toArabicDigits(resumePage)} ',
                                  ),
                                  TextSpan(
                                    text: 'من ٦٠٤',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? AppColors.inkSoftOnDark
                                          : AppColors.inkSoft,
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
                                color: isDark
                                    ? AppColors.inkSoftOnDark
                                    : AppColors.inkSoft,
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
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  AppColors.green,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: openReading,
                          icon: const Icon(Icons.menu_book_rounded, size: 16),
                          label: Text(
                            'تابع من صفحة ${toArabicDigits(resumePage)}',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.green,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            textStyle: const TextStyle(
                              fontFamily: 'IBMPlexSansArabic',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const KhatmaScreen(),
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: isDark
                              ? AppColors.goldOnDark
                              : AppColors.green,
                          side: BorderSide(
                            color: goldColor.withValues(alpha: 0.45),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          textStyle: const TextStyle(
                            fontFamily: 'IBMPlexSansArabic',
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
            ),
            secondChild: const SizedBox.shrink(),
            crossFadeState: _expanded
                ? CrossFadeState.showFirst
                : CrossFadeState.showSecond,
            duration: const Duration(milliseconds: 240),
          ),
        ],
      ),
    );
  }
}
