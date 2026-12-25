import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/data/download_helper.dart';
import 'reciters.dart';

/// مقطع توقيت آية داخل ملف سورة كاملة من واجهة MP3Quran الرسمية (`ayat_timing`).
class AyahTimingSegment {
  const AyahTimingSegment({
    required this.ayah,
    required this.startMs,
    required this.endMs,
  });

  final int ayah;
  final int startMs;
  final int endMs;

  Map<String, int> toJson() => {
        'ayah': ayah,
        'start_time': startMs,
        'end_time': endMs,
      };
}

/// معرّفات القرّاء الموثّقة رسمياً في `https://www.mp3quran.net/api/v3/ayat_timing/reads`
/// والتي تم التحقّق فعلياً من عودة توقيتاتها بالميلي ثانية — تمكّن من تشغيل نطاق
/// آيات (من–إلى)، تكرار الآية/المقطع، وتظليل الآية المتزامن حتى لقرّاء السورة الكاملة.
const Map<String, int> kMp3QuranTimingReadIds = {
  'khalid_jalil': 20,
  'abkar': 12,
  'buaijan': 58,
  'talib_hamid': 137,
  'baleela': 217,
  'hazza': 231,
  'badr_turki': 254,
  'abdulaziz_turki': 282,
  'barhaji': 340,
  'qarafi': 10914,
};

bool hasTimingForReciter(String reciterId) =>
    kMp3QuranTimingReadIds.containsKey(reciterId);

bool supportsAyahRange(Reciter reciter) =>
    reciter.mode == ReciterAudioMode.perAyah ||
    hasTimingForReciter(reciter.id);

/// خدمة خفيفة تجلب وتخزّن محلياً ملفات توقيت الآيات (`start_time`/`end_time`)
/// لقراء MP3Quran الذين يُبثّ صوتهم كملف سورة واحد.
class Mp3QuranTimingService {
  Mp3QuranTimingService._();

  static final Mp3QuranTimingService instance = Mp3QuranTimingService._();

  final Map<String, List<AyahTimingSegment>> _memoryCache = {};
  Dio? _dio;

  Dio get _client => _dio ??= createDownloadDio();

  Future<File> _cacheFile(int readId, int surahId) async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'ayat_timing'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return File(p.join(dir.path, '${readId}_$surahId.json'));
  }

  Future<List<AyahTimingSegment>> fetchTimings(
    String reciterId,
    int surahId,
  ) async {
    final readId = kMp3QuranTimingReadIds[reciterId];
    if (readId == null) return const [];

    final cacheKey = '${readId}_$surahId';
    final inMem = _memoryCache[cacheKey];
    if (inMem != null && inMem.isNotEmpty) return inMem;

    // ١. قراءة الكاش المحلي أولاً ليعمل تحديد النطاق بلا إنترنت للسور التي فُتحت سابقاً.
    File? file;
    try {
      file = await _cacheFile(readId, surahId);
      if (await file.exists()) {
        final raw = await file.readAsString();
        final parsed = _parseTimingJson(raw);
        if (parsed.isNotEmpty) {
          _memoryCache[cacheKey] = parsed;
          return parsed;
        }
      }
    } catch (_) {}

    // ٢. جلب التوقيتات من MP3Quran API v3 وتخزينها.
    try {
      final url =
          'https://www.mp3quran.net/api/v3/ayat_timing?surah=$surahId&read=$readId';
      final response = await _client.get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 10),
          sendTimeout: const Duration(seconds: 10),
        ),
      );
      final body = response.data;
      if (body == null || body.trim().isEmpty) return const [];
      final parsed = _parseTimingJson(body);
      if (parsed.isEmpty) return const [];
      _memoryCache[cacheKey] = parsed;
      if (file != null) {
        try {
          await file.writeAsString(
            jsonEncode([for (final s in parsed) s.toJson()]),
          );
        } catch (_) {}
      }
      return parsed;
    } catch (e) {
      debugPrint('تعذّر جلب توقيتات الآيات ($reciterId / $surahId): $e');
      return const [];
    }
  }

  List<AyahTimingSegment> _parseTimingJson(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    final segments = <AyahTimingSegment>[];
    for (final entry in decoded) {
      if (entry is! Map) continue;
      final ayah = (entry['ayah'] as num?)?.toInt();
      final startMs = (entry['start_time'] as num?)?.toInt();
      final endMs = (entry['end_time'] as num?)?.toInt();
      if (ayah == null || ayah <= 0 || startMs == null || endMs == null) {
        continue;
      }
      if (endMs <= startMs) continue;
      segments.add(
        AyahTimingSegment(ayah: ayah, startMs: startMs, endMs: endMs),
      );
    }
    segments.sort((a, b) => a.ayah.compareTo(b.ayah));
    return segments;
  }
}
