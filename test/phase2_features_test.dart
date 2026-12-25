import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/core/data/user/user_database.dart';
import 'package:humam_app/core/data/user/user_repository.dart';
import 'package:humam_app/core/services/github_update_service.dart';
import 'package:humam_app/features/hifz/hifz_spaced_repetition.dart';
import 'package:humam_app/features/home/widgets/home_occasion_card.dart';
import 'package:humam_app/features/prayer/adhan_voices.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 2 features', () {
    late UserDatabase db;
    late UserRepository repo;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = UserDatabase.forTesting(NativeDatabase.memory());
      repo = UserRepository(db);
      await repo.preload();
    });

    tearDown(() async {
      await db.close();
    });

    test('pickBestApkAsset prioritizes device ABI (arm64-v8a)', () {
      final assets = [
        {
          'name': 'app-armeabi-v7a-release.apk',
          'browser_download_url': 'https://example.com/armv7.apk',
        },
        {
          'name': 'app-arm64-v8a-release.apk',
          'browser_download_url': 'https://example.com/arm64.apk',
        },
        {
          'name': 'app-x86_64-release.apk',
          'browser_download_url': 'https://example.com/x86_64.apk',
        },
      ];

      final picked = GithubUpdateService.pickBestApkAsset(
        assets,
        const ['arm64-v8a', 'armeabi-v7a'],
      );
      expect(picked?['name'], 'app-arm64-v8a-release.apk');

      final fallbackPicked = GithubUpdateService.pickBestApkAsset(
        [
          {
            'name': 'humam-universal.apk',
            'browser_download_url': 'https://example.com/uni.apk',
          },
        ],
        const ['arm64-v8a'],
      );
      expect(fallbackPicked?['name'], 'humam-universal.apk');
    });

    test('kAdhanVoices defaults to Ibrahim Madani bundled locally', () {
      final bundled = kAdhanVoices.where((v) => v.assetPath != null).toList();
      expect(bundled.length, greaterThanOrEqualTo(1));
      expect(kAdhanVoices.first.id, kDefaultBundledAdhanVoiceId);
      expect(kDefaultBundledAdhanVoiceId, 'adhan_ibrahim_madani');
      expect(bundled.any((v) => v.id == 'adhan_ibrahim_madani'), isTrue);

      final downloadable = kAdhanVoices
          .where((v) => !v.isSystemDefault && v.assetPath == null)
          .toList();
      expect(downloadable, isNotEmpty);
      for (final v in downloadable) {
        expect(v.remoteUrl, isNotNull);
        expect(v.remoteUrl, startsWith('https://github.com/'));
      }
    });

    test('Excused Mode freezes prayer streaks and resumes without breaking', () async {
      // Simulate 5-day streak ending 2026-12-10
      for (var day = 6; day <= 10; day++) {
        await repo.bumpCategoryStreakIfNewDay(
          UserCategories.fajr,
          onDay: DateTime(2026, 12, day),
        );
      }
      expect(repo.streakDaysFor(UserCategories.fajr), 5);

      // Turn on Excused Mode Dec 11 .. Dec 17
      await repo.setExcusedModeEnabled(true, now: DateTime(2026, 12, 11));
      expect(
        repo.activeStreakDaysFor(
          UserCategories.fajr,
          now: DateTime(2026, 12, 15),
        ),
        5,
      );

      // Disable Excused Mode on Dec 17 and resume praying on Dec 17
      await repo.setExcusedModeEnabled(false, now: DateTime(2026, 12, 17));
      expect(
        repo.activeStreakDaysFor(
          UserCategories.fajr,
          now: DateTime(2026, 12, 18),
        ),
        5,
      );

      await repo.bumpCategoryStreakIfNewDay(
        UserCategories.fajr,
        onDay: DateTime(2026, 12, 18),
      );
      expect(repo.streakDaysFor(UserCategories.fajr), 6);

      // Unexcused gap breaks streak back to 1
      await repo.bumpCategoryStreakIfNewDay(
        UserCategories.fajr,
        onDay: DateTime(2026, 12, 21),
      );
      expect(repo.streakDaysFor(UserCategories.fajr), 1);
    });

    test('detectSmartBlessedDayWindow handles Friday, Mon/Thu fasting, and Excused Mode', () {
      // Thursday 2026-12-17 evening after Maghrib (18:30)
      final thuEve = detectSmartBlessedDayWindow(
        now: DateTime(2026, 12, 17, 18, 30),
      );
      expect(thuEve?.type, BlessedWindowType.fridayNightAndDay);
      expect(thuEve?.isInLastHourBeforeMaghrib, isFalse);

      // Friday 2026-12-18 at 16:45 (between Asr and Maghrib -> response hour)
      final friLastHour = detectSmartBlessedDayWindow(
        now: DateTime(2026, 12, 18, 16, 45),
      );
      expect(friLastHour?.type, BlessedWindowType.fridayNightAndDay);
      expect(friLastHour?.isInLastHourBeforeMaghrib, isTrue);

      // Friday evening after Maghrib (19:00) -> hidden
      expect(
        detectSmartBlessedDayWindow(now: DateTime(2026, 12, 18, 19, 0)),
        isNull,
      );

      // Sunday 2026-12-20 afternoon at 16:00 (after Asr) -> Monday fasting
      final sunEve = detectSmartBlessedDayWindow(
        now: DateTime(2026, 12, 20, 16, 0),
      );
      expect(sunEve?.type, BlessedWindowType.monThuFasting);
      expect(sunEve?.fastingDayLabel, 'الإثنين');

      // Monday 2026-12-21 after Fajr (06:00) -> hidden
      expect(
        detectSmartBlessedDayWindow(now: DateTime(2026, 12, 21, 6, 0)),
        isNull,
      );

      // Wednesday 2026-12-23 at 16:00 -> hidden when Excused Mode is ON
      expect(
        detectSmartBlessedDayWindow(
          now: DateTime(2026, 12, 23, 16, 0),
          excusedModeEnabled: true,
        ),
        isNull,
      );
    });

    test('SM-2 page review calculates intervals and splits Today Review queue cleanly', () async {
      final today = DateTime(2026, 12, 18);

      // New page mastered multiple times -> progresses through SM-2 buckets
      var rec = HifzPageReviewRecord(page: 2, nextReviewAt: today);
      expect(rec.bucket, PageReviewBucket.newHifz);

      rec = rec.applyGrade(PageReviewGrade.mastered, now: today);
      expect(rec.intervalDays, 2);
      expect(rec.bucket, PageReviewBucket.newHifz);

      rec = rec.applyGrade(
        PageReviewGrade.mastered,
        now: today.add(const Duration(days: 2)),
      );
      expect(rec.intervalDays, 6);
      expect(rec.bucket, PageReviewBucket.nearReview);

      rec = rec.applyGrade(
        PageReviewGrade.mastered,
        now: today.add(const Duration(days: 8)),
      );
      expect(rec.intervalDays, greaterThanOrEqualTo(14));
      expect(rec.bucket, PageReviewBucket.farReview);

      // Needs repeat resets back to 1-day interval & newHifz
      rec = rec.applyGrade(
        PageReviewGrade.needsRepeat,
        now: today.add(const Duration(days: 24)),
      );
      expect(rec.intervalDays, 1);
      expect(rec.repetitions, 0);
      expect(rec.bucket, PageReviewBucket.newHifz);

      // Breakdown categorizes due pages properly
      final breakdown = buildTodayReviewBreakdown({
        1: HifzPageReviewRecord(page: 1, nextReviewAt: today),
        5: HifzPageReviewRecord(
          page: 5,
          lastReviewedAt: today.subtract(const Duration(days: 6)),
          nextReviewAt: today,
          intervalDays: 6,
          repetitions: 2,
        ),
        10: HifzPageReviewRecord(
          page: 10,
          lastReviewedAt: today.subtract(const Duration(days: 15)),
          nextReviewAt: today,
          intervalDays: 15,
          repetitions: 3,
        ),
        12: HifzPageReviewRecord(
          page: 12,
          lastReviewedAt: today,
          nextReviewAt: today.add(const Duration(days: 5)),
          intervalDays: 5,
          repetitions: 2,
        ),
      }, now: today);

      expect(breakdown.newHifz.map((e) => e.page), [1]);
      expect(breakdown.nearReview.map((e) => e.page), [5]);
      expect(breakdown.farReview.map((e) => e.page), [10]);
      expect(breakdown.totalDue, 3);
      expect(breakdown.totalTracked, 4);
    });
  });
}
