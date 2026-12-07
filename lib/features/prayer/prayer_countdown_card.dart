import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/location_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/text/time_format.dart';
import '../home/widgets/celestial_sun_orbit_arc.dart';
import '../notifications/adhan_notification_prefs.dart';
import 'prayer_location_controller.dart' show rescheduleAdhanNotifications;
import 'prayer_times_service.dart';

/// نبضة كل ثانية لعدّاد الصلاة القادمة — مشتركة بين شاشة الصلاة والداشبورد.
final prayerTickProvider = StreamProvider<DateTime>((ref) {
  return Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now());
});

/// بطاقة الصلاة المعمارية الحيّة — تتغيّر أجواؤها اللونية بلطف حسب وقت اليوم
/// (فجر، ضحى، ظهر، عصْر، غروب، ليل) مع مدار فلكي للشمس والهلال ونبض حي للعدّاد.
class PrayerCountdownCard extends ConsumerWidget {
  const PrayerCountdownCard({
    super.key,
    required this.lat,
    required this.lon,
    required this.methodKey,
    this.onTap,
    this.footer,
    this.showChecklistLink = false,
    this.compactHorizontal = false,
  });

  final double lat;
  final double lon;
  final String methodKey;

  /// إظهار زر السجل (متوافق مع الاستدعاءات القائمة)
  final bool showChecklistLink;
  final bool compactHorizontal;
  final VoidCallback? onTap;
  final Widget? footer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(accentColorVersionProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    final locPrefs = ref.watch(locationPrefsProvider);
    final adhanPrefs = ref.watch(adhanNotificationPrefsProvider);
    final now = ref.watch(prayerTickProvider).value ?? DateTime.now();

    final dayTimes = computeDayTimes(
      lat: lat,
      lon: lon,
      date: now,
      methodKey: methodKey,
    );

    PrayerMomentTime? recentPrayer;
    for (final t in dayTimes.where((t) => t.moment.isPrayer)) {
      final off = userPrefs.prayerOffsetFor(t.moment.name);
      final adjTime = t.time.add(Duration(minutes: off));
      if (!adjTime.isAfter(now)) {
        recentPrayer = PrayerMomentTime(t.moment, adjTime);
      }
    }

    if (recentPrayer == null) {
      final yesterday = computeDayTimes(
        lat: lat,
        lon: lon,
        date: now.subtract(const Duration(days: 1)),
        methodKey: methodKey,
      );
      final lastYesterday = yesterday.lastWhere((t) => t.moment.isPrayer);
      final off = userPrefs.prayerOffsetFor(lastYesterday.moment.name);
      recentPrayer = PrayerMomentTime(
        lastYesterday.moment,
        lastYesterday.time.add(Duration(minutes: off)),
      );
    }

    final int iqamahMinutes = userPrefs.iqamahMinutesFor(
      recentPrayer.moment.name,
    );
    final DateTime iqamahTarget = recentPrayer.time.add(
      Duration(minutes: iqamahMinutes),
    );
    final bool inIqamahWindow = now.isBefore(iqamahTarget);

    PrayerMomentTime? next;
    for (final t in dayTimes.where((t) => t.moment.isPrayer)) {
      final off = userPrefs.prayerOffsetFor(t.moment.name);
      final adjTime = t.time.add(Duration(minutes: off));
      if (adjTime.isAfter(now)) {
        next = PrayerMomentTime(t.moment, adjTime);
        break;
      }
    }
    if (next == null) {
      final tomorrow = computeDayTimes(
        lat: lat,
        lon: lon,
        date: now.add(const Duration(days: 1)),
        methodKey: methodKey,
      );
      final firstTomorrow = tomorrow.firstWhere((t) => t.moment.isPrayer);
      final off = userPrefs.prayerOffsetFor(firstTomorrow.moment.name);
      next = PrayerMomentTime(
        firstTomorrow.moment,
        firstTomorrow.time.add(Duration(minutes: off)),
      );
    }

    final adjustedDayTimes = [
      for (final t in dayTimes)
        PrayerMomentTime(
          t.moment,
          t.time.add(
            Duration(minutes: userPrefs.prayerOffsetFor(t.moment.name)),
          ),
        ),
    ];

    final statusBadge = _computeTimeStatusBadge(now, adjustedDayTimes);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final atmosphere = _atmosphereFor(
      now: now,
      dayTimes: adjustedDayTimes,
      isDark: isDark,
    );

    return _buildManarAndalusiCard(
      context: context,
      ref: ref,
      isDark: isDark,
      now: now,
      next: next,
      recentPrayer: recentPrayer,
      inIqamahWindow: inIqamahWindow,
      iqamahTarget: iqamahTarget,
      adjustedDayTimes: adjustedDayTimes,
      adhanPrefs: adhanPrefs,
      locPrefs: locPrefs,
      statusBadge: statusBadge,
      atmosphere: atmosphere,
    );
  }

