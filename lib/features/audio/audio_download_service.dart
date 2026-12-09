import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/data/download_helper.dart';
import '../../core/data/user/audio_prefs.dart';
import 'reciters.dart';

/// مدير تنزيل تلاوات القرّاء للاستماع بلا إنترنت — بطلب صاحب المشروع
/// "قسم... القراء... يصير التنزيل حسب حاجة المستخدم"، بدل بث كل آية من
/// الشبكة في كل مرّة. **لا يستبدل** البث المباشر الحالي (`quran_audio_
/// controller.dart` ما زال يبثّ من `everyayah.com`/`mp3quran.net` مباشرة
/// حين لا يوجد ملف محلي) — هذا فقط يضيف خيار "نزّل هذه السورة" اختيارياً،
/// ويقرأ منه المشغّل تلقائياً حين يكون موجوداً (`localAyahAudioFile`/
/// `localSurahAudioFile` أدناه).
///
/// التجزئة على مستوى **السورة** لا الآية (114 مهمة تنزيل جماعي كحد أقصى،
/// لا 6236) — نفس مبدأ `font_download_service.dart` وموصى به صراحة بوثيقة
/// التصميم (قسم "مدير التنزيلات"). القارئ `perSurahOnly` أصلاً ملف واحد
/// للسورة فتُنزَّل كوحدة.
///
/// **بلا Family Notifier عمداً** — Riverpod 3 بلا codegen لا يوفّر
/// `NotifierProvider.family` جاهزاً بهذا المشروع (لا توجد سابقة له بالكود
/// أصلاً). القرّاء أربعة فقط، فحالة واحدة تحمل `reciterId` النشط وتُعاد
/// مسحها عند [switchReciter] أبسط وكافية تماماً.
class AudioDownloadState {
  const AudioDownloadState({
    required this.reciterId,
    this.downloadedSurahs = const {},
    this.isBulkRunning = false,
    this.bulkCompleted = 0,
    this.bulkTotal = 114,
    this.currentSurah,
    this.currentSurahProgress,
    this.failedSurahs = const {},
    this.errorMessage,
  });

  final String reciterId;

  /// سور (١-١١٤) محمَّلة محلياً بالكامل لـ[reciterId] — مصدر الحقيقة فحص
  /// ملفات فعلي، لا علم SharedPreferences قد يكذب.
  final Set<int> downloadedSurahs;
  final bool isBulkRunning;

  /// تقدّم الجولة الجماعية الحالية: [bulkCompleted] من [bulkTotal] سورة
  /// **مفقودة عند بدء الجولة** (لا من ١١٤ دائماً) — حتى لا يبدأ الشريط من
  /// منتصف الطريق إذا كانت بعض السور منزَّلة أصلاً.
  final int bulkCompleted;
  final int bulkTotal;

  /// السورة الجاري تنزيلها الآن (فردياً أو ضمن الجولة) ونسبة تقدّمها
  /// (`null` إن لم يكن التنزيل جارياً). النسبة تُحدَّث لكل آية في وضع
  /// perAyah، أو ٠/١ في وضع ملف السورة الواحد.
  final int? currentSurah;
  final double? currentSurahProgress;

  /// سور فشل تنزيلها في آخر جولة — تبقى ظاهرة للمستخدم مع زر إعادة محاولة
  /// بدل رسالة عابرة قد تفوت.
  final Set<int> failedSurahs;
  final String? errorMessage;

