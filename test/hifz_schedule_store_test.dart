import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/features/hifz/hifz_schedule_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('HifzPlanScheduleMeta & HifzScheduleStore', () {
    test('calculates daily quota when user picks duration (e.g. Baqarah 49 pages in 48 days)', () {
      final quota = HifzPlanScheduleMeta.computeDailyQuota(
        totalCount: 49,
        targetDays: 48,
      );
      expect(quota, closeTo(49 / 48, 0.001));

      final meta = HifzPlanScheduleMeta(
        planId: 7,
        unit: HifzScheduleUnit.pages,
        targetDays: 48,
        dailyQuota: quota,
        totalPages: 49,
        totalAyahs: 286,
      );
      expect(meta.dailyQuotaLabel, 'صفحة واحدة يومياً');
    });

    test('calculates target days when user picks daily ayahs quota', () {
      final days = HifzPlanScheduleMeta.computeDaysForQuota(
        totalCount: 286,
        dailyQuota: 6,
      );
      expect(days, 48);

      final meta = HifzPlanScheduleMeta(
        planId: 8,
        unit: HifzScheduleUnit.ayahs,
        targetDays: days,
        dailyQuota: 6,
        totalPages: 49,
        totalAyahs: 286,
      );
      expect(meta.dailyQuotaLabel, '٦ آيات يومياً');
    });

    test('saves, loads, and deletes schedule metadata via SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      const meta = HifzPlanScheduleMeta(
        planId: 12,
        unit: HifzScheduleUnit.pages,
        targetDays: 30,
        dailyQuota: 2.0,
        totalPages: 60,
        totalAyahs: 420,
        dailyReminderEnabled: true,
        reminderHour: 19,
        reminderMinute: 30,
      );

      await HifzScheduleStore.save(meta);
      final loaded = await HifzScheduleStore.load(12);
      expect(loaded, isNotNull);
      expect(loaded!.planId, 12);
      expect(loaded.unit, HifzScheduleUnit.pages);
      expect(loaded.targetDays, 30);
      expect(loaded.dailyQuota, 2.0);
      expect(loaded.reminderHour, 19);
      expect(loaded.reminderMinute, 30);

      await HifzScheduleStore.delete(12);
      expect(await HifzScheduleStore.load(12), isNull);
    });
  });
}
