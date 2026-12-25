import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/data/download_helper.dart';
import 'adhan_voices.dart';

final adhanDownloadServiceProvider = Provider<AdhanDownloadService>((ref) {
  return AdhanDownloadService.instance;
});

final adhanDownloadedVoicesProvider =
    NotifierProvider<AdhanDownloadedNotifier, Set<String>>(
      AdhanDownloadedNotifier.new,
    );

class AdhanDownloadedNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    ref.keepAlive();
    unawaited(refresh());
    return {};
  }

  Future<void> refresh() async {
    final downloaded = <String>{};
    for (final voice in kAdhanVoices) {
      if (voice.assetPath != null) {
        downloaded.add(voice.id);
        continue;
      }
      final file = await AdhanDownloadService.instance.getLocalFile(voice.id);
      if (file != null && await file.exists() && await file.length() > 1000) {
        downloaded.add(voice.id);
      }
    }
    state = downloaded;
  }
}

/// حالة عامة لتنزيلات أصوات الأذان (keepAlive) — تستمر بالخلفية عند إغلاق الورقة أو الشاشة.
class AdhanDownloadState {
  const AdhanDownloadState({
    this.progressByVoice = const {},
    this.errorsByVoice = const {},
  });

  final Map<String, double> progressByVoice;
  final Map<String, String> errorsByVoice;

  bool isDownloading(String voiceId) => progressByVoice.containsKey(voiceId);
  double? progressFor(String voiceId) => progressByVoice[voiceId];
  String? errorFor(String voiceId) => errorsByVoice[voiceId];

  AdhanDownloadState copyWith({
    Map<String, double>? progressByVoice,
    Map<String, String>? errorsByVoice,
  }) {
    return AdhanDownloadState(
      progressByVoice: progressByVoice ?? this.progressByVoice,
      errorsByVoice: errorsByVoice ?? this.errorsByVoice,
    );
  }
}

class AdhanDownloadController extends Notifier<AdhanDownloadState> {
  final Map<String, CancelToken> _cancelTokens = {};

  @override
  AdhanDownloadState build() {
    ref.keepAlive();
    ref.onDispose(() {
      for (final token in _cancelTokens.values) {
        token.cancel();
      }
      _cancelTokens.clear();
    });
    return const AdhanDownloadState();
  }

  Future<AdhanDownloadOutcome> download(AdhanVoice voice) async {
    if (voice.assetPath != null) {
      return const AdhanDownloadOutcome(success: true);
    }
    if (voice.remoteUrl == null) {
      return const AdhanDownloadOutcome(
        success: false,
        errorMessage: 'لا يوجد رابط تنزيل لهذا الصوت',
      );
    }
    if (_cancelTokens.containsKey(voice.id)) {
      return const AdhanDownloadOutcome(success: false, inProgress: true);
    }

    final token = CancelToken();
    _cancelTokens[voice.id] = token;
    state = state.copyWith(
      progressByVoice: {...state.progressByVoice, voice.id: 0.0},
      errorsByVoice: {...state.errorsByVoice}..remove(voice.id),
    );

    final outcome = await AdhanDownloadService.instance.downloadVoiceDetailed(
      voice,
      cancelToken: token,
      onProgress: (ratio) {
        final clamped = ratio.clamp(0.0, 1.0);
        state = state.copyWith(
          progressByVoice: {...state.progressByVoice, voice.id: clamped},
        );
      },
    );

    _cancelTokens.remove(voice.id);
    final nextProgress = {...state.progressByVoice}..remove(voice.id);
    final nextErrors = {...state.errorsByVoice};
    if (outcome.success || outcome.cancelled) {
      nextErrors.remove(voice.id);
    } else if (outcome.errorMessage != null) {
      nextErrors[voice.id] = outcome.errorMessage!;
    }
    state = state.copyWith(
      progressByVoice: nextProgress,
      errorsByVoice: nextErrors,
    );

    if (outcome.success) {
      await ref.read(adhanDownloadedVoicesProvider.notifier).refresh();
    }
    return outcome;
  }

  void cancel(String voiceId) {
    _cancelTokens[voiceId]?.cancel();
  }

  void clearError(String voiceId) {
    if (!state.errorsByVoice.containsKey(voiceId)) return;
    state = state.copyWith(
      errorsByVoice: {...state.errorsByVoice}..remove(voiceId),
    );
  }
}

final adhanDownloadControllerProvider =
    NotifierProvider<AdhanDownloadController, AdhanDownloadState>(
      AdhanDownloadController.new,
    );

class AdhanDownloadOutcome {
  const AdhanDownloadOutcome({
    required this.success,
    this.errorMessage,
    this.cancelled = false,
    this.inProgress = false,
  });

