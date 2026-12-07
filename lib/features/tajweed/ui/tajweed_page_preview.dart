import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show Clipboard, ClipboardData, FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/quran/quran_database.dart';
import '../../../core/data/quran/quran_providers.dart';
import '../../../core/data/quran/quran_repository.dart';
import '../../../core/data/tajweed/tajweed_word_analyzer.dart';
import '../../../core/text/arabic_normalizer.dart' show stripQuranicMarksForDisplay;
import '../../../core/theme/app_colors.dart';
import '../../mushaf/font_download_service.dart';
import '../../mushaf/mushaf_font_service.dart';
import '../../mushaf/mushaf_settings.dart' show MushafFontEdition;
import 'ayah_tajweed_reader_screen.dart';

/// تخطيط صفحة V4 Tajweed (نفس جدول `page_lines_v4`/`words_v4` الذي يرسمه
/// المصحف) — لا صور ولا نصوص مُعاد كتابتها.
final _tajweedPageProvider = FutureProvider.family<MushafPage, int>((
  ref,
  page,
) {
  return ref.watch(quranRepositoryProvider).pageLayoutV4(page);
});

/// خط الصفحة الملوّن: الصفحتان ١ و٥٩٦ مضمّنتان داخل التطبيق، وبقية
/// الصفحات تُحمَّل من خدمة خطوط V4 (تنزيل صفحة واحدة عند الحاجة) بدل
/// حصر المعاينة في صفحتين.
final _tajweedFontProvider = FutureProvider.family<String, int>((
  ref,
  page,
) async {
  final family = 'QCF_V4_PREVIEW_$page';
  try {
    final loader = FontLoader(family)
      ..addFont(rootBundle.load('assets/quran/fonts/pages/p${page}_v4.ttf'));
    await loader.load();
    return family;
  } catch (_) {
    // ليست من الصفحات المضمّنة — ننتقل إلى خط V4 المنزَّل/القابل للتنزيل.
  }
  final fontService = ref.watch(mushafFontServiceProvider);
  try {
    return await fontService.ensureLoaded(page, MushafFontEdition.v4Tajweed);
  } catch (_) {
    final downloaded = await ref
        .read(fontDownloadControllerProvider.notifier)
        .downloadPage(page, MushafFontEdition.v4Tajweed);
    if (downloaded) {
      return fontService.ensureLoaded(page, MushafFontEdition.v4Tajweed);
    }
    rethrow;
  }
});

final _tajweedSurahNameProvider = FutureProvider.family<String, int>((
  ref,
  surahId,
) async {
  final surah = await ref.watch(quranRepositoryProvider).surahById(surahId);
  return surah.nameArPlain;
});

/// معاينة صفحة مصحف حقيقية بالخط الملوّن V4. [showColors] = false يمرّر
/// الصفحة عبر مرشّح لون واحد، فيبقى الرسم والنص نفسهما بلا ألوان.
class TajweedPagePreview extends ConsumerWidget {
  const TajweedPagePreview({
    super.key,
    this.page = 596,
    this.showColors = true,
    this.highlightAyahId,
  });

  final int page;
  final bool showColors;

  /// آية قادمة من «افتحها بالتجويد» — تُظلَّل كلماتها داخل الصفحة.
  final int? highlightAyahId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layoutAsync = ref.watch(_tajweedPageProvider(page));
    final fontAsync = ref.watch(_tajweedFontProvider(page));
    final basmallahFontAsync = ref.watch(_tajweedFontProvider(1));

