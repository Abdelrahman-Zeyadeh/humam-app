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
/// حالة تنزيل سورة واحدة نشطة أو منتظرة بالخلفية.
class SurahDownloadProgress {
  const SurahDownloadProgress({
    required this.reciterId,
    required this.surahId,
    this.progress = 0.0,
    this.label = 'جارٍ الاتصال…',
    this.queued = false,
  });

  final String reciterId;
  final int surahId;
  final double progress;
  final String label;
  final bool queued;

  String get key => '${reciterId}_$surahId';

  SurahDownloadProgress copyWith({
    double? progress,
    String? label,
    bool? queued,
  }) =>
      SurahDownloadProgress(
        reciterId: reciterId,
        surahId: surahId,
        progress: progress ?? this.progress,
        label: label ?? this.label,
        queued: queued ?? this.queued,
      );
}

class AudioDownloadState {
  const AudioDownloadState({
    required this.reciterId,
    this.downloadedSurahs = const {},
    this.isBulkRunning = false,
    this.bulkCompleted = 0,
    this.bulkTotal = 114,
    this.currentSurah,
    this.currentSurahProgress,
    this.activeReciterId,
    this.activeDownloads = const {},
    this.downloadedByReciter = const {},
    this.currentProgressLabel,
    this.failedSurahs = const {},
    this.errorMessage,
    this.errorSeq = 0,
    this.noticeMessage,
    this.noticeSeq = 0,
  });

  final String reciterId;

  /// القارئ الذي يملك أحدث مهمة تنزيل جارية بالخلفية (قد يختلف عن [reciterId] المعروض).
  final String? activeReciterId;

  /// خريطة كل السور الجاري تنزيلها بالتوازي أو المنتظرة في الطابور (`reciterId_surahId`).
  final Map<String, SurahDownloadProgress> activeDownloads;

  /// ذاكرة السور المنزّلة لكل قارئ حتى لا يختفي مؤشر "متوفرة محلياً" عند تبديل القارئ.
  final Map<String, Set<int>> downloadedByReciter;

  /// وصف تقدّم مباشر (مثل "آية ٤ من ٢٨٦" أو "١.٢ / ٣.٤ ميجا").
  final String? currentProgressLabel;

  /// يتحقق من وجود السورة منزَّلة لأي قارئ (وليس فقط `reciterId` المعروض بشاشة التنزيلات).
  bool isSurahDownloaded(String targetReciterId, int surahId) {
    final cached = downloadedByReciter[targetReciterId];
    if (cached != null) return cached.contains(surahId);
    return reciterId == targetReciterId && downloadedSurahs.contains(surahId);
  }

  /// يعيد تقدّم سورة بعينها إن كانت قيد التنزيل أو بالانتظار.
  SurahDownloadProgress? progressFor(String targetReciterId, int surahId) =>
      activeDownloads['${targetReciterId}_$surahId'];

  /// يتحقق إن كانت هذه السورة بالذات تُنزَّل حالياً أو بالانتظار لهذا القارئ.
  bool isDownloadingSurah(String targetReciterId, int surahId) {
    if (activeDownloads.containsKey('${targetReciterId}_$surahId')) return true;
    return isBulkRunning &&
        currentSurah == surahId &&
        (activeReciterId ?? reciterId) == targetReciterId;
  }

  List<SurahDownloadProgress> activeDownloadsForReciter(String targetReciterId) =>
      activeDownloads.values
          .where((entry) => entry.reciterId == targetReciterId)
          .toList(growable: false);

  /// سور (١-١١٤) محمَّلة محلياً بالكامل لـ[reciterId] — مصدر الحقيقة فحص
  /// ملفات فعلي، لا علم SharedPreferences قد يكذب.
  final Set<int> downloadedSurahs;
  final bool isBulkRunning;

  /// تقدّم الجولة الجماعية الحالية: [bulkCompleted] من [bulkTotal] سورة
  /// **مفقودة عند بدء الجولة** (لا من ١١٤ دائماً) — حتى لا يبدأ الشريط من
  /// منتصف الطريق إذا كانت بعض السور منزَّلة أصلاً.
  final int bulkCompleted;
  final int bulkTotal;

