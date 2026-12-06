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
import 'package:humam_app/core/data/tajweed/tajweed_color_legends.dart';
import 'package:humam_app/core/data/tajweed/tajweed_data.dart';
import 'package:humam_app/core/data/user/user_prefs.dart';
import 'package:humam_app/features/tajweed/ui/tajweed_screen.dart';

/// اختبارات التجويد: أحكام التجويد، علامات الوقف، التدرّب، ودليل الألوان
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late QuranDatabase quranDb;
  late QuranRepository quranRepo;
  late SharedPreferences prefs;

  setUpAll(() {
    quranDb = QuranDatabase.forTesting(
      NativeDatabase(File(p.join(p.current, 'assets', 'quran', 'quran.db'))),
    );
    quranRepo = QuranRepository(
      quranDb,
      TafsirEditionRegistry.forTesting(<String, TafsirEditionDatabase>{}),
    );
  });

  tearDownAll(() async {
    await quranDb.close();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Widget wrap() {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        quranRepositoryProvider.overrideWithValue(quranRepo),
      ],
      child: const MaterialApp(
        home: TajweedScreen(),
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('التجويد: يفتح على أحكام التجويد ويعرض القواعد بوضوح', (tester) async {
    await tester.pumpWidget(wrap());
    await settle(tester);

    expect(find.text('أحكام التجويد'), findsOneWidget);
    expect(find.text('علامات الوقف'), findsOneWidget);
    expect(find.text('تدرّب'), findsOneWidget);

    expect(find.text(TajweedData.allRules.first.title), findsOneWidget);
  });

  testWidgets('التجويد: دليل الألوان يعرض السبعة مع أمثلتها', (tester) async {
    tester.view.physicalSize = const Size(430, 1500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(wrap());
    await settle(tester);

    await tester.tap(find.byTooltip('دليل ألوان التجويد'));
    await tester.pumpAndSettle();

    expect(find.text('دليل ومفتاح ألوان التجويد'), findsOneWidget);
    for (final legend in kTajweedColorLegends) {
      expect(
        find.text(legend.title),
        findsOneWidget,
        reason: 'اللون «${legend.shortLabel}» يجب أن يظهر بالدليل',
      );
    }
    expect(
      find.text('مثال: ${kTajweedColorLegends.first.example}'),
      findsOneWidget,
    );

    // الضغط على لون يفتح مثاله بحجم أكبر.
    await tester.tap(find.text(kTajweedColorLegends.first.title));
    await tester.pumpAndSettle();
    expect(find.text('تم'), findsOneWidget);
  });

  testWidgets('التجويد: تبويبا الأحكام وعلامات الوقف يعملان', (tester) async {
    await tester.pumpWidget(wrap());
    await settle(tester);

    expect(find.text(TajweedData.allRules.first.title), findsOneWidget);

    await tester.tap(find.text('علامات الوقف'));
    await tester.pumpAndSettle();
    expect(find.text(TajweedData.stopMarks.first.name), findsOneWidget);
  });

  testWidgets('التجويد: تبويب تدرّب يعرض سؤالاً ويصحّح الإجابة', (tester) async {
    final firstRule = TajweedData.allRules.firstWhere(
      (r) => r.examples.isNotEmpty,
    );

    await tester.pumpWidget(wrap());
    await settle(tester);

    await tester.tap(find.text('تدرّب'));
    await tester.pumpAndSettle();

    expect(find.textContaining('سؤال 1 من'), findsOneWidget);
    expect(
      find.text(firstRule.examples.first.versePart, findRichText: true),
      findsOneWidget,
    );

    await tester.tap(find.text(firstRule.title));
    await tester.pumpAndSettle();

    expect(find.textContaining('إجابة صحيحة'), findsOneWidget);

    final scrollable = find.descendant(
      of: find.ancestor(
        of: find.textContaining('سؤال 1 من'),
        matching: find.byType(ListView),
      ),
      matching: find.byType(Scrollable),
    );
    final nextButton = find.text('السؤال التالي');
    await tester.scrollUntilVisible(
      nextButton,
      300,
      scrollable: scrollable,
    );
    await tester.tap(nextButton);
    await tester.pumpAndSettle();
    expect(find.textContaining('سؤال 2 من'), findsOneWidget);
  });
}
