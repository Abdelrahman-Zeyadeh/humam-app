import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/data/quran/gharib_quran_data.dart';
import '../../core/data/quran/quran_database.dart';
import '../../core/data/quran/quran_providers.dart';
import '../../core/text/arabic_normalizer.dart'
    show isQuranWordMatch, normalizeArabicSearch;

/// زوج (كلمة، معنى) مُستخرَج من قاعدة «معاني الكلمات وغريب القرآن».
typedef WordMeaningEntry = ({String word, String meaning});

/// بيانات كلمة قرآنية واحدة بأسلوب تطبيق «وحي»: النص + المعنى المباشر + رابط الصوت المفرد.
class WahyWordInfo {
  const WahyWordInfo({
    required this.surah,
    required this.ayah,
    required this.position,
    required this.textUthmani,
    this.meaningAr,
    this.meaningSourceLabel,
    this.root,
    this.ayahWordsSummary = const [],
    this.audioUrl,
    this.needsWordsDbDownload = false,
  });

  final int surah;
  final int ayah;
  final int position;
  final String textUthmani;

  /// المعنى المباشر للكلمة المختارة (أو مقتطف تفسير الآية إن لم تكن الكلمة من الغريب).
  final String? meaningAr;

  /// تسمية مختصرة لمصدر المعنى المعروض: 'معنى الكلمة' | 'معنى الآية الميسر' | null.
  final String? meaningSourceLabel;
  final String? root;

  /// معاني أبرز كلمات الآية (تُعرض مرتّبةً عند عدم وجود شرح خاص للكلمة نفسها).
  final List<WordMeaningEntry> ayahWordsSummary;
  final String? audioUrl;

  /// `true` عندما لا تكون قاعدة `words_meanings` منزَّلة محلياً بعد.
  final bool needsWordsDbDownload;

  WahyWordInfo copyWith({
    String? textUthmani,
    String? meaningAr,
    String? meaningSourceLabel,
    String? root,
    List<WordMeaningEntry>? ayahWordsSummary,
    String? audioUrl,
    bool? needsWordsDbDownload,
  }) {
    return WahyWordInfo(
      surah: surah,
      ayah: ayah,
      position: position,
      textUthmani: textUthmani ?? this.textUthmani,
      meaningAr: meaningAr ?? this.meaningAr,
      meaningSourceLabel: meaningSourceLabel ?? this.meaningSourceLabel,
      root: root ?? this.root,
      ayahWordsSummary: ayahWordsSummary ?? this.ayahWordsSummary,
      audioUrl: audioUrl ?? this.audioUrl,
      needsWordsDbDownload: needsWordsDbDownload ?? this.needsWordsDbDownload,
    );
  }
}

/// خدمة جلب معاني الكلمات المفردة ونطقها بأسلوب تطبيق «وحي»:
/// - تُظهر نص الكلمة ومعناها **فوراً** من القواعد المحلية دون انتظار الشبكة.
/// - تحلّل صيغة `﴿الكلمة﴾: المعنى.` في إصدار `words_meanings` بدقة عالية.
/// - تجلب رابط صوت الكلمة المفردة الرسمي (`wbw/SSS_AAA_WWW.mp3`) من QDC v4 في الخلفية
///   لضمان دقة رقم الملف حتى مع علامات الوقف، وتخزّنه مؤقتاً على الجهاز.
class WordAudioMeaningService {
  WordAudioMeaningService._();
  static final WordAudioMeaningService instance = WordAudioMeaningService._();

  static const String _qdcApiBase = 'https://api.quran.com/api/v4';
  static const String _wbwAudioBase = 'https://audio.qurancdn.com/';

