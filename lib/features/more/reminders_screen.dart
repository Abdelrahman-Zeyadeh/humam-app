import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/location_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_repository.dart' show UserCategories;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../azkar/tasbih_screen.dart';
import '../fasting/ui/fasting_assistant_screen.dart';
import '../habits/custom_habits_screen.dart';
import '../mushaf/widgets/ayah_share_format.dart' show toArabicDigits;
import '../notifications/adhan_notification_prefs.dart';
import '../notifications/adhan_notification_service.dart';
import '../notifications/notifications_screen.dart';
import '../notifications/quiet_hours.dart';
import '../prayer/prayer_location_controller.dart';
import '../prayer/prayer_times_service.dart';
import 'widgets/activity_reminder_row.dart';
import 'widgets/daily_hadith_reminder_row.dart';
import 'widgets/daily_name_of_allah_reminder_row.dart';
import 'widgets/evening_summary_reminder_row.dart';
import 'widgets/hifz_reminder_row.dart';
import 'widgets/hourly_dhikr_section.dart';
import 'widgets/prayer_reminders_overview.dart';
import 'widgets/qiyam_reminder_row.dart';
import 'widgets/sunnah_reminders_section.dart';
import 'widgets/weekly_summary_reminder_row.dart';

/// قوالب جاهزة لضبط كمية إشعارات التطبيق بضغطة واحدة.
enum _NotifProfile { quiet, balanced, active }

