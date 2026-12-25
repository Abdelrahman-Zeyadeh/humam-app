// اختبار وحدة لمنطق الصوت الصرف: بناء الروابط وخيارات التكرار — بلا شبكة
// ولا مشغّل فعلي.

import 'package:flutter_test/flutter_test.dart';
import 'package:humam_app/features/audio/audio_download_service.dart';
import 'package:humam_app/features/audio/mp3quran_timing_service.dart';
import 'package:humam_app/features/audio/quran_audio_controller.dart';
import 'package:humam_app/features/audio/reciters.dart';

void main() {
  test('القرّاء المعتمدون بأنماطهم الصحيحة', () {
    expect(kReciters.map((r) => r.id).toSet(), {
      'husary', 'husary_mujawwad', 'husary_muallim',
      'minshawy', 'minshawy_mujawwad', 'minshawy_teacher',
      'abdulbasit_murattal', 'abdulbasit_mujawwad',
      'tablawi', 'mustafa_ismail', 'banna',
      'alafasy', 'dossari', 'muaiqly', 'qatami', 'ajamy', 'ghamadi', 'fares_abbad',
      'shuraym', 'sudais', 'juhaynee', 'hudhaify', 'qasim', 'jaber', 'ayyoub', 'basfar',
      'shatri', 'rifai', 'budair', 'tunaiji', 'matroud', 'akhdar',
      'khalid_jalil', 'khalid_juhaym', 'baleela', 'barhaji', 'talib_hamid', 'qarafi', 'badr_turki', 'buaijan', 'abkar', 'hazza', 'saeedan', 'abdulaziz_turki', 'dhafer_qulaib', 'yahfadh_shanqiti',
    });
    // القرّاء بنمط سورة كاملة
    for (final id in [
      'khalid_jalil', 'khalid_juhaym', 'baleela', 'barhaji', 'talib_hamid', 'qarafi', 'badr_turki', 'buaijan', 'abkar', 'hazza', 'saeedan', 'abdulaziz_turki', 'dhafer_qulaib', 'yahfadh_shanqiti',
    ]) {
      expect(reciterById(id).mode, ReciterAudioMode.perSurahOnly, reason: id);
    }
    // القرّاء بنمط آية بآية
    for (final id in [
      'husary', 'husary_mujawwad', 'husary_muallim',
      'minshawy', 'minshawy_mujawwad', 'minshawy_teacher',
      'abdulbasit_murattal', 'abdulbasit_mujawwad',
      'tablawi', 'mustafa_ismail', 'banna',
      'alafasy', 'dossari', 'muaiqly', 'qatami', 'ajamy', 'ghamadi', 'fares_abbad',
      'shuraym', 'sudais', 'juhaynee', 'hudhaify', 'qasim', 'jaber', 'ayyoub', 'basfar',
      'shatri', 'rifai', 'budair', 'tunaiji', 'matroud', 'akhdar',
    ]) {
      expect(reciterById(id).mode, ReciterAudioMode.perAyah, reason: id);
    }
  });

  test('رابط آية everyayah.com بصيغة SSSAAA.mp3 صحيحة', () {
    expect(ayahAudioUrl('husary', 1, 1), 'https://everyayah.com/data/Husary_128kbps/001001.mp3');
    expect(ayahAudioUrl('minshawy', 2, 286), 'https://everyayah.com/data/Minshawy_Murattal_128kbps/002286.mp3');
    expect(ayahAudioUrl('qasim', 114, 6), 'https://everyayah.com/data/Muhsin_Al_Qasim_192kbps/114006.mp3');
  });

  test('رابط سورة بندر بليلة كاملة بصيغة SSS.mp3', () {
    expect(surahAudioUrl('baleela', 1), 'https://cdn.mp3quran.net/audio/bandar-baleela/r1/001.mp3');
    expect(surahAudioUrl('baleela', 114), 'https://cdn.mp3quran.net/audio/bandar-baleela/r1/114.mp3');
  });

  test('لا رابط سورة كاملة للقرّاء المقسَّمين بالآية (يستخدمون طابور آيات بدله)', () {
    expect(() => surahAudioUrl('husary', 1), throwsArgumentError);
  });

  test('لا رابط آية للقارئ غير المقسَّم بالآية', () {
    expect(() => ayahAudioUrl('baleela', 1, 1), throwsArgumentError);
  });

  test('رابط سورة خالد الجليل وتوقيتات MP3Quran مفعّلة لعشرة قرّاء', () {
    expect(surahAudioUrl('khalid_jalil', 1), 'https://cdn.mp3quran.net/audio/khalid-jalil/r1/001.mp3');
    expect(kMp3QuranTimingReadIds['khalid_jalil'], 20);
    expect(kMp3QuranTimingReadIds.length, 10);
    expect(supportsAyahRange(reciterById('khalid_jalil')), isTrue);
    expect(supportsAyahRange(reciterById('baleela')), isTrue);
  });

  test('رابط سورة خالد يوسف الجهيم من أرشيف زوّد بـ 114 سورة كاملة', () {
    final fatiha = surahAudioUrl('khalid_juhaym', 1);
    final nas = surahAudioUrl('khalid_juhaym', 114);
    expect(fatiha, startsWith('https://archive.org/download/z12_202403xxd/'));
    expect(fatiha, contains('001'));
    expect(nas, contains('114'));
    expect(supportsAyahRange(reciterById('khalid_juhaym')), isFalse);
  });

  test('مضاعفات خيارات التكرار', () {
    expect(RepeatOption.off.multiplier, 1);
    expect(RepeatOption.times2.multiplier, 2);
    expect(RepeatOption.times3.multiplier, 3);
    expect(RepeatOption.times5.multiplier, 5);
    expect(RepeatOption.infinite.multiplier, isNull);
  });

  test('دورة خيارات التكرار ترجع للبداية بعد الأخير', () {
    expect(RepeatOption.off.nextOption, RepeatOption.times2);
    expect(RepeatOption.infinite.nextOption, RepeatOption.off);
  });

  test('AudioDownloadState.copyWith يقبل int أو double أو null لـ currentSurahProgress', () {
    const initial = AudioDownloadState(reciterId: 'husary');
    expect(initial.copyWith(currentSurahProgress: 0).currentSurahProgress, 0.0);
    expect(initial.copyWith(currentSurahProgress: 0.5).currentSurahProgress, 0.5);
    expect(initial.copyWith(currentSurahProgress: null).currentSurahProgress, isNull);
  });
}
