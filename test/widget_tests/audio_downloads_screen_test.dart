// اختبار واجهة "تنزيل التلاوات للاستماع بلا إنترنت": يضمن أن الشاشة تُفتح
// وتُبنى بلا أي استثناء (عنوان، قائمة سور، مرشّحات حالة) — حماية من انحدار
// يجعل الضغط على مدخل الشاشة لا يفتحها. التنزيل الفعلي ومدير الملفات
// والقرّاء مُستبدَلون بواجهات وهمية بلا شبكة/ملفات/قاعدة بيانات.

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:humam_app/core/data/quran/quran_database.dart';
import 'package:humam_app/core/data/quran/quran_providers.dart';
import 'package:humam_app/core/data/quran/quran_repository.dart';
import 'package:humam_app/core/data/user/user_prefs.dart'
    show sharedPreferencesProvider;
import 'package:humam_app/features/audio/audio_download_service.dart';
import 'package:humam_app/features/audio/audio_downloads_screen.dart';
import 'package:humam_app/features/audio/quran_audio_controller.dart';

class _FakeQuranRepository extends QuranRepository {
  _FakeQuranRepository() : super(QuranDatabase.forTesting(NativeDatabase.memory()));

  @override
  Future<List<Surah>> allSurahs() async => const [
        Surah(
          id: 1,
          nameAr: 'الفاتحة',
          nameArPlain: 'الفاتحة',
          nameEn: 'Al-Fatihah',
          revelationPlace: 'makkah',
          ayahCount: 7,
          startPage: 1,
          bismillahPre: 0,
        ),
        Surah(
          id: 2,
          nameAr: 'البقرة',
          nameArPlain: 'البقرة',
          nameEn: 'Al-Baqarah',
          revelationPlace: 'madinah',
          ayahCount: 286,
          startPage: 2,
          bismillahPre: 1,
        ),
      ];
}

class _FakeAudioDownloadController extends AudioDownloadController {
  @override
  AudioDownloadState build() => const AudioDownloadState(reciterId: 'husary');
}

class _FakeQuranAudioController extends QuranAudioController {
  @override
  QuranAudioState build() =>
      const QuranAudioState(reciterId: 'husary', speed: 1);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('شاشة تنزيل التلاوات تُفتح وتُبني بلا استثناء', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          quranRepositoryProvider.overrideWithValue(_FakeQuranRepository()),
          audioDownloadControllerProvider.overrideWith(
            _FakeAudioDownloadController.new,
          ),
          quranAudioControllerProvider.overrideWith(
            _FakeQuranAudioController.new,
          ),
        ],
        child: const MaterialApp(home: AudioDownloadsScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.text('تنزيل التلاوات'), findsOneWidget);
    expect(find.text('الفاتحة'), findsOneWidget);
    expect(find.text('البقرة'), findsOneWidget);
    expect(find.textContaining('المنزَّلة'), findsOneWidget);
  });
}
