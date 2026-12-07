import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/location_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../notifications/adhan_notification_prefs.dart';
import 'prayer_location_controller.dart' show rescheduleAdhanNotifications;
import 'prayer_times_service.dart';
import '../../core/text/time_format.dart';

/// ظ†ط¨ط¶ط© ظƒظ„ ط«ط§ظ†ظٹط© ظ„ط¹ط¯ظ‘ط§ط¯ ط§ظ„طµظ„ط§ط© ط§ظ„ظ‚ط§ط¯ظ…ط© â€” ظ…ط´طھط±ظƒط© ط¨ظٹظ† ط´ط§ط´ط© ط§ظ„طµظ„ط§ط© ظˆط§ظ„ط¯ط§ط´ط¨ظˆط±ط¯.
final prayerTickProvider = StreamProvider<DateTime>((ref) {
  return Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now());
});
/// ط¨ط·ط§ظ‚ط© ط§ظ„طµظ„ط§ط© ط§ظ„ظ‚ط§ط¯ظ…ط© ظˆط§ظ„ط¥ظ‚ط§ظ…ط© â€” طھط¹ط±ط¶ ط§ظ„ظٹظˆظ… ظˆط§ظ„طھط§ط±ظٹط® ط§ظ„ظ‡ط¬ط±ظٹ ظˆط§ظ„ط¹ط¯ ط§ظ„طھظ†ط§ط²ظ„ظٹ
/// ط§ظ„ظ…ط¨ط§ط´ط± ظ…ط¹ ط­ط±ظƒط© ط§ظ„ظ…ط³ط§ط± ط§ظ„ظپظ„ظƒظٹ ظ„ظ„ط´ظ…ط³ ظˆط§ظ„ظ‚ظ…ط± ظˆطھظپط§ط¹ظ„ ظ…ط¨ط§ط´ط± ظ„ظ…ظˆط§ظ‚ظٹطھ ط§ظ„ظٹظˆظ….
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

  /// ط¥ط¸ظ‡ط§ط± ط²ط± "ط³ط¬ظ‘ظ„ طµظ„ظˆط§طھظƒ ظˆط¹ط¨ط§ط¯ط§طھظƒ"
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

    final activeMoment = inIqamahWindow ? recentPrayer.moment : next.moment;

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

    return _buildManarPrayerCard(
      context: context,
      ref: ref,
      isDark: isDark,
      now: now,
      next: next,
      recentPrayer: recentPrayer,
      inIqamahWindow: inIqamahWindow,
      iqamahTarget: iqamahTarget,
      activeMoment: activeMoment,
      adjustedDayTimes: adjustedDayTimes,
      adhanPrefs: adhanPrefs,
      locPrefs: locPrefs,
      statusBadge: statusBadge,
    );
  }

  /// ط§ظ„ط¨ط·ط§ظ‚ط© ط§ظ„ظ…ظˆط­ط¯ط© ط§ظ„ظ…ط³طھظ„ظ‡ظ…ط© ظ…ظ† ظ…ظ†ط§ط± â€” ظ…طھظˆط³ط·ط© ط§ظ„ط§ط±طھظپط§ط¹طŒ طھط¬ظ…ط¹ ط§ظ„ط¹ط¯ظ‘ط§ط¯ ط§ظ„ط­ظٹطŒ
  /// ط§ظ„ط´ط±ظˆظ‚ ظˆط§ظ„ط¶ط­ظ‰طŒ ظˆط´ط±ظٹط· ط§ظ„طµظ„ظˆط§طھ ط§ظ„ط®ظ…ط³ ط¨ظ„ظ…ط³ط© ط°ظ‡ط¨ظٹط© ط£ظ†ط¯ظ„ط³ظٹط© ط¯ط§ظپط¦ط©.
  Widget _buildManarPrayerCard({
    required BuildContext context,
    required WidgetRef ref,
    required bool isDark,
    required DateTime now,
    required PrayerMomentTime next,
    required PrayerMomentTime recentPrayer,
    required bool inIqamahWindow,
    required DateTime iqamahTarget,
    required PrayerMoment activeMoment,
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
        : 'ظ…ظˆظ‚ط¹ظٹ';
    final goldColor =
        isDark ? const Color(0xFFD8B96A) : const Color(0xFFB5892E);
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

    final content = Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. ط§ظ„طµظپ ط§ظ„ط¹ظ„ظˆظٹ: ط´ط§ط±ط© ط§ظ„طµظ„ط§ط© ط§ظ„ظ‚ط§ط¯ظ…ط© + ط§ظ„ظ…ط¯ظٹظ†ط© + ط²ط± ط¥ط´ط¹ط§ط±ط§طھ ط§ظ„ط£ط°ط§ظ†
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: goldColor.withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: goldColor.withValues(alpha: isDark ? 0.35 : 0.38),
                    width: 0.9,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      inIqamahWindow
                          ? Icons.mosque_rounded
                          : Icons.auto_awesome_rounded,
                      size: 13,
                      color: goldColor,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      inIqamahWindow
                          ? 'ط¥ظ‚ط§ظ…ط© ${recentPrayer.moment.nameAr}'
                          : 'ط§ظ„طµظ„ط§ط© ط§ظ„ظ‚ط§ط¯ظ…ط© â€¢ ${next.moment.nameAr}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: goldColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  cityLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: (isDark ? Colors.white : const Color(0xFF3E3524))
                        .withValues(alpha: 0.65),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Material(
                color: goldColor.withValues(alpha: isDark ? 0.14 : 0.11),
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
                                ? 'طھظ… طھظپط¹ظٹظ„ ط¥ط´ط¹ط§ط±ط§طھ ط§ظ„ط£ط°ط§ظ† ظ„ظƒط§ظپط© ط§ظ„طµظ„ظˆط§طھ'
                                : 'طھظ… ظƒطھظ… ط¥ط´ط¹ط§ط±ط§طھ ط§ظ„ط£ط°ط§ظ† ظ…ط¤ظ‚طھط§ظ‹',
                          ),
                          duration: const Duration(seconds: 2),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      adhanPrefs.masterEnabled
                          ? Icons.notifications_active_rounded
                          : Icons.notifications_off_rounded,
                      size: 16,
                      color: adhanPrefs.masterEnabled
                          ? goldColor
                          : (isDark ? Colors.white38 : Colors.black38),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 2. ط§ظ„ظ…ظ†طھطµظپ: ط§ظ„ط¹ط¯ظ‘ط§ط¯ ط§ظ„ط­ظٹ ط§ظ„ظƒط¨ظٹط± + ط§ظ„ط´ط±ظˆظ‚ ظˆط§ظ„ط¶ط­ظ‰ ط¨ط´ظƒظ„ ظ…ط±طھط¨ ظˆظ‡ط§ط¯ط¦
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
                        fontSize: 23,
                        height: 1.1,
                        fontWeight: FontWeight.w900,
                        color: isDark ? Colors.white : const Color(0xFF132B24),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      inIqamahWindow
                          ? 'ظ…طھط¨ظ‚ظٹ ط¹ظ„ظ‰ ط¥ظ‚ط§ظ…ط© ${recentPrayer.moment.nameAr}'
                          : 'ظ…طھط¨ظ‚ظٹ ط¹ظ„ظ‰ ط£ط°ط§ظ† ${next.moment.nameAr}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: greenColor,
                      ),
                    ),
                  ],
                ),
              ),
              if (sunriseTime != null && duhaStartTime != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: goldColor.withValues(alpha: isDark ? 0.10 : 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: goldColor.withValues(alpha: isDark ? 0.25 : 0.30),
                      width: 0.8,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.wb_twilight_rounded,
                            size: 12,
                            color: goldColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'ط§ظ„ط´ط±ظˆظ‚ ${fmtShort(sunriseTime)}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.88)
                                  : const Color(0xFF4A3B20),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.wb_sunny_outlined,
                            size: 12,
                            color: goldColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'ط§ظ„ط¶ط­ظ‰ ${fmtShort(duhaStartTime)}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.88)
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
            const SizedBox(height: 7),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: statusBadge.color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: statusBadge.color.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusBadge.icon, size: 12, color: statusBadge.color),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        statusBadge.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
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

          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progressRatio,
              minHeight: 3,
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE8DFC9),
              valueColor: AlwaysStoppedAnimation(goldColor),
            ),
          ),
          const SizedBox(height: 9),

          // 3. ط´ط±ظٹط· ط§ظ„طµظ„ظˆط§طھ ط§ظ„ط®ظ…ط³ ط§ظ„ط£ظپظ‚ظٹ ط¨ط¥ط·ط§ط± ط°ظ‡ط¨ظٹ ط¯ط§ظپط¦
          Row(
            children: [
              for (var i = 0; i < fivePrayers.length; i++) ...[
                if (i > 0) const SizedBox(width: 5),
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final item = fivePrayers[i];
                      final isNext = item.moment == next.moment;
                      final isPassed = !isNext && item.time.isBefore(now);
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        padding: const EdgeInsets.symmetric(
                          vertical: 6,
                          horizontal: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isNext
                              ? greenColor.withValues(
                                  alpha: isDark ? 0.22 : 0.13,
                                )
                              : (isDark
                                    ? Colors.white.withValues(alpha: 0.04)
                                    : Colors.white.withValues(alpha: 0.72)),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isNext
                                ? goldColor.withValues(alpha: 0.85)
                                : goldColor.withValues(
                                    alpha: isDark ? 0.18 : 0.26,
                                  ),
                            width: isNext ? 1.25 : 0.8,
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
                                fontSize: 10.5,
                                fontWeight:
                                    isNext ? FontWeight.w800 : FontWeight.w700,
                                color: isNext
                                    ? greenColor
                                    : (isPassed
                                          ? (isDark
                                                ? Colors.white38
                                                : const Color(0xFF9C9078))
                                          : (isDark
                                                ? Colors.white70
                                                : const Color(0xFF3E3524))),
                              ),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                fmtShort(item.time),
                                style: TextStyle(
                                  fontSize: 11,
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
                                                  : const Color(0xFF9C9078))
                                            : (isDark
                                                  ? Colors.white.withValues(
                                                      alpha: 0.88,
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
            const SizedBox(height: 10),
            Divider(
              color: goldColor.withValues(alpha: 0.25),
              height: 1,
            ),
            const SizedBox(height: 8),
            footer!,
          ],
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        gradient: isDark
            ? const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF142A23), Color(0xFF0E1D19)],
              )
            : const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFFFFFDF7), Color(0xFFF6EFE0)],
              ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: goldColor.withValues(alpha: isDark ? 0.35 : 0.45),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : goldColor)
                .withValues(alpha: isDark ? 0.28 : 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: onTap == null
            ? content
            : InkWell(
                borderRadius: BorderRadius.circular(20),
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
        text: 'ظˆظ‚طھ ظ†ظ‡ظٹ ظˆظƒط±ط§ظ‡ط© (ط¹ظ†ط¯ ط§ظ„ط´ط±ظˆظ‚)',
        color: const Color(0xFFEF4444),
        icon: Icons.remove_circle_outline,
      );
    }
    final istiwaaStart = dhuhr.subtract(const Duration(minutes: 15));
    if (now.isAfter(istiwaaStart) && now.isBefore(dhuhr)) {
      return (
        text: 'ظˆظ‚طھ ظ†ظ‡ظٹ ظˆظƒط±ط§ظ‡ط© (ظ‚ط¨ظ„ ط§ظ„ط¸ظ‡ط± - ظˆظ‚طھ ط§ظ„ط§ط³طھظˆط§ط،)',
        color: const Color(0xFFEF4444),
        icon: Icons.remove_circle_outline,
      );
    }
    final ghurubStart = maghrib.subtract(const Duration(minutes: 25));
    if (now.isAfter(ghurubStart) && now.isBefore(maghrib)) {
      return (
        text: 'ظˆظ‚طھ ظ†ظ‡ظٹ ظˆظƒط±ط§ظ‡ط© (ط¹ظ†ط¯ طµظپط§ط± ظˆط؛ط±ظˆط¨ ط§ظ„ط´ظ…ط³)',
        color: const Color(0xFFEF4444),
        icon: Icons.remove_circle_outline,
      );
    }

    final ishraqEnd = sunrise.add(const Duration(minutes: 20));
    if (now.isAfter(sunrise.add(const Duration(minutes: 15))) &&
        now.isBefore(ishraqEnd)) {
      return (
        text: 'ظˆظ‚طھ ظ…ط³طھط­ط¨: طµظ„ط§ط© ط§ظ„ط¥ط´ط±ط§ظ‚ âœ¨',
        color: const Color(0xFF10B981),
        icon: Icons.auto_awesome,
      );
    }
    if (now.isAfter(ishraqEnd) &&
        now.isBefore(dhuhr.subtract(const Duration(minutes: 15)))) {
      return (
        text: 'ظˆظ‚طھ ظ…ط³طھط­ط¨: طµظ„ط§ط© ط§ظ„ط¶ط­ظ‰ (طµظ„ط§ط© ط§ظ„ط£ظˆط§ط¨ظٹظ†) âک€ï¸ڈ',
        color: const Color(0xFF10B981),
        icon: Icons.wb_sunny_outlined,
      );
    }

    // ط­ط³ط§ط¨ ط§ظ„ط«ظ„ط« ط§ظ„ط£ط®ظٹط± ظ…ظ† ط§ظ„ظ„ظٹظ„ ط¨ط¯ظ‚ط© ظپظ„ظƒظٹط© ط¥ط³ظ„ط§ظ…ظٹط© ط¹ط§ط¨ط±ط© ظ„ظ…ظ†طھطµظپ ط§ظ„ظ„ظٹظ„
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
          text: 'ظˆظ‚طھ ظ…ط³طھط­ط¨: ط§ظ„ط«ظ„ط« ط§ظ„ط£ط®ظٹط± ظ…ظ† ط§ظ„ظ„ظٹظ„ ظˆظ‚ظٹط§ظ… ط§ظ„ظ„ظٹظ„ ًںŒ™',
          color: const Color(0xFFF59E0B),
          icon: Icons.nightlight_outlined,
        );
      }
    }

    return null;
  }
}
