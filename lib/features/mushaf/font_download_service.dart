import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/config/remote_assets_config.dart';
import '../../core/data/download_helper.dart';
import '../../core/data/zip_range_extractor.dart';
import 'mushaf_settings.dart' show MushafFontEdition, mushafFontEditionProvider;

const int kFirstDownloadablePage = 51;
const int kLastDownloadablePage = 604;

/// أول/آخر صفحة **تحتاج تنزيلاً** لطبعة معيّنة — V2 وحدها أول ٥٠ صفحة
/// مضمّنة أصلاً بالتطبيق ([kFirstDownloadablePage]=٥١)، بينما V1 وV4
/// Tajweed بلا أي صفحة مضمَّنة إطلاقاً (تبدأ من ١).
(int first, int last) downloadableRangeFor(MushafFontEdition edition) => switch (edition) {
      MushafFontEdition.v2 => (kFirstDownloadablePage, kLastDownloadablePage),
      MushafFontEdition.v1 || MushafFontEdition.v4Tajweed => (1, kLastDownloadablePage),
    };

class FontDownloadState {
  const FontDownloadState({
    this.activeEdition = MushafFontEdition.v2,
    this.downloadedPages = const {},
    this.inFlightPages = const {},
    this.isBulkRunning = false,
    this.bulkCompleted = 0,
    this.bulkTotal = kLastDownloadablePage - kFirstDownloadablePage + 1,
    this.downloadProgress = 0.0,
    this.statusMessage,
    this.currentPage,
    this.errorMessage,
  });

  /// الطبعة التي تصفها الحقول الحالية.
  final MushafFontEdition activeEdition;

  /// صفحات [activeEdition] المحمَّلة محلياً فعلاً على القرص.
  final Set<int> downloadedPages;

  /// صفحات قيد التنزيل الكسول بالأولوية الآن — تغذّي مؤشر التقدّم أثناء فتح الصفحة.
  final Set<int> inFlightPages;
  final bool isBulkRunning;
  final int bulkCompleted;
  final int bulkTotal;
  final double downloadProgress;
  final String? statusMessage;
  final int? currentPage;
  final String? errorMessage;

  FontDownloadState copyWith({
    MushafFontEdition? activeEdition,
    Set<int>? downloadedPages,
    Set<int>? inFlightPages,
    bool? isBulkRunning,
    int? bulkCompleted,
    int? bulkTotal,
    double? downloadProgress,
    Object? statusMessage = _sentinel,
    Object? currentPage = _sentinel,
    Object? errorMessage = _sentinel,
  }) {
    return FontDownloadState(
      activeEdition: activeEdition ?? this.activeEdition,
      downloadedPages: downloadedPages ?? this.downloadedPages,
      inFlightPages: inFlightPages ?? this.inFlightPages,
      isBulkRunning: isBulkRunning ?? this.isBulkRunning,
      bulkCompleted: bulkCompleted ?? this.bulkCompleted,
      bulkTotal: bulkTotal ?? this.bulkTotal,
      downloadProgress: downloadProgress ?? this.downloadProgress,
      statusMessage: identical(statusMessage, _sentinel) ? this.statusMessage : statusMessage as String?,
      currentPage: identical(currentPage, _sentinel) ? this.currentPage : currentPage as int?,
      errorMessage: identical(errorMessage, _sentinel) ? this.errorMessage : errorMessage as String?,
    );
  }
}

const _sentinel = Object();

/// مدير تنزيل خطوط صفحات المصحف للطبعات الثلاث (V1/V2/V4 Tajweed):
///
/// يجمع بين مستويين حقيقيين عبر طلبات HTTP `Range` على ملفات الأرشيف في GitHub Releases:
/// 1. **التنزيل الكسول الفوري للصفحة الواحدة (`downloadPage` / `requestPageWithPriority`):**
///    عند فتح أي صفحة غير مضمّنة (مثل صفحة ٣٠٠ أو ٥٩٦)، يقرأ فهرس الـ ZIP المركزي مرة واحدة (~٣٠ KB)
///    ثم يسحب بايتات تلك الصفحة وحدها (~١٥٠ KB) ويفكها فوراً لتُعرض في أقل من ثانية دون انتظار باقي المصحف.
/// 2. **التنزيل الجماعي التدريجي (`downloadRemaining`):**
///    يسحب الصفحات الناقصة بدفعات متتالية (~٢.٤ MB للدفعة) ويحفظ كل ملف `.ttf` على القرص فور اكتمال دفعته؛
///    فلو أوقف المستخدم التنزيل عند ٥٪ مثلاً، تبقى كل صفحات الـ ٥٪ جاهزة ومقروءة فوراً، والاستئناف يكمل ما بقي فقط.
class FontDownloadController extends Notifier<FontDownloadState> {
  CancelToken? _cancelToken;
  final Map<String, Future<bool>> _singlePageInFlight = {};
  bool _disposed = false;

