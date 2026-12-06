import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/location_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../notifications/adhan_notification_prefs.dart';
import 'prayer_location_controller.dart' show rescheduleAdhanNotifications;
import '../shell/root_shell.dart' show rootTabIndexProvider;
import 'prayer_times_service.dart';
import 'widgets/prayer_detail_sheet.dart' show showPrayerDetailBottomSheet;
import '../../core/text/time_format.dart';

/// نبضة كل ثانية لعدّاد الصلاة القادمة — مشتركة بين شاشة الصلاة والداشبورد.
final prayerTickProvider = StreamProvider<DateTime>((ref) {
  return Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now());
});

/// تدرج لوني سماوي يتغير حيوياً مع أوقات الصلوات والتعاقب الفلكي
LinearGradient _buildPrayerAtmosphereGradient(PrayerMoment moment, bool isDark) {
  if (isDark) {
    return switch (moment) {
      PrayerMoment.fajr => const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFF0F1E33),
            Color(0xFF14263E),
            Color(0xFF1A324A),
          ],
        ),
      PrayerMoment.sunrise || PrayerMoment.duha => const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFF1C222A),
            Color(0xFF26251E),
            Color(0xFF1C2822),
          ],
        ),
      PrayerMoment.dhuhr => const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFF0E2522),
            Color(0xFF132E27),
            Color(0xFF1B2A22),
          ],
        ),
      PrayerMoment.asr => const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFF221F18),
            Color(0xFF282315),
            Color(0xFF1A2624),
          ],
        ),
      PrayerMoment.maghrib => const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFF261822),
            Color(0xFF20162A),
            Color(0xFF161F2E),
          ],
        ),
      PrayerMoment.isha => const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFF0C1626),
            Color(0xFF122036),
            Color(0xFF172842),
          ],
        ),
    };
  } else {
    return switch (moment) {
      PrayerMoment.fajr => const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFFF2F6FB),
            Color(0xFFE5EDF8),
            Color(0xFFDCE6F5),
          ],
        ),
      PrayerMoment.sunrise || PrayerMoment.duha => const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFFFFFDF5),
            Color(0xFFFAF3DC),
            Color(0xFFEFF7F1),
          ],
        ),
      PrayerMoment.dhuhr => const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFFF4FAF7),
            Color(0xFFE7F5ED),
            Color(0xFFFAF6E6),
          ],
        ),
      PrayerMoment.asr => const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFFFAF6EB),
            Color(0xFFF6EEDA),
            Color(0xFFECF4EF),
          ],
        ),
      PrayerMoment.maghrib => const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFFFAF0EE),
            Color(0xFFF6E4E9),
            Color(0xFFECEFF6),
          ],
        ),
      PrayerMoment.isha => const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFFF3F5FA),
            Color(0xFFE8EEF6),
            Color(0xFFDFE7F2),
          ],
        ),
    };
  }
}

