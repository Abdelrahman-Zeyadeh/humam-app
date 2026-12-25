import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/config/remote_assets_config.dart';
import '../../core/data/download_helper.dart';
import '../../core/data/user/user_prefs.dart';

/// نسخ النموذج المحلي المدعومة للتسميع الصوتي (`sherpa-onnx` Whisper int8).
enum QuranAsrModelVariant {
  baseArQuran(
    id: 'base-ar-quran',
    titleAr: 'الأساسي الدقيق (Whisper Base Quran)',
    subtitleAr: 'مبني على tarteel-ai/whisper-base-ar-quran — دقة عالية للحركات والآيات',
    encoderFile: 'base-ar-quran-encoder.int8.onnx',
    decoderFile: 'base-ar-quran-decoder.int8.onnx',
    tokensFile: 'base-ar-quran-tokens.txt',
    encoderBytes: 29104815,
    decoderBytes: 130659024,
    tokensBytes: 816730,
  ),
  tinyArQuran(
    id: 'tiny-ar-quran',
    titleAr: 'السريع الخفيف (Whisper Tiny Quran)',
    subtitleAr: 'مبني على tarteel-ai/whisper-tiny-ar-quran — حجم أصغر واستجابة أسرع',
    encoderFile: 'tiny-ar-quran-encoder.int8.onnx',
    decoderFile: 'tiny-ar-quran-decoder.int8.onnx',
    tokensFile: 'tiny-ar-quran-tokens.txt',
    encoderBytes: 12926479,
    decoderBytes: 89846458,
    tokensBytes: 816730,
  );

  const QuranAsrModelVariant({
    required this.id,
    required this.titleAr,
    required this.subtitleAr,
    required this.encoderFile,
    required this.decoderFile,
    required this.tokensFile,
    required this.encoderBytes,
    required this.decoderBytes,
    required this.tokensBytes,
  });

  final String id;
  final String titleAr;
  final String subtitleAr;
  final String encoderFile;
  final String decoderFile;
  final String tokensFile;
  final int encoderBytes;
  final int decoderBytes;
  final int tokensBytes;

  int get totalBytes => encoderBytes + decoderBytes + tokensBytes;

  String get sizeLabel => '${(totalBytes / (1024 * 1024)).round()} ميغابايت';
}

/// مسارات ملفات النموذج الجاهزة للتشغيل عبر `sherpa_onnx`.
class QuranAsrModelPaths {
  const QuranAsrModelPaths({
    required this.variant,
    required this.encoderPath,
    required this.decoderPath,
    required this.tokensPath,
  });

  final QuranAsrModelVariant variant;
  final String encoderPath;
  final String decoderPath;
  final String tokensPath;
}

class QuranAsrDownloadState {
  const QuranAsrDownloadState({
    this.isDownloading = false,
    this.progress = 0.0,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.stageLabel = '',
    this.errorMessage,
    this.readyVariant,
  });

  final bool isDownloading;
  final double progress;
  final int receivedBytes;
  final int totalBytes;
  final String stageLabel;
  final String? errorMessage;
  final QuranAsrModelVariant? readyVariant;

  bool get isReady => readyVariant != null;

  QuranAsrDownloadState copyWith({
    bool? isDownloading,
    double? progress,
    int? receivedBytes,
    int? totalBytes,
    String? stageLabel,
    String? errorMessage,
    bool clearError = false,
    QuranAsrModelVariant? readyVariant,
    bool clearReadyVariant = false,
  }) {
    return QuranAsrDownloadState(
      isDownloading: isDownloading ?? this.isDownloading,
      progress: progress ?? this.progress,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      stageLabel: stageLabel ?? this.stageLabel,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      readyVariant: clearReadyVariant ? null : (readyVariant ?? this.readyVariant),
    );
  }
}

const String kSelectedQuranAsrVariantKey = 'quran_asr_selected_variant';

final quranAsrModelServiceProvider = Provider<QuranRecitationModelService>((ref) {
  return QuranRecitationModelService.instance;
});

final selectedQuranAsrVariantProvider =
    NotifierProvider<SelectedQuranAsrVariantNotifier, QuranAsrModelVariant>(
      SelectedQuranAsrVariantNotifier.new,
    );

class SelectedQuranAsrVariantNotifier extends Notifier<QuranAsrModelVariant> {
  @override
  QuranAsrModelVariant build() {
    final id = ref
        .watch(sharedPreferencesProvider)
        .getString(kSelectedQuranAsrVariantKey);
    return QuranAsrModelVariant.values.firstWhere(
      (v) => v.id == id,
      orElse: () => QuranAsrModelVariant.baseArQuran,
    );
  }

  Future<void> select(QuranAsrModelVariant variant) async {
    state = variant;
    await ref
        .read(sharedPreferencesProvider)
        .setString(kSelectedQuranAsrVariantKey, variant.id);
    ref.invalidate(quranAsrModelPathsProvider);
  }
}

final quranAsrModelPathsProvider = FutureProvider<QuranAsrModelPaths?>((ref) async {
  final variant = ref.watch(selectedQuranAsrVariantProvider);
  return ref.read(quranAsrModelServiceProvider).getInstalledPaths(variant);
});

