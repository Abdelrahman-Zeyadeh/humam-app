import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';


import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../azkar/azkar_screen.dart';
import '../../azkar/azkar_repository.dart' show AzkarPeriod;
import '../../azkar/tasbih_screen.dart';

import '../../shell/root_shell.dart';
import '../../learning/learning_tracks_screen.dart';
import '../home_style_helpers.dart';
import 'home_contextual_dhikr.dart' show slotForDayTimes, DaySlot;
import '../../prayer/prayer_times_service.dart' show PrayerMomentTime;

const String _kQuickPlanCompletedDateKey = 'quick_plan_completed_date_v1';
const String _kQuickPlanDurationPrefKey = 'quick_plan_duration_pref_v1';

/// بطاقة «خطتك اليومية الآن» — تطبق مبدأ الخطة الواحدة المحددة بالزمن
/// (1 دقيقة / 5 دقائق / 15 دقيقة) بدل قائمة المهام المشتتة.
class HomeQuickPlanCard extends ConsumerStatefulWidget {
  const HomeQuickPlanCard({
    super.key,
    this.dayTimes,
    required this.now,
  });

  final List<PrayerMomentTime>? dayTimes;
  final DateTime now;

  @override
  ConsumerState<HomeQuickPlanCard> createState() => _HomeQuickPlanCardState();
}

class _HomeQuickPlanCardState extends ConsumerState<HomeQuickPlanCard> {
  // 1 = 1 دقيقة، 5 = 5 دقائق، 15 = 15 دقيقة
  int _selectedMinutes = 5;
  bool _isCompletedToday = false;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final savedDuration = prefs.getInt(_kQuickPlanDurationPrefKey) ?? 5;
    final lastCompleted = prefs.getString(_kQuickPlanCompletedDateKey);
    final todayStr = '${widget.now.year}-${widget.now.month}-${widget.now.day}';

