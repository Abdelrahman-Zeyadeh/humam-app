import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/quran/quran_database.dart';
import '../../core/data/quran/quran_providers.dart';
import '../../core/text/arabic_normalizer.dart' show normalizeArabicSearch;
import '../../core/text/time_format.dart' show toArabicDigits;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../../core/theme/soft_ui.dart';
import '../../core/theme/widgets/app_confirmation_dialog.dart';
import 'audio_download_service.dart';
import 'quran_audio_controller.dart';
import 'reciters.dart';
import 'ui/reciter_avatar.dart';

final _allSurahsProvider = FutureProvider<List<Surah>>((ref) {
  return ref.watch(quranRepositoryProvider).allSurahs();
});

/// شاشة "تنزيل التلاوات للاستماع بلا إنترنت" — قائمة ١١٤ سورة لقارئ واحد
/// مختار، كل سورة بزر تنزيل/حذف مستقل، مع تنزيل جماعي وحذف جماعي. راجع
/// توثيق `AudioDownloadController` لتفاصيل التخزين والاستئناف.
class AudioDownloadsScreen extends ConsumerStatefulWidget {
  const AudioDownloadsScreen({super.key});

  @override
  ConsumerState<AudioDownloadsScreen> createState() =>
      _AudioDownloadsScreenState();
}