/// خدمة تحميل وإدارة ملفات نموذج التسميع الصوتي المحلي في `app_flutter/quran_asr_model`.
class QuranRecitationModelService {
  QuranRecitationModelService._();
  static final QuranRecitationModelService instance = QuranRecitationModelService._();

  static const String folderName = 'quran_asr_model';

  Future<Directory> rootModelsDirectory() async {
    final docDir = await getApplicationDocumentsDirectory();
    return Directory(p.join(docDir.path, folderName));
  }

  Future<Directory> variantDirectory(QuranAsrModelVariant variant) async {
    final root = await rootModelsDirectory();
    return Directory(p.join(root.path, variant.id));
  }

  Future<QuranAsrModelPaths?> getInstalledPaths(QuranAsrModelVariant variant) async {
    try {
      final dir = await variantDirectory(variant);
      final encoder = File(p.join(dir.path, variant.encoderFile));
      final decoder = File(p.join(dir.path, variant.decoderFile));
      final tokens = File(p.join(dir.path, variant.tokensFile));

      if (!await encoder.exists() ||
          !await decoder.exists() ||
          !await tokens.exists()) {
        return null;
      }

      // التحقق من سلامة الأحجام الأساسية حتى لا يُحمّل ملف تالف أو مقطوع
      if (await encoder.length() < 1024 * 1024 ||
          await decoder.length() < 1024 * 1024 ||
          await tokens.length() < 1024) {
        return null;
      }

      return QuranAsrModelPaths(
        variant: variant,
        encoderPath: encoder.path,
        decoderPath: decoder.path,
        tokensPath: tokens.path,
      );
    } catch (_) {
      return null;
    }
  }

  Future<int> totalDownloadedBytes() async {
    try {
      final root = await rootModelsDirectory();
      if (!await root.exists()) return 0;
      int total = 0;
      await for (final entity in root.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          total += await entity.length();
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  Future<void> deleteAllModels() async {
    final root = await rootModelsDirectory();
    if (await root.exists()) {
      await for (final entity in root.list(followLinks: false)) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  /// تحميل ملفات النموذج الثلاثة تباعاً بدعم الاستئناف على مستوى البايت (`downloadResumable`).
  Future<DownloadResult> downloadModel({
    required QuranAsrModelVariant variant,
    CancelToken? cancelToken,
    void Function(QuranAsrDownloadState state)? onProgress,
  }) async {
    final dio = createDownloadDio();
    final dir = await variantDirectory(variant);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final files = [
      (
        name: variant.tokensFile,
        label: 'تنزيل قاموس المفردات القرآنية (1/3)',
        expectedBytes: variant.tokensBytes,
      ),
      (
        name: variant.encoderFile,
        label: 'تنزيل المُشفّر الصوتي (2/3)',
        expectedBytes: variant.encoderBytes,
      ),
      (
        name: variant.decoderFile,
        label: 'تنزيل مُفكّك التلاوة (3/3)',
        expectedBytes: variant.decoderBytes,
      ),
    ];

    int completedBytesBefore = 0;
    final totalAllBytes = variant.totalBytes;

    for (final item in files) {
      final dest = File(p.join(dir.path, item.name));
      if (await dest.exists() && await dest.length() >= (item.expectedBytes * 0.9)) {
        completedBytesBefore += item.expectedBytes;
        onProgress?.call(
          QuranAsrDownloadState(
            isDownloading: true,
            progress: (completedBytesBefore / totalAllBytes).clamp(0.0, 1.0),
            receivedBytes: completedBytesBefore,
            totalBytes: totalAllBytes,
            stageLabel: item.label,
          ),
        );
        continue;
      }

      final url = quranAsrModelFileUrl(item.name);
      final result = await downloadResumable(
        dio: dio,
        url: url,
        destination: dest,
        cancelToken: cancelToken,
        onProgress: (received, total) {
          final currentFileTotal = total > 0 ? total : item.expectedBytes;
          final currentReceived = received.clamp(0, currentFileTotal);
          final cumulative = completedBytesBefore + currentReceived;
          onProgress?.call(
            QuranAsrDownloadState(
              isDownloading: true,
              progress: (cumulative / totalAllBytes).clamp(0.0, 1.0),
              receivedBytes: cumulative,
              totalBytes: totalAllBytes,
              stageLabel: item.label,
            ),
          );
        },
      );

      if (!result.success) {
        return result;
      }

      completedBytesBefore += item.expectedBytes;
    }

    final installed = await getInstalledPaths(variant);
    if (installed == null) {
      return const DownloadResult(
        success: false,
        errorMessage: 'اكتمل التنزيل لكن ملفات النموذج غير مكتملة؛ أعد المحاولة.',
      );
    }

    onProgress?.call(
      QuranAsrDownloadState(
        isDownloading: false,
        progress: 1.0,
        receivedBytes: totalAllBytes,
        totalBytes: totalAllBytes,
        stageLabel: 'النموذج جاهز للتسميع دون إنترنت',
        readyVariant: variant,
      ),
    );
    return const DownloadResult(success: true);
  }
}
