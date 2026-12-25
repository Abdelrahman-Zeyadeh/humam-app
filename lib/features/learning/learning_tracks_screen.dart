import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/hadith/hadith_providers.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import 'learning_track_data.dart';
import 'learning_track_models.dart';

/// حالة تقدّم المستخدم في مسار تعليمي (مجموعة الأيام المكتملة)
final _trackCompletedDaysProvider =
    FutureProvider.family<Set<int>, String>((ref, trackId) async {
  final sp = await SharedPreferences.getInstance();
  final raw = sp.getStringList('track_completed_$trackId');
  if (raw != null) {
    return raw.map((e) => int.tryParse(e) ?? 0).where((e) => e > 0).toSet();
  }
  final legacy = sp.getInt('track_progress_$trackId') ?? 1;
  return {for (var d = 1; d < legacy; d++) d};
});

/// تحميل أحاديث الأربعين النووية الكاملة (٤٢ حديثاً موثقاً) من قاعدة البيانات المحلية hadith.db
final _nawawiTrackLessonsProvider =
    FutureProvider<List<LearningLesson>>((ref) async {
  final repo = ref.watch(hadithRepositoryProvider);
  final hadiths = await repo.hadithsForBook(3, limit: 60);
  if (hadiths.isEmpty) return const [];
  return [
    for (var i = 0; i < hadiths.length; i++)
      LearningLesson(
        dayNumber: i + 1,
        title: 'الحديث ${i + 1} من الأربعين النووية',
        subtitle: 'الأربعون النووية · نص الحديث الكامل',
        mainContent: hadiths[i].content.replaceAll('<br>', '\n').trim(),
        practicalTakeaway:
            'تأمّل معاني هذا الحديث النبوي الشريف واختر عملاً واحداً تطبّقه اليوم في حياتك.',
        proofOrReference: 'الأربعون النووية (حديث رقم ${hadiths[i].hadithNumber})',
      ),
  ];
});

/// شاشة مسارات التعلم القصيرة (30 يوماً في السيرة، أسماء الله، الأربعين، التجويد)
class LearningTracksScreen extends ConsumerWidget {
  const LearningTracksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracks = LearningTrackRepository.getAllTracks();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Scaffold(
      appBar: const GradientAppBar(
        title: 'مسارات التعلم اليومية',
        colors: [AppColors.green, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            // رأس توضيحي هادئ
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? [AppColors.surface2Dark, AppColors.surfaceDark]
                      : [AppColors.paper2, AppColors.paper],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: (isDark ? AppColors.lineDark : AppColors.line)
                      .withValues(alpha: 0.8),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (isDark ? AppColors.greenOnDark : AppColors.tealDeep)
                          .withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.school_outlined,
                      color: isDark ? AppColors.greenOnDark : AppColors.tealDeep,
                      size: 24,
                    ),
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'خطوات صغيرة.. أثر يدوم',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '٣ إلى ٥ دقائق يومياً فقط لتعلم السيرة وأسماء الله الحسنى والحديث والتجويد بدون تشتت.',
                        style: TextStyle(
                          fontSize: 12,
                          color: onSurface.withValues(alpha: 0.65),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // بطاقات المسارات
          for (final track in tracks) ...[
            _TrackCard(track: track),
            const SizedBox(height: 12),
          ],
        ],
      ),
      ),
    );
  }
}