class _AudioDownloadsScreenState extends ConsumerState<AudioDownloadsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  int _filter = 0; // ٠ الكل، ١ المنزَّلة، ٢ المتبقية

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openReciterPicker(String currentId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _ReciterPickerSheet(
        currentId: currentId,
        onPick: (id) {
          Navigator.of(sheetContext).pop();
          ref.read(audioDownloadControllerProvider.notifier).switchReciter(id);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(audioDownloadControllerProvider);
    final controller = ref.read(audioDownloadControllerProvider.notifier);
    final surahsAsync = ref.watch(_allSurahsProvider);
    final liveListen = ref.watch(
      quranAudioControllerProvider.select((s) => s.liveListenEnabled),
    );
    final reciter = reciterById(state.reciterId);
    final onSurface = Theme.of(context).colorScheme.onSurface;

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
            duration: const Duration(seconds: 2),
          ),
        );
      }
    });

    return Scaffold(
      appBar: const GradientAppBar(
        title: 'تنزيل التلاوات',
        colors: [AppColors.green, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(
        child: Column(
          children: [
            if (state.activeDownloads.isNotEmpty)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: themeAccent(context).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: themeAccent(context).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        value: (state.currentSurahProgress ?? 0) > 0
                            ? state.currentSurahProgress
                            : null,
                        strokeWidth: 2,
                        color: themeAccent(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        state.activeDownloads.length == 1
                            ? 'جارٍ تنزيل سورة ${toArabicDigits(state.activeDownloads.values.first.surahId)} · ${state.activeDownloads.values.first.label}'
                            : 'جارٍ تنزيل ${toArabicDigits(state.activeDownloads.length)} سور بالتوازي (${toArabicDigits((state.activeDownloads.values.map((e) => e.progress).reduce((a, b) => a + b) / state.activeDownloads.length * 100).round())}٪)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: controller.cancelSingle,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      child: const Text('إلغاء الكل'),
                    ),
                  ],
                ),
              ),
          SoftGroup(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            children: [
              _ReciterRow(
                reciter: reciter,
                downloadedCount: state.downloadedSurahs.length,
                onTap: () => _openReciterPicker(state.reciterId),
              ),
              _LibraryCompactStrip(
                state: state,
                onDownloadAll: controller.downloadAll,
                onCancel: controller.cancelBulk,
                onDeleteAll: () => _confirmDeleteAll(context, controller),
              ),
              _LiveListenRow(
                value: liveListen,
                onChanged: (value) => ref
                    .read(quranAudioControllerProvider.notifier)
                    .setLiveListenEnabled(value),
              ),
            ],
          ),
          SoftSearchField(
            controller: _searchCtrl,
            hint: 'ابحث باسم السورة أو رقمها...',
            onChanged: (value) => setState(() => _query = value.trim()),
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                SoftPill(
                  label: 'الكل',
                  selected: _filter == 0,
                  onTap: () => setState(() => _filter = 0),
                ),
                const SizedBox(width: 8),
                SoftPill(
                  label:
                      'المنزَّلة (${toArabicDigits(state.downloadedSurahs.length)})',
                  selected: _filter == 1,
                  onTap: () => setState(() => _filter = 1),
                ),
                const SizedBox(width: 8),
                SoftPill(
                  label:
                      'المتبقية (${toArabicDigits(114 - state.downloadedSurahs.length)})',
                  selected: _filter == 2,
                  onTap: () => setState(() => _filter = 2),
                ),
              ],
            ),
          ),
          Expanded(
            child: surahsAsync.when(
              loading: () =>
                  const LoadingState(label: 'جارٍ تحميل قائمة السور…'),
              error: (e, _) => Center(
                child: Text(
                  'تعذّر تحميل قائمة السور',
                  style: TextStyle(
                    fontSize: 13,
                    color: onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ),
              data: (surahs) {
                final filtered = surahs.where((s) {
                  final normQ = normalizeArabicSearch(_query);
                  final matchesQuery =
                      normQ.isEmpty ||
                      normalizeArabicSearch(s.nameAr).contains(normQ) ||
                      '${s.id}' == _query;
                  final downloaded = state.downloadedSurahs.contains(s.id);
                  final matchesFilter = switch (_filter) {
                    1 => downloaded,
                    2 => !downloaded,
                    _ => true,
                  };
                  return matchesQuery && matchesFilter;
                }).toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Text(
                      'لا توجد سور مطابقة',
                      style: TextStyle(
                        fontSize: 13,
                        color: onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                  );
                }

                return Container(
                  margin: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: SoftUi.surface(context),
                    borderRadius: BorderRadius.circular(SoftUi.radius),
                    border: Border.all(color: SoftUi.hairline(context)),
                  ),
                  child: ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 0.7,
                      thickness: 0.7,
                      indent: 58,
                      endIndent: 14,
                      color: SoftUi.hairline(context),
                    ),
                    itemBuilder: (context, i) {
                      final s = filtered[i];
                      return _SurahRow(
                        surah: s,
                        reciterId: state.reciterId,
                        reciterMode: reciter.mode,
                        state: state,
                        onDownload: () => controller.downloadSurah(s.id),
                        onDelete: () => controller.deleteSurah(s.id),
                        onCancel: () =>
                            controller.cancelSurah(state.reciterId, s.id),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteAll(
    BuildContext context,
    AudioDownloadController controller,
  ) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'حذف كل التنزيلات؟',
      message:
          'سيُحذَف صوت كل السور المنزَّلة لهذا القارئ من الجهاز — يمكنك تنزيلها مجدداً لاحقاً.',
      confirmLabel: 'حذف',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (confirmed == true) await controller.deleteAll();
  }
}

class _ReciterRow extends StatelessWidget {
  const _ReciterRow({
    required this.reciter,
    required this.downloadedCount,
    required this.onTap,
  });

  final Reciter reciter;
  final int downloadedCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            ReciterAvatar(reciter: reciter, radius: 19),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reciter.nameAr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${reciter.mode == ReciterAudioMode.perSurahOnly ? 'سورة كاملة' : 'آية آية'} · ${toArabicDigits(downloadedCount)} / ١١٤ منزّلة',
                    style: TextStyle(
                      fontSize: 10.8,
                      color: onSurface.withValues(alpha: 0.56),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'تغيير',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: themeAccent(context),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: themeAccent(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveListenRow extends StatelessWidget {
  const _LiveListenRow({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 5, 8, 5),
      child: Row(
        children: [
          Icon(
            Icons.headphones_rounded,
            size: 19,
            color: onSurface.withValues(alpha: 0.45),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'سماع مباشر بلا تنزيل',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                Text(
                  'يبثّ الصوت دائماً من الإنترنت حتى لو كانت السورة منزَّلة',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _LibraryCompactStrip extends StatelessWidget {
  const _LibraryCompactStrip({
    required this.state,
    required this.onDownloadAll,
    required this.onCancel,
    required this.onDeleteAll,
  });

  final AudioDownloadState state;
  final VoidCallback onDownloadAll;
  final VoidCallback onCancel;
  final VoidCallback onDeleteAll;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final downloaded = state.downloadedSurahs.length;
    final allDone = downloaded >= 114;
    final busy = state.isBulkRunning;
    final singleRunning = state.currentSurah != null && !busy;
    final failed = state.failedSurahs.length;
    final progress = (downloaded / 114).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: busy ? (state.currentSurahProgress ?? progress) : progress,
              minHeight: 4,
              backgroundColor: SoftUi.hairline(context),
              color: themeAccent(context),
            ),
          ),
          if (busy || failed > 0) ...[
            const SizedBox(height: 5),
            Text(
              busy
                  ? 'جارٍ تنزيل سورة ${toArabicDigits(state.currentSurah ?? 0)} · ${state.currentProgressLabel ?? '${toArabicDigits(state.bulkCompleted + 1)} من ${toArabicDigits(state.bulkTotal)}'}'
                  : 'تعذّر تنزيل ${toArabicDigits(failed)} سورة — اضغط إعادة المحاولة',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: busy
                    ? themeAccent(context)
                    : Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              if (busy)
                TextButton.icon(
                  onPressed: onCancel,
                  icon: const Icon(Icons.pause_rounded, size: 16),
                  label: const Text('إيقاف'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: allDone || singleRunning ? null : onDownloadAll,
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: Text(
                    allDone
                        ? 'مكتملة'
                        : (failed > 0 ? 'إعادة المحاولة' : 'تنزيل الكل'),
                    style: const TextStyle(fontSize: 12),
                  ),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                ),
              const Spacer(),
              if (!busy && downloaded > 0)
                TextButton(
                  onPressed: onDeleteAll,
                  style: TextButton.styleFrom(
                    foregroundColor: onSurface.withValues(alpha: 0.56),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('حذف الكل', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SurahRow extends StatelessWidget {
  const _SurahRow({
    required this.surah,
    required this.reciterId,
    required this.reciterMode,
    required this.state,
    required this.onDownload,
    required this.onDelete,
    required this.onCancel,
  });

  final Surah surah;
  final String reciterId;
  final ReciterAudioMode reciterMode;
  final AudioDownloadState state;
  final VoidCallback onDownload;
  final VoidCallback onDelete;
  final VoidCallback onCancel;

  String _approxSizeLabel() {
    final estMb = reciterMode == ReciterAudioMode.perSurahOnly
        ? (surah.ayahCount * 0.08).clamp(0.4, 45.0)
        : (surah.ayahCount * 0.10).clamp(0.5, 55.0);
    return '~${estMb.toStringAsFixed(1)} ميجا';
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = themeAccent(context);
    final downloaded = state.downloadedSurahs.contains(surah.id);
    final task = state.progressFor(reciterId, surah.id);
    final isBulkThisSurah = state.isBulkRunning && state.currentSurah == surah.id;
    final downloading = task != null || isBulkThisSurah;
    final progressValue = task?.progress ?? (isBulkThisSurah ? (state.currentSurahProgress ?? 0.0) : 0.0);
    final progressLabel = task?.label ?? (isBulkThisSurah ? (state.currentProgressLabel ?? 'جارٍ التنزيل…') : 'جارٍ التنزيل…');
    final isQueued = task?.queued ?? false;
    final pct = (progressValue * 100).round().clamp(0, 100);
    final bulkBusy = state.isBulkRunning;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: downloaded
                  ? AppColors.tealDeep.withValues(alpha: 0.12)
                  : accent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              toArabicDigits(surah.id),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: downloaded ? AppColors.tealDeep : accent,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  surah.nameAr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  downloading
                      ? progressLabel
                      : (downloaded
                          ? '${toArabicDigits(surah.ayahCount)} آية · جاهزة بدون إنترنت'
                          : '${toArabicDigits(surah.ayahCount)} آية · ${_approxSizeLabel()}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.8,
                    fontWeight: downloading ? FontWeight.w700 : FontWeight.w500,
                    color: downloading
                        ? accent
                        : (downloaded
                            ? AppColors.tealDeep
                            : onSurface.withValues(alpha: 0.52)),
                  ),
                ),
              ],
            ),
          ),
          if (downloading)
            InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: onCancel,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: SizedBox(
                  width: 34,
                  height: 34,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (isQueued)
                        Icon(
                          Icons.schedule_rounded,
                          size: 20,
                          color: accent.withValues(alpha: 0.72),
                        )
                      else ...[
                        CircularProgressIndicator(
                          value: progressValue > 0 ? progressValue : null,
                          strokeWidth: 2.6,
                          backgroundColor: SoftUi.hairline(context),
                          color: accent,
                        ),
                        Text(
                          pct > 0 ? '${toArabicDigits(pct)}٪' : '×',
                          style: TextStyle(
                            fontSize: pct > 0 ? 8.5 : 10,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            )
          else if (downloaded)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.tealDeep.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Text(
                    'جاهزة',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.tealDeep,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: onSurface.withValues(alpha: 0.45),
                  ),
                  tooltip: 'حذف التنزيل',
                  onPressed: bulkBusy ? null : onDelete,
                ),
              ],
            )
          else
            TextButton(
              onPressed: bulkBusy ? null : onDownload,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                backgroundColor: state.failedSurahs.contains(surah.id)
                    ? Theme.of(context).colorScheme.error.withValues(alpha: 0.12)
                    : accent.withValues(alpha: 0.1),
                foregroundColor: state.failedSurahs.contains(surah.id)
                    ? Theme.of(context).colorScheme.error
                    : accent,
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                state.failedSurahs.contains(surah.id) ? 'إعادة' : 'تنزيل',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReciterPickerSheet extends StatefulWidget {
  const _ReciterPickerSheet({required this.currentId, required this.onPick});

  final String currentId;
  final ValueChanged<String> onPick;

  @override
  State<_ReciterPickerSheet> createState() => _ReciterPickerSheetState();
}

class _ReciterPickerSheetState extends State<_ReciterPickerSheet> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final normQ = normalizeArabicSearch(_query);
    final reciters = kReciters
        .where(
          (r) => normQ.isEmpty || normalizeArabicSearch(r.nameAr).contains(normQ),
        )
        .toList();

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.72,
      decoration: BoxDecoration(
        color: SoftUi.surface(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 10),
              decoration: BoxDecoration(
                color: SoftUi.hairline(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Text(
                    'اختر القارئ',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: onSurface.withValues(alpha: 0.85),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${toArabicDigits(kReciters.length)} قارئاً',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: onSurface.withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ),
            ),
            SoftSearchField(
              controller: _searchCtrl,
              hint: 'ابحث باسم القارئ...',
              onChanged: (value) => setState(() => _query = value.trim()),
              margin: const EdgeInsets.fromLTRB(20, 10, 20, 6),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: reciters.length,
                separatorBuilder: (_, _) => Divider(
                  height: 0.7,
                  thickness: 0.7,
                  indent: 48,
                  color: SoftUi.hairline(context),
                ),
                itemBuilder: (context, i) {
                  final r = reciters[i];
                  final selected = r.id == widget.currentId;
                  return InkWell(
                    onTap: () => widget.onPick(r.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Row(
                        children: [
                          ReciterAvatar(reciter: r, radius: 17),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.nameAr,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: selected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  r.mode == ReciterAudioMode.perSurahOnly
                                      ? 'سورة كاملة'
                                      : 'آية آية',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: onSurface.withValues(alpha: 0.45),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (selected)
                            Icon(
                              Icons.check_circle_rounded,
                              size: 20,
                              color: themeAccent(context),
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
      ),
    );
  }
}
