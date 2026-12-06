import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/core/data/user/user_database.dart';
import 'package:humam_app/core/data/user/user_prefs.dart';
import 'package:humam_app/core/data/user/user_providers.dart';
import 'package:humam_app/core/data/user/user_repository.dart';
import 'package:humam_app/features/more/widgets/hourly_dhikr_section.dart';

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

  tearDown(() => userDb.close());

  Widget wrap() => ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userRepositoryProvider.overrideWithValue(userRepo),
      userPrefsProvider.overrideWithValue(UserPrefs(userRepo)),
    ],
    child: const MaterialApp(
      home: Scaffold(
        body: Padding(padding: EdgeInsets.all(16), child: HourlyDhikrSection()),
      ),
    ),
  );

  testWidgets('يعرض المستويات الثلاثة وعدد الإشعارات اليومي', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.text('أذكار وأدعية دورية'), findsOneWidget);
    expect(find.text('خفيف'), findsOneWidget);
    expect(find.text('متوسط'), findsOneWidget);
    expect(find.text('مكثف'), findsOneWidget);
    expect(find.text('١ في الساعة'), findsOneWidget);
    expect(find.text('٢ في الساعة'), findsOneWidget);
    expect(find.text('٤ في الساعة'), findsOneWidget);
    expect(find.text('≈ ١٦ إشعاراً يومياً'), findsOneWidget);
  });

  testWidgets('عند التعطيل تختفي الفترة والمستويات', (tester) async {
    await userRepo.setHourlyDhikr(enabled: false);

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.text('أذكار وأدعية دورية'), findsOneWidget);
    expect(find.text('مستوى التذكير'), findsNothing);
    expect(find.text('خفيف'), findsNothing);
    expect(find.text('≈ ١٦ إشعاراً يومياً'), findsNothing);
  });
}
