import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/user/user_database.dart';
import '../../core/text/arabic_normalizer.dart' show normalizeArabicSearch;
import '../../core/text/time_format.dart' show toArabicDigits;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../hadith/hadith_detail_screen.dart';
import '../mushaf/mushaf_settings.dart' show mushafJumpRequestProvider;
import '../shell/root_shell.dart' show rootTabIndexProvider;
import 'favorites_providers.dart';

/// شاشة المفضلة الشاملة بنظام المجلدات:
/// كل نوع (آيات، سور، أحاديث الدرر السنية، أحاديث الكتب المحلية، تفاسير)
/// له مجلده الافتراضي الخاص، مع إمكانية إنشاء مجلدات مخصّصة ونقل العناصر
/// بينها، وحفظ النصوص محلياً للعمل الكامل دون اتصال.
class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  int? _selectedFolderId;
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showCreateFolderDialog() async {
    final ctrl = TextEditingController();
    final created = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text(
            'مجلد مفضلة جديد',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'مثال: أدعية مختارة أو آيات السكينة',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('إنشاء'),
            ),
          ],
        ),
      ),
    );
    if (created == null || created.isEmpty) return;
    await ref.read(favoritesRepositoryProvider).createCustomFolder(created);
    ref.read(favoritesVersionProvider.notifier).bump();
  }

  Future<void> _showMoveSheet(Favorite item, List<FavoriteFolder> folders) async {
    final targetId = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppCard.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              const Text(
                'نقل إلى مجلد',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              for (final f in folders)
                ListTile(
                  leading: Icon(
                    FavoriteItemTypes.iconFor(f.itemType),
                    color: f.id == item.folderId
                        ? AppColors.teal
                        : AppColors.inkSoft,
                  ),
                  title: Text(
                    f.nameAr,
                    style: TextStyle(
                      fontWeight: f.id == item.folderId
                          ? FontWeight.w800
                          : FontWeight.w600,
                    ),
                  ),
                  trailing: f.id == item.folderId
                      ? const Icon(Icons.check_rounded, color: AppColors.teal)
                      : null,
                  onTap: () => Navigator.pop(ctx, f.id),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (targetId == null || targetId == item.folderId) return;
    await ref.read(favoritesRepositoryProvider).moveToFolder(item.id, targetId);
    ref.read(favoritesVersionProvider.notifier).bump();
  }

  void _openItem(Favorite item) {
    if (item.itemType == FavoriteItemTypes.ayah &&
        item.refId != null &&
        item.refSubId != null) {
      Navigator.of(context).popUntil((r) => r.isFirst);
      ref
          .read(mushafJumpRequestProvider.notifier)
          .request(page: item.refId!, ayahId: item.refSubId!);
      ref.read(rootTabIndexProvider.notifier).select(1);
      return;
    }
    if (item.itemType == FavoriteItemTypes.surah && item.refId != null) {
      Navigator.of(context).popUntil((r) => r.isFirst);
      ref
          .read(mushafJumpRequestProvider.notifier)
          .request(page: item.refId!, ayahId: item.refSubId ?? 0);
      ref.read(rootTabIndexProvider.notifier).select(1);
      return;
    }
    if (item.itemType == FavoriteItemTypes.localHadith &&
        item.refId != null &&
        item.refSubId != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => HadithDetailScreen(
            bookId: item.refId!,
            hadithId: item.refSubId!,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foldersAsync = ref.watch(favoriteFoldersProvider);
    final countsAsync = ref.watch(favoriteFolderCountsProvider);
    final itemsAsync = ref.watch(favoritesInFolderProvider(_selectedFolderId));
    final accent = themeAccent(context);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: GradientAppBar(
          title: 'المفضلة والمجلدات',
          centerTitle: true,
          colors: const [AppColors.tealDeep, AppColors.greenDeep],
          actions: [
            IconButton(
              icon: const Icon(Icons.create_new_folder_outlined),
              tooltip: 'مجلد جديد',
              onPressed: _showCreateFolderDialog,
            ),
          ],
        ),
        body: IslamicPatternBackground(
          child: Column(
            children: [
              // شريط المجلدات الأفقي
              foldersAsync.when(
                loading: () => const SizedBox(height: 52),
                error: (_, _) => const SizedBox.shrink(),
                data: (folders) {
                  final counts = countsAsync.value ?? const <int, int>{};
                  final total = counts.values.fold<int>(0, (a, b) => a + b);
                  return SizedBox(
                    height: 54,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                      children: [
                        _FolderChip(
                          label: 'الكل (${toArabicDigits(total)})',
                          icon: Icons.bookmarks_outlined,
                          selected: _selectedFolderId == null,
                          accent: accent,
                          isDark: isDark,
                          onTap: () => setState(() => _selectedFolderId = null),
                        ),
                        for (final f in folders)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(start: 8),
                            child: _FolderChip(
                              label:
                                  '${f.nameAr} (${toArabicDigits(counts[f.id] ?? 0)})',
                              icon: FavoriteItemTypes.iconFor(f.itemType),
                              selected: _selectedFolderId == f.id,
                              accent: accent,
                              isDark: isDark,
                              onTap: () =>
                                  setState(() => _selectedFolderId = f.id),
                              onLongPress: f.isDefault
                                  ? null
                                  : () async {
                                      final ok = await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          title: const Text('حذف المجلد'),
                                          content: Text(
                                            'سيتم حذف مجلد "${f.nameAr}" وإرجاع عناصره إلى مجلداتها الأصلية.',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, false),
                                              child: const Text('إلغاء'),
                                            ),
                                            FilledButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, true),
                                              child: const Text('حذف'),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (ok == true) {
                                        await ref
                                            .read(favoritesRepositoryProvider)
                                            .deleteCustomFolder(f.id);
                                        if (_selectedFolderId == f.id) {
                                          setState(
                                            () => _selectedFolderId = null,
                                          );
                                        }
                                        ref
                                            .read(
                                              favoritesVersionProvider.notifier,
                                            )
                                            .bump();
                                      }
                                    },
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),

              // حقل البحث داخل المفضلة
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _searchQuery = v.trim()),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'ابحث في المفضلة...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: AppCard.surface(context),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: AppCard.border(context)),
                    ),
                  ),
                ),
              ),

              // قائمة العناصر المحفوظة
              Expanded(
                child: itemsAsync.when(
                  loading: () =>
                      const LoadingState(label: 'جارٍ تحميل المفضلة…'),
                  error: (_, _) => ErrorState(
                    title: 'تعذّر قراءة المفضلة',
                    subtitle: 'حاول مجدداً بعد لحظات.',
                    onRetry: () => ref.invalidate(
                      favoritesInFolderProvider(_selectedFolderId),
                    ),
                  ),
                  data: (allItems) {
                    final norm = normalizeArabicSearch(_searchQuery);
                    final items = norm.isEmpty
                        ? allItems
                        : allItems.where((it) {
                            return normalizeArabicSearch(it.title)
                                    .contains(norm) ||
                                normalizeArabicSearch(it.bodyText)
                                    .contains(norm) ||
                                normalizeArabicSearch(it.sourceMeta ?? '')
                                    .contains(norm);
                          }).toList();

                    if (items.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.bookmark_border_rounded,
                                size: 46,
                                color: accent.withValues(alpha: 0.65),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'لا توجد عناصر محفوظة هنا بعد',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'أضف آية أو سورة أو حديثاً من الدرر أو الكتب أو تفسيراً ليظهر داخل مجلده تلقائياً.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.6),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    final folders =
                        foldersAsync.value ?? const <FavoriteFolder>[];
                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                      itemCount: items.length,
                      itemBuilder: (ctx, i) {
                        final item = items[i];
                        final canOpen =
                            (item.itemType == FavoriteItemTypes.ayah &&
                                item.refId != null) ||
                            (item.itemType == FavoriteItemTypes.surah &&
                                item.refId != null) ||
                            (item.itemType == FavoriteItemTypes.localHadith &&
                                item.refId != null &&
                                item.refSubId != null);

                        return AppCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: canOpen ? () => _openItem(item) : null,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      FavoriteItemTypes.iconFor(item.itemType),
                                      size: 16,
                                      color: accent,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: accent,
                                        ),
                                      ),
                                    ),
                                    if (item.sourceMeta != null &&
                                        item.sourceMeta!.isNotEmpty)
                                      Flexible(
                                        child: Text(
                                          item.sourceMeta!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface
                                                .withValues(alpha: 0.55),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                if (item.bodyText.trim().isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    item.bodyText,
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily:
                                          item.itemType ==
                                              FavoriteItemTypes.ayah
                                          ? 'AmiriQuran'
                                          : 'IBMPlexSansArabic',
                                      fontSize:
                                          item.itemType ==
                                              FavoriteItemTypes.ayah
                                          ? 17
                                          : 13.5,
                                      height: 1.75,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'نقل لمجلد',
                                      icon: const Icon(
                                        Icons.drive_file_move_outlined,
                                        size: 18,
                                      ),
                                      onPressed: () =>
                                          _showMoveSheet(item, folders),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'نسخ',
                                      icon: const Icon(
                                        Icons.copy_rounded,
                                        size: 17,
                                      ),
                                      onPressed: () async {
                                        await Clipboard.setData(
                                          ClipboardData(
                                            text:
                                                '${item.title}\n${item.bodyText}',
                                          ),
                                        );
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            behavior: SnackBarBehavior.floating,
                                            content: Text('نُسخ النص'),
                                          ),
                                        );
                                      },
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'مشاركة',
                                      icon: const Icon(
                                        Icons.share_outlined,
                                        size: 18,
                                      ),
                                      onPressed: () => SharePlus.instance.share(
                                        ShareParams(
                                          text:
                                              '${item.title}\n\n${item.bodyText}'
                                              '${item.sourceMeta != null ? '\n\n[${item.sourceMeta}]' : ''}',
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'إزالة',
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                        color: Colors.redAccent,
                                      ),
                                      onPressed: () async {
                                        await ref
                                            .read(favoritesRepositoryProvider)
                                            .removeFavoriteById(item.id);
                                        ref
                                            .read(
                                              favoritesVersionProvider.notifier,
                                            )
                                            .bump();
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FolderChip extends StatelessWidget {
  const _FolderChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.isDark,
    required this.onTap,
    this.onLongPress,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color accent;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: onLongPress,
      child: ChoiceChip(
        selected: selected,
        onSelected: (_) => onTap(),
        avatar: Icon(
          icon,
          size: 16,
          color: selected ? Colors.white : accent,
        ),
        label: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected
                ? Colors.white
                : (isDark ? Colors.white : AppColors.ink),
          ),
        ),
        selectedColor: accent,
        backgroundColor: AppCard.surface(context),
        side: BorderSide(
          color: selected ? accent : AppCard.border(context),
        ),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}