  @override
  FontDownloadState build() {
    ref.keepAlive();
    _disposed = false;
    unawaited(_scanExisting(MushafFontEdition.v2));
    ref.onDispose(() {
      _disposed = true;
      _cancelToken?.cancel();
    });
    return const FontDownloadState();
  }

  String _expectedFilename(int page, MushafFontEdition edition) =>
      edition == MushafFontEdition.v1
          ? 'QCF_P${page.toString().padLeft(3, '0')}.TTF'
          : 'p$page.ttf';

  int? _parsePageFromFilename(String basename, MushafFontEdition edition) {
    final pattern = edition == MushafFontEdition.v1
        ? RegExp(r'^QCF_P(\d+)\.TTF$', caseSensitive: false)
        : RegExp(r'^p(\d+)\.ttf$', caseSensitive: false);
    final match = pattern.firstMatch(basename);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  Future<Directory> _fontsDir([MushafFontEdition edition = MushafFontEdition.v2]) async {
    final dir = await getApplicationDocumentsDirectory();
    final sub = switch (edition) {
      MushafFontEdition.v1 => 'downloaded_fonts_v1',
      MushafFontEdition.v4Tajweed => 'downloaded_fonts_v4_tajweed',
      MushafFontEdition.v2 => 'downloaded_fonts',
    };
    final fontsDir = Directory(p.join(dir.path, sub));
    if (!await fontsDir.exists()) await fontsDir.create(recursive: true);
    return fontsDir;
  }

  Future<File> _indexCacheFile(MushafFontEdition edition) async {
    final dir = await _fontsDir(edition);
    return File(p.join(dir.path, '_zip_index_${edition.name}.json'));
  }

  Future<File> localFontFile(int page, [MushafFontEdition edition = MushafFontEdition.v2]) async {
    final dir = await _fontsDir(edition);
    return File(p.join(dir.path, _expectedFilename(page, edition)));
  }

  /// مسح ملفات طبعة معيّنة محلياً — للقراءة فقط بلا تعديل [state].
  Future<Set<int>> scanDownloadedPages(MushafFontEdition edition) async {
    final dir = await _fontsDir(edition);
    final found = <int>{};
    await for (final entity in dir.list()) {
      if (entity is File) {
        final page = _parsePageFromFilename(p.basename(entity.path), edition);
        if (page != null) {
          if (await entity.length() > 0) {
            found.add(page);
          } else {
            try {
              await entity.delete();
            } catch (_) {}
          }
        }
      }
    }
    return found;
  }

  Future<void> _scanExisting(MushafFontEdition edition) async {
    final found = await scanDownloadedPages(edition);
    if (_disposed) return;
    final (first, last) = downloadableRangeFor(edition);
    state = state.copyWith(
      activeEdition: edition,
      downloadedPages: found,
      bulkTotal: last - first + 1,
    );
  }

  Future<void> switchEdition(MushafFontEdition edition) async {
    if (state.activeEdition == edition && !state.isBulkRunning) {
      await _scanExisting(edition);
      return;
    }
    if (state.isBulkRunning) return;
    await _scanExisting(edition);
  }

  bool _needsDownloadFor(int page, MushafFontEdition edition) {
    final (first, last) = downloadableRangeFor(edition);
    return page >= first && page <= last;
  }

  /// تنزيل خط صفحة **منفردة** عبر HTTP Range دون انتظار الحزمة الكاملة.
  /// يُرجع `true` إذا أصبح الملف متوفراً محلياً بنجاح.
  Future<bool> downloadPage(
    int page, [
    MushafFontEdition edition = MushafFontEdition.v2,
  ]) async {
    if (!_needsDownloadFor(page, edition)) return true;

    final file = await localFontFile(page, edition);
    if (await file.exists() && (await file.length()) > 0) {
      if (!_disposed && edition == state.activeEdition) {
        state = state.copyWith(downloadedPages: {...state.downloadedPages, page});
      }
      return true;
    }

    final flightKey = '${edition.name}:$page';
    final existing = _singlePageInFlight[flightKey];
    if (existing != null) return existing;

    final future = _fetchSinglePageWithRange(page, edition, file);
    _singlePageInFlight[flightKey] = future;
    try {
      return await future;
    } finally {
      _singlePageInFlight.remove(flightKey);
    }
  }

  Future<bool> _fetchSinglePageWithRange(
    int page,
    MushafFontEdition edition,
    File targetFile,
  ) async {
    if (!_disposed) {
      state = state.copyWith(
        inFlightPages: {...state.inFlightPages, page},
        errorMessage: null,
      );
    }

    try {
      final dio = createDownloadDio();
      final index = await ZipRangeExtractor.loadIndex(
        dio: dio,
        url: fontZipDownloadUrl(edition),
        cacheFile: await _indexCacheFile(edition),
      );
      final entry = index.findByBaseName(_expectedFilename(page, edition));
      if (entry == null) return false;

      await ZipRangeExtractor.extractSingleEntry(
        dio: dio,
        url: fontZipDownloadUrl(edition),
        entry: entry,
        destination: targetFile,
      );

      if (!_disposed) {
        final nextDownloaded = edition == state.activeEdition
            ? {...state.downloadedPages, page}
            : state.downloadedPages;
        state = state.copyWith(
          downloadedPages: nextDownloaded,
          inFlightPages: {...state.inFlightPages}..remove(page),
        );
        ref.invalidate(fontDownloadedCountProvider(edition));
      }
      return true;
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(
          inFlightPages: {...state.inFlightPages}..remove(page),
        );
      }
      return false;
    }
  }