/// شاشة "التذكيرات والإشعارات" — مركز تحكم واحد وهادئ في كل إشعارات التطبيق
/// بأقسام قابلة للطيّ والفتح لتبقى الشاشة قصيرة ومنظّمة.
class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen>
    with WidgetsBindingObserver {
  bool _applyingProfile = false;
  bool _exactAlarmsAllowed = true;
  final Set<String> _expandedSections = {'prayer'};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshExactAlarmsStatus());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshExactAlarmsStatus());
    }
  }

  Future<void> _refreshExactAlarmsStatus() async {
    final allowed = await AdhanNotificationService.instance
        .canScheduleExactNotifications();
    if (!mounted || allowed == _exactAlarmsAllowed) return;
    setState(() => _exactAlarmsAllowed = allowed);
  }

  void _toggleSection(String key) {
    setState(() {
      if (!_expandedSections.remove(key)) {
        _expandedSections.add(key);
      }
    });
  }

  void _toggleAllSections(bool expand) {
    setState(() {
      _expandedSections.clear();
      if (expand) {
        _expandedSections.addAll({'prayer', 'daily', 'dhikr', 'sunnah', 'more'});
      }
    });
  }

  int _countPrayerActive(UserPrefs userPrefs, AdhanNotificationPrefs notif) {
    if (!notif.masterEnabled) return 0;
    var count = 0;
    for (final p in const [
      PrayerMoment.fajr,
      PrayerMoment.dhuhr,
      PrayerMoment.asr,
      PrayerMoment.maghrib,
      PrayerMoment.isha,
    ]) {
      if (notif.isEnabledFor(p)) count++;
    }
    if (userPrefs.preAdhanMinutes > 0) count++;
    if (userPrefs.postPrayerAzkarEnabled) count++;
    if (userPrefs.rawatibEnabled) count++;
    if (userPrefs.prayerCheckinEnabled) count++;
    return count;
  }

  int _countDailyActive(UserPrefs userPrefs) {
    var count = 0;
    for (final cat in const [
      UserCategories.morningAzkar,
      UserCategories.eveningAzkar,
      UserCategories.dailyWird,
      UserCategories.qiyam,
      UserCategories.dailyHadith,
      UserCategories.dailyNameOfAllah,
      'evening_summary',
      'weekly_summary',
    ]) {
      if (userPrefs.reminderEnabledFor(cat)) count++;
    }
    return count;
  }

  int _countSunnahActive(AdhanNotificationPrefs notif) {
    var count = 0;
    if (notif.sunnahKahfEnabled) count++;
    if (notif.sunnahSalawatEnabled) count++;
    if (notif.sunnahFastingEnabled) count++;
    if (notif.sunnahWhiteDaysEnabled) count++;
    return count;
  }

  int _countActiveReminders(UserPrefs userPrefs, AdhanNotificationPrefs notif) {
    var count = 0;
    if (notif.masterEnabled) {
      for (final p in const [
        PrayerMoment.fajr,
        PrayerMoment.dhuhr,
        PrayerMoment.asr,
        PrayerMoment.maghrib,
        PrayerMoment.isha,
      ]) {
        if (notif.isEnabledFor(p)) count++;
      }
      if (userPrefs.preAdhanMinutes > 0) count++;
      if (userPrefs.postPrayerAzkarEnabled) count++;
      if (userPrefs.rawatibEnabled) count++;
      if (userPrefs.prayerCheckinEnabled) count++;
    }
    for (final cat in const [
      UserCategories.morningAzkar,
      UserCategories.eveningAzkar,
      UserCategories.dailyWird,
      UserCategories.qiyam,
      UserCategories.dailyHadith,
      UserCategories.dailyNameOfAllah,
      'evening_summary',
      'weekly_summary',
    ]) {
      if (userPrefs.reminderEnabledFor(cat)) count++;
    }
    if (userPrefs.hourlyDhikrEnabled) count++;
    if (notif.sunnahKahfEnabled) count++;
    if (notif.sunnahSalawatEnabled) count++;
    if (notif.sunnahFastingEnabled) count++;
    if (notif.sunnahWhiteDaysEnabled) count++;
    return count;
  }

  _NotifProfile? _detectCurrentProfile(
    UserPrefs userPrefs,
    AdhanNotificationPrefs notif,
  ) {
    if (!notif.masterEnabled) return null;
    final hasExtra =
        userPrefs.hourlyDhikrEnabled ||
        userPrefs.postPrayerAzkarEnabled ||
        userPrefs.rawatibEnabled ||
        userPrefs.prayerCheckinEnabled ||
        userPrefs.preAdhanMinutes > 0 ||
        notif.sunnahKahfEnabled ||
        notif.sunnahSalawatEnabled ||
        notif.sunnahFastingEnabled ||
        notif.sunnahWhiteDaysEnabled;
    final hasMorningEvening =
        userPrefs.reminderEnabledFor(UserCategories.morningAzkar) &&
        userPrefs.reminderEnabledFor(UserCategories.eveningAzkar);
    final hasOtherDaily =
        userPrefs.reminderEnabledFor(UserCategories.dailyWird) ||
        userPrefs.reminderEnabledFor(UserCategories.qiyam) ||
        userPrefs.reminderEnabledFor(UserCategories.dailyHadith) ||
        userPrefs.reminderEnabledFor(UserCategories.dailyNameOfAllah) ||
        userPrefs.reminderEnabledFor('evening_summary') ||
        userPrefs.reminderEnabledFor('weekly_summary');
    if (!hasExtra && !hasMorningEvening && !hasOtherDaily) {
      return _NotifProfile.quiet;
    }
    if (!hasExtra && hasMorningEvening && !hasOtherDaily) {
      return _NotifProfile.balanced;
    }
    if (userPrefs.hourlyDhikrEnabled &&
        userPrefs.postPrayerAzkarEnabled &&
        hasMorningEvening) {
      return _NotifProfile.active;
    }
    return null;
  }

  Future<void> _applyProfile(_NotifProfile profile) async {
    if (_applyingProfile) return;
    setState(() => _applyingProfile = true);
    try {
      final userPrefs = ref.read(userPrefsProvider);
      final notifPrefs = ref.read(adhanNotificationPrefsProvider);
      final locationPrefs = ref.read(locationPrefsProvider);
      final svc = AdhanNotificationService.instance;

      await notifPrefs.setMasterEnabled(true);
      for (final p in const [
        PrayerMoment.fajr,
        PrayerMoment.dhuhr,
        PrayerMoment.asr,
        PrayerMoment.maghrib,
        PrayerMoment.isha,
      ]) {
        await notifPrefs.setEnabledFor(p, true);
      }

      // تصفية الإشعارات الإضافية أولاً ثم تفعيل ما يخص النمط فقط
      final enableMorningEvening =
          profile == _NotifProfile.balanced || profile == _NotifProfile.active;
      final enableExtras = profile == _NotifProfile.active;

      await userPrefs.setPreAdhanMinutes(0);
      await userPrefs.setPrayerCheckinSettings(enabled: false);
      await userPrefs.setRawatibEnabled(false);
      await userPrefs.setPostPrayerAzkarSettings(enabled: enableExtras);
      await userPrefs.setHourlyDhikr(
        enabled: enableExtras,
        startHour: userPrefs.hourlyDhikrStartHour,
        endHour: userPrefs.hourlyDhikrEndHour,
        intervalMinutes: enableExtras ? 60 : userPrefs.hourlyDhikrIntervalMinutes,
      );
      await svc.rescheduleHourlyDhikr(
        isEnabled: enableExtras,
        startHour: userPrefs.hourlyDhikrStartHour,
        endHour: userPrefs.hourlyDhikrEndHour,
        intervalMinutes: 60,
      );

      Future<void> setActivity(String cat, bool on, int hour, int minute) async {
        await userPrefs.setActivityReminder(
          cat,
          enabled: on,
          hour: hour,
          minute: minute,
        );
        if (on) {
          await svc.scheduleActivityReminder(cat, hour: hour, minute: minute);
        } else {
          await svc.cancelActivityReminder(cat);
          await svc.cancelRepeatingReminder(cat);
        }
      }

      await setActivity(
        UserCategories.morningAzkar,
        enableMorningEvening,
        userPrefs.reminderHourFor(UserCategories.morningAzkar) ?? 6,
        userPrefs.reminderMinuteFor(UserCategories.morningAzkar),
      );
      await setActivity(
        UserCategories.eveningAzkar,
        enableMorningEvening,
        userPrefs.reminderHourFor(UserCategories.eveningAzkar) ?? 17,
        userPrefs.reminderMinuteFor(UserCategories.eveningAzkar),
      );

      if (!enableExtras) {
        for (final cat in const [
          UserCategories.dailyWird,
          UserCategories.qiyam,
          UserCategories.dailyHadith,
          UserCategories.dailyNameOfAllah,
          'evening_summary',
          'weekly_summary',
        ]) {
          await userPrefs.setActivityReminder(
            cat,
            enabled: false,
            hour: userPrefs.reminderHourFor(cat),
            minute: userPrefs.reminderMinuteFor(cat),
          );
          await svc.cancelActivityReminder(cat);
          await svc.cancelRepeatingReminder(cat);
        }
      }

      await notifPrefs.setSunnahKahfEnabled(enableExtras);
      await notifPrefs.setSunnahSalawatEnabled(enableExtras);
      await notifPrefs.setSunnahFastingEnabled(enableExtras);
      await notifPrefs.setSunnahWhiteDaysEnabled(enableExtras);

      if (locationPrefs.hasLocation) {
        unawaited(rescheduleAdhanNotifications(ref, locationPrefs));
      }

      ref.read(adhanNotificationVersionProvider.notifier).bump();
      ref.read(hourlyDhikrVersionProvider.notifier).bump();
      ref.read(activityReminderVersionProvider.notifier).bump();

      if (!mounted) return;
      final label = switch (profile) {
        _NotifProfile.quiet => 'تم تفعيل الوضع الهادئ (الصلوات الخمس فقط)',
        _NotifProfile.balanced =>
          'تم تفعيل الوضع المتوازن (الصلوات + أذكار الصباح والمساء)',
        _NotifProfile.active => 'تم تفعيل الوضع المكثّف للتذكيرات والذكر الدوري',
      };
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(label), behavior: SnackBarBehavior.floating),
        );
    } finally {
      if (mounted) setState(() => _applyingProfile = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(adhanNotificationVersionProvider);
    ref.watch(hourlyDhikrVersionProvider);
    ref.watch(activityReminderVersionProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    final notifPrefs = ref.watch(adhanNotificationPrefsProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = themeAccent(context);
    final activeCount = _countActiveReminders(userPrefs, notifPrefs);
    final currentProfile = _detectCurrentProfile(userPrefs, notifPrefs);
    final prayerCount = _countPrayerActive(userPrefs, notifPrefs);
    final dailyCount = _countDailyActive(userPrefs);
    final dhikrCount = userPrefs.hourlyDhikrEnabled ? 1 : 0;
    final sunnahCount = _countSunnahActive(notifPrefs);
    final allExpanded = _expandedSections.length >= 5;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: GradientAppBar(
        title: 'التذكيرات والإشعارات',
        centerTitle: true,
        colors: isDark
            ? const [Color(0xFF132E27), AppColors.bgDark]
            : const [AppColors.green, AppColors.greenDeep],
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_none_rounded),
            tooltip: 'سجل الرسائل والإشعارات',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
            ),
          ),
        ],
      ),
      body: IslamicPatternBackground(
        child: Theme(
          data: Theme.of(context).copyWith(
            switchTheme: SwitchThemeData(
              trackOutlineColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return Colors.transparent;
                }
                return isDark
                    ? AppColors.lineDark.withValues(alpha: 0.9)
                    : AppColors.line;
              }),
              trackOutlineWidth: WidgetStateProperty.all(1.0),
            ),
          ),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              14,
              16,
              36 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            children: [
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.14 : 0.07),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.24),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 19,
                      color: accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'لا يُفعَّل أي إشعار تلقائياً. لتشغيل الأذان أو الإقامة أو التذكير قبل الصلاة أو أذكار ما بعد الصلاة افتح «تنبيهات الصلوات»، ولأذكار الصباح والمساء افتح «الأوراد اليومية»، واختر ما يناسبك فقط.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.48,
                          color: onSurface.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!_exactAlarmsAllowed) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: (isDark ? AppColors.goldOnDark : AppColors.goldDeep)
                        .withValues(alpha: isDark ? 0.14 : 0.10),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: (isDark ? AppColors.goldOnDark : AppColors.goldDeep)
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.alarm_off_rounded,
                        size: 20,
                        color: isDark ? AppColors.goldOnDark : AppColors.goldDeep,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'إذن المنبّهات الدقيقة غير مفعّل — قد تتأخر بعض التنبيهات بضع دقائق.',
                          style: TextStyle(fontSize: 12, height: 1.4),
                        ),
                      ),
                      const SizedBox(width: 6),
                      TextButton(
                        onPressed: () async {
                          await AdhanNotificationService.instance
                              .requestExactAlarmsPermission();
                          await _refreshExactAlarmsStatus();
                        },
                        child: Text(
                          'تفعيل',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? AppColors.goldOnDark
                                : AppColors.goldDeep,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const _QuietHoursCard(),
              const SizedBox(height: 12),
              // بطاقة تمهيدية هادئة مع عداد التنبيهات النشطة وأنماط جاهزة
              HumamOrnamentCard(
                padding: const EdgeInsets.all(14),
                radius: 18,
                rosetteSize: 82,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.notifications_active_outlined,
                            color: accent,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'تحكم هادئ بالإشعارات',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'اختر مستوى التنبيهات المناسب لك أو عدّل كل قسم بدقة.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: onSurface.withValues(alpha: 0.62),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '${toArabicDigits(activeCount)} نشط',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        for (final item in const [
                          (_NotifProfile.quiet, 'هادئ', 'الصلوات فقط'),
                          (_NotifProfile.balanced, 'متوازن', 'صلاة + أذكار'),
                          (_NotifProfile.active, 'مكثّف', 'كل التذكيرات'),
                        ]) ...[
                          Expanded(
                            child: _ProfileChipButton(
                              title: item.$2,
                              subtitle: item.$3,
                              selected: currentProfile == item.$1,
                              enabled: !_applyingProfile,
                              onTap: () => _applyProfile(item.$1),
                            ),
                          ),
                          if (item.$1 != _NotifProfile.active)
                            const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // شريط تحكّم سريع بالطيّ والفتح لإبقاء القائمة قصيرة ومريحة
              Row(
                children: [
                  Text(
                    'اضغط أي قسم لفتحه أو طيّه',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: onSurface.withValues(alpha: 0.58),
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    icon: Icon(
                      allExpanded
                          ? Icons.unfold_less_rounded
                          : Icons.unfold_more_rounded,
                      size: 17,
                    ),
                    label: Text(
                      allExpanded ? 'طيّ الكل' : 'فتح الكل',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: () => _toggleAllSections(!allExpanded),
                  ),
                ],
              ),
              const SizedBox(height: 6),

              _CollapsibleReminderCard(
                title: 'تنبيهات الصلاة والأذان',
                subtitle: 'صوت الأذان، التنبيه المسبق، والإقامة',
                icon: Icons.mosque_outlined,
                activeCount: prayerCount,
                expanded: _expandedSections.contains('prayer'),
                onToggle: () => _toggleSection('prayer'),
                child: const PrayerRemindersOverview(),
              ),
              const SizedBox(height: 10),

              _CollapsibleReminderCard(
                title: 'أوراد اليوم والليلة',
                subtitle: 'الأذكار، الورد القرآني، الحفظ، وملخص الإنجاز',
                icon: Icons.today_outlined,
                activeCount: dailyCount,
                expanded: _expandedSections.contains('daily'),
                onToggle: () => _toggleSection('daily'),
                child: AppCard(
                  padding: EdgeInsets.zero,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Column(
                      children: [
                        const ActivityReminderRow(
                          category: UserCategories.morningAzkar,
                          label: 'أذكار الصباح',
                          icon: Icons.wb_sunny_outlined,
                        ),
                        Divider(
                          height: 1,
                          color: AppCard.border(context).withValues(alpha: 0.6),
                        ),
                        const ActivityReminderRow(
                          category: UserCategories.eveningAzkar,
                          label: 'أذكار المساء',
                          icon: Icons.nights_stay_outlined,
                        ),
                        Divider(
                          height: 1,
                          color: AppCard.border(context).withValues(alpha: 0.6),
                        ),
                        const ActivityReminderRow(
                          category: UserCategories.dailyWird,
                          label: 'الورد اليومي',
                          icon: Icons.menu_book_outlined,
                        ),
                        Divider(
                          height: 1,
                          color: AppCard.border(context).withValues(alpha: 0.6),
                        ),
                        const QiyamReminderRow(),
                        Divider(
                          height: 1,
                          color: AppCard.border(context).withValues(alpha: 0.6),
                        ),
                        const HifzReminderRow(),
                        Divider(
                          height: 1,
                          color: AppCard.border(context).withValues(alpha: 0.6),
                        ),
                        const DailyHadithReminderRow(),
                        Divider(
                          height: 1,
                          color: AppCard.border(context).withValues(alpha: 0.6),
                        ),
                        const DailyNameOfAllahReminderRow(),
                        Divider(
                          height: 1,
                          color: AppCard.border(context).withValues(alpha: 0.6),
                        ),
                        const EveningSummaryReminderRow(),
                        Divider(
                          height: 1,
                          color: AppCard.border(context).withValues(alpha: 0.6),
                        ),
                        const WeeklySummaryReminderRow(),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              _CollapsibleReminderCard(
                title: 'التسبيح والأذكار الدورية',
                subtitle: 'رسائل ذكر متكررة اختيارياً خلال النهار',
                icon: Icons.repeat_rounded,
                activeCount: dhikrCount,
                expanded: _expandedSections.contains('dhikr'),
                onToggle: () => _toggleSection('dhikr'),
                child: const HourlyDhikrSection(),
              ),
              const SizedBox(height: 10),

              _CollapsibleReminderCard(
                title: 'السنن والأيام الفاضلة',
                subtitle: 'الكهف، الصلاة على النبي، وصيام الإثنين والخميس',
                icon: Icons.calendar_today_outlined,
                activeCount: sunnahCount,
                expanded: _expandedSections.contains('sunnah'),
                onToggle: () => _toggleSection('sunnah'),
                child: const SunnahRemindersSection(),
              ),
              const SizedBox(height: 10),

              _CollapsibleReminderCard(
                title: 'تذكيرات إضافية مخصّصة',
                subtitle: 'العادات، المسبحة، والسحور وصيام التطوع',
                icon: Icons.tune_rounded,
                activeCount: 0,
                hideZeroBadge: true,
                expanded: _expandedSections.contains('more'),
                onToggle: () => _toggleSection('more'),
                child: AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(Icons.task_alt_rounded, color: accent),
                        title: const Text(
                          'تذكيرات العادات المخصّصة',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const CustomHabitsScreen(),
                          ),
                        ),
                      ),
                      Divider(
                        height: 1,
                        color: AppCard.border(context).withValues(alpha: 0.6),
                      ),
                      ListTile(
                        leading: Icon(Icons.fingerprint_rounded, color: accent),
                        title: const Text(
                          'منبّه المسبحة اليومي',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const TasbihScreen()),
                        ),
                      ),
                      Divider(
                        height: 1,
                        color: AppCard.border(context).withValues(alpha: 0.6),
                      ),
                      ListTile(
                        leading: Icon(Icons.nightlight_outlined, color: accent),
                        title: const Text(
                          'تنبيهات السحور وصيام التطوع',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const FastingAssistantScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CollapsibleReminderCard extends StatelessWidget {
  const _CollapsibleReminderCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.activeCount,
    required this.expanded,
    required this.onToggle,
    required this.child,
    this.hideZeroBadge = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final int activeCount;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;
  final bool hideZeroBadge;

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Container(
      decoration: BoxDecoration(
        color: AppCard.surface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: expanded
              ? accent.withValues(alpha: isDark ? 0.35 : 0.28)
              : AppCard.border(context),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: expanded ? 0.16 : 0.10),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(icon, size: 19, color: accent),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: onSurface.withValues(alpha: 0.58),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!hideZeroBadge || activeCount > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: activeCount > 0
                            ? accent.withValues(alpha: 0.13)
                            : onSurface.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        activeCount > 0
                            ? '${toArabicDigits(activeCount)} مفعّل'
                            : 'مغلق',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: activeCount > 0
                              ? accent
                              : onSurface.withValues(alpha: 0.48),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: onSurface.withValues(alpha: 0.6),
                      size: 22,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity, height: 0),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
              child: child,
            ),
            crossFadeState:
                expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
            sizeCurve: Curves.easeOutCubic,
          ),
        ],
      ),
    );
  }
}

class _ProfileChipButton extends StatelessWidget {
  const _ProfileChipButton({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Material(
      color: selected
          ? accent.withValues(alpha: isDark ? 0.22 : 0.14)
          : (isDark
                ? Colors.white.withValues(alpha: 0.04)
                : Colors.black.withValues(alpha: 0.03)),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? accent : AppCard.border(context),
              width: selected ? 1.4 : 0.8,
            ),
          ),
          child: Column(
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: selected ? accent : onSurface,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  color: onSurface.withValues(alpha: 0.65),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuietHoursCard extends ConsumerWidget {
  const _QuietHoursCard();

  String _formatHour(int hour) {
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final period = hour < 12 ? 'ص' : 'م';
    return '${toArabicDigits(h12)}:00 $period';
  }

  Future<void> _syncHourlyDhikrIfNeeded(WidgetRef ref) async {
    final userPrefs = ref.read(userPrefsProvider);
    if (!userPrefs.hourlyDhikrEnabled) return;
    await AdhanNotificationService.instance.rescheduleHourlyDhikr(
      isEnabled: true,
      startHour: userPrefs.hourlyDhikrStartHour,
      endHour: userPrefs.hourlyDhikrEndHour,
      intervalMinutes: userPrefs.hourlyDhikrIntervalMinutes,
    );
  }

  Future<void> _pickHour(
    BuildContext context,
    WidgetRef ref, {
    required bool isStart,
    required QuietHoursConfig config,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: isStart ? config.startHour : config.endHour,
        minute: 0,
      ),
      helpText: isStart ? 'بداية أوقات الهدوء' : 'نهاية أوقات الهدوء',
    );
    if (picked == null) return;
    await ref.read(quietHoursProvider.notifier).setRange(
          startHour: isStart ? picked.hour : config.startHour,
          endHour: isStart ? config.endHour : picked.hour,
        );
    await _syncHourlyDhikrIfNeeded(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(quietHoursProvider);
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(Icons.bedtime_outlined, color: accent),
            title: const Text(
              'أوقات الهدوء',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              'توقِف التذكيرات الدورية وقت النوم — لا تشمل الأذان أو الإقامة أو القيام أو السحور',
              style: TextStyle(
                fontSize: 11.5,
                color: onSurface.withValues(alpha: 0.6),
              ),
            ),
            value: config.enabled,
            activeTrackColor: accent,
            onChanged: (v) async {
              await ref.read(quietHoursProvider.notifier).setEnabled(v);
              await _syncHourlyDhikrIfNeeded(ref);
            },
          ),
          if (config.enabled) ...[
            Divider(height: 1, color: AppCard.border(context)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickHour(
                      context,
                      ref,
                      isStart: true,
                      config: config,
                    ),
                    icon: const Icon(Icons.nights_stay_outlined, size: 16),
                    label: Text(
                      'من ${_formatHour(config.startHour)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickHour(
                      context,
                      ref,
                      isStart: false,
                      config: config,
                    ),
                    icon: const Icon(Icons.wb_sunny_outlined, size: 16),
                    label: Text(
                      'إلى ${_formatHour(config.endHour)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
