import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import 'learning_track_data.dart';
import 'learning_track_models.dart';

/// حالة تقدّم المستخدم في مسار تعليمي
final _trackProgressProvider =
    FutureProvider.family<int, String>((ref, trackId) async {
  final sp = await SharedPreferences.getInstance();
  return sp.getInt('track_progress_$trackId') ?? 1;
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
        colors: [Color(0xFF0F3B32), Color(0xFF08221D)],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // رأس توضيحي هادئ
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [const Color(0xFF13362E), const Color(0xFF0F1E24)]
                    : [const Color(0xFFE8F5F1), const Color(0xFFF9FBF8)],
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
                    color: AppColors.tealDeep.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.school_outlined,
                    color: AppColors.tealDeep,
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
    );
  }
}

class _TrackCard extends ConsumerWidget {
  const _TrackCard({required this.track});
  final LearningTrack track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentDayAsync = ref.watch(_trackProgressProvider(track.id));
    final currentDay = currentDayAsync.value ?? 1;
    final progressPct = (currentDay / track.totalDays).clamp(0.0, 1.0);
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
                initialDay: currentDay,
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
                    'اليوم $currentDay من ${track.totalDays}',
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

  LearningLesson get _currentLesson {
    final idx = (_selectedDay - 1).clamp(0, widget.track.lessons.length - 1);
    return widget.track.lessons[idx];
  }

  Future<void> _completeCurrentLesson() async {
    final sp = await SharedPreferences.getInstance();
    final next = (_selectedDay + 1).clamp(1, widget.track.totalDays);
    await sp.setInt('track_progress_${widget.track.id}', next);
    ref.invalidate(_trackProgressProvider(widget.track.id));

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _selectedDay < widget.track.totalDays
                ? 'أحسنت! أكملت درس اليوم بنجاح 🌟'
                : 'مبارك! أتممت هذا المسار المبارك كاملاً 🎉',
          ),
          backgroundColor: widget.track.color,
        ),
      );
      if (_selectedDay < widget.track.totalDays) {
        setState(() {
          _selectedDay++;
        });
      }
    }
  }

  void _shareLesson() {
    final lesson = _currentLesson;
    final text = '📖 من مسار «${widget.track.title}» في تطبيق هُمَام:\n'
        '✨ ${lesson.title}\n\n'
        '${lesson.mainContent}\n\n'
        '💡 الفائدة والتطبيق: ${lesson.practicalTakeaway}\n'
        '${lesson.proofOrReference != null ? "📚 المرجع: ${lesson.proofOrReference}" : ""}';
    SharePlus.instance.share(ShareParams(text: text));
  }

  @override
  Widget build(BuildContext context) {
    final lesson = _currentLesson;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Scaffold(
      appBar: GradientAppBar(
        title: widget.track.title,
        colors: const [Color(0xFF0F3B32), Color(0xFF08221D)],
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined, color: Colors.white),
            tooltip: 'مشاركة الدرس',
            onPressed: _shareLesson,
          ),
        ],
      ),
      body: Column(
        children: [
          // شريط اختيار اليوم (أفقي سريع)
          Container(
            height: 48,
            margin: const EdgeInsets.symmetric(vertical: 8),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: widget.track.totalDays,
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
                              'اليوم ${_currentLesson.dayNumber} من ${widget.track.totalDays}',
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
                    color: isDark ? const Color(0xFF16302A) : const Color(0xFFF9F7F1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.lightbulb_outline_rounded,
                            color: AppColors.gold,
                            size: 18,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'فائدة وتطبيق اليوم',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.gold,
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
                    'أكملت درس اليوم ✓',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  onPressed: _completeCurrentLesson,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
