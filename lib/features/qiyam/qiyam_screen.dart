import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/hadith/hadith_providers.dart';
import '../../core/data/user/location_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_repository.dart'
    show UserCategories, UserRepository;
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../azkar/streak_status_row.dart';
import '../notifications/adhan_notification_service.dart';
import '../notifications/reminder_messages.dart' show qiyamReminderMessages;
import '../prayer/prayer_times_service.dart' show qiyamLogicalDay;
import 'widgets/ayah_goal_plan.dart';
import 'widgets/qiyam_celestial_card.dart';
import 'widgets/qiyam_rakat_tracker.dart';
import 'widgets/qiyam_sahar_card.dart';
import 'widgets/qiyam_section_card.dart';
import 'widgets/qiyam_virtue_card.dart';
import 'widgets/qiyam_week_tracker.dart';

/// شاشة قيام الليل: محراب العبادة وساعة السحر وتسجيل تفاعلي للركعات بسلسلة استمرار متصلة
class QiyamScreen extends ConsumerStatefulWidget {
  const QiyamScreen({super.key});

  @override
  ConsumerState<QiyamScreen> createState() => _QiyamScreenState();
}

class _QiyamScreenState extends ConsumerState<QiyamScreen> {
  @override
  Widget build(BuildContext context) {
    ref.watch(categoryStreakVersionProvider);
    final prefs = ref.watch(userPrefsProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;

    final loc = ref.watch(locationPrefsProvider);
    final qiyamDay = qiyamLogicalDay(
      lat: loc.lat,
      lon: loc.lon,
      methodKey: loc.calculationMethod,
    );
    final qiyamDayKey = UserRepository.dateKeyFor(qiyamDay);

    return Scaffold(
      appBar: const GradientAppBar(
        title: 'قيام الليل وساعة السحر',
        centerTitle: true,
        colors: [AppColors.tealDeep, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 28),
          children: [
            // 1. بطاقة الفلك الليلي وساعة الثلث الأخير في الصدارة
            const StaggeredEntrance(
              index: 0,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: QiyamCelestialCard(),
              ),
            ),

            // 2. سجل الأسبوع وسلسلة الاستمرار
            StaggeredEntrance(
              index: 1,
              child: StreakStatusRow(
                category: UserCategories.qiyam,
                dateKey: qiyamDayKey,
              ),
            ),
            const StaggeredEntrance(
              index: 2,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: QiyamWeekTracker(category: UserCategories.qiyam),
              ),
            ),

            // 3. تسجيل الركعات وبطاقة ساعة السحر
            const StaggeredEntrance(
              index: 3,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: QiyamRakatTracker(),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: QiyamSaharCard(),
            ),

            // 4. شريط مدمج ورشيق للتذكير الليلي (بدلاً من البطاقة الطويلة)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.green.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.notifications_active_outlined,
                        size: 18,
                        color: themeAccent(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'التذكير الليلي اليومي',
                            style: TextStyle(
                              color: onSurface,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _pickTime(context, ref),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.access_time_rounded,
                                  size: 13,
                                  color: themeAccent(context),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  prefs.qiyamHour != null
                                      ? formatTimeOfDayArabic(
                                          prefs.qiyamHour!,
                                          prefs.qiyamMinute,
                                        )
                                      : 'اضغط لاختيار الساعة',
                                  style: TextStyle(
                                    color: themeAccent(context),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: prefs.qiyamEnabled,
                      onChanged: (v) => _toggleEnabled(context, ref, v),
                    ),
                  ],
                ),
              ),
            ),

            // 5. مراتب القيام بعدد الآيات
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: QiyamSectionCard(
                accent: AppColors.goldDeep,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: AppColors.goldDeep.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.menu_book_rounded,
                            size: 18,
                            color: AppColors.goldDeep,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'مراتب القيام بعدد الآيات',
                                style: TextStyle(
                                  color: onSurface,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'اختر هدفك لعرض فضله وبدء القراءة',
                                style: TextStyle(
                                  color: onSurface.withValues(alpha: 0.65),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const AyahGoalButtons(),
                  ],
                ),
              ),
            ),

