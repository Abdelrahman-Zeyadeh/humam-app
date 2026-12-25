import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/features/home/widgets/home_contextual_dhikr.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('كبسولة الذكر السياقي يوم الجمعة تعرض سورة الكهف وساعة الاستجابة', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // صباح يوم الجمعة
    final fridayMorning = DateTime(2026, 10, 23, 9, 0); // 2026-10-23 is Friday
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: HomeContextualDhikr(dayTimes: null, now: fridayMorning),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // التحقق من ظهور سورة الكهف
    expect(find.textContaining('سورة الكهف والصلاة على النبي'), findsOneWidget);
  });
}
