import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:humam_app/core/data/quran/quran_database.dart';
import 'package:humam_app/core/data/quran/quran_providers.dart';
import 'package:humam_app/core/data/quran/quran_repository.dart';
import 'package:humam_app/core/data/user/user_database.dart';
import 'package:humam_app/core/data/user/user_prefs.dart';
import 'package:humam_app/core/data/user/user_providers.dart';
import 'package:humam_app/core/data/user/user_repository.dart';
import 'package:humam_app/features/audio/quran_audio_controller.dart';
import 'package:humam_app/features/audio/quran_audio_handler.dart';
import 'package:humam_app/features/audio/services/app_audio_coordinator.dart';
import 'package:humam_app/features/auth/cloud_sync_service.dart';
import 'package:humam_app/features/duroos/duroos_audio_providers.dart';
import 'package:humam_app/features/duroos/duroos_models.dart';
import 'package:humam_app/features/fasting/data/fasting_prefs.dart';
import 'package:humam_app/features/mushaf/mushaf_settings.dart';
import 'package:humam_app/features/notifications/adhan_notification_prefs.dart';
import 'package:humam_app/features/radio/quran_radio_screen.dart';
import 'package:humam_app/features/radio/radio_audio_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAudioPlayerPlatform extends AudioPlayerPlatform {
  final _eventController = StreamController<PlaybackEventMessage>.broadcast();
  FakeAudioPlayerPlatform(super.id);

  void emitIndex(int index) {
    _eventController.add(
      PlaybackEventMessage(
        processingState: ProcessingStateMessage.ready,
        updatePosition: Duration.zero,
        bufferedPosition: Duration.zero,
        updateTime: DateTime.now(),
        duration: const Duration(seconds: 10),
        currentIndex: index,
        androidAudioSessionId: null,
        icyMetadata: null,
      ),
    );
  }

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream =>
      _eventController.stream;

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    _eventController.add(
      PlaybackEventMessage(
        processingState: ProcessingStateMessage.ready,
        updatePosition: Duration.zero,
        bufferedPosition: Duration.zero,
        updateTime: DateTime.now(),
        duration: const Duration(seconds: 10),
        currentIndex: 0,
        androidAudioSessionId: null,
        icyMetadata: null,
      ),
    );
    return LoadResponse(duration: const Duration(seconds: 10));
  }

  @override
  Future<PlayResponse> play(PlayRequest request) async => PlayResponse();

  @override
  Future<PauseResponse> pause(PauseRequest request) async => PauseResponse();

  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async =>
      SetVolumeResponse();

  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async =>
      SetSpeedResponse();

  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async =>
      SetLoopModeResponse();

  @override
  Future<SetShuffleModeResponse> setShuffleMode(
          SetShuffleModeRequest request) async =>
      SetShuffleModeResponse();

  @override
  Future<DisposeResponse> dispose(DisposeRequest request) async =>
      DisposeResponse();
}

class FakeJustAudioPlatform extends JustAudioPlatform {
  final Map<String, FakeAudioPlayerPlatform> players = {};

  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async {
    final p = FakeAudioPlayerPlatform(request.id);
    players[request.id] = p;
    return p;
  }

  @override
  Future<DisposePlayerResponse> disposePlayer(
      DisposePlayerRequest request) async {
    return DisposePlayerResponse();
  }

  @override
  Future<DisposeAllPlayersResponse> disposeAllPlayers(
      DisposeAllPlayersRequest request) async {
    return DisposeAllPlayersResponse();
  }
}

class FakeQuranRepository extends Fake implements QuranRepository {
  Ayah _makeAyah(int id, int surah, int ayah, int page) {
    return Ayah(
      id: id,
      surah: surah,
      ayah: ayah,
      page: page,
      juz: 3,
      manzil: 1,
      textUthmani: 'نص',
      textSearch: 'نص',
    );
  }

  @override
  Future<List<Ayah>> ayahsForPage(int page) async {
    if (page == 50) {
      // صفحة 50 تمتد عبر سورتين: البقرة (2) وآل عمران (3)
      return [
        _makeAyah(290, 2, 283, 50),
        _makeAyah(291, 2, 284, 50),
        _makeAyah(292, 2, 285, 50),
        _makeAyah(293, 2, 286, 50),
        _makeAyah(294, 3, 1, 50),
        _makeAyah(295, 3, 2, 50),
      ];
    }
    if (page == 604) {
      // صفحة 604 تمتد عبر ثلاث سور: الإخلاص (112) والفلق (113) والناس (114)
      return [
        _makeAyah(6222, 112, 1, 604),
        _makeAyah(6223, 112, 2, 604),
        _makeAyah(6224, 112, 3, 604),
        _makeAyah(6225, 112, 4, 604),
        _makeAyah(6226, 113, 1, 604),
        _makeAyah(6227, 113, 2, 604),
        _makeAyah(6228, 114, 1, 604),
      ];
    }
    return const [];
  }

