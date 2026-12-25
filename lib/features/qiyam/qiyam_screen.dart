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
import '../auth/cloud_sync_service.dart';
import '../notifications/adhan_notification_service.dart';
import '../notifications/reminder_messages.dart' show qiyamReminderMessages;
import '../prayer/prayer_times_service.dart'
    show
        computeDayTimes,
        isWithinQiyamWindow,
        kDefaultFallbackLat,
        kDefaultFallbackLon,
        PrayerMoment,
        qiyamLogicalDay;
import 'widgets/ayah_goal_plan.dart';
import 'widgets/qiyam_sahar_card.dart';

/// شاشة قيام الليل: مرتبة بهدوء — الفضل في الصدارة، ثم مواقيت الليل،
/// ثم المتابعة والركعات وخطط الآيات دون تكديس.
class QiyamScreen extends ConsumerStatefulWidget {
  const QiyamScreen({super.key});

  @override
  ConsumerState<QiyamScreen> createState() => _QiyamScreenState();
}

class _QiyamScreenState extends ConsumerState<QiyamScreen> {
  int _rakatCount = 4;
  bool _includeWitr = true;

  @override
  Widget build(BuildContext context) {
    ref.watch(categoryStreakVersionProvider);
    final prefs = ref.watch(userPrefsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final greenColor = isDark ? AppColors.greenOnDark : AppColors.green;
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    final loc = ref.watch(locationPrefsProvider);
    final effectiveLat = loc.lat ?? kDefaultFallbackLat;
    final effectiveLon = loc.lon ?? kDefaultFallbackLon;
    final now = DateTime.now();

    final todayTimes = computeDayTimes(
      lat: effectiveLat,
      lon: effectiveLon,
      date: now,
      methodKey: loc.calculationMethod,
    );
    final tomorrowTimes = computeDayTimes(
      lat: effectiveLat,
      lon: effectiveLon,
      date: now.add(const Duration(days: 1)),
      methodKey: loc.calculationMethod,
    );
    final todayFajr = todayTimes.firstWhere((t) => t.moment == PrayerMoment.fajr).time;
    final DateTime baseMaghrib;
    final DateTime targetFajr;
    if (now.isBefore(todayFajr)) {
      targetFajr = todayFajr;
      final yesterday = computeDayTimes(
        lat: effectiveLat,
        lon: effectiveLon,
        date: now.subtract(const Duration(days: 1)),
        methodKey: loc.calculationMethod,
      );
      baseMaghrib = yesterday.firstWhere((t) => t.moment == PrayerMoment.maghrib).time;
    } else {
      targetFajr = tomorrowTimes.firstWhere((t) => t.moment == PrayerMoment.fajr).time;
      baseMaghrib = todayTimes.firstWhere((t) => t.moment == PrayerMoment.maghrib).time;
    }

    final totalNightMins = targetFajr.difference(baseMaghrib).inMinutes;
    final midnight = baseMaghrib.add(Duration(minutes: (totalNightMins / 2).round()));
    final lastThird = baseMaghrib.add(Duration(minutes: ((totalNightMins * 2) / 3).round()));
    final inLastThird = now.isAfter(lastThird) && now.isBefore(targetFajr);
    final inNightWindow = isWithinQiyamWindow(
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

    return Scaffold(
      appBar: const GradientAppBar(
        title: 'قيام الليل',
        centerTitle: true,
        colors: [AppColors.green, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            // ١. بطاقة واحدة نحيفة للثلث الأخير مع حديث الفضل في سطر واحد هادئ
            HumamOrnamentCard(
              radius: 20,
              rosetteSize: 96,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.nights_stay_outlined,
                        size: 18,
                        color: goldColor,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        inLastThird
                            ? 'الثلث الأخير من الليل الآن'
                            : 'الثلث الأخير من الليل',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: (inLastThird ? goldColor : greenColor).withValues(
                        alpha: isDark ? 0.16 : 0.10,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: (inLastThird ? goldColor : greenColor)
                            .withValues(alpha: 0.35),
                      ),
                    ),
                    child: Builder(
                      builder: (_) {
                        final target = inLastThird ? targetFajr : lastThird;
                        final diff = target.difference(now);
                        final safeDiff =
                            diff.isNegative ? Duration.zero : diff;
                        final h = safeDiff.inHours;
                        final m = safeDiff.inMinutes % 60;
                        final label = inLastThird
                            ? 'متبقي للفجر: ${h > 0 ? "${toArabicDigits(h)} س و" : ""}${toArabicDigits(m)} د'
                            : (now.isBefore(lastThird)
                                ? 'يبدأ الثلث الأخير بعد: ${h > 0 ? "${toArabicDigits(h)} س و" : ""}${toArabicDigits(m)} د'
                                : 'وقت قيام الليل ممتد حتى الفجر');
                        return Text(
                          label,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: inLastThird ? goldColor : greenColor,
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  _NightThirdsTimeline(
                    startLabel: formatTimeOfDayArabic(
                      baseMaghrib.hour,
                      baseMaghrib.minute,
                    ),
                    midLabel: formatTimeOfDayArabic(
                      midnight.hour,
                      midnight.minute,
                    ),
                    lastThirdLabel: formatTimeOfDayArabic(
                      lastThird.hour,
                      lastThird.minute,
                    ),
                    inLastThird: inLastThird,
                    greenColor: greenColor,
                    goldColor: goldColor,
                    onSurface: onSurface,
                  ),
                  const SizedBox(height: 10),
                  const GoldHairlineDivider(opacity: 0.25),
                  const SizedBox(height: 8),
                  Text(
                    '«أقرب ما يكون الرب من العبد في جوف الليل الآخر»',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: onSurface.withValues(alpha: 0.68),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ٢. عدّاد الركعات والوتر (بعرض مريح ومتنفّس)
            HumamOrnamentCard(
              showRosette: false,
              radius: 18,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.nights_stay_outlined, size: 19, color: greenColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'ركعات قيام الليل والوتر',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => setState(() => _includeWitr = !_includeWitr),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _includeWitr
                                ? goldColor.withValues(alpha: 0.14)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _includeWitr
                                  ? goldColor.withValues(alpha: 0.5)
                                  : onSurface.withValues(alpha: 0.18),
                            ),
                          ),
                          child: Text(
                            _includeWitr ? 'مع الوتر' : 'بدون وتر',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _includeWitr
                                  ? goldColor
                                  : onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _MiniCircleBtn(
                        icon: Icons.remove_rounded,
                        color: greenColor,
                        onTap: () {
                          if (_rakatCount > 2) setState(() => _rakatCount -= 2);
                        },
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              '${toArabicDigits(_rakatCount)} ركعات',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: onSurface,
                              ),
                            ),
                            Text(
                              _includeWitr
                                  ? 'المجموع مع الوتر (٣ ركعات): ${toArabicDigits(_rakatCount + 3)} ركعات'
                                  : 'قيام الليل بدون وتر',
                              style: TextStyle(
                                fontSize: 11,
                                color: onSurface.withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _MiniCircleBtn(
                        icon: Icons.add_rounded,
                        color: greenColor,
                        onTap: () {
                          if (_rakatCount < 12) setState(() => _rakatCount += 2);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 40,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: loggedToday
                            ? greenColor.withValues(alpha: 0.14)
                            : greenColor,
                        foregroundColor: loggedToday
                            ? greenColor
                            : (isDark ? AppColors.bgDark : Colors.white),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: loggedToday || !inNightWindow
                          ? null
                          : () async {
                              await prefs.bumpCategoryStreakIfNewDay(
                                UserCategories.qiyam,
                                onDay: qiyamDay,
                              );
                              ref
                                  .read(categoryStreakVersionProvider.notifier)
                                  .bump();
                              ref
                                  .read(cloudSyncControllerProvider.notifier)
                                  .scheduleDebouncedSync();
                            },
                      child: Text(
                        loggedToday
                            ? 'تم تسجيل قيام الليلة بفضل الله'
                            : (inNightWindow
                                ? 'تسجيل قيام الليلة'
                                : 'يُفتح التسجيل بعد دخول الليل'),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ٣. سلسلة الأسبوع والتذكير الليلي اليومي (بطاقة كاملة مريحة)
            HumamOrnamentCard(
              showRosette: false,
              radius: 18,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'سلسلة الأسبوع',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _CompactWeekDots(greenColor: greenColor),
                  const SizedBox(height: 14),
                  Divider(
                    height: 1,
                    color: onSurface.withValues(alpha: 0.08),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.alarm_rounded,
                        size: 16,
                        color: greenColor,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _pickTime(context, ref),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              prefs.qiyamHour != null
                                  ? 'تذكير القيام • ${formatTimeOfDayArabic(prefs.qiyamHour!, prefs.qiyamMinute)}'
                                  : 'ضبط تذكير قيام الليل',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Switch.adaptive(
                        value: prefs.qiyamEnabled,
                        activeTrackColor: greenColor,
                        onChanged: (v) => _toggleEnabled(context, ref, v),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ٣. مراتب القيام الثلاث بتصميم الكبسولات المصقولة
            Row(
              children: [
                Text(
                  'مراتب القيام بالقرآن',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: onSurface,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'اضغط لعرض الفضل وبدء القراءة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: onSurface.withValues(alpha: 0.55),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const AyahGoalButtons(),

            const SizedBox(height: 14),

            // ٤. زرّا وصول سريع: الاستغفار والسحر + دعاء القنوت
            Row(
              children: [
                Expanded(
                  child: HumamOrnamentCard(
                    showRosette: false,
                    radius: 16,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    onTap: () => _showSaharSheet(context),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.auto_awesome_outlined,
                          size: 16,
                          color: goldColor,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'الاستغفار والسحر',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: HumamOrnamentCard(
                    showRosette: false,
                    radius: 16,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    onTap: () => _showQunootSheet(context),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.front_hand_outlined,
                          size: 16,
                          color: greenColor,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'دعاء القنوت',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showSaharSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppCard.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: QiyamSaharCard(),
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
      await _pickTime(context, ref);
      return;
    }
    await prefs.setQiyamReminder(enabled: value);
    ref.read(categoryStreakVersionProvider.notifier).bump();
    if (!context.mounted) return;
    await _applyReminderState(context, ref);
  }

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
  final accent = isDark ? AppColors.greenOnDark : AppColors.green;
  final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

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
              color: AppCard.surface(context),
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
                      color: AppCard.border(context),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'إغلاق',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                      const Expanded(
                        child: Text(
                          'دعاء القنوت وصفة صلاة الوتر',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
                Divider(height: 1, color: AppCard.border(context)),
                Expanded(
                  child: ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  color: accent,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'صفة صلاة الوتر المسنونة',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: accent,
                                  ),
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
                      Center(
                        child: Text(
                          'دعاء القنوت المأثور',
                          style: TextStyle(
                            fontFamily: 'IBMPlexSansArabic',
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: goldColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 20,
                        ),
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.bgDark : AppColors.paper2,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: goldColor.withValues(alpha: 0.35),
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
                            color: onSurface,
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


class _NightThirdsTimeline extends StatelessWidget {
  const _NightThirdsTimeline({
    required this.startLabel,
    required this.midLabel,
    required this.lastThirdLabel,
    required this.inLastThird,
    required this.greenColor,
    required this.goldColor,
    required this.onSurface,
  });

  final String startLabel;
  final String midLabel;
  final String lastThirdLabel;
  final bool inLastThird;
  final Color greenColor;
  final Color goldColor;
  final Color onSurface;

  @override
  Widget build(BuildContext context) {
    Widget point(String title, String time, {bool active = false}) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: active ? 12 : 8,
            height: active ? 12 : 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? greenColor : onSurface.withValues(alpha: 0.18),
              border: active
                  ? Border.all(color: goldColor, width: 1.5)
                  : null,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: active ? greenColor : onSurface.withValues(alpha: 0.65),
            ),
          ),
          Text(
            time,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: active ? goldColor : onSurface.withValues(alpha: 0.55),
            ),
          ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        point('بداية الليل', startLabel),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Container(
              height: 1.5,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              color: onSurface.withValues(alpha: 0.12),
            ),
          ),
        ),
        point('منتصف الليل', midLabel),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Container(
              height: 1.5,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              color: inLastThird
                  ? greenColor.withValues(alpha: 0.6)
                  : goldColor.withValues(alpha: 0.45),
            ),
          ),
        ),
        point('الثلث الأخير', lastThirdLabel, active: true),
      ],
    );
  }
}

class _MiniCircleBtn extends StatelessWidget {
  const _MiniCircleBtn({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 15, color: color),
      ),
    );
  }
}

class _CompactWeekDots extends ConsumerWidget {
  const _CompactWeekDots({required this.greenColor});
  final Color greenColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(categoryStreakVersionProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final future = ref
        .watch(userPrefsProvider)
        .fixedWeekCompletionFor(UserCategories.qiyam);

    return FutureBuilder<List<bool>>(
      future: future,
      builder: (context, snap) {
        final days = snap.data ?? List.filled(7, false);
        final todayIdx = (DateTime.now().weekday % 7 + 1) % 7;
        const labels = ['س', 'ح', 'ن', 'ث', 'ر', 'خ', 'ج'];
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < 7; i++)
              Container(
                width: 18,
                height: 18,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (i < days.length && days[i])
                      ? greenColor
                      : Colors.transparent,
                  border: Border.all(
                    color: (i < days.length && days[i])
                        ? greenColor
                        : i == todayIdx
                            ? (isDark ? AppColors.goldOnDark : AppColors.goldDeep)
                            : onSurface.withValues(alpha: 0.22),
                    width: i == todayIdx ? 1.2 : 0.8,
                  ),
                ),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    color: (i < days.length && days[i])
                        ? (isDark ? AppColors.bgDark : Colors.white)
                        : onSurface.withValues(alpha: 0.65),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