/// بطاقة الصلاة القادمة والإقامة — تعرض اليوم والتاريخ الهجري والعد التنازلي
/// المباشر مع حركة المسار الفلكي للشمس والقمر وتفاعل مباشر لمواقيت اليوم.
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

  /// إظهار زر "سجّل صلواتك وعباداتك"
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

    if (compactHorizontal) {
      return _buildCompactHorizontalCard(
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
      );
    }

    final content = Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
      child: Column(
        children: [
          Row(
            children: [
              if (showChecklistLink)
                Material(
                  color: isDark
                      ? const Color(0xFF243442)
                      : const Color(0xFF135B4C).withValues(alpha: 0.1),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      if (onTap != null) {
                        onTap!();
                      } else {
                        ref.read(rootTabIndexProvider.notifier).select(2);
                      }
                    },
                    child: Tooltip(
                      message: 'مواقيت الصلاة والتسجيل',
                      child: Padding(
                        padding: const EdgeInsets.all(7),
                        child: Icon(
                          Icons.checklist_rounded,
                          size: 16,
                          color: isDark
                              ? const Color(0xFF64B5A5)
                              : const Color(0xFF135B4C),
                        ),
                      ),
                    ),
                  ),
                )
              else
                const SizedBox(width: 30),
              Expanded(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFC5A059)
                          .withValues(alpha: isDark ? 0.18 : 0.14),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0xFFC5A059)
                            .withValues(alpha: isDark ? 0.35 : 0.25),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          inIqamahWindow
                              ? Icons.mosque_rounded
                              : Icons.auto_awesome,
                          size: 12,
                          color: isDark
                              ? const Color(0xFFD4AF67)
                              : const Color(0xFF8C6D3F),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          inIqamahWindow
                              ? 'صلاة ${recentPrayer.moment.nameAr} • انتظار الإقامة'
                              : 'الصلاة القادمة • ${next.moment.nameAr}',
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFFD4AF67)
                                : const Color(0xFF8C6D3F),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // زر التبديل السريع لكتم / تفعيل إشعارات الأذان لكافة الصلوات
              Material(
                color: isDark
                    ? const Color(0xFF243442)
                    : const Color(0xFFC5A059).withValues(alpha: 0.12),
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
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          duration: const Duration(seconds: 2),
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      );
                    }
                  },
                  child: Tooltip(
                    message: adhanPrefs.masterEnabled
                        ? 'إشعارات الأذان مفعّلة (انقر للكتم)'
                        : 'إشعارات الأذان مكتومة (انقر للتفعيل)',
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Icon(
                        adhanPrefs.masterEnabled
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_off_rounded,
                        size: 16,
                        color: adhanPrefs.masterEnabled
                            ? (isDark
                                ? const Color(0xFFF5D78E)
                                : const Color(0xFFC5A059))
                            : (isDark ? Colors.white38 : Colors.black38),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          if (inIqamahWindow) ...[
            _IqamahCountdownWidget(
              adhanTime: recentPrayer.time,
              iqamahTarget: iqamahTarget,
              now: now,
              prayerName: recentPrayer.moment.nameAr,
            ),
          ] else ...[
            _CountdownText(
              target: next.time,
              prayerName: next.moment.nameAr,
              nextMoment: next.moment,
              previousTime: recentPrayer.time,
              previousName: recentPrayer.moment.nameAr,
              previousMoment: recentPrayer.moment,
            ),
          ],

          if (statusBadge != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: statusBadge.color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: statusBadge.color.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(statusBadge.icon, size: 13, color: statusBadge.color),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      statusBadge.text,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusBadge.color,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),
          _MiniDayTimeline(
            dayTimes: adjustedDayTimes,
            activeMoment: activeMoment,
            nextMoment: next.moment,
            now: now,
            locationPrefs: locPrefs,
          ),

          if (footer != null) ...[
            const SizedBox(height: 12),
            Divider(
              color: isDark ? const Color(0xFF2C394A) : const Color(0xFFEADBCA),
              height: 1,
            ),
            const SizedBox(height: 10),
            footer!,
          ],
        ],
      ),
    );

    return Card(
      color: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      elevation: isDark ? 0 : 1.5,
      shadowColor: const Color(0xFF135B4C).withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: isDark ? const Color(0xFF2A3F4D) : const Color(0xFFDCC8A6),
          width: 1.2,
        ),
      ),
      child: Ink(
        decoration: BoxDecoration(
          gradient: _buildPrayerAtmosphereGradient(activeMoment, isDark),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _PrayerOrnamentPainter(
                  color:
                      (isDark
                              ? const Color(0xFFD4AF67)
                              : const Color(0xFFC5A059))
                          .withValues(alpha: isDark ? 0.08 : 0.1),
                ),
              ),
            ),
            onTap == null ? content : InkWell(onTap: onTap, child: content),
          ],
        ),
      ),
    );
  }

  /// النسخة المدمجة الأفقية للشاشة الرئيسية — تختصر الطول وتعرض الصلوات أفقياً
  /// بتوازن وتكتيك واضح مع العدّاد الحي.
  Widget _buildCompactHorizontalCard({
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
    final cityLabel = locPrefs.cityName?.trim().isNotEmpty == true
        ? locPrefs.cityName!
        : 'موقعي';
    final goldColor = isDark ? const Color(0xFFD8B96A) : const Color(0xFF9B7842);
    final greenColor = isDark ? const Color(0xFF55CBAA) : const Color(0xFF135B4C);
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

    return Container(
      decoration: BoxDecoration(
        gradient: isDark
            ? const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF132923), Color(0xFF0E1F1B)],
              )
            : const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFFFFFCF4), Color(0xFFF6EFE0)],
              ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? const Color(0xFF28423B)
              : const Color(0xFFE0D1B4),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.045),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // الصف العلوي المدمج: الصلاة القادمة + العدّاد الحي + المدينة + زر الكتم
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: greenColor.withValues(alpha: isDark ? 0.22 : 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            inIqamahWindow
                                ? Icons.mosque_rounded
                                : Icons.schedule_rounded,
                            size: 12,
                            color: greenColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            inIqamahWindow
                                ? 'إقامة ${recentPrayer.moment.nameAr}'
                                : next.moment.nameAr,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: greenColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            countdownStr,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF122B24),
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '• $cityLabel',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: goldColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(16),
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
                        padding: const EdgeInsets.all(5),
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
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progressRatio,
                    minHeight: 2.5,
                    backgroundColor: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : const Color(0xFFE7DECB),
                    valueColor: AlwaysStoppedAnimation(greenColor),
                  ),
                ),
                const SizedBox(height: 7),
                // الشريط الأفقي الرشيق للصلوات الخمس
                Row(
                  children: [
                    for (var i = 0; i < fivePrayers.length; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(
                        child: Builder(
                          builder: (_) {
                            final item = fivePrayers[i];
                            final isNext = item.moment == next.moment;
                            final isPassed = !isNext && item.time.isBefore(now);
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              padding: const EdgeInsets.symmetric(
                                vertical: 4.5,
                                horizontal: 2,
                              ),
                              decoration: BoxDecoration(
                                color: isNext
                                    ? greenColor.withValues(
                                        alpha: isDark ? 0.24 : 0.14,
                                      )
                                    : (isDark
                                          ? Colors.white.withValues(alpha: 0.035)
                                          : Colors.white.withValues(alpha: 0.6)),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isNext
                                      ? greenColor.withValues(alpha: 0.65)
                                      : (isDark
                                            ? Colors.white.withValues(alpha: 0.07)
                                            : const Color(0xFFE7DECB)),
                                  width: isNext ? 1.1 : 0.7,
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
                                      fontSize: 10,
                                      fontWeight: isNext
                                          ? FontWeight.w800
                                          : FontWeight.w700,
                                      color: isNext
                                          ? greenColor
                                          : (isPassed
                                                ? (isDark
                                                      ? Colors.white38
                                                      : Colors.black38)
                                                : (isDark
                                                      ? Colors.white70
                                                      : const Color(0xFF33424E))),
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      fmtShort(item.time),
                                      style: TextStyle(
                                        fontSize: 10.5,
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
                                                        : Colors.black38)
                                                  : (isDark
                                                        ? Colors.white70
                                                        : const Color(0xFF1F2D3A))),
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
              ],
            ),
          ),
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
        text: 'وقت مستحب: صلاة الإشراق ✨',
        color: const Color(0xFF10B981),
        icon: Icons.auto_awesome,
      );
    }
    if (now.isAfter(ishraqEnd) &&
        now.isBefore(dhuhr.subtract(const Duration(minutes: 15)))) {
      return (
        text: 'وقت مستحب: صلاة الضحى (صلاة الأوابين) ☀️',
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
          text: 'وقت مستحب: الثلث الأخير من الليل وقيام الليل 🌙',
          color: const Color(0xFFF59E0B),
          icon: Icons.nightlight_outlined,
        );
      }
    }

    return null;
  }
}

