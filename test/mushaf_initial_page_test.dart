import 'package:flutter_test/flutter_test.dart';
import 'package:humam_app/features/mushaf/mushaf_settings.dart'
    show mushafInitialPageFor;

/// باج حقيقي: «تابع القراءة» من شاشة الختمة كان يفتح صفحة آخر قراءة عامة
/// لأن طلب قفز خارجي معلّق (`mushafJumpRequestProvider`) يغلب صفحة الخطة
/// الصريحة. هذه الاختبارات تثبّت أسبقية الصفحة الصريحة.
void main() {
  test('الصفحة الصريحة تتقدّم على أي طلب قفز معلّق', () {
    expect(
      mushafInitialPageFor(
        initialPage: 150,
        pendingJumpPage: 200,
        lastReadPage: 210,
      ),
      150,
    );
  });

  test('بلا صفحة صريحة يُحترم طلب القفز الحالي', () {
    expect(mushafInitialPageFor(pendingJumpPage: 200, lastReadPage: 210), 200);
  });

  test('بلا طلب قفز يبدأ من آخر قراءة عامة أو ١', () {
    expect(mushafInitialPageFor(lastReadPage: 42), 42);
    expect(mushafInitialPageFor(), 1);
  });
}