  /// السورة الأساسية الجاري تنزيلها الآن ونسبة تقدّمها (`null` إن لم يكن التنزيل جارياً).
  final int? currentSurah;
  final double? currentSurahProgress;

  /// هل يوجد أي تنزيل نشط حالياً بالخلفية (لأي قارئ).
  bool get hasActiveDownload =>
      isBulkRunning || activeDownloads.isNotEmpty || currentSurah != null;

  /// سور فشل تنزيلها في آخر جولة — تبقى ظاهرة للمستخدم مع زر إعادة محاولة
  /// بدل رسالة عابرة قد تفوت.
  final Set<int> failedSurahs;
  final String? errorMessage;
  final int errorSeq;

  /// إشعار عابر (نجاح / موجودة مسبقاً / تحذير) مع عدّاد تسلسلي حتى تتكرّر
  /// رسالة التنبيه دائماً لو ضغط المستخدم على نفس الزر مرّتين.
  final String? noticeMessage;
  final int noticeSeq;

  AudioDownloadState copyWith({
    String? reciterId,
    Set<int>? downloadedSurahs,
    bool? isBulkRunning,
    int? bulkCompleted,
    int? bulkTotal,
    Object? currentSurah = _sentinel,
    Object? currentSurahProgress = _sentinel,
    Object? activeReciterId = _sentinel,
    Map<String, SurahDownloadProgress>? activeDownloads,
    Map<String, Set<int>>? downloadedByReciter,
    Object? currentProgressLabel = _sentinel,
    Set<int>? failedSurahs,
    Object? errorMessage = _sentinel,
    int? errorSeq,
    Object? noticeMessage = _sentinel,
    int? noticeSeq,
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
          : (currentSurahProgress as num?)?.toDouble(),
      activeReciterId: identical(activeReciterId, _sentinel)
          ? this.activeReciterId
          : activeReciterId as String?,
      activeDownloads: activeDownloads ?? this.activeDownloads,
      downloadedByReciter: downloadedByReciter ?? this.downloadedByReciter,
      currentProgressLabel: identical(currentProgressLabel, _sentinel)
          ? this.currentProgressLabel
          : currentProgressLabel as String?,
      failedSurahs: failedSurahs ?? this.failedSurahs,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
      errorSeq: errorSeq ?? this.errorSeq,
      noticeMessage: identical(noticeMessage, _sentinel)
          ? this.noticeMessage
          : noticeMessage as String?,
      noticeSeq: noticeSeq ?? this.noticeSeq,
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
  static const int _kMaxConcurrentSurahs = 3;

  CancelToken? _cancelToken;
  final Map<String, CancelToken> _singleCancelTokens = {};
  final Set<String> _runningKeys = {};
  final List<({String reciterId, int surahId})> _pendingQueue = [];
  final Map<String, int> _lastTaskEmitMs = {};
  Dio? _dio;
  final Set<String> _scanningReciters = <String>{};

  Dio get _client => _dio ??= createDownloadDio();

  @override
  AudioDownloadState build() {
    // إبقاء التنزيل مستمراً بالخلفية حتى عند الخروج من شاشة التنزيلات أو تبديل التبويب
    ref.keepAlive();
    final reciterId = ref.read(audioPrefsProvider).reciterId;
    ref.onDispose(() {
      _cancelToken?.cancel();
      _cancelToken = null;
      for (final tok in _singleCancelTokens.values) {
        tok.cancel();
      }
      _singleCancelTokens.clear();
      _runningKeys.clear();
      _pendingQueue.clear();
      final dio = _dio;
      _dio = null;
      dio?.close(force: true);
    });
    unawaited(_scanExisting(reciterId));
    return AudioDownloadState(reciterId: reciterId);
  }

  /// يبدّل القارئ المعروض بشاشة التنزيلات ويعيد مسح ملفاته **دون إلغاء**
  /// التنزيل الجاري بالخلفية — يبقى التقدم ظاهراً ومستمراً حتى اكتماله.
  Future<void> switchReciter(String reciterId) async {
    if (reciterId == state.reciterId) return;
    state = state.copyWith(
      reciterId: reciterId,
      downloadedSurahs: state.downloadedByReciter[reciterId] ?? const {},
      failedSurahs: const {},
      errorMessage: null,
    );
    await _scanExisting(reciterId);
  }

  /// يضمن فحص مجلد قارئ معيّن مرّة واحدة لتحديث مؤشر "متوفرة محلياً" في
  /// شريط التشغيل ونافذة الاستماع دون تبديل القارئ المعروض بشاشة التنزيلات.
  Future<void> ensureReciterScanned(String reciterId) async {
    if (state.downloadedByReciter.containsKey(reciterId) ||
        _scanningReciters.contains(reciterId)) {
      return;
    }
    _scanningReciters.add(reciterId);
    try {
      await _scanExisting(reciterId);
    } finally {
      _scanningReciters.remove(reciterId);
    }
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
      final updatedMap = {...state.downloadedByReciter, reciterId: found};
      state = state.copyWith(
        downloadedByReciter: updatedMap,
        downloadedSurahs: state.reciterId == reciterId
            ? found
            : state.downloadedSurahs,
      );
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
    final updatedMap = {...state.downloadedByReciter, reciterId: ok};
    state = state.copyWith(
      downloadedByReciter: updatedMap,
      downloadedSurahs: state.reciterId == reciterId
          ? ok
          : state.downloadedSurahs,
    );
  }

  int _lastProgressEmitMs = 0;

  void _setProgress(
    int surahId,
    double value, {
    String? reciterId,
    String? label,
    bool force = false,
  }) {
    final clamped = value.clamp(0.0, 1.0);
    if (reciterId != null) {
      final key = '${reciterId}_$surahId';
      final existing = state.activeDownloads[key];
      if (existing != null) {
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final prevEmit = _lastTaskEmitMs[key] ?? 0;
        if (!force && prevEmit > 0 && clamped < 1.0 && nowMs - prevEmit < 150) {
          return;
        }
        _lastTaskEmitMs[key] = nowMs;
        final updatedActive = {
          ...state.activeDownloads,
          key: existing.copyWith(
            progress: clamped,
            label: label ?? existing.label,
            queued: false,
          ),
        };
        state = state.copyWith(
          activeDownloads: updatedActive,
          activeReciterId: reciterId,
          currentSurah: surahId,
          currentSurahProgress: clamped,
          currentProgressLabel: label ?? existing.label,
        );
        return;
      }
    }
    if (state.currentSurah != surahId) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!force && clamped < 1.0 && nowMs - _lastProgressEmitMs < 150) return;
    _lastProgressEmitMs = nowMs;
    state = state.copyWith(
      currentSurahProgress: clamped,
      currentProgressLabel: label ?? state.currentProgressLabel,
    );
  }

  void _markDownloaded(String reciterId, int surahId) {
    final existing = state.downloadedByReciter[reciterId] ?? const <int>{};
    final updatedForReciter = {...existing, surahId};
    final updatedMap = {...state.downloadedByReciter, reciterId: updatedForReciter};
    state = state.copyWith(
      downloadedByReciter: updatedMap,
      downloadedSurahs: state.reciterId == reciterId
          ? updatedForReciter
          : state.downloadedSurahs,
      failedSurahs: state.reciterId == reciterId
          ? ({...state.failedSurahs}..remove(surahId))
          : state.failedSurahs,
      errorMessage: null,
    );
  }

  /// توازي ٤ آيات معاً لتسريع تنزيل السور مع الحفاظ على استقرار الخادم.
  static const int _kAyahConcurrency = 4;

  static String _formatDownloadBytes(int bytes) {
    if (bytes < 1024 * 1024) {
      final kb = (bytes / 1024).round();
      return '$kb ك.ب';
    }
    return '${(bytes / 1048576).toStringAsFixed(1)} ميجا';
  }

  Future<DownloadResult> _downloadWithRetries({
    required String url,
    required File destination,
    CancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
    void Function(int attempt)? onRetry,
    int maxRetries = 2,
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
        !result.permanent &&
        !(cancelToken?.isCancelled ?? false) &&
        attempts < maxRetries) {
      attempts++;
      onRetry?.call(attempts + 1);
      await Future.delayed(Duration(milliseconds: 350 * attempts));
      // حذف ملف .part القديم في المحاولة الثانية فصاعداً للبدء النظيف.
      if (attempts >= 1) {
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

  /// ينزّل سورة كاملة — يدعم الآن تنزيل عدّة سور بالتوازي (حتى ٣ سور بنفس
  /// الوقت) مع وضع السور الإضافية في طابور انتظار تلقائي دون رفض أو تعطيل.
  Future<bool> downloadSurah(
    int surahId, {
    String? targetReciterId,
    CancelToken? cancelToken,
    bool isBulk = false,
  }) async {
    final reciterId = targetReciterId ?? state.reciterId;
    final key = '${reciterId}_$surahId';

    if (!isBulk && state.isBulkRunning) {
      state = state.copyWith(
        noticeMessage: 'جولة تنزيل الكل جارية حالياً — هذه السورة ضمن القائمة',
        noticeSeq: state.noticeSeq + 1,
      );
      return false;
    }

    if (!isBulk && state.activeDownloads.containsKey(key)) {
      state = state.copyWith(
        noticeMessage: 'السورة قيد التنزيل أو في الانتظار بالفعل',
        noticeSeq: state.noticeSeq + 1,
      );
      return false;
    }

    if (!isBulk && _runningKeys.length >= _kMaxConcurrentSurahs) {
      _pendingQueue.add((reciterId: reciterId, surahId: surahId));
      final updatedActive = {
        ...state.activeDownloads,
        key: SurahDownloadProgress(
          reciterId: reciterId,
          surahId: surahId,
          progress: 0.0,
          label: 'في الانتظار…',
          queued: true,
        ),
      };
      state = state.copyWith(
        activeDownloads: updatedActive,
        noticeMessage: 'أُضيفت السورة إلى طابور التنزيل',
        noticeSeq: state.noticeSeq + 1,
      );
      return true;
    }

    return _executeSurahDownload(
      surahId,
      reciterId: reciterId,
      cancelToken: cancelToken,
      isBulk: isBulk,
    );
  }

  void _drainQueue() {
    while (_runningKeys.length < _kMaxConcurrentSurahs &&
        _pendingQueue.isNotEmpty &&
        !state.isBulkRunning) {
      final next = _pendingQueue.removeAt(0);
      final key = '${next.reciterId}_${next.surahId}';
      if (!state.activeDownloads.containsKey(key)) continue;
      unawaited(
        _executeSurahDownload(
          next.surahId,
          reciterId: next.reciterId,
          isBulk: false,
        ),
      );
    }
  }

  Future<bool> _executeSurahDownload(
    int surahId, {
    required String reciterId,
    CancelToken? cancelToken,
    bool isBulk = false,
  }) async {
    final reciter = reciterById(reciterId);
    final key = '${reciterId}_$surahId';
    CancelToken? ownToken;

    if (!isBulk) {
      ownToken = CancelToken();
      _singleCancelTokens[key] = ownToken;
      _runningKeys.add(key);
      _lastTaskEmitMs[key] = 0;
      final updatedActive = {
        ...state.activeDownloads,
        key: SurahDownloadProgress(
          reciterId: reciterId,
          surahId: surahId,
          progress: 0.0,
          label: 'جارٍ الاتصال…',
          queued: false,
        ),
      };
      state = state.copyWith(
        activeDownloads: updatedActive,
        activeReciterId: reciterId,
        currentSurah: surahId,
        currentSurahProgress: 0.0,
        currentProgressLabel: 'جارٍ الاتصال…',
        errorMessage: null,
      );
    }

    try {
      final dir = await _reciterDir(reciterId);
      if (await _isSurahComplete(reciterId, surahId)) {
        _markDownloaded(reciterId, surahId);
        if (!isBulk) {
          state = state.copyWith(
            noticeMessage: 'هذه السورة منزَّلة بالفعل وجاهزة للاستماع بلا إنترنت',
            noticeSeq: state.noticeSeq + 1,
          );
        }
        return true;
      }

      final effectiveCancel = cancelToken ?? ownToken;
      if (reciter.mode == ReciterAudioMode.perSurahOnly) {
        final f = File(p.join(dir.path, '$surahId.mp3'));
        final result = await _downloadWithRetries(
          url: surahAudioUrl(reciterId, surahId),
          destination: f,
          cancelToken: effectiveCancel,
          maxRetries: 2,
          onRetry: (attempt) {
            _setProgress(
              surahId,
              0.0,
              reciterId: isBulk ? null : reciterId,
              label: 'إعادة المحاولة ($attempt)…',
              force: true,
            );
          },
          onProgress: (received, total) {
            final recLabel = _formatDownloadBytes(received);
            if (total > 0) {
              final totLabel = _formatDownloadBytes(total);
              _setProgress(
                surahId,
                (received / total).clamp(0.0, 1.0),
                reciterId: isBulk ? null : reciterId,
                label: '$recLabel / $totLabel',
              );
            } else {
              _setProgress(
                surahId,
                0.0,
                reciterId: isBulk ? null : reciterId,
                label: recLabel,
              );
            }
          },
        );
        if (result.cancelled) return false;
        if (!result.success) {
          throw StateError(result.errorMessage ?? 'ملف الصوت غير مكتمل أو تعذّر الوصول إليه');
        }
        _setProgress(
          surahId,
          1,
          reciterId: isBulk ? null : reciterId,
          label: 'اكتمل التنزيل',
          force: true,
        );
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
              _setProgress(
                surahId,
                done / count,
                reciterId: isBulk ? null : reciterId,
                label: 'جارٍ تحميل آية $ayah من $count…',
                force: done == 0 && ayah == 1,
              );
              final result = await _downloadWithRetries(
                url: ayahAudioUrl(reciterId, surahId, ayah),
                destination: f,
                cancelToken: effectiveCancel,
                maxRetries: 2,
                onRetry: (attempt) {
                  _setProgress(
                    surahId,
                    done / count,
                    reciterId: isBulk ? null : reciterId,
                    label: 'إعادة آية $ayah من $count ($attempt)…',
                    force: true,
                  );
                },
                onProgress: (received, total) {
                  final frac = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
                  _setProgress(
                    surahId,
                    ((done + frac) / count).clamp(0.0, 1.0),
                    reciterId: isBulk ? null : reciterId,
                    label:
                        'آية $ayah من $count · ${_formatDownloadBytes(received)}',
                  );
                },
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
            _setProgress(
              surahId,
              done / count,
              reciterId: isBulk ? null : reciterId,
              label: 'آية $done من $count',
              force: done == count,
            );
          }
        }

        final workerCount = count < _kAyahConcurrency ? count : _kAyahConcurrency;
        await Future.wait([for (var i = 0; i < workerCount; i++) runWorker()]);
        if (effectiveCancel?.isCancelled ?? false) return false;
        if (workerError != null) throw workerError!;
      }

      if (!await _isSurahComplete(reciterId, surahId)) {
        throw StateError('لم تكتمل جميع ملفات السورة بعد');
      }
      _markDownloaded(reciterId, surahId);
      if (!isBulk) {
        state = state.copyWith(
          noticeMessage: 'تم تنزيل السورة $surahId بنجاح',
          noticeSeq: state.noticeSeq + 1,
        );
      }
      return true;
    } catch (e) {
      debugPrint('تعذّر تنزيل سورة $surahId ($reciterId): $e');
      final detail = e is StateError ? e.message : formatDownloadError(e);
      state = state.copyWith(
        errorMessage: 'تعذّر تنزيل السورة $surahId: $detail',
        errorSeq: state.errorSeq + 1,
        failedSurahs: state.reciterId == reciterId
            ? {...state.failedSurahs, surahId}
            : state.failedSurahs,
      );
      return false;
    } finally {
      if (!isBulk) {
        _runningKeys.remove(key);
        _singleCancelTokens.remove(key);
        _lastTaskEmitMs.remove(key);
        final updatedActive = {...state.activeDownloads}..remove(key);
        final nextPrimary = updatedActive.values.firstOrNull;
        state = state.copyWith(
          activeDownloads: updatedActive,
          activeReciterId: nextPrimary?.reciterId,
          currentSurah: nextPrimary?.surahId,
          currentSurahProgress: nextPrimary?.progress,
          currentProgressLabel: nextPrimary?.label,
        );
        _drainQueue();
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
    final updatedForReciter = {
      ...(state.downloadedByReciter[reciterId] ?? state.downloadedSurahs),
    }..remove(surahId);
    final updatedMap = {
      ...state.downloadedByReciter,
      reciterId: updatedForReciter,
    };
    state = state.copyWith(
      downloadedByReciter: updatedMap,
      downloadedSurahs: state.reciterId == reciterId
          ? updatedForReciter
          : state.downloadedSurahs,
      failedSurahs: state.reciterId == reciterId
          ? ({...state.failedSurahs}..remove(surahId))
          : state.failedSurahs,
    );
  }

  Future<void> downloadAll() async {
    if (state.isBulkRunning || _runningKeys.isNotEmpty) return;
    final reciterId = state.reciterId;
    final missing = [
      for (var s = 1; s <= 114; s++)
        if (!state.downloadedSurahs.contains(s)) s,
    ];
    if (missing.isEmpty) return;
    final token = CancelToken();
    _cancelToken = token;
    state = state.copyWith(
      activeReciterId: reciterId,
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
        state = state.copyWith(currentSurah: s, currentSurahProgress: 0.0);
        final ok = await downloadSurah(
          s,
          targetReciterId: reciterId,
          cancelToken: token,
          isBulk: true,
        );
        if (ok) {
          state = state.copyWith(bulkCompleted: state.bulkCompleted + 1);
        }
      }
    } catch (e) {
      debugPrint('خطأ في التنزيل الصوتي الجماعي: $e');
    } finally {
      state = state.copyWith(
        activeReciterId: null,
        isBulkRunning: false,
        currentSurah: null,
        currentSurahProgress: null,
      );
    }
  }

  /// يلغي تنزيل سورة واحدة محدّدة (أو يزيلها من طابور الانتظار) دون إيقاف البقية.
  void cancelSurah(String reciterId, int surahId) {
    final key = '${reciterId}_$surahId';
    _pendingQueue.removeWhere((e) => e.reciterId == reciterId && e.surahId == surahId);
    final tok = _singleCancelTokens.remove(key);
    tok?.cancel();
    _runningKeys.remove(key);
    _lastTaskEmitMs.remove(key);
    final updatedActive = {...state.activeDownloads}..remove(key);
    final nextPrimary = updatedActive.values.firstOrNull;
    state = state.copyWith(
      activeDownloads: updatedActive,
      activeReciterId: nextPrimary?.reciterId,
      currentSurah: nextPrimary?.surahId,
      currentSurahProgress: nextPrimary?.progress,
      currentProgressLabel: nextPrimary?.label,
    );
    _drainQueue();
  }

  void cancelSingle() {
    _pendingQueue.clear();
    final tokens = _singleCancelTokens.values.toList();
    _singleCancelTokens.clear();
    for (final tok in tokens) {
      tok.cancel();
    }
    _runningKeys.clear();
    _lastTaskEmitMs.clear();
    state = state.copyWith(
      activeDownloads: const {},
      activeReciterId: null,
      currentSurah: null,
      currentSurahProgress: null,
      currentProgressLabel: null,
    );
  }

  void cancelBulk() => _cancelToken?.cancel();

  Future<void> deleteAll() async {
    final reciterId = state.reciterId;
    _cancelToken?.cancel();
    _cancelToken = null;
    final dir = await _reciterDir(reciterId);
    if (await dir.exists()) await dir.delete(recursive: true);
    final updatedMap = {...state.downloadedByReciter}..remove(reciterId);
    if (state.reciterId != reciterId) {
      state = state.copyWith(downloadedByReciter: updatedMap);
      return;
    }
    state = AudioDownloadState(
      reciterId: reciterId,
      downloadedByReciter: updatedMap,
    );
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
