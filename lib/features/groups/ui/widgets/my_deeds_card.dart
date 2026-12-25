import 'dart:io' show File;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/user/user_prefs.dart';
import '../../../../core/text/time_format.dart' show toArabicDigits;
import '../../../../core/theme/app_card.dart';
import '../../../../core/theme/app_colors.dart';
import '../../models/faith_group.dart';

/// بطاقة "إنجازك في أعمال اليوم والليلة" بأعلى مركز المجموعات — بتصميم عصري ملهم
/// وشريط تقدم دائري متوهج وشارات توضح إنجاز الفرائض والسنن والأذكار وورد القرآن.
class MyDeedsCard extends ConsumerWidget {
  const MyDeedsCard({super.key, required this.deeds, required this.isDark});

  final DailyDeedsProgress deeds;
  final bool isDark;

  void _showScoreBreakdown(BuildContext context, DailyDeedsProgress deeds) {
    final accent = themeAccent(context);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppCard.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'كيف تُحسب نسبة اليوم (من ١٠٠٪)؟',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                _ScoreLine('الصلوات (مسجد ٨ · جماعة ٧ · منفرد ٥ · قضاء ٢.٥)', deeds.prayerPoints, 40, accent),
                _ScoreLine('الأذكار (صباح ٨ · مساء ٨ · نوم ٤ — جزئي تلقائي)', deeds.azkarPoints, 20, accent),
                _ScoreLine('القرآن اليومي (١ لكل صفحة حتى ٢٠)', deeds.quranPoints, 20, accent),
                _ScoreLine('السنن والنوافل (٣ لكل سنة حتى ٥)', deeds.sunnahPoints, 15, accent),
                _ScoreLine('تسبيح اليوم فقط (١٠٠ تسبيحة = ٥)', deeds.tasbihPoints, 5, accent),
                const SizedBox(height: 10),
                Text(
                  'تُحدَّث نسبة الأذكار تلقائياً أثناء قراءتك، وتُظهر لوحة المجموعة النسبة وآخر وقت تحديث لكل عضو.',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: Theme.of(ctx)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.64),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final score = deeds.scorePercentage;
    final accent = themeAccent(context);
    final userPrefs = ref.watch(userPrefsProvider);
    final avatarPath = userPrefs.userAvatar;
    final hasAvatar = avatarPath.isNotEmpty && File(avatarPath).existsSync();
    // ``trim`` قبل أخذ أول حرف: اسم من مسافات فقط كان يرمي RangeError عند
    // ``userName[0]`` (المصدر الوحيد للاسم هنا).
    final trimmedName = userPrefs.userName.trim();
    final userName = trimmedName.isNotEmpty ? trimmedName : 'م';

    final String statusText = score >= 80
        ? 'ما شاء الله، همة إيمانية عالية'
        : score >= 40
            ? 'خطوة مباركة، واصل إتمام طاعاتك'
            : 'سارع في الخيرات وابدأ أوراد يومك';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: score >= 80
              ? const Color(0xFF2E7D32).withValues(alpha: 0.35)
              : (isDark ? AppColors.lineDark : AppColors.line),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: accent.withValues(alpha: 0.16),
                backgroundImage: hasAvatar ? FileImage(File(avatarPath)) : null,
                child: !hasAvatar
                    ? Text(
                        userName[0],
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: accent,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'إنجازك اليومي',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : AppColors.ink,
                            ),
                          ),
                        ),
                        InkWell(
                          borderRadius: BorderRadius.circular(99),
                          onTap: () => _showScoreBreakdown(context, deeds),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  size: 13.5,
                                  color: accent,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  'كيف تُحسب؟',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: score >= 80
                            ? const Color(0xFF2E7D32)
                            : (isDark ? Colors.white70 : Colors.black54),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // عداد الإنجاز الدائري المتوهج
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 56,
                    height: 56,
                    child: CircularProgressIndicator(
                      value: score / 100.0,
                      strokeWidth: 5.5,
                      backgroundColor: isDark
                          ? Colors.white12
                          : Colors.black.withValues(alpha: 0.06),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        score >= 80 ? const Color(0xFF2E7D32) : accent,
                      ),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$score%',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: isDark ? Colors.white10 : Colors.black12),
          const SizedBox(height: 14),

          // شارات تفصيل أعمال اليوم
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _DeedStatus(
                icon: Icons.mosque_outlined,
                label: '${deeds.prayersCompleted}/5 فرائض',
                done: deeds.prayersCompleted == 5,
              ),
              _DeedStatus(
                icon: Icons.wb_sunny_outlined,
                label: '${deeds.sunnahCount} سنن',
                done: deeds.sunnahCount > 0,
              ),
              _DeedStatus(
                icon: Icons.touch_app_outlined,
                label: 'الأذكار ${deeds.azkarPoints.round()}/20',
                done: deeds.morningAzkar && deeds.eveningAzkar,
              ),
              _DeedStatus(
                icon: Icons.menu_book_outlined,
                label: '${deeds.quranPages} صفحات',
                done: deeds.quranPages > 0,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScoreLine extends StatelessWidget {
  const _ScoreLine(this.label, this.earned, this.max, this.accent);

  final String label;
  final double earned;
  final int max;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final earnedStr = earned == earned.roundToDouble()
        ? toArabicDigits(earned.round())
        : earned.toStringAsFixed(1);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            '$earnedStr / ${toArabicDigits(max)}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: earned > 0 ? accent : Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeedStatus extends StatelessWidget {
  const _DeedStatus({
    required this.icon,
    required this.label,
    required this.done,
  });

  final IconData icon;
  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: done
                    ? const Color(0xFF2E7D32).withValues(alpha: 0.12)
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : Colors.black.withValues(alpha: 0.04)),
                shape: BoxShape.circle,
                border: Border.all(
                  color: done
                      ? const Color(0xFF2E7D32).withValues(alpha: 0.45)
                      : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: Icon(
                icon,
                size: 20,
                color: done
                    ? const Color(0xFF2E7D32)
                    : (isDark ? Colors.white38 : Colors.black38),
              ),
            ),
            if (done)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: const BoxDecoration(
                    color: Color(0xFF2E7D32),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check, size: 10, color: Colors.white),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: done ? FontWeight.bold : FontWeight.w500,
            color: done
                ? (isDark ? Colors.white : AppColors.ink)
                : (isDark ? Colors.white38 : Colors.black38),
          ),
        ),
      ],
    );
  }
}
