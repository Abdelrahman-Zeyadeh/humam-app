import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/quran/quran_providers.dart';
import '../../core/data/user/hifz_prefs.dart';
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';

/// تقييم المستخدم (أو المدقق الصوتي مستقبلاً) لصفحة كاملة بعد التسميع.
enum PageReviewGrade {
  mastered('متقنة', 5),
  moderate('متوسطة', 3),
  needsRepeat('تحتاج إعادة', 1);

  const PageReviewGrade(this.labelAr, this.sm2Quality);
  final String labelAr;
  final int sm2Quality;
}

/// تصنيف صفحة الحفظ ضمن جدول المراجعة المتباعدة اليومي.
enum PageReviewBucket {
  newHifz('حفظ جديد'),
  nearReview('مراجعة قريبة'),
  farReview('مراجعة بعيدة');

  const PageReviewBucket(this.labelAr);
  final String labelAr;
}

/// سجل المراجعة المتباعدة SM-2 لصفحة مصحف كاملة (`1..604`).
class HifzPageReviewRecord {
  const HifzPageReviewRecord({
    required this.page,
    required this.nextReviewAt,
    this.lastReviewedAt,
    this.intervalDays = 0,
    this.easeFactor = 2.5,
    this.repetitions = 0,
    this.lastGrade,
  });

  final int page;
  final DateTime? lastReviewedAt;
  final DateTime nextReviewAt;
  final int intervalDays;
  final double easeFactor;
  final int repetitions;
  final PageReviewGrade? lastGrade;

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  bool isDueOn(DateTime now) {
    final today = dateOnly(now);
    final due = dateOnly(nextReviewAt);
    return !due.isAfter(today);
  }

  /// تصنيف الصفحة:
  /// - `newHifz`: لم تُراجَع بجدول التثبيت بعد أو ما زالت بالمرحلة التأسيسية (`intervalDays < 3` أو `repetitions <= 1`).
  /// - `nearReview`: فاصل بين ٣ و١٣ يوماً.
  /// - `farReview`: فاصل ١٤ يوماً فأكثر (تثبيت بعيد المدى).
  PageReviewBucket get bucket {
    if (lastReviewedAt == null || repetitions <= 1 || intervalDays < 3) {
      return PageReviewBucket.newHifz;
    }
    if (intervalDays < 14) {
      return PageReviewBucket.nearReview;
    }
    return PageReviewBucket.farReview;
  }

  /// تطبيق خوارزمية SM-2 المعدّلة على مستوى الصفحة الكاملة.
  /// [mistakeCount] مهيّأة لاستقبال نتيجة التسميع الصوتي في المرحلة ٤.
  HifzPageReviewRecord applyGrade(
    PageReviewGrade grade, {
    DateTime? now,
    int mistakeCount = 0,
  }) {
    final current = now ?? DateTime.now();
    final today = dateOnly(current);
    final q = (grade == PageReviewGrade.mastered && mistakeCount > 0)
        ? 4
        : grade.sm2Quality;

    final rawEf = easeFactor + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02));
    final nextEf = rawEf.clamp(1.3, 3.0);

    late final int nextRep;
    late final int nextInterval;

    if (grade == PageReviewGrade.needsRepeat || q < 3) {
      nextRep = 0;
      nextInterval = 1;
    } else {
      nextRep = repetitions + 1;
      if (nextRep == 1) {
        nextInterval = grade == PageReviewGrade.mastered ? 2 : 1;
      } else if (nextRep == 2) {
        nextInterval = grade == PageReviewGrade.mastered ? 6 : 3;
      } else {
        final effectiveFactor =
            grade == PageReviewGrade.moderate ? nextEf * 0.72 : nextEf;
        final base = intervalDays > 0 ? intervalDays : 6;
        nextInterval = (base * effectiveFactor).round().clamp(2, 180);
      }
    }

    return HifzPageReviewRecord(
      page: page,
      lastReviewedAt: today,
      nextReviewAt: today.add(Duration(days: nextInterval)),
      intervalDays: nextInterval,
      easeFactor: nextEf,
      repetitions: nextRep,
      lastGrade: grade,
    );
  }

  Map<String, dynamic> toJson() => {
        'page': page,
        'lastReviewedAt': lastReviewedAt?.toIso8601String(),
        'nextReviewAt': nextReviewAt.toIso8601String(),
        'intervalDays': intervalDays,
        'easeFactor': easeFactor,
        'repetitions': repetitions,
        'lastGrade': lastGrade?.name,
      };

  static HifzPageReviewRecord? fromJson(Map<String, dynamic> json) {
    final page = (json['page'] as num?)?.toInt();
    final nextRaw = json['nextReviewAt'];
    if (page == null || page < 1 || page > 604 || nextRaw is! String) {
      return null;
    }
    final nextAt = DateTime.tryParse(nextRaw);
    if (nextAt == null) return null;
    final lastRaw = json['lastReviewedAt'];
    final lastAt = lastRaw is String ? DateTime.tryParse(lastRaw) : null;
    final gradeName = json['lastGrade'] as String?;
    final grade = PageReviewGrade.values
        .where((g) => g.name == gradeName)
        .firstOrNull;
    return HifzPageReviewRecord(
      page: page,
      lastReviewedAt: lastAt,
      nextReviewAt: nextAt,
      intervalDays: (json['intervalDays'] as num?)?.toInt() ?? 0,
      easeFactor: ((json['easeFactor'] as num?)?.toDouble() ?? 2.5).clamp(
        1.3,
        3.0,
      ),
      repetitions: (json['repetitions'] as num?)?.toInt() ?? 0,
      lastGrade: grade,
    );
  }
}

