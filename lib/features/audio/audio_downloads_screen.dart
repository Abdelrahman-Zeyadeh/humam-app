import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/quran/quran_database.dart';
import '../../core/data/quran/quran_providers.dart';
import '../../core/text/time_format.dart' show toArabicDigits;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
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

    ref.listen(audioDownloadControllerProvider.select((s) => s.errorMessage), (
      prev,
      next,
    ) {
      if (next != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(next)));
      }
    });

    return Scaffold(
      appBar: const GradientAppBar(
        title: 'تنزيل التلاوات',
        colors: [AppColors.tealDeep, AppColors.navy],
      ),
      body: Column(
        children: [
          SoftGroup(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            children: [
              _ReciterRow(
                reciter: reciter,
                onTap: () => _openReciterPicker(state.reciterId),
              ),
              _LiveListenRow(
                value: liveListen,
                onChanged: (value) => ref
                    .read(quranAudioControllerProvider.notifier)
                    .setLiveListenEnabled(value),
              ),
            ],
          ),
          _LibraryCard(
            state: state,
            onDownloadAll: controller.downloadAll,
            onCancel: controller.cancelBulk,
            onDeleteAll: () => _confirmDeleteAll(context, controller),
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
                  final matchesQuery =
                      _query.isEmpty ||
                      s.nameAr.contains(_query) ||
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
                        state: state,
                        onDownload: () => controller.downloadSurah(s.id),
                        onDelete: () => controller.deleteSurah(s.id),
                        onCancel: controller.cancelSingle,
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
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
  const _ReciterRow({required this.reciter, required this.onTap});

  final Reciter reciter;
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
                    reciter.mode == ReciterAudioMode.perSurahOnly
                        ? 'سورة كاملة في ملف واحد'
                        : 'آية آية · تلاوة مرتّلة',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: onSurface.withValues(alpha: 0.5),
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
              Icons.chevron_left_rounded,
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

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({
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

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 11),
      decoration: BoxDecoration(
        color: SoftUi.surface(context),
        borderRadius: BorderRadius.circular(SoftUi.radius),
        border: Border.all(color: SoftUi.hairline(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                toArabicDigits(downloaded),
                style: TextStyle(
                  fontSize: 24,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  color: allDone ? AppColors.tealDeep : onSurface,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 2, right: 4),
                child: Text(
                  '/ ١١٤ سورة',
                  style: TextStyle(
                    fontSize: 11,
                    color: onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ),
              const Spacer(),
              if (busy)
                Text(
                  '${toArabicDigits(state.bulkTotal == 0 ? 0 : ((state.bulkCompleted / state.bulkTotal) * 100).toInt())}%',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: themeAccent(context),
                  ),
                )
              else if (allDone)
                Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 15,
                      color: AppColors.tealDeep,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'مكتملة',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.tealDeep,
                      ),
                    ),
                  ],
                )
              else
                Text(
                  '${toArabicDigits(114 - downloaded)} متبقية',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: onSurface.withValues(alpha: 0.5),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: SoftUi.hairline(context),
              color: AppColors.tealDeep,
            ),
          ),
          if (busy) ...[
            const SizedBox(height: 9),
            Text(
              state.isBulkRunning
                  ? 'جارٍ تنزيل سورة ${toArabicDigits(state.currentSurah ?? "-")} · ${toArabicDigits(state.bulkCompleted + 1)} من ${toArabicDigits(state.bulkTotal)}'
                  : 'جارٍ تنزيل سورة ${toArabicDigits(state.currentSurah ?? "-")} (${toArabicDigits(((state.currentSurahProgress ?? 0) * 100).round())}%)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: state.currentSurahProgress ?? 0,
                minHeight: 3,
                backgroundColor: SoftUi.hairline(context),
                color: themeAccent(context),
              ),
            ),
          ],
          if (!busy && failed > 0) ...[
            const SizedBox(height: 8),
            Text(
              'تعذّر تنزيل ${toArabicDigits(failed)} سورة — تحقّق من الاتصال وأعد المحاولة',
              style: TextStyle(
                fontSize: 10.5,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              if (busy)
                TextButton.icon(
                  onPressed: onCancel,
                  icon: const Icon(Icons.pause_rounded, size: 17),
                  label: const Text('إيقاف مؤقت'),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: allDone || singleRunning ? null : onDownloadAll,
                  icon: const Icon(Icons.download_rounded, size: 17),
                  label: Text(
                    downloaded == 0
                        ? 'تنزيل الكل'
                        : failed > 0
                        ? 'إعادة المحاولة'
                        : 'إكمال التنزيل',
                  ),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              const Spacer(),
              if (!busy && downloaded > 0)
                TextButton(
                  onPressed: onDeleteAll,
                  style: TextButton.styleFrom(
                    foregroundColor: onSurface.withValues(alpha: 0.55),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('حذف الكل'),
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
    required this.state,
    required this.onDownload,
    required this.onDelete,
    required this.onCancel,
  });

  final Surah surah;
  final AudioDownloadState state;
  final VoidCallback onDownload;
  final VoidCallback onDelete;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = themeAccent(context);
    final downloaded = state.downloadedSurahs.contains(surah.id);
    final downloading = state.currentSurah == surah.id;
    final busy = state.isBulkRunning || state.currentSurah != null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: downloaded
                  ? AppColors.tealDeep.withValues(alpha: 0.1)
                  : accent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '${surah.id}',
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
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${toArabicDigits(surah.ayahCount)} آية',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: onSurface.withValues(alpha: 0.45),
                  ),
                ),
                if (downloading) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: state.currentSurahProgress,
                      minHeight: 5,
                      backgroundColor: SoftUi.hairline(context),
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    state.currentSurahProgress == null ||
                            state.currentSurahProgress == 0
                        ? 'جارٍ التحميل...'
                        : 'جارٍ التنزيل: ${toArabicDigits((state.currentSurahProgress! * 100).round())}%',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (downloading)
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(
                Icons.cancel_outlined,
                size: 21,
                color: Colors.redAccent,
              ),
              tooltip: 'إلغاء التنزيل',
              onPressed: onCancel,
            )
          else
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(
                downloaded
                    ? Icons.check_circle_rounded
                    : Icons.download_outlined,
                size: 21,
                color: downloaded
                    ? AppColors.tealDeep
                    : onSurface.withValues(alpha: 0.5),
              ),
              tooltip: downloaded ? 'حذف التنزيل' : 'تنزيل',
              onPressed: busy
                  ? null
                  : downloaded
                  ? onDelete
                  : onDownload,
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
    final reciters = kReciters
        .where((r) => _query.isEmpty || r.nameAr.contains(_query))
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
