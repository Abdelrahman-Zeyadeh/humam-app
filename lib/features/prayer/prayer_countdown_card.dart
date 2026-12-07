import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/location_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/text/time_format.dart';
import '../notifications/adhan_notification_prefs.dart';
import 'prayer_location_controller.dart' show rescheduleAdhanNotifications;
import 'prayer_times_service.dart';

/// نبضة كل ثانية لعدّاد الصلاة القادمة — مشتركة بين شاشة الصلاة والداشبورد.
final prayerTickProvider = StreamProvider<DateTime>((ref) {
  return Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now());
});

/// بطاقة الصلاة المعمارية الموحدة (مستلهمة من هدوء «منار» بلمسة أندلسية ذهبية)
/// تُستخدم في الشاشة الرئيسية وشاشة مواقيت الصلاة بنفس الاتزان والتناسق.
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

    String fmtShort(DateTime t) {
      final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
      final min = t.minute.toString().padLeft(2, '0');
      return '${toArabicDigits(h12)}:${toArabicDigits(min)}';
    }

    String fmtPeriod(DateTime t) => t.hour >= 12 ? 'م' : 'ص';

    final content = Stack(
      children: [
        // زخرفة قوس محراب أندلسي مفصّص داخل البطاقة
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 118,
          child: IgnorePointer(
            child: CustomPaint(
              painter: _AndalusiCardArchPainter(
                color: goldColor.withValues(alpha: isDark ? 0.22 : 0.24),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. الصف العلوي: شارة الصلاة القادمة + الموقع + كتم الأذان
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
                        Icon(
                          inIqamahWindow
                              ? Icons.mosque_rounded
                              : Icons.auto_awesome_rounded,
                          size: 13.5,
                          color: goldDeepColor,
                        ),
                        const SizedBox(width: 6),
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
              const SizedBox(height: 14),

              // 2. الوسط المحوري: العدّاد الحي الواضح والمريح بصرياً
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          countdownStr,
                          style: TextStyle(
                            fontSize: 28,
                            height: 1.05,
                            fontWeight: FontWeight.w900,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF102A23),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 4),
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
                  // عمود الشروق والضحى بمقاس واضح ومرتب داخل البطاقة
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
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progressRatio,
                  minHeight: 3.5,
                  backgroundColor: isDark
                      ? Colors.white.withValues(alpha: 0.09)
                      : const Color(0xFFE7DCB9),
                  valueColor: AlwaysStoppedAnimation(goldColor),
                ),
              ),
              const SizedBox(height: 11),

              // 3. شريط الصلوات الخمس الأنيق بإطارات ذهبية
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
                            duration: const Duration(milliseconds: 220),
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isNext
                                  ? greenColor.withValues(
                                      alpha: isDark ? 0.25 : 0.14,
                                    )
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
                                width: isNext ? 1.4 : 0.85,
                              ),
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
        gradient: isDark
            ? const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF142C24), Color(0xFF0D1E19)],
              )
            : const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFFFFFDF7), Color(0xFFF6ECD6)],
              ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: goldColor.withValues(alpha: isDark ? 0.42 : 0.55),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : goldColor)
                .withValues(alpha: isDark ? 0.30 : 0.11),
            blurRadius: 14,
            offset: const Offset(0, 4),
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

    // حساب الثلث الأخير من الليل بدقة فلكية إسلامية عابرة لمنتصف الليل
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

/// قوس أندلسي رقيق بزخرفة هندسية خفيفة أعلى بطاقة الصلاة
class _AndalusiCardArchPainter extends CustomPainter {
  const _AndalusiCardArchPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final archPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    final arch = Path()
      ..moveTo(w * 0.04, h * 0.92)
      ..cubicTo(w * 0.14, h * 0.30, w * 0.34, h * 0.12, w * 0.5, h * 0.08)
      ..cubicTo(w * 0.66, h * 0.12, w * 0.86, h * 0.30, w * 0.96, h * 0.92);
    canvas.drawPath(arch, archPaint);

    // قوس داخلي موازٍ
    final inner = Path()
      ..moveTo(w * 0.10, h * 0.95)
      ..cubicTo(w * 0.18, h * 0.38, w * 0.36, h * 0.22, w * 0.5, h * 0.18)
      ..cubicTo(w * 0.64, h * 0.22, w * 0.82, h * 0.38, w * 0.90, h * 0.95);
    canvas.drawPath(
      inner,
      Paint()
        ..color = color.withValues(alpha: color.a * 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );

    // نجمة ثمانية صغيرة عند قمة القوس
    final cx = w * 0.5;
    final cy = h * 0.13;
    const r = 7.5;
    final starPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    canvas.drawRect(
      Rect.fromCenter(center: Offset(cx, cy), width: r * 1.4, height: r * 1.4),
      starPaint,
    );
    final diamond = Path()
      ..moveTo(cx, cy - r)
      ..lineTo(cx + r, cy)
      ..lineTo(cx, cy + r)
      ..lineTo(cx - r, cy)
      ..close();
    canvas.drawPath(diamond, starPaint);
  }

  @override
  bool shouldRepaint(covariant _AndalusiCardArchPainter oldDelegate) =>
      oldDelegate.color != color;
}
