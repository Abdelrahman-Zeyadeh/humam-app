import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/quran/quran_database.dart';
import '../../../core/data/quran/quran_providers.dart';
import '../../../core/text/arabic_normalizer.dart'
    show sanitizeSurahNameForDisplay;
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_colors.dart';
import '../audio_download_service.dart';
import '../audio_downloads_screen.dart';
import '../mp3quran_timing_service.dart';
import '../quran_audio_controller.dart';
import '../reciters.dart';
import 'reciter_avatar.dart';

enum _AudioScope { ayah, toEndOfPage, toEndOfSurah, fullSurah, customRange }

enum _AudioTab { listen, repeat }

enum _InlineAudioPanel { none, speed, sleep }

enum _ReciterFilter { all, murattal, mujawwad, muallim, fullSurah }

String _reciterStyleLabel(Reciter r) {
  if (r.mode == ReciterAudioMode.perSurahOnly) {
    return hasTimingForReciter(r.id) ? 'سورة · بتوقيت آيات' : 'سورة كاملة';
  }
  final n = r.nameAr;
  if (n.contains('المعلم') || n.contains('معلّم')) return 'معلّم';
  if (n.contains('مجود') || n.contains('مجوّد')) return 'مجوّد';
  return 'مرتّل';
}

bool _matchesReciterFilter(Reciter r, _ReciterFilter filter) {
  final style = _reciterStyleLabel(r);
  return switch (filter) {
    _ReciterFilter.all => true,
    _ReciterFilter.murattal => style == 'مرتّل',
    _ReciterFilter.mujawwad => style == 'مجوّد',
    _ReciterFilter.muallim => style == 'معلّم',
    _ReciterFilter.fullSurah => r.mode == ReciterAudioMode.perSurahOnly,
  };
}

String _cleanReciterName(Reciter r) {
  return r.nameAr
      .replaceAll(' (مرتل)', '')
      .replaceAll(' (مجود)', '')
      .replaceAll(' (المصحف المعلم)', '')
      .trim();
}

/// نافذة الاستماع والتلاوة الموحّدة — تصميم هادئ ومرتّب مستوحى من أفضل
/// ممارسات تطبيقات التلاوة والحفظ بهوية هُمَام الدافئة:
/// - بطاقة قارئ واحدة واضحة مع حالة التنزيل والنسبة المئوية.
/// - فلاتر أنيقة لاختيار القارئ: الكل / مرتّل / مجوّد / معلّم / سورة كاملة.
/// - شريط نطاق رشيق (آية | للصفحة | السورة | مقطع) بلا كركبة.
/// - شريط تحكم ثلاثي مباشر (تكرار · سرعة · مؤقّت نوم) + خيار التلقين مطوي.
class AyahAudioQuickSheet extends ConsumerStatefulWidget {
  const AyahAudioQuickSheet({
    super.key,
    required this.ayah,
    required this.surah,
    this.initialExpandedHifz = false,
  });

  final Ayah ayah;
  final Surah surah;
  final bool initialExpandedHifz;

  static Future<void> show(
    BuildContext context, {
    required Ayah ayah,
    required Surah surah,
    bool initialExpandedHifz = false,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => AyahAudioQuickSheet(
        ayah: ayah,
        surah: surah,
        initialExpandedHifz: initialExpandedHifz,
      ),
    );
  }

  @override
  ConsumerState<AyahAudioQuickSheet> createState() =>
      _AyahAudioQuickSheetState();
}

class _AyahAudioQuickSheetState extends ConsumerState<AyahAudioQuickSheet> {
  _AudioScope _scope = _AudioScope.fullSurah;
  late _AudioTab _activeTab = widget.initialExpandedHifz
      ? _AudioTab.repeat
      : _AudioTab.listen;
  _InlineAudioPanel _openPanel = _InlineAudioPanel.none;

  late int _fromAyah;
  late int _toAyah;
  RepeatOption _repeatOption = RepeatOption.off;
  int _ayahRepeat = 1;
  int _rangeRepeat = 1;
  double _speed = 1.0;
  int _sleepTimerMinutes = 0;

