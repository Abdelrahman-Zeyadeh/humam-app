import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import 'font_download_service.dart';
import 'mushaf_settings.dart' show MushafFontEdition;

/// شاشة تنزيل حزمة خطوط بقية صفحات المصحف دفعة واحدة، **لأي طبعة من
/// الثلاث** (V1/V2/V4 Tajweed — راجع [downloadableRangeFor]؛ V2 وحدها
/// فيها ٥٠ صفحة مضمَّنة أصلاً فتبدأ من ٥١، الباقيتان بلا تضمين فتبدآن من
/// ١). الاستئناف بمستويين معاً (ملف/طابور — راجع توثيق
/// `FontDownloadController`)، فزر "إيقاف" هون **إيقاف مؤقت حقيقي لا
/// إلغاء**: "بدء التنزيل" التالي يكمل من حيث توقّف بالضبط.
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
    // مسح ملفات الطبعة المطلوبة محلياً — بعد `initState` مباشرة (لا أثناءه)
    // تفادياً لتعديل حالة Notifier وقت بناء الودجت الأولي.
    Future.microtask(
      () => ref.read(fontDownloadControllerProvider.notifier).switchEdition(widget.edition),
    );
  }

  @override
  Widget build(BuildContext context) {
    final edition = widget.edition;
    final state = ref.watch(fontDownloadControllerProvider);
    final controller = ref.read(fontDownloadControllerProvider.notifier);
    final onSurface = Theme.of(context).colorScheme.onSurface;

    // الحالة قد توصف طبعة أخرى لحظياً (لسا ما خلص `switchEdition` أو تبديل
    // شاشات) — نتجاهل الأرقام حتى تتطابق مع الطبعة المطلوبة، بدل عرض تقدّم
    // طبعة غلط لجزء ثانية.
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
      appBar: AppBar(title: Text('تنزيل خطوط ${edition.label}')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              allDone ? Icons.check_circle : Icons.cloud_download_outlined,
              size: 56,
              color: allDone ? AppColors.tealDeep : themeAccent(context),
            ),
            const SizedBox(height: 16),
            Text(
              first == 1
                  ? 'هذه الطبعة بلا صفحات مضمَّنة بالتطبيق — يمكنك تنزيل خطوط الـ$totalPages صفحة كاملة بحزمة مضغوطة سريعة ليصبح المصحف متاحاً بلا إنترنت.'
                  : 'أول ٥٠ صفحة مضمَّنة أصلاً بالتطبيق. يمكنك تنزيل بقية الصفحات ($first-$last) بحزمة مضغوطة سريعة ليصبح المصحف كاملاً متاحاً بلا إنترنت.',
              textAlign: TextAlign.center,
              style: TextStyle(color: onSurface.withValues(alpha: 0.7), fontSize: 13),
            ),
            const SizedBox(height: 24),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: isBulkRunning && progress == 0 ? null : progress,
                minHeight: 10,
                backgroundColor: AppColors.line,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              matchesEdition && state.statusMessage != null
                  ? state.statusMessage!
                  : (isBulkRunning
                      ? '${(progress * 100).toInt()}% مكتمل (تنزيل الحزمة المضغوطة)'
                      : '$downloadedCount من $totalPages صفحة'),
              style: TextStyle(color: onSurface, fontSize: 13),
            ),
            const SizedBox(height: 20),
            if (allDone)
              const Text('اكتمل تنزيل المصحف كاملاً 🎉', style: TextStyle(color: AppColors.tealDeep, fontWeight: FontWeight.w700))
            else if (isBulkRunning)
              OutlinedButton.icon(
                icon: const Icon(Icons.pause_circle_outlined),
                label: const Text('إيقاف مؤقت'),
                onPressed: controller.cancelBulk,
              )
            else
              FilledButton.icon(
                icon: const Icon(Icons.download),
                label: Text(downloadedCount > 0 ? 'متابعة التنزيل' : 'بدء التنزيل السريع'),
                onPressed: () => controller.downloadRemaining(edition),
              ),
            if (matchesEdition && state.errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(state.errorMessage!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12)),
            ],
          ],
        ),
      ),
    );
  }
}
