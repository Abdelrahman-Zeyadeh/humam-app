import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/names_of_allah/names_of_allah_model.dart';
import '../../core/platform/gallery_saver.dart';
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';

/// شيت مشاركة وحفظ الحديث الشريف أو اسم من أسماء الله الحسنى
/// بنفس **القالب الأصلي للبطاقة داخل التطبيق** (الورق الدافئ أو النمط الليلي)
/// بدل الاضطرار للخروج إلى الخلفيات الجاهزة فقط.
class NativeTemplateShareSheet extends StatefulWidget {
  const NativeTemplateShareSheet._({
    required this.title,
    required this.shareText,
    required this.cardBuilder,
    this.onOpenStoryMaker,
    this.showExtraToggleLabel,
    this.initialShowExtra = true,
  });

  final String title;
  final String shareText;
  final Widget Function(bool darkTemplate, bool showExtra) cardBuilder;
  final VoidCallback? onOpenStoryMaker;
  final String? showExtraToggleLabel;
  final bool initialShowExtra;

  static Future<void> showHadith(
    BuildContext context, {
    required String hadithText,
    String? narrator,
    required String sourceBook,
    String? grade,
    String? benefit,
    required String shareText,
    VoidCallback? onOpenStoryMaker,
  }) {
    final trimmedBenefit = benefit?.trim();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => NativeTemplateShareSheet._(
        title: 'مشاركة الحديث بقالب التطبيق',
        shareText: shareText,
        showExtraToggleLabel:
            trimmedBenefit != null && trimmedBenefit.isNotEmpty
                ? 'إظهار الفائدة'
                : null,
        initialShowExtra: trimmedBenefit != null && trimmedBenefit.isNotEmpty,
        onOpenStoryMaker: onOpenStoryMaker,
        cardBuilder: (darkTemplate, showExtra) => _NativeHadithTemplateCard(
          hadithText: hadithText,
          narrator: narrator,
          sourceBook: sourceBook,
          grade: grade,
          benefit: showExtra ? trimmedBenefit : null,
          isDark: darkTemplate,
        ),
      ),
    );
  }

  static Future<void> showNameOfAllah(
    BuildContext context, {
    required NameOfAllah name,
    VoidCallback? onOpenStoryMaker,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => NativeTemplateShareSheet._(
        title: 'مشاركة الاسم الشريف بقالب التطبيق',
        shareText:
            '﴿ ${name.name} ﴾\n\n${name.meaning}\n\n[دعاؤه: ${name.dua}]\n\nتطبيق هُمَام',
        showExtraToggleLabel: 'إظهار التدبر والدعاء',
        initialShowExtra: true,
        onOpenStoryMaker: onOpenStoryMaker,
        cardBuilder: (darkTemplate, showExtra) => _NativeNameTemplateCard(
          name: name,
          isDark: darkTemplate,
          showExtra: showExtra,
        ),
      ),
    );
  }

  @override
  State<NativeTemplateShareSheet> createState() =>
      _NativeTemplateShareSheetState();
}