  @override
  void initState() {
    super.initState();
    _fromAyah = widget.ayah.ayah;
    _toAyah = widget.surah.ayahCount;
    _scope = widget.initialExpandedHifz
        ? _AudioScope.customRange
        : _AudioScope.toEndOfSurah;
    final audio = ref.read(quranAudioControllerProvider);
    _speed = audio.speed;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(audioDownloadControllerProvider.notifier)
          .ensureReciterScanned(audio.reciterId);
    });
  }

  void _syncRepeatOptionFromCount(int count) {
    _rangeRepeat = count;
    _repeatOption = switch (count) {
      1 => RepeatOption.off,
      2 => RepeatOption.times2,
      3 => RepeatOption.times3,
      5 => RepeatOption.times5,
      10 => RepeatOption.times10,
      _ => RepeatOption.off,
    };
  }

  void _cycleRepeat() {
    setState(() {
      _repeatOption = switch (_repeatOption) {
        RepeatOption.off => RepeatOption.times2,
        RepeatOption.times2 => RepeatOption.times3,
        RepeatOption.times3 => RepeatOption.times5,
        RepeatOption.times5 => RepeatOption.infinite,
        _ => RepeatOption.off,
      };
      if (_repeatOption == RepeatOption.infinite) {
        _rangeRepeat = 1;
      } else {
        _rangeRepeat = _repeatOption.multiplier ?? 1;
      }
    });
  }

  String _repeatShortLabel() => switch (_repeatOption) {
    RepeatOption.off => 'بلا تكرار',
    RepeatOption.times2 => '×${toArabicDigits(2)}',
    RepeatOption.times3 => '×${toArabicDigits(3)}',
    RepeatOption.times5 => '×${toArabicDigits(5)}',
    RepeatOption.times10 => '×${toArabicDigits(10)}',
    RepeatOption.infinite => 'مستمر ∞',
  };

  void _showReciterSearchPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ReciterSearchSheet(),
    );
  }

  void _pickFromAyah() {
    _AyahPickerSheet.show(
      context,
      title: '${sanitizeSurahNameForDisplay(widget.surah.nameAr)} — من الآية',
      ayahCount: widget.surah.ayahCount,
      selected: _fromAyah,
      onSelected: (a) => setState(() {
        _fromAyah = a;
        if (_toAyah < a) _toAyah = a;
      }),
    );
  }

  void _pickToAyah() {
    _AyahPickerSheet.show(
      context,
      title: '${sanitizeSurahNameForDisplay(widget.surah.nameAr)} — إلى الآية',
      ayahCount: widget.surah.ayahCount,
      selected: _toAyah,
      onSelected: (a) => setState(() {
        _toAyah = a;
        if (_fromAyah > a) _fromAyah = a;
      }),
    );
  }

  void _applyScope(_AudioScope scope, int pageLastAyah) {
    final total = widget.surah.ayahCount;
    setState(() {
      _scope = scope;
      switch (scope) {
        case _AudioScope.ayah:
          _fromAyah = widget.ayah.ayah;
          _toAyah = widget.ayah.ayah;
        case _AudioScope.toEndOfPage:
          _fromAyah = widget.ayah.ayah;
          _toAyah = pageLastAyah >= widget.ayah.ayah ? pageLastAyah : total;
        case _AudioScope.toEndOfSurah:
          _fromAyah = widget.ayah.ayah;
          _toAyah = total;
        case _AudioScope.fullSurah:
          _fromAyah = 1;
          _toAyah = total;
        case _AudioScope.customRange:
          if (_fromAyah == 1 && _toAyah == total) {
            _fromAyah = widget.ayah.ayah;
          }
      }
    });
  }

  void _startPlayback(bool canUseRange) {
    final ctrl = ref.read(quranAudioControllerProvider.notifier);
    ctrl.setSpeed(_speed);

    if (_sleepTimerMinutes > 0) {
      ctrl.setSleepTimer(Duration(minutes: _sleepTimerMinutes));
    }

    final forceRange = _activeTab == _AudioTab.repeat && canUseRange;
    final from = !canUseRange
        ? 1
        : (forceRange || _scope != _AudioScope.fullSurah
            ? (_fromAyah <= _toAyah ? _fromAyah : _toAyah)
            : 1);
    final to = !canUseRange
        ? widget.surah.ayahCount
        : (forceRange || _scope != _AudioScope.fullSurah
            ? (_fromAyah <= _toAyah ? _toAyah : _fromAyah)
            : widget.surah.ayahCount);

    if (_repeatOption == RepeatOption.infinite) {
      ctrl.setRepeat(RepeatOption.infinite);
      ctrl.playRange(
        surahId: widget.surah.id,
        fromAyah: from,
        toAyah: to,
        ayahRepeat: canUseRange ? _ayahRepeat : 1,
      );
    } else {
      final effectiveRangeRepeat =
          _rangeRepeat > 1 ? _rangeRepeat : (_repeatOption.multiplier ?? 1);
      ctrl.setRepeat(RepeatOption.off);
      ctrl.playRange(
        surahId: widget.surah.id,
        fromAyah: from,
        toAyah: to,
        rangeRepeat: effectiveRangeRepeat,
        ayahRepeat: canUseRange ? _ayahRepeat : 1,
      );
    }
    Navigator.of(context).pop();
  }

  String _playButtonLabel(bool canUseRange) {
    if (!canUseRange) {
      return 'تشغيل ${sanitizeSurahNameForDisplay(widget.surah.nameAr)}';
    }
    if (_activeTab == _AudioTab.repeat) {
      return _fromAyah == _toAyah
          ? 'تكرار الآية ${toArabicDigits(_fromAyah)} (${toArabicDigits(_ayahRepeat)}×)'
          : 'تكرار المقطع (${toArabicDigits(_fromAyah)}–${toArabicDigits(_toAyah)})';
    }
    if (_scope == _AudioScope.fullSurah) {
      return 'تشغيل ${sanitizeSurahNameForDisplay(widget.surah.nameAr)}';
    }
    if (_fromAyah == _toAyah) {
      return 'تشغيل الآية ${toArabicDigits(_fromAyah)}';
    }
    if (_scope == _AudioScope.toEndOfPage) {
      return 'تشغيل لنهاية الصفحة (${toArabicDigits(_fromAyah)}–${toArabicDigits(_toAyah)})';
    }
    if (_scope == _AudioScope.toEndOfSurah) {
      return 'تشغيل من الآية ${toArabicDigits(_fromAyah)} لنهاية السورة';
    }
    return 'تشغيل المقطع (${toArabicDigits(_fromAyah)}–${toArabicDigits(_toAyah)})';
  }

  @override
  Widget build(BuildContext context) {
    final audio = ref.watch(quranAudioControllerProvider);
    final dlState = ref.watch(audioDownloadControllerProvider);
    final reciter = reciterById(audio.reciterId);
    final canUseRange = supportsAyahRange(reciter);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    final goldTint = isDark ? AppColors.goldOnDark : AppColors.goldDeep;
    final totalAyahs = widget.surah.ayahCount;

    final pageAyahs = ref.watch(pageAyahsProvider(widget.ayah.page)).value;
    final pageLastAyah = pageAyahs
            ?.where((a) => a.surah == widget.surah.id)
            .lastOrNull
            ?.ayah ??
        widget.ayah.ayah;
    final hasPageOption =
        pageLastAyah > widget.ayah.ayah && pageLastAyah < totalAyahs;

    final isPlayingThisSurah =
        audio.isActive && audio.isPlaying && audio.currentSurah == widget.surah.id;

    final surahTask = dlState.progressFor(reciter.id, widget.surah.id);
    final isDownloadingThisSurah =
        dlState.isDownloadingSurah(reciter.id, widget.surah.id);
    final isDownloadingThisReciter =
        dlState.activeDownloadsForReciter(reciter.id).isNotEmpty ||
        (dlState.isBulkRunning && dlState.activeReciterId == reciter.id);
    final isSurahOffline =
        dlState.isSurahDownloaded(reciter.id, widget.surah.id);

    ref.listen(audioDownloadControllerProvider.select((s) => s.errorSeq), (
      prev,
      next,
    ) {
      final err = ref.read(audioDownloadControllerProvider).errorMessage;
      if (err != null && err.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(err),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    });
    ref.listen(audioDownloadControllerProvider.select((s) => s.noticeSeq), (
      prev,
      next,
    ) {
      final msg = ref.read(audioDownloadControllerProvider).noticeMessage;
      if (msg != null && msg.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    });

    final sheetBg = isDark ? const Color(0xFF151C1A) : const Color(0xFFFCF9F3);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          0,
          10,
          MediaQuery.of(context).viewInsets.bottom + 8,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: AppColors.gold.withValues(alpha: isDark ? 0.24 : 0.30),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.14),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 3.5,
                    decoration: BoxDecoration(
                      color: onSurface.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // ١. الترويسة النظيفة
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'الاستماع للتلاوة',
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (isPlayingThisSurah) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.graphic_eq_rounded,
                                        size: 12,
                                        color: accent,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        'قيد التشغيل',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: accent,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${sanitizeSurahNameForDisplay(widget.surah.nameAr)} · آية ${toArabicDigits(widget.ayah.ayah)} من ${toArabicDigits(totalAyahs)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: goldTint,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'التنزيلات بدون إنترنت',
                      icon: Icon(
                        Icons.download_for_offline_outlined,
                        size: 21,
                        color: onSurface.withValues(alpha: 0.7),
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const AudioDownloadsScreen(),
                          ),
                        );
                      },
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      icon: const Icon(Icons.close_rounded, size: 21),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // ٢. بطاقة القارئ الموحّدة مع الأسلوب وحالة التنزيل الحية
                Material(
                  color: isDark
                      ? const Color(0xFF1B2522)
                      : const Color(0xFFF3EEE3),
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: _showReciterSearchPicker,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: AppColors.gold.withValues(
                            alpha: isDark ? 0.25 : 0.34,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          ReciterAvatar(reciter: reciter, radius: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _cleanReciterName(reciter),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: onSurface,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    _TinyMetaTag(
                                      label: _reciterStyleLabel(reciter),
                                      color: goldTint,
                                    ),
                                    if (isDownloadingThisSurah)
                                      _TinyMetaTag(
                                        label: surahTask?.label ??
                                            dlState.currentProgressLabel ??
                                            (dlState.currentSurahProgress != null
                                                ? 'جارٍ التنزيل ${toArabicDigits((dlState.currentSurahProgress! * 100).round())}٪'
                                                : 'جارٍ التنزيل…'),
                                        color: accent,
                                      )
                                    else if (isDownloadingThisReciter)
                                      _TinyMetaTag(
                                        label: dlState.currentSurahProgress != null
                                            ? 'جارٍ التنزيل ${toArabicDigits((dlState.currentSurahProgress! * 100).round())}٪'
                                            : 'جارٍ التنزيل…',
                                        color: accent,
                                      )
                                    else if (isSurahOffline)
                                      _TinyMetaTag(
                                        label: 'متوفرة محلياً',
                                        color: AppColors.teal,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: isSurahOffline
                                ? 'متوفرة محلياً'
                                : (isDownloadingThisSurah
                                    ? 'إلغاء التنزيل'
                                    : 'تنزيل السورة للاستماع بلا إنترنت'),
                            visualDensity: VisualDensity.compact,
                            icon: isDownloadingThisSurah
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      value: surahTask?.progress ??
                                          dlState.currentSurahProgress,
                                      strokeWidth: 2,
                                      color: accent,
                                    ),
                                  )
                                : Icon(
                                    isSurahOffline
                                        ? Icons.offline_pin_rounded
                                        : Icons.download_rounded,
                                    size: 20,
                                    color: isSurahOffline
                                        ? AppColors.teal
                                        : accent,
                                  ),
                            onPressed: isSurahOffline
                                ? null
                                : (isDownloadingThisSurah
                                    ? () => ref
                                        .read(
                                          audioDownloadControllerProvider
                                              .notifier,
                                        )
                                        .cancelSurah(
                                          reciter.id,
                                          widget.surah.id,
                                        )
                                    : () => ref
                                        .read(
                                          audioDownloadControllerProvider
                                              .notifier,
                                        )
                                        .downloadSurah(
                                          widget.surah.id,
                                          targetReciterId: reciter.id,
                                        )),
                          ),
                          const SizedBox(width: 2),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'تغيير',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: accent,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 15,
                                  color: accent,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // ٣. مبدّل الخانتَين الواضحَين: «استماع» | «تكرار وحفظ»
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: onSurface.withValues(alpha: isDark ? 0.08 : 0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: isDark ? 0.2 : 0.24),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ScopePill(
                          label: 'استماع',
                          selected: _activeTab == _AudioTab.listen,
                          accent: accent,
                          onTap: () => setState(() => _activeTab = _AudioTab.listen),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _ScopePill(
                          label: 'تكرار وحفظ',
                          selected: _activeTab == _AudioTab.repeat,
                          accent: accent,
                          onTap: () => setState(() {
                            _activeTab = _AudioTab.repeat;
                            if (_scope == _AudioScope.fullSurah && canUseRange) {
                              _scope = _AudioScope.customRange;
                            }
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // ٤. محتوى الخانة المختارة (نطاق وتكرار واضحان لكل القرّاء الذين يملكون توقيت آيات بما فيهم خالد الجليل)
                if (!canUseRange)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: onSurface.withValues(alpha: isDark ? 0.05 : 0.04),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: goldTint,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'هذا القارئ متاح كملف سورة كاملة دون توقيت آيات بعد — لتحديد نطاق من–إلى اختر خالد الجليل أو أي قارئ مرتّل أو بتوقيت.',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.35,
                              color: onSurface.withValues(alpha: 0.78),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (_activeTab == _AudioTab.listen) ...[
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: onSurface.withValues(alpha: isDark ? 0.07 : 0.05),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _ScopePill(
                            label: 'الآية',
                            selected: _scope == _AudioScope.ayah,
                            accent: accent,
                            onTap: () =>
                                _applyScope(_AudioScope.ayah, pageLastAyah),
                          ),
                        ),
                        if (hasPageOption)
                          Expanded(
                            child: _ScopePill(
                              label: 'صفحة',
                              selected: _scope == _AudioScope.toEndOfPage,
                              accent: accent,
                              onTap: () => _applyScope(
                                _AudioScope.toEndOfPage,
                                pageLastAyah,
                              ),
                            ),
                          ),
                        Expanded(
                          child: _ScopePill(
                            label: 'السورة',
                            selected: _scope == _AudioScope.fullSurah ||
                                _scope == _AudioScope.toEndOfSurah,
                            accent: accent,
                            onTap: () => _applyScope(
                              _AudioScope.fullSurah,
                              pageLastAyah,
                            ),
                          ),
                        ),
                        Expanded(
                          child: _ScopePill(
                            label: 'من–إلى',
                            selected: _scope == _AudioScope.customRange,
                            accent: accent,
                            onTap: () => _applyScope(
                              _AudioScope.customRange,
                              pageLastAyah,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    child: _scope == _AudioScope.customRange
                        ? Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: onSurface.withValues(
                                  alpha: isDark ? 0.045 : 0.035,
                                ),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: onSurface.withValues(alpha: 0.08),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _AyahStepBox(
                                    label: 'من آية',
                                    value: _fromAyah,
                                    onDecrement: _fromAyah > 1
                                        ? () => setState(() => _fromAyah--)
                                        : null,
                                    onIncrement: _fromAyah < _toAyah
                                        ? () => setState(() => _fromAyah++)
                                        : null,
                                    onTap: _pickFromAyah,
                                    accent: accent,
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    child: Icon(
                                      Icons.arrow_back_rounded,
                                      size: 16,
                                      color: onSurface.withValues(alpha: 0.4),
                                    ),
                                  ),
                                  _AyahStepBox(
                                    label: 'إلى آية',
                                    value: _toAyah,
                                    onDecrement: _toAyah > _fromAyah
                                        ? () => setState(() => _toAyah--)
                                        : null,
                                    onIncrement: _toAyah < totalAyahs
                                        ? () => setState(() => _toAyah++)
                                        : null,
                                    onTap: _pickToAyah,
                                    accent: accent,
                                  ),
                                ],
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ] else ...[
                  // تبويب «تكرار وحفظ»: نطاق من–إلى وتكرار الآية والمقطع ظاهرَان دائماً
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: onSurface.withValues(
                        alpha: isDark ? 0.045 : 0.035,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: onSurface.withValues(alpha: 0.09),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _AyahStepBox(
                              label: 'من آية',
                              value: _fromAyah,
                              onDecrement: _fromAyah > 1
                                  ? () => setState(() => _fromAyah--)
                                  : null,
                              onIncrement: _fromAyah < _toAyah
                                  ? () => setState(() => _fromAyah++)
                                  : null,
                              onTap: _pickFromAyah,
                              accent: accent,
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Icon(
                                Icons.arrow_back_rounded,
                                size: 16,
                                color: onSurface.withValues(alpha: 0.4),
                              ),
                            ),
                            _AyahStepBox(
                              label: 'إلى آية',
                              value: _toAyah,
                              onDecrement: _toAyah > _fromAyah
                                  ? () => setState(() => _toAyah--)
                                  : null,
                              onIncrement: _toAyah < totalAyahs
                                  ? () => setState(() => _toAyah++)
                                  : null,
                              onTap: _pickToAyah,
                              accent: accent,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Divider(
                          height: 1,
                          color: onSurface.withValues(alpha: 0.08),
                        ),
                        const SizedBox(height: 6),
                        _InlineStepperRow(
                          label: 'تكرار كل آية',
                          value: _ayahRepeat,
                          accent: accent,
                          onChanged: (v) => setState(() => _ayahRepeat = v),
                        ),
                        const SizedBox(height: 4),
                        _InlineStepperRow(
                          label: 'تكرار المقطع كاملاً',
                          value: _rangeRepeat,
                          accent: accent,
                          onChanged: (v) =>
                              setState(() => _syncRepeatOptionFromCount(v)),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _MiniOptionChip(
                                label: 'تلقين ٣×',
                                selected: _ayahRepeat == 3 &&
                                    _rangeRepeat == 1 &&
                                    _repeatOption != RepeatOption.infinite,
                                accent: accent,
                                onTap: () => setState(() {
                                  _ayahRepeat = 3;
                                  _rangeRepeat = 1;
                                  _repeatOption = RepeatOption.off;
                                }),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: _MiniOptionChip(
                                label: 'تثبيت ٥×',
                                selected: _ayahRepeat == 1 && _rangeRepeat == 5,
                                accent: accent,
                                onTap: () => setState(() {
                                  _ayahRepeat = 1;
                                  _syncRepeatOptionFromCount(5);
                                }),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: _MiniOptionChip(
                                label: 'مستمر ∞',
                                selected: _repeatOption == RepeatOption.infinite,
                                accent: accent,
                                onTap: () => setState(() {
                                  _repeatOption = RepeatOption.infinite;
                                  _rangeRepeat = 1;
                                }),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                // ٥. زر التشغيل الرئيسي البارز
                Row(
                  children: [
                    if (isPlayingThisSurah) ...[
                      IconButton.filledTonal(
                        style: IconButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          backgroundColor: accent.withValues(alpha: 0.14),
                          foregroundColor: accent,
                        ),
                        tooltip: 'إيقاف مؤقت',
                        icon: const Icon(Icons.pause_rounded, size: 22),
                        onPressed: () {
                          ref
                              .read(quranAudioControllerProvider.notifier)
                              .pause();
                          Navigator.of(context).pop();
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: isDark
                              ? AppColors.bgDark
                              : Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          padding: const EdgeInsets.symmetric(
                            vertical: 14,
                            horizontal: 14,
                          ),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.play_arrow_rounded, size: 23),
                        label: Text(
                          _playButtonLabel(canUseRange),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        onPressed: () => _startPlayback(canUseRange),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // ٦. شريط أدوات ثانوي رشيق (تكرار سريع · سرعة · مؤقّت النوم)
                Row(
                  children: [
                    Expanded(
                      child: _DockControlPill(
                        icon: _repeatOption == RepeatOption.infinite
                            ? Icons.all_inclusive_rounded
                            : Icons.repeat_rounded,
                        label: _repeatOption != RepeatOption.off ||
                                _ayahRepeat > 1 ||
                                _rangeRepeat > 1
                            ? 'تكرار: ${_repeatShortLabel()}'
                            : 'تكرار',
                        active: _repeatOption != RepeatOption.off ||
                            _ayahRepeat > 1 ||
                            _rangeRepeat > 1 ||
                            _activeTab == _AudioTab.repeat,
                        accent: accent,
                        goldTint: goldTint,
                        onTap: !canUseRange
                            ? _cycleRepeat
                            : () => setState(() {
                                  _activeTab = _AudioTab.repeat;
                                  if (_scope == _AudioScope.fullSurah) {
                                    _scope = _AudioScope.customRange;
                                  }
                                }),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _DockControlPill(
                        icon: Icons.speed_rounded,
                        label: 'سرعة $_speed×',
                        active:
                            (_speed - 1.0).abs() > 0.01 ||
                            _openPanel == _InlineAudioPanel.speed,
                        accent: accent,
                        goldTint: goldTint,
                        onTap: () => setState(() {
                          _openPanel = _openPanel == _InlineAudioPanel.speed
                              ? _InlineAudioPanel.none
                              : _InlineAudioPanel.speed;
                        }),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _DockControlPill(
                        icon: Icons.bedtime_outlined,
                        label: _sleepTimerMinutes == 0
                            ? 'النوم'
                            : '${toArabicDigits(_sleepTimerMinutes)} د',
                        active:
                            _sleepTimerMinutes > 0 ||
                            _openPanel == _InlineAudioPanel.sleep,
                        accent: accent,
                        goldTint: goldTint,
                        onTap: () => setState(() {
                          _openPanel = _openPanel == _InlineAudioPanel.sleep
                              ? _InlineAudioPanel.none
                              : _InlineAudioPanel.sleep;
                        }),
                      ),
                    ),
                  ],
                ),

                // لوحة فرعية مدمجة (سرعة / مؤقّت النوم فقط)
                AnimatedSize(
                  duration: const Duration(milliseconds: 190),
                  curve: Curves.easeOutCubic,
                  child: switch (_openPanel) {
                    _InlineAudioPanel.speed => Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                          children: [
                            for (final s in [0.75, 1.0, 1.25, 1.5, 1.75])
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2.5,
                                  ),
                                  child: _MiniOptionChip(
                                    label: '$s×',
                                    selected: (_speed - s).abs() < 0.02,
                                    accent: accent,
                                    onTap: () {
                                      setState(() => _speed = s);
                                      ref
                                          .read(
                                            quranAudioControllerProvider
                                                .notifier,
                                          )
                                          .setSpeed(s);
                                    },
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    _InlineAudioPanel.sleep => Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                          children: [
                            for (final m in [0, 15, 30, 45, 60])
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2.5,
                                  ),
                                  child: _MiniOptionChip(
                                    label: m == 0
                                        ? 'إيقاف'
                                        : '${toArabicDigits(m)} د',
                                    selected: _sleepTimerMinutes == m,
                                    accent: accent,
                                    onTap: () => setState(
                                      () => _sleepTimerMinutes = m,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    _InlineAudioPanel.none => const SizedBox.shrink(),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// غلاف متوافق يفتح نفس النافذة الموحّدة مع فتح قسم التلقين والحفظ.
class DetailedAudioRangeSheet extends StatelessWidget {
  const DetailedAudioRangeSheet({
    super.key,
    required this.initialSurah,
    required this.initialAyah,
  });

  final Surah initialSurah;
  final Ayah initialAyah;

  static Future<void> show(
    BuildContext context, {
    required Surah initialSurah,
    required Ayah initialAyah,
  }) {
    return AyahAudioQuickSheet.show(
      context,
      ayah: initialAyah,
      surah: initialSurah,
      initialExpandedHifz: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AyahAudioQuickSheet(
      ayah: initialAyah,
      surah: initialSurah,
      initialExpandedHifz: true,
    );
  }
}

class _TinyMetaTag extends StatelessWidget {
  const _TinyMetaTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _ScopePill extends StatelessWidget {
  const _ScopePill({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? accent.withValues(alpha: 0.24) : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          boxShadow: selected && !isDark
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 5,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected
                ? accent
                : Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.72),
          ),
        ),
      ),
    );
  }
}

class _DockControlPill extends StatelessWidget {
  const _DockControlPill({
    required this.icon,
    required this.label,
    required this.active,
    required this.accent,
    required this.goldTint,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final Color accent;
  final Color goldTint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Material(
      color: active
          ? goldTint.withValues(alpha: isDark ? 0.16 : 0.12)
          : onSurface.withValues(alpha: isDark ? 0.055 : 0.04),
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: active
                  ? goldTint.withValues(alpha: 0.45)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? goldTint : onSurface.withValues(alpha: 0.72),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    color: active ? goldTint : onSurface.withValues(alpha: 0.8),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniOptionChip extends StatelessWidget {
  const _MiniOptionChip({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? accent
              : onSurface.withValues(alpha: isDark ? 0.06 : 0.045),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: selected
                ? (isDark ? AppColors.bgDark : Colors.white)
                : onSurface.withValues(alpha: 0.8),
          ),
        ),
      ),
    );
  }
}

class _InlineStepperRow extends StatelessWidget {
  const _InlineStepperRow({
    required this.label,
    required this.value,
    required this.accent,
    required this.onChanged,
  });

  final String label;
  final int value;
  final Color accent;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: onSurface.withValues(alpha: 0.85),
            ),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'إنقاص',
          icon: const Icon(Icons.remove_circle_outline_rounded, size: 21),
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 34,
          child: Text(
            '×${toArabicDigits(value)}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'زيادة',
          icon: const Icon(Icons.add_circle_outline_rounded, size: 21),
          onPressed: value < 15 ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}

class _AyahStepBox extends StatelessWidget {
  const _AyahStepBox({
    required this.label,
    required this.value,
    required this.onDecrement,
    required this.onIncrement,
    required this.onTap,
    required this.accent,
  });

  final String label;
  final int value;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;
  final VoidCallback onTap;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: onSurface.withValues(alpha: 0.6),
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1C2623) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.gold.withValues(alpha: isDark ? 0.28 : 0.38),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: const Icon(Icons.remove_rounded, size: 16),
                onPressed: onDecrement,
              ),
              InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  constraints: const BoxConstraints(minWidth: 42),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    toArabicDigits(value),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: const Icon(Icons.add_rounded, size: 16),
                onPressed: onIncrement,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// نافذة البحث عن القارئ مع فلاتر الأسلوب (الكل / مرتّل / مجوّد / معلّم / سورة كاملة)
/// وحالة التنزيل الحية.
class _ReciterSearchSheet extends ConsumerStatefulWidget {
  const _ReciterSearchSheet();

  @override
  ConsumerState<_ReciterSearchSheet> createState() =>
      _ReciterSearchSheetState();
}

class _ReciterSearchSheetState extends ConsumerState<_ReciterSearchSheet> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  _ReciterFilter _filter = _ReciterFilter.all;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final audio = ref.watch(quranAudioControllerProvider);
    final dlState = ref.watch(audioDownloadControllerProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    final goldTint = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    final filtered = kReciters.where((r) {
      final matchesFilter = _matchesReciterFilter(r, _filter);
      final q = _query.trim().toLowerCase();
      final matchesQuery = q.isEmpty || r.nameAr.toLowerCase().contains(q);
      return matchesFilter && matchesQuery;
    }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF151C1A) : const Color(0xFFFCF9F3),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        children: [
          Container(
            width: 36,
            height: 3.5,
            decoration: BoxDecoration(
              color: onSurface.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                tooltip: 'إغلاق',
                icon: const Icon(Icons.close_rounded, size: 21),
                onPressed: () => Navigator.of(context).pop(),
              ),
              const Expanded(
                child: Text(
                  'اختيار القارئ',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: 'إدارة التنزيلات',
                icon: Icon(
                  Icons.download_for_offline_outlined,
                  size: 21,
                  color: accent,
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AudioDownloadsScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _searchCtrl,
            onChanged: (q) => setState(() => _query = q),
            decoration: InputDecoration(
              hintText: 'ابحث باسم القارئ…',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              isDense: true,
              filled: true,
              fillColor: onSurface.withValues(alpha: isDark ? 0.06 : 0.045),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final item in [
                  (_ReciterFilter.all, 'الكل'),
                  (_ReciterFilter.murattal, 'مرتّل'),
                  (_ReciterFilter.mujawwad, 'مجوّد'),
                  (_ReciterFilter.muallim, 'معلّم'),
                  (_ReciterFilter.fullSurah, 'سورة كاملة'),
                ])
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(99),
                      onTap: () => setState(() => _filter = item.$1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _filter == item.$1
                              ? accent
                              : onSurface.withValues(
                                  alpha: isDark ? 0.08 : 0.055,
                                ),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          item.$2,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: _filter == item.$1
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: _filter == item.$1
                                ? (isDark ? AppColors.bgDark : Colors.white)
                                : onSurface.withValues(alpha: 0.78),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'لا يوجد قارئ مطابق للبحث',
                      style: TextStyle(
                        color: onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      indent: 64,
                      color: onSurface.withValues(alpha: 0.07),
                    ),
                    itemBuilder: (context, index) {
                      final r = filtered[index];
                      final isSelected = r.id == audio.reciterId;
                      final reciterTasks = dlState.activeDownloadsForReciter(r.id);
                      final isDlActive =
                          reciterTasks.isNotEmpty ||
                          (dlState.isBulkRunning && dlState.activeReciterId == r.id);

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        leading: ReciterAvatar(reciter: r, radius: 20),
                        title: Text(
                          _cleanReciterName(r),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: isSelected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: isSelected ? accent : onSurface,
                          ),
                        ),
                        subtitle: Row(
                          children: [
                            Text(
                              _reciterStyleLabel(r),
                              style: TextStyle(
                                fontSize: 11,
                                color: goldTint,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (isDlActive) ...[
                              const SizedBox(width: 8),
                              Text(
                                dlState.currentSurahProgress != null
                                    ? 'جارٍ التنزيل ${toArabicDigits((dlState.currentSurahProgress! * 100).round())}٪'
                                    : 'جارٍ التنزيل…',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: accent,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ),
                        trailing: Icon(
                          isSelected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_off_rounded,
                          color: isSelected
                              ? accent
                              : onSurface.withValues(alpha: 0.25),
                          size: 22,
                        ),
                        onTap: () {
                          ref
                              .read(quranAudioControllerProvider.notifier)
                              .setReciter(r.id);
                          ref
                              .read(audioDownloadControllerProvider.notifier)
                              .ensureReciterScanned(r.id);
                          Navigator.of(context).pop();
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// شبكة أرقام الآيات لاختيار نقطة البداية/النهاية بهوية هُمَام الدافئة.
class _AyahPickerSheet extends StatefulWidget {
  const _AyahPickerSheet({
    required this.title,
    required this.ayahCount,
    required this.selected,
    required this.onSelected,
  });

  final String title;
  final int ayahCount;
  final int selected;
  final ValueChanged<int> onSelected;

  static Future<void> show(
    BuildContext context, {
    required String title,
    required int ayahCount,
    required int selected,
    required ValueChanged<int> onSelected,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _AyahPickerSheet(
        title: title,
        ayahCount: ayahCount,
        selected: selected,
        onSelected: onSelected,
      ),
    );
  }

  @override
  State<_AyahPickerSheet> createState() => _AyahPickerSheetState();
}

class _AyahPickerSheetState extends State<_AyahPickerSheet> {
  String _search = '';
  late final ScrollController _controller;

  @override
  void initState() {
    super.initState();
    const columns = 4;
    const cellHeight = 64.0;
    const spacing = 10.0;
    final totalRowHeight = cellHeight + spacing;
    final rows = ((widget.ayahCount + columns - 1) ~/ columns).clamp(1, 100000);
    final initialRow =
        ((widget.selected - 1) ~/ columns).clamp(0, rows - 1).toDouble();
    _controller = ScrollController(
      initialScrollOffset:
          (totalRowHeight * initialRow - 60.0).clamp(0.0, double.maxFinite),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    final goldTint = isDark ? AppColors.goldOnDark : AppColors.goldDeep;
    const columns = 4;
    const cellHeight = 64.0;

    final filteredAyahs = List.generate(widget.ayahCount, (i) => i + 1)
        .where((ayah) {
          if (_search.trim().isEmpty) return true;
          return '$ayah'.contains(_search.trim());
        })
        .toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.76,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF151C1A) : const Color(0xFFFCF9F3),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: isDark ? 0.24 : 0.30),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 36,
            height: 3.5,
            decoration: BoxDecoration(
              color: onSurface.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'إغلاق',
                  icon: const Icon(Icons.close_rounded, size: 21),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        widget.title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                      Text(
                        '${toArabicDigits(widget.ayahCount)} آية · الحالية ${toArabicDigits(widget.selected)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: goldTint,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
          ),
          if (widget.ayahCount > 12) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                keyboardType: TextInputType.number,
                onChanged: (val) => setState(() => _search = val.trim()),
                decoration: InputDecoration(
                  hintText: 'ابحث برقم الآية…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                  filled: true,
                  fillColor: onSurface.withValues(alpha: isDark ? 0.06 : 0.045),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ] else
            const SizedBox(height: 8),
          Divider(height: 1, color: onSurface.withValues(alpha: 0.08)),
          Expanded(
            child: filteredAyahs.isEmpty
                ? Center(
                    child: Text(
                      'لا توجد آية مطابقة للرقم "$_search"',
                      style: TextStyle(
                        color: onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  )
                : GridView.builder(
                    controller: _controller,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          mainAxisExtent: cellHeight,
                        ),
                    itemCount: filteredAyahs.length,
                    itemBuilder: (context, index) {
                      final ayah = filteredAyahs[index];
                      final isSelected = ayah == widget.selected;
                      return Material(
                        color: isSelected
                            ? accent
                            : (isDark
                                ? const Color(0xFF1D2623)
                                : const Color(0xFFF3EEE3)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                          side: BorderSide(
                            color: isSelected
                                ? AppColors.gold
                                : AppColors.gold.withValues(
                                    alpha: isDark ? 0.16 : 0.22,
                                  ),
                            width: isSelected ? 1.5 : 0.9,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(15),
                          onTap: () {
                            Navigator.of(context).pop();
                            widget.onSelected(ayah);
                          },
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                toArabicDigits(ayah),
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: isSelected
                                      ? (isDark
                                          ? AppColors.bgDark
                                          : Colors.white)
                                      : onSurface,
                                ),
                              ),
                              Text(
                                'آية',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: isSelected
                                      ? (isDark
                                          ? AppColors.bgDark
                                          : Colors.white)
                                          .withValues(alpha: 0.85)
                                      : onSurface.withValues(alpha: 0.52),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
