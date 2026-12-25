import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/user/location_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_repository.dart' show UserCategories;
import '../../core/navigation/bottom_dock_padding_provider.dart';
import '../../core/platform/dnd_service.dart';
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../../core/theme/widgets/app_confirmation_dialog.dart';
import '../auth/cloud_sync_service.dart';
import '../notifications/adhan_notification_prefs.dart';
import '../notifications/adhan_notification_service.dart';
import '../onboarding/onboarding_target_keys.dart';
import 'prayer_analytics_screen.dart';
import 'prayer_countdown_card.dart';
import 'manual_city_picker.dart';
import 'prayer_location_controller.dart';
import 'prayer_times_service.dart';
import 'qibla_screen.dart';
import 'widgets/calculation_method_dialog.dart';
import 'widgets/prayer_detail_sheet.dart';
import 'widgets/prayer_display_helpers.dart';
import 'widgets/sunnah_and_nawafil_section.dart';

class PrayerScreen extends ConsumerStatefulWidget {
  const PrayerScreen({super.key});

  @override
  ConsumerState<PrayerScreen> createState() => _PrayerScreenState();
}

class _PrayerScreenState extends ConsumerState<PrayerScreen> {
  bool _calcDialogScheduled = false;

  void _maybeShowCalculationMethodDialog(LocationPrefs prefs) {
    if (_calcDialogScheduled || !prefs.hasLocation) return;
    final confirmed =
        ref
            .read(sharedPreferencesProvider)
            .getBool(kPrayerCalcMethodConfirmedKey) ??
        false;
    if (confirmed) return;

    _calcDialogScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // تأخير قصير: نخلي جدول المواقيت يظهر أولاً بدل أن يغطّيه المودال
      // فور فتح الشاشة (كان يفتح فوق الجدول مباشرة في أول زيارة).
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (!mounted) {
        _calcDialogScheduled = false;
        return;
      }
      await showPrayerCalculationMethodDialog(context, ref, prefs);
      if (mounted) _calcDialogScheduled = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(locationVersionProvider);
    ref.watch(adhanNotificationVersionProvider);
    ref.watch(excusedModeVersionProvider);
    ref.watch(cityNameBackfillProvider);
    final prefs = ref.watch(locationPrefsProvider);
    final notifPrefs = ref.watch(adhanNotificationPrefsProvider);
    final isExcused = ref.watch(userPrefsProvider).excusedModeEnabled;
    final isDndPrayer = ref.watch(userPrefsProvider).dndDuringPrayerEnabled;

    _maybeShowCalculationMethodDialog(prefs);

    return Scaffold(
      appBar: GradientAppBar(
        title: 'مواقيت الصلاة',
        centerTitle: true,
        colors: const [AppColors.green, AppColors.greenDeep],
        actions: [
          IconButton(
            key: qiblaButtonKey,
            icon: const Icon(Icons.explore_outlined),
            tooltip: 'القبلة',
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const QiblaScreen())),
          ),
          PopupMenuButton<String>(
            tooltip: 'المزيد من خيارات الصلاة',
            icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
            color: AppCard.surface(context),
            elevation: 10,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: AppCard.border(context)),
            ),
            onSelected: (value) async {
              switch (value) {
                case 'notifs':
                  await _toggleNotifications(context, ref, prefs, notifPrefs);
                case 'analytics':
                  if (context.mounted) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PrayerAnalyticsScreen(),
                      ),
                    );
                  }
                case 'battery':
                  if (context.mounted) showBatteryOptimizationDialog(context);
                case 'dnd_prayer':
                  final userPrefs = ref.read(userPrefsProvider);
                  final next = !userPrefs.dndDuringPrayerEnabled;
                  if (next) {
                    final granted = await DndService.isPolicyAccessGranted();
                    if (!granted) {
                      if (!context.mounted) return;
                      final proceed = await AppConfirmationDialog.show(
                        context,
                        title: 'وضع الصامت في المسجد',
                        message:
                            'لتفعيل الكتم التلقائي وقت الصلاة دون مقاطعة، يحتاج التطبيق إذن "الوصول لسياسة عدم الإزعاج" من إعدادات النظام.',
                        icon: Icons.do_not_disturb_on_rounded,
                        confirmLabel: 'فتح الإعدادات',
                        cancelLabel: 'إلغاء',
                      );
                      if (proceed == true) {
                        await DndService.openPolicyAccessSettings();
                      }
                      return;
                    }
                  }
                  await userPrefs.setDndDuringPrayerEnabled(next);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      content: Text(
                        next
                            ? 'تم تفعيل الصامت التلقائي وقت الصلاة'
                            : 'تم إيقاف الصامت التلقائي وقت الصلاة',
                      ),
                    ),
                  );
                case 'excused':
                  final next = !isExcused;
                  await toggleExcusedModeAndSync(ref, enabled: next);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        next
                            ? 'تم تفعيل وضع العذر الشرعي مع حفظ سلاسل التزامك'
                            : 'تم إنهاء وضع العذر الشرعي واستئناف تنبيهات الصلاة',
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
              }
            },
            itemBuilder: (ctx) {
              final menuFg = Theme.of(ctx).colorScheme.onSurface;
              final accent = themeAccent(ctx);
              return [
                PopupMenuItem<String>(
                  value: 'notifs',
                  child: Row(
                    children: [
                      Icon(
                        notifPrefs.masterEnabled
                            ? Icons.notifications_active_outlined
                            : Icons.notifications_off_outlined,
                        size: 19,
                        color: notifPrefs.masterEnabled ? accent : menuFg,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        notifPrefs.masterEnabled
                            ? 'إيقاف إشعارات الأذان'
                            : 'تفعيل إشعارات الأذان',
                        style: TextStyle(
                          color: menuFg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'analytics',
                  child: Row(
                    children: [
                      Icon(Icons.bar_chart_rounded, size: 19, color: menuFg),
                      const SizedBox(width: 10),
                      Text(
                        'سجل الالتزام والإحصائيات',
                        style: TextStyle(
                          color: menuFg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'battery',
                  child: Row(
                    children: [
                      Icon(Icons.battery_alert_rounded, size: 19, color: menuFg),
                      const SizedBox(width: 10),
                      Text(
                        'ضمان دقة الأذان (البطارية)',
                        style: TextStyle(
                          color: menuFg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'dnd_prayer',
                  child: Row(
                    children: [
                      Icon(
                        isDndPrayer
                            ? Icons.do_not_disturb_on_rounded
                            : Icons.do_not_disturb_on_outlined,
                        size: 19,
                        color: isDndPrayer ? accent : menuFg,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        isDndPrayer
                            ? 'إيقاف الصامت التلقائي وقت الصلاة'
                            : 'الصامت التلقائي وقت الصلاة',
                        style: TextStyle(
                          color: menuFg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'excused',
                  child: Row(
                    children: [
                      Icon(
                        isExcused ? Icons.spa_rounded : Icons.spa_outlined,
                        size: 19,
                        color: isExcused ? accent : menuFg,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        isExcused
                            ? 'إنهاء وضع العذر الشرعي'
                            : 'تفعيل وضع العذر الشرعي',
                        style: TextStyle(
                          color: menuFg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ];
            },
          ),
        ],
      ),
      body: IslamicPatternBackground(
        child: prefs.hasLocation
            ? _TimesView(prefs: prefs)
            : const _LocationPrompt(),
      ),
    );
  }

  Future<void> _toggleNotifications(
    BuildContext context,
    WidgetRef ref,
    LocationPrefs prefs,
    AdhanNotificationPrefs notifPrefs,
  ) async {
    final next = !notifPrefs.masterEnabled;
    await notifPrefs.setMasterEnabled(next);
    ref.read(adhanNotificationVersionProvider.notifier).bump();

    try {
      if (next) {
        await AdhanNotificationService.instance.requestPermissions();
        if (prefs.hasLocation) {
          await rescheduleAdhanNotifications(ref, prefs);
        }
      } else {
        await AdhanNotificationService.instance.cancelAll();
      }
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تعذّر ضبط إشعارات الأذان على هذا الجهاز. يرجى مراجعة إعدادات الإشعارات.',
          ),
        ),
      );
    }
  }
}

class _LocationPrompt extends ConsumerWidget {
  const _LocationPrompt();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locationState = ref.watch(locationControllerProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.location_on_outlined,
              size: 48,
              color: themeAccent(context),
            ),
            const SizedBox(height: 16),
            Text(
              'حدّد موقعك لحساب مواقيت الصلاة',
              style: TextStyle(
                color: onSurface,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 20),
            AppPrimaryButton(
              icon: Icons.my_location,
              label: 'استخدام موقعي الحالي (GPS)',
              onPressed: locationState.isLoading
                  ? null
                  : () =>
                        ref.read(locationControllerProvider.notifier).useGps(),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.location_city_rounded),
              label: const Text('اختيار مدينتي يدوياً (بدون GPS)'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => showManualCityPicker(context, ref),
            ),
            if (locationState.hasError) ...[
              const SizedBox(height: 12),
              const Text(
                'تعذّر تحديد الموقع عبر GPS. يرجى التحقق من أذونات الموقع والمحاولة مجدداً.',
                style: TextStyle(color: Color(0xFFB3261E), fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
            if (locationState.isLoading) ...[
              const SizedBox(height: 16),
              const CircularProgressIndicator(),
            ],
          ],
        ),
      ),
    );
  }
}

class _PrayerStatusDef {
  const _PrayerStatusDef({
    required this.key,
    required this.label,
    required this.fullTitle,
    required this.sub,
    required this.icon,
    required this.color,
  });

  final String key;
  final String label;
  final String fullTitle;
  final String sub;
  final IconData icon;
  final Color color;
}

const _kPrayerStatuses = [
  _PrayerStatusDef(
    key: 'masjid',
    label: 'في المسجد',
    fullTitle: 'في المسجد',
    sub: 'أديتها في المسجد جماعة',
    icon: Icons.mosque_rounded,
    color: Color(0xFF1B8A72),
  ),
  _PrayerStatusDef(
    key: 'jamaah',
    label: 'جماعة',
    fullTitle: 'جماعة',
    sub: 'جماعة في البيت أو العمل',
    icon: Icons.groups_rounded,
    color: Color(0xFF00796B),
  ),
  _PrayerStatusDef(
    key: 'on_time',
    label: 'صليت',
    fullTitle: 'في الوقت (منفرد)',
    sub: 'صليتها في وقتها المحدد',
    icon: Icons.check_circle_rounded,
    color: Color(0xFFC89F38),
  ),
  _PrayerStatusDef(
    key: 'qadaa',
    label: 'قضاء',
    fullTitle: 'قضاء',
    sub: 'صليتها قضاءً بعد خروج الوقت',
    icon: Icons.history_rounded,
    color: Color(0xFFD35400),
  ),
  _PrayerStatusDef(
    key: 'missed',
    label: 'فائتة',
    fullTitle: 'فائتة',
    sub: 'فاتتني هذه الصلاة',
    icon: Icons.cancel_outlined,
    color: Color(0xFFC0392B),
  ),
];

String _logicalDateKeyForPrefs(LocationPrefs prefs, {DateTime? now}) =>
    prayerLogicalDateKey(
      lat: prefs.lat,
      lon: prefs.lon,
      methodKey: prefs.calculationMethod,
      now: now,
    );

String _categoryForMoment(PrayerMoment moment) {
  return switch (moment) {
    PrayerMoment.fajr => UserCategories.fajr,
    PrayerMoment.dhuhr => UserCategories.dhuhr,
    PrayerMoment.asr => UserCategories.asr,
    PrayerMoment.maghrib => UserCategories.maghrib,
    PrayerMoment.isha => UserCategories.isha,
    _ => 'prayer_${moment.name}',
  };
}

class _TimesView extends ConsumerStatefulWidget {
  const _TimesView({required this.prefs});
  final LocationPrefs prefs;

  @override
  ConsumerState<_TimesView> createState() => _TimesViewState();
}

class _TimesViewState extends ConsumerState<_TimesView>
    with WidgetsBindingObserver {
  Map<String, String> _todayPrayerStatus = {};
  bool _notifsGranted = true;
  bool _exactAlarmsGranted = true;

  String? _loadedLogicalKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadTodayStatus();
    _checkAdhanReadiness();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAdhanReadiness();
      _loadTodayStatus();
      unawaited(
        autoRefreshLocationIfMoved(
          location: widget.prefs,
          notifPrefs: ref.read(adhanNotificationPrefsProvider),
          userPrefs: ref.read(userPrefsProvider),
          sharedPreferences: ref.read(sharedPreferencesProvider),
          onLocationUpdated: () {
            if (mounted) {
              ref.read(locationVersionProvider.notifier).bump();
            }
          },
        ),
      );
    }
  }

  Future<void> _checkAdhanReadiness() async {
    try {
      final svc = AdhanNotificationService.instance;
      final notifs = await svc.areNotificationsEnabled();
      final exact = await svc.canScheduleExactNotifications();
      if (mounted) {
        setState(() {
          _notifsGranted = notifs;
          _exactAlarmsGranted = exact;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadTodayStatus() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final today = _logicalDateKeyForPrefs(widget.prefs);
      final Map<String, String> statusMap = {};
      const moments = [
        PrayerMoment.fajr,
        PrayerMoment.dhuhr,
        PrayerMoment.asr,
        PrayerMoment.maghrib,
        PrayerMoment.isha,
      ];
      for (final m in moments) {
        final val = sp.getString('prayer_perf_${m.name}_$today');
        if (val != null) {
          statusMap[m.name] = val;
        }
      }
      if (mounted) {
        setState(() {
          _loadedLogicalKey = today;
          _todayPrayerStatus = statusMap;
        });
      }
    } catch (_) {}
  }

  Future<void> _showPrayerCheckinSheet(
    PrayerMoment moment,
    DateTime prayerTime,
  ) async {
    final now = DateTime.now();
    if (now.isBefore(prayerTime)) {
      HapticFeedback.lightImpact();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'لم يدخل وقت صلاة ${moment.nameAr} بعد (موعد الأذان: ${formatPrayerTime12h(prayerTime)})',
            ),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final logicalDay = prayerLogicalDay(
      lat: widget.prefs.lat,
      lon: widget.prefs.lon,
      methodKey: widget.prefs.calculationMethod,
      now: now,
    );
    final today = _logicalDateKeyForPrefs(widget.prefs, now: now);
    final currentStatus = _todayPrayerStatus[moment.name];
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: isDark
          ? AppColors.surfaceDark
          : AppColors.paper,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'تسجيل صلاة ${moment.nameAr}',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'اختر كيفية أدائك للصلاة لتسجيلها في التزامك اليومي',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white60 : AppColors.inkSoft,
                  ),
                ),
                const SizedBox(height: 16),
                for (final st in _kPrayerStatuses)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: currentStatus == st.key
                          ? st.color.withValues(alpha: 0.12)
                          : (isDark ? AppColors.bgDark : Colors.white),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: currentStatus == st.key
                            ? st.color
                            : (isDark ? AppColors.lineDark : AppColors.line),
                        width: currentStatus == st.key ? 1.6 : 1.0,
                      ),
                    ),
                    child: ListTile(
                      dense: true,
                      leading: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: st.color.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(st.icon, size: 20, color: st.color),
                      ),
                      title: Text(
                        st.fullTitle,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : AppColors.ink,
                        ),
                      ),
                      subtitle: Text(
                        st.sub,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white60 : AppColors.inkSoft,
                        ),
                      ),
                      trailing: currentStatus == st.key
                          ? Icon(Icons.check_circle_rounded, color: st.color)
                          : null,
                      onTap: () => Navigator.of(ctx).pop(st.key),
                    ),
                  ),
                if (currentStatus != null) ...[
                  const SizedBox(height: 4),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('إلغاء تسجيل هذه الصلاة'),
                    onPressed: () => Navigator.of(ctx).pop('__clear__'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );

    if (selected == null) return;

    final sp = await SharedPreferences.getInstance();
    final prefKey = 'prayer_perf_${moment.name}_$today';

    if (selected == '__clear__') {
      await sp.remove(prefKey);
      setState(() => _todayPrayerStatus.remove(moment.name));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم إلغاء تسجيل صلاة ${moment.nameAr}'),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } else {
      await sp.setString(prefKey, selected);
      setState(() => _todayPrayerStatus[moment.name] = selected);
      final category = _categoryForMoment(moment);
      await ref
          .read(userPrefsProvider)
          .bumpCategoryStreakIfNewDay(category, onDay: logicalDay);
      ref.read(categoryStreakVersionProvider.notifier).bump();
      ref.read(cloudSyncControllerProvider.notifier).scheduleDebouncedSync();
      HapticFeedback.mediumImpact();
      if (mounted) {
        final st = _kPrayerStatuses.firstWhere((s) => s.key == selected);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تقبّل الله طاعتك — تم تسجيل صلاة ${moment.nameAr} (${st.label})',
            ),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            backgroundColor: const Color(0xFF1B8A72),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(prayerTickProvider).value ?? DateTime.now();
    final logicalKey = _logicalDateKeyForPrefs(widget.prefs, now: now);
    if (_loadedLogicalKey != null && _loadedLogicalKey != logicalKey) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadTodayStatus();
      });
    }
    final dayTimes = computeDayTimes(
      lat: widget.prefs.lat!,
      lon: widget.prefs.lon!,
      date: now,
      methodKey: widget.prefs.calculationMethod,
    );
    final logicalDay = prayerLogicalDay(
      lat: widget.prefs.lat!,
      lon: widget.prefs.lon!,
      methodKey: widget.prefs.calculationMethod,
      now: now,
    );
    final isSameCalendarDay =
        logicalDay.year == now.year &&
        logicalDay.month == now.month &&
        logicalDay.day == now.day;
    final recordDayTimes = isSameCalendarDay
        ? dayTimes
        : computeDayTimes(
            lat: widget.prefs.lat!,
            lon: widget.prefs.lon!,
            date: logicalDay,
            methodKey: widget.prefs.calculationMethod,
          );
    var next = nextPrayer(dayTimes, now);
    if (next == null) {
      final tomorrow = computeDayTimes(
        lat: widget.prefs.lat!,
        lon: widget.prefs.lon!,
        date: now.add(const Duration(days: 1)),
        methodKey: widget.prefs.calculationMethod,
      );
      next = tomorrow.firstWhere((t) => t.moment.isPrayer);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isExcused = ref.watch(userPrefsProvider).excusedModeEnabled;
    final fivePrayers = dayTimes.where((x) => x.moment.isPrayer).toList();
    final firstPrayerMoment = fivePrayers.first.moment;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        ref.watch(bottomDockPaddingProvider) + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isExcused) ...[
            _ExcusedModePrayerBanner(
              onDisable: () => toggleExcusedModeAndSync(ref, enabled: false),
            ),
            const SizedBox(height: 12),
          ],
          // ١. البطاقة العلوية الموحدة للصلاة القادمة والشروق والضحى
          PrayerCountdownCard(
            lat: widget.prefs.lat!,
            lon: widget.prefs.lon!,
            methodKey: widget.prefs.calculationMethod,
          ),
          if (!isExcused && (!_notifsGranted || !_exactAlarmsGranted)) ...[
            const SizedBox(height: 10),
            _AdhanPermissionWarningBanner(
              notifsGranted: _notifsGranted,
              exactAlarmsGranted: _exactAlarmsGranted,
              onFix: () async {
                final svc = AdhanNotificationService.instance;
                if (!_notifsGranted) {
                  await svc.requestPermissions();
                } else {
                  await svc.requestExactAlarmsPermission();
                }
                await Future.delayed(const Duration(milliseconds: 500));
                await _checkAdhanReadiness();
                await rescheduleAdhanNotifications(ref, widget.prefs);
              },
            ),
          ],
          const SizedBox(height: 14),

          // ٢. عنوان القائمة الهادئ (اختيار المدينة موجود داخل البطاقة العلوية أعلاه)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: [
                Text(
                  'مواقيت اليوم وإعدادات الأذان',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white70 : AppColors.inkSoft,
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.tune_rounded,
                  size: 14,
                  color: isDark ? Colors.white38 : AppColors.inkFaint,
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),

          // ٣. قائمة الصلوات الخمس الموحدة مع دائرة تسجيل صغيرة وواضحة لكل صلاة
          for (final t in fivePrayers)
            _CleanPrayerRow(
              key: t.moment == firstPrayerMoment ? firstPrayerRowKey : null,
              moment: t.moment,
              time: t.time,
              now: now,
              isNext: t.moment == next.moment,
              status: _todayPrayerStatus[t.moment.name],
              onCheckinTap: isExcused
                  ? null
                  : () => _showPrayerCheckinSheet(t.moment, t.time),
              onDetailTap: t.moment.isPrayer
                  ? () => showPrayerDetailBottomSheet(
                      context,
                      ref,
                      widget.prefs,
                      t.moment,
                      t.time,
                      dayTimes,
                    )
                  : null,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
            child: Row(
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 14,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.65),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    isExcused
                        ? 'اضغط على اسم الصلاة لضبط الأذان أو الإقامة'
                        : 'اضغط الدائرة الصغيرة لتسجيل الصلاة · واضغط الصف لضبط الأذان',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.72),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ٤. قسم السنن الرواتب والنوافل القابل للطي (يتوقف أثناء العذر الشرعي)
          if (!isExcused) ...[
            SunnahAndNawafilSection(
              dayTimes: recordDayTimes,
              prefs: widget.prefs,
            ),
            const SizedBox(height: 14),
          ],

          // ٥. بطاقة الدخول لسجل الالتزام والإحصائيات
          StaggeredEntrance(
            index: 2,
            child: _buildAnalyticsCard(context, isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildAnalyticsCard(BuildContext context, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.lineDark : AppColors.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PrayerAnalyticsScreen()),
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.goldDeep.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.bar_chart_rounded,
                    color: AppColors.goldDeep,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'سجل الالتزام وإحصائيات الصلوات',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'متابعة نسبة التزامك الأسبوعية والشهرية بالصلوات الخمس والسنن',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white60 : AppColors.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: Colors.grey,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CleanPrayerRow extends StatelessWidget {
  const _CleanPrayerRow({
    super.key,
    required this.moment,
    required this.time,
    required this.now,
    required this.isNext,
    this.status,
    this.onCheckinTap,
    this.onDetailTap,
  });

  final PrayerMoment moment;
  final DateTime time;
  final DateTime now;
  final bool isNext;
  final String? status;
  final VoidCallback? onCheckinTap;
  final VoidCallback? onDetailTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isSpecialNonPrayer = !moment.isPrayer;
    final statusDef = status != null
        ? _kPrayerStatuses.firstWhere(
            (s) => s.key == status,
            orElse: () => _kPrayerStatuses[2],
          )
        : null;

    // تنسيق بطاقة بوابة الصلاة — شريط رشيق وأنيق ومضغوط
    return Container(
      margin: EdgeInsets.symmetric(vertical: isNext ? 3 : 2),
      decoration: BoxDecoration(
        color: isNext
            ? (isDark ? const Color(0xFF143029) : const Color(0xFFEEF8F3))
            : (isDark ? AppColors.surfaceDark : Colors.white),
        gradient: isNext
            ? LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: isDark
                    ? const [Color(0xFF163C33), Color(0xFF122E27)]
                    : const [Color(0xFFF2FBF6), Color(0xFFE5F5EC)],
              )
            : null,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isNext
              ? const Color(0xFFD4AF67)
              : (isDark ? AppColors.lineDark : AppColors.line).withValues(
                  alpha: 0.65,
                ),
          width: isNext ? 1.6 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: isNext
                ? const Color(
                    0xFF1B8A72,
                  ).withValues(alpha: isDark ? 0.35 : 0.16)
                : Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: isNext ? 8 : 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onDetailTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              children: [
                // ١. أيقونة الصلاة داخل إطار إسلامي دائري مذهب رشيق
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: isNext
                        ? const Color(0xFF1B8A72).withValues(alpha: 0.22)
                        : (isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : const Color(0xFFF2F4F7)),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isNext
                          ? const Color(0xFFD4AF67).withValues(alpha: 0.75)
                          : Colors.transparent,
                      width: 1.0,
                    ),
                  ),
                  child: Icon(
                    prayerMomentIcon(moment),
                    size: 16,
                    color: isNext
                        ? (isDark
                              ? const Color(0xFFF9E4B7)
                              : const Color(0xFF1B8A72))
                        : onSurface.withValues(alpha: 0.75),
                  ),
                ),
                const SizedBox(width: 10),

                // ٢. اسم الصلاة ورابط الإعدادات وشارة القادمة
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Text(
                            moment.nameAr,
                            style: TextStyle(
                              color: isSpecialNonPrayer
                                  ? onSurface.withValues(alpha: 0.75)
                                  : (isNext && !isDark
                                        ? const Color(0xFF0F4D40)
                                        : onSurface),
                              fontWeight: isNext
                                  ? FontWeight.w900
                                  : FontWeight.w700,
                              fontSize: isNext ? 15 : 14,
                            ),
                          ),
                          if (isNext) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1B8A72),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: const Color(
                                    0xFFD4AF67,
                                  ).withValues(alpha: 0.5),
                                  width: 0.8,
                                ),
                              ),
                              child: const Text(
                                'الصلاة القادمة',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (moment == PrayerMoment.sunrise) ...[
                        const SizedBox(height: 1),
                        Text(
                          'وقت الشروق والإشراق',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: onSurface.withValues(alpha: 0.48),
                          ),
                        ),
                      ] else if (moment.isPrayer && time.isAfter(now)) ...[
                        const SizedBox(height: 2),
                        Builder(
                          builder: (_) {
                            final diff = time.difference(now);
                            final h = diff.inHours;
                            final m = diff.inMinutes % 60;
                            final remLabel = h > 0 && m > 0
                                ? 'متبقي ${toArabicDigits(h)} س و${toArabicDigits(m)} د'
                                : h > 0
                                ? 'متبقي ${toArabicDigits(h)} ساعة'
                                : 'متبقي ${toArabicDigits(m)} دقيقة';
                            return Text(
                              remLabel,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: isNext
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: isNext
                                    ? (isDark
                                          ? AppColors.greenOnDark
                                          : AppColors.green)
                                    : onSurface.withValues(alpha: 0.52),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),

                // ٣. وقت الصلاة + دائرة تسجيل صغيرة وواضحة
                Text(
                  formatPrayerTime12h(time),
                  style: TextStyle(
                    color: isNext
                        ? (isDark
                              ? const Color(0xFFF9E4B7)
                              : const Color(0xFF135B4C))
                        : onSurface,
                    fontSize: isNext ? 15 : 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (moment.isPrayer && onCheckinTap != null) ...[
                  const SizedBox(width: 10),
                  Tooltip(
                    message: statusDef?.label ?? 'تسجيل أداء الصلاة',
                    child: InkWell(
                      onTap: onCheckinTap,
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: statusDef != null
                              ? statusDef.color.withValues(alpha: 0.16)
                              : Colors.transparent,
                          border: Border.all(
                            color: statusDef?.color ??
                                (now.isBefore(time)
                                    ? onSurface.withValues(alpha: 0.2)
                                    : onSurface.withValues(alpha: 0.4)),
                            width: statusDef != null ? 1.5 : 1.2,
                          ),
                        ),
                        child: Icon(
                          statusDef != null
                              ? statusDef.icon
                              : Icons.check_rounded,
                          size: 14,
                          color: statusDef?.color ??
                              onSurface.withValues(alpha: 0.22),
                        ),
                      ),
                    ),
                  ),
                ] else if (moment.isPrayer && statusDef != null) ...[
                  const SizedBox(width: 8),
                  Tooltip(
                    message: statusDef.label,
                    child: Icon(
                      statusDef.icon,
                      size: 16,
                      color: statusDef.color,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AdhanPermissionWarningBanner extends StatelessWidget {
  const _AdhanPermissionWarningBanner({
    required this.notifsGranted,
    required this.exactAlarmsGranted,
    required this.onFix,
  });

  final bool notifsGranted;
  final bool exactAlarmsGranted;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final title = !notifsGranted
        ? 'إذن الإشعارات غير مفعّل للأذان'
        : 'إذن المنبهات الدقيقة غير مفعّل';
    final subtitle = !notifsGranted
        ? 'لن تصل إشعارات الأذان أو الصوت في وقت الصلاة ما لم يُمنح إذن الإشعارات.'
        : 'تفعيل "التنبيهات والتذكيرات" (Exact Alarms) ضروري ليصل الأذان في وقته بالثانية ولا يتأخر بالخلفية.';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFE65100).withValues(alpha: isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFE65100).withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: Color(0xFFE65100),
            size: 24,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? const Color(0xFFFFB74D) : const Color(0xFFBF360C),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.4,
                    color: onSurface.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE65100),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: onFix,
            child: const Text(
              'تفعيل',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExcusedModePrayerBanner extends StatelessWidget {
  const _ExcusedModePrayerBanner({required this.onDisable});
  final VoidCallback onDisable;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.spa_rounded, color: accent, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'وضع العذر الشرعي مفعّل',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: onSurface,
                  ),
                ),
              ),
              TextButton(
                onPressed: onDisable,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: accent,
                ),
                child: const Text(
                  'إنهاء الوضع',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'تم إيقاف مطالبة وتنبيهات الصلوات والصيام مؤقتاً، وسلاسل التزامك محفوظة ولن تنقطع بإذن الله. تبقى الأذكار والتسبيح والدروس متاحة لكِ كالمعتاد.',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.5,
              color: onSurface.withValues(alpha: 0.78),
            ),
          ),
        ],
      ),
    );
  }
}
