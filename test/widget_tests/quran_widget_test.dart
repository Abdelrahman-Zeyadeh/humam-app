import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/core/data/quran/quran_database.dart';
import 'package:humam_app/core/data/quran/quran_providers.dart';
import 'package:humam_app/core/data/quran/quran_repository.dart';
import 'package:humam_app/core/data/quran/tafsir_edition_database.dart';
import 'package:humam_app/core/data/quran/tafsir_edition_registry.dart';
import 'package:humam_app/core/data/user/user_database.dart';
import 'package:humam_app/core/data/user/user_prefs.dart';
import 'package:humam_app/core/data/user/user_providers.dart';
import 'package:humam_app/core/data/user/user_repository.dart';
import 'package:humam_app/features/mushaf/ayah_actions_sheet.dart';
import 'package:humam_app/features/mushaf/ayah_share_sheet.dart';
import 'package:humam_app/features/mushaf/ayah_text_view_screen.dart';
import 'package:humam_app/features/mushaf/widgets/mushaf_chrome_bars.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UserDatabase userDb;
  late UserRepository userRepo;
  late SharedPreferences prefs;
  late QuranDatabase quranDb;
  late QuranRepository quranRepo;

  setUpAll(() {
    final dbFile = File(p.join(p.current, 'assets', 'quran', 'quran.db'));
    quranDb = QuranDatabase.forTesting(NativeDatabase(dbFile));
    final tafsirRegistry = TafsirEditionRegistry.forTesting(
      <String, TafsirEditionDatabase>{},
    );
    quranRepo = QuranRepository(quranDb, tafsirRegistry);
  });

  tearDownAll(() async {
    await quranDb.close();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    userDb = UserDatabase.forTesting(NativeDatabase.memory());
    userRepo = UserRepository(userDb);
    await userRepo.preload();
  });

  tearDown(() => userDb.close());

  testWidgets('شريط المصحف العلوي: عرض أدوات التحكم الأساسية ورقم الصفحة', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          userRepositoryProvider.overrideWithValue(userRepo),
          quranRepositoryProvider.overrideWithValue(quranRepo),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: TopChromeBar(
              bg: Colors.black87,
              fg: Colors.white,
              onSurahIndex: () {},
              onSearch: () {},
              onSave: () {},
              onReadWithTafsir: () {},
              onSettings: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      if (find.text('مشاركة القرآن الكريم').evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    // التحقق من أزرار وأدوات شريط التحكم
    expect(find.byTooltip('فهرس السور'), findsOneWidget);
    expect(find.byTooltip('بحث'), findsOneWidget);
    expect(find.byTooltip('قراءة مع التفسير'), findsOneWidget);
    expect(find.byTooltip('الإعدادات'), findsOneWidget);
  });

  testWidgets('شريط التنقل السفلي للمصحف: عرض شريط التنقل وأرقام الصفحات', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          userRepositoryProvider.overrideWithValue(userRepo),
          quranRepositoryProvider.overrideWithValue(quranRepo),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: BottomChromeBar(
              bg: Colors.black87,
              fg: Colors.white,
              currentPage: 1,
              onJump: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      if (find.text('مشاركة القرآن الكريم').evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    // التحقق من وجود شريط التنقل
    expect(find.byType(PageNavStrip), findsOneWidget);
    expect(find.text('1'), findsWidgets);
  });

  testWidgets('شيت خدمات الآية: التفسير المضمّن والتبديل بين التفاسير وزر المشاركة', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          userRepositoryProvider.overrideWithValue(userRepo),
          userPrefsProvider.overrideWithValue(UserPrefs(userRepo)),
          quranRepositoryProvider.overrideWithValue(quranRepo),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AyahActionsSheet(ayahId: 1),
          ),
        ),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      if (find.text('مشاركة القرآن الكريم').evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    // التحقق من وجود زر المشاركة بالاسم المحدث
    expect(find.text('مشاركة'), findsOneWidget);

    // التحقق من بطاقة التفسير
    expect(find.text('التفسير'), findsWidgets);

    // الضغط على التفسير لفتح شاشة التفسير والتدبر المستقلة
    await tester.tap(find.text('التفسير').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // التحقق من فتح شاشة التفسير المستقلة
    expect(find.byType(AyahTextViewScreen), findsOneWidget);
  });

  testWidgets('شيت مشاركة الآيات: الترويسة الأندلسية الملكية وتحديد النطاق', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          userRepositoryProvider.overrideWithValue(userRepo),
          userPrefsProvider.overrideWithValue(UserPrefs(userRepo)),
          quranRepositoryProvider.overrideWithValue(quranRepo),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AyahShareSheet(initialAyahId: 1),
          ),
        ),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      if (find.text('مشاركة القرآن الكريم').evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    // التحقق من الترويسة الملكية
    expect(find.text('مشاركة القرآن الكريم'), findsOneWidget);
    expect(find.text('صفحة كاملة'), findsOneWidget);
    expect(find.text('آيات محددة'), findsOneWidget);
  });
}