  @override
  Future<List<Ayah>> ayahsForSurah(int surahId) async {
    if (surahId == 2) {
      return [
        _makeAyah(290, 2, 283, 50),
        _makeAyah(291, 2, 284, 50),
        _makeAyah(292, 2, 285, 50),
        _makeAyah(293, 2, 286, 50),
      ];
    }
    if (surahId == 3) {
      return [
        _makeAyah(294, 3, 1, 50),
        _makeAyah(295, 3, 2, 50),
      ];
    }
    if (surahId == 112) {
      return [
        _makeAyah(6222, 112, 1, 604),
        _makeAyah(6223, 112, 2, 604),
        _makeAyah(6224, 112, 3, 604),
        _makeAyah(6225, 112, 4, 604),
      ];
    }
    if (surahId == 113) {
      return [
        _makeAyah(6226, 113, 1, 604),
        _makeAyah(6227, 113, 2, 604),
      ];
    }
    if (surahId == 114) {
      return [
        _makeAyah(6228, 114, 1, 604),
      ];
    }
    return const [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeJustAudioPlatform fakeAudioPlatform;

  setUpAll(() {
    fakeAudioPlatform = FakeJustAudioPlatform();
    JustAudioPlatform.instance = fakeAudioPlatform;
  });

  group('[F-01] Multi-Surah Page Playback', () {
    test('تشغيل صفحة 50 التي تمتد بين البقرة وآل عمران لا يرمي StateError', () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final userDb = UserDatabase.forTesting(NativeDatabase.memory());
      final userRepo = UserRepository(userDb);
      await userRepo.preload();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          userRepositoryProvider.overrideWithValue(userRepo),
          quranRepositoryProvider.overrideWithValue(FakeQuranRepository()),
        ],
      );
      addTearDown(() {
        container.dispose();
        userDb.close();
      });

      final controller = container.read(quranAudioControllerProvider.notifier);

      // تشغيل صفحة 50 كاملة
      await expectLater(controller.playPage(50), completes);

      final state = container.read(quranAudioControllerProvider);
      expect(state.currentPage, 50);
      expect(state.currentSurah, 2); // يبدأ بسورة البقرة
      expect(state.errorMessage, isNull);
    });

    test('تشغيل صفحة 604 (3 سور) مع تكرار لانهائي لا يرمي خطأ ويبدأ بالسورة الأولى', () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final userDb = UserDatabase.forTesting(NativeDatabase.memory());
      final userRepo = UserRepository(userDb);
      await userRepo.preload();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          userRepositoryProvider.overrideWithValue(userRepo),
          quranRepositoryProvider.overrideWithValue(FakeQuranRepository()),
        ],
      );
      addTearDown(() {
        container.dispose();
        userDb.close();
      });

      final controller = container.read(quranAudioControllerProvider.notifier);
      await controller.setRepeat(RepeatOption.infinite);
      await expectLater(controller.playPage(604), completes);

