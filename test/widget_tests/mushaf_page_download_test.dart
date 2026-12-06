// اختبار واجهة تنزيل حزمة خطوط المصحف (٦-٢/٦-٣): فتح صفحة ≥ ٥١ وخلفها
// تنزيل الحزمة الكاملة جارٍ — يجب أن يظهر تقدّم حقيقي وزر "إيقاف مؤقت" بدل
// الدائرة الصامتة القديمة. يُستبدل مدير التنزيل بمدير وهمي (لا شبكة، لا
// ملفات) والخط بمستقبل لا يكتمل أبداً (نحاكي "قيد التنزيل").

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/core/data/user/user_prefs.dart' show sharedPreferencesProvider;
import 'package:humam_app/features/mushaf/font_download_service.dart';
import 'package:humam_app/features/mushaf/mushaf_font_service.dart' show pageFontFamilyProvider;
import 'package:humam_app/features/mushaf/mushaf_page_widget.dart';

class _FakeFontDownloadController extends FontDownloadController {
  bool cancelRequested = false;

  @override
  FontDownloadState build() => const FontDownloadState(
        isBulkRunning: true,
        downloadProgress: 0.45,
      );

  @override
  void cancelBulk() {
    cancelRequested = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('فتح صفحة ≥ ٥١ أثناء تنزيل الحزمة: تقدّم ظاهر وزر إيقاف مؤقت (٦-٢)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final fake = _FakeFontDownloadController();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          fontDownloadControllerProvider.overrideWith(() => fake),
          // خط الصفحة قيد التحميل (لا قيمة بعد) — بلا تنزيل حقيقي بالاختبار.
          pageFontFamilyProvider(51).overrideWith((ref) => Completer<String>().future),
        ],
        child: const MaterialApp(
          home: Scaffold(body: MushafPageWidget(page: 51)),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('جارٍ تنزيل خطوط المصحف'), findsOneWidget);
    expect(find.textContaining('45٪'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    final pauseButton = find.text('إيقاف مؤقت');
    expect(pauseButton, findsOneWidget);
    await tester.tap(pauseButton);
    expect(fake.cancelRequested, isTrue);
  });

  testWidgets('تحميل عادي (بلا حزمة جارية): مؤشر دائري بلا زر إيقاف (٦-٢)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          pageFontFamilyProvider(52).overrideWith((ref) => Completer<String>().future),
        ],
        child: const MaterialApp(
          home: Scaffold(body: MushafPageWidget(page: 52)),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('إيقاف مؤقت'), findsNothing);
  });
}
