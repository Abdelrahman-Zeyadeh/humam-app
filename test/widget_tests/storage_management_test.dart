import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:humam_app/features/settings/storage_management_sheet.dart';

void main() {
  testWidgets('نافذة إدارة مساحة التخزين تعرض الأقسام والأزرار بشكل صحيح', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: StorageManagementSheet(
              initialCacheBytes: 1024 * 1024 * 12,
              initialAudioBytes: 1024 * 1024 * 45,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('إدارة مساحة التخزين'), findsOneWidget);
    expect(find.text('المساحة المستخدمة حالياً'), findsOneWidget);
    expect(find.text('الذاكرة المؤقتة (الكاش)'), findsOneWidget);
    expect(find.text('التلاوات الصوتية المحمّلة'), findsOneWidget);
    expect(find.text('تنظيف'), findsOneWidget);
    expect(find.text('إدارة'), findsOneWidget);
    expect(find.text('57.0 ميغابايت'), findsOneWidget);
  });
}