class _TrackCard extends ConsumerWidget {
  const _TrackCard({required this.track});
  final LearningTrack track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final completedAsync = ref.watch(_trackCompletedDaysProvider(track.id));
    final completedDays = completedAsync.value ?? const <int>{};
    final completedCount = completedDays.length;
    final nextDay = completedDays.isEmpty
        ? 1
        : List.generate(track.totalDays, (i) => i + 1).firstWhere(
            (d) => !completedDays.contains(d),
            orElse: () => track.totalDays,
          );
    final progressPct = (completedCount / track.totalDays).clamp(0.0, 1.0);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return AppCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => LearningLessonScreen(
                track: track,
                initialDay: nextDay,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: track.color.withValues(alpha: isDark ? 0.2 : 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(track.icon, color: track.color, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          track.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: onSurface.withValues(alpha: 0.6),
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // شريط التقدّم
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: progressPct,
                        minHeight: 6,
                        backgroundColor: (isDark ? Colors.white : Colors.black)
                            .withValues(alpha: 0.08),
                        valueColor: AlwaysStoppedAnimation(track.color),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '$completedCount / ${track.totalDays} يوم',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: track.color,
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

/// شاشة الدرس اليومي المنفرد ضمن المسار
class LearningLessonScreen extends ConsumerStatefulWidget {
  const LearningLessonScreen({
    super.key,
    required this.track,
    required this.initialDay,
  });

  final LearningTrack track;
  final int initialDay;

  @override
  ConsumerState<LearningLessonScreen> createState() =>
      _LearningLessonScreenState();
}

class _LearningLessonScreenState extends ConsumerState<LearningLessonScreen> {
  late int _selectedDay;

  @override
  void initState() {
    super.initState();
    _selectedDay = widget.initialDay.clamp(1, widget.track.totalDays);
  }

  List<LearningLesson> _effectiveLessons(WidgetRef ref) {
    if (widget.track.id == 'nawawi_40') {
      final dbLessons = ref.watch(_nawawiTrackLessonsProvider).asData?.value;
      if (dbLessons != null && dbLessons.isNotEmpty) return dbLessons;
    }
    return widget.track.lessons;
  }

  LearningLesson _lessonFrom(List<LearningLesson> lessons) {
    final idx = (_selectedDay - 1).clamp(0, lessons.length - 1);
    return lessons[idx];
  }

  Future<void> _completeCurrentLesson(int totalDays) async {
    final sp = await SharedPreferences.getInstance();
    final key = 'track_completed_${widget.track.id}';
    final existing = (sp.getStringList(key) ?? const [])
        .map((e) => int.tryParse(e) ?? 0)
        .where((e) => e > 0)
        .toSet()
      ..add(_selectedDay);
    await sp.setStringList(key, existing.map((e) => '$e').toList());
    ref.invalidate(_trackCompletedDaysProvider(widget.track.id));

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            existing.length < totalDays
                ? 'أحسنت! تم تسجيل إتمام اليوم $_selectedDay (${existing.length} من $totalDays)'
                : 'مبارك! أتممت هذا المسار المبارك كاملاً',
          ),
          backgroundColor: widget.track.color,
        ),
      );
      if (_selectedDay < totalDays) {
        setState(() {
          _selectedDay++;
        });
      }
    }
  }

  void _shareLesson(LearningLesson lesson) {
    final text = 'من مسار «${widget.track.title}» في تطبيق هُمَام:\n'
        '${lesson.title}\n\n'
        '${lesson.mainContent}\n\n'
        'الفائدة والتطبيق: ${lesson.practicalTakeaway}\n'
        '${lesson.proofOrReference != null ? "المرجع: ${lesson.proofOrReference}" : ""}';
    SharePlus.instance.share(ShareParams(text: text));
  }

  @override
  Widget build(BuildContext context) {
    final lessons = _effectiveLessons(ref);
    final lesson = _lessonFrom(lessons);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Scaffold(
      appBar: GradientAppBar(
        title: widget.track.title,
        colors: const [AppColors.green, AppColors.greenDeep],
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined, color: Colors.white),
            tooltip: 'مشاركة الدرس',
            onPressed: () => _shareLesson(lesson),
          ),
        ],
      ),
      body: IslamicPatternBackground(
        child: Column(
        children: [
          // شريط اختيار اليوم (أفقي سريع)
          Container(
            height: 48,
            margin: const EdgeInsets.symmetric(vertical: 8),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: lessons.length,
              itemBuilder: (context, idx) {
                final day = idx + 1;
                final isSelected = day == _selectedDay;
                return Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: ChoiceChip(
                    label: Text('اليوم $day'),
                    selected: isSelected,
                    selectedColor: widget.track.color,
                    labelStyle: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? Colors.white : onSurface,
                    ),
                    onSelected: (_) => setState(() => _selectedDay = day),
                  ),
                );
              },
            ),
          ),

          // تفاصيل الدرس
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
              children: [
                // بطاقة رأس الدرس
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: widget.track.color.withValues(alpha: isDark ? 0.16 : 0.08),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: widget.track.color.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: widget.track.color.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'اليوم ${lesson.dayNumber} من ${lessons.length}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: widget.track.color,
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              Icon(
                                Icons.timer_outlined,
                                size: 14,
                                color: onSurface.withValues(alpha: 0.5),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '٣ دقائق قراءة',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: onSurface.withValues(alpha: 0.5),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        lesson.title,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                      if (lesson.subtitle.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          lesson.subtitle,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: onSurface.withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // نص الدرس الأساسي
                AppCard(
                  padding: const EdgeInsets.all(18),
                  child: Text(
                    lesson.mainContent,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.7,
                      color: onSurface,
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // بطاقة الفائدة والتطبيق العملي
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.surface2Dark : AppColors.paper2,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: (isDark ? AppColors.goldOnDark : AppColors.goldDeep)
                          .withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.lightbulb_outline_rounded,
                            color: isDark ? AppColors.goldOnDark : AppColors.goldDeep,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'فائدة وتطبيق اليوم',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: isDark ? AppColors.goldOnDark : AppColors.goldDeep,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        lesson.practicalTakeaway,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color: onSurface,
                        ),
                      ),
                      if (lesson.proofOrReference != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'المصدر: ${lesson.proofOrReference}',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // زر اكتمال الدرس
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: widget.track.color,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.check_circle_outline, size: 20),
                  label: const Text(
                    'أكملت درس اليوم',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  onPressed: () => _completeCurrentLesson(lessons.length),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}
