import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/duroos_prefs.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../../core/theme/soft_ui.dart';
import 'duroos_lectures_screen.dart';
import 'duroos_models.dart';

export 'duroos_models.dart'
    show DuroosSource, kDuroosSources, DuroosCategoryIds;

String _formatSecs(int totalSeconds) {
  if (totalSeconds <= 0) return '00:00';
  final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
  final s = (totalSeconds % 60).toString().padLeft(2, '0');
  final h = totalSeconds ~/ 3600;
  if (h > 0) {
    final mRemainder = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    return '$h:$mRemainder:$s';
  }
  return '$m:$s';
}

/// شاشة الدروس والمحاضرات العلمية — نسخة أندلسية راقية:
/// تضم تبويبات: المكتبة الشاملة، المفضلة، وسجل الاستماع التفاعلي مع دقيقة التوقف
class DuroosScreen extends ConsumerStatefulWidget {
  const DuroosScreen({super.key, this.isStandalone = true});

  final bool isStandalone;

  @override
  ConsumerState<DuroosScreen> createState() => _DuroosScreenState();
}

class _DuroosScreenState extends ConsumerState<DuroosScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'all';
  int _mainTab = 0; // 0: المكتبة, 1: المفضلة, 2: سجل الاستماع

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  int _countFor(String category) =>
      kDuroosSources.where((s) => s.category == category).length;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final favorites = ref.watch(duroosFavoritesProvider);
    final history = ref.watch(duroosHistoryProvider);

    final body = Column(
      children: [
        // ١. المبدّل الرئيسي للتبويبات (المكتبة · المفضلة · السجل)
        Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isDark
                ? (Theme.of(context).cardTheme.color ?? AppColors.surfaceDark)
                : const Color(0xFFEAEFF2),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? AppColors.lineDark
                  : AppColors.line.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            children: [
              _buildMainTabItem(
                index: 0,
                label: 'المكتبة',
                icon: Icons.local_library_rounded,
                badgeCount: null,
                isDark: isDark,
              ),
              _buildMainTabItem(
                index: 1,
                label: 'المفضلة',
                icon: Icons.star_rounded,
                badgeCount: favorites.isNotEmpty ? favorites.length : null,
                isDark: isDark,
              ),
              _buildMainTabItem(
                index: 2,
                label: 'سجل الاستماع',
                icon: Icons.history_rounded,
                badgeCount: history.isNotEmpty ? history.length : null,
                isDark: isDark,
              ),
            ],
          ),
        ),

        // ٢. محتوى التبويب المختار
        Expanded(
          child: switch (_mainTab) {
            1 => _buildFavoritesTab(favorites, isDark, onSurface),
            2 => _buildHistoryTab(history, isDark, onSurface),
            _ => _buildLibraryTab(isDark),
          },
        ),
      ],
    );

    if (!widget.isStandalone) {
      return body;
    }

    return Scaffold(
      appBar: const GradientAppBar(
        title: 'الدروس والمحاضرات العلمية',
        colors: [AppColors.green, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(child: body),
    );
  }

  Widget _buildMainTabItem({
    required int index,
    required String label,
    required IconData icon,
    required int? badgeCount,
    required bool isDark,
  }) {
    final isSelected = _mainTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _mainTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark ? const Color(0xFF1B8A72) : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.2 : 0.05,
                      ),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected
                    ? (isDark ? Colors.white : const Color(0xFF1B8A72))
                    : (isDark ? Colors.white60 : const Color(0xFF64748B)),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: isSelected
                        ? (isDark ? Colors.white : const Color(0xFF1B8A72))
                        : (isDark ? Colors.white70 : const Color(0xFF64748B)),
                  ),
                ),
              ),
              if (badgeCount != null) ...[
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFFD4AF67)
                        : (isDark ? Colors.white24 : Colors.black12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isSelected
                          ? Colors.white
                          : (isDark ? Colors.white70 : Colors.black54),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLibraryTab(bool isDark) {
    final filteredSources = kDuroosSources.where((source) {
      final matchesQuery = _searchQuery.isEmpty ||
          source.title.contains(_searchQuery.trim()) ||
          source.subtitle.contains(_searchQuery.trim());
      final matchesCategory =
          _selectedCategory == 'all' || source.category == _selectedCategory;
      return matchesQuery && matchesCategory;
    }).toList();

    final spotlightSource = kDuroosSources.firstWhere(
      (s) => s.id == 'fiqh',
      orElse: () => kDuroosSources.first,
    );

    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 6)),
        SliverToBoxAdapter(
          child: _SpotlightCard(
            source: spotlightSource,
            onTap: () => _openSource(spotlightSource),
          ),
        ),
        SliverToBoxAdapter(
          child: SoftSearchField(
            controller: _searchCtrl,
            hint: 'ابحث عن عالِم، متن، شرح كتاب، أو موضوع...',
            onChanged: (q) => setState(() => _searchQuery = q),
          ),
        ),
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Row(
              children: [
                SoftPill(
                  label: 'الكل',
                  icon: Icons.all_inclusive_rounded,
                  selected: _selectedCategory == 'all',
                  onTap: () => setState(() => _selectedCategory = 'all'),
                ),
                const SizedBox(width: 8),
                SoftPill(
                  label: 'كبار العلماء',
                  icon: Icons.school_rounded,
                  selected: _selectedCategory == DuroosCategoryIds.scholars,
                  onTap: () => setState(
                    () => _selectedCategory = DuroosCategoryIds.scholars,
                  ),
                ),
                const SizedBox(width: 8),
                SoftPill(
                  label: 'شروح المتون',
                  icon: Icons.menu_book_rounded,
                  selected: _selectedCategory == DuroosCategoryIds.mutoon,
                  onTap: () => setState(
                    () => _selectedCategory = DuroosCategoryIds.mutoon,
                  ),
                ),
                const SizedBox(width: 8),
                SoftPill(
                  label: 'السيرة والفتاوى',
                  icon: Icons.history_edu_rounded,
                  selected:
                      _selectedCategory == DuroosCategoryIds.seerahGeneral,
                  onTap: () => setState(
                    () => _selectedCategory = DuroosCategoryIds.seerahGeneral,
                  ),
                ),
                if (_countFor(DuroosCategoryIds.recitations) > 0) ...[
                  const SizedBox(width: 8),
                  SoftPill(
                    label: 'تلاوات كاملة',
                    icon: Icons.record_voice_over_rounded,
                    selected:
                        _selectedCategory == DuroosCategoryIds.recitations,
                    onTap: () => setState(
                      () => _selectedCategory = DuroosCategoryIds.recitations,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SoftSectionTitle(
            title:
                _searchQuery.trim().isEmpty ? 'المكتبة الصوتية' : 'نتائج البحث',
            count: '${filteredSources.length}',
            icon: Icons.headphones_rounded,
            margin: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          ),
        ),
        if (filteredSources.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.school_outlined,
              message: 'لا توجد دروس أو علماء مطابقين للبحث',
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.76,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final source = filteredSources[index];
                return _SourceCard(
                  source: source,
                  onTap: () => _openSource(source),
                );
              }, childCount: filteredSources.length),
            ),
          ),
      ],
    );
  }

  Widget _buildFavoritesTab(
    List<DuroosFavoriteItem> favorites,
    bool isDark,
    Color onSurface,
  ) {
    if (favorites.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFD4AF67).withValues(alpha: 0.15),
                ),
                child: const Icon(
                  Icons.star_outline_rounded,
                  size: 38,
                  color: Color(0xFFD4AF67),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'قائمة المفضلة فارغة',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'يمكنك تمييز أي محاضرة بالضغط على أيقونة النجمة لتصل إليها هنا في أي وقت بكل سهولة.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: onSurface.withValues(alpha: 0.6),
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      itemCount: favorites.length,
      itemBuilder: (context, index) {
        final item = favorites[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? AppColors.lineDark : AppColors.line,
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 6,
            ),
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF1B8A72).withValues(alpha: 0.15),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Color(0xFF1B8A72),
                size: 24,
              ),
            ),
            title: Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13.5,
              ),
            ),
            subtitle: item.scholarName.isNotEmpty
                ? Text(
                    item.scholarName,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: onSurface.withValues(alpha: 0.6),
                    ),
                  )
                : null,
            trailing: IconButton(
              icon: const Icon(
                Icons.star_rounded,
                color: Color(0xFFD4AF67),
                size: 24,
              ),
              tooltip: 'إزالة من المفضلة',
              onPressed: () {
                ref.read(duroosFavoritesProvider.notifier).toggleFavorite(
                      id: item.id,
                      title: item.title,
                      scholarName: item.scholarName,
                    );
              },
            ),
            onTap: () => _playSavedItem(
              title: item.title,
              scholarName: item.scholarName,
              audioUrl: item.audioUrl,
              midadLessonId: item.midadLessonId,
              midadEntryType: item.midadEntryType,
              midadIsRecitation: item.midadIsRecitation,
              seekSeconds: 0,
            ),
          ),
        );
      },
    );
  }

  Widget _buildHistoryTab(
    List<DuroosHistoryItem> history,
    bool isDark,
    Color onSurface,
  ) {
    if (history.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1B8A72).withValues(alpha: 0.15),
                ),
                child: const Icon(
                  Icons.history_rounded,
                  size: 38,
                  color: Color(0xFF1B8A72),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'سجل الاستماع فارغ',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'المحاضرات التي تستمع إليها ستُسجل هنا تلقائياً مع الدقيقة التي توقفت عندها لتستأنف من نفس اللحظة.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: onSurface.withValues(alpha: 0.6),
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'سجل الدروس المستمع إليها (${history.length})',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: onSurface.withValues(alpha: 0.7),
              ),
            ),
            TextButton.icon(
              onPressed: () =>
                  ref.read(duroosHistoryProvider.notifier).clearHistory(),
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: const Text('مسح السجل', style: TextStyle(fontSize: 11.5)),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFC0392B),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (final item in history)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? AppColors.lineDark : AppColors.line,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                          if (item.scholarName.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              item.scholarName,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: onSurface.withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(
                          0xFF1B8A72,
                        ).withValues(alpha: 0.15),
                        foregroundColor: const Color(0xFF1B8A72),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _playSavedItem(
                        title: item.title,
                        scholarName: item.scholarName,
                        audioUrl: item.audioUrl,
                        midadLessonId: item.midadLessonId,
                        midadEntryType: item.midadEntryType,
                        midadIsRecitation: item.midadIsRecitation,
                        seekSeconds: item.positionSeconds,
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: Text(
                        'دقيقة ${_formatSecs(item.positionSeconds)}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: item.progress,
                    minHeight: 3.5,
                    backgroundColor: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.black.withValues(alpha: 0.08),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFF1B8A72),
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'مستمع حتى ${_formatSecs(item.positionSeconds)}',
                      style: TextStyle(
                        fontSize: 10,
                        color: onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                    if (item.totalDurationSeconds > 0)
                      Text(
                        'من إجمالي ${_formatSecs(item.totalDurationSeconds)}',
                        style: TextStyle(
                          fontSize: 10,
                          color: onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  void _openSource(DuroosSource source) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            DuroosLecturesScreen(source: source, title: source.title),
      ),
    );
  }

  void _playSavedItem({
    required String title,
    required String scholarName,
    String? audioUrl,
    int? midadLessonId,
    String midadEntryType = 'lesson',
    bool midadIsRecitation = false,
    required int seekSeconds,
  }) {
    DuroosSource? matchedSource;
    for (final src in kDuroosSources) {
      if (src.title == scholarName) {
        matchedSource = src;
        break;
      }
    }

    final targetSource = matchedSource ??
        DuroosSource(
          id: 'item_${title.hashCode}',
          title: scholarName.isNotEmpty ? scholarName : 'الدروس العلمية',
          subtitle: title,
          icon: Icons.school_rounded,
          kind: audioUrl != null
              ? DuroosSourceKind.islamweb
              : DuroosSourceKind.midad,
          category: DuroosCategoryIds.scholars,
        );

    final lecture = DuroosLecture(
      title: title,
      audioUrl: audioUrl,
      midadLessonId: midadLessonId,
      midadEntryType: midadEntryType,
      midadIsRecitation: midadIsRecitation,
    );

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DuroosLecturesScreen(
          source: targetSource,
          title: targetSource.title,
          initialLecture: lecture,
          initialSeekSeconds: seekSeconds,
        ),
      ),
    );
  }
}