    return layoutAsync.when(
      loading: () => const _PreviewLoading(),
      error: (_, _) => _PreviewError(
        message: 'تعذّر تحميل صفحة التجويد',
        onRetry: () => ref.invalidate(_tajweedPageProvider(page)),
      ),
      data: (layout) => fontAsync.when(
        loading: () => const _PreviewLoading(),
        error: (_, _) => _PreviewError(
          message: 'تعذّر تحميل خط الصفحة الملوّن',
          onRetry: () {
            ref.invalidate(_tajweedFontProvider(page));
            ref.invalidate(_tajweedFontProvider(1));
          },
        ),
        data: (family) => basmallahFontAsync.when(
          loading: () => const _PreviewLoading(),
          error: (_, _) => _PreviewError(
            message: 'تعذّر تحميل خط البسملة',
            onRetry: () => ref.invalidate(_tajweedFontProvider(1)),
          ),
          data: (basmallahFamily) => _buildPage(
            context,
            ref,
            layout,
            family,
            basmallahFamily,
          ),
        ),
      ),
    );
  }

  Widget _buildPage(
    BuildContext context,
    WidgetRef ref,
    MushafPage layout,
    String family,
    String basmallahFamily,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final paper = isDark ? const Color(0xFF151C22) : const Color(0xFFFCF8EE);
    final ink = isDark ? const Color(0xFFF4EFE3) : const Color(0xFF191919);

    final content = Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final line in layout.lines)
            Expanded(
              child: _buildLine(
                context,
                ref,
                layout,
                line,
                family,
                basmallahFamily,
                ink,
              ),
            ),
        ],
      ),
    );

    return Semantics(
      label: 'صفحة $page من المصحف الملوّن',
      child: Container(
        decoration: BoxDecoration(
          color: paper,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? AppColors.lineDark : const Color(0xFFE8DFCB),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: showColors
            ? content
            : ColorFiltered(
                colorFilter: ColorFilter.mode(ink, BlendMode.srcIn),
                child: content,
              ),
      ),
    );
  }

  Widget _buildLine(
    BuildContext context,
    WidgetRef ref,
    MushafPage layout,
    MushafPageLineInfo line,
    String family,
    String basmallahFamily,
    Color ink,
  ) {
    if (line.lineType == 'surah_name') {
      final name =
          ref.watch(_tajweedSurahNameProvider(line.surahRef ?? 1)).value ?? '';
      return Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Ornament(color: ink.withValues(alpha: 0.45)),
            const SizedBox(width: 8),
            Text(
              name,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            const SizedBox(width: 8),
            _Ornament(color: ink.withValues(alpha: 0.45)),
          ],
        ),
      );
    }

    if (line.lineType == 'basmallah') {
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '\ufc41 \ufc42 \ufc43 \ufc44',
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: basmallahFamily,
              fontSize: 25,
              height: 1.0,
              color: ink,
            ),
          ),
        ),
      );
    }

    final words = layout.wordsByLine[line.lineNo] ?? const <MushafWord>[];
    if (words.isEmpty) return const SizedBox.shrink();
    final style = TextStyle(
      fontFamily: family,
      fontSize: line.page <= 2 ? 33 : 26,
      height: 1.22,
      color: ink,
    );
    return Center(
      child: FittedBox(
        // `scaleDown` لا `fitWidth`: أسطر الصفحة موزّعة بارتفاعات متساوية
        // داخل المعاينة، و`fitWidth` كان سيكبّر السطر فوق ارتفاعه المخصّص.
        fit: BoxFit.scaleDown,
        child: _TajweedLineText(
          words: words,
          style: style,
          highlightAyahId: highlightAyahId,
          onWordLongPress: (word) =>
              _showWordInsight(context, ref, word),
        ),
      ),
    );
  }

  Future<void> _showWordInsight(
    BuildContext context,
    WidgetRef ref,
    MushafWord word,
  ) async {
    if (word.charType != 'word') return;
    final ayah = await ref.read(quranRepositoryProvider).ayahById(word.ayahId);
    if (!context.mounted) return;

    final words = ayah.textUthmani
        .split(RegExp(r'\s+'))
        .where((w) => w.trim().isNotEmpty)
        .toList();
    var wordText = '';
    var nextWord = '';
    var isEndOfAyah = false;
    if (words.isNotEmpty) {
      final index = (word.position - 1).clamp(0, words.length - 1);
      wordText = words[index];
      if (index + 1 < words.length) {
        nextWord = words[index + 1];
      } else {
        isEndOfAyah = true;
      }
    }

    final insights = TajweedWordAnalyzer.analyze(
      word: wordText,
      nextWord: nextWord,
      isEndOfAyah: isEndOfAyah,
    );

    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WordInsightSheet(
        wordText: wordText,
        ayah: ayah,
        insights: insights,
      ),
    );
  }
}

/// سطر V4 قابل للضغط المطوّل على كل كلمة — الرسم نفسه `Text.rich` بخط
/// الصفحة، لكن الضغط يُترجم موضعه إلى كلمة عبر `RenderParagraph`.
class _TajweedLineText extends StatefulWidget {
  const _TajweedLineText({
    required this.words,
    required this.style,
    required this.onWordLongPress,
    this.highlightAyahId,
  });

  final List<MushafWord> words;
  final TextStyle style;
  final int? highlightAyahId;
  final ValueChanged<MushafWord> onWordLongPress;

  @override
  State<_TajweedLineText> createState() => _TajweedLineTextState();
}

class _TajweedLineTextState extends State<_TajweedLineText> {
  final GlobalKey _textKey = GlobalKey();
  late List<int> _starts;
  late List<int> _lengths;

  @override
  void initState() {
    super.initState();
    _rebuildOffsets();
  }

