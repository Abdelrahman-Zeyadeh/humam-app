import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/quran/quran_database.dart';
import '../../../core/data/quran/quran_providers.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../audio_downloads_screen.dart';
import '../quran_audio_controller.dart';
import '../reciters.dart';
import 'reciter_avatar.dart';

/// نافذة خيارات التلاوة الذكية والمباشرة — تتيح تحديد نطاق الآيات وتشغيلها فوراً بلا تعقيد
class AyahAudioQuickSheet extends ConsumerStatefulWidget {
  const AyahAudioQuickSheet({
    super.key,
    required this.ayah,
    required this.surah,
  });

  final Ayah ayah;
  final Surah surah;

  static Future<void> show(BuildContext context, {required Ayah ayah, required Surah surah}) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => AyahAudioQuickSheet(ayah: ayah, surah: surah),
    );
  }

  @override
  ConsumerState<AyahAudioQuickSheet> createState() => _AyahAudioQuickSheetState();
}

class _AyahAudioQuickSheetState extends ConsumerState<AyahAudioQuickSheet> {
  late int _fromAyah;
  late int _toAyah;
  RepeatOption _repeatOption = RepeatOption.off;

  @override
  void initState() {
    super.initState();
    _fromAyah = widget.ayah.ayah;
    _toAyah = widget.surah.ayahCount;
  }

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
      title: '${widget.surah.nameAr} — من الآية',
      ayahCount: widget.surah.ayahCount,
      selected: _fromAyah,
      onSelected: (a) => setState(() {
        _fromAyah = a;
        if (_toAyah < a) {
          _toAyah = a;
        }
      }),
    );
  }

  void _pickToAyah() {
    _AyahPickerSheet.show(
      context,
      title: '${widget.surah.nameAr} — إلى الآية',
      ayahCount: widget.surah.ayahCount,
      selected: _toAyah,
      onSelected: (a) => setState(() {
        _toAyah = a;
        if (_fromAyah > a) {
          _fromAyah = a;
        }
      }),
    );
  }

  void _startPlayback() {
    Navigator.of(context).pop();
    final ctrl = ref.read(quranAudioControllerProvider.notifier);
    if (_repeatOption == RepeatOption.infinite) {
      ctrl.setRepeat(RepeatOption.infinite);
      ctrl.playRange(
        surahId: widget.surah.id,
        fromAyah: _fromAyah,
        toAyah: _toAyah,
      );
    } else {
      final mult = _repeatOption.multiplier ?? 1;
      ctrl.setRepeat(RepeatOption.off);
      ctrl.playRange(
        surahId: widget.surah.id,
        fromAyah: _fromAyah,
        toAyah: _toAyah,
        rangeRepeat: mult,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final audio = ref.watch(quranAudioControllerProvider);
    final reciter = reciterById(audio.reciterId);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    final totalAyahs = widget.surah.ayahCount;

    // الحصول على آخر آية بالصفحة الحالية للكبسولة السريعة
    final pageAyahs = ref.watch(pageAyahsProvider(widget.ayah.page)).value;
    final pageLastAyah = pageAyahs
            ?.where((a) => a.surah == widget.surah.id)
            .lastOrNull
            ?.ayah ??
        widget.ayah.ayah;

    final isSingleAyah = _fromAyah == _toAyah;
    final isToEndOfPage = _fromAyah == widget.ayah.ayah && _toAyah == pageLastAyah && pageLastAyah != totalAyahs;
    final isToEndOfSurah = _fromAyah == widget.ayah.ayah && _toAyah == totalAyahs;
    final isFullSurah = _fromAyah == 1 && _toAyah == totalAyahs;

    return Container(
      decoration: BoxDecoration(
        color: AppCard.surface(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // مقبض السحب العلوي
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // ترويسة النافذة
            Row(
              children: [
                IconButton(
                  tooltip: 'إغلاق',
                  icon: const Icon(Icons.close_rounded, size: 22),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'خيارات التلاوة والاستماع',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${widget.surah.nameAr} · آية ${widget.ayah.ayah} (صفحة ${widget.ayah.page})',
                        style: TextStyle(
                          fontSize: 12,
                          color: onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                // زر/بطاقة اختيار القارئ المباشر
                Material(
                  color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _showReciterSearchPicker,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ReciterAvatar(reciter: reciter, radius: 12),
                          const SizedBox(width: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 105),
                            child: Text(
                              reciter.nameAr,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                          ),
                          Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: accent),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // بطاقة تحديد نطاق الآيات
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: (isDark ? const Color(0xFF222C3A) : const Color(0xFFF8F5EF)),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.8),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.tune_rounded, size: 16, color: accent),
                      const SizedBox(width: 6),
                      Text(
                        'تحديد نطاق الآيات:',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'إجمالي آيات السورة: $totalAyahs',
                        style: TextStyle(
                          fontSize: 11,
                          color: onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // محددات من وإلى
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // حقل: من الآية
                      _AyahStepBox(
                        label: 'من الآية',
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
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Icon(
                          Icons.arrow_back_rounded,
                          size: 20,
                          color: onSurface.withValues(alpha: 0.35),
                        ),
                      ),
                      // حقل: إلى الآية
                      _AyahStepBox(
                        label: 'إلى الآية',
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
                  if (totalAyahs > 1)
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        activeTrackColor: accent,
                        inactiveTrackColor: accent.withValues(alpha: 0.18),
                        thumbColor: accent,
                        rangeThumbShape: const RoundRangeSliderThumbShape(
                          enabledThumbRadius: 7,
                        ),
                      ),
                      child: RangeSlider(
                        values: RangeValues(
                          _fromAyah.toDouble().clamp(1, totalAyahs.toDouble()),
                          _toAyah.toDouble().clamp(1, totalAyahs.toDouble()),
                        ),
                        min: 1,
                        max: totalAyahs.toDouble(),
                        divisions: totalAyahs - 1,
                        labels: RangeLabels(
                          'آية ${toArabicDigits(_fromAyah)}',
                          'آية ${toArabicDigits(_toAyah)}',
                        ),
                        onChanged: (values) {
                          setState(() {
                            _fromAyah = values.start.round();
                            _toAyah = values.end.round();
                            if (_toAyah < _fromAyah) _toAyah = _fromAyah;
                          });
                        },
                      ),
                    ),
                  const SizedBox(height: 6),

                  // كبسولات النطاق السريع
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      _QuickRangeChip(
                        label: 'هذه الآية فقط (${widget.ayah.ayah})',
                        selected: isSingleAyah && _fromAyah == widget.ayah.ayah,
                        onTap: () => setState(() {
                          _fromAyah = widget.ayah.ayah;
                          _toAyah = widget.ayah.ayah;
                        }),
                      ),
                      if (pageLastAyah > widget.ayah.ayah && pageLastAyah < totalAyahs)
                        _QuickRangeChip(
                          label: 'لنهاية الصفحة ($pageLastAyah)',
                          selected: isToEndOfPage,
                          onTap: () => setState(() {
                            _fromAyah = widget.ayah.ayah;
                            _toAyah = pageLastAyah;
                          }),
                        ),
                      _QuickRangeChip(
                        label: 'لنهاية السورة ($totalAyahs)',
                        selected: isToEndOfSurah,
                        onTap: () => setState(() {
                          _fromAyah = widget.ayah.ayah;
                          _toAyah = totalAyahs;
                        }),
                      ),
                      _QuickRangeChip(
                        label: 'كامل السورة (1-$totalAyahs)',
                        selected: isFullSurah,
                        onTap: () => setState(() {
                          _fromAyah = 1;
                          _toAyah = totalAyahs;
                        }),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // صف خيارات التكرار
            Row(
              children: [
                Icon(Icons.repeat_rounded, size: 16, color: onSurface.withValues(alpha: 0.6)),
                const SizedBox(width: 6),
                Text(
                  'التكرار:',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: onSurface.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        RepeatOption.off,
                        RepeatOption.times2,
                        RepeatOption.times3,
                        RepeatOption.infinite,
                      ].map((opt) {
                        final isSel = _repeatOption == opt;
                        final label = switch (opt) {
                          RepeatOption.off => 'مرة واحدة',
                          RepeatOption.times2 => 'مرتان',
                          RepeatOption.times3 => '٣ مرات',
                          RepeatOption.infinite => 'مستمر ∞',
                          _ => opt.labelAr,
                        };
                        return Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() => _repeatOption = opt),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: isSel
                                    ? accent.withValues(alpha: 0.18)
                                    : (isDark ? Colors.white : Colors.black).withValues(alpha: 0.04),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isSel ? accent : Colors.transparent,
                                  width: 1.2,
                                ),
                              ),
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                                  color: isSel ? accent : onSurface.withValues(alpha: 0.7),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // زر التشغيل المباشر والذكي
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: isDark ? const Color(0xFF2C3E35) : const Color(0xFF1B3D2F),
                foregroundColor: const Color(0xFFF6E7C9),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                elevation: 1,
              ),
              icon: const Icon(Icons.play_arrow_rounded, size: 24),
              label: Text(
                _fromAyah == _toAyah
                    ? 'بدء الاستماع للآية ($_fromAyah)'
                    : 'بدء الاستماع (الآيات $_fromAyah - $_toAyah)',
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
              onPressed: _startPlayback,
            ),
          ],
        ),
      ),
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
            color: isDark ? const Color(0xFF12251F) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: accent.withValues(alpha: 0.4),
              width: 1.2,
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
                  constraints: const BoxConstraints(minWidth: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  alignment: Alignment.center,
                  child: Text(
                    '$value',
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

class _QuickRangeChip extends StatelessWidget {
  const _QuickRangeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.22)
              : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04)),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? accent : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? accent : onSurface.withValues(alpha: 0.8),
          ),
        ),
      ),
    );
  }
}

/// نافذة خيارات التلاوة المتقدمة (تحديد المقطع، اختيار القارئ مع بحث، التكرار، السرعة)
class DetailedAudioRangeSheet extends ConsumerStatefulWidget {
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
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => DetailedAudioRangeSheet(
        initialSurah: initialSurah,
        initialAyah: initialAyah,
      ),
    );
  }

  @override
  ConsumerState<DetailedAudioRangeSheet> createState() => _DetailedAudioRangeSheetState();
}