/// نتيجة تقسيم «مراجعة اليوم» المتباعدة حسب مرحلة الصفحة.
class TodayReviewBreakdown {
  const TodayReviewBreakdown({
    required this.newHifz,
    required this.nearReview,
    required this.farReview,
    required this.totalTracked,
  });

  final List<HifzPageReviewRecord> newHifz;
  final List<HifzPageReviewRecord> nearReview;
  final List<HifzPageReviewRecord> farReview;
  final int totalTracked;

  int get totalDue => newHifz.length + nearReview.length + farReview.length;
  bool get isEmpty => totalDue == 0;
}

TodayReviewBreakdown buildTodayReviewBreakdown(
  Map<int, HifzPageReviewRecord> records, {
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  final newHifz = <HifzPageReviewRecord>[];
  final nearReview = <HifzPageReviewRecord>[];
  final farReview = <HifzPageReviewRecord>[];

  final sorted = records.values.toList()..sort((a, b) => a.page.compareTo(b.page));
  for (final r in sorted) {
    if (!r.isDueOn(current)) continue;
    switch (r.bucket) {
      case PageReviewBucket.newHifz:
        newHifz.add(r);
        break;
      case PageReviewBucket.nearReview:
        nearReview.add(r);
        break;
      case PageReviewBucket.farReview:
        farReview.add(r);
        break;
    }
  }

  return TodayReviewBreakdown(
    newHifz: newHifz,
    nearReview: nearReview,
    farReview: farReview,
    totalTracked: records.length,
  );
}

/// مخزن المراجعة المتباعدة على مستوى الصفحة الكاملة.
class HifzSpacedRepetitionStore {
  static const String _prefKey = 'hifz_page_sm2_reviews_v1';

  static Future<Map<int, HifzPageReviewRecord>> loadAll([
    SharedPreferences? sp,
  ]) async {
    try {
      final prefs = sp ?? await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final out = <int, HifzPageReviewRecord>{};
      for (final entry in decoded.entries) {
        final rawMap = entry.value;
        if (rawMap is Map) {
          final rec = HifzPageReviewRecord.fromJson(
            Map<String, dynamic>.from(rawMap),
          );
          if (rec != null) out[rec.page] = rec;
        }
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveAll(
    Map<int, HifzPageReviewRecord> records, [
    SharedPreferences? sp,
  ]) async {
    final prefs = sp ?? await SharedPreferences.getInstance();
    final encoded = jsonEncode({
      for (final e in records.entries) '${e.key}': e.value.toJson(),
    });
    await prefs.setString(_prefKey, encoded);
  }

  static Future<void> seedPagesIfAbsent(
    Iterable<int> pages, {
    DateTime? now,
    SharedPreferences? sp,
  }) async {
    final current = HifzPageReviewRecord.dateOnly(now ?? DateTime.now());
    final all = await loadAll(sp);
    var changed = false;
    for (final p in pages) {
      if (p < 1 || p > 604) continue;
      if (!all.containsKey(p)) {
        all[p] = HifzPageReviewRecord(page: p, nextReviewAt: current);
        changed = true;
      }
    }
    if (changed) {
      await saveAll(all, sp);
    }
  }

  /// يسجّل تقييم المستخدم لصفحة كاملة بعد التسميع ويحدّث الفاصل الزمني SM-2.
  static Future<HifzPageReviewRecord> recordEvaluation(
    int page,
    PageReviewGrade grade, {
    DateTime? now,
    int mistakeCount = 0,
    SharedPreferences? sp,
  }) async {
    final current = now ?? DateTime.now();
    final all = await loadAll(sp);
    final existing =
        all[page] ??
        HifzPageReviewRecord(
          page: page,
          nextReviewAt: HifzPageReviewRecord.dateOnly(current),
        );
    final updated = existing.applyGrade(
      grade,
      now: current,
      mistakeCount: mistakeCount,
    );
    all[page] = updated;
    await saveAll(all, sp);
    return updated;
  }
}

class HifzSpacedReviewVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final hifzSpacedReviewVersionProvider =
    NotifierProvider<HifzSpacedReviewVersionNotifier, int>(
      HifzSpacedReviewVersionNotifier.new,
    );

/// يبني قائمة «مراجعة اليوم» المتباعدة ويبذر تلقائياً الصفحات المتقنة أو المحفوظة غير المجدولة بعد.
final hifzTodayReviewQueueProvider = FutureProvider<TodayReviewBreakdown>((
  ref,
) async {
  ref.watch(hifzVersionProvider);
  ref.watch(hifzSpacedReviewVersionProvider);

  final hifzPrefs = ref.watch(hifzPrefsProvider);
  final quranRepo = ref.watch(quranRepositoryProvider);
  final mastery = await hifzPrefs.allMasteryMap();

  final pagesToSeed = <int>{};
  for (final plan in hifzPrefs.plans) {
    if (plan.currentAyahId > plan.fromAyahId) {
      final ayahs =
          await quranRepo.ayahsInIdRange(plan.fromAyahId, plan.currentAyahId);
      for (final a in ayahs) {
        pagesToSeed.add(a.page);
      }
    } else {
      final firstAyah = await quranRepo.ayahById(plan.fromAyahId);
      pagesToSeed.add(firstAyah.page);
    }
  }
  for (final entry in mastery.entries) {
    if (entry.value == 'mastered' || entry.value == 'needsReview') {
      try {
        final a = await quranRepo.ayahById(entry.key);
        pagesToSeed.add(a.page);
      } catch (_) {}
    }
  }

  if (pagesToSeed.isNotEmpty) {
    await HifzSpacedRepetitionStore.seedPagesIfAbsent(pagesToSeed);
  }
  final all = await HifzSpacedRepetitionStore.loadAll();
  return buildTodayReviewBreakdown(all);
});

/// بطاقة قسم «مراجعة اليوم» المقسّم بوضوح إلى: حفظ جديد / مراجعة قريبة / مراجعة بعيدة.
class TodayReviewSectionCard extends ConsumerWidget {
  const TodayReviewSectionCard({
    super.key,
    required this.onOpenPage,
    this.compact = false,
  });

  final void Function(int page) onOpenPage;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queueAsync = ref.watch(hifzTodayReviewQueueProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = themeAccent(context);

    return queueAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (queue) {
        if (queue.totalTracked == 0) {
          if (compact) return const SizedBox.shrink();
          return AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Icon(Icons.auto_awesome_outlined, color: accent, size: 28),
                const SizedBox(height: 8),
                Text(
                  'مراجعة اليوم المتباعدة',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'ابدأ خطة حفظ أو قيّم صفحتك بعد التسميع لتظهر لك صفحات «حفظ جديد / مراجعة قريبة / مراجعة بعيدة» تلقائياً هنا.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: onSurface.withValues(alpha: 0.68),
                  ),
                ),
              ],
            ),
          );
        }

        return AppCard(
          padding: EdgeInsets.all(compact ? 12 : 16),
          borderColor: accent.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Icon(Icons.event_repeat_rounded, size: 18, color: accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'مراجعة اليوم (التكرار المتباعد)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                        Text(
                          queue.isEmpty
                              ? 'أتممت جميع الصفحات المستحقة اليوم'
                              : '${toArabicDigits(queue.totalDue)} صفحة مستحقة للمراجعة اليوم',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: queue.isEmpty
                                ? (isDark ? AppColors.greenOnDark : AppColors.green)
                                : onSurface.withValues(alpha: 0.68),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (!queue.isEmpty) ...[
                const SizedBox(height: 12),
                _BucketReviewRow(
                  label: 'حفظ جديد',
                  subtitle: 'صفحات حديثة التثبيت',
                  color: AppColors.teal,
                  records: queue.newHifz,
                  onTapPage: onOpenPage,
                ),
                const SizedBox(height: 8),
                _BucketReviewRow(
                  label: 'مراجعة قريبة',
                  subtitle: 'فاصل ٣ إلى ١٣ يوماً',
                  color: AppColors.blue,
                  records: queue.nearReview,
                  onTapPage: onOpenPage,
                ),
                const SizedBox(height: 8),
                _BucketReviewRow(
                  label: 'مراجعة بعيدة',
                  subtitle: 'تثبيت ١٤ يوماً فأكثر',
                  color: AppColors.purple,
                  records: queue.farReview,
                  onTapPage: onOpenPage,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _BucketReviewRow extends StatelessWidget {
  const _BucketReviewRow({
    required this.label,
    required this.subtitle,
    required this.color,
    required this.records,
    required this.onTapPage,
  });

  final String label;
  final String subtitle;
  final Color color;
  final List<HifzPageReviewRecord> records;
  final void Function(int page) onTapPage;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.14 : 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$label · $subtitle',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: onSurface,
                  ),
                ),
              ),
              Text(
                '${toArabicDigits(records.length)} صفحة',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
          if (records.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final r in records.take(6))
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    avatar: Icon(Icons.menu_book_rounded, size: 14, color: color),
                    label: Text(
                      'ص ${toArabicDigits(r.page)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                      ),
                    ),
                    onPressed: () => onTapPage(r.page),
                  ),
                if (records.length > 6)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Text(
                      '+${toArabicDigits(records.length - 6)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