  @override
  void didUpdateWidget(covariant _TajweedLineText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.words != widget.words) _rebuildOffsets();
  }

  void _rebuildOffsets() {
    _starts = [];
    _lengths = [];
    var offset = 0;
    for (final word in widget.words) {
      _starts.add(offset);
      _lengths.add(word.glyph.length);
      offset += word.glyph.length;
      if (word != widget.words.last) offset += 1;
    }
  }

  void _handleLongPress(LongPressStartDetails details) {
    final renderObject = _textKey.currentContext?.findRenderObject();
    if (renderObject is! RenderParagraph) return;
    final position = renderObject.getPositionForOffset(details.localPosition);
    var index = -1;
    for (var i = 0; i < _starts.length; i++) {
      final end = _starts[i] + _lengths[i];
      if (position.offset >= _starts[i] && position.offset <= end) {
        index = i;
        break;
      }
    }
    if (index == -1) {
      for (var i = 0; i < _starts.length; i++) {
        if (_starts[i] > position.offset) {
          index = i;
          break;
        }
      }
      if (index == -1) index = _starts.length - 1;
    }
    if (index < 0 || index >= widget.words.length) return;
    widget.onWordLongPress(widget.words[index]);
  }

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    for (var i = 0; i < widget.words.length; i++) {
      final word = widget.words[i];
      final highlighted = widget.highlightAyahId != null &&
          word.ayahId == widget.highlightAyahId;
      spans.add(
        TextSpan(
          text: word.glyph,
          style: highlighted
              ? widget.style.copyWith(
                  backgroundColor: AppColors.gold.withValues(alpha: 0.32),
                )
              : null,
        ),
      );
      if (i != widget.words.length - 1) {
        // نفس فاصل المصحف بين الكلمات — الغليف نفسه لا يحمل مسافة زائدة.
        spans.add(const TextSpan(text: ' '));
      }
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPressStart: _handleLongPress,
      child: Text.rich(
        key: _textKey,
        TextSpan(children: spans),
        textDirection: TextDirection.rtl,
        style: widget.style,
      ),
    );
  }
}

class _WordInsightSheet extends StatelessWidget {
  const _WordInsightSheet({
    required this.wordText,
    required this.ayah,
    required this.insights,
  });

  final String wordText;
  final Ayah ayah;
  final List<TajweedWordInsight> insights;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final paper = isDark ? const Color(0xFF12251F) : Colors.white;
    final accent = insights.isEmpty ? AppColors.goldDeep : insights.first.color;

    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        decoration: BoxDecoration(
          color: paper,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: onSurface.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.touch_app_rounded, size: 18, color: accent),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'حكم الكلمة وشرحها',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : const Color(0xFFFCF8EE),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      wordText.isEmpty ? '—' : wordText,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        fontFamily: 'AmiriQuran',
                        fontSize: 30,
                        height: 1.7,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '﴿ ${stripQuranicMarksForDisplay(ayah.textUthmani)} ﴾',
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'AmiriQuran',
                        fontSize: 15,
                        height: 1.7,
                        color: onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (insights.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : Colors.black.withValues(alpha: 0.025),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'لا يظهر في هذه الكلمة حكم من الأحكام الملوَّنة السبعة. '
                    'قد تكون من المد الطبيعي أو حكماً لا تُخصّص له طبعة V4 لوناً مستقلاً.',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.6,
                      color: onSurface.withValues(alpha: 0.75),
                    ),
                  ),
                )
              else
                for (final insight in insights) ...[
                  _InsightCard(insight: insight, isDark: isDark),
                  const SizedBox(height: 10),
                ],
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: wordText.isEmpty
                          ? null
                          : () async {
                              await Clipboard.setData(
                                ClipboardData(text: wordText),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('تم نسخ الكلمة'),
                                  duration: Duration(seconds: 2),
                                ),
                              );
                            },
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text('نسخ الكلمة'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AyahTajweedReaderScreen(
                              initialSurah: ayah.surah,
                              initialAyah: ayah.ayah,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.auto_stories_rounded, size: 17),
                      label: const Text('قارئ الآية'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'الضغط المطوّل على أي كلمة يعرض حكمها. الأحكام هنا استرشادية '
                'مستخرجة من نص الآية، وليست بديلاً عن التلقّي من شيخ مجيد.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.5,
                  color: onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.insight, required this.isDark});

  final TajweedWordInsight insight;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: insight.color.withValues(alpha: isDark ? 0.12 : 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: insight.color.withValues(alpha: 0.32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  color: insight.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  insight.title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: insight.color,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: onSurface.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  insight.category,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ],
          ),
          if (!insight.isV4Color) ...[
            const SizedBox(height: 5),
            Text(
              'قاعدة عامة — لا لون خاص بها في طبعة V4',
              style: TextStyle(
                fontSize: 10,
                color: onSurface.withValues(alpha: 0.5),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            insight.explanation,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.6,
              color: onSurface.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 7),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.white.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'مثال من الدليل: ${insight.example}',
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: 14,
                height: 1.5,
                color: onSurface.withValues(alpha: 0.8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Ornament extends StatelessWidget {
  const _Ornament({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 18, height: 1, color: color),
        const SizedBox(width: 3),
        Transform.rotate(
          angle: 0.785,
          child: Container(width: 4, height: 4, color: color),
        ),
        const SizedBox(width: 3),
        Container(width: 18, height: 1, color: color),
      ],
    );
  }
}

class _PreviewLoading extends StatelessWidget {
  const _PreviewLoading();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: CircularProgressIndicator(strokeWidth: 2.5),
      ),
    );
  }
}

class _PreviewError extends StatelessWidget {
  const _PreviewError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_outlined,
              size: 34,
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.35),
            ),
            const SizedBox(height: 8),
            Text(message, style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 6),
            TextButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
          ],
        ),
      ),
    );
  }
}
