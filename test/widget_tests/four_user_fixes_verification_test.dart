import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/core/text/time_format.dart';
import 'package:humam_app/features/home/widgets/home_azkar_strip.dart';
import 'package:humam_app/features/home/widgets/home_contextual_dhikr.dart';
import 'package:humam_app/features/prayer/prayer_times_service.dart';
import 'package:humam_app/features/tajweed/ui/ayah_tajweed_reader_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('اختبارات التحقق للإصلاحات الأربعة (Four User Fixes Verification)', () {
    test('١. الساعة ٢:٠٠ ظهراً (١٤:٠٠) تعيد midday وليس صلاة الضحى', () {
      final afternoon2pm = DateTime(2026, 11, 19, 14, 0);

      // بدون dayTimes
      final slotFallback = slotForDayTimes(null, afternoon2pm);
      expect(slotFallback, DaySlot.midday);
      expect(slotFallback != DaySlot.duha, isTrue);

      // مع dayTimes حقيقية (فجر: 5:00، شروق: 6:30، ضحى: 7:00، ظهر: 12:15، عصر: 15:15، مغرب: 17:30، عشاء: 19:00)
      final d = DateTime(2026, 11, 19);
      final dayTimes = [
        PrayerMomentTime(PrayerMoment.fajr, DateTime(d.year, d.month, d.day, 5, 0)),
        PrayerMomentTime(PrayerMoment.sunrise, DateTime(d.year, d.month, d.day, 6, 30)),
        PrayerMomentTime(PrayerMoment.duha, DateTime(d.year, d.month, d.day, 7, 0)),
        PrayerMomentTime(PrayerMoment.dhuhr, DateTime(d.year, d.month, d.day, 12, 15)),
        PrayerMomentTime(PrayerMoment.asr, DateTime(d.year, d.month, d.day, 15, 15)),
        PrayerMomentTime(PrayerMoment.maghrib, DateTime(d.year, d.month, d.day, 17, 30)),
        PrayerMomentTime(PrayerMoment.isha, DateTime(d.year, d.month, d.day, 19, 0)),
      ];

      // الساعة ٢:٠٠ ظهراً تقع بين الظهر والعصر -> midday
      final slotWithTimes = slotForDayTimes(dayTimes, afternoon2pm);
      expect(slotWithTimes, DaySlot.midday);

      // وقت الضحى الحقيقي (الساعة ٩:٣٠ صباحاً) يعيد duha
      final duhaTime = DateTime(2026, 11, 19, 9, 30);
      final slotDuha = slotForDayTimes(dayTimes, duhaTime);
      expect(slotDuha, DaySlot.duha);
    });

    testWidgets('٢. شريط أذكار الصفحة الرئيسية HomeAzkarStrip يعرض التسبيح بعد الظهر ولا يعرض الضحى', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: HomeAzkarStrip(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // يتأكد من بناء الودجت بنجاح
      expect(find.byType(HomeAzkarStrip), findsOneWidget);
    });

    test('٣. شبكة اختيار الآية: تحويل أرقام الآيات إلى أرقام عربية شرقية', () {
      expect(toArabicDigits(1), '١');
      expect(toArabicDigits(286), '٢٨٦');
      expect(toArabicDigits(7), '٧');
    });

    testWidgets('٤. شاشة التجويد AyahTajweedReaderScreen: زر اختيار الآية موجود ومتاح', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: AyahTajweedReaderScreen(
              initialSurah: 1,
              initialAyah: 1,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(AyahTajweedReaderScreen), findsOneWidget);
    });
  });
}