/// بطاقة السلسلة المختارة
class _SpotlightCard extends StatelessWidget {
  const _SpotlightCard({required this.source, required this.onTap});

  final DuroosSource source;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final image = source.imageAsset;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 148,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (image != null)
                    Image.asset(
                      image,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                    )
                  else
                    _SourceFallback(icon: source.icon),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.bgDark.withValues(alpha: 0.25),
                          AppColors.bgDark.withValues(alpha: 0.58),
                          AppColors.bgDark.withValues(alpha: 0.94),
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    top: 14,
                    start: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppColors.gold.withValues(alpha: 0.45),
                        ),
                      ),
                      child: const Text(
                        'سلسلة مختارة',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.goldSoft,
                        ),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: 16,
                    end: 16,
                    bottom: 14,
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                source.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                source.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.78),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.gold,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: AppColors.surfaceDark,
                            size: 28,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// بطاقة عالِم أو سلسلة واحدة
class _SourceCard extends StatelessWidget {
  const _SourceCard({required this.source, required this.onTap});

  final DuroosSource source;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final image = source.imageAsset;
    final kindLabel = switch (source.kind) {
      DuroosSourceKind.islamweb => 'أرشيف إسلام ويب',
      DuroosSourceKind.rss => 'بودكاست رسمي',
      DuroosSourceKind.midad =>
        source.midadIsRecitation ? 'تلاوات خاشعة' : 'مكتبة مِداد',
    };

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Material(
        color: AppColors.surfaceDark,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (image != null)
                Image.asset(
                  image,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                )
              else
                _SourceFallback(icon: source.icon),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.bgDark.withValues(alpha: 0.22),
                      AppColors.bgDark.withValues(alpha: 0.55),
                      AppColors.bgDark.withValues(alpha: 0.95),
                    ],
                    stops: const [0.0, 0.45, 0.92],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      source.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            kindLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.goldSoft.withValues(alpha: 0.9),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.2),
                            ),
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceFallback extends StatelessWidget {
  const _SourceFallback({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.green, AppColors.greenDeep],
        ),
      ),
      child: Center(
        child: Icon(
          icon,
          size: 40,
          color: Colors.white.withValues(alpha: 0.55),
        ),
      ),
    );
  }
}