  Widget _buildManarAndalusiCard({
    required BuildContext context,
    required WidgetRef ref,
    required bool isDark,
    required DateTime now,
    required PrayerMomentTime next,
    required PrayerMomentTime recentPrayer,
    required bool inIqamahWindow,
    required DateTime iqamahTarget,
    required List<PrayerMomentTime> adjustedDayTimes,
    required dynamic adhanPrefs,
    required LocationPrefs locPrefs,
    required ({String text, Color color, IconData icon})? statusBadge,
    required _SkyAtmosphere atmosphere,
  }) {
    final target = inIqamahWindow ? iqamahTarget : next.time;
    final diff = target.difference(now);
    final pos = diff.isNegative ? Duration.zero : diff;
    final hh = pos.inHours.toString().padLeft(2, '0');
    final mm = (pos.inMinutes % 60).toString().padLeft(2, '0');
    final ss = (pos.inSeconds % 60).toString().padLeft(2, '0');
    final countdownStr = pos.inHours > 0
        ? '${toArabicDigits(hh)}:${toArabicDigits(mm)}:${toArabicDigits(ss)}'
        : '${toArabicDigits(mm)}:${toArabicDigits(ss)}';

    final fivePrayers = adjustedDayTimes
        .where((t) => t.moment.isPrayer)
        .toList();
    final sunriseTime = adjustedDayTimes
        .where((t) => t.moment == PrayerMoment.sunrise)
        .firstOrNull
        ?.time;
    final duhaStartTime = sunriseTime?.add(const Duration(minutes: 15));

    final cityLabel = locPrefs.cityName?.trim().isNotEmpty == true
        ? locPrefs.cityName!
        : 'موقعي';
    final goldColor =
        isDark ? const Color(0xFFD8B96A) : const Color(0xFFB5892E);
    final goldDeepColor =
        isDark ? const Color(0xFFE6CA83) : const Color(0xFF8C6518);
    final greenColor =
        isDark ? const Color(0xFF55CBAA) : const Color(0xFF135B4C);
    final totalSpan = target.difference(recentPrayer.time).inSeconds;
    final elapsedSpan = now.difference(recentPrayer.time).inSeconds;
    final progressRatio = totalSpan > 0
        ? (elapsedSpan / totalSpan).clamp(0.0, 1.0)
        : 0.0;

    final orbitProgress = next.time.difference(recentPrayer.time).inSeconds > 0
        ? (now.difference(recentPrayer.time).inSeconds /
                  next.time.difference(recentPrayer.time).inSeconds)
              .clamp(0.0, 1.0)
        : 0.0;

    String fmtShort(DateTime t) {
      final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
      final min = t.minute.toString().padLeft(2, '0');
      return '${toArabicDigits(h12)}:${toArabicDigits(min)}';
    }

    String fmtPeriod(DateTime t) => t.hour >= 12 ? 'م' : 'ص';

    final pulseTarget = now.second.isEven ? 1.0 : 0.0;

    final content = Stack(
      children: [
        // هالة سماوية ناعمة حسب وقت اليوم
        Positioned(
          top: -34,
          left: -20,
          child: IgnorePointer(
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: pulseTarget),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeInOut,
              builder: (_, val, _) {
                final glowAlpha = (isDark ? 0.16 : 0.14) + (val * 0.06);
                return Container(
                  width: 170,
                  height: 170,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        atmosphere.ambientGlow.withValues(alpha: glowAlpha),
                        Colors.transparent,
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        // زخرفة قوس محراب أندلسي رقيق + نجوم واقعية هادئة ليلاً
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 124,
          child: IgnorePointer(
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: pulseTarget),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeInOut,
              builder: (_, val, _) => CustomPaint(
                painter: _AndalusiCardArchPainter(
                  color: goldColor.withValues(alpha: isDark ? 0.22 : 0.24),
                  isNight: atmosphere.isNight,
                  twinkle: val,
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. الصف العلوي: شارة الصلاة القادمة بنبض حي + الموقع + كتم الأذان
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1F3830)
                          : const Color(0xFFF3E9D2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: goldColor.withValues(alpha: 0.48),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(end: pulseTarget),
                          duration: const Duration(milliseconds: 900),
                          curve: Curves.easeInOut,
                          builder: (_, val, _) {
                            final scale = 0.85 + (val * 0.3);
                            final dotColor = inIqamahWindow
                                ? const Color(0xFF10B981)
                                : goldDeepColor;
                            return Transform.scale(
                              scale: scale,
                              child: Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: dotColor,
                                  boxShadow: [
                                    BoxShadow(
                                      color: dotColor.withValues(alpha: 0.55),
                                      blurRadius: 5,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 7),
                        Text(
                          inIqamahWindow
                              ? 'إقامة ${recentPrayer.moment.nameAr}'
                              : 'الصلاة القادمة · ${next.moment.nameAr}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: goldDeepColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 13,
                          color: goldDeepColor,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            cityLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: (isDark
                                      ? Colors.white
                                      : const Color(0xFF3E3524))
                                  .withValues(alpha: 0.72),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Material(
                    color: goldColor.withValues(alpha: isDark ? 0.16 : 0.14),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () async {
                        HapticFeedback.mediumImpact();
                        final current = adhanPrefs.masterEnabled;
                        await adhanPrefs.setMasterEnabled(!current);
                        if (locPrefs.hasLocation) {
                          await rescheduleAdhanNotifications(ref, locPrefs);
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).hideCurrentSnackBar();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                !current
                                    ? 'تم تفعيل إشعارات الأذان لكافة الصلوات'
                                    : 'تم كتم إشعارات الأذان مؤقتاً',
                              ),
                              duration: const Duration(seconds: 2),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(7),
                        child: Icon(
                          adhanPrefs.masterEnabled
                              ? Icons.notifications_active_rounded
                              : Icons.notifications_off_rounded,
                          size: 17,
                          color: adhanPrefs.masterEnabled
                              ? goldDeepColor
                              : (isDark ? Colors.white38 : Colors.black38),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 2. الوسط المحوري: العدّاد الحي + المدار الفلكي + الشروق والضحى
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Flexible(
                              child: Text(
                                countdownStr,
                                style: TextStyle(
                                  fontSize: 30,
                                  height: 1.02,
                                  fontWeight: FontWeight.w900,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF102A23),
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: CelestialSunOrbitArc(
                                progress: orbitProgress,
                                isNight: atmosphere.isNight,
                                size: 46,
                                trackColor: goldColor.withValues(alpha: 0.25),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          inIqamahWindow
                              ? 'متبقي على إقامة ${recentPrayer.moment.nameAr}'
                              : 'متبقي على أذان ${next.moment.nameAr} (${fmtShort(next.time)} ${fmtPeriod(next.time)})',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: greenColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (sunriseTime != null && duhaStartTime != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: goldColor.withValues(
                          alpha: isDark ? 0.12 : 0.09,
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: goldColor.withValues(
                            alpha: isDark ? 0.30 : 0.36,
                          ),
                          width: 0.95,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.wb_twilight_rounded,
                                size: 13.5,
                                color: goldDeepColor,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'الشروق  ${fmtShort(sunriseTime)}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.90)
                                      : const Color(0xFF4A3B20),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.wb_sunny_outlined,
                                size: 13.5,
                                color: goldDeepColor,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'الضحى   ${fmtShort(duhaStartTime)}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.90)
                                      : const Color(0xFF4A3B20),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),

              if (statusBadge != null) ...[
                const SizedBox(height: 9),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusBadge.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: statusBadge.color.withValues(alpha: 0.38),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          statusBadge.icon,
                          size: 13,
                          color: statusBadge.color,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            statusBadge.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: statusBadge.color,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 11),
              // شريط التقدّم المضيء بين الصلاتين بنقطة ذهبية حيّة
              _LuminousProgressTrack(
                progress: progressRatio,
                trackColor: isDark
                    ? Colors.white.withValues(alpha: 0.09)
                    : const Color(0xFFE7DCB9),
                fillStart: greenColor,
                fillEnd: goldColor,
                pulseValue: pulseTarget,
              ),
              const SizedBox(height: 11),

              // 3. شريط الصلوات الخمس الأنيق بإطارات ذهبية وإبراز حي للصلاة القادمة
              Row(
                children: [
                  for (var i = 0; i < fivePrayers.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: Builder(
                        builder: (_) {
                          final item = fivePrayers[i];
                          final isNext = item.moment == next.moment;
                          final isPassed = !isNext && item.time.isBefore(now);
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 240),
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 3,
                            ),
                            decoration: BoxDecoration(
                              gradient: isNext
                                  ? LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: isDark
                                          ? [
                                              greenColor.withValues(alpha: 0.30),
                                              goldColor.withValues(alpha: 0.14),
                                            ]
                                          : [
                                              greenColor.withValues(alpha: 0.16),
                                              goldColor.withValues(alpha: 0.12),
                                            ],
                                    )
                                  : null,
                              color: isNext
                                  ? null
                                  : (isDark
                                        ? Colors.white.withValues(alpha: 0.045)
                                        : Colors.white.withValues(alpha: 0.80)),
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: isNext
                                    ? goldColor
                                    : goldColor.withValues(
                                        alpha: isDark ? 0.22 : 0.30,
                                      ),
                                width: isNext ? 1.5 : 0.85,
                              ),
                              boxShadow: isNext
                                  ? [
                                      BoxShadow(
                                        color: goldColor.withValues(
                                          alpha: isDark ? 0.22 : 0.18,
                                        ),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  item.moment.nameAr,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: isNext
                                        ? FontWeight.w900
                                        : FontWeight.w700,
                                    color: isNext
                                        ? greenColor
                                        : (isPassed
                                              ? (isDark
                                                    ? Colors.white38
                                                    : const Color(0xFF9C8D70))
                                              : (isDark
                                                    ? Colors.white70
                                                    : const Color(0xFF3E3524))),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    fmtShort(item.time),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isNext
                                          ? FontWeight.w900
                                          : FontWeight.w700,
                                      color: isNext
                                          ? (isDark
                                                ? Colors.white
                                                : const Color(0xFF0E4D40))
                                          : (isPassed
                                                ? (isDark
                                                      ? Colors.white38
                                                      : const Color(0xFF9C8D70))
                                                : (isDark
                                                      ? Colors.white.withValues(
                                                          alpha: 0.90,
                                                        )
                                                      : const Color(0xFF1E2D28))),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),

              if (footer != null) ...[
                const SizedBox(height: 11),
                Divider(
                  color: goldColor.withValues(alpha: 0.28),
                  height: 1,
                ),
                const SizedBox(height: 9),
                footer!,
              ],
            ],
          ),
        ),
      ],
    );

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: atmosphere.gradientColors,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: greenColor.withValues(alpha: isDark ? 0.42 : 0.34),
          width: 1.35,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : greenColor)
                .withValues(alpha: isDark ? 0.34 : 0.10),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: onTap == null
            ? content
            : InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: onTap,
                child: content,
              ),
      ),
    );
  }

  _SkyAtmosphere _atmosphereFor({
    required DateTime now,
    required List<PrayerMomentTime> dayTimes,
    required bool isDark,
  }) {
    DateTime? at(PrayerMoment m) =>
        dayTimes.where((t) => t.moment == m).firstOrNull?.time;
    final fajr = at(PrayerMoment.fajr);
    final sunrise = at(PrayerMoment.sunrise);
    final asr = at(PrayerMoment.asr);
    final maghrib = at(PrayerMoment.maghrib);
    final isha = at(PrayerMoment.isha);

    if (fajr == null ||
        sunrise == null ||
        asr == null ||
        maghrib == null ||
        isha == null) {
      return _SkyAtmosphere(
        isNight: isDark,
        gradientColors: isDark
            ? const [Color(0xFF102C24), Color(0xFF0A1D18)]
            : const [Color(0xFFFFFFFF), Color(0xFFEAF5F0)],
        ambientGlow: const Color(0xFF1B8A72),
      );
    }

    // ليل (العشاء -> الفجر)
    if (now.isBefore(fajr) || !now.isBefore(isha)) {
      return _SkyAtmosphere(
        isNight: true,
        gradientColors: isDark
            ? const [Color(0xFF0E252A), Color(0xFF08171B)]
            : const [Color(0xFFF6FAF8), Color(0xFFE5F0EB)],
        ambientGlow: isDark
            ? const Color(0xFF56D4AD)
            : const Color(0xFF135B4C),
      );
    }

    // فجر وشروق (الفجر -> الشروق)
    if (now.isBefore(sunrise)) {
      return _SkyAtmosphere(
        isNight: false,
        gradientColors: isDark
            ? const [Color(0xFF132E29), Color(0xFF0D201D)]
            : const [Color(0xFFFFFFFF), Color(0xFFEDF5F0)],
        ambientGlow: const Color(0xFF2F8F82),
      );
    }

    // عصر وغروب (العصر -> المغرب)
    if (!now.isBefore(asr) && now.isBefore(maghrib)) {
      return _SkyAtmosphere(
        isNight: false,
        gradientColors: isDark
            ? const [Color(0xFF152E25), Color(0xFF0E1F1A)]
            : const [Color(0xFFFCFDFB), Color(0xFFEBF5EE)],
        ambientGlow: const Color(0xFFD99B38),
      );
    }

    // شفق المغرب (المغرب -> العشاء)
    if (!now.isBefore(maghrib) && now.isBefore(isha)) {
      return _SkyAtmosphere(
        isNight: true,
        gradientColors: isDark
            ? const [Color(0xFF112926), Color(0xFF0A1B19)]
            : const [Color(0xFFF6FAF8), Color(0xFFE7F1EC)],
        ambientGlow: const Color(0xFF1B8A72),
      );
    }

    // نهار مشرق (الشروق -> العصر)
    return _SkyAtmosphere(
      isNight: false,
      gradientColors: isDark
          ? const [Color(0xFF102E25), Color(0xFF0A1E18)]
          : const [Color(0xFFFFFFFF), Color(0xFFE9F4EE)],
      ambientGlow: const Color(0xFF1B8A72),
    );
  }

  ({String text, Color color, IconData icon})? _computeTimeStatusBadge(
    DateTime now,
    List<PrayerMomentTime> dayTimes,
  ) {
    final sunrise = dayTimes
        .where((t) => t.moment == PrayerMoment.sunrise)
        .firstOrNull
        ?.time;
    final dhuhr = dayTimes
        .where((t) => t.moment == PrayerMoment.dhuhr)
        .firstOrNull
        ?.time;
    final maghrib = dayTimes
        .where((t) => t.moment == PrayerMoment.maghrib)
        .firstOrNull
        ?.time;
    final fajr = dayTimes
        .where((t) => t.moment == PrayerMoment.fajr)
        .firstOrNull
        ?.time;

    if (sunrise == null || dhuhr == null || maghrib == null || fajr == null) {
      return null;
    }

    if (now.isAfter(sunrise) &&
        now.isBefore(sunrise.add(const Duration(minutes: 15)))) {
      return (
        text: 'وقت نهي وكراهة (عند الشروق)',
        color: const Color(0xFFEF4444),
        icon: Icons.remove_circle_outline,
      );
    }
    final istiwaaStart = dhuhr.subtract(const Duration(minutes: 15));
    if (now.isAfter(istiwaaStart) && now.isBefore(dhuhr)) {
      return (
        text: 'وقت نهي وكراهة (قبل الظهر - وقت الاستواء)',
        color: const Color(0xFFEF4444),
        icon: Icons.remove_circle_outline,
      );
    }
    final ghurubStart = maghrib.subtract(const Duration(minutes: 25));
    if (now.isAfter(ghurubStart) && now.isBefore(maghrib)) {
      return (
        text: 'وقت نهي وكراهة (عند صفار وغروب الشمس)',
        color: const Color(0xFFEF4444),
        icon: Icons.remove_circle_outline,
      );
    }

    final ishraqEnd = sunrise.add(const Duration(minutes: 20));
    if (now.isAfter(sunrise.add(const Duration(minutes: 15))) &&
        now.isBefore(ishraqEnd)) {
      return (
        text: 'وقت مستحب: صلاة الإشراق',
        color: const Color(0xFF10B981),
        icon: Icons.auto_awesome,
      );
    }
    if (now.isAfter(ishraqEnd) &&
        now.isBefore(dhuhr.subtract(const Duration(minutes: 15)))) {
      return (
        text: 'وقت مستحب: صلاة الضحى (صلاة الأوابين)',
        color: const Color(0xFF10B981),
        icon: Icons.wb_sunny_outlined,
      );
    }

    final DateTime targetFajr;
    final DateTime baseMaghrib;
    if (now.isBefore(fajr)) {
      targetFajr = fajr;
      baseMaghrib = maghrib.subtract(const Duration(days: 1));
    } else {
      targetFajr = fajr.add(const Duration(days: 1));
      baseMaghrib = maghrib;
    }
    final nightMinutes = targetFajr.difference(baseMaghrib).inMinutes;
    if (nightMinutes > 0) {
      final lastThirdStart = baseMaghrib.add(
        Duration(minutes: ((nightMinutes * 2) / 3).round()),
      );
      if (now.isAfter(lastThirdStart) && now.isBefore(targetFajr)) {
        return (
          text: 'وقت مستحب: الثلث الأخير من الليل وقيام الليل',
          color: const Color(0xFFF59E0B),
          icon: Icons.nightlight_outlined,
        );
      }
    }

    return null;
  }
}

class _SkyAtmosphere {
  const _SkyAtmosphere({
    required this.isNight,
    required this.gradientColors,
    required this.ambientGlow,
  });

  final bool isNight;
  final List<Color> gradientColors;
  final Color ambientGlow;
}

class _LuminousProgressTrack extends StatelessWidget {
  const _LuminousProgressTrack({
    required this.progress,
    required this.trackColor,
    required this.fillStart,
    required this.fillEnd,
    required this.pulseValue,
  });

  final double progress;
  final Color trackColor;
  final Color fillStart;
  final Color fillEnd;
  final double pulseValue;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.02, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final fillW = w * p;
        return SizedBox(
          height: 8,
          child: Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              Container(
                height: 4,
                decoration: BoxDecoration(
                  color: trackColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                width: fillW,
                height: 4,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [fillStart, fillEnd]),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              PositionedDirectional(
                start: (fillW - 4).clamp(0.0, (w - 8).clamp(0.0, w)),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: pulseValue),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeInOut,
                  builder: (_, val, _) {
                    return Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: fillEnd,
                        boxShadow: [
                          BoxShadow(
                            color: fillEnd.withValues(
                              alpha: 0.45 + val * 0.35,
                            ),
                            blurRadius: 6 + val * 3,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// قوس أندلسي رقيق مع نجوم سماوية طبيعية دقيقة (بدون نجوم مربّعة مصطنعة)
class _AndalusiCardArchPainter extends CustomPainter {
  const _AndalusiCardArchPainter({
    required this.color,
    required this.isNight,
    required this.twinkle,
  });

  final Color color;
  final bool isNight;
  final double twinkle;

  static const List<(double, double, double)> _cardStars = [
    (0.16, 0.22, 0.85),
    (0.27, 0.14, 0.65),
    (0.39, 0.26, 0.55),
    (0.62, 0.24, 0.60),
    (0.74, 0.15, 0.90),
    (0.84, 0.23, 0.70),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final archPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05
      ..strokeCap = StrokeCap.round;

    final arch = Path()
      ..moveTo(w * 0.04, h * 0.92)
      ..cubicTo(w * 0.14, h * 0.30, w * 0.34, h * 0.12, w * 0.5, h * 0.08)
      ..cubicTo(w * 0.66, h * 0.12, w * 0.86, h * 0.30, w * 0.96, h * 0.92);
    canvas.drawPath(arch, archPaint);

    final inner = Path()
      ..moveTo(w * 0.10, h * 0.95)
      ..cubicTo(w * 0.18, h * 0.38, w * 0.36, h * 0.22, w * 0.5, h * 0.18)
      ..cubicTo(w * 0.64, h * 0.22, w * 0.82, h * 0.38, w * 0.90, h * 0.95);
    canvas.drawPath(
      inner,
      Paint()
        ..color = color.withValues(alpha: color.a * 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75,
    );

    // تاج رقيق عند قمة القوس (هلال صغير متزن)
    final cx = w * 0.5;
    final cy = h * 0.125;
    canvas.drawCircle(
      Offset(cx, cy),
      2.2,
      Paint()..color = color.withValues(alpha: (color.a * 1.1).clamp(0.0, 1.0)),
    );

    // نجوم سماوية طبيعية دقيقة ليلاً فقط
    if (isNight) {
      for (var i = 0; i < _cardStars.length; i++) {
        final (xf, yf, r) = _cardStars[i];
        final phase = i.isEven ? twinkle : (1.0 - twinkle);
        final alpha = 0.18 + phase * 0.32;
        final pt = Offset(w * xf, h * yf);
        canvas.drawCircle(
          pt,
          r * 2.2,
          Paint()
            ..color = color.withValues(alpha: alpha * 0.25)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0),
        );
        canvas.drawCircle(
          pt,
          r,
          Paint()..color = color.withValues(alpha: alpha),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AndalusiCardArchPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.isNight != isNight ||
      oldDelegate.twinkle != twinkle;
}