/// شريط مصغّر لمواقيت اليوم — كبسولات تفاعلية بنقرة واحدة لتعديل الوقت واختيار المؤذن والتنبيه
class _MiniDayTimeline extends ConsumerWidget {
  const _MiniDayTimeline({
    required this.dayTimes,
    required this.activeMoment,
    this.nextMoment,
    required this.now,
    required this.locationPrefs,
  });

  final List<PrayerMomentTime> dayTimes;
  final PrayerMoment activeMoment;
  final PrayerMoment? nextMoment;
  final DateTime now;
  final LocationPrefs locationPrefs;

  static const _shown = [
    PrayerMoment.fajr,
    PrayerMoment.dhuhr,
    PrayerMoment.asr,
    PrayerMoment.maghrib,
    PrayerMoment.isha,
  ];

  String _formatTime(DateTime t) {
    final h24 = t.hour;
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '${toArabicDigits(h12)}:${toArabicDigits(m)}';
  }

  IconData _iconFor(PrayerMoment m) => switch (m) {
    PrayerMoment.fajr => Icons.auto_awesome,
    PrayerMoment.sunrise => Icons.wb_twilight_outlined,
    PrayerMoment.duha => Icons.wb_sunny_outlined,
    PrayerMoment.dhuhr => Icons.wb_sunny_outlined,
    PrayerMoment.asr => Icons.sunny,
    PrayerMoment.maghrib => Icons.wb_twilight_rounded,
    PrayerMoment.isha => Icons.nights_stay_outlined,
  };