  final bool success;
  final String? errorMessage;
  final bool cancelled;
  final bool inProgress;
}

class AdhanDownloadService {
  AdhanDownloadService._();
  static final AdhanDownloadService instance = AdhanDownloadService._();

  final Dio _dio = createDownloadDio();
  final ValueNotifier<Map<String, double>> downloadProgress = ValueNotifier({});

  Future<Directory> _getAdhanDir() async {
    final docDir = await getApplicationDocumentsDirectory();
    final adhanDir = Directory(p.join(docDir.path, 'adhan_voices'));
    if (!await adhanDir.exists()) {
      await adhanDir.create(recursive: true);
    }
    return adhanDir;
  }

  Future<File?> getLocalFile(String voiceId) async {
    try {
      final dir = await _getAdhanDir();
      final ext = adhanVoiceById(voiceId).fileExtension;
      final primary = File(p.join(dir.path, '$voiceId.$ext'));
      if (await primary.exists()) return primary;
      if (ext != 'mp3') {
        final mp3Fallback = File(p.join(dir.path, '$voiceId.mp3'));
        if (await mp3Fallback.exists()) return mp3Fallback;
      }
      return primary;
    } catch (_) {
      return null;
    }
  }

  Future<bool> isDownloaded(String voiceId) async {
    final voice = adhanVoiceById(voiceId);
    if (voice.assetPath != null) return true;
    final file = await getLocalFile(voiceId);
    return file != null && await file.exists() && await file.length() > 1000;
  }

  Future<String?> getEffectiveAudioPath(AdhanVoice voice) async {
    final file = await getLocalFile(voice.id);
    if (file != null && await file.exists() && await file.length() > 1000) {
      return file.path;
    }
    if (voice.assetPath != null) {
      return voice.assetPath;
    }
    return voice.remoteUrl;
  }

  Future<AdhanDownloadOutcome> downloadVoiceDetailed(
    AdhanVoice voice, {
    CancelToken? cancelToken,
    void Function(double progress)? onProgress,
  }) async {
    if (voice.remoteUrl == null) {
      return const AdhanDownloadOutcome(
        success: false,
        errorMessage: 'لا يوجد رابط تنزيل لهذا الصوت',
      );
    }
    final file = await getLocalFile(voice.id);
    if (file == null) {
      return const AdhanDownloadOutcome(
        success: false,
        errorMessage: 'تعذّر الوصول لمسار التخزين على الجهاز',
      );
    }

    try {
      final result = await downloadResumable(
        dio: _dio,
        url: voice.remoteUrl!,
        destination: file,
        cancelToken: cancelToken,
        onProgress: (received, total) {
          if (total > 0) {
            final ratio = (received / total).clamp(0.0, 1.0);
            onProgress?.call(ratio);
            downloadProgress.value = {
              ...downloadProgress.value,
              voice.id: ratio,
            };
          }
        },
      );

      final nextMap = Map<String, double>.from(downloadProgress.value)
        ..remove(voice.id);
      downloadProgress.value = nextMap;

      if (result.cancelled) {
        return const AdhanDownloadOutcome(success: false, cancelled: true);
      }

      if (result.success && await file.exists() && await file.length() > 1000) {
        return const AdhanDownloadOutcome(success: true);
      }

      final msg = result.errorMessage ?? 'ملف الأذان غير مكتمل أو تعذّر تنزيله';
      final is404 = msg.contains('404');
      return AdhanDownloadOutcome(
        success: false,
        errorMessage: is404
            ? 'صوت "${voice.label}" غير مرفوع على الخادم حالياً (إصدار adhan-v1 غير متاح بعد)'
            : msg,
      );
    } catch (e) {
      debugPrint('Adhan download error for ${voice.id}: $e');
      downloadProgress.value = Map<String, double>.from(downloadProgress.value)
        ..remove(voice.id);
      return AdhanDownloadOutcome(
        success: false,
        errorMessage: formatDownloadError(e, resourceLabel: voice.label),
      );
    }
  }

  Future<bool> downloadVoice(
    AdhanVoice voice, {
    void Function(double progress)? onProgress,
  }) async {
    final res = await downloadVoiceDetailed(voice, onProgress: onProgress);
    return res.success;
  }

  Future<void> deleteVoice(String voiceId) async {
    final file = await getLocalFile(voiceId);
    if (file != null && await file.exists()) {
      await file.delete();
    }
    final partFile = file != null ? File('${file.path}.part') : null;
    if (partFile != null && await partFile.exists()) {
      await partFile.delete();
    }
  }
}
