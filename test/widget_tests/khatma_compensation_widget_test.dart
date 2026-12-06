import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/core/data/user/user_database.dart';
import 'package:humam_app/core/data/user/user_prefs.dart';
import 'package:humam_app/core/data/user/user_providers.dart';
import 'package:humam_app/core/data/user/user_repository.dart';
import 'package:humam_app/features/khatma/khatma_screen.dart';

/// اختبار قبول خطة التعويض داخل شاشة الختمة: بطاقة التأخّر، اختيار الوتيرة،
/// ثم تفعيلها فعلياً في المستودع وظهور حالة التعويض النشطة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UserDatabase userDb;
  late UserRepository userRepo;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    userDb = UserDatabase.forTesting(NativeDatabase.memory());
    userRepo = UserRepository(userDb);
    await userRepo.preload();
  });

  tearDown(() async {
    await userDb.close();
  });

  Future<void> seedBehindPlan() async {
    final plan = await userRepo.startKhatma(30, startPage: 1);
    await userRepo.recordKhatmaPagesRead(plan.id, 1, 1);
    // خطة بدأت قبل ١٠ أيام — قراءة صفحة واحدة فقط = متأخّر بوضوح.
    await userDb
        .update(userDb.khatmaPlans)
        .write(
          KhatmaPlansCompanion(
            startDate: Value(
              DateTime.now().subtract(const Duration(days: 10)),
            ),
          ),
        );
    userRepo = UserRepository(userDb);
    await userRepo.preload();
  }

  Widget wrap() {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        userRepositoryProvider.overrideWithValue(userRepo),
      ],
      child: const MaterialApp(home: KhatmaScreen()),
    );
  }

  testWidgets('التأخّر يعرض بطاقة التعويض ويطلق خطة ٦ صفحات يوميًا', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await seedBehindPlan();
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.text('إعادة توزيع الورد'), findsOneWidget);
    expect(find.text('تعويض'), findsOneWidget);

    await tester.tap(find.text('تعويض'));
    await tester.pumpAndSettle();

    expect(find.text('خطة تعويض'), findsOneWidget);
    expect(find.text('٢'), findsOneWidget);
    expect(find.text('٤'), findsOneWidget);
    expect(find.text('٦'), findsOneWidget);
    expect(find.text('تاريخ الانتهاء الجديد'), findsOneWidget);

    await tester.tap(find.text('٦'));
    await tester.pump();
    await tester.tap(find.text('ابدأ خطة التعويض'));
    await tester.pumpAndSettle();

    final plan = userRepo.khatmaPlans.single;
    expect(plan.compensationPagesPerDay, 6);
    expect(plan.isCompensating, isTrue);
    expect(plan.todayTarget, 6);
    expect(find.text('إعادة توزيع الورد'), findsNothing);
    expect(
      find.textContaining('خطة التعويض نشطة — ٦ صفحات يوميًا'),
      findsOneWidget,
    );
  });

  testWidgets('إلغاء التعويض من الحالة النشطة يعيد الجدول الأصلي', (
    tester,
  ) async {
    await seedBehindPlan();
    final plan = userRepo.khatmaPlans.single;
    await userRepo.startKhatmaCompensation(plan.id, 4);

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(
      find.textContaining('خطة التعويض نشطة — ٤ صفحات يوميًا'),
      findsOneWidget,
    );

    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    expect(userRepo.khatmaPlans.single.isCompensating, isFalse);
    expect(find.textContaining('خطة التعويض نشطة'), findsNothing);
    // تعود بطاقة التوجيه لأن الجدول الأصلي ما زال متأخراً.
    expect(find.text('إعادة توزيع الورد'), findsOneWidget);
  });
}