  Widget _buildSubtleMomentChip(
    BuildContext context,
    WidgetRef ref, {
    required PrayerMoment moment,
    required String label,
    required DateTime time,
    required IconData icon,
    required bool isDark,
  }) {
    final color = isDark
        ? const Color(0xFFD4AF67)
        : const Color(0xFF8C6D3F);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          HapticFeedback.lightImpact();
          if (locationPrefs.hasLocation) {
            showPrayerDetailBottomSheet(
              context,
              ref,
              locationPrefs,
              moment,
              time,
              dayTimes,
            );
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12.5, color: color),
              const SizedBox(width: 4),
              Text(
                '$label ${_formatTime(time)}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white70 : const Color(0xFF4A4036),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final adhanPrefs = ref.watch(adhanNotificationPrefsProvider);

    final sunriseMoment = dayTimes.where((d) => d.moment == PrayerMoment.sunrise).firstOrNull;
    final duhaMoment = dayTimes.where((d) => d.moment == PrayerMoment.duha).firstOrNull;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (sunriseMoment != null || duhaMoment != null) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF131D28).withValues(alpha: 0.55)
                  : const Color(0xFFF4EDE2).withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF2A3A4C).withValues(alpha: 0.55)
                    : const Color(0xFFDACBB8).withValues(alpha: 0.65),
                width: 0.8,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (sunriseMoment != null)
                  _buildSubtleMomentChip(
                    context,
                    ref,
                    moment: PrayerMoment.sunrise,
                    label: 'الشروق',
                    time: sunriseMoment.time,
                    icon: Icons.wb_twilight_outlined,
                    isDark: isDark,
                  ),
                if (sunriseMoment != null && duhaMoment != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Container(
                      width: 3.5,
                      height: 3.5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDark
                            ? const Color(0xFFD4AF67).withValues(alpha: 0.5)
                            : const Color(0xFF8C6D3F).withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                if (duhaMoment != null)
                  _buildSubtleMomentChip(
                    context,
                    ref,
                    moment: PrayerMoment.duha,
                    label: 'الضحى',
                    time: duhaMoment.time,
                    icon: Icons.wb_sunny_outlined,
                    isDark: isDark,
                  ),
              ],
            ),
          ),
        ],
        Row(
          children: [
            for (final moment in _shown)
              Expanded(
                child: Builder(
                  builder: (context) {
                    final t = dayTimes.where((d) => d.moment == moment).firstOrNull;
                    final isNext = moment == nextMoment;
                    final isActive = moment == activeMoment && !isNext;
                    final isPast = t != null && now.isAfter(t.time) && !isActive && !isNext;
                    final isNotifEnabled = moment.isPrayer && adhanPrefs.effectivelyEnabled(moment);

                    final Color borderColor;
                    final Color contentColor;
                    final Gradient? gradient;
                    final Color? bgColor;

                    if (isNext) {
                      gradient = const LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [Color(0xFF135B4C), Color(0xFF1D7E6A)],
                      );
                      bgColor = null;
                      borderColor = const Color(0xFFD4AF67);
                      contentColor = Colors.white;
                    } else if (isActive) {
                      gradient = null;
                      bgColor = isDark
                          ? const Color(0xFF2C2212)
                          : const Color(0xFFF6EBD4);
                      borderColor = const Color(0xFFC5A059);
                      contentColor = isDark
                          ? const Color(0xFFD4AF67)
                          : const Color(0xFF8C6D3F);
                    } else {
                      gradient = null;
                      bgColor = isDark
                          ? (isPast
                              ? const Color(0xFF131B24).withValues(alpha: 0.65)
                              : const Color(0xFF18222E).withValues(alpha: 0.85))
                          : (isPast
                              ? const Color(0xFFF1EBE0).withValues(alpha: 0.65)
                              : const Color(0xFFF6F1E6).withValues(alpha: 0.85));
                      borderColor = isDark
                          ? (isPast ? const Color(0xFF222D3A) : const Color(0xFF2C394A))
                          : (isPast ? const Color(0xFFDACBBA) : const Color(0xFFE3D3B8));
                      contentColor = isDark
                          ? (isPast ? Colors.white38 : Colors.white70)
                          : (isPast ? const Color(0xFF8A7F73) : const Color(0xFF5C5042));
                    }

                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          if (t != null && locationPrefs.hasLocation) {
                            showPrayerDetailBottomSheet(
                              context,
                              ref,
                              locationPrefs,
                              moment,
                              t.time,
                              dayTimes,
                            );
                          }
                        },
                        borderRadius: BorderRadius.circular(13),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2.5),
                          padding: const EdgeInsets.symmetric(
                            vertical: 7,
                            horizontal: 2,
                          ),
                          decoration: BoxDecoration(
                            color: bgColor,
                            gradient: gradient,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: borderColor,
                              width: (isNext || isActive) ? 1.4 : 0.85,
                            ),
                            boxShadow: isNext
                                ? [
                                    BoxShadow(
                                      color: const Color(0xFF135B4C)
                                          .withValues(alpha: 0.35),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Stack(
                                alignment: Alignment.center,
                                clipBehavior: Clip.none,
                                children: [
                                  Icon(
                                    _iconFor(moment),
                                    size: 15,
                                    color: isNext
                                        ? const Color(0xFFF5D78E)
                                        : contentColor,
                                  ),
                                  if (isNotifEnabled)
                                    Positioned(
                                      top: -3,
                                      right: -5,
                                      child: Container(
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                          color: isNext
                                              ? const Color(0xFFF5D78E)
                                              : const Color(0xFF10B981),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                moment.nameAr,
                                style: TextStyle(
                                  color: contentColor,
                                  fontSize: 10.5,
                                  fontWeight: (isNext || isActive)
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                t == null ? '' : _formatTime(t.time),
                                style: TextStyle(
                                  color: contentColor.withValues(alpha: 0.92),
                                  fontSize: 10,
                                  fontWeight: (isNext || isActive)
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _IqamahCountdownWidget extends StatelessWidget {
  const _IqamahCountdownWidget({
    required this.adhanTime,
    required this.iqamahTarget,
    required this.now,
    required this.prayerName,
  });

  final DateTime adhanTime;
  final DateTime iqamahTarget;
  final DateTime now;
  final String prayerName;

  String _formatTime(DateTime t) {
    final h24 = t.hour;
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '${toArabicDigits(h12)}:${toArabicDigits(m)}';
  }

  @override
  Widget build(BuildContext context) {
    final remaining = iqamahTarget.difference(now);
    final positive = remaining.isNegative ? Duration.zero : remaining;
    final m = positive.inMinutes.toString().padLeft(2, '0');
    final s = (positive.inSeconds % 60).toString().padLeft(2, '0');

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final countdownColor = isDark
        ? const Color(0xFF55CBAA)
        : const Color(0xFF0E5D52);

    final totalSec = iqamahTarget.difference(adhanTime).inSeconds;
    final elapsedSec = now.difference(adhanTime).inSeconds;
    final rawProgress = totalSec > 0
        ? (elapsedSec / totalSec).clamp(0.0, 1.0)
        : 1.0;
    final visualProgress = rawProgress.clamp(0.08, 0.96);
    final percentInt = (rawProgress * 100).round().clamp(0, 100);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        children: [
          // العداد الرقمي المباشر لوقت الإقامة المتبقي
          Text(
            '${toArabicDigits(m)}:${toArabicDigits(s)}',
            style: TextStyle(
              color: countdownColor,
              fontSize: 35,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
              height: 1.12,
              shadows: [
                Shadow(
                  color: countdownColor.withValues(alpha: isDark ? 0.25 : 0.14),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // شريط التمرير الحيوي لوقت الإقامة (من الأذان إلى وقت الإقامة)
          LayoutBuilder(
            builder: (context, constraints) {
              final trackWidth = constraints.maxWidth;
              final fillWidth = (trackWidth * visualProgress).clamp(
                16.0,
                trackWidth,
              );
              final thumbOffset = (fillWidth - 11.0).clamp(
                0.0,
                trackWidth - 22.0,
              );

              return SizedBox(
                height: 24,
                child: Stack(
                  alignment: AlignmentDirectional.centerStart,
                  clipBehavior: Clip.none,
                  children: [
                    // المسار الخلفي الدافئ
                    Container(
                      height: 10,
                      width: trackWidth,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF263545)
                            : const Color(0xFFE3D3B8).withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF33465A)
                              : const Color(0xFFD5C09D).withValues(alpha: 0.6),
                          width: 0.8,
                        ),
                      ),
                    ),
                    // الشريط الملوّن المتدرج المفعم بالحيوية
                    Container(
                      height: 10,
                      width: fillWidth,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: AlignmentDirectional.centerStart,
                          end: AlignmentDirectional.centerEnd,
                          colors: [
                            Color(0xFF0E5D52),
                            Color(0xFF1B8A72),
                            Color(0xFFD4AF37),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(
                              0xFF1B8A72,
                            ).withValues(alpha: isDark ? 0.45 : 0.32),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                    // المقبض الدائري المضيء
                    PositionedDirectional(
                      start: thumbOffset,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFC5A059),
                            width: 3.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(
                                0xFFC5A059,
                              ).withValues(alpha: 0.45),
                              blurRadius: 8,
                              spreadRadius: 1,
                            ),
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.18),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: Color(0xFF135B4C),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 7),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // يمين الشريط: أذان الصلاة
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.notifications_active_outlined,
                    size: 13,
                    color: isDark
                        ? const Color(0xFFD4AF67)
                        : const Color(0xFF9B7842),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'أذان $prayerName ${_formatTime(adhanTime)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? const Color(0xFFD4AF67)
                          : const Color(0xFF8C6D3F),
                    ),
                  ),
                ],
              ),
              // منتصف الشريط: النسبة المئوية لانقضاء وقت الإقامة
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E2D3A)
                      : const Color(0xFFEDE2CD),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'انقضى ${toArabicDigits(percentInt)}٪',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: isDark
                        ? const Color(0xFFD4AF67)
                        : const Color(0xFF7A5C2E),
                  ),
                ),
              ),
              // يسار الشريط: وقت الإقامة
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'الإقامة ${_formatTime(iqamahTarget)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? const Color(0xFF55CBAA)
                          : const Color(0xFF0E5D52),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.access_time_filled_rounded,
                    size: 13,
                    color: isDark
                        ? const Color(0xFF55CBAA)
                        : const Color(0xFF0E5D52),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CountdownText extends ConsumerWidget {
  const _CountdownText({
    required this.target,
    required this.prayerName,
    required this.nextMoment,
    this.previousTime,
    this.previousName,
    this.previousMoment,
  });

  final DateTime target;
  final String prayerName;
  final PrayerMoment nextMoment;
  final DateTime? previousTime;
  final String? previousName;
  final PrayerMoment? previousMoment;

  bool get _isDaytime {
    return nextMoment == PrayerMoment.sunrise ||
        nextMoment == PrayerMoment.duha ||
        nextMoment == PrayerMoment.dhuhr ||
        nextMoment == PrayerMoment.asr ||
        (nextMoment == PrayerMoment.maghrib && previousMoment == PrayerMoment.asr);
  }

  String _formatTime(DateTime t) {
    final h24 = t.hour;
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '${toArabicDigits(h12)}:${toArabicDigits(m)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(prayerTickProvider).value ?? DateTime.now();
    final remaining = target.difference(now);
    final positive = remaining.isNegative ? Duration.zero : remaining;
    final h = positive.inHours.toString().padLeft(2, '0');
    final m = (positive.inMinutes % 60).toString().padLeft(2, '0');
    final s = (positive.inSeconds % 60).toString().padLeft(2, '0');

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final countdownColor = isDark
        ? const Color(0xFF55CBAA)
        : const Color(0xFF0E5D52);

    final prev = previousTime ?? target.subtract(const Duration(hours: 4));
    final totalSec = target.difference(prev).inSeconds;
    final elapsedSec = now.difference(prev).inSeconds;
    final rawProgress = totalSec > 0
        ? (elapsedSec / totalSec).clamp(0.0, 1.0)
        : 0.5;
    final visualProgress = rawProgress.clamp(0.08, 0.96);
    final percentInt = (rawProgress * 100).round().clamp(0, 100);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
            decoration: BoxDecoration(
              color: countdownColor.withValues(alpha: isDark ? 0.16 : 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: countdownColor.withValues(alpha: 0.35),
                width: 0.8,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.access_time_rounded,
                  size: 13,
                  color: countdownColor,
                ),
                const SizedBox(width: 5),
                Text(
                  'متبقي لأذان $prayerName (${_formatTime(target)})',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: countdownColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${toArabicDigits(h)}:${toArabicDigits(m)}:${toArabicDigits(s)}',
            style: TextStyle(
              color: countdownColor,
              fontSize: 36,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
              height: 1.15,
              shadows: [
                Shadow(
                  color: countdownColor.withValues(alpha: isDark ? 0.25 : 0.14),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // شريط المسار الفلكي الحيوي (الشمس نهاراً / القمر ليلاً)
          LayoutBuilder(
            builder: (context, constraints) {
              final trackWidth = constraints.maxWidth;
              final fillWidth = (trackWidth * visualProgress).clamp(
                18.0,
                trackWidth,
              );
              final thumbOffset = (fillWidth - 13.0).clamp(
                0.0,
                trackWidth - 26.0,
              );

              return SizedBox(
                height: 26,
                child: Stack(
                  alignment: AlignmentDirectional.centerStart,
                  clipBehavior: Clip.none,
                  children: [
                    // المسار الخلفي الدافئ
                    Container(
                      height: 10,
                      width: trackWidth,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF263545)
                            : const Color(0xFFE3D3B8).withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF33465A)
                              : const Color(0xFFD5C09D).withValues(alpha: 0.6),
                          width: 0.8,
                        ),
                      ),
                    ),
                    // الشريط الملوّن المتدرج المفعم بالحيوية
                    Container(
                      height: 10,
                      width: fillWidth,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: AlignmentDirectional.centerStart,
                          end: AlignmentDirectional.centerEnd,
                          colors: _isDaytime
                              ? const [
                                  Color(0xFF0E5D52),
                                  Color(0xFF1B8A72),
                                  Color(0xFFE5A93C),
                                  Color(0xFFF5D78E),
                                ]
                              : const [
                                  Color(0xFF142238),
                                  Color(0xFF1D5A72),
                                  Color(0xFF64B5F6),
                                  Color(0xFFD4AF67),
                                ],
                        ),
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: (_isDaytime
                                    ? const Color(0xFF1B8A72)
                                    : const Color(0xFF1D5A72))
                                .withValues(alpha: isDark ? 0.45 : 0.32),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                    // الجرم الفلكي المتحرك مع توهج هالة ضوئية (شمس مضيئة أو قمر متلألئ)
                    PositionedDirectional(
                      start: thumbOffset,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: _isDaytime
                              ? const Color(0xFFFFF9EE)
                              : const Color(0xFFEDF5FC),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _isDaytime
                                ? const Color(0xFFD4AF37)
                                : const Color(0xFF64B5F6),
                            width: 2.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (_isDaytime
                                      ? const Color(0xFFD4AF37)
                                      : const Color(0xFF64B5F6))
                                  .withValues(alpha: isDark ? 0.65 : 0.45),
                              blurRadius: 10,
                              spreadRadius: 1.5,
                            ),
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Icon(
                            _isDaytime
                                ? Icons.wb_sunny_rounded
                                : Icons.nightlight_round,
                            size: 14,
                            color: _isDaytime
                                ? const Color(0xFFD97706)
                                : const Color(0xFF2563EB),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 7),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // يمين الشريط: الصلاة السابقة التي مضت
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 13,
                    color: isDark
                        ? const Color(0xFFD4AF67)
                        : const Color(0xFF9B7842),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    previousName != null
                        ? '$previousName ${_formatTime(prev)}'
                        : '',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? const Color(0xFFD4AF67)
                          : const Color(0xFF8C6D3F),
                    ),
                  ),
                ],
              ),
              // وسط الشريط: شارة نسبة الوقت المنقضي
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(
                    0xFF135B4C,
                  ).withValues(alpha: isDark ? 0.25 : 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(
                      0xFF135B4C,
                    ).withValues(alpha: isDark ? 0.4 : 0.2),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  'مضى ${toArabicDigits(percentInt)}٪',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: isDark
                        ? const Color(0xFF64B5A5)
                        : const Color(0xFF135B4C),
                  ),
                ),
              ),
              // يسار الشريط: الصلاة القادمة المستهدفة
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.schedule_rounded, size: 13, color: countdownColor),
                  const SizedBox(width: 4),
                  Text(
                    '$prayerName ${_formatTime(target)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: countdownColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// رسام نقوش وأقواس هندسية إسلامية مستوحاة من محراب المسجد الجامع
class _PrayerOrnamentPainter extends CustomPainter {
  const _PrayerOrnamentPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final finePaint = Paint()
      ..color = color.withValues(alpha: color.a * 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;

    final w = size.width;
    final h = size.height;

    // ١. قوس محراب إسلامي مدبب أنيق (Islamic Pointed Horseshoe / Ogee Mihrab)
    final archPath = Path();
    archPath.moveTo(w * 0.08, h);
    archPath.lineTo(w * 0.08, h * 0.32);
    archPath.cubicTo(
      w * 0.08, h * 0.12,
      w * 0.35, h * 0.04,
      w * 0.5, h * 0.015,
    );
    archPath.cubicTo(
      w * 0.65, h * 0.04,
      w * 0.92, h * 0.12,
      w * 0.92, h * 0.32,
    );
    archPath.lineTo(w * 0.92, h);
    canvas.drawPath(archPath, paint);

    // قوس داخلي ناعم موازي
    final innerArch = Path();
    innerArch.moveTo(w * 0.13, h);
    innerArch.lineTo(w * 0.13, h * 0.34);
    innerArch.cubicTo(
      w * 0.13, h * 0.16,
      w * 0.36, h * 0.08,
      w * 0.5, h * 0.055,
    );
    innerArch.cubicTo(
      w * 0.64, h * 0.08,
      w * 0.87, h * 0.16,
      w * 0.87, h * 0.34,
    );
    innerArch.lineTo(w * 0.87, h);
    canvas.drawPath(innerArch, finePaint);

    // ٢. نجمة إسلامية ثمانية في ذروة المحراب (Apex 8-Pointed Star)
    final apexCenter = Offset(w * 0.5, h * 0.12);
    const starR = 12.0;
    const starInner = 6.2;
    final starPath = Path();
    for (int i = 0; i < 16; i++) {
      final angle = (i * math.pi / 8) - (math.pi / 2);
      final r = (i % 2 == 0) ? starR : starInner;
      final px = apexCenter.dx + r * math.cos(angle);
      final py = apexCenter.dy + r * math.sin(angle);
      if (i == 0) {
        starPath.moveTo(px, py);
      } else {
        starPath.lineTo(px, py);
      }
    }
    starPath.close();
    canvas.drawPath(starPath, paint);
    canvas.drawCircle(apexCenter, 2.5, paint);

    // ٣. توريق عربي إسلامي في ركني المحراب العلويين (Spandrels Arabesque)
    final rightSpandrel = Path()
      ..moveTo(w * 0.08, h * 0.06)
      ..quadraticBezierTo(w * 0.18, h * 0.06, w * 0.22, h * 0.14);
    canvas.drawPath(rightSpandrel, finePaint);

    final leftSpandrel = Path()
      ..moveTo(w * 0.92, h * 0.06)
      ..quadraticBezierTo(w * 0.82, h * 0.06, w * 0.78, h * 0.14);
    canvas.drawPath(leftSpandrel, finePaint);
  }

  @override
  bool shouldRepaint(covariant _PrayerOrnamentPainter oldDelegate) =>
      oldDelegate.color != color;
}
