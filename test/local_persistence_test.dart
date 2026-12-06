// اختبارات استمرارية التخزين المحلي (المرحلة ٥ من خطة الإصلاح):
// ٥-٢ تقدّم الأذكار يُحفظ فعلياً بـSharedPreferences ويبقى بعد إغلاق
// التطبيق (حاوية جديدة)، ويُصفَّر عند تغيّر اليوم. ٥-٥ مفضلة الإذاعات
// تُحفظ وتُقرأ بنفس الطريقة.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:humam_app/core/data/user/user_prefs.dart';
import 'package:humam_app/features/azkar/azkar_progress.dart';
import 'package:humam_app/features/azkar/azkar_repository.dart';
import 'package:humam_app/features/radio/radio_audio_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _containerWith(SharedPreferences prefs) async {
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('تقدّم الأذكار (٥-٢)', () {
    test('التقدّم يبقى بعد "إعادة تشغيل" التطبيق (حاوية جديدة)', () async {
      final prefs = await SharedPreferences.getInstance();
      final c1 = await _containerWith(prefs);
      c1.read(azkarProgressProvider.notifier).tap(AzkarPeriod.morning, 1, 3);
      c1.read(azkarProgressProvider.notifier).complete(AzkarPeriod.evening, 2);

      final c2 = await _containerWith(prefs);
      expect(
        c2.read(azkarProgressProvider.notifier).remainingFor(
          AzkarPeriod.morning,
          1,
          3,
        ),
        2,
      );
      expect(
        c2.read(azkarProgressProvider.notifier).remainingFor(
          AzkarPeriod.evening,
          2,
          3,
        ),
        0,
      );
    });

    test('تقدّم مسجَّل بتاريخ أمس يُتجاهَل (يبدأ اليوم من جديد)', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'azkar_progress_v1',
        '{"date":"2020-01-01","entries":{"morning:1":0}}',
      );
      final c = await _containerWith(prefs);
      expect(
        c.read(azkarProgressProvider.notifier).remainingFor(
          AzkarPeriod.morning,
          1,
          3,
        ),
        3,
      );
      expect(c.read(azkarProgressProvider), isEmpty);
    });

    test('resetPeriod يصفّر فترة واحدة فقط دون الأخرى', () async {
      final prefs = await SharedPreferences.getInstance();
      final c = await _containerWith(prefs);
      final notifier = c.read(azkarProgressProvider.notifier);
      notifier.complete(AzkarPeriod.morning, 1);
      notifier.complete(AzkarPeriod.evening, 1);

      notifier.resetPeriod(AzkarPeriod.morning);
      expect(notifier.remainingFor(AzkarPeriod.morning, 1, 3), 3);
      expect(notifier.remainingFor(AzkarPeriod.evening, 1, 3), 0);
    });

    test('بيانات تخزين فاسدة لا تكسر البناء (تقدّم فارغ)', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('azkar_progress_v1', 'ليس JSON صالحاً');
      final c = await _containerWith(prefs);
      expect(c.read(azkarProgressProvider), isEmpty);
    });
  });

  group('مفضلة الإذاعات (٥-٥)', () {
    test('التبديل يضيف/يزيل ويبقى بعد إعادة التشغيل', () async {
      final prefs = await SharedPreferences.getInstance();
      final c1 = await _containerWith(prefs);
      final n1 = c1.read(radioFavoriteStationIdsProvider.notifier);
      n1.toggle('saudi_radio');
      n1.toggle('cairo_radio');
      n1.toggle('saudi_radio');
      expect(c1.read(radioFavoriteStationIdsProvider), {'cairo_radio'});

      final c2 = await _containerWith(prefs);
      expect(c2.read(radioFavoriteStationIdsProvider), {'cairo_radio'});
    });
  });
}
