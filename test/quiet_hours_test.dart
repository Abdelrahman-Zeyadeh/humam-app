import 'package:flutter_test/flutter_test.dart';
import 'package:humam_app/features/notifications/quiet_hours.dart';

void main() {
  group('QuietHoursConfig', () {
    test('عند الإيقاف لا تحجب أي ساعة', () {
      const cfg = QuietHoursConfig(enabled: false, startHour: 22, endHour: 7);
      expect(cfg.containsHour(23), isFalse);
      expect(cfg.containsHour(3), isFalse);
    });

    test('تدعم الامتداد عبر منتصف الليل (22 إلى 7)', () {
      const cfg = QuietHoursConfig(enabled: true, startHour: 22, endHour: 7);
      expect(cfg.containsHour(21), isFalse);
      expect(cfg.containsHour(22), isTrue);
      expect(cfg.containsHour(23), isTrue);
      expect(cfg.containsHour(0), isTrue);
      expect(cfg.containsHour(6), isTrue);
      expect(cfg.containsHour(7), isFalse);
      expect(cfg.containsHour(12), isFalse);
    });

    test('تدعم فترة نهارية عادية (13 إلى 16)', () {
      const cfg = QuietHoursConfig(enabled: true, startHour: 13, endHour: 16);
      expect(cfg.containsHour(12), isFalse);
      expect(cfg.containsHour(13), isTrue);
      expect(cfg.containsHour(15), isTrue);
      expect(cfg.containsHour(16), isFalse);
    });

    test('تساوي البداية والنهاية لا يحجب اليوم كاملاً', () {
      const cfg = QuietHoursConfig(enabled: true, startHour: 9, endHour: 9);
      expect(cfg.containsHour(9), isFalse);
      expect(cfg.containsHour(15), isFalse);
    });
  });
}
