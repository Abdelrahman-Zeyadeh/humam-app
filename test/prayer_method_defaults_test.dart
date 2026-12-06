import 'package:flutter_test/flutter_test.dart';
import 'package:humam_app/features/prayer/prayer_method_defaults.dart';

void main() {
  group('defaultCalculationMethodFor', () {
    test('يقترح أم القرى لمدن السعودية', () {
      expect(defaultCalculationMethodFor(cityName: 'مكة المكرمة'), 'ummAlQura');
      expect(
        defaultCalculationMethodFor(cityName: 'الرياض، السعودية'),
        'ummAlQura',
      );
    });

    test('يستخدم الطريقة الأردنية لعمّان', () {
      expect(defaultCalculationMethodFor(cityName: 'عمّان، الأردن'), 'jordan');
    });

    test('يستخدم الطريقة المصرية لمصر والسودان', () {
      expect(defaultCalculationMethodFor(cityName: 'القاهرة، مصر'), 'egyptian');
      expect(
        defaultCalculationMethodFor(cityName: 'الخرطوم، السودان'),
        'egyptian',
      );
    });

    test('يستخدم طريقة الخليج للإمارات', () {
      expect(
        defaultCalculationMethodFor(cityName: 'دبي، الإمارات'),
        'gulfRegion',
      );
    });

    test('يستخدم طريقة كراتشي لباكستان', () {
      expect(
        defaultCalculationMethodFor(cityName: 'كراتشي، باكستان'),
        'karachi',
      );
    });

    test('يستخدم طريقة رابطة العالم الإسلامي للمغرب', () {
      expect(
        defaultCalculationMethodFor(cityName: 'الدار البيضاء، المغرب'),
        'muslimWorldLeague',
      );
    });

    test('يرجع الافتراضي أم القرى عند جهل البلد', () {
      expect(defaultCalculationMethodFor(cityName: 'لندن'), 'ummAlQura');
      expect(defaultCalculationMethodFor(cityName: null), 'ummAlQura');
    });
  });
}