class _NativeTemplateShareSheetState extends State<NativeTemplateShareSheet> {
  final GlobalKey _boundaryKey = GlobalKey();
  late bool _darkTemplate;
  late bool _showExtra = widget.initialShowExtra;
  bool _initializedTheme = false;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedTheme) {
      _darkTemplate = Theme.of(context).brightness == Brightness.dark;
      _initializedTheme = true;
    }
  }

  Future<Uint8List?> _capturePng() async {
    await WidgetsBinding.instance.endOfFrame;
    final boundary = _boundaryKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  Future<void> _shareAsImage() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await _capturePng();
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/humam_card_${DateTime.now().millisecondsSinceEpoch}.png';
      await File(path).writeAsBytes(bytes);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path)],
          text: widget.shareText,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذّر مشاركة الصورة: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveToGallery() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await _capturePng();
      if (bytes == null) return;
      final res = await savePngToGallery(
        bytes,
        displayName: 'humam_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      if (!mounted) return;
      final msg = !res.saved
          ? 'تعذّر حفظ البطاقة — تحقّق من إذن التخزين'
          : res.inGallery
              ? 'تم حفظ البطاقة في معرض الصور بنجاح'
              : 'حُفظت البطاقة في مجلد التطبيق';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذّر حفظ البطاقة: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppCard.border(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: onSurface,
                      ),
                    ),
                  ),
                  if (widget.onOpenStoryMaker != null)
                    TextButton.icon(
                      icon: const Icon(Icons.palette_outlined, size: 16),
                      label: const Text(
                        'الخلفيات',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onOpenStoryMaker!();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),

              // خيارات سريعة للقالب
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    avatar: const Icon(Icons.wb_sunny_outlined, size: 16),
                    label: const Text('نمط المصحف', style: TextStyle(fontSize: 12)),
                    selected: !_darkTemplate,
                    onSelected: (_) => setState(() => _darkTemplate = false),
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.nights_stay_outlined, size: 16),
                    label: const Text('النمط الليلي', style: TextStyle(fontSize: 12)),
                    selected: _darkTemplate,
                    onSelected: (_) => setState(() => _darkTemplate = true),
                  ),
                  if (widget.showExtraToggleLabel != null)
                    FilterChip(
                      label: Text(
                        widget.showExtraToggleLabel!,
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: _showExtra,
                      onSelected: (v) => setState(() => _showExtra = v),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // معاينة البطاقة القابلة للالتقاط بدقة عالية
              RepaintBoundary(
                key: _boundaryKey,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _darkTemplate
                        ? AppColors.bgDark
                        : AppColors.cream,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: widget.cardBuilder(_darkTemplate, _showExtra),
                ),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: _busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.image_outlined, size: 18),
                      label: const Text('مشاركة كصورة'),
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: _busy ? null : _shareAsImage,
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.save_alt_rounded, size: 18),
                    label: const Text('حفظ'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                    onPressed: _busy ? null : _saveToGallery,
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.text_fields_rounded, size: 18),
                    tooltip: 'مشاركة كنص',
                    onPressed: _busy
                        ? null
                        : () => SharePlus.instance.share(
                              ShareParams(text: widget.shareText),
                            ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NativeHadithTemplateCard extends StatelessWidget {
  const _NativeHadithTemplateCard({
    required this.hadithText,
    this.narrator,
    required this.sourceBook,
    this.grade,
    this.benefit,
    required this.isDark,
  });

  final String hadithText;
  final String? narrator;
  final String sourceBook;
  final String? grade;
  final String? benefit;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final bgColor = isDark ? AppColors.paperDark : const Color(0xFFFFFDF7);
    final borderColor = isDark
        ? AppColors.goldSoft.withValues(alpha: 0.28)
        : const Color(0xFFE7D9BA);
    final textColor = isDark ? const Color(0xFFF1ECE4) : const Color(0xFF1F3632);
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;
    final subColor = isDark ? AppColors.inkSoftOnDark : AppColors.inkSoft;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 22,
                height: 1,
                color: goldColor.withValues(alpha: 0.6),
              ),
              const SizedBox(width: 8),
              Text(
                '— قَالَ رَسُولُ اللَّهِ ﷺ —',
                style: TextStyle(
                  fontFamily: 'IBMPlexSansArabic',
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: goldColor,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 22,
                height: 1,
                color: goldColor.withValues(alpha: 0.6),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '« $hadithText »',
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: 18,
              height: 2.05,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
          if (benefit != null && benefit!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: goldColor.withValues(alpha: isDark ? 0.1 : 0.07),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'الفائدة: $benefit',
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.6,
                  color: textColor.withValues(alpha: 0.88),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.only(top: 10),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : const Color(0xFFE9DCC0),
                ),
              ),
            ),
            child: Column(
              children: [
                if (narrator != null &&
                    narrator!.trim().isNotEmpty &&
                    !narrator!.trim().startsWith('حديث '))
                  Text(
                    narrator!.contains('رضي الله')
                        ? narrator!.trim()
                        : 'عن ${narrator!.trim()}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'IBMPlexSansArabic',
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: goldColor,
                    ),
                  ),
                const SizedBox(height: 2),
                Text(
                  grade != null && grade!.isNotEmpty
                      ? '$sourceBook · $grade'
                      : sourceBook,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10.5, color: subColor),
                ),
                const SizedBox(height: 6),
                Text(
                  'تطبيق هُمَام',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: subColor.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NativeNameTemplateCard extends StatelessWidget {
  const _NativeNameTemplateCard({
    required this.name,
    required this.isDark,
    required this.showExtra,
  });

  final NameOfAllah name;
  final bool isDark;
  final bool showExtra;

  @override
  Widget build(BuildContext context) {
    final cardSurface = isDark ? AppColors.surfaceDark : Colors.white;
    final greenColor = isDark ? AppColors.greenOnDark : AppColors.green;
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;
    final textColor = isDark ? AppColors.inkOnDark : AppColors.ink;
    final subColor = isDark ? AppColors.inkSoftOnDark : AppColors.inkSoft;
    final borderColor = isDark ? AppColors.lineDark : AppColors.line;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: goldColor.withValues(alpha: 0.35), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: isDark
                    ? [AppColors.surface2Dark, AppColors.bgDark]
                    : [AppColors.paper, AppColors.paper2],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: goldColor.withValues(alpha: 0.35)),
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                  decoration: BoxDecoration(
                    color: goldColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'الاسم رقم ${toArabicDigits(name.id)} · ${name.category}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: goldColor,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  name.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    color: isDark ? goldColor : greenColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.bgDark : AppColors.paper2,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Text(
              name.meaning,
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.65,
                color: textColor.withValues(alpha: 0.92),
              ),
            ),
          ),
          if (showExtra) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: greenColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: greenColor.withValues(alpha: 0.24)),
              ),
              child: Text(
                name.tadabbur,
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.6,
                  color: textColor.withValues(alpha: 0.9),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: goldColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: goldColor.withValues(alpha: 0.26)),
              ),
              child: Text(
                name.dua,
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  height: 1.6,
                  color: textColor,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'تطبيق هُمَام · أسماء الله الحسنى',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: subColor.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}
