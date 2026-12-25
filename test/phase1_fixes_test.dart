import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/core/data/user/dashboard_prefs.dart';
import 'package:humam_app/core/data/user/user_database.dart';
import 'package:humam_app/core/data/user/user_prefs.dart';
import 'package:humam_app/core/data/user/user_repository.dart';
import 'package:humam_app/features/prayer/prayer_times_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 1 fixes', () {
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

    test('selecting muezzin for one prayer leaves other prayers untouched', () async {
      await repo.setAdhanVoiceId('adhan_madinah');
      await repo.setAdhanVoiceFor('asr', 'adhan_makkah');

      expect(repo.adhanVoiceFor('asr'), 'adhan_makkah');
      expect(repo.adhanVoiceFor('fajr'), 'adhan_madinah');
      expect(repo.adhanVoiceFor('dhuhr'), 'adhan_madinah');
      expect(repo.adhanVoiceFor('maghrib'), 'adhan_madinah');
      expect(repo.adhanVoiceFor('isha'), 'adhan_madinah');
      expect(repo.adhanVoiceId, 'adhan_madinah');
    });

    test('prayerLogicalDateKey stays on previous day until Fajr', () {
      const lat = 21.4225;
      const lon = 39.8262;
      const methodKey = 'umm_al_qura';

      final afterMidnightBeforeFajr = DateTime(2026, 12, 18, 1, 30);
      final afterFajr = DateTime(2026, 12, 18, 6, 30);

      expect(
        prayerLogicalDateKey(
          lat: lat,
          lon: lon,
          methodKey: methodKey,
          now: afterMidnightBeforeFajr,
        ),
        '2026-12-17',
      );
      expect(
        prayerLogicalDateKey(
          lat: lat,
          lon: lon,
          methodKey: methodKey,
          now: afterFajr,
        ),
        '2026-12-18',
      );
    });

    test('deleted Hifz plan stays deleted across cloud merges', () async {
      final plan = await repo.startHifzPlan(fromAyahId: 1, toAyahId: 7);
      final createdIso = plan.createdAt.toIso8601String();

      await repo.cancelHifzPlan(plan.id);
      expect(repo.hifzPlans, isEmpty);

      final deletedTokens = await repo.getDeletedHifzCreatedDates();
      expect(deletedTokens, contains(createdIso));

      await repo.mergeHifzPlansFromCloud([
        {
          'fromAyahId': plan.fromAyahId,
          'toAyahId': plan.toAyahId,
          'currentAyahId': plan.currentAyahId,
          'createdAt': createdIso,
        },
      ]);
      expect(repo.hifzPlans, isEmpty);

      // Even if deleted token list is cleared locally, inactive DB row prevents return
      final sp = await SharedPreferences.getInstance();
      await sp.remove('deleted_hifz_created_dates');
      await repo.mergeHifzPlansFromCloud([
        {
          'fromAyahId': plan.fromAyahId,
          'toAyahId': plan.toAyahId,
          'currentAyahId': plan.currentAyahId,
          'createdAt': createdIso,
        },
      ]);
      expect(repo.hifzPlans, isEmpty);
    });

    test('dashboardCardsPrefsProvider toggles and migrates cleanly', () async {
      SharedPreferences.setMockInitialValues({
        'dashboard_custom_cards_v1': ['prayer_hero', 'daily_hadith_name'],
      });
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final cards = container.read(dashboardCardsPrefsProvider);
      expect(cards, contains('prayer_hero'));
      expect(cards, contains('daily_hadith_name'));
      expect(cards, isNot(contains('khatma_card')));

      await container.read(dashboardCardsPrefsProvider.notifier).toggle('azkar_strip');
      expect(container.read(dashboardCardsPrefsProvider), isNot(contains('azkar_strip')));
    });
  });
}