class _DetailedAudioRangeSheetState extends ConsumerState<DetailedAudioRangeSheet> {
  late final int _surahId = widget.initialSurah.id;
  late int _fromAyah = widget.initialAyah.ayah;
  late int _toAyah = widget.initialSurah.ayahCount;
  late final TextEditingController _fromCtrl;
  late final TextEditingController _toCtrl;
  int _rangeRepeat = 1;
  int _ayahRepeat = 1;
  double _speed = 1.0;
  int _sleepTimerMinutes = 0;

  @override
  void initState() {
    super.initState();
    _fromCtrl = TextEditingController(text: '$_fromAyah');
    _toCtrl = TextEditingController(text: '$_toAyah');
    final audio = ref.read(quranAudioControllerProvider);
    _speed = audio.speed;
  }

  @override
  void dispose() {
    _fromCtrl.dispose();
    _toCtrl.dispose();
    super.dispose();
  }

  void _showReciterSearchPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ReciterSearchSheet(),
    );
  }

  void _pickFromAyah(Surah surah) {
    _AyahPickerSheet.show(
      context,
      title: '${surah.nameAr} — من الآية',
      ayahCount: surah.ayahCount,
      selected: _fromAyah,
      onSelected: (a) => setState(() {
        _fromAyah = a;
        _fromCtrl.text = '$a';
        if (_toAyah < a) {
          _toAyah = a;
          _toCtrl.text = '$a';
        }
      }),
    );
  }

  void _pickToAyah(Surah surah) {
    _AyahPickerSheet.show(
      context,
      title: '${surah.nameAr} — إلى الآية',
      ayahCount: surah.ayahCount,
      selected: _toAyah,
      onSelected: (a) => setState(() {
        _toAyah = a;
        _toCtrl.text = '$a';
        if (_fromAyah > a) {
          _fromAyah = a;
          _fromCtrl.text = '$a';
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final audio = ref.watch(quranAudioControllerProvider);
    final reciter = reciterById(audio.reciterId);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final surahsAsync = ref.watch(allSurahsProvider);
    final surahs = surahsAsync.value ?? const [];
    final currentSurah = surahs.where((s) => s.id == _surahId).firstOrNull ?? widget.initialSurah;

    return Container(
      decoration: BoxDecoration(
        color: AppCard.surface(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // رأس النافذة
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'إغلاق',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Text(
                    'حدد المقطع والخيارات',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 16),

              // قسم 1: حدد المقطع
              _SectionBox(
                title: 'حدد المقطع',
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _AyahInputField(
                            label: 'من الآية',
                            controller: _fromCtrl,
                            maxAyah: currentSurah.ayahCount,
                            onChanged: (val) {
                              setState(() {
                                _fromAyah = val;
                                if (_toAyah < val) {
                                  _toAyah = val;
                                  _toCtrl.text = '$val';
                                }
                              });
                            },
                            onOpenGrid: () => _pickFromAyah(currentSurah),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _AyahInputField(
                            label: 'إلى الآية',
                            controller: _toCtrl,
                            maxAyah: currentSurah.ayahCount,
                            onChanged: (val) {
                              setState(() {
                                _toAyah = val;
                                if (_fromAyah > val) {
                                  _fromAyah = val;
                                  _fromCtrl.text = '$val';
                                }
                              });
                            },
                            onOpenGrid: () => _pickToAyah(currentSurah),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              side: BorderSide(color: themeAccent(context).withValues(alpha: 0.4)),
                            ).copyWith(
                              side: WidgetStateProperty.all(BorderSide(color: themeAccent(context).withValues(alpha: 0.4))),
                            ),
                            icon: Icon(Icons.last_page_rounded, size: 16, color: themeAccent(context)),
                            label: Text(
                              'نهاية السورة (${currentSurah.ayahCount})',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: themeAccent(context)),
                            ),
                            onPressed: () {
                              setState(() {
                                _toAyah = currentSurah.ayahCount;
                                _toCtrl.text = '${currentSurah.ayahCount}';
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ).copyWith(
                              side: WidgetStateProperty.all(BorderSide(color: onSurface.withValues(alpha: 0.25))),
                            ),
                            icon: Icon(Icons.auto_stories_outlined, size: 16, color: onSurface.withValues(alpha: 0.7)),
                            label: Text(
                              'كامل السورة (1-${currentSurah.ayahCount})',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: onSurface.withValues(alpha: 0.8)),
                            ),
                            onPressed: () {
                              setState(() {
                                _fromAyah = 1;
                                _toAyah = currentSurah.ayahCount;
                                _fromCtrl.text = '1';
                                _toCtrl.text = '${currentSurah.ayahCount}';
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // قسم 2: اختر القارئ
              _SectionBox(
                title: 'اختر القارئ',
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: ReciterAvatar(reciter: reciter, radius: 20),
                      title: Text(
                        reciter.nameAr,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      subtitle: const Text('اضغط للبحث واختيار قارئ آخر', style: TextStyle(fontSize: 11)),
                      trailing: const Icon(Icons.search, size: 20),
                      onTap: _showReciterSearchPicker,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.download_for_offline_outlined, size: 20),
                      title: const Text('الذهاب لصفحة التحميل والتلاوات بدون إنترنت', style: TextStyle(fontSize: 12)),
                      trailing: const Icon(Icons.chevron_left, size: 18),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AudioDownloadsScreen()),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // قسم 3: خيارات التلاوة والتكرار
              _SectionBox(
                title: 'خيارات التلاوة',
                child: Column(
                  children: [
                    _CounterRow(
                      title: 'تكرار المقطع',
                      count: _rangeRepeat,
                      onChanged: (c) => setState(() => _rangeRepeat = c),
                    ),
                    const Divider(height: 12),
                    _CounterRow(
                      title: 'تكرار الآية',
                      count: _ayahRepeat,
                      onChanged: (c) => setState(() => _ayahRepeat = c),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // قسم 4: سرعة التلاوة
              _SectionBox(
                title: 'سرعة التلاوة',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [1.0, 1.25, 1.5, 1.75].map((s) {
                    final isSelected = (_speed - s).abs() < 0.05;
                    return ChoiceChip(
                      label: Text('${s}x', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      selected: isSelected,
                      selectedColor: themeAccent(context),
                      labelStyle: TextStyle(color: isSelected ? Colors.white : onSurface),
                      onSelected: (_) {
                        setState(() => _speed = s);
                        ref.read(quranAudioControllerProvider.notifier).setSpeed(s);
                      },
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 20),

              // قسم 5: مؤقت النوم
              _SectionBox(
                title: 'مؤقت النوم',
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [0, 15, 30, 45, 60].map((m) {
                      final isSelected = _sleepTimerMinutes == m;
                      final label = m == 0 ? 'بدون مؤقت' : '$m دقيقة';
                      return Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          avatar: m > 0
                              ? Icon(
                                  Icons.bedtime_outlined,
                                  size: 14,
                                  color: isSelected ? Colors.white : themeAccent(context),
                                )
                              : null,
                          label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          selected: isSelected,
                          selectedColor: themeAccent(context),
                          labelStyle: TextStyle(color: isSelected ? Colors.white : onSurface),
                          onSelected: (_) => setState(() => _sleepTimerMinutes = m),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // زر التشغيل الرئيسي
              AppPrimaryButton(
                icon: Icons.play_arrow_rounded,
                label: 'تشغيل التلاوة',
                onPressed: () {
                  Navigator.of(context).pop();
                  final from = _fromAyah <= _toAyah ? _fromAyah : _toAyah;
                  final to = _fromAyah <= _toAyah ? _toAyah : _fromAyah;
                  final ctrl = ref.read(quranAudioControllerProvider.notifier);
                  ctrl.playRange(
                    surahId: _surahId,
                    fromAyah: from,
                    toAyah: to,
                    rangeRepeat: _rangeRepeat,
                    ayahRepeat: _ayahRepeat,
                  );
                  if (_sleepTimerMinutes > 0) {
                    ctrl.setSleepTimer(Duration(minutes: _sleepTimerMinutes));
                  } else {
                    ctrl.cancelSleepTimer();
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionBox extends StatelessWidget {
  const _SectionBox({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: onSurface.withValues(alpha: 0.8),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.02),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.7),
            ),
          ),
          child: child,
        ),
      ],
    );
  }
}

class _CounterRow extends StatelessWidget {
  const _CounterRow({
    required this.title,
    required this.count,
    required this.onChanged,
  });

  final String title;
  final int count;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            IconButton.filledTonal(
              tooltip: 'زيادة',
              icon: const Icon(Icons.add, size: 16),
              onPressed: () => onChanged(count + 1),
              visualDensity: VisualDensity.compact,
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.line),
              ),
              child: Text('$count', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            IconButton.filledTonal(
              tooltip: 'إنقاص',
              icon: const Icon(Icons.remove, size: 16),
              onPressed: count > 1 ? () => onChanged(count - 1) : null,
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        Text(
          title,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: onSurface),
        ),
      ],
    );
  }
}





/// نافذة بحث واختيار القارئ السريعة
class _ReciterSearchSheet extends ConsumerStatefulWidget {
  const _ReciterSearchSheet();

  @override
  ConsumerState<_ReciterSearchSheet> createState() => _ReciterSearchSheetState();
}

class _ReciterSearchSheetState extends ConsumerState<_ReciterSearchSheet> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final audio = ref.watch(quranAudioControllerProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final filtered = kReciters
        .where((r) => r.nameAr.toLowerCase().contains(_query.toLowerCase().trim()))
        .toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF12251F) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'إغلاق',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
              const Expanded(
                child: Text(
                  'اختيار القارئ',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _searchCtrl,
            onChanged: (q) => setState(() => _query = q),
            decoration: InputDecoration(
              hintText: 'ابحث عن اسم القارئ (مثلاً: المنشاوي، الحصري...)...',
              prefixIcon: const Icon(Icons.search, size: 20),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView.separated(
              itemCount: filtered.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final r = filtered[index];
                final isSelected = r.id == audio.reciterId;

                return ListTile(
                  leading: ReciterAvatar(reciter: r, radius: 20),
                  title: Text(
                    r.nameAr,
                    style: TextStyle(
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                      color: isSelected ? themeAccent(context) : onSurface,
                    ),
                  ),
                  subtitle: r.mode == ReciterAudioMode.perSurahOnly
                      ? const Text('تشغيل السورة كاملة فقط', style: TextStyle(fontSize: 11))
                      : null,
                  trailing: Icon(
                    isSelected ? Icons.check_circle_rounded : Icons.radio_button_off,
                    color: isSelected ? themeAccent(context) : onSurface.withValues(alpha: 0.3),
                    size: 22,
                  ),
                  onTap: () {
                    ref.read(quranAudioControllerProvider.notifier).setReciter(r.id);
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

class _AyahInputField extends StatelessWidget {
  const _AyahInputField({
    required this.label,
    required this.controller,
    required this.maxAyah,
    required this.onChanged,
    required this.onOpenGrid,
  });

  final String label;
  final TextEditingController controller;
  final int maxAyah;
  final ValueChanged<int> onChanged;
  final VoidCallback onOpenGrid;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: onSurface.withValues(alpha: 0.6),
                ),
              ),
              InkWell(
                onTap: onOpenGrid,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.grid_view_rounded, size: 12, color: themeAccent(context)),
                      const SizedBox(width: 2),
                      Text(
                        'شبكة',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: themeAccent(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
              border: InputBorder.none,
              hintText: '1-$maxAyah',
              hintStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: onSurface.withValues(alpha: 0.3),
              ),
            ),
            onChanged: (val) {
              final n = int.tryParse(val.trim());
              if (n != null && n >= 1 && n <= maxAyah) {
                onChanged(n);
              }
            },
          ),
        ],
      ),
    );
  }
}


/// شبكة أرقام الآيات لاختيار نقطة البداية/النهاية — تصميم واسع ومريح ومتباعد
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
    const cellHeight = 68.0;
    const spacing = 12.0;
    final totalRowHeight = cellHeight + spacing;
    final rows = ((widget.ayahCount + columns - 1) ~/ columns).clamp(1, 100000);
    final initialRow = ((widget.selected - 1) ~/ columns).clamp(0, rows - 1).toDouble();
    _controller = ScrollController(
      initialScrollOffset: (totalRowHeight * initialRow - 60.0).clamp(0.0, double.maxFinite),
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
    const columns = 4;
    const cellHeight = 68.0;

    final filteredAyahs = List.generate(widget.ayahCount, (i) => i + 1).where((ayah) {
      if (_search.trim().isEmpty) return true;
      return '$ayah'.contains(_search.trim());
    }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.80,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E211C) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.6),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.1),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          // مقبض السحب
          Container(
            width: 44,
            height: 4.5,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : Colors.black12,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 12),
          // الشريط العلوي
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'إغلاق',
                  icon: const Icon(Icons.close_rounded, size: 22),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        widget.title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'إجمالي ${toArabicDigits(widget.ayahCount)} آية • الحالية: آية ${toArabicDigits(widget.selected)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFFD4AF67) : const Color(0xFF8C6D3F),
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
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: TextField(
                keyboardType: TextInputType.number,
                onChanged: (val) => setState(() => _search = val.trim()),
                decoration: InputDecoration(
                  hintText: 'ابحث برقم الآية مباشرة...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  isDense: true,
                  filled: true,
                  fillColor: isDark ? const Color(0xFF1E2734) : const Color(0xFFF3F5F7),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ] else
            const SizedBox(height: 8),
          const Divider(height: 1),
          // شبكة الآيات المريحة والمتباعدة
          Expanded(
            child: filteredAyahs.isEmpty
                ? Center(
                    child: Text(
                      'لا توجد آية مطابقة للرقم "$_search"',
                      style: TextStyle(color: onSurface.withValues(alpha: 0.6)),
                    ),
                  )
                : GridView.builder(
                    controller: _controller,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      mainAxisExtent: cellHeight,
                    ),
                    itemCount: filteredAyahs.length,
                    itemBuilder: (context, index) {
                      final ayah = filteredAyahs[index];
                      final isSelected = ayah == widget.selected;
                      return Material(
                        color: isSelected
                            ? themeAccent(context)
                            : (isDark
                                ? const Color(0xFF222B38)
                                : const Color(0xFFF7F8FA)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: isSelected
                                ? const Color(0xFFD4AF67)
                                : (isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : Colors.black.withValues(alpha: 0.08)),
                            width: isSelected ? 1.8 : 1.0,
                          ),
                        ),
                        elevation: isSelected ? 2 : 0,
                        shadowColor: themeAccent(context).withValues(alpha: 0.3),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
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
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  color: isSelected ? Colors.white : onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'آية',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: isSelected
                                      ? Colors.white.withValues(alpha: 0.85)
                                      : onSurface.withValues(alpha: 0.5),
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
