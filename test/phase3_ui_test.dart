import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/core/data/user/user_database.dart';
import 'package:humam_app/core/data/user/user_prefs.dart';
import 'package:humam_app/core/data/user/user_providers.dart';
import 'package:humam_app/core/data/user/user_repository.dart';
import 'package:humam_app/core/theme/app_theme.dart';
import 'package:humam_app/features/habits/custom_habits_screen.dart';
import 'package:humam_app/features/hijri/hijri_calendar_screen.dart';
import 'package:humam_app/features/learning/learning_tracks_screen.dart';
import 'package:humam_app/features/settings/about_screen.dart';
import 'package:humam_app/features/settings/privacy_policy_screen.dart';
import 'package:humam_app/features/settings/storage_management_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 3 unified screens UI check', () {
    late UserDatabase db;
    late UserRepository repo;
    late SharedPreferences sp;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      sp = await SharedPreferences.getInstance();
      db = UserDatabase.forTesting(NativeDatabase.memory());
      repo = UserRepository(db);
      await repo.preload();
    });

    tearDown(() async {
      await db.close();
    });

    Widget wrap(Widget child, {ThemeMode mode = ThemeMode.light}) {
      return ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          userRepositoryProvider.overrideWithValue(repo),
          userPrefsProvider.overrideWithValue(UserPrefs(repo)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: child,
          ),
        ),
      );
    }

    testWidgets('About, PrivacyPolicy, CustomHabits, LearningTracks render in Light & Dark without overflow', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(wrap(const AboutScreen(), mode: mode));
        await tester.pumpAndSettle();
        expect(find.text('عن هُمَام والمصادر'), findsOneWidget);

        await tester.pumpWidget(wrap(const PrivacyPolicyScreen(), mode: mode));
        await tester.pumpAndSettle();
        expect(find.text('سياسة الخصوصية'), findsOneWidget);

        await tester.pumpWidget(wrap(const CustomHabitsScreen(), mode: mode));
        await tester.pumpAndSettle();
        expect(find.text('عاداتي'), findsOneWidget);

        await tester.pumpWidget(wrap(const LearningTracksScreen(), mode: mode));
        await tester.pumpAndSettle();
        expect(find.text('مسارات التعلم اليومية'), findsOneWidget);

        await tester.pumpWidget(wrap(const HijriCalendarScreen(), mode: mode));
        await tester.pumpAndSettle();
        expect(find.text('التقويم الهجري'), findsOneWidget);
      }
    });

    testWidgets('StorageManagementSheet renders in Dark mode cleanly', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        wrap(
          const Scaffold(
            body: StorageManagementSheet(
              initialCacheBytes: 1024 * 1024 * 10,
              initialAudioBytes: 1024 * 1024 * 20,
            ),
          ),
          mode: ThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('إدارة مساحة التخزين'), findsOneWidget);
      expect(find.text('أصوات الأذان المحمّلة'), findsOneWidget);
    });
  });
}
