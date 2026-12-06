import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/core/data/user/location_prefs.dart';
import 'package:humam_app/core/data/user/user_database.dart';
import 'package:humam_app/core/data/user/user_prefs.dart';
import 'package:humam_app/core/data/user/user_providers.dart';
import 'package:humam_app/core/data/user/user_repository.dart';
import 'package:humam_app/core/navigation/bottom_dock_padding_provider.dart';
import 'package:humam_app/core/widgets/search_highlight_text.dart';
import 'package:humam_app/features/azkar/azkar_full_repository.dart';
import 'package:humam_app/features/azkar/azkar_library_screen.dart';
import 'package:humam_app/features/azkar/azkar_progress.dart';
import 'package:humam_app/features/azkar/azkar_repository.dart';
import 'package:humam_app/features/azkar/azkar_screen.dart';

/// اختبارات قبول الحزمة ب — شاشة أذكار الصباح/المساء:
/// أول ذكر فوق الطية، تراجع ٥ ثوانٍ، ثم انسحاب سلس.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UserDatabase userDb;
  late UserRepository userRepo;
  late SharedPreferences prefs;

  const testAzkar = <Dhikr>[
    Dhikr(
      order: 1,
      content: 'ذكر تجريبي الأول',
      count: 3,
      rawType: 0,
    ),
    Dhikr(
      order: 2,
      content: 'ذكر تجريبي الثاني',
      count: 3,
      rawType: 0,
    ),
    Dhikr(
      order: 3,
      content: 'ذكر تجريبي الثالث',
      count: 3,
      rawType: 0,
    ),
  ];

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

  Widget buildScreen() {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        userRepositoryProvider.overrideWithValue(userRepo),
        userPrefsProvider.overrideWithValue(UserPrefs(userRepo)),
        locationPrefsProvider.overrideWithValue(LocationPrefs(userRepo)),
        azkarListProvider.overrideWith((ref) async => testAzkar),
      ],
      child: const MaterialApp(
        home: AzkarScreen(period: AzkarPeriod.morning),
      ),
    );
  }

  ProviderContainer containerOf(WidgetTester tester) {
    return ProviderScope.containerOf(
      tester.element(find.byType(AzkarScreen)),
    );
  }

  testWidgets('أول ذكر يظهر فوق الطية على شاشة ٤٣٠×٩٣٢', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    final firstDhikr = find.text('ذكر تجريبي الأول');
    expect(firstDhikr, findsOneWidget);

    // البطاقة الأولى مرسومة بالكامل داخل الشاشة بلا أي تمرير، وقريبة من
    // الأعلى (الرأس + شريط التقدّم فقط قبلها).
    final rect = tester.getRect(firstDhikr);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.top, lessThan(260));
    expect(rect.bottom, lessThan(932));
  });

  testWidgets('إنجاز ذكر يُظهر «تراجع» والتراجع يعيده فوراً', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    final container = containerOf(tester);
    container
        .read(azkarProgressProvider.notifier)
        .complete(AzkarPeriod.morning, 1);
    await tester.pump();

    // البطاقة باقية باهتة مع زر التراجع، لا تختفي فوراً.
    expect(find.text('ذكر تجريبي الأول'), findsOneWidget);
    expect(find.text('تراجع'), findsOneWidget);

    await tester.tap(find.text('تراجع'));
    await tester.pump();

    expect(find.text('ذكر تجريبي الأول'), findsOneWidget);
    expect(find.text('تراجع'), findsNothing);
    // إعادة الضبط تحذف المفتاح فيعود العداد للقيمة الأصلية (٣).
    expect(
      container
          .read(azkarProgressProvider.notifier)
          .remainingFor(AzkarPeriod.morning, 1, 3),
      3,
    );
  });

  testWidgets('الذكر المكتمل ينسحب بسلاسة بعد ٥ ثوانٍ', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    final container = containerOf(tester);
    container
        .read(azkarProgressProvider.notifier)
        .complete(AzkarPeriod.morning, 1);
    await tester.pump();

    expect(find.text('تراجع'), findsOneWidget);

    // قبل انتهاء المهلة لسا موجود.
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('ذكر تجريبي الأول'), findsOneWidget);

    // بعد المهلة ينسحب (AnimatedSize) ولا يبقى بالشجرة.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 320));

    expect(find.text('ذكر تجريبي الأول'), findsNothing);
    expect(find.text('تراجع'), findsNothing);

    // بقية الأذكار لم تتأثر.
    expect(find.text('ذكر تجريبي الثاني'), findsOneWidget);
  });

  testWidgets('بحث المكتبة يميّز الكلمة في العنوان ومقتطف الذكر', (tester) async {
    const categories = <AzkarLibraryCategory>[
      AzkarLibraryCategory(
        id: 7,
        title: 'ذكر الله',
        items: [
          AzkarLibraryItem(text: 'لا إله إلا الله وحده لا شريك له', count: 1),
        ],
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          userRepositoryProvider.overrideWithValue(userRepo),
          userPrefsProvider.overrideWithValue(UserPrefs(userRepo)),
          locationPrefsProvider.overrideWithValue(LocationPrefs(userRepo)),
          bottomDockPaddingProvider.overrideWithValue(0),
          azkarLibraryProvider.overrideWith((ref) async => categories),
        ],
        child: const MaterialApp(home: AzkarLibraryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'الله');
    await tester.pumpAndSettle();

    // قسم واحد فقط يطابق: عنوانه «ذكر الله» ومقتطفه أول ذكر مطابق.
    final highlights = tester
        .widgetList<SearchHighlightText>(find.byType(SearchHighlightText))
        .toList();
    expect(highlights, hasLength(2));
    expect(highlights.map((w) => w.query), everyElement('الله'));
    expect(highlights[0].text, 'ذكر الله');
    expect(highlights[1].text, 'لا إله إلا الله وحده لا شريك له');

    // الكلمة المميّزة داخل المقتطف مرسومة داخل WidgetSpan ملوّن.
    expect(find.text('الله'), findsWidgets);
  });
}
