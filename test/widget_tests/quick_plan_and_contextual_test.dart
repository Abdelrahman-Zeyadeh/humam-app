import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/features/home/widgets/home_quick_plan_card.dart';
import 'package:humam_app/features/home/widgets/home_contextual_dhikr.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('بطاقة الخطة السريعة: التبديل بين دقيقة و٥ دقائق و١٥ دقيقة وتفعيل الإنجاز', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final now = DateTime(2026, 10, 22, 7, 30); // وقت الصباح
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: HomeQuickPlanCard(now: now),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // التحقق من وجود الشرائح الثلاث
    expect(find.text('خطتك اليومية الآن'), findsOneWidget);
    expect(find.text('1 د'), findsOneWidget);
    expect(find.text('5 د'), findsOneWidget);
    expect(find.text('15 د'), findsOneWidget);

    // الضغط على ١ دقيقة
    await tester.tap(find.text('1 د'));
    await tester.pumpAndSettle();
    expect(find.text('سيد الاستغفار'), findsOneWidget);

    // الضغط على ١٥ دقيقة
    await tester.tap(find.text('15 د'));
    await tester.pumpAndSettle();
    expect(find.text('ربع حزب وتدبر عميق'), findsOneWidget);

    // الضغط على زر إكمال خطوة اليوم
    expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.check_circle_outline_rounded));
    await tester.pumpAndSettle();

    // يجب أن تتغير الحالة إلى تمت بنجاح
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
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
