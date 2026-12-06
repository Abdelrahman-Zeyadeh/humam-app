import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import 'font_download_service.dart';
import 'mushaf_settings.dart' show MushafFontEdition;

/// شاشة تنزيل حزمة خطوط بقية صفحات المصحف تدريجياً، **لأي طبعة من الثلاث**
/// (V1/V2/V4 Tajweed — كل دفعة مكتملة تُحفَظ فوراً على القرص بحيث حتى لو
/// أوقفت التنزيل عند 5% تبقى جميع صفحات الـ 5% جاهزة ومتاحة للقراءة).
class FontDownloadScreen extends ConsumerStatefulWidget {
  const FontDownloadScreen({super.key, this.edition = MushafFontEdition.v2});
  final MushafFontEdition edition;

  @override
  ConsumerState<FontDownloadScreen> createState() => _FontDownloadScreenState();
}

class _FontDownloadScreenState extends ConsumerState<FontDownloadScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(fontDownloadControllerProvider.notifier).switchEdition(widget.edition),
    );
  }

  @override
  Widget build(BuildContext context) {
    final edition = widget.edition;
    final state = ref.watch(fontDownloadControllerProvider);
    final controller = ref.read(fontDownloadControllerProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = isDark ? AppColors.greenOnDark : AppColors.green;

    final matchesEdition = state.activeEdition == edition;
    final (first, last) = downloadableRangeFor(edition);
    final totalPages = last - first + 1;
    final downloadedCount = matchesEdition ? state.downloadedPages.length : 0;
    final allDone = matchesEdition && downloadedCount >= totalPages;
    final isBulkRunning = matchesEdition && state.isBulkRunning;
    final progress = allDone
        ? 1.0
        : (isBulkRunning && state.downloadProgress > 0
            ? state.downloadProgress.clamp(0.0, 1.0)
            : (totalPages == 0 ? 0.0 : (downloadedCount / totalPages).clamp(0.0, 1.0)));

    return Scaffold(
      appBar: GradientAppBar(
        title: 'تنزيل خطوط ${edition.label}',
        centerTitle: true,
        colors: isDark
            ? const [Color(0xFF132E27), Color(0xFF0B1915)]
            : const [AppColors.tealDeep, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: AppCard(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          allDone
                              ? Icons.check_circle_rounded
                              : Icons.cloud_download_outlined,
                          size: 36,
                          color: accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      first == 1
                          ? 'التنزيل تدريجي وصفحي: تُحفَظ كل صفحة فور نزولها مباشرة؛ حتى لو أوقفت عند نسبة صغيرة ستتمكّن من قراءة الصفحات المحمّلة فوراً، كما يمكنك فتح أي صفحة مباشرة لتُنزَّل وحدها تلقائياً.'
                          : 'أول ٥٠ صفحة مضمَّنة بالتطبيق، وبقية الصفحات (${toArabicDigits(first)}–${toArabicDigits(last)}) تُحفَظ تدريجياً فور نزولها بحيث تكون أي نسبة محمّلة جاهزة فوراً، إضافةً إلى التنزيل التلقائي لأي صفحة تفتحها.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: onSurface.withValues(alpha: 0.78),
                        fontSize: 13,
                        height: 1.65,
                      ),
                    ),
                    const SizedBox(height: 22),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: isBulkRunning && progress == 0 ? null : progress,
                        minHeight: 10,
                        backgroundColor: isDark ? AppColors.lineDark : AppColors.line,
                        valueColor: AlwaysStoppedAnimation(accent),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      matchesEdition && state.statusMessage != null
                          ? state.statusMessage!
                          : (isBulkRunning
                              ? '${toArabicDigits((progress * 100).round())}٪ مكتمل · ${toArabicDigits(downloadedCount)} من ${toArabicDigits(totalPages)} صفحة'
                              : '${toArabicDigits(downloadedCount)} من ${toArabicDigits(totalPages)} صفحة جاهزة محلياً'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: onSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (allDone)
                      Text(
                        'اكتمل تنزيل جميع صفحات هذه الطبعة بنجاح',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: accent,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      )
                    else if (isBulkRunning)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.pause_circle_outlined),
                        label: const Text('إيقاف مؤقت (يُبقي المحمّل جاهزاً)'),
                        onPressed: controller.cancelBulk,
                      )
                    else
                      AppPrimaryButton(
                        icon: Icons.download_rounded,
                        label: downloadedCount > 0 ? 'متابعة التنزيل' : 'بدء التنزيل التدريجي',
                        onPressed: () => controller.downloadRemaining(edition),
                      ),
                    if (matchesEdition && state.errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        state.errorMessage!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