            // 6. فضل قيام الليل
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: QiyamVirtueCard(),
            ),

            // 8. بطاقة دعاء القنوت وسنن الوتر
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: AppCard(
                padding: EdgeInsets.zero,
                onTap: () => _showQunootSheet(context),
                child: ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.green.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.front_hand_rounded,
                      color: AppColors.green,
                      size: 20,
                    ),
                  ),
                  title: const Text(
                    'دعاء القنوت وسنن صلاة الوتر',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text(
                    'نص دعاء القنوت كاملاً بخط كبير مع صفة صلاة الوتر المسنونة',
                    style: TextStyle(fontSize: 11),
                  ),
                  trailing: const Icon(Icons.chevron_left_rounded),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickTime(BuildContext context, WidgetRef ref) async {
    final prefs = ref.read(userPrefsProvider);
    final initial = TimeOfDay(
      hour: prefs.qiyamHour ?? 2,
      minute: prefs.qiyamMinute,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked == null || !context.mounted) return;
    await prefs.setQiyamReminder(
      enabled: true,
      hour: picked.hour,
      minute: picked.minute,
    );
    ref.read(categoryStreakVersionProvider.notifier).bump();
    if (!context.mounted) return;
    await _applyReminderState(context, ref);
  }

  Future<void> _toggleEnabled(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    final prefs = ref.read(userPrefsProvider);
    if (value && prefs.qiyamHour == null) {
      // ما في ساعة مختارة بعد — نفتح منتقي الوقت مباشرة، وهو يفعّل ضمنياً
      // (`setQiyamReminder(enabled: true, ...)`) عند الاختيار.
      await _pickTime(context, ref);
      return;
    }
    await prefs.setQiyamReminder(enabled: value);
    ref.read(categoryStreakVersionProvider.notifier).bump();
    if (!context.mounted) return;
    await _applyReminderState(context, ref);
  }

  /// **لا يجب أن يرمي هون أي استثناء غير مُمسَك** — نفس قيد
  /// `prayer_screen.dart._toggleNotifications` (الخدمة آمنة على أندرويد/
  /// iOS فقط، ترمي على منصّات أخرى بلا إعدادات مخصَّصة).
  Future<void> _applyReminderState(BuildContext context, WidgetRef ref) async {
    final prefs = ref.read(userPrefsProvider);
    try {
      if (prefs.qiyamEnabled && prefs.qiyamHour != null) {
        await AdhanNotificationService.instance.requestPermissions();
        final messages = await qiyamReminderMessages(
          ref.read(hadithRepositoryProvider),
        );
        await AdhanNotificationService.instance.scheduleQiyamReminder(
          hour: prefs.qiyamHour!,
          minute: prefs.qiyamMinute,
          messages: messages,
        );
      } else {
        await AdhanNotificationService.instance.cancelQiyamReminder();
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذّر ضبط تذكير قيام الليل على هذا الجهاز: $e'),
        ),
      );
    }
  }
}

void _showQunootSheet(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final onSurface = Theme.of(context).colorScheme.onSurface;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (ctx, scrollCtrl) {
          return Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF13201D) : Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: 'إغلاق',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                      const Text(
                        'دعاء القنوت وصفة صلاة الوتر',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                    children: [
                      // صفة صلاة الوتر
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1B8A72).withValues(alpha: isDark ? 0.15 : 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFF1B8A72).withValues(alpha: 0.25)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.info_outline_rounded, color: Color(0xFF1B8A72), size: 18),
                                SizedBox(width: 6),
                                Text(
                                  'صفة صلاة الوتر المسنونة',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF1B8A72)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '• أقل الوتر ركعة واحدة بعد الشفع.\n'
                              '• والسنة إن أوتر بثلاث أن يقرأ في الأولى بعد الفاتحة بسورة ﴿الأعلى﴾، وفي الثانية بـ ﴿الكافرون﴾، وفي الثالثة بـ ﴿الإخلاص﴾ والمعوذتين.\n'
                              '• يكون دعاء القنوت في الركعة الأخيرة بعد الرفع من الركوع (أو قبله).',
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.6,
                                color: onSurface.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // نص دعاء القنوت كاملاً
                      const Center(
                        child: Text(
                          '— دُعَاءُ الْقُنُوتِ الْمَأْثُورُ —',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFD4AF37),
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F2620) : const Color(0xFFFFFDF7),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(0xFFD4AF37).withValues(alpha: 0.35),
                            width: 1.2,
                          ),
                        ),
                        child: Text(
                          '«اللَّهُمَّ اهْدِنِي فِيمَنْ هَدَيْتَ، وَعَافِنِي فِيمَنْ عَافَيْتَ، وَتَوَلَّنِي فِيمَنْ تَوَلَّيْتَ، وَبَارِكْ لِي فِيمَا أَعْطَيْتَ، وَقِنِي شَرَّ مَا قَضَيْتَ، فَإِنَّكَ تَقْضِي وَلَا يُقْضَىٰ عَلَيْكَ، وَإِنَّهُ لَا يَذِلُّ مَنْ وَالَيْتَ، وَلَا يَعِزُّ مَنْ عَادَيْتَ، تَبَارَكْتَ رَبَّنَا وَتَعَالَيْتَ»\n\n'
                          '«اللَّهُمَّ إِنِّي أَعُوذُ بِرِضَاكَ مِنْ سَخَطِكَ، وَبِمُعَافَاتِكَ مِنْ عُقُوبَتِكَ، وَأَعُوذُ بِكَ مِنْكَ، لَا أُحْصِي ثَنَاءً عَلَيْكَ، أَنْتَ كَمَا أَثْنَيْتَ عَلَىٰ نَفْسِكَ»',
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                          style: TextStyle(
                            fontFamily: 'AmiriQuran',
                            fontSize: 20,
                            height: 2.1,
                            fontWeight: FontWeight.w600,
                            color: isDark ? const Color(0xFFF1ECE4) : const Color(0xFF132E27),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'ويُستحب بعد السلام من الوتر أن يقول ثلاثاً:\n'
                        '«سُبْحَانَ الْمَلِكِ الْقُدُّوسِ»، ويمدّ بها صوته في الثالثة.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: onSurface.withValues(alpha: 0.65),
                          height: 1.6,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
