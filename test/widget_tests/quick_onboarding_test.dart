import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:humam_app/core/data/user/user_database.dart';
import 'package:humam_app/core/data/user/user_prefs.dart'
    show sharedPreferencesProvider;
import 'package:humam_app/core/data/user/user_repository.dart';
import 'package:humam_app/core/data/user/user_providers.dart';
import 'package:humam_app/features/onboarding/onboarding_screen.dart'
    show kOnboardingSeenKey;
import 'package:humam_app/features/onboarding/permissions_screen.dart'
    show kPermissionsSeenKey;
import 'package:humam_app/features/onboarding/quick_onboarding_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('تجربة أول تشغيل السريعة: تظهر الأهداف وتتنقل بسلاسة بين الخطوات',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final userDb = UserDatabase();
    final userRepo = UserRepository(userDb);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          userRepositoryProvider.overrideWithValue(userRepo),
        ],
        child: const MaterialApp(
          home: QuickOnboardingScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // التحقق من ظهور ترحيب هُمَام والأهداف الإيمانية في الخطوة الأولى
    expect(find.text('مرحباً بك في هُمَام 🌿'), findsOneWidget);
    expect(find.text('المحافظة على الصلوات في وقتها'), findsOneWidget);
    expect(find.text('قراءة ورد قرآني يومي وختمة'), findsOneWidget);

    // النقر على زر "متابعة" للذهاب إلى خطوة المدينة
    final nextBtn = find.text('متابعة');
    expect(nextBtn, findsOneWidget);
    await tester.tap(nextBtn);
    await tester.pumpAndSettle();

    // التحقق من الانتقال لخطوة المدينة ومواقيت الصلاة
    expect(find.text('مواقيت الصلاة الدقيقة 📍'), findsOneWidget);
    expect(find.text('تحديد موقعي الحالي تلقائياً (GPS)'), findsOneWidget);

    // النقر على "متابعة" للذهاب لخطوة التنبيهات
    await tester.tap(nextBtn);
    await tester.pumpAndSettle();

    // التحقق من خطوة التنبيهات
    expect(find.text('رفيقك اليومي لطاعة الله 🔔'), findsOneWidget);
    expect(find.text('ابدأ رحلتك مع هُمَام ✨'), findsOneWidget);

    // إنهاء الـ Onboarding
    final finishBtn = find.text('ابدأ رحلتك مع هُمَام ✨');
    await tester.tap(finishBtn);
    await tester.pumpAndSettle();

    // التحقق من تخزين إتمام الأذونات والجولة
    expect(prefs.getBool(kPermissionsSeenKey), isTrue);
    expect(prefs.getBool(kOnboardingSeenKey), isTrue);
  });
}
