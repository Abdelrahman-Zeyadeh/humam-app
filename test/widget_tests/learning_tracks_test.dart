import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/features/learning/learning_tracks_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildTestWidget() {
    return const ProviderScope(
      child: MaterialApp(
        home: LearningTracksScreen(),
      ),
    );
  }

  testWidgets('عرض مسارات التعلم الأربعة بشكل سليم', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(buildTestWidget());
    await tester.pumpAndSettle();

    expect(find.text('مسارات التعلم اليومية'), findsOneWidget);
    expect(find.text('قبسات من السيرة النبوية'), findsOneWidget);
    expect(find.text('30 يوماً مع أسماء الله الحسنى'), findsOneWidget);
    expect(find.text('أحكام التجويد الميسّرة'), findsOneWidget);
    expect(find.text('الأربعون النووية في 40 يوماً'), findsOneWidget);
  });

  testWidgets('فتح درس اليوم الأول وإكماله يحدّث التقدم', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(buildTestWidget());
    await tester.pumpAndSettle();

    // نفتح مسار السيرة
    await tester.tap(find.text('قبسات من السيرة النبوية'));
    await tester.pumpAndSettle();

    // التحقق من عنوان درس اليوم الأول
    expect(find.text('المولد الشريف والنشأة'), findsOneWidget);
    expect(find.text('أكملت درس اليوم ✓'), findsOneWidget);

    // نضغط على إكمال الدرس
    await tester.tap(find.text('أكملت درس اليوم ✓'));
    await tester.pumpAndSettle();

    // يجب أن ينتقل لدرس اليوم الثاني
    expect(find.text('وفاة الأم وكفالة الجد والعم'), findsOneWidget);
  });
}
