import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';

import '../../core/data/quran/quran_database.dart' show Ayah, Surah;
import '../../core/data/quran/quran_providers.dart';
import '../../core/data/quran/quran_repository.dart'
    show MushafPage, MushafPageLineInfo, MushafWord;
import '../../core/data/user/user_prefs.dart';
import '../../core/text/arabic_normalizer.dart' show sanitizeSurahNameForDisplay;
import '../../core/text/time_format.dart' show toArabicDigits;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/mushaf_palettes.dart';
import '../mushaf/mushaf_font_service.dart';
import '../mushaf/mushaf_page_provider.dart';
import '../mushaf/mushaf_page_widget.dart'
    show MushafPageBorderPainter, MushafSurahHeaderBanner;
import 'hifz_spaced_repetition.dart';
import 'tasmee_native_client.dart';

/// شاشة التسميع الصوتي مباشرةً من صفحة المصحف الشريف:
/// - تعرض صفحة المصحف الحقيقية بأسطرها الخمسة عشر وخطها العثماني وإطارها المعتمد.
/// - تحجب كلمات المقطع المطلوب في موضعها الدقيق داخل السطر (بلا اهتزاز أو بطاقات مكدّسة).
/// - تكشف وتلوّن كل كلمة لحظياً أثناء التلاوة (أخضر/حبر للصحيح، كهرماني للتجويد، أحمر للخطأ).
/// - شريط ميكروفون سفلي نحيف جداً أسفل الصفحة لا يغطي آية واحدة.
/// مدعومة بمحرّك `org.goldenquran:tasmee-engine:0.4.9` (CC BY-SA 4.0) محلياً على أندرويد.
class CleanTasmeeScreen extends ConsumerStatefulWidget {
  const CleanTasmeeScreen({
    super.key,
    this.initialSurah = 1,
    this.firstAyah = 1,
    this.lastAyah,
    this.initialPage,
    this.titleOverride,
    this.autoStart = false,
  });

  final int initialSurah;
  final int firstAyah;
  final int? lastAyah;
  final int? initialPage;
  final String? titleOverride;
  final bool autoStart;

  @override
  ConsumerState<CleanTasmeeScreen> createState() => _CleanTasmeeScreenState();
}

class _CleanTasmeeScreenState extends ConsumerState<CleanTasmeeScreen> {
  final TasmeeNativeClient _client = TasmeeNativeClient();
  final AudioRecorder _permissionHelper = AudioRecorder();
  StreamSubscription<TasmeeEvent>? _eventSub;

  int _page = 1;
  int _activeSurahId = 1;
  int _sessionFromAyah = 1;
  int _sessionToAyah = 1;
  List<Ayah> _pageAyahs = const <Ayah>[];
  Map<int, Surah> _surahById = const <int, Surah>{};
  Map<int, int> _ayahIdToNumber = const <int, int>{};

  List<TasmeeAyah> _tasmeeAyahs = const <TasmeeAyah>[];
  bool _pageReady = false;
  bool _sessionLoaded = false;
  bool _isLoadingSession = false;
  bool _isInitializing = false;
  bool _isListening = false;
  bool _isDone = false;
  bool _showAllText = false;
  bool _phonemeAvailable = true;
  double _level = 0.0;
  String? _errorMessage;

  // كلمات كُشفت يدوياً باللمس أو بزر التلميح (`ayahNumber:wordIdx`)
  final Set<String> _peekedWordKeys = <String>{};
  final Set<String> _skippedBlockKeys = <String>{};
  final List<TapGestureRecognizer> _tapRecognizers = <TapGestureRecognizer>[];

  // حارس التوقف الصارم عند كلمة منسية أو خاطئة أو خطأ حركة/تجويد (فريز الخطأ)
  int? _blockedAyahNum;
  int? _blockedWordIdx;
  String? _blockedReasonLabel;
  bool _blockedIsHarakat = false;
  final bool _strictStopEnabled = true;
  bool _freezeOnHarakat = true;

  void _disposeTapRecognizers() {
    for (final r in _tapRecognizers) {
      r.dispose();
    }
    _tapRecognizers.clear();
  }

  // تنبيه علوي عائم لحظي (يظهر فقط عند خطأ جديد ثم يختفي بهدوء)
  Timer? _alertTimer;
  String? _floatingAlertText;
  bool _floatingAlertIsHarakat = false;
  final Set<String> _seenMistakeKeys = <String>{};
  bool _srsRecordedForSession = false;

  @override
  void initState() {
    super.initState();
    _activeSurahId = widget.initialSurah.clamp(1, 114);
    if (TasmeeNativeClient.isSupportedPlatform) {
      _eventSub =
          _client.events.listen(_onNativeEvent, onError: _onStreamError);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _initInitialPage());
  }

  @override
  void dispose() {
    _alertTimer?.cancel();
    _eventSub?.cancel();
    _disposeTapRecognizers();
    if (TasmeeNativeClient.isSupportedPlatform) {
      _client.release();
    }
    _permissionHelper.dispose();
    super.dispose();
  }

  Future<void> _initInitialPage() async {
    final repo = ref.read(quranRepositoryProvider);
    final allSurahs = await repo.allSurahs();
    if (!mounted) return;
    _surahById = {for (final s in allSurahs) s.id: s};

    var startPage = widget.initialPage?.clamp(1, 604);
    if (startPage == null) {
      final surahAyahs = await repo.ayahsForSurah(_activeSurahId);
      if (surahAyahs.isNotEmpty) {
        final targetAyah = widget.firstAyah.clamp(1, surahAyahs.length);
        final match =
            surahAyahs.where((a) => a.ayah == targetAyah).firstOrNull ??
            surahAyahs.first;
        startPage = match.page;
      } else {
        startPage = 1;
      }
    }
    await _loadPage(
      startPage,
      preferredSurahId: widget.initialSurah,
      explicitFromAyah: widget.firstAyah > 1 ? widget.firstAyah : null,
      explicitToAyah: widget.lastAyah,
      autoStart: widget.autoStart,
    );
  }