  static final RegExp _arabicLetterRe = RegExp(r'[\u0621-\u064A\u0671]');
  static final RegExp _quranicExtraMarksRe = RegExp(
    r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u08D3-\u08FF\u200A-\u200F\uFEFF]',
  );
  static final RegExp _entryPairRe = RegExp(
    r'﴿([^﴾]+)﴾\s*[:：\-]?\s*([^﴿]+)',
  );

  final AudioPlayer _player = AudioPlayer();
  final Map<String, List<Map<String, dynamic>>> _verseWordsCache = {};

  static String _pad3(int n) => n.toString().padLeft(3, '0');

  /// رابط الصوت الاحتياطي المباشر بناءً على رقم السورة والآية وموضع الكلمة.
  String directAudioUrl(int surah, int ayah, int position) {
    return '${_wbwAudioBase}wbw/${_pad3(surah)}_${_pad3(ayah)}_${_pad3(position)}.mp3';
  }

  /// استخراج كلمات الآية الحقيقية (دون رموز الوقف أو علامات الحزب المستقلة).
  static List<String> extractQuranWords(String textUthmani) {
    return textUthmani
        .split(RegExp(r'\s+'))
        .map((w) => w.trim())
        .where((w) => w.isNotEmpty && _arabicLetterRe.hasMatch(w))
        .toList();
  }

  /// تطبيع مرن مخصّص لمطابقة الكلمات القرآنية العثمانية مع شروح غريب القرآن.
  /// يحافظ على تحويل الهمزات المنفصلة العثمانية (`يَـُٔودُهُ` → `يئوده`) عبر
  /// استدعاء `normalizeArabicSearch` أولاً قبل حذف العلامات الموسَّعة.
  static String normalizeWordForMeaning(String input) {
    final preCleaned = input
        .replaceAll('\u06E5', '') // واو صغيرة (ۥ)
        .replaceAll('\u06E6', '') // ياء صغيرة (ۦ)
        .replaceAll('ٱ', 'ا');
    final normalized = normalizeArabicSearch(preCleaned);
    return normalized
        .replaceAll(_quranicExtraMarksRe, '')
        .replaceAll('ـ', '')
        .replaceAll(RegExp(r'[^\u0621-\u064A\s]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// تحليل نص آية من `words_meanings` بصيغة `﴿الكلمة﴾: المعنى.` إلى أزواج منظّمة.
  static List<WordMeaningEntry> parseWordsMeaningsEntries(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];

    final matches = _entryPairRe.allMatches(trimmed).toList();
    if (matches.isNotEmpty) {
      final result = <WordMeaningEntry>[];
      for (final m in matches) {
        final w = (m.group(1) ?? '').trim();
        final meaning = (m.group(2) ?? '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .replaceAll(RegExp(r'^[\s:：\-،؛]+'), '')
            .trim();
        if (w.isNotEmpty && meaning.isNotEmpty) {
          result.add((word: w, meaning: meaning));
        }
      }
      if (result.isNotEmpty) return result;
    }

    // صيغة بديلة إن لم توجد أقواس ﴿...﴾
    final fallback = <WordMeaningEntry>[];
    for (final line in trimmed.split(RegExp(r'\n+'))) {
      final clean = line.trim();
      if (clean.isEmpty) continue;
      final idx = clean.indexOf(':');
      if (idx > 0 && idx < clean.length - 1) {
        fallback.add((
          word: clean.substring(0, idx).trim(),
          meaning: clean.substring(idx + 1).trim(),
        ));
      }
    }
    return fallback;
  }

  static String _stripCommonPrefixes(String norm) {
    var s = norm;
    if (s.length >= 4 &&
        (s.startsWith('و') ||
            s.startsWith('ف') ||
            s.startsWith('ب') ||
            s.startsWith('ل') ||
            s.startsWith('ك'))) {
      s = s.substring(1);
    }
    if (s.length >= 4 && s.startsWith('ال')) {
      s = s.substring(2);
    }
    return s;
  }

  /// البحث عن أنسب معنى لكلمة محددة داخل قائمة أزواج المعاني الخاصة بالآية.
  static WordMeaningEntry? findMatchingWordMeaning(
    String targetWord,
    List<WordMeaningEntry> entries,
  ) {
    final normTarget = normalizeWordForMeaning(targetWord);
    if (normTarget.isEmpty || entries.isEmpty) return null;
    final stemTarget = _stripCommonPrefixes(normTarget);
    final noAlifTarget = normTarget.replaceAll('ا', '');

    // 1. تطابق تام (كلمة مفردة)
    for (final e in entries) {
      final normKey = normalizeWordForMeaning(e.word);
      if (normKey == normTarget) return e;
    }

    // 2. تطابق عبر أحد رموز العبارة (مثلاً: ﴿بِسْمِ اللَّهِ﴾ أو ﴿وَلَا يَـُٔودُهُۥ﴾)
    for (final e in entries) {
      final tokens = normalizeWordForMeaning(e.word)
          .split(RegExp(r'\s+'))
          .where((t) => t.isNotEmpty);
      for (final tok in tokens) {
        if (tok == normTarget || isQuranWordMatch(targetWord, tok)) {
          return e;
        }
      }
    }

    // 3. تطابق بدون السوابق الشائعة (و/ف/ب/ل/ك/ال) أو بدون الألف الخنجرية
    if (stemTarget.length >= 2) {
      for (final e in entries) {
        final normKey = normalizeWordForMeaning(e.word);
        final keyTokens = normKey
            .split(RegExp(r'\s+'))
            .where((t) => t.isNotEmpty);
        for (final tok in keyTokens) {
          final stemTok = _stripCommonPrefixes(tok);
          if (stemTok == stemTarget) return e;
          final noAlifTok = tok.replaceAll('ا', '');
          if (noAlifTarget.length >= 3 && noAlifTok == noAlifTarget) return e;
          final stemNoAlifTok = stemTok.replaceAll('ا', '');
          final stemNoAlifTarget = stemTarget.replaceAll('ا', '');
          if (stemNoAlifTarget.length >= 3 &&
              stemNoAlifTok == stemNoAlifTarget) {
            return e;
          }
        }
      }
    }

    return null;
  }

  /// بناء عرض فوري (متزامن من نص الآية و`GharibQuranData`) قبل أي استعلام قاعدة أو شبكة.
  WahyWordInfo buildInstantPreview({
    required Ayah ayah,
    required int position,
  }) {
    final words = extractQuranWords(ayah.textUthmani);
    final safeIdx =
        (position - 1).clamp(0, words.isEmpty ? 0 : words.length - 1);
    final textUthmani = words.isEmpty ? '' : words[safeIdx];

    final curated = GharibQuranData.getWordsForAyah(ayah.id);
    final curatedEntries =
        curated.map((g) => (word: g.word, meaning: g.meaning)).toList();
    final matched = findMatchingWordMeaning(textUthmani, curatedEntries);
    String? root;
    if (matched != null) {
      for (final g in curated) {
        if (g.word == matched.word && g.meaning == matched.meaning) {
          root = g.root;
          break;
        }
      }
    }

    return WahyWordInfo(
      surah: ayah.surah,
      ayah: ayah.ayah,
      position: position,
      textUthmani: textUthmani,
      meaningAr: matched?.meaning,
      meaningSourceLabel: matched != null ? 'معنى الكلمة' : null,
      root: root,
      ayahWordsSummary: matched == null ? curatedEntries.take(3).toList() : const [],
      audioUrl: directAudioUrl(ayah.surah, ayah.ayah, position),
    );
  }

  /// جلب بيانات الكلمة من القواعد المحلية (`GharibQuranData` ← `words_meanings` ← تفسير مختصر).
  /// سريع تماماً ولا ينتظر الشبكة.
  Future<WahyWordInfo> loadLocalWordInfo({
    required WidgetRef ref,
    required Ayah ayah,
    required int position,
  }) async {
    final base = buildInstantPreview(ayah: ayah, position: position);
    final repo = ref.read(quranRepositoryProvider);

    // 1. فحص إصدار `words_meanings` أو `seraj_gharib` (كلاهما بصيغة ﴿كلمة﴾: معنى)
    bool wordsDbAvailable = false;
    List<WordMeaningEntry> allEntries = const [];
    for (final dictEdition in const ['words_meanings', 'seraj_gharib']) {
      try {
        final wordsTafsir = await repo.tafsirForAyah(
          ayah.id,
          edition: dictEdition,
        );
        if (wordsTafsir != null && wordsTafsir.content.trim().isNotEmpty) {
          wordsDbAvailable = true;
          allEntries = parseWordsMeaningsEntries(wordsTafsir.content);
          if (allEntries.isNotEmpty) {
            final match = findMatchingWordMeaning(base.textUthmani, allEntries);
            if (match != null) {
              return base.copyWith(
                meaningAr: match.meaning,
                meaningSourceLabel: 'معنى الكلمة',
                ayahWordsSummary: const [],
                needsWordsDbDownload: false,
              );
            }
          }
        } else if (!wordsDbAvailable) {
          final probe = await repo.tafsirForAyah(
            dictEdition == 'words_meanings' ? 1 : 262,
            edition: dictEdition,
          );
          if (probe != null) wordsDbAvailable = true;
        }
      } catch (_) {}
    }

    // إن كان لدينا تطابق فوري من المعجم المحلي، نثبته ونحدّث حالة القاعدة فقط
    if (base.meaningAr != null) {
      return base.copyWith(needsWordsDbDownload: !wordsDbAvailable);
    }

    // 2. إن لم تُشرح الكلمة بعينها، نعرض أبرز معاني غريب الآية + إن توفّر تفسير مختصر
    final summary = allEntries.isNotEmpty
        ? allEntries.take(3).toList()
        : base.ayahWordsSummary;

    if (summary.isNotEmpty) {
      return base.copyWith(
        ayahWordsSummary: summary,
        needsWordsDbDownload: !wordsDbAvailable,
      );
    }

    // 3. احتياطياً نعرض مقتطفاً من الميسر/المختصر/الجلالين إن كان منزَّلاً
    for (final fallbackEdition in const ['muyassar', 'mukhtasar', 'jalalayn']) {
      try {
        final t = await repo.tafsirForAyah(ayah.id, edition: fallbackEdition);
        if (t != null && t.content.trim().isNotEmpty) {
          final clean = t.content
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          final snippet =
              clean.length > 180 ? '${clean.substring(0, 180).trim()}…' : clean;
          return base.copyWith(
            meaningAr: snippet,
            meaningSourceLabel: switch (fallbackEdition) {
              'muyassar' => 'المعنى الميسر للآية',
              'mukhtasar' => 'المختصر في تفسير الآية',
              _ => 'تفسير الآية',
            },
            needsWordsDbDownload: !wordsDbAvailable,
          );
        }
      } catch (_) {}
    }

    return base.copyWith(needsWordsDbDownload: !wordsDbAvailable);
  }

  Future<List<Map<String, dynamic>>> _fetchVerseWords(
    int surah,
    int ayah,
  ) async {
    final key = '$surah:$ayah';
    final cached = _verseWordsCache[key];
    if (cached != null) return cached;
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 6);
      final uri = Uri.parse(
        '$_qdcApiBase/verses/by_key/$key?words=true&word_fields=text_uthmani,audio_url&language=ar',
      );
      final req = await client.getUrl(uri);
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) {
        client.close(force: true);
        return const [];
      }
      final body = await res.transform(utf8.decoder).join();
      client.close();
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final verse = decoded['verse'] as Map<String, dynamic>?;
      final rawWords = (verse?['words'] as List?) ?? const [];
      final words = rawWords.whereType<Map<String, dynamic>>().toList();
      _verseWordsCache[key] = words;
      return words;
    } catch (e) {
      debugPrint('WordAudioMeaningService _fetchVerseWords error: $e');
      return const [];
    }
  }

  /// يجلب رابط صوت الكلمة الدقيق من QDC v4 (يعالج إزاحة أرقام الملفات عند علامات الوقف).
  Future<({String? textUthmani, String? audioUrl})> fetchRemoteWordAudioMeta({
    required int surah,
    required int ayah,
    required int position,
  }) async {
    final apiWords = await _fetchVerseWords(surah, ayah);
    for (final w in apiWords) {
      if (w['position'] == position) {
        final t = (w['text_uthmani'] as String?)?.trim();
        final relAudio = (w['audio_url'] as String?)?.trim();
        final resolvedUrl = (relAudio != null && relAudio.isNotEmpty)
            ? (relAudio.startsWith('http')
                ? relAudio
                : '$_wbwAudioBase$relAudio')
            : null;
        return (
          textUthmani: (t != null && t.isNotEmpty) ? t : null,
          audioUrl: resolvedUrl,
        );
      }
    }
    return (textUthmani: null, audioUrl: null);
  }

  /// تنزيل سريع لملف MP3 واحد إلى الكاش مع مهلة قصيرة.
  Future<File?> _downloadWordMp3(String url, Directory wbwDir) async {
    final fileName = Uri.parse(url).pathSegments.isNotEmpty
        ? Uri.parse(url).pathSegments.last
        : 'wbw_${DateTime.now().millisecondsSinceEpoch}.mp3';
    final file = File(p.join(wbwDir.path, fileName));
    if (await file.exists() && await file.length() > 0) {
      return file;
    }
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close().timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) {
        client.close(force: true);
        return null;
      }
      final sink = file.openWrite();
      await res.pipe(sink);
      client.close();
      if (await file.length() == 0) {
        await file.delete();
        return null;
      }
      return file;
    } catch (_) {
      client?.close(force: true);
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (_) {}
      }
      return null;
    }
  }

  /// تشغيل صوت الكلمة المفردة بسرعة وموثوقية:
  /// - يشغّل من الكاش فوراً إن وُجد الملف.
  /// - إن فشل الرابط المباشر (مثلاً `404` بسبب علامة وقف أزاحت رقم الملف)،
  ///   يجلب الرابط الرسمي الدقيق من QDC v4 ويعيد المحاولة تلقائياً فوراً.
  Future<bool> playWordAudio(WahyWordInfo info) async {
    try {
      final cacheDir = await getTemporaryDirectory();
      final wbwDir = Directory(p.join(cacheDir.path, 'wbw_audio'));
      if (!await wbwDir.exists()) {
        await wbwDir.create(recursive: true);
      }

      File? audioFile;
      final candidateUrl = info.audioUrl;
      if (candidateUrl != null && candidateUrl.isNotEmpty) {
        audioFile = await _downloadWordMp3(candidateUrl, wbwDir);
      }

      // استرداد تلقائي من QDC v4 إذا لم يكن الرابط المباشر صحيحاً (404 / إزاحة وقف)
      if (audioFile == null) {
        final meta = await fetchRemoteWordAudioMeta(
          surah: info.surah,
          ayah: info.ayah,
          position: info.position,
        );
        final resolvedUrl = meta.audioUrl;
        if (resolvedUrl != null &&
            resolvedUrl.isNotEmpty &&
            resolvedUrl != candidateUrl) {
          audioFile = await _downloadWordMp3(resolvedUrl, wbwDir);
        }
      }

      if (audioFile == null) return false;

      await _player.stop();
      await _player.setFilePath(audioFile.path);
      await _player.play();
      return true;
    } catch (e) {
      debugPrint('WordAudioMeaningService playWordAudio error: $e');
      return false;
    }
  }

  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {}
  }
}