  AudioDownloadState copyWith({
    String? reciterId,
    Set<int>? downloadedSurahs,
    bool? isBulkRunning,
    int? bulkCompleted,
    int? bulkTotal,
    Object? currentSurah = _sentinel,
    Object? currentSurahProgress = _sentinel,
    Set<int>? failedSurahs,
    Object? errorMessage = _sentinel,
  }) {
    return AudioDownloadState(
      reciterId: reciterId ?? this.reciterId,
      downloadedSurahs: downloadedSurahs ?? this.downloadedSurahs,
      isBulkRunning: isBulkRunning ?? this.isBulkRunning,
      bulkCompleted: bulkCompleted ?? this.bulkCompleted,
      bulkTotal: bulkTotal ?? this.bulkTotal,
      currentSurah: identical(currentSurah, _sentinel)
          ? this.currentSurah
          : currentSurah as int?,
      currentSurahProgress: identical(currentSurahProgress, _sentinel)
          ? this.currentSurahProgress
          : currentSurahProgress as double?,
      failedSurahs: failedSurahs ?? this.failedSurahs,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

const _sentinel = Object();

/// مسار الملف المحلي لآية لو نُزِّلت، أو `null` لو لا — يُستدعى من
/// `quran_audio_controller.dart` قبل البثّ لتفضيل الملف المحلي. يتجاهل
/// الملفات الفارغة (بقايا تنزيل متوقّف) فيعود المشغّل للشبكة بدل الفشل.
Future<File?> localAyahAudioFile(String reciterId, int surah, int ayah) async {
  try {
    final dir = await _reciterDir(reciterId);
    final f = File(p.join(dir.path, '${surah}_$ayah.mp3'));
    return await _validAudioFile(f);
  } catch (_) {
    return null;
  }
}

/// مساوٍ لكن للقارئ ذي ملف السورة الواحد (`perSurahOnly`).
Future<File?> localSurahAudioFile(String reciterId, int surah) async {
  try {
    final dir = await _reciterDir(reciterId);
    final f = File(p.join(dir.path, '$surah.mp3'));
    return await _validAudioFile(f);
  } catch (_) {
    return null;
  }
}

Future<File?> _validAudioFile(File f) async {
  if (!await f.exists()) return null;
  if (await f.length() > 0) return f;
  try {
    await f.delete();
  } catch (_) {}
  return null;
}

Future<Directory> _reciterDir(String reciterId) async {
  final base = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(base.path, 'downloaded_audio', reciterId));
  if (!await dir.exists()) await dir.create(recursive: true);
  return dir;
}

class AudioDownloadController extends Notifier<AudioDownloadState> {
  CancelToken? _cancelToken;
  CancelToken? _singleCancelToken;
  Dio? _dio;
  bool _singleInFlight = false;
  int _singleRequest = 0;

  Dio get _client => _dio ??= createDownloadDio();

  @override
  AudioDownloadState build() {
    final reciterId = ref.watch(audioPrefsProvider).reciterId;
    _singleInFlight = false;
    _singleRequest++;
    ref.onDispose(() {
      _cancelToken?.cancel();
      _cancelToken = null;
      _singleCancelToken?.cancel();
      _singleCancelToken = null;
      _singleInFlight = false;
      _singleRequest++;
      final dio = _dio;
      _dio = null;
      dio?.close(force: true);
    });
    unawaited(_scanExisting(reciterId));
    return AudioDownloadState(reciterId: reciterId);
  }

  /// يبدّل القارئ المعروض بشاشة التنزيلات ويعيد مسح ملفاته — لا علاقة له
  /// بقارئ التشغيل الفعلي (`audioPrefsProvider`)، شاشة التنزيلات تسمح
  /// بإدارة أي قارئ بلا تبديل تشغيل.
  Future<void> switchReciter(String reciterId) async {
    if (reciterId == state.reciterId) return;
    // جولة قديمة لقارئ آخر يجب ألا تستمر بالكتابة فوق حالة القارئ الجديد.
    _cancelToken?.cancel();
    _cancelToken = null;
    _singleCancelToken?.cancel();
    _singleCancelToken = null;
    _singleRequest++;
    _singleInFlight = false;
    state = AudioDownloadState(reciterId: reciterId);
    await _scanExisting(reciterId);
  }

  /// فحص فعلي للملفات (وجود + حجم أكبر من صفر) — لا نثق بعلم محفوظ قد
  /// يترك سورة ناقصة معلَّمة "منزَّلة" بعد إلغاء أو انقطاع.
  Future<bool> _isSurahComplete(String reciterId, int surahId) async {
    final reciter = reciterById(reciterId);
    final dir = await _reciterDir(reciterId);
    if (reciter.mode == ReciterAudioMode.perSurahOnly) {
      final f = File(p.join(dir.path, '$surahId.mp3'));
      return await f.exists() && await f.length() > 0;
    }
    final count = kSurahAyahCounts[surahId] ?? 0;
    if (count == 0) return false;
    for (var ayah = 1; ayah <= count; ayah++) {
      final f = File(p.join(dir.path, '${surahId}_$ayah.mp3'));
      if (!await f.exists() || await f.length() == 0) return false;
    }
    return true;
  }

  Future<void> _scanExisting(String reciterId) async {
    final reciter = reciterById(reciterId);
    final dir = await _reciterDir(reciterId);
    if (reciter.mode == ReciterAudioMode.perSurahOnly) {
      final found = <int>{};
      await for (final entity in dir.list()) {
        if (entity is File) {
          final m = RegExp(r'^(\d+)\.mp3$').firstMatch(p.basename(entity.path));
          if (m != null) {
            final surah = int.parse(m.group(1)!);
            if (await entity.length() > 0) {
              found.add(surah);
            } else {
              try {
                await entity.delete();
              } catch (_) {}
            }
          }
        }
      }
      if (state.reciterId == reciterId) {
        state = state.copyWith(downloadedSurahs: found);
      }
      return;
    }
    // سورة "مكتملة" = كل ملفاتها الفردية موجودة وبحجم أكبر من ٠
    final bySurah = <int, int>{};
    await for (final entity in dir.list()) {
      if (entity is File) {
        final m = RegExp(
          r'^(\d+)_(\d+)\.mp3$',
        ).firstMatch(p.basename(entity.path));
        if (m != null) {
          final s = int.parse(m.group(1)!);
          if (await entity.length() > 0) {
            bySurah[s] = (bySurah[s] ?? 0) + 1;
          } else {
            try {
              await entity.delete();
            } catch (_) {}
          }
        }
      }
    }
    final ok = <int>{
      for (final entry in bySurah.entries)
        if (entry.value >= (kSurahAyahCounts[entry.key] ?? 999999)) entry.key,
    };
    if (state.reciterId == reciterId) {
      state = state.copyWith(downloadedSurahs: ok);
    }
  }

  void _setProgress(int surahId, double value) {
    if (state.currentSurah != surahId) return;
    state = state.copyWith(currentSurahProgress: value.clamp(0.0, 1.0));
  }

  void _markDownloaded(String reciterId, int surahId) {
    if (state.reciterId != reciterId) return;
    state = state.copyWith(
      downloadedSurahs: {...state.downloadedSurahs, surahId},
      failedSurahs: {...state.failedSurahs}..remove(surahId),
      errorMessage: null,
    );
  }

  static const int _kAyahConcurrency = 4;

  Future<DownloadResult> _downloadWithRetries({
    required String url,
    required File destination,
    CancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
    int maxRetries = 3,
  }) async {
    var result = await downloadResumable(
      dio: _client,
      url: url,
      destination: destination,
      cancelToken: cancelToken,
      onProgress: onProgress,
    );
    var attempts = 0;
    while (!result.success &&
        !result.cancelled &&
        !(cancelToken?.isCancelled ?? false) &&
        attempts < maxRetries) {
      attempts++;
      await Future.delayed(Duration(milliseconds: 400 * attempts));
      // إذا تكرر الفشل أثناء الاستئناف (مثلاً تغيّر خادم التحويل في archive.org
      // أو تلف ملف .part)، نحذف .part في المحاولة الثانية فصاعداً لنبدأ نظيفاً.
      if (attempts >= 2) {
        final partFile = File('${destination.path}.part');
        if (await partFile.exists()) {
          try {
            await partFile.delete();
          } catch (_) {}
        }
      }
      result = await downloadResumable(
        dio: _client,
        url: url,
        destination: destination,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
    }
    return result;
  }

  /// ينزّل سورة كاملة ويعيد `true` فقط إذا صارت كل ملفاتها موجودة فعلاً.
  /// [isBulk] يمنع تعارض التنزيل الفردي مع الجولة الجماعية (الجولة تنادي
  /// هذه الدالة تتابعياً بنفسها).
  Future<bool> downloadSurah(
    int surahId, {
    CancelToken? cancelToken,
    bool isBulk = false,
  }) async {
    if (!isBulk && _singleInFlight) {
      state = state.copyWith(
        errorMessage: 'يوجد تنزيل سورة آخر قيد التقدم حالياً',
      );
      return false;
    }
    final reciterId = state.reciterId;
    final reciter = reciterById(reciterId);
    final request = isBulk ? -1 : ++_singleRequest;

    if (!isBulk) {
      _singleInFlight = true;
      _singleCancelToken = CancelToken();
      state = state.copyWith(
        currentSurah: surahId,
        currentSurahProgress: 0,
        errorMessage: null,
      );
    }

    try {
      final dir = await _reciterDir(reciterId);
      if (await _isSurahComplete(reciterId, surahId)) {
        _markDownloaded(reciterId, surahId);
        return true;
      }

      final effectiveCancel = cancelToken ?? (isBulk ? null : _singleCancelToken);
      if (reciter.mode == ReciterAudioMode.perSurahOnly) {
        final f = File(p.join(dir.path, '$surahId.mp3'));
        final result = await _downloadWithRetries(
          url: surahAudioUrl(reciterId, surahId),
          destination: f,
          cancelToken: effectiveCancel,
          onProgress: (received, total) {
            if (total > 0) {
              _setProgress(surahId, (received / total).clamp(0.0, 1.0));
            }
          },
        );
        if (result.cancelled) return false;
        if (!result.success) {
          throw StateError(result.errorMessage ?? 'ملف الصوت فارغ');
        }
        _setProgress(surahId, 1);
      } else {
        final count = kSurahAyahCounts[surahId]!;
        var done = 0;
        var nextAyah = 1;
        Object? workerError;

        Future<void> runWorker() async {
          while (workerError == null && !(effectiveCancel?.isCancelled ?? false)) {
            final ayah = nextAyah++;
            if (ayah > count) return;
            final f = File(p.join(dir.path, '${surahId}_$ayah.mp3'));
            if (!await f.exists() || await f.length() == 0) {
              final result = await _downloadWithRetries(
                url: ayahAudioUrl(reciterId, surahId, ayah),
                destination: f,
                cancelToken: effectiveCancel,
                maxRetries: 4,
              );
              if (result.cancelled || (effectiveCancel?.isCancelled ?? false)) {
                return;
              }
              if (!result.success) {
                workerError = StateError(
                  result.errorMessage ?? 'تعذّر تنزيل الآية $ayah',
                );
                return;
              }
            }
            done++;
            _setProgress(surahId, done / count);
          }
        }

        final workerCount = count < _kAyahConcurrency ? count : _kAyahConcurrency;
        await Future.wait([for (var i = 0; i < workerCount; i++) runWorker()]);
        if (effectiveCancel?.isCancelled ?? false) return false;
        if (workerError != null) throw workerError!;
      }

      // حزام أمان أخير: الإلغاء قد يقع بين آخر ملف والتحقق، أو يترك ملفاً
      // صفرياً — لا نعلّم السورة منزَّلة إلا بعد فحص فعلي.
      if (!await _isSurahComplete(reciterId, surahId)) {
        throw StateError('لم تكتمل ملفات السورة');
      }
      _markDownloaded(reciterId, surahId);
      return true;
    } catch (e) {
      debugPrint('تعذّر تنزيل سورة $surahId: $e');
      if (state.reciterId == reciterId) {
        final detail = e is StateError ? e.message : '$e';
        state = state.copyWith(
          errorMessage: 'تعذّر تنزيل السورة: $detail',
          failedSurahs: {...state.failedSurahs, surahId},
        );
      }
      return false;
    } finally {
      if (!isBulk && _singleRequest == request) {
        _singleInFlight = false;
        _singleCancelToken = null;
        if (state.reciterId == reciterId) {
          state = state.copyWith(
            currentSurah: null,
            currentSurahProgress: null,
          );
        }
      }
    }
  }

  Future<void> deleteSurah(int surahId) async {
    final reciterId = state.reciterId;
    final dir = await _reciterDir(reciterId);
    await for (final entity in dir.list()) {
      final name = p.basename(entity.path);
      if (name == '$surahId.mp3' || name.startsWith('${surahId}_')) {
        await entity.delete();
      }
    }
    if (state.reciterId != reciterId) return;
    state = state.copyWith(
      downloadedSurahs: {...state.downloadedSurahs}..remove(surahId),
      failedSurahs: {...state.failedSurahs}..remove(surahId),
    );
  }

  Future<void> downloadAll() async {
    if (state.isBulkRunning || _singleInFlight) return;
    final reciterId = state.reciterId;
    final missing = [
      for (var s = 1; s <= 114; s++)
        if (!state.downloadedSurahs.contains(s)) s,
    ];
    if (missing.isEmpty) return;
    final token = CancelToken();
    _cancelToken = token;
    state = state.copyWith(
      isBulkRunning: true,
      bulkCompleted: 0,
      bulkTotal: missing.length,
      currentSurah: null,
      currentSurahProgress: null,
      failedSurahs: const {},
      errorMessage: null,
    );
    try {
      for (final s in missing) {
        if (token.isCancelled) break;
        if (state.reciterId != reciterId) {
          break; // بدّل المستخدم القارئ أثناء التنزيل الجماعي
        }
        state = state.copyWith(currentSurah: s, currentSurahProgress: 0);
        await downloadSurah(s, cancelToken: token, isBulk: true);
        if (state.reciterId != reciterId) break;
        if (state.downloadedSurahs.contains(s)) {
          state = state.copyWith(bulkCompleted: state.bulkCompleted + 1);
        }
      }
    } catch (e) {
      debugPrint('خطأ في التنزيل الصوتي الجماعي: $e');
    } finally {
      if (state.reciterId == reciterId) {
        state = state.copyWith(
          isBulkRunning: false,
          currentSurah: null,
          currentSurahProgress: null,
        );
      }
    }
  }

  void cancelSingle() {
    _singleCancelToken?.cancel();
    _singleCancelToken = null;
    _singleInFlight = false;
    state = state.copyWith(currentSurah: null, currentSurahProgress: null);
  }

  void cancelBulk() => _cancelToken?.cancel();

  Future<void> deleteAll() async {
    final reciterId = state.reciterId;
    _cancelToken?.cancel();
    _cancelToken = null;
    final dir = await _reciterDir(reciterId);
    if (await dir.exists()) await dir.delete(recursive: true);
    if (state.reciterId != reciterId) return;
    state = AudioDownloadState(reciterId: reciterId);
  }
}

final audioDownloadControllerProvider =
    NotifierProvider<AudioDownloadController, AudioDownloadState>(
      AudioDownloadController.new,
    );

/// عدد آيات كل سورة (١-١١٤) — ثابت معروف بلا حاجة استعلام قاعدة بيانات،
/// يُستخدَم فقط لبناء روابط التنزيل والتحقّق من الاكتمال. المصدر: عدّ
/// آيات المصحف القياسي (نفس ترقيم `Ayahs.ayah` بقاعدة بيانات المشروع).
const Map<int, int> kSurahAyahCounts = {
  1: 7,
  2: 286,
  3: 200,
  4: 176,
  5: 120,
  6: 165,
  7: 206,
  8: 75,
  9: 129,
  10: 109,
  11: 123,
  12: 111,
  13: 43,
  14: 52,
  15: 99,
  16: 128,
  17: 111,
  18: 110,
  19: 98,
  20: 135,
  21: 112,
  22: 78,
  23: 118,
  24: 64,
  25: 77,
  26: 227,
  27: 93,
  28: 88,
  29: 69,
  30: 60,
  31: 34,
  32: 30,
  33: 73,
  34: 54,
  35: 45,
  36: 83,
  37: 182,
  38: 88,
  39: 75,
  40: 85,
  41: 54,
  42: 53,
  43: 89,
  44: 59,
  45: 37,
  46: 35,
  47: 38,
  48: 29,
  49: 18,
  50: 45,
  51: 60,
  52: 49,
  53: 62,
  54: 55,
  55: 78,
  56: 96,
  57: 29,
  58: 22,
  59: 24,
  60: 13,
  61: 14,
  62: 11,
  63: 11,
  64: 18,
  65: 12,
  66: 12,
  67: 30,
  68: 52,
  69: 52,
  70: 44,
  71: 28,
  72: 28,
  73: 20,
  74: 56,
  75: 40,
  76: 31,
  77: 50,
  78: 40,
  79: 46,
  80: 42,
  81: 29,
  82: 19,
  83: 36,
  84: 25,
  85: 22,
  86: 17,
  87: 19,
  88: 26,
  89: 30,
  90: 20,
  91: 15,
  92: 21,
  93: 11,
  94: 8,
  95: 8,
  96: 19,
  97: 5,
  98: 8,
  99: 8,
  100: 11,
  101: 11,
  102: 8,
  103: 3,
  104: 9,
  105: 5,
  106: 4,
  107: 7,
  108: 3,
  109: 6,
  110: 3,
  111: 5,
  112: 4,
  113: 5,
  114: 6,
};