  Future<void> _loadPage(
    int page, {
    int? preferredSurahId,
    int? explicitFromAyah,
    int? explicitToAyah,
    bool autoStart = false,
  }) async {
    final clamped = page.clamp(1, 604);
    if (TasmeeNativeClient.isSupportedPlatform) {
      await _client.stop();
    }
    _dismissFloatingAlert();

    final repo = ref.read(quranRepositoryProvider);
    final pageAyahs = await repo.ayahsForPage(clamped);
    if (!mounted) return;
    if (pageAyahs.isEmpty) {
      setState(() {
        _page = clamped;
        _pageReady = true;
        _errorMessage = 'تعذّر تحميل آيات هذه الصفحة.';
      });
      return;
    }

    final surahsOnPage = pageAyahs.map((a) => a.surah).toSet().toList();
    final activeSurah = (preferredSurahId != null &&
            surahsOnPage.contains(preferredSurahId))
        ? preferredSurahId
        : surahsOnPage.first;
    final activeAyahs =
        pageAyahs.where((a) => a.surah == activeSurah).toList();
    final pageMin = activeAyahs.first.ayah;
    final pageMax = activeAyahs.last.ayah;
    final fromAyah =
        explicitFromAyah != null ? explicitFromAyah.clamp(pageMin, pageMax) : pageMin;
    final toAyah =
        explicitToAyah != null ? explicitToAyah.clamp(fromAyah, pageMax) : pageMax;

    setState(() {
      _page = clamped;
      _activeSurahId = activeSurah;
      _sessionFromAyah = fromAyah;
      _sessionToAyah = toAyah;
      _pageAyahs = pageAyahs;
      _ayahIdToNumber = {for (final a in activeAyahs) a.id: a.ayah};
      _pageReady = true;
      _tasmeeAyahs = const <TasmeeAyah>[];
      _sessionLoaded = false;
      _isListening = false;
      _isInitializing = false;
      _isDone = false;
      _level = 0.0;
      _peekedWordKeys.clear();
      _skippedBlockKeys.clear();
      _blockedAyahNum = null;
      _blockedWordIdx = null;
      _seenMistakeKeys.clear();
      _srsRecordedForSession = false;
      _errorMessage = null;
    });

    await _loadTasmeeSession(autoStart: autoStart);
  }

