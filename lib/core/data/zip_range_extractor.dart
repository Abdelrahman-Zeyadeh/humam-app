import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// وصف إدخال واحد داخل فهرس ZIP المركزي (Central Directory) بدون تحميل الأرشيف كاملاً.
class ZipRangeEntry {
  const ZipRangeEntry({
    required this.name,
    required this.localHeaderOffset,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.compressionMethod,
    required this.entrySpanEnd,
  });

  final String name;
  final int localHeaderOffset;
  final int compressedSize;
  final int uncompressedSize;
  final int compressionMethod;

  /// الحد الأقصى لنهاية الإدخال بالبايتات (Local File Header + payload)
  final int entrySpanEnd;

  Map<String, dynamic> toJson() => {
        'n': name,
        'o': localHeaderOffset,
        'c': compressedSize,
        'u': uncompressedSize,
        'm': compressionMethod,
        'e': entrySpanEnd,
      };

  factory ZipRangeEntry.fromJson(Map<String, dynamic> json) => ZipRangeEntry(
        name: json['n'] as String,
        localHeaderOffset: (json['o'] as num).toInt(),
        compressedSize: (json['c'] as num).toInt(),
        uncompressedSize: (json['u'] as num).toInt(),
        compressionMethod: (json['m'] as num).toInt(),
        entrySpanEnd: (json['e'] as num).toInt(),
      );
}

class ZipRangeIndex {
  ZipRangeIndex({
    required this.totalArchiveBytes,
    required List<ZipRangeEntry> entries,
  }) : entries = List.unmodifiable(entries) {
    final map = <String, ZipRangeEntry>{};
    for (final e in entries) {
      map[_baseNameLower(e.name)] = e;
    }
    _byBaseName = map;
  }

  final int totalArchiveBytes;
  final List<ZipRangeEntry> entries;
  late final Map<String, ZipRangeEntry> _byBaseName;

  static String _baseNameLower(String raw) {
    final normalized = raw.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    final base = idx >= 0 ? normalized.substring(idx + 1) : normalized;
    return base.trim().toLowerCase();
  }

  ZipRangeEntry? findByBaseName(String filename) =>
      _byBaseName[filename.trim().toLowerCase()];

  String toJsonString() => jsonEncode({
        't': totalArchiveBytes,
        'e': entries.map((e) => e.toJson()).toList(),
      });

  static ZipRangeIndex? tryParse(String raw) {
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final total = (decoded['t'] as num).toInt();
      final list = (decoded['e'] as List<dynamic>)
          .map((item) => ZipRangeEntry.fromJson(item as Map<String, dynamic>))
          .toList();
      if (list.isEmpty) return null;
      return ZipRangeIndex(totalArchiveBytes: total, entries: list);
    } catch (_) {
      return null;
    }
  }
}

/// قارئ ومستخرج تدريجي لملفات ZIP عبر طلبات HTTP `Range` الموجبة (`bytes=start-end`)
/// المتوافقة مع GitHub Releases / Azure CDN:
/// - يقرأ فهرس Central Directory (~30-50 KB مرة واحدة ويحفظه محلياً).
/// - يتيح استخراج **أي ملف صفحة منفرد** (< 0.5 ثانية) عند فتحه كسولاً دون تنزيل الحزمة.
/// - يتيح التنزيل التدريجي (Chunk-by-chunk) وحفظ كل صفحة على القرص فور اكتمال دفعتها،
///   بحيث لو أوقف المستخدم التنزيل عند 5% تبقى جميع صفحات الـ 5% جاهزة ومقروءة فوراً.
class ZipRangeExtractor {
  ZipRangeExtractor._();

  static final Map<String, ZipRangeIndex> _memoryCache = {};
  static final Map<String, Future<ZipRangeIndex>> _inFlightIndex = {};

  static void clearCacheForTesting() {
    _memoryCache.clear();
    _inFlightIndex.clear();
  }

  static Future<ZipRangeIndex> loadIndex({
    required Dio dio,
    required String url,
    File? cacheFile,
    CancelToken? cancelToken,
  }) async {
    final cached = _memoryCache[url];
    if (cached != null) return cached;

    if (cacheFile != null && await cacheFile.exists()) {
      try {
        final raw = await cacheFile.readAsString();
        final parsed = ZipRangeIndex.tryParse(raw);
        if (parsed != null) {
          _memoryCache[url] = parsed;
          return parsed;
        }
      } catch (_) {}
    }

    final pending = _inFlightIndex[url];
    if (pending != null) return pending;

    final future = _fetchIndexRemote(
      dio: dio,
      url: url,
      cacheFile: cacheFile,
      cancelToken: cancelToken,
    );
    _inFlightIndex[url] = future;
    try {
      final index = await future;
      _memoryCache[url] = index;
      return index;
    } finally {
      _inFlightIndex.remove(url);
    }
  }

