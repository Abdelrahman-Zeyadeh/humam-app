import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/data/user/user_prefs.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../notifications/adhan_notification_prefs.dart';
import '../../notifications/adhan_notification_service.dart';
import '../../prayer/prayer_location_controller.dart';
import '../../prayer/prayer_times_service.dart';

/// قسم إدارة تنبيهات الصلاة والأذان والإقامة وأذكار ما بعد الصلاة داخل شاشة التذكيرات
class PrayerRemindersOverview extends ConsumerWidget {
  const PrayerRemindersOverview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(adhanNotificationVersionProvider);
    final notifPrefs = ref.watch(adhanNotificationPrefsProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    final locationPrefs = ref.watch(locationPrefsProvider);
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;

    final masterEnabled = notifPrefs.masterEnabled;
    final preMins = userPrefs.preAdhanMinutes;
    final postAzkarEnabled = userPrefs.postPrayerAzkarEnabled;
    final rawatibEnabled = userPrefs.rawatibEnabled;
    final checkinEnabled = userPrefs.prayerCheckinEnabled;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: AppCard.surface(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.7),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
        children: [
          // 1. المفتاح العام للأذان
          SwitchListTile(
            secondary: Icon(
              masterEnabled
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_off_outlined,
              color: masterEnabled ? accent : onSurface.withValues(alpha: 0.5),
            ),
            title: const Text(
              'تفعيل إشعارات مواقيت الصلاة والأذان',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              masterEnabled
                  ? 'يتم تنبيهك عند حلول وقت كل صلاة'
                  : 'معطّل — لن تصلك إشعارات الأذان',
              style: TextStyle(fontSize: 11, color: onSurface.withValues(alpha: 0.6)),
            ),
            value: masterEnabled,
            activeThumbColor: accent,
            onChanged: (val) async {
              await notifPrefs.setMasterEnabled(val);
              ref.read(adhanNotificationVersionProvider.notifier).bump();
              if (val) {
                await AdhanNotificationService.instance.requestPermissions();
              }
              if (locationPrefs.hasLocation) {
                unawaited(rescheduleAdhanNotifications(ref, locationPrefs));
              }
            },
          ),
          if (masterEnabled) ...[
            const Divider(height: 1),
            // صف الصلوات الخمس للتحكم الفوري
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  for (final p in const [
                    PrayerMoment.fajr,
                    PrayerMoment.dhuhr,
                    PrayerMoment.asr,
                    PrayerMoment.maghrib,
                    PrayerMoment.isha,
                  ]) ...[
                    Expanded(
                      child: _PrayerQuickPill(
                        moment: p,
                        prefs: locationPrefs,
                      ),
                    ),
                    if (p != PrayerMoment.isha) const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ],
          const Divider(height: 1),

          // 2. التذكير قبل الصلاة
          ListTile(
            leading: Icon(
              Icons.access_time_rounded,
              color: preMins > 0 ? accent : onSurface.withValues(alpha: 0.5),
            ),
            title: const Text(
              'التذكير قبل الصلاة (الاستعداد والوضوء)',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              preMins > 0 ? 'قبل الأذان بـ $preMins دقائق' : 'معطّل (بلا تذكير)',
              style: TextStyle(fontSize: 11, color: onSurface.withValues(alpha: 0.6)),
            ),
            trailing: DropdownButton<int>(
              value: [0, 5, 10, 15, 20, 30].contains(preMins) ? preMins : 10,
              underline: const SizedBox.shrink(),
              borderRadius: BorderRadius.circular(12),
              items: const [
                DropdownMenuItem(value: 0, child: Text('بلا تذكير', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(value: 5, child: Text('قبل 5 د', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(value: 10, child: Text('قبل 10 د', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(value: 15, child: Text('قبل 15 د', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(value: 20, child: Text('قبل 20 د', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(value: 30, child: Text('قبل 30 د', style: TextStyle(fontSize: 12))),
              ],
              onChanged: (val) async {
                if (val != null) {
                  await userPrefs.setPreAdhanMinutes(val);
                  ref.read(adhanNotificationVersionProvider.notifier).bump();
                  if (locationPrefs.hasLocation) {
                    unawaited(rescheduleAdhanNotifications(ref, locationPrefs));
                  }
                }
              },
            ),
          ),
          const Divider(height: 1),

          // 3. تنبيه وقت الإقامة
          Builder(
            builder: (context) {
              final iqamahEnabled = [
                PrayerMoment.fajr,
                PrayerMoment.dhuhr,
                PrayerMoment.asr,
                PrayerMoment.maghrib,
                PrayerMoment.isha,
              ].any((m) => userPrefs.iqamahNotificationEnabledFor(m.name));

              return SwitchListTile(
                secondary: Icon(
                  Icons.notifications_paused_outlined,
                  color: iqamahEnabled ? accent : onSurface.withValues(alpha: 0.5),
                ),
                title: const Text(
                  'تنبيه وقت إقامة الصلاة',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  iqamahEnabled
                      ? 'يصلك تنبيه عند حلول وقت إقامة كل صلاة'
                      : 'معطّل',
                  style: TextStyle(fontSize: 11, color: onSurface.withValues(alpha: 0.6)),
                ),
                value: iqamahEnabled,
                activeThumbColor: accent,
                onChanged: (val) async {
                  for (final m in [
                    PrayerMoment.fajr,
                    PrayerMoment.dhuhr,
                    PrayerMoment.asr,
                    PrayerMoment.maghrib,
                    PrayerMoment.isha,
                  ]) {
                    await userPrefs.setIqamahNotificationEnabledFor(m.name, val);
                  }
                  ref.read(adhanNotificationVersionProvider.notifier).bump();
                  if (locationPrefs.hasLocation) {
                    unawaited(rescheduleAdhanNotifications(ref, locationPrefs));
                  }
                },
              );
            },
          ),
          const Divider(height: 1),

          // 4. أذكار بعد الصلاة
          SwitchListTile(
            secondary: Icon(
              Icons.format_quote_rounded,
              color: postAzkarEnabled ? accent : onSurface.withValues(alpha: 0.5),
            ),
            title: const Text(
              'تنبيه أذكار بعد الصلاة',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              postAzkarEnabled ? 'يصلك إشعار بالاستغفار والأذكار النبوية بعد الصلاة' : 'معطّل',
              style: TextStyle(fontSize: 11, color: onSurface.withValues(alpha: 0.6)),
            ),
            value: postAzkarEnabled,
            activeThumbColor: accent,
            onChanged: (val) async {
              await userPrefs.setPostPrayerAzkarSettings(enabled: val);
              ref.read(adhanNotificationVersionProvider.notifier).bump();
              if (locationPrefs.hasLocation) {
                unawaited(rescheduleAdhanNotifications(ref, locationPrefs));
              }
            },
          ),
          const Divider(height: 1),

          // 5. تذكير السنن الرواتب
          SwitchListTile(
            secondary: Icon(
              Icons.stars_rounded,
              color: rawatibEnabled ? accent : onSurface.withValues(alpha: 0.5),
            ),
            title: const Text(
              'تذكير السنن الرواتب',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              rawatibEnabled ? 'تنبيه لأداء ركعات السنن الرواتب (الفجر، الظهر، المغرب، العشاء)' : 'معطّل',
              style: TextStyle(fontSize: 11, color: onSurface.withValues(alpha: 0.6)),
            ),
            value: rawatibEnabled,
            activeThumbColor: accent,
            onChanged: (val) async {
              await userPrefs.setRawatibEnabled(val);
              ref.read(adhanNotificationVersionProvider.notifier).bump();
              if (locationPrefs.hasLocation) {
                unawaited(rescheduleAdhanNotifications(ref, locationPrefs));
              }
            },
          ),
          const Divider(height: 1),

          // 6. متابعة أداء الصلاة ("هل صليت؟")
          SwitchListTile(
            secondary: Icon(
              Icons.checklist_rounded,
              color: checkinEnabled ? accent : onSurface.withValues(alpha: 0.5),
            ),
            title: const Text(
              'متابعة أداء الصلاة ("هل صليت؟")',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              checkinEnabled
                  ? 'تنبيه هادئ واحد بعد وقت الصلاة لتسجيل أدائها (غير مكرر)'
                  : 'معطّل (بدون تنبيهات متابعة)',
              style: TextStyle(fontSize: 11, color: onSurface.withValues(alpha: 0.6)),
            ),
            value: checkinEnabled,
            activeThumbColor: accent,
            onChanged: (val) async {
              await userPrefs.setPrayerCheckinEnabled(val);
              ref.read(adhanNotificationVersionProvider.notifier).bump();
              if (locationPrefs.hasLocation) {
                unawaited(rescheduleAdhanNotifications(ref, locationPrefs));
              }
            },
          ),
        ],
      ),
    ),
  );
  }
}

class _PrayerQuickPill extends ConsumerWidget {
  const _PrayerQuickPill({
    required this.moment,
    required this.prefs,
  });

  final PrayerMoment moment;
  final LocationPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifPrefs = ref.watch(adhanNotificationPrefsProvider);
    final accent = themeAccent(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final isEnabled = notifPrefs.effectivelyEnabled(moment);
    final mode = notifPrefs.notificationModeFor(moment);

    final isSilent = mode == 'silent';
    final isActive = isEnabled && mode != 'off';

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        // دورة التبديل: أذان -> صامت -> إيقاف
        String nextMode;
        if (!isActive) {
          nextMode = 'adhan';
        } else if (isSilent) {
          nextMode = 'off';
        } else {
          nextMode = 'silent';
        }
        await notifPrefs.setNotificationModeFor(moment, nextMode);
        ref.read(adhanNotificationVersionProvider.notifier).bump();
        if (prefs.hasLocation) {
          unawaited(rescheduleAdhanNotifications(ref, prefs));
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        decoration: BoxDecoration(
          color: isActive
              ? (isSilent
                  ? Colors.blueGrey.withValues(alpha: 0.15)
                  : accent.withValues(alpha: 0.14))
              : (isDark ? const Color(0xFF1F2825) : const Color(0xFFF3ECE0)),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive
                ? (isSilent ? Colors.blueGrey : accent)
                : Colors.transparent,
            width: 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              moment.nameAr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isActive
                    ? (isSilent ? Colors.blueGrey : accent)
                    : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 3),
            Icon(
              isActive
                  ? (isSilent
                      ? Icons.notifications_paused_rounded
                      : Icons.volume_up_rounded)
                  : Icons.notifications_off_rounded,
              size: 14,
              color: isActive
                  ? (isSilent ? Colors.blueGrey : accent)
                  : Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.45),
            ),
          ],
        ),
      ),
    );
  }
}