    if (mounted) {
      setState(() {
        _selectedMinutes = savedDuration;
        _isCompletedToday = lastCompleted == todayStr;
      });
    }
  }

  Future<void> _selectDuration(int minutes) async {
    HapticFeedback.selectionClick();
    setState(() => _selectedMinutes = minutes);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kQuickPlanDurationPrefKey, minutes);
  }

  Future<void> _toggleCompletion() async {
    HapticFeedback.mediumImpact();
    final next = !_isCompletedToday;
    setState(() => _isCompletedToday = next);

    final prefs = await SharedPreferences.getInstance();
    final todayStr = '${widget.now.year}-${widget.now.month}-${widget.now.day}';
    if (next) {
      await prefs.setString(_kQuickPlanCompletedDateKey, todayStr);
    } else {
      await prefs.remove(_kQuickPlanCompletedDateKey);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final slot = slotForDayTimes(widget.dayTimes, widget.now);

    final plan = _getPlanForSlotAndDuration(slot, _selectedMinutes);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SectionLabel(
                icon: Icons.timer_outlined,
                label: 'خطتك اليومية الآن',
              ),
              const Spacer(),
              // محدد وقت الخطة السريع
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceDark : const Color(0xFFF0EAE1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark
                        ? Colors.white10
                        : Colors.black.withValues(alpha: 0.05),
                  ),
                ),
                child: Row(
                  children: [1, 5, 15].map((mins) {
                    final isSelected = mins == _selectedMinutes;
                    return GestureDetector(
                      onTap: () => _selectDuration(mins),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? themeAccent(context)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          '$mins د',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isSelected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: isSelected
                                ? Colors.white
                                : homeTextSoft(context),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: _isCompletedToday
                            ? themeAccent(context).withValues(alpha: 0.15)
                            : plan.accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        _isCompletedToday
                            ? Icons.check_circle_rounded
                            : plan.icon,
                        color: _isCompletedToday
                            ? themeAccent(context)
                            : plan.accentColor,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  plan.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: homeTextStrong(context),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: plan.accentColor
                                      .withValues(alpha: isDark ? 0.2 : 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  plan.badge,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: plan.accentColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            plan.description,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: homeTextSoft(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // أزرار العمل: الانتقال للعبادة + زر الإنجاز
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: plan.accentColor.withValues(
                              alpha: isDark ? 0.18 : 0.1),
                          foregroundColor: plan.accentColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => _executeAction(context, plan.action),
                        icon: Icon(plan.actionIcon, size: 16),
                        label: Text(
                          plan.actionLabel,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      tooltip: _isCompletedToday
                          ? 'أنجزت خطتك اليوم (انقر للإلغاء)'
                          : 'تحديد كمنجز اليوم',
                      style: IconButton.styleFrom(
                        backgroundColor: _isCompletedToday
                            ? themeAccent(context)
                            : (isDark
                                ? Colors.white10
                                : Colors.black.withValues(alpha: 0.05)),
                        foregroundColor: _isCompletedToday
                            ? Colors.white
                            : homeTextSoft(context),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _toggleCompletion,
                      icon: Icon(
                        _isCompletedToday
                            ? Icons.check_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _executeAction(BuildContext context, _PlanAction action) {
    HapticFeedback.lightImpact();
    switch (action) {
      case _PlanAction.openTasbih:
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const TasbihScreen()),
        );
        break;
      case _PlanAction.openMorningAzkar:
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const AzkarScreen(period: AzkarPeriod.morning),
          ),
        );
        break;
      case _PlanAction.openEveningAzkar:
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const AzkarScreen(period: AzkarPeriod.evening),
          ),
        );
        break;
      case _PlanAction.openMushaf:
        ref.read(rootTabIndexProvider.notifier).select(1);
        break;
      case _PlanAction.openLearningTrack:
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const LearningTracksScreen()),
        );
        break;
    }
  }

  _PlanInfo _getPlanForSlotAndDuration(DaySlot slot, int minutes) {
    if (minutes == 1) {
      switch (slot) {
        case DaySlot.beforeFajr:
          return const _PlanInfo(
            title: 'استغفار السحر',
            badge: '١ دقيقة',
            description: '«أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ وَأَتُوبُ إِلَيْهِ» ٣٣ مرة',
            icon: Icons.nightlight_round,
            accentColor: Color(0xFF6C63FF),
            action: _PlanAction.openTasbih,
            actionLabel: 'سبّح الآن',
            actionIcon: Icons.fingerprint,
          );
        case DaySlot.morning:
          return const _PlanInfo(
            title: 'سيد الاستغفار',
            badge: '١ دقيقة',
            description: '«اللَّهُمَّ أَنْتَ رَبِّي لا إِلَهَ إِلا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ...»',
            icon: Icons.wb_sunny_rounded,
            accentColor: AppColors.emeraldPrimary,
            action: _PlanAction.openMorningAzkar,
            actionLabel: 'اقرأ الذكر',
            actionIcon: Icons.menu_book_rounded,
          );
        case DaySlot.duha:
        case DaySlot.midday:
          return const _PlanInfo(
            title: 'تسبيح وتحميد',
            badge: '١ دقيقة',
            description: '«سُبْحَانَ اللَّهِ وَبِحَمْدِهِ» ١٠٠ مرة — حُطت خطاياه وإن كانت مثل زبد البحر',
            icon: Icons.light_mode_rounded,
            accentColor: Color(0xFFC5A059),
            action: _PlanAction.openTasbih,
            actionLabel: 'مسبحة سريعة',
            actionIcon: Icons.fingerprint,
          );
        case DaySlot.evening:
          return const _PlanInfo(
            title: 'تحصين المساء',
            badge: '١ دقيقة',
            description: '«أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ شَرِّ مَا خَلَقَ» ٣ مرات',
            icon: Icons.wb_twilight_rounded,
            accentColor: AppColors.emeraldPrimary,
            action: _PlanAction.openEveningAzkar,
            actionLabel: 'أذكار المساء',
            actionIcon: Icons.menu_book_rounded,
          );
        case DaySlot.night:
        case DaySlot.unknown:
          return const _PlanInfo(
            title: 'آية الكرسي والوتر',
            badge: '١ دقيقة',
            description: 'قراءة آية الكرسي قبل النوم لن يزال عليك من الله حافظ',
            icon: Icons.bedtime_rounded,
            accentColor: AppColors.emeraldPrimary,
            action: _PlanAction.openMushaf,
            actionLabel: 'افتح المصحف',
            actionIcon: Icons.menu_book_rounded,
          );
      }
    } else if (minutes == 5) {
      switch (slot) {
        case DaySlot.beforeFajr:
          return const _PlanInfo(
            title: 'ركعتا قيام الليل',
            badge: '٥ دقائق',
            description: 'صلّ ركعتين خفيفتين بسكينة وتدبر في جوف الليل وسل الله ما تشاء',
            icon: Icons.nightlight_round,
            accentColor: Color(0xFF6C63FF),
            action: _PlanAction.openMushaf,
            actionLabel: 'اقرأ بالمصحف',
            actionIcon: Icons.menu_book_rounded,
          );
        case DaySlot.morning:
          return const _PlanInfo(
            title: 'صفحة من كتاب الله',
            badge: '٥ دقائق',
            description: 'اقرأ صفحة من وردك اليومي مع التفسير الميسر لتنوير يومك',
            icon: Icons.menu_book_rounded,
            accentColor: AppColors.emeraldPrimary,
            action: _PlanAction.openMushaf,
            actionLabel: 'متابعة الورد',
            actionIcon: Icons.menu_book_rounded,
          );
        case DaySlot.duha:
          return const _PlanInfo(
            title: 'صلاة الضحى (ركعتان)',
            badge: '٥ دقائق',
            description: 'صلاة الأوابين تجزئ عن ٣٦٠ صدقة عن كل مفصل في جسدك',
            icon: Icons.wb_sunny_outlined,
            accentColor: Color(0xFFC5A059),
            action: _PlanAction.openTasbih,
            actionLabel: 'تسبيح الضحى',
            actionIcon: Icons.fingerprint,
          );
        case DaySlot.midday:
          return const _PlanInfo(
            title: 'مسار تعلم اليوم (٣-٥ دقائق)',
            badge: '٥ دقائق',
            description: 'درس يومي ميسر في السيرة النبوية أو أسماء الله الحسنى أو الأربعين النووية',
            icon: Icons.school_outlined,
            accentColor: Color(0xFF1E88E5),
            action: _PlanAction.openLearningTrack,
            actionLabel: 'ابدأ درس اليوم',
            actionIcon: Icons.auto_stories_rounded,
          );
        case DaySlot.evening:
          return const _PlanInfo(
            title: 'أذكار المساء وتدبر آية',
            badge: '٥ دقائق',
            description: 'أتمم أذكار المساء واقرأ آية وتدبر معناها لختام نهارك بذكر الله',
            icon: Icons.wb_twilight_rounded,
            accentColor: AppColors.emeraldPrimary,
            action: _PlanAction.openEveningAzkar,
            actionLabel: 'أذكار المساء',
            actionIcon: Icons.menu_book_rounded,
          );
        case DaySlot.night:
        case DaySlot.unknown:
          return const _PlanInfo(
            title: 'سورة الملك قبل النوم',
            badge: '٥ دقائق',
            description: 'سورة تبارك المنجية من عذاب القبر — قراءة ٣٠ آية فقط',
            icon: Icons.bedtime_rounded,
            accentColor: AppColors.emeraldPrimary,
            action: _PlanAction.openMushaf,
            actionLabel: 'اقرأ سورة الملك',
            actionIcon: Icons.menu_book_rounded,
          );
      }
    } else {
      // 15 دقيقة
      return const _PlanInfo(
        title: 'ربع حزب وتدبر عميق',
        badge: '١٥ دقيقة',
        description: 'قراءة خاشعة لربع حزب من القرآن مع الاستماع لتلاوة وتدبر التفسير الميسر',
        icon: Icons.menu_book_rounded,
        accentColor: AppColors.emeraldPrimary,
        action: _PlanAction.openMushaf,
        actionLabel: 'افتح المصحف والورد',
        actionIcon: Icons.menu_book_rounded,
      );
    }
  }
}

enum _PlanAction { openTasbih, openMorningAzkar, openEveningAzkar, openMushaf, openLearningTrack }

class _PlanInfo {
  const _PlanInfo({
    required this.title,
    required this.badge,
    required this.description,
    required this.icon,
    required this.accentColor,
    required this.action,
    required this.actionLabel,
    required this.actionIcon,
  });

  final String title;
  final String badge;
  final String description;
  final IconData icon;
  final Color accentColor;
  final _PlanAction action;
  final String actionLabel;
  final IconData actionIcon;
}