  static Future<ZipRangeIndex> _fetchIndexRemote({
    required Dio dio,
    required String url,
    File? cacheFile,
    CancelToken? cancelToken,
  }) async {
    final totalSize = await _probeContentLength(
      dio: dio,
      url: url,
      cancelToken: cancelToken,
    );
    if (totalSize <= 22) {
      throw const FormatException('حجم أرشيف الخطوط غير صالح');
    }

    final tailStart = math.max(0, totalSize - 65536);
    final tailBytes = await _fetchRangeBytes(
      dio: dio,
      url: url,
      start: tailStart,
      end: totalSize - 1,
      cancelToken: cancelToken,
    );

    final eocdPos = _findEocdOffset(tailBytes);
    if (eocdPos < 0) {
      throw const FormatException('تعذّر قراءة فهرس أرشيف ZIP (EOCD مفقود)');
    }

    final eocdData = ByteData.sublistView(tailBytes, eocdPos);
    final cdSize = eocdData.getUint32(12, Endian.little);
    final cdOffset = eocdData.getUint32(16, Endian.little);
    if (cdSize <= 0 || cdOffset + cdSize > totalSize) {
      throw const FormatException('بيانات Central Directory غير صالحة');
    }

    Uint8List cdBytes;
    if (cdOffset >= tailStart && (cdOffset - tailStart) + cdSize <= tailBytes.length) {
      final localStart = cdOffset - tailStart;
      cdBytes = tailBytes.sublist(localStart, localStart + cdSize);
    } else {
      cdBytes = await _fetchRangeBytes(
        dio: dio,
        url: url,
        start: cdOffset,
        end: cdOffset + cdSize - 1,
        cancelToken: cancelToken,
      );
    }

    final rawEntries = <_RawCdEntry>[];
    var pos = 0;
    while (pos + 46 <= cdBytes.length) {
      final view = ByteData.sublistView(cdBytes, pos);
      final sig = view.getUint32(0, Endian.little);
      if (sig != 0x02014B50) break;

      final method = view.getUint16(10, Endian.little);
      final compSize = view.getUint32(20, Endian.little);
      final uncompSize = view.getUint32(24, Endian.little);
      final fnLen = view.getUint16(28, Endian.little);
      final extraLen = view.getUint16(30, Endian.little);
      final commentLen = view.getUint16(32, Endian.little);
      final lfhOffset = view.getUint32(42, Endian.little);

      if (pos + 46 + fnLen > cdBytes.length) break;
      final name = utf8.decode(
        cdBytes.sublist(pos + 46, pos + 46 + fnLen),
        allowMalformed: true,
      );

      if (!name.endsWith('/')) {
        rawEntries.add(_RawCdEntry(
          name: name,
          localHeaderOffset: lfhOffset,
          compressedSize: compSize,
          uncompressedSize: uncompSize,
          compressionMethod: method,
        ));
      }
      pos += 46 + fnLen + extraLen + commentLen;
    }

    rawEntries.sort((a, b) => a.localHeaderOffset.compareTo(b.localHeaderOffset));

    final entries = <ZipRangeEntry>[];
    for (var i = 0; i < rawEntries.length; i++) {
      final cur = rawEntries[i];
      final spanEnd = (i + 1 < rawEntries.length)
          ? rawEntries[i + 1].localHeaderOffset - 1
          : cdOffset - 1;
      entries.add(ZipRangeEntry(
        name: cur.name,
        localHeaderOffset: cur.localHeaderOffset,
        compressedSize: cur.compressedSize,
        uncompressedSize: cur.uncompressedSize,
        compressionMethod: cur.compressionMethod,
        entrySpanEnd: math.min(
          totalSize - 1,
          math.max(
            cur.localHeaderOffset + 30 + cur.compressedSize + 128,
            spanEnd,
          ),
        ),
      ));
    }

    final index = ZipRangeIndex(totalArchiveBytes: totalSize, entries: entries);
    if (cacheFile != null) {
      try {
        if (!await cacheFile.parent.exists()) {
          await cacheFile.parent.create(recursive: true);
        }
        await cacheFile.writeAsString(index.toJsonString());
      } catch (_) {}
    }
    return index;
  }

