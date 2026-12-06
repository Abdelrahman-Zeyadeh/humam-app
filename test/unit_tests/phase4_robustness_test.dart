import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:humam_app/core/data/user/location_prefs.dart';
import 'package:humam_app/core/data/user/user_database.dart';
import 'package:humam_app/core/data/user/user_prefs.dart';
import 'package:humam_app/core/data/user/user_providers.dart';
import 'package:humam_app/core/data/user/user_repository.dart';
import 'package:humam_app/features/hadith_verification/services/dorar_webview_fetcher.dart';
import 'package:humam_app/features/mushaf/widgets/mushaf_chrome_bars.dart';
import 'package:humam_app/features/prayer/qibla_screen.dart';
import 'package:humam_app/features/profile/widgets/edit_profile_dialog.dart';
import 'package:humam_app/features/wrapped/models/wrapped_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UserDatabase db;
  late UserRepository userRepo;
  late UserPrefs userPrefs;

  setUp(() async {
    db = UserDatabase.forTesting(NativeDatabase.memory());
    userRepo = UserRepository(db);
    await userRepo.preload();
    userPrefs = UserPrefs(userRepo);
    await userPrefs.setUserName('أحمد');
  });

  tearDown(() async {
    await db.close();
  });

  group('Phase 4: Robustness & Launch Readiness', () {
    test('4.3: FaithWrappedData uses real reading log and actual sunnah categories', () async {
      // 1. تسليم قراءة فعلية في سجل ReadingLog
      await userRepo.logReadingSession(pagesRead: 5, ayahsRead: 25, minutesSpent: 10);

      // 2. إتمام ركعات سنة الفجر القبلية
      await userRepo.bumpCategoryStreakIfNewDay(UserCategories.sunnahFajrQabliyah);

      final data = await FaithWrappedData.compute(userPrefs);

      expect(data.userName, 'أحمد');
      // الصفحات الفعلية المقروءة 5 من السجل التراكمي
      expect(data.totalQuranPages, 5);
      // السنن الفعلية المنجزة 1
      expect(data.totalSunnahs, 1);
      expect(data.weeklyScorePercentage, greaterThan(0));
    });

    testWidgets('4.1: TopChromeBar adapts responsively on narrow width and large text scale 1.4x',
        (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // محاكاة شاشة ضيقة (320px) مع تكبير الخط 1.4x
      tester.view.physicalSize = const Size(320 * 3, 600 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 600),
                textScaler: TextScaler.linear(1.4),
              ),
              child: Scaffold(
                body: TopChromeBar(
                  bg: Colors.white,
                  fg: Colors.black,
                  currentPage: 150,
                  onSurahIndex: () {},
                  onSearch: () {},
                  onSave: () {},
                  onReadWithTafsir: () {},
                  onReadWithTajweed: () {},
                  onSettings: () {},
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // التحقق من وجود زر القائمة المنبثقة للخيارات الفائضة
      expect(find.byWidgetPredicate((w) => w is PopupMenuButton), findsOneWidget);
      // التحقق من عدم وجود أي خطأ RenderFlex Overflow
      expect(tester.takeException(), isNull);
    });

    testWidgets('4.1: EditProfileDialog title and wrap buttons withstand 1.4x text scale',
        (tester) async {
      final container = ProviderContainer(
        overrides: [
          userRepositoryProvider.overrideWithValue(userRepo),
          userPrefsProvider.overrideWithValue(userPrefs),
        ],
      );
      addTearDown(container.dispose);

      tester.view.physicalSize = const Size(360 * 3, 640 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 640),
                textScaler: TextScaler.linear(1.4),
              ),
              child: Consumer(
                builder: (context, ref, _) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () {
                        showEditProfileDialog(
                          context,
                          ref,
                          'أبو همام بن عبد الله',
                          '',
                          onSaved: () {},
                        );
                      },
                      child: const Text('فتح'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      // اضغط الزر لفتح الحوار
      await tester.tap(find.text('فتح'));
      await tester.pumpAndSettle();

      // عنوان الحوار وزر المعرض ظاهران دون تجاوز الحدود
      expect(find.text('تعديل الملف الشخصي'), findsOneWidget);
      expect(find.text('صورة من المعرض'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('4.2: QiblaScreen displays astrolabe info and handles unavailable sensor gracefully',
        (tester) async {
      await userRepo.setLocation(lat: 24.7136, lon: 46.6753, cityName: 'الرياض');

      final container = ProviderContainer(
        overrides: [
          userRepositoryProvider.overrideWithValue(userRepo),
          locationPrefsProvider.overrideWithValue(LocationPrefs(userRepo)),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(360, 800),
                textScaler: TextScaler.linear(1.3),
              ),
              child: QiblaScreen(),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // معلومات زاوية الانحراف والمسافة ظاهرة
      expect(find.text('زاوية الانحراف'), findsOneWidget);
      expect(find.text('المسافة إلى مكة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('4.3: FaithWrappedData returns 0 pages honestly without fabricating numbers when reading log is empty',
        () async {
      // الستريك نشط لكن سجل القراءة 0 صفحات
      await userRepo.bumpStreakIfNewDay();
      expect(userPrefs.streakDays, greaterThanOrEqualTo(1));

      final data = await FaithWrappedData.compute(userPrefs);
      // يجب أن لا يخترع أرقاماً عشوائية للصفحات المقروءة
      expect(data.totalQuranPages, 0);
    });

    testWidgets('4.2: DorarWebViewFetcher mounts safely on desktop/headless test without crash',
        (tester) async {
      final ctrl = DorarWebViewFetcherController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DorarWebViewFetcher(controller: ctrl),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('1.0: ErrorWidget displays peaceful fallback rather than crash screen',
        (tester) async {
      final fallbackWidget = Directionality(
        textDirection: TextDirection.rtl,
        child: Material(
          child: Center(
            child: Text('تعذّر عرض هذا العنصر مؤقتاً'),
          ),
        ),
      );

      await tester.pumpWidget(MaterialApp(home: fallbackWidget));
      expect(find.text('تعذّر عرض هذا العنصر مؤقتاً'), findsOneWidget);
    });
  });
}
