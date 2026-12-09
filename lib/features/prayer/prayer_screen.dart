import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/user/location_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_repository.dart' show UserCategories;
import '../../core/navigation/bottom_dock_padding_provider.dart';
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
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
    ref.watch(cityNameBackfillProvider);
    final prefs = ref.watch(locationPrefsProvider);
    final notifPrefs = ref.watch(adhanNotificationPrefsProvider);

    _maybeShowCalculationMethodDialog(prefs);

    return Scaffold(
      appBar: AppBar(
        title: const Text('مواقيت الصلاة'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.battery_alert_rounded),
            tooltip: 'ضمان دقة الأذان (إعدادات البطارية)',
            onPressed: () => showBatteryOptimizationDialog(context),
          ),
          IconButton(
            icon: const Icon(Icons.bar_chart_rounded),
            tooltip: 'سجل الالتزام والإحصائيات',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PrayerAnalyticsScreen()),
            ),
          ),
          IconButton(
            icon: Icon(
              notifPrefs.masterEnabled
                  ? Icons.notifications_active_outlined
                  : Icons.notifications_off_outlined,
            ),
            tooltip: notifPrefs.masterEnabled
                ? 'إشعارات الأذان مفعّلة'
                : 'إشعارات الأذان معطّلة',
            onPressed: () =>
                _toggleNotifications(context, ref, prefs, notifPrefs),
          ),
          IconButton(
            key: qiblaButtonKey,
            icon: const Icon(Icons.explore_outlined),
            tooltip: 'القبلة',
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const QiblaScreen())),
          ),
        ],
      ),
      body: prefs.hasLocation
          ? _TimesView(prefs: prefs)
          : const _LocationPrompt(),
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

String _todayKey() {
  final now = DateTime.now();
  final y = now.year.toString().padLeft(4, '0');
  final m = now.month.toString().padLeft(2, '0');
  final d = now.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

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
      final today = _todayKey();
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
        setState(() => _todayPrayerStatus = statusMap);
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

    final today = _todayKey();
    final currentStatus = _todayPrayerStatus[moment.name];
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: isDark
          ? const Color(0xFF1E232B)
          : const Color(0xFFFAF7F2),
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
                          : (isDark ? const Color(0xFF252B35) : Colors.white),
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
      await ref.read(userPrefsProvider).bumpCategoryStreakIfNewDay(category);
      ref.read(categoryStreakVersionProvider.notifier).bump();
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
    final dayTimes = computeDayTimes(
      lat: widget.prefs.lat!,
      lon: widget.prefs.lon!,
      date: now,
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
          // ١. البطاقة العلوية الموحدة للصلاة القادمة والشروق والضحى
          PrayerCountdownCard(
            lat: widget.prefs.lat!,
            lon: widget.prefs.lon!,
            methodKey: widget.prefs.calculationMethod,
          ),
          if (!_notifsGranted || !_exactAlarmsGranted) ...[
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

          // ٢. عنوان القائمة الهادئ
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'الصلوات الخمس اليوم:',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white70 : AppColors.inkSoft,
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => showPrayerLocationOptionsSheet(
                    context,
                    ref,
                    widget.prefs,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: themeAccent(context),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          widget.prefs.cityName?.isNotEmpty == true
                              ? widget.prefs.cityName!
                              : 'تحديد الموقع',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: themeAccent(context),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: themeAccent(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),

          // ٣. قائمة الصلوات الخمس فقط (نقل الشروق والضحى للأعلى لتخفيف الطول)
          for (final t in fivePrayers)
            _CleanPrayerRow(
              key: t.moment == firstPrayerMoment ? firstPrayerRowKey : null,
              moment: t.moment,
              time: t.time,
              now: now,
              isNext: t.moment == next.moment,
              status: _todayPrayerStatus[t.moment.name],
              onCheckinTap: null,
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
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 10),
            child: Row(
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 14,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.55),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'لضبط صوت الأذان والتنبيهات أو الإقامة، اضغط على اسم الصلاة أعلاه',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.58),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ٣-ب. شريط تسجيل الصلوات الخمس المستقل والمريح بصرياً
          _DailyFivePrayerTracker(
            dayTimes: dayTimes,
            now: now,
            statusMap: _todayPrayerStatus,
            onTapPrayer: (m, t) => _showPrayerCheckinSheet(m, t),
          ),
          const SizedBox(height: 12),

          // ٤. قسم السنن الرواتب والنوافل القابل للطي
          SunnahAndNawafilSection(dayTimes: dayTimes, prefs: widget.prefs),
          const SizedBox(height: 14),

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
            : (isDark ? const Color(0xFF141D28) : Colors.white),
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

                // ٣. وقت الصلاة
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
                if (moment.isPrayer && statusDef != null) ...[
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

/// شريط تسجيل الصلوات الخمس بتصميم مريح ومنفصل عن قائمة المواقيت.
class _DailyFivePrayerTracker extends StatelessWidget {
  const _DailyFivePrayerTracker({
    required this.dayTimes,
    required this.now,
    required this.statusMap,
    required this.onTapPrayer,
  });

  final List<PrayerMomentTime> dayTimes;
  final DateTime now;
  final Map<String, String> statusMap;
  final void Function(PrayerMoment moment, DateTime time) onTapPrayer;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final prayers = dayTimes.where((t) => t.moment.isPrayer).toList();
    final recordedCount = prayers
        .where((p) =>
            statusMap[p.moment.name] != null &&
            statusMap[p.moment.name] != 'missed')
        .length;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.task_alt_rounded,
                size: 18,
                color: isDark ? AppColors.greenOnDark : AppColors.green,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'تسجيل الصلوات الخمس اليوم',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: onSurface,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (isDark ? AppColors.greenOnDark : AppColors.green)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${toArabicDigits(recordedCount)} / ٥',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? AppColors.greenOnDark : AppColors.green,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < prayers.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final p = prayers[i];
                      final stKey = statusMap[p.moment.name];
                      final stDef = stKey != null
                          ? _kPrayerStatuses.where((s) => s.key == stKey).firstOrNull
                          : null;
                      final isLocked = stDef == null && now.isBefore(p.time);
                      final color = stDef?.color ??
                          (isLocked
                              ? onSurface.withValues(alpha: 0.3)
                              : onSurface.withValues(alpha: 0.65));

                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => onTapPrayer(p.moment, p.time),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                            vertical: 8,
                            horizontal: 4,
                          ),
                          decoration: BoxDecoration(
                            color: stDef != null
                                ? stDef.color.withValues(alpha: 0.16)
                                : AppCard.surface(context),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: stDef != null
                                  ? stDef.color.withValues(alpha: 0.55)
                                  : AppCard.border(context),
                              width: stDef != null ? 1.3 : 1.0,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                stDef?.icon ??
                                    (isLocked
                                        ? Icons.lock_clock_outlined
                                        : Icons.radio_button_unchecked_rounded),
                                size: 18,
                                color: color,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                p.moment.nameAr,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: stDef != null
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: stDef != null
                                      ? color
                                      : (isLocked
                                            ? onSurface.withValues(alpha: 0.4)
                                            : onSurface),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ],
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