  Future<bool> _loadTasmeeSession({bool autoStart = false}) async {
    if (!TasmeeNativeClient.isSupportedPlatform) return false;
    final activeAyahs = _pageAyahs
        .where(
          (a) =>
              a.surah == _activeSurahId &&
              a.ayah >= _sessionFromAyah &&
              a.ayah <= _sessionToAyah,
        )
        .toList();
    if (activeAyahs.isEmpty) return false;

    setState(() {
      _isLoadingSession = true;
      _errorMessage = null;
      _isDone = false;
      _seenMistakeKeys.clear();
      _srsRecordedForSession = false;
    });

    try {
      final ayahWords = <String, List<String>>{
        for (final a in activeAyahs)
          '${a.ayah}': TasmeeNativeClient.splitDisplayWords(a.textUthmani),
      };
      final loaded = await _client.loadSession(
        sura: _activeSurahId,
        fromAyah: _sessionFromAyah,
        toAyah: _sessionToAyah,
        ayahWords: ayahWords,
        autoStart: autoStart,
      );
      if (!mounted) return false;
      setState(() {
        _tasmeeAyahs = loaded;
        _sessionLoaded = true;
        _isLoadingSession = false;
      });
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() {
        _isLoadingSession = false;
        _isInitializing = false;
        _errorMessage = 'تعذّر تجهيز محرك التسميع: $e';
      });
      return false;
    }
  }

  Future<void> _restartFromAyah(int ayahNumber) async {
    final targetFrom = ayahNumber.clamp(1, _sessionToAyah);
    setState(() {
      _sessionFromAyah = targetFrom;
      _blockedAyahNum = null;
      _blockedWordIdx = null;
      _blockedReasonLabel = null;
      _skippedBlockKeys.clear();
      _seenMistakeKeys.clear();
      _isDone = false;
      _isInitializing = true;
      _isListening = false;
    });
    await _loadTasmeeSession(autoStart: true);
  }

  void _showFloatingAlert(String text, {required bool isHarakat}) {
    _alertTimer?.cancel();
    setState(() {
      _floatingAlertText = text;
      _floatingAlertIsHarakat = isHarakat;
    });
    _alertTimer = Timer(const Duration(milliseconds: 3000), () {
      if (!mounted) return;
      setState(() => _floatingAlertText = null);
    });
  }

  void _dismissFloatingAlert() {
    _alertTimer?.cancel();
    if (_floatingAlertText != null) {
      setState(() => _floatingAlertText = null);
    }
  }

  void _onStreamError(Object err) {
    if (!mounted) return;
    setState(() {
      _isInitializing = false;
      _isListening = false;
      _errorMessage = 'تعذّرت متابعة التسميع: $err';
    });
  }

  Future<void> _recordTasmeeToSrs() async {
    var wrongCount = 0;
    var harakatCount = 0;
    for (final key in _seenMistakeKeys) {
      if (key.endsWith(':wrong')) {
        wrongCount++;
      } else if (key.endsWith(':harakat')) {
        harakatCount++;
      }
    }
    final totalMistakes = wrongCount + harakatCount;
    final PageReviewGrade grade;
    if (wrongCount == 0 && harakatCount <= 1) {
      grade = PageReviewGrade.mastered;
    } else if (wrongCount >= 3) {
      grade = PageReviewGrade.needsRepeat;
    } else {
      grade = PageReviewGrade.moderate;
    }
    try {
      final updated = await HifzSpacedRepetitionStore.recordEvaluation(
        _page,
        grade,
        mistakeCount: totalMistakes,
      );
      if (!mounted) return;
      ref.read(hifzSpacedReviewVersionProvider.notifier).bump();
      final daysLabel = updated.intervalDays <= 1
          ? 'غداً'
          : updated.intervalDays == 2
              ? 'بعد يومين'
              : (updated.intervalDays <= 10
                  ? 'بعد ${toArabicDigits(updated.intervalDays)} أيام'
                  : 'بعد ${toArabicDigits(updated.intervalDays)} يوماً');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'حُفظ تقييم الصفحة ${toArabicDigits(_page)}: ${grade.labelAr} — المراجعة القادمة $daysLabel',
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      debugPrint('تعذّر تحديث المراجعة المتباعدة بعد التسميع: $e');
    }
  }

  void _onNativeEvent(TasmeeEvent event) {
    if (!mounted) return;
    switch (event) {
      case TasmeeProgressEvent():
        // رصد أول كلمة منسية/خاطئة تم تجاوزها مع وصول المحرك لكلمة لاحقة صحيحة
        int? firstBlockedAyah;
        int? firstBlockedIdx;
        String? firstBlockedWordText;
        String? firstBlockedReason;
        var firstBlockedIsHarakat = false;
        if (_strictStopEnabled) {
          var seenAnyCorrectAfter = false;
          for (var ai = event.ayahs.length - 1; ai >= 0; ai--) {
            final a = event.ayahs[ai];
            for (var wi = a.words.length - 1; wi >= 0; wi--) {
              final w = a.words[wi];
              final blockKey = '${a.number}:$wi';
              if (w.status == TasmeeWordStatus.correct) {
                seenAnyCorrectAfter = true;
              } else if (!w.excluded &&
                  !_skippedBlockKeys.contains(blockKey) &&
                  (w.status == TasmeeWordStatus.wrong ||
                      (_freezeOnHarakat &&
                          w.status == TasmeeWordStatus.harakat) ||
                      (seenAnyCorrectAfter &&
                          (w.status == TasmeeWordStatus.pending ||
                              w.status == TasmeeWordStatus.current)))) {
                firstBlockedAyah = a.number;
                firstBlockedIdx = wi;
                firstBlockedWordText = w.text;
                firstBlockedIsHarakat = w.status == TasmeeWordStatus.harakat;
                firstBlockedReason = firstBlockedIsHarakat
                    ? _reasonLabel(w.reason)
                    : (w.status == TasmeeWordStatus.wrong
                        ? 'كلمة خاطئة'
                        : 'كلمة مفقودة');
              }
            }
          }
        }

        final isNewBlock = firstBlockedAyah != null &&
            (firstBlockedAyah != _blockedAyahNum ||
                firstBlockedIdx != _blockedWordIdx);

        String? newestAlert;
        var newestIsHarakat = false;
        if (isNewBlock) {
          newestAlert = (firstBlockedWordText != null &&
                  firstBlockedWordText.isNotEmpty)
              ? 'فريز الخطأ (${firstBlockedReason ?? 'خطأ'}) · «$firstBlockedWordText»'
              : 'فريز الخطأ (${firstBlockedReason ?? 'كلمة منسية'}) — أعد القراءة';
          newestIsHarakat = firstBlockedIsHarakat;
        } else {
          for (final a in event.ayahs) {
            for (var wi = 0; wi < a.words.length; wi++) {
              final w = a.words[wi];
              if (w.status == TasmeeWordStatus.harakat ||
                  w.status == TasmeeWordStatus.wrong) {
                final key = '${a.number}:$wi:${w.status.name}';
                if (_seenMistakeKeys.add(key)) {
                  final isH = w.status == TasmeeWordStatus.harakat;
                  final label = isH ? 'تنبيه ${_reasonLabel(w.reason)}' : 'كلمة';
                  final target = w.text.isNotEmpty ? '«${w.text}»' : '';
                  newestAlert = target.isNotEmpty ? '$label · $target' : label;
                  newestIsHarakat = isH;
                }
              }
            }
          }
        }
        if (newestAlert != null) {
          HapticFeedback.heavyImpact();
          SystemSound.play(SystemSoundType.alert);
          _showFloatingAlert(newestAlert, isHarakat: newestIsHarakat);
        }
        final justCompleted = event.isComplete && !_isDone;
        // عند تجاوز كلمة منسية ثم متابعة التلاوة، نبقي الشريط لتنبيه المستخدم
        // مع زر «أعد من هنا» لإرجاع مؤشر المحرك الفعلي، دون تجميد الكلمات اللاحقة.
        setState(() {
          _tasmeeAyahs = event.ayahs;
          _sessionLoaded = true;
          _blockedAyahNum = firstBlockedAyah;
          _blockedWordIdx = firstBlockedIdx;
          _blockedReasonLabel = firstBlockedReason;
          _blockedIsHarakat = firstBlockedIsHarakat;
          if (justCompleted) {
            _isDone = true;
            _isListening = false;
            _isInitializing = false;
            _level = 0.0;
          }
        });
        if (justCompleted && !_srsRecordedForSession) {
          _srsRecordedForSession = true;
          unawaited(_recordTasmeeToSrs());
        }
      case TasmeeCapabilitiesEvent():
        setState(() => _phonemeAvailable = event.phonemeAvailable);
      case TasmeeListeningEvent():
        setState(() {
          _isInitializing = false;
          _isListening = true;
          _errorMessage = null;
        });
      case TasmeeLevelEvent():
        if ((event.level - _level).abs() > 0.04 || event.level == 0.0) {
          setState(() => _level = event.level);
        }
      case TasmeeErrorEvent():
        setState(() {
          _isInitializing = false;
          _isListening = false;
          _level = 0.0;
          _errorMessage = switch (event.message) {
            'mic-silent' =>
              'لا يصل صوت واضح من الميكروفون؛ اقترب قليلاً وحاول مجدداً.',
            'permission_denied' =>
              'يرجى السماح بإذن الميكروفون للتسميع الصوتي.',
            _ => 'خطأ مؤقت أثناء التسميع: ${event.message}',
          };
        });
    }
  }

  Future<void> _toggleMic() async {
    if (!TasmeeNativeClient.isSupportedPlatform) return;

    if (_isListening) {
      await _client.stop();
      if (mounted) {
        setState(() {
          _isListening = false;
          _isInitializing = false;
          _level = 0.0;
        });
      }
      return;
    }

    setState(() {
      _isInitializing = true;
      _errorMessage = null;
    });

    try {
      final permitted = await _permissionHelper.hasPermission(request: true);
      if (!permitted) {
        if (mounted) {
          setState(() {
            _isInitializing = false;
            _errorMessage = 'يرجى السماح بإذن الميكروفون للتسميع الصوتي.';
          });
        }
        return;
      }

      if (!_sessionLoaded || _isDone) {
        final ok = await _loadTasmeeSession(autoStart: true);
        if (!ok && mounted) {
          setState(() => _isInitializing = false);
        }
        return;
      }

      final started = await _client.start();
      if (!started && mounted) {
        setState(() {
          _isInitializing = false;
          _isListening = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _isListening = false;
          _errorMessage = 'تعذّر بدء التسميع: $e';
        });
      }
    }
  }

  Future<void> _resetSession() async {
    _dismissFloatingAlert();
    setState(() {
      _isListening = false;
      _isInitializing = false;
      _isDone = false;
      _level = 0.0;
      _peekedWordKeys.clear();
      _skippedBlockKeys.clear();
      _blockedAyahNum = null;
      _blockedWordIdx = null;
      _seenMistakeKeys.clear();
      _srsRecordedForSession = false;
      _errorMessage = null;
    });
    if (!TasmeeNativeClient.isSupportedPlatform) return;
    try {
      final fresh = await _client.reset();
      if (mounted) {
        setState(() {
          _tasmeeAyahs = fresh;
          _sessionLoaded = fresh.isNotEmpty;
        });
      }
    } catch (_) {
      await _loadTasmeeSession();
    }
  }

  void _peekNextWord() {
    for (final a in _tasmeeAyahs) {
      for (var wi = 0; wi < a.words.length; wi++) {
        final w = a.words[wi];
        final key = '${a.number}:$wi';
        if ((w.status == TasmeeWordStatus.pending ||
                w.status == TasmeeWordStatus.current) &&
            !_peekedWordKeys.contains(key)) {
          setState(() => _peekedWordKeys.add(key));
          return;
        }
      }
    }
    // في حال عدم تحميل المحرّك بعد، اكشف الكل مؤقتاً لتسهيل المراجعة
    if (_tasmeeAyahs.isEmpty) {
      setState(() => _showAllText = !_showAllText);
    }
  }

  List<({int ayahNum, TasmeeWord word})> _collectMistakes() {
    final out = <({int ayahNum, TasmeeWord word})>[];
    for (final a in _tasmeeAyahs) {
      for (final w in a.words) {
        if (w.status == TasmeeWordStatus.harakat ||
            w.status == TasmeeWordStatus.wrong) {
          out.add((ayahNum: a.number, word: w));
        }
      }
    }
    return out;
  }

  String _reasonLabel(TasmeeMistakeReason r) => switch (r) {
        TasmeeMistakeReason.vowel => 'حركة',
        TasmeeMistakeReason.madd => 'مدّ',
        TasmeeMistakeReason.ghunnah => 'غنّة',
        TasmeeMistakeReason.qalqalah => 'قلقلة',
        TasmeeMistakeReason.none => 'تجويد',
      };

  Future<void> _openSearchSheet() async {
    final repo = ref.read(quranRepositoryProvider);
    final chosen = await showModalBottomSheet<Ayah>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppCard.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _TasmeeAyahSearchSheet(
        repo: repo,
        surahById: _surahById,
      ),
    );
    if (chosen == null) return;
    await _loadPage(
      chosen.page,
      preferredSurahId: chosen.surah,
      explicitFromAyah: chosen.ayah,
    );
  }

  bool _isBlockedWord(int ayahNum, int wordIdx) =>
      _blockedAyahNum == ayahNum && _blockedWordIdx == wordIdx;

  Future<void> _pickSurahSheet() async {
    final surahs = _surahById.values.toList()..sort((a, b) => a.id.compareTo(b.id));
    if (surahs.isEmpty) return;
    final chosen = await showModalBottomSheet<Surah>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppCard.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          builder: (_, scrollCtrl) => Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'اختر السورة للتسميع من المصحف',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  controller: scrollCtrl,
                  itemCount: surahs.length,
                  itemBuilder: (_, i) {
                    final s = surahs[i];
                    final selected = s.id == _activeSurahId;
                    return ListTile(
                      dense: true,
                      leading: Text(
                        toArabicDigits(s.id),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? AppColors.green
                              : Theme.of(ctx)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.6),
                        ),
                      ),
                      title: Text(
                        sanitizeSurahNameForDisplay(s.nameAr),
                        style: TextStyle(
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w500,
                        ),
                      ),
                      trailing: selected
                          ? const Icon(
                              Icons.check_rounded,
                              color: AppColors.green,
                              size: 18,
                            )
                          : null,
                      onTap: () => Navigator.of(ctx).pop(s),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null) return;
    final ayahs = await ref.read(quranRepositoryProvider).ayahsForSurah(chosen.id);
    final startPage = ayahs.isNotEmpty ? ayahs.first.page : 1;
    await _loadPage(startPage, preferredSurahId: chosen.id);
  }

  void _showMistakesSheet() {
    final issues = _collectMistakes();
    if (issues.isEmpty) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tajColor = isDark ? const Color(0xFFF4C46B) : const Color(0xFFB46A08);
    final errColor = isDark ? const Color(0xFFFF8C82) : const Color(0xFFB3261E);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppCard.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'ملاحظات التلاوة (${toArabicDigits(issues.length)})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: issues.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final item = issues[i];
                      final isH = item.word.status == TasmeeWordStatus.harakat;
                      final col = isH ? tajColor : errColor;
                      final heard = item.word.spokenText.trim();
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: col.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            isH ? _reasonLabel(item.word.reason) : 'كلمة',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: col,
                            ),
                          ),
                        ),
                        title: Text(
                          item.word.text.isNotEmpty ? item.word.text : '—',
                          style: const TextStyle(
                            fontFamily: 'AmiriQuran',
                            fontSize: 19,
                          ),
                        ),
                        subtitle: Text(
                          heard.isNotEmpty
                              ? 'آية ${toArabicDigits(item.ayahNum)} · المسموع: «$heard»'
                              : 'آية ${toArabicDigits(item.ayahNum)}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userPrefs = ref.watch(userPrefsProvider);
    ref.watch(mushafPaletteVersionProvider);
    ref.watch(accentColorVersionProvider);
    final themeDark = Theme.of(context).brightness == Brightness.dark;
    final nightPref = userPrefs.mushafNightMode;
    final isDark = nightPref == 'on' || (nightPref == 'auto' && themeDark);
    final palette = mushafPaletteById(
      userPrefs.mushafPaletteId,
      accentId: userPrefs.accentColorId,
    );
    final pageBg = palette.bg(isDark);
    final pageFg = palette.fg(isDark);
    final accent = themeAccent(context);
    final gold = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    final surahObj = _surahById[_activeSurahId];
    final surahTitle = widget.titleOverride ??
        (surahObj != null
            ? sanitizeSurahNameForDisplay(surahObj.nameAr)
            : 'سورة ${toArabicDigits(_activeSurahId)}');
    final surahsOnPage = _pageAyahs.map((a) => a.surah).toSet().toList();
    final mistakeCount = _collectMistakes().length;
    final supported = TasmeeNativeClient.isSupportedPlatform;

    final tasmeeByAyahNum = {for (final a in _tasmeeAyahs) a.number: a};
    final layoutAsync = ref.watch(mushafPageProvider(_page));
    final fontAsync = ref.watch(pageFontFamilyProvider(_page));
    _disposeTapRecognizers();

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        foregroundColor: pageFg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleSpacing: 0,
        title: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _pickSurahSheet,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$surahTitle · ص ${toArabicDigits(_page)}',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: pageFg,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.arrow_drop_down_rounded, size: 20, color: gold),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: _freezeOnHarakat
                ? 'فريز أخطاء الحركات مفعّل (اضغط للإيقاف)'
                : 'فريز أخطاء الحركات متوقف (اضغط للتفعيل)',
            icon: Icon(
              _freezeOnHarakat
                  ? Icons.pause_circle_filled_rounded
                  : Icons.pause_circle_outline_rounded,
              size: 21,
              color: _freezeOnHarakat ? const Color(0xFFD97706) : pageFg,
            ),
            onPressed: () {
              setState(() => _freezeOnHarakat = !_freezeOnHarakat);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 2),
                  content: Text(
                    _freezeOnHarakat
                        ? 'تم تفعيل التوقف التلقائي عند خطأ الحركة والتجويد'
                        : 'تم إيقاف التوقف عند خطأ الحركة (يكتفي بالتنبيه)',
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'بحث للانتقال إلى كلمة أو آية',
            icon: const Icon(Icons.search_rounded, size: 21),
            onPressed: _openSearchSheet,
          ),
          IconButton(
            tooltip: _showAllText ? 'حجب الكلمات للتسميع' : 'إظهار الصفحة كاملة',
            icon: Icon(
              _showAllText
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 21,
            ),
            onPressed: () => setState(() => _showAllText = !_showAllText),
          ),
          IconButton(
            tooltip: 'إعادة التسميع',
            icon: const Icon(Icons.refresh_rounded, size: 21),
            onPressed: _resetSession,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            // شريط رفيع جداً عند تعدّد السور بنفس الصفحة لاختيار السورة المطلوبة
            if (surahsOnPage.length > 1)
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final sid in surahsOnPage)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            _surahById[sid] != null
                                ? sanitizeSurahNameForDisplay(
                                    _surahById[sid]!.nameAr,
                                  )
                                : 'سورة ${toArabicDigits(sid)}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          selected: sid == _activeSurahId,
                          onSelected: (_) =>
                              _loadPage(_page, preferredSurahId: sid),
                        ),
                      ),
                  ],
                ),
              ),

            // جسم الشاشة الأساسي: صفحة المصحف الحقيقية بإطارها المعتمد مع سحب أفقي للتنقل بين الصفحات
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragEnd: (details) {
                  final v = details.primaryVelocity ?? 0;
                  // اتجاه تقليب المصحف العربي (RTL): لليمين = الصفحة التالية، لليسار = السابقة
                  if (v > 280 && _page < 604) {
                    _loadPage(_page + 1);
                  } else if (v < -280 && _page > 1) {
                    _loadPage(_page - 1);
                  }
                },
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                      child: CustomPaint(
                        painter: MushafPageBorderPainter(
                          accent: accent,
                          isDark: isDark,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            child: !_pageReady
                                ? const LoadingState(
                                    key: ValueKey('tasmee_loading'),
                                    label: 'جارٍ فتح صفحة المصحف…',
                                  )
                                : KeyedSubtree(
                                    key: ValueKey('tasmee_page_$_page'),
                                    child: _buildMushafCanvas(
                                      layoutAsync: layoutAsync,
                                      fontAsync: fontAsync,
                                      pageFg: pageFg,
                                      accent: accent,
                                      gold: gold,
                                      isDark: isDark,
                                      tasmeeByAyahNum: tasmeeByAyahNum,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),

                  // تنبيه علوي عائم لحظي عند خطأ كلمة/حركة ثم يختفي بهدوء
                  if (_floatingAlertText != null)
                    Positioned(
                      top: 12,
                      left: 24,
                      right: 24,
                      child: Center(
                        child: Material(
                          elevation: 4,
                          borderRadius: BorderRadius.circular(99),
                          color: _floatingAlertIsHarakat
                              ? const Color(0xFFB46A08)
                              : const Color(0xFFB3261E),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(99),
                            onTap: _dismissFloatingAlert,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7,
                              ),
                              child: Text(
                                _floatingAlertText!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                  // شريط فريز الخطأ الثابت عند توقف التسميع على كلمة أو حركة
                  if (_blockedAyahNum != null && _blockedWordIdx != null)
                    Positioned(
                      bottom: 12,
                      left: 16,
                      right: 16,
                      child: Material(
                        elevation: 6,
                        borderRadius: BorderRadius.circular(16),
                        color: _blockedIsHarakat
                            ? const Color(0xFF92400E)
                            : const Color(0xFF991B1B),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.pan_tool_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'توقّف التسميع: ${_blockedReasonLabel ?? 'راجع الكلمة'} — أعد قراءتها أو تخطَّها',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  backgroundColor: Colors.white.withValues(
                                    alpha: 0.24,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  minimumSize: const Size(0, 30),
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () {
                                  final targetAyah = _blockedAyahNum;
                                  if (targetAyah != null) {
                                    unawaited(_restartFromAyah(targetAyah));
                                  }
                                },
                                child: const Text(
                                  'أعد من هنا',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  backgroundColor: Colors.white.withValues(
                                    alpha: 0.14,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  minimumSize: const Size(0, 30),
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () {
                                  final k =
                                      '$_blockedAyahNum:$_blockedWordIdx';
                                  setState(() {
                                    _skippedBlockKeys.add(k);
                                    _peekedWordKeys.add(k);
                                    _blockedAyahNum = null;
                                    _blockedWordIdx = null;
                                    _blockedReasonLabel = null;
                                  });
                                },
                                child: const Text(
                                  'تخطّي',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // شريط إتمام المقطع الهادئ
                  if (_isDone)
                    Positioned(
                      bottom: 14,
                      left: 28,
                      right: 28,
                      child: Material(
                        elevation: 3,
                        borderRadius: BorderRadius.circular(16),
                        color: isDark ? const Color(0xFF162B24) : Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.green,
                                size: 22,
                              ),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'أحسنت — أتممت تلاوة هذا المقطع',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (_page < 604)
                                TextButton(
                                  onPressed: () => _loadPage(_page + 1),
                                  child: const Text('الصفحة التالية'),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
                child: Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? const Color(0xFFFF8C82)
                        : const Color(0xFFB3261E),
                  ),
                ),
              ),

            // شريط تحكم سفلي نحيف جداً أسفل الصفحة (لا يغطي سطراً واحداً من المصحف)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.22)
                    : Colors.black.withValues(alpha: 0.03),
                border: Border(
                  top: BorderSide(color: gold.withValues(alpha: 0.25)),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'الصفحة السابقة',
                        icon: const Icon(Icons.chevron_left_rounded, size: 24),
                        onPressed:
                            _page > 1 ? () => _loadPage(_page - 1) : null,
                      ),
                      Text(
                        toArabicDigits(_page),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: pageFg.withValues(alpha: 0.78),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'الصفحة التالية',
                        icon: const Icon(Icons.chevron_right_rounded, size: 24),
                        onPressed:
                            _page < 604 ? () => _loadPage(_page + 1) : null,
                      ),
                      const Spacer(),
                      // زر الميكروفون الدائري النظيف مع حلقة مستوى الصوت الحية
                      GestureDetector(
                        onTap: supported ? _toggleMic : null,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: !supported
                                ? Colors.grey
                                : (_isListening
                                    ? const Color(0xFFB3261E)
                                    : AppColors.green),
                            boxShadow: _isListening
                                ? [
                                    BoxShadow(
                                      color: const Color(0xFFB3261E)
                                          .withValues(alpha: 0.28 + _level * 0.25),
                                      blurRadius: 10 + _level * 12,
                                      spreadRadius: 2 + _level * 5,
                                    ),
                                  ]
                                : [
                                    BoxShadow(
                                      color: AppColors.green
                                          .withValues(alpha: 0.24),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                          ),
                          child: _isInitializing || _isLoadingSession
                              ? const Padding(
                                  padding: EdgeInsets.all(15),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  _isListening
                                      ? Icons.stop_rounded
                                      : Icons.mic_rounded,
                                  color: Colors.white,
                                  size: 26,
                                ),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'تلميح الكلمة التالية',
                        icon: Icon(
                          Icons.lightbulb_outline_rounded,
                          size: 21,
                          color: gold,
                        ),
                        onPressed: _peekNextWord,
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'ملاحظات التلاوة',
                        onPressed: mistakeCount > 0 ? _showMistakesSheet : null,
                        icon: Badge(
                          isLabelVisible: mistakeCount > 0,
                          label: Text(toArabicDigits(mistakeCount)),
                          backgroundColor: const Color(0xFFB3261E),
                          child: Icon(
                            Icons.checklist_rounded,
                            size: 21,
                            color: mistakeCount > 0
                                ? const Color(0xFFB3261E)
                                : pageFg.withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    !supported
                        ? 'التسميع الصوتي المباشر متاح على أجهزة أندرويد فقط.'
                        : (_phonemeAvailable
                            ? 'رصد الكلمات والحركات مفعّل محلياً (Golden-Quran/tasmee-engine · CC BY-SA 4.0)'
                            : 'وضع الكلمات فقط · تعذّر تفعيل نموذج الحركات على هذا الجهاز'),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      color: pageFg.withValues(alpha: 0.50),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMushafCanvas({
    required AsyncValue<MushafPage> layoutAsync,
    required AsyncValue<String> fontAsync,
    required Color pageFg,
    required Color accent,
    required Color gold,
    required bool isDark,
    required Map<int, TasmeeAyah> tasmeeByAyahNum,
  }) {
    if (layoutAsync.isLoading) {
      return const LoadingState(label: 'جارٍ تجهيز أسطر المصحف…');
    }
    if (layoutAsync.hasError || !layoutAsync.hasValue) {
      return _buildTextFallbackPage(pageFg, accent, gold, isDark, tasmeeByAyahNum);
    }

    final family = fontAsync.value;
    if (family == null && fontAsync.isLoading) {
      return const LoadingState(label: 'جارٍ تحميل خط الصفحة…');
    }
    // في حال لم يكن خط الصفحة منزَّلاً بعد (صفحات 51–604 بلا إنترنت)، نعرض نفس الآيات بخط المصحف AmiriQuran
    if (family == null) {
      return _buildTextFallbackPage(pageFg, accent, gold, isDark, tasmeeByAyahNum);
    }

    final mushafPage = layoutAsync.value!;
    final wordCursorByAyahId = <int, int>{};

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final line in mushafPage.lines)
          Expanded(
            child: _buildMushafLine(
              line: line,
              words: mushafPage.wordsByLine[line.lineNo] ?? const [],
              fontFamily: family,
              pageFg: pageFg,
              accent: accent,
              isDark: isDark,
              tasmeeByAyahNum: tasmeeByAyahNum,
              wordCursorByAyahId: wordCursorByAyahId,
            ),
          ),
      ],
    );
  }

  Widget _buildMushafLine({
    required MushafPageLineInfo line,
    required List<MushafWord> words,
    required String fontFamily,
    required Color pageFg,
    required Color accent,
    required bool isDark,
    required Map<int, TasmeeAyah> tasmeeByAyahNum,
    required Map<int, int> wordCursorByAyahId,
  }) {
    if (line.lineType == 'surah_name') {
      final sid = line.surahRef ?? _activeSurahId;
      final s = _surahById[sid];
      return MushafSurahHeaderBanner(
        surahNumber: sid,
        surahName: s != null ? sanitizeSurahNameForDisplay(s.nameAr) : '',
        revelationPlace: s?.revelationPlace,
        ayahCount: s?.ayahCount,
        revelationOrder: s?.revelationOrder,
        isDark: isDark,
      );
    }
    if (line.lineType == 'basmallah') {
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ',
            textDirection: TextDirection.rtl,
            style: TextStyle(
              color: pageFg,
              fontSize: 22,
              fontFamily: 'AmiriQuran',
            ),
          ),
        ),
      );
    }

    final tajColor = isDark ? const Color(0xFFF4C46B) : const Color(0xFFB46A08);
    final errColor = isDark ? const Color(0xFFFF8C82) : const Color(0xFFB3261E);
    final okColor = isDark ? AppColors.greenOnDark : AppColors.greenDeep;
    final spans = <InlineSpan>[];

    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      final ayahNum = _ayahIdToNumber[word.ayahId];
      final isMarker = word.charType == 'ayah_marker';

      if (ayahNum == null) {
        // سورة أخرى في نفس الصفحة — تبقى باهتة لتمييز المقطع النشط
        spans.add(
          TextSpan(
            text: word.glyph,
            style: TextStyle(color: pageFg.withValues(alpha: 0.34)),
          ),
        );
      } else if (isMarker) {
        spans.add(
          TextSpan(
            text: word.glyph,
            style: TextStyle(color: pageFg.withValues(alpha: 0.85)),
          ),
        );
      } else {
        final wi = wordCursorByAyahId[word.ayahId] ?? 0;
        wordCursorByAyahId[word.ayahId] = wi + 1;
        final tasmeeAyah = tasmeeByAyahNum[ayahNum];
        final tasmeeWord =
            (tasmeeAyah != null && wi < tasmeeAyah.words.length)
                ? tasmeeAyah.words[wi]
                : null;
        final rawStatus = tasmeeWord?.status ?? TasmeeWordStatus.pending;
        final isBlockedHere = _isBlockedWord(ayahNum, wi);
        final status = isBlockedHere ? TasmeeWordStatus.wrong : rawStatus;
        final key = '$ayahNum:$wi';
        final peeked = _peekedWordKeys.contains(key);
        final hideGlyph = !_showAllText &&
            !peeked &&
            (status == TasmeeWordStatus.pending ||
                status == TasmeeWordStatus.current);

        Color textColor;
        Color? bgColor;
        TextDecoration? decoration;

        switch (status) {
          case TasmeeWordStatus.correct:
            textColor = okColor;
            bgColor = null;
          case TasmeeWordStatus.harakat:
            textColor = tajColor;
            bgColor = tajColor.withValues(alpha: 0.16);
            decoration = TextDecoration.underline;
          case TasmeeWordStatus.wrong:
            textColor = errColor;
            bgColor = errColor.withValues(alpha: isBlockedHere ? 0.24 : 0.16);
            decoration = TextDecoration.underline;
          case TasmeeWordStatus.current:
            textColor = hideGlyph ? pageFg.withValues(alpha: 0.04) : pageFg;
            bgColor = accent.withValues(alpha: 0.24);
          case TasmeeWordStatus.pending:
            textColor = hideGlyph ? pageFg.withValues(alpha: 0.03) : pageFg;
            bgColor = hideGlyph ? pageFg.withValues(alpha: 0.11) : null;
        }

        final tap = TapGestureRecognizer()
          ..onTap = () {
            if (isBlockedHere) {
              setState(() {
                _peekedWordKeys.add(key);
                _skippedBlockKeys.add(key);
                _blockedAyahNum = null;
                _blockedWordIdx = null;
              });
              _showFloatingAlert(
                'تم كشف الكلمة وتجاوز التوقف',
                isHarakat: true,
              );
            } else if (status == TasmeeWordStatus.harakat ||
                status == TasmeeWordStatus.wrong) {
              final label = status == TasmeeWordStatus.harakat
                  ? 'تنبيه ${_reasonLabel(tasmeeWord?.reason ?? TasmeeMistakeReason.none)}'
                  : 'كلمة';
              final t = tasmeeWord?.text ?? '';
              _showFloatingAlert(
                t.isNotEmpty ? '$label · «$t»' : label,
                isHarakat: status == TasmeeWordStatus.harakat,
              );
            } else {
              setState(() {
                if (!_peekedWordKeys.remove(key)) {
                  _peekedWordKeys.add(key);
                }
              });
            }
          };
        _tapRecognizers.add(tap);

        spans.add(
          TextSpan(
            text: word.glyph,
            recognizer: tap,
            style: TextStyle(
              color: textColor,
              backgroundColor: bgColor,
              decoration: decoration,
              decorationColor: textColor,
            ),
          ),
        );
      }

      if (i != words.length - 1) {
        spans.add(const TextSpan(text: ' '));
      }
    }

    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(
            children: spans,
            style: TextStyle(
              fontFamily: fontFamily,
              fontSize: _page <= 2 ? 27 : 22.5,
              height: 1.35,
              color: pageFg,
            ),
          ),
          textDirection: TextDirection.rtl,
          maxLines: 1,
        ),
      ),
    );
  }

  /// عرض احتياطي فوري بخط المصحف `AmiriQuran` عند عدم تنزيل خط QCF لهذه الصفحة بعد.
  Widget _buildTextFallbackPage(
    Color pageFg,
    Color accent,
    Color gold,
    bool isDark,
    Map<int, TasmeeAyah> tasmeeByAyahNum,
  ) {
    final activeAyahs = _pageAyahs.where((a) => a.surah == _activeSurahId).toList();
    final tajColor = isDark ? const Color(0xFFF4C46B) : const Color(0xFFB46A08);
    final errColor = isDark ? const Color(0xFFFF8C82) : const Color(0xFFB3261E);
    final okColor = isDark ? AppColors.greenOnDark : AppColors.greenDeep;
    final spans = <InlineSpan>[];

    for (final ayah in activeAyahs) {
      final words = TasmeeNativeClient.splitDisplayWords(ayah.textUthmani);
      final tasmeeAyah = tasmeeByAyahNum[ayah.ayah];
      for (var wi = 0; wi < words.length; wi++) {
        final status = (tasmeeAyah != null && wi < tasmeeAyah.words.length)
            ? tasmeeAyah.words[wi].status
            : TasmeeWordStatus.pending;
        final key = '${ayah.ayah}:$wi';
        final peeked = _peekedWordKeys.contains(key);
        final hideWord = !_showAllText &&
            !peeked &&
            (status == TasmeeWordStatus.pending ||
                status == TasmeeWordStatus.current);

        final color = switch (status) {
          TasmeeWordStatus.correct => okColor,
          TasmeeWordStatus.harakat => tajColor,
          TasmeeWordStatus.wrong => errColor,
          TasmeeWordStatus.current =>
            hideWord ? pageFg.withValues(alpha: 0.04) : pageFg,
          TasmeeWordStatus.pending =>
            hideWord ? pageFg.withValues(alpha: 0.03) : pageFg,
        };
        final bg = switch (status) {
          TasmeeWordStatus.current => accent.withValues(alpha: 0.24),
          TasmeeWordStatus.harakat => tajColor.withValues(alpha: 0.15),
          TasmeeWordStatus.wrong => errColor.withValues(alpha: 0.15),
          TasmeeWordStatus.pending =>
            hideWord ? pageFg.withValues(alpha: 0.11) : null,
          TasmeeWordStatus.correct => null,
        };

        final tap = TapGestureRecognizer()
          ..onTap = () => setState(() {
                if (!_peekedWordKeys.remove(key)) {
                  _peekedWordKeys.add(key);
                }
              });
        _tapRecognizers.add(tap);
        spans.add(
          TextSpan(
            text: '${words[wi]} ',
            recognizer: tap,
            style: TextStyle(color: color, backgroundColor: bg),
          ),
        );
      }
      spans.add(
        TextSpan(
          text: ' ﴿${toArabicDigits(ayah.ayah)}﴾ ',
          style: TextStyle(color: gold, fontSize: 16),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Text.rich(
        TextSpan(
          children: spans,
          style: TextStyle(
            fontFamily: 'AmiriQuran',
            fontSize: 22,
            height: 2.0,
            color: pageFg,
          ),
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.justify,
      ),
    );
  }
}

class _TasmeeAyahSearchSheet extends StatefulWidget {
  const _TasmeeAyahSearchSheet({
    required this.repo,
    required this.surahById,
  });

  final dynamic repo;
  final Map<int, Surah> surahById;

  @override
  State<_TasmeeAyahSearchSheet> createState() => _TasmeeAyahSearchSheetState();
}

class _TasmeeAyahSearchSheetState extends State<_TasmeeAyahSearchSheet> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<Ayah> _results = const <Ayah>[];
  bool _loading = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    final trimmed = q.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _results = const <Ayah>[];
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    _debounce = Timer(const Duration(milliseconds: 220), () async {
      try {
        final found = await widget.repo.searchAyahs(trimmed) as List<Ayah>;
        if (!mounted) return;
        setState(() {
          _results = found.take(40).toList(growable: false);
          _loading = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() => _loading = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        builder: (ctx, scrollCtrl) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Text(
                'ابحث عن كلمة أو آية للبدء منها',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                controller: _ctrl,
                autofocus: true,
                onChanged: _onChanged,
                decoration: InputDecoration(
                  hintText: 'مثال: الرحمن، الصراط، قل هو الله...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (_ctrl.text.trim().isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'اكتب كلمة من الآية التي تريد التسميع منها وسينقلك التطبيق مباشرة إليها.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: onSurface.withValues(alpha: 0.6),
                  ),
                ),
              )
            else if (_results.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'لا توجد آيات مطابقة لبحثك.',
                  style: TextStyle(color: onSurface.withValues(alpha: 0.6)),
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  controller: scrollCtrl,
                  itemCount: _results.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final a = _results[i];
                    final s = widget.surahById[a.surah];
                    final sName = s != null
                        ? sanitizeSurahNameForDisplay(s.nameAr)
                        : 'سورة ${toArabicDigits(a.surah)}';
                    return ListTile(
                      title: Text(
                        a.textUthmani,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'AmiriQuran',
                          fontSize: 18,
                          height: 1.6,
                        ),
                      ),
                      subtitle: Text(
                        '$sName · آية ${toArabicDigits(a.ayah)} · ص ${toArabicDigits(a.page)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: themeAccent(context),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onTap: () => Navigator.of(ctx).pop(a),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
