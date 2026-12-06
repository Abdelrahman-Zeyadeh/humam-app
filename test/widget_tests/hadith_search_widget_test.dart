import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/core/data/hadith/hadith_book_catalog.dart';
import 'package:humam_app/core/data/hadith/hadith_database.dart';
import 'package:humam_app/core/data/hadith/hadith_db_registry.dart';
import 'package:humam_app/core/data/hadith/hadith_providers.dart';
import 'package:humam_app/core/data/hadith/hadith_repository.dart';
import 'package:humam_app/core/data/user/user_prefs.dart';
import 'package:humam_app/core/widgets/search_highlight_text.dart';
import 'package:humam_app/features/hadith/hadith_detail_screen.dart';
import 'package:humam_app/features/hadith_verification/models/dorar_hadith_result.dart';
import 'package:humam_app/features/hadith_verification/ui/widgets/dorar_result_card.dart';

/// اختبارات قبول الحزمة ج — الحديث: إبراز كلمة البحث ببطاقة الدرر، ومدخل
/// «تحقق بالدرر» من تفاصيل الحديث دون أي بيانات مُختلَقة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HadithDatabase hadithDb;
  late HadithRepository hadithRepo;
  late SharedPreferences prefs;

  setUpAll(() {
    hadithDb = HadithDatabase.forTesting(
      NativeDatabase(File(p.join(p.current, 'assets', 'hadith', 'hadith.db'))),
    );
    hadithRepo = HadithRepository(HadithDbRegistry.forTesting(hadithDb, {}));
  });

  tearDownAll(() async {
    await hadithDb.close();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  testWidgets('بطاقة الدرر تبرز كلمة البحث داخل المتن', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: DorarResultCard(
              result: const DorarHadithResult(
                id: 'test',
                matn: 'من صلى الصلاة في وقتها فقد أطاع',
                grade: 'صحيح',
                narrator: 'أبو هريرة',
              ),
              accent: const Color(0xFF1B6E53),
              isDark: false,
              query: 'الصلاة',
              onOpenFullPage: () {},
              onShare: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SearchHighlightText), findsOneWidget);
    // الكلمة المطابقة مبرزة داخل المتن في TextSpan بخصائص التمييز.
    expect(find.textContaining('الصلاة'), findsOneWidget);
    expect(find.text('صحيح'), findsOneWidget);
  });

  testWidgets('تفاصيل الحديث تعرض زر «تحقق بالدرر»', (tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final nawawi = kHadithBookCatalog.firstWhere((b) => b.key == 'nawawi');
    final first = (await hadithRepo.hadithsForBook(
      nawawi.id,
      limit: 1,
    )).single;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          hadithRepositoryProvider.overrideWithValue(hadithRepo),
        ],
        child: MaterialApp(
          home: HadithDetailScreen(bookId: nawawi.id, hadithId: first.id),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('تحقق بالدرر'), findsOneWidget);
    final button = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'تحقق بالدرر'),
    );
    expect(button.onPressed, isNotNull);
  });
}