  /// تنزيل الحزمة تدريجياً بدفعات Range: كل دفعة (~2.4MB) تُستخرَج صفحاتها مباشرة
  /// على القرص فتصبح متاحة فوراً حتى لو أوقف المستخدم التنزيل عند 5%.
  Future<void> downloadRemaining([MushafFontEdition edition = MushafFontEdition.v2]) async {
    if (state.isBulkRunning) return;

    await _scanExisting(edition);
    if (_disposed) return;

    final (first, last) = downloadableRangeFor(edition);
    final totalPages = last - first + 1;
    final alreadyFound = {...state.downloadedPages};
    if (alreadyFound.length >= totalPages) return;

    final dir = await _fontsDir(edition);
    _cancelToken = CancelToken();

    state = state.copyWith(
      isBulkRunning: true,
      activeEdition: edition,
      bulkTotal: totalPages,
      bulkCompleted: alreadyFound.length,
      downloadProgress: (alreadyFound.length / totalPages).clamp(0.0, 1.0),
      statusMessage: 'جارٍ تجهيز فهرس الصفحات…',
      errorMessage: null,
    );

    try {
      final dio = createDownloadDio();
      final index = await ZipRangeExtractor.loadIndex(
        dio: dio,
        url: fontZipDownloadUrl(edition),
        cacheFile: await _indexCacheFile(edition),
        cancelToken: _cancelToken,
      );

      if (_cancelToken?.isCancelled == true || _disposed) return;

      final missingEntries = <ZipRangeEntry>[];
      for (final e in index.entries) {
        final base = p.basename(e.name.replaceAll('\\', '/'));
        final page = _parsePageFromFilename(base, edition);
        if (page != null && page >= first && page <= last && !alreadyFound.contains(page)) {
          missingEntries.add(e);
        }
      }

      if (missingEntries.isEmpty) {
        final scanned = await scanDownloadedPages(edition);
        if (!_disposed) {
          state = state.copyWith(
            downloadedPages: scanned,
            bulkCompleted: scanned.length,
            downloadProgress: 1.0,
            statusMessage: null,
            errorMessage: null,
          );
        }
        return;
      }

      state = state.copyWith(statusMessage: 'جارٍ تنزيل الصفحات تدريجياً…');

      var currentFound = {...alreadyFound};
      await ZipRangeExtractor.extractEntriesInBatches(
        dio: dio,
        url: fontZipDownloadUrl(edition),
        entries: missingEntries,
        cancelToken: _cancelToken,
        destinationFor: (entry) {
          final base = p.basename(entry.name.replaceAll('\\', '/'));
          final page = _parsePageFromFilename(base, edition);
          return File(p.join(dir.path, page != null ? _expectedFilename(page, edition) : base));
        },
        onEntryWritten: (entry) async {
          final base = p.basename(entry.name.replaceAll('\\', '/'));
          final page = _parsePageFromFilename(base, edition);
          if (page != null) {
            currentFound.add(page);
          }
        },
        onBatchProgress: (doneEntries, totalMissing, receivedBytes, totalBytes) {
          if (_disposed) return;
          final overallDone = (alreadyFound.length + doneEntries).clamp(0, totalPages);
          final overallRatio = totalPages > 0 ? overallDone / totalPages : 1.0;
          state = state.copyWith(
            downloadedPages: {...currentFound},
            bulkCompleted: overallDone,
            downloadProgress: overallRatio.clamp(0.0, 1.0),
            statusMessage: null,
          );
        },
      );

      if (!_disposed) {
        final scanned = await scanDownloadedPages(edition);
        state = state.copyWith(
          downloadedPages: scanned,
          bulkCompleted: scanned.length,
          downloadProgress: totalPages > 0 ? (scanned.length / totalPages).clamp(0.0, 1.0) : 1.0,
          statusMessage: null,
          errorMessage: null,
        );
      }
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        final scanned = await scanDownloadedPages(edition);
        if (!_disposed) {
          state = state.copyWith(
            downloadedPages: scanned,
            bulkCompleted: scanned.length,
            downloadProgress: totalPages > 0 ? (scanned.length / totalPages).clamp(0.0, 1.0) : 0.0,
            statusMessage: null,
          );
        }
      } else {
        // محاولة احتياطية بتنزيل الأرشيف كاملاً إذا رفض الوسيط طلبات Range
        await _fallbackFullZipDownload(edition, dir, totalPages);
      }
    } catch (_) {
      await _fallbackFullZipDownload(edition, dir, totalPages);
    } finally {
      if (!_disposed) {
        state = state.copyWith(isBulkRunning: false, currentPage: null, statusMessage: null);
        ref.invalidate(fontDownloadedCountProvider(edition));
      }
    }
  }

  Future<void> _fallbackFullZipDownload(
    MushafFontEdition edition,
    Directory dir,
    int totalPages,
  ) async {
    if (_cancelToken?.isCancelled == true || _disposed) return;
    final zipFile = File(p.join(dir.path, 'mushaf_fonts_${edition.name}.zip'));
    try {
      final result = await downloadAndExtractZip(
        dio: createDownloadDio(),
        url: fontZipDownloadUrl(edition),
        zipDestination: zipFile,
        targetDir: dir,
        cancelToken: _cancelToken,
        onProgress: (received, total) {
          if (total <= 0 || _disposed) return;
          final progress = (received / total).clamp(0.0, 1.0);
          state = state.copyWith(
            downloadProgress: progress,
            bulkCompleted: (progress * totalPages).clamp(0, totalPages).round(),
          );
        },
      );
      if (result.success) {
        final scanned = await scanDownloadedPages(edition);
        if (!_disposed) {
          state = state.copyWith(
            downloadedPages: scanned,
            bulkCompleted: scanned.length,
            downloadProgress: 1.0,
            statusMessage: null,
            errorMessage: null,
          );
        }
      } else if (!result.cancelled && !_disposed) {
        state = state.copyWith(
          errorMessage: result.errorMessage ?? 'تعذّر تنزيل حزمة الخطوط — تحقّق من الاتصال بالإنترنت',
          statusMessage: null,
        );
      }
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(
          errorMessage: 'حدث خطأ أثناء تنزيل الخطوط: $e',
          statusMessage: null,
        );
      }
    }
  }

  void cancelBulk() => _cancelToken?.cancel();

  /// يُستدعى تلقائياً عند فتح صفحة في المصحف لتنزيل خط الصفحة الحالية كسولاً
  /// ثم تحضير الصفحتين المجاورتين (±١) في الخلفية بصمت.
  void requestPageWithPriority(int currentPage, [MushafFontEdition? edition]) {
    if (state.isBulkRunning || _disposed) return;
    final targetEdition =
        edition ?? ref.read(mushafFontEditionProvider) ?? MushafFontEdition.v2;
    unawaited(_downloadPriorityQueue(currentPage, targetEdition));
  }

  Future<void> _downloadPriorityQueue(int page, MushafFontEdition edition) async {
    final candidates = [
      page,
      if (page < kLastDownloadablePage) page + 1,
      if (page > 1) page - 1,
    ];
    for (final pNum in candidates) {
      if (_disposed || state.isBulkRunning) return;
      if (!_needsDownloadFor(pNum, edition)) continue;
      if (state.activeEdition == edition && state.downloadedPages.contains(pNum)) {
        continue;
      }
      await downloadPage(pNum, edition);
    }
  }
}

final fontDownloadControllerProvider = NotifierProvider<FontDownloadController, FontDownloadState>(
  FontDownloadController.new,
);

/// عدد صفحات طبعة معيّنة محمَّلة محلياً فعلاً على القرص.
final fontDownloadedCountProvider = FutureProvider.family<int, MushafFontEdition>((ref, edition) async {
  final controller = ref.watch(fontDownloadControllerProvider.notifier);
  final found = await controller.scanDownloadedPages(edition);
  return found.length;
});
