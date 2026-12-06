import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../duroos/duroos_audio_providers.dart';
import '../../radio/radio_audio_providers.dart';
import '../ayah_audio_service.dart';
import '../quran_audio_controller.dart';
import '../quran_audio_handler.dart';

/// فئات مصادر الصوت داخل التطبيق لتنسيق تشغيلها ومنع تداخلها.
enum AudioCategory {
  quran,
  radio,
  duroos,
}

/// منسق الصوت المركزي للتطبيق: يمنع تضارب المشغلات الثلاثة ويضمن التحكم
/// الحصري في إشعار النظام وأزرار شاشة القفل.
class AppAudioCoordinator {
  AppAudioCoordinator(this._ref);

  final Ref _ref;

  /// يُستدعى قبل بدء تشغيل أي مصدر صوتي لإيقاف المصادر الأخرى وتنسيق جلسة الإشعار.
  Future<void> prepareForPlayback(AudioCategory category) async {
    // 1. إيقاف القرآن إذا كان المصدر غير القرآن
    if (category != AudioCategory.quran) {
      final quranAudio = _ref.read(quranAudioControllerProvider);
      final quranPlayer = _ref.read(ayahAudioPlayerProvider);
      if (quranAudio.isActive || quranAudio.isPlaying || quranPlayer.playing) {
        await _ref.read(quranAudioControllerProvider.notifier).stop();
      }
    }

    // 2. إيقاف الراديو إذا كان المصدر غير الراديو
    if (category != AudioCategory.radio) {
      final radioPlayer = _ref.read(radioAudioPlayerProvider);
      final activeStation = _ref.read(activeRadioStationProvider);
      if (radioPlayer.playing || activeStation != null) {
        await radioPlayer.stop();
        _ref.read(activeRadioStationProvider.notifier).set(null);
      }
    }

    // 3. إيقاف الدروس إذا كان المصدر غير الدروس
    if (category != AudioCategory.duroos) {
      final duroosPlayer = _ref.read(duroosAudioPlayerProvider);
      final activeLecture = _ref.read(activeDuroosLectureProvider);
      if (duroosPlayer.playing || activeLecture != null) {
        await duroosPlayer.stop();
        _ref.read(activeDuroosLectureProvider.notifier).set(null);
      }
    }

    // 4. إذا كان التشغيل الجديد للقرآن، نعيد ربط أزرار الإشعار بالقرآن فوراً
    if (category == AudioCategory.quran) {
      _ref.read(quranAudioHandlerProvider).detachExternalSession();
    }
  }

  /// إيقاف الراديو وإعادة ربط أزرار شاشة القفل بالقرآن
  Future<void> stopRadio() async {
    final radioPlayer = _ref.read(radioAudioPlayerProvider);
    await radioPlayer.stop();
    _ref.read(activeRadioStationProvider.notifier).set(null);
    _ref.read(quranAudioHandlerProvider).detachExternalSession();
  }

  /// إيقاف الدروس وإعادة ربط أزرار شاشة القفل بالقرآن
  Future<void> stopDuroos() async {
    final duroosPlayer = _ref.read(duroosAudioPlayerProvider);
    await duroosPlayer.stop();
    _ref.read(activeDuroosLectureProvider.notifier).set(null);
    _ref.read(quranAudioHandlerProvider).detachExternalSession();
  }

  /// إيقاف تلاوة القرآن
  Future<void> stopQuran() async {
    await _ref.read(quranAudioControllerProvider.notifier).stop();
  }

  /// إيقاف كافة مصادر الصوت وإعادة الجلسة للوضع الافتراضي
  Future<void> stopAll() async {
    await stopRadio();
    await stopDuroos();
    await stopQuran();
  }
}

final appAudioCoordinatorProvider = Provider<AppAudioCoordinator>((ref) {
  return AppAudioCoordinator(ref);
});
