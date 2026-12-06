import 'package:flutter_test/flutter_test.dart';
import 'package:humam_app/features/prayer/adhan_voices.dart';

void main() {
  group('adhanVoiceById', () {
    test('يعيد الصوت المطابق عند وجوده', () {
      expect(adhanVoiceById('adhan_makkah').id, 'adhan_makkah');
      expect(adhanVoiceById('system').isSystemDefault, isTrue);
    });

    test('المعرّف غير المعروف يرجع لصوت النظام لا لأول مؤذن', () {
      final fallback = adhanVoiceById('legacy_removed_voice');
      expect(fallback.id, 'system');
      expect(fallback.isSystemDefault, isTrue);
    });
  });
}
