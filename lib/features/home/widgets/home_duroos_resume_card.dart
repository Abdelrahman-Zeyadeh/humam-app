import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/duroos_prefs.dart';
import '../../duroos/duroos_audio_providers.dart';
import '../../duroos/duroos_lectures_screen.dart';
import '../../duroos/duroos_models.dart';

String _formatDuration(int totalSeconds) {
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

/// بطاقة استئناف الاستماع للدروس والمحاضرات في الشاشة الرئيسية
class HomeDuroosResumeCard extends ConsumerWidget {
  const HomeDuroosResumeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resumeItem = ref.watch(duroosResumeLectureProvider);
    if (resumeItem == null) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeLecture = ref.watch(activeDuroosLectureProvider);
    final isCurrentlyActive =
        activeLecture != null && activeLecture.playbackKey == resumeItem.id;

    final progressPercent = (resumeItem.progress * 100).round();

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: isDark
              ? [const Color(0xFF132B25), const Color(0xFF0F1E1A)]
              : [const Color(0xFFF0F8F5), const Color(0xFFE5F3EE)],
        ),
        border: Border.all(
          color: const Color(0xFFD4AF67).withValues(alpha: isDark ? 0.35 : 0.45),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _resumeLecture(context, ref, resumeItem),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. الشريط العلوي: شارة التذكير + النسبة المنجزة
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1B8A72).withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.headphones_rounded,
                            size: 14,
                            color: Color(0xFF1B8A72),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'أكمل من حيث توقفت',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD4AF67).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFFD4AF67).withValues(alpha: 0.4),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        '$progressPercent٪ منجز',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? const Color(0xFFE5C887) : const Color(0xFF8B6B23),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // 2. عنوان المحاضرة واسم الشيخ
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            resumeItem.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                          if (resumeItem.scholarName.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              resumeItem.scholarName,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.65)
                                    : const Color(0xFF475569),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    // زر الاستئناف الفوري
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [Color(0xFF1B8A72), Color(0xFF135D4D)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF1B8A72).withValues(alpha: 0.4),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(
                        isCurrentlyActive ? Icons.graphic_eq_rounded : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // 3. شريط التقدم الزمني
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: resumeItem.progress,
                    minHeight: 4.5,
                    backgroundColor: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.black.withValues(alpha: 0.08),
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFD4AF67)),
                  ),
                ),
                const SizedBox(height: 6),

                // 4. قراءة الدقائق والثواني بدقة
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'توقفت عند ${_formatDuration(resumeItem.positionSeconds)}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                      ),
                    ),
                    if (resumeItem.totalDurationSeconds > 0)
                      Text(
                        'من إجمالي ${_formatDuration(resumeItem.totalDurationSeconds)}',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF94A3B8),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _resumeLecture(
      BuildContext context, WidgetRef ref, DuroosHistoryItem item) {
    // العثور على مصدر المحاضرة أو استخدام مصدر افتراضي
    DuroosSource? matchedSource;
    for (final src in kDuroosSources) {
      if (src.title == item.scholarName) {
        matchedSource = src;
        break;
      }
    }

    final targetSource = matchedSource ??
        DuroosSource(
          id: 'resume_${item.id}',
          title: item.scholarName.isNotEmpty ? item.scholarName : 'الدروس العلمية',
          subtitle: item.title,
          icon: Icons.school_rounded,
          kind: item.audioUrl != null
              ? DuroosSourceKind.islamweb
              : DuroosSourceKind.midad,
          category: DuroosCategoryIds.scholars,
        );

    final lecture = DuroosLecture(
      title: item.title,
      audioUrl: item.audioUrl,
      midadLessonId: item.midadLessonId,
      midadEntryType: item.midadEntryType,
      midadIsRecitation: item.midadIsRecitation,
    );

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DuroosLecturesScreen(
          source: targetSource,
          title: targetSource.title,
          initialLecture: lecture,
          initialSeekSeconds: item.positionSeconds,
        ),
      ),
    );
  }
}