  static Future<int> _probeContentLength({
    required Dio dio,
    required String url,
    CancelToken? cancelToken,
  }) async {
    try {
      final headResp = await dio.head<void>(url, cancelToken: cancelToken);
      final lenStr = headResp.headers.value(Headers.contentLengthHeader);
      final parsed = lenStr != null ? int.tryParse(lenStr) : null;
      if (parsed != null && parsed > 0) return parsed;
    } catch (_) {
      // بعض الخوادم ترفض HEAD أو تخفي Content-Length — نجرب Range 0-0
    }

    final probeResp = await dio.get<List<int>>(
      url,
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.bytes,
        headers: {HttpHeaders.rangeHeader: 'bytes=0-0'},
      ),
    );
    final contentRange = probeResp.headers.value(HttpHeaders.contentRangeHeader);
    if (contentRange != null) {
      final slash = contentRange.lastIndexOf('/');
      if (slash >= 0) {
        final total = int.tryParse(contentRange.substring(slash + 1).trim());
        if (total != null && total > 0) return total;
      }
    }
    final fallbackLen = probeResp.headers.value(Headers.contentLengthHeader);
    return fallbackLen != null ? (int.tryParse(fallbackLen) ?? 0) : 0;
  }

  static Future<Uint8List> _fetchRangeBytes({
    required Dio dio,
    required String url,
    required int start,
    required int end,
    CancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
  }) async {
    final resp = await dio.get<List<int>>(
      url,
      cancelToken: cancelToken,
      onReceiveProgress: onProgress,
      options: Options(
        responseType: ResponseType.bytes,
        headers: {HttpHeaders.rangeHeader: 'bytes=$start-$end'},
      ),
    );
    final bytes = resp.data;
    if (bytes == null || bytes.isEmpty) {
      throw const FormatException('استجابة Range فارغة');
    }
    if (resp.statusCode != 206 && start > 0) {
      throw const FormatException('الخادم لم يدعم التجزئة (206 Partial Content)');
    }
    return Uint8List.fromList(bytes);
  }

  static int _findEocdOffset(Uint8List tail) {
    for (var i = tail.length - 22; i >= 0; i--) {
      if (tail[i] == 0x50 &&
          tail[i + 1] == 0x4B &&
          tail[i + 2] == 0x05 &&
          tail[i + 3] == 0x06) {
        return i;
      }
    }
    return -1;
  }

  /// استخراج إدخال واحد مباشرة عبر HTTP Range إلى [destination].
  static Future<void> extractSingleEntry({
    required Dio dio,
    required String url,
    required ZipRangeEntry entry,
    required File destination,
    CancelToken? cancelToken,
  }) async {
    final bytes = await _fetchRangeBytes(
      dio: dio,
      url: url,
      start: entry.localHeaderOffset,
      end: entry.entrySpanEnd,
      cancelToken: cancelToken,
    );
    final decoded = _extractEntryFromSlice(
      slice: bytes,
      sliceStartOffset: entry.localHeaderOffset,
      entry: entry,
    );
    await _writeFileAtomically(destination, decoded);
  }

  /// تنزيل عدة إدخالات مجمّعة في دفعات Range متتالية (~2.2 MB لكل دفعة)،
  /// وفك ضغط كل صفحة على القرص فوراً عند انتهاء دفعتها.
  static Future<void> extractEntriesInBatches({
    required Dio dio,
    required String url,
    required List<ZipRangeEntry> entries,
    required File Function(ZipRangeEntry entry) destinationFor,
    CancelToken? cancelToken,
    void Function(int completedEntries, int totalEntries, int batchReceivedBytes, int totalTargetBytes)?
        onBatchProgress,
    Future<void> Function(ZipRangeEntry entry)? onEntryWritten,
    int maxBatchBytes = 2400 * 1024,
    int maxBatchGapBytes = 256 * 1024,
  }) async {
    if (entries.isEmpty) return;

    final sorted = [...entries]
      ..sort((a, b) => a.localHeaderOffset.compareTo(b.localHeaderOffset));

    // تجميع الإدخالات المتقاربة في دفعات
    final batches = <List<ZipRangeEntry>>[];
    var currentBatch = <ZipRangeEntry>[];
    var batchStart = 0;

    for (final e in sorted) {
      if (currentBatch.isEmpty) {
        currentBatch = [e];
        batchStart = e.localHeaderOffset;
        continue;
      }
      final prevEnd = currentBatch.last.entrySpanEnd;
      final gap = e.localHeaderOffset - prevEnd;
      final projectedSize = e.entrySpanEnd - batchStart + 1;
      if (gap <= maxBatchGapBytes && projectedSize <= maxBatchBytes) {
        currentBatch.add(e);
      } else {
        batches.add(currentBatch);
        currentBatch = [e];
        batchStart = e.localHeaderOffset;
      }
    }
    if (currentBatch.isNotEmpty) {
      batches.add(currentBatch);
    }

    var totalBytesNeeded = 0;
    for (final b in batches) {
      totalBytesNeeded += (b.last.entrySpanEnd - b.first.localHeaderOffset + 1);
    }

    var completedCount = 0;
    var accumulatedBytes = 0;

    for (final batch in batches) {
      if (cancelToken?.isCancelled == true) return;
      final rangeStart = batch.first.localHeaderOffset;
      final rangeEnd = batch.last.entrySpanEnd;
      final expectedLen = rangeEnd - rangeStart + 1;

      final slice = await _fetchRangeBytes(
        dio: dio,
        url: url,
        start: rangeStart,
        end: rangeEnd,
        cancelToken: cancelToken,
        onProgress: (received, _) {
          onBatchProgress?.call(
            completedCount,
            sorted.length,
            accumulatedBytes + math.min(received, expectedLen),
            totalBytesNeeded,
          );
        },
      );

      for (final entry in batch) {
        if (cancelToken?.isCancelled == true) return;
        final dest = destinationFor(entry);
        final decoded = _extractEntryFromSlice(
          slice: slice,
          sliceStartOffset: rangeStart,
          entry: entry,
        );
        await _writeFileAtomically(dest, decoded);
        completedCount++;
        await onEntryWritten?.call(entry);
      }

      accumulatedBytes += expectedLen;
      onBatchProgress?.call(
        completedCount,
        sorted.length,
        accumulatedBytes,
        totalBytesNeeded,
      );
    }
  }

  static Uint8List _extractEntryFromSlice({
    required Uint8List slice,
    required int sliceStartOffset,
    required ZipRangeEntry entry,
  }) {
    final localPos = entry.localHeaderOffset - sliceStartOffset;
    if (localPos < 0 || localPos + 30 > slice.length) {
      throw FormatException('إزاحة ${entry.name} خارج نطاق الشريحة المستلمة');
    }
    final lfh = ByteData.sublistView(slice, localPos);
    if (lfh.getUint32(0, Endian.little) != 0x04034B50) {
      throw FormatException('ترويسة Local File Header غير صالحة لـ ${entry.name}');
    }
    final fnLen = lfh.getUint16(26, Endian.little);
    final extraLen = lfh.getUint16(28, Endian.little);
    final payloadStart = localPos + 30 + fnLen + extraLen;
    final payloadEnd = payloadStart + entry.compressedSize;
    if (payloadEnd > slice.length) {
      throw FormatException('بيانات ${entry.name} مبتورة');
    }

    final payload = Uint8List.sublistView(slice, payloadStart, payloadEnd);
    final Uint8List output;
    if (entry.compressionMethod == 0) {
      output = Uint8List.fromList(payload);
    } else if (entry.compressionMethod == 8) {
      output = Uint8List.fromList(ZLibDecoder(raw: true).convert(payload));
    } else {
      throw UnsupportedError('ضغط غير مدعوم (${entry.compressionMethod})');
    }

    if (output.isEmpty) {
      throw FormatException('ملف الخط المستخرج ${entry.name} فارغ');
    }
    return output;
  }

  static Future<void> _writeFileAtomically(File destination, Uint8List data) async {
    if (!await destination.parent.exists()) {
      await destination.parent.create(recursive: true);
    }
    final tmp = File('${destination.path}.tmp');
    await tmp.writeAsBytes(data, flush: true);
    if (await destination.exists()) {
      await destination.delete();
    }
    await tmp.rename(destination.path);
  }
}

class _RawCdEntry {
  const _RawCdEntry({
    required this.name,
    required this.localHeaderOffset,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.compressionMethod,
  });

  final String name;
  final int localHeaderOffset;
  final int compressedSize;
  final int uncompressedSize;
  final int compressionMethod;
}