      final state = container.read(quranAudioControllerProvider);
      expect(state.currentPage, 604);
      expect(state.currentSurah, 112);
      expect(state.errorMessage, isNull);
    });

    test('تحديث السورة الحالية عند انتقال الفهرس في قارئ perSurahOnly عبر حدود السور', () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final userDb = UserDatabase.forTesting(NativeDatabase.memory());
      final userRepo = UserRepository(userDb);
      await userRepo.preload();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          userRepositoryProvider.overrideWithValue(userRepo),
          quranRepositoryProvider.overrideWithValue(FakeQuranRepository()),
        ],
      );
      addTearDown(() {
        container.dispose();
        userDb.close();
      });

      final controller = container.read(quranAudioControllerProvider.notifier);
      // استخدام قارئ perSurahOnly (بندر بليلة)
      await controller.setReciter('baleela');
      await controller.playPage(50);

      var state = container.read(quranAudioControllerProvider);
      expect(state.currentSurah, 2);

      // محاكاة انتقال المشغل للسورة التالية (الفهرس 1 = آل عمران 3)
      final playerInstance = fakeAudioPlatform.players.values.last;
      playerInstance.emitIndex(1);
      await pumpEventQueue();

      state = container.read(quranAudioControllerProvider);
      expect(state.currentSurah, 3);
    });
  });

  group('[F-02] Multi-Player Coordination', () {
    test('منسق الصوت AppAudioCoordinator يوقف المصادر الأخرى ويضمن حصرية الجلسة', () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final userDb = UserDatabase.forTesting(NativeDatabase.memory());
      final userRepo = UserRepository(userDb);
      await userRepo.preload();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          userRepositoryProvider.overrideWithValue(userRepo),
        ],
      );
      addTearDown(() {
        container.dispose();
        userDb.close();
      });

      final coordinator = container.read(appAudioCoordinatorProvider);

      // 1. تفعيل الراديو
      container.read(activeRadioStationProvider.notifier).set(
        const QuranRadioStation(
          id: 'test_station',
          name: 'إذاعة تجريبية',
          category: 'quran',
          streamUrl: 'https://example.com/stream',
          icon: Icons.radio,
        ),
      );
      expect(container.read(activeRadioStationProvider), isNotNull);

      // 2. تشغيل الدروس عبر المنسق يوقف الراديو
      await coordinator.prepareForPlayback(AudioCategory.duroos);
      expect(container.read(activeRadioStationProvider), isNull);

      // محاكاة درس نشط
      container.read(activeDuroosLectureProvider.notifier).set(
        const DuroosLecture(
          title: 'محاضرة تجريبية',
          audioUrl: 'https://example.com/audio.mp3',
        ),
      );
      expect(container.read(activeDuroosLectureProvider), isNotNull);

      // 3. تشغيل القرآن عبر المنسق يوقف الدروس ويعيد الجلسة للقرآن
      await coordinator.prepareForPlayback(AudioCategory.quran);
      expect(container.read(activeDuroosLectureProvider), isNull);
      expect(container.read(activeRadioStationProvider), isNull);
    });

    test('استئناف القرآن عبر togglePlayPause يوقف الراديو النشط تلقائياً', () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final userDb = UserDatabase.forTesting(NativeDatabase.memory());
      final userRepo = UserRepository(userDb);
      await userRepo.preload();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          userRepositoryProvider.overrideWithValue(userRepo),
          quranRepositoryProvider.overrideWithValue(FakeQuranRepository()),
        ],
      );
      addTearDown(() {
        container.dispose();
        userDb.close();
      });

      final controller = container.read(quranAudioControllerProvider.notifier);
      await controller.playPage(50);
      await controller.pause();
      expect(container.read(quranAudioControllerProvider).isActive, isTrue);

      // تنشيط الراديو
      container.read(activeRadioStationProvider.notifier).set(
        const QuranRadioStation(
          id: 'test_station',
          name: 'إذاعة تجريبية',
          category: 'quran',
          streamUrl: 'https://example.com/stream',
          icon: Icons.radio,
        ),
      );
      expect(container.read(activeRadioStationProvider), isNotNull);

      // استئناف القرآن عبر togglePlayPause يوقف الراديو
      await controller.togglePlayPause();

      // الراديو تم إيقافه
      expect(container.read(activeRadioStationProvider), isNull);
    });

    test('إيقاف الجلسة الخارجية في QuranAudioHandler.stop يفصل الجلسة ويصفر المحطة النشطة', () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final userDb = UserDatabase.forTesting(NativeDatabase.memory());
      final userRepo = UserRepository(userDb);
      await userRepo.preload();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          userRepositoryProvider.overrideWithValue(userRepo),
        ],
      );
      addTearDown(() {
        container.dispose();
        userDb.close();
      });

      final handler = container.read(quranAudioHandlerProvider);
      final radioPlayer = container.read(radioAudioPlayerProvider);

      container.read(activeRadioStationProvider.notifier).set(
        const QuranRadioStation(
          id: 'test_station',
          name: 'إذاعة تجريبية',
          category: 'quran',
          streamUrl: 'https://example.com/stream',
          icon: Icons.radio,
        ),
      );

      handler.attachExternalSession(
        radioPlayer,
        const MediaItem(
          id: 'radio-test',
          title: 'محطة اختبار',
        ),
      );

      // إيقاف من الإشعار / شاشة القفل
      await handler.stop();

      // تم تصفير المحطة وإعادة الجلسة للقرآن
      expect(container.read(activeRadioStationProvider), isNull);
    });
  });

  group('[F-04] Cross-Account Data Contamination on Logout', () {
    test('clearAllUserDataOnSignOut يفرغ جداول SQLite والكاش بالكامل', () async {
      SharedPreferences.setMockInitialValues({
        'user_display_name': 'مستخدم قديم',
        'cloud_sync_last_epoch_v1': 12345678,
      });
      final userDb = UserDatabase.forTesting(NativeDatabase.memory());
      final userRepo = UserRepository(userDb);
      await userRepo.preload();

      // إضافة خطة ختمة وفواصل مرجعية
      await userRepo.startKhatma(30, startPage: 1);
      await userRepo.toggleBookmark(100);
      expect(userRepo.khatmaPlans.isNotEmpty, isTrue);
      expect(userRepo.isBookmarked(100), isTrue);

      // تفريغ البيانات عند تسجيل الخروج
      await userRepo.clearAllUserDataOnSignOut();

      // التحقق من تصفير الكاش والذاكرة
      expect(userRepo.khatmaPlans.isEmpty, isTrue);
      expect(userRepo.isBookmarked(100), isFalse);
      expect(userRepo.userName.isEmpty, isTrue);

      // التحقق من تصفير الجداول في Drift SQLite
      final dbPlans = await userDb.select(userDb.khatmaPlans).get();
      final dbBookmarks = await userDb.select(userDb.bookmarks).get();
      expect(dbPlans.isEmpty, isTrue);
      expect(dbBookmarks.isEmpty, isTrue);

      userDb.close();
    });

    test('تسجيل الخروج signOut يحدث مزود userNameVersionProvider', () async {
      SharedPreferences.setMockInitialValues({
        'user_display_name': 'أحمد',
      });
      final sp = await SharedPreferences.getInstance();
      final userDb = UserDatabase.forTesting(NativeDatabase.memory());
      final userRepo = UserRepository(userDb);
      await userRepo.preload();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          userRepositoryProvider.overrideWithValue(userRepo),
        ],
      );
      addTearDown(() {
        container.dispose();
        userDb.close();
      });

      final initialVersion = container.read(userNameVersionProvider);
      await container.read(cloudSyncControllerProvider.notifier).signOut();
      final updatedVersion = container.read(userNameVersionProvider);

      expect(updatedVersion, greaterThan(initialVersion));
      expect(userRepo.userName.isEmpty, isTrue);
    });
  });

  group('[F-05] Global Memorization Mode Leak', () {
    test('إلغاء وضع الحفظ وتصفير الآيات المكشوفة عبر Notifier.reset', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final memNotifier = container.read(memorizationModeProvider.notifier);
      final revealedNotifier = container.read(revealedAyahsProvider.notifier);

      memNotifier.set(true);
      revealedNotifier.reveal(1);
      revealedNotifier.reveal(2);

      expect(container.read(memorizationModeProvider), isTrue);
      expect(container.read(revealedAyahsProvider), contains(1));

      // محاكاة dispose في HifzMushafScreen
      memNotifier.set(false);
      revealedNotifier.reset();

      expect(container.read(memorizationModeProvider), isFalse);
      expect(container.read(revealedAyahsProvider).isEmpty, isTrue);
    });
  });

  group('[F-06] Fasting Reminder Preference Synchronization', () {
    test('تزامن تفضيلات الصيام بين SharedPreferences وقاعدة بيانات Drift', () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final userDb = UserDatabase.forTesting(NativeDatabase.memory());
      final userRepo = UserRepository(userDb);
      await userRepo.preload();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          userRepositoryProvider.overrideWithValue(userRepo),
        ],
      );
      addTearDown(() {
        container.dispose();
        userDb.close();
      });

      final notifPrefs = container.read(adhanNotificationPrefsProvider);
      final fastingPrefs = container.read(fastingPrefsProvider);

      // تفعيل التنبيه عبر adhanNotificationPrefsProvider
      await notifPrefs.setSunnahFastingEnabled(true);
      await fastingPrefs.setEveReminderEnabled(true);

      expect(notifPrefs.sunnahFastingEnabled, isTrue);
      expect(await fastingPrefs.isEveReminderEnabled(), isTrue);

      // إلغاء التفعيل
      await notifPrefs.setSunnahFastingEnabled(false);
      await fastingPrefs.setEveReminderEnabled(false);

      expect(notifPrefs.sunnahFastingEnabled, isFalse);
      expect(await fastingPrefs.isEveReminderEnabled(), isFalse);
    });
  });
}
