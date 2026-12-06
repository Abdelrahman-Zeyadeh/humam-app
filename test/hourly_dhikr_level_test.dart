import 'package:flutter_test/flutter_test.dart';
import 'package:humam_app/features/notifications/hourly_dhikr_levels.dart';

void main() {
  group('HourlyDhikrLevel', () {
    test('الفترات الثلاث: ساعة / نصف ساعة / ربع ساعة', () {
      expect(HourlyDhikrLevel.light.minutes, 60);
      expect(HourlyDhikrLevel.medium.minutes, 30);
      expect(HourlyDhikrLevel.intensive.minutes, 15);
    });

    test('عدد الإشعارات في الساعة لكل مستوى', () {
      expect(HourlyDhikrLevel.light.notificationsPerHour, 1);
      expect(HourlyDhikrLevel.medium.notificationsPerHour, 2);
      expect(HourlyDhikrLevel.intensive.notificationsPerHour, 4);
    });

    test('المطابقة التامة للفواصل المعروفة', () {
      expect(HourlyDhikrLevel.exactForMinutes(60), HourlyDhikrLevel.light);
      expect(HourlyDhikrLevel.exactForMinutes(30), HourlyDhikrLevel.medium);
      expect(HourlyDhikrLevel.exactForMinutes(15), HourlyDhikrLevel.intensive);
      expect(HourlyDhikrLevel.exactForMinutes(45), isNull);
      expect(HourlyDhikrLevel.exactForMinutes(120), isNull);
    });

    test('تطبيع الفواصل القديمة لأقرب مستوى', () {
      expect(HourlyDhikrLevel.nearestForMinutes(120), HourlyDhikrLevel.light);
      expect(HourlyDhikrLevel.nearestForMinutes(180), HourlyDhikrLevel.light);
      expect(HourlyDhikrLevel.nearestForMinutes(240), HourlyDhikrLevel.light);
      expect(HourlyDhikrLevel.nearestForMinutes(45), HourlyDhikrLevel.light);
      expect(
        HourlyDhikrLevel.nearestForMinutes(20),
        HourlyDhikrLevel.intensive,
      );
      expect(HourlyDhikrLevel.nearestForMinutes(59), HourlyDhikrLevel.light);
    });

    test('العدد اليومي ضمن ٨ صباحاً – ١١ مساءً', () {
      expect(
        HourlyDhikrLevel.light.dailyNotificationCount(
          startHour: 8,
          endHour: 23,
        ),
        16,
      );
      expect(
        HourlyDhikrLevel.medium.dailyNotificationCount(
          startHour: 8,
          endHour: 23,
        ),
        32,
      );
      expect(
        HourlyDhikrLevel.intensive.dailyNotificationCount(
          startHour: 8,
          endHour: 23,
        ),
        64,
      );
    });

    test('نافذة مقلوبة تعطي صفراً', () {
      expect(
        HourlyDhikrLevel.light.dailyNotificationCount(
          startHour: 23,
          endHour: 8,
        ),
        0,
      );
    });
  });
}
