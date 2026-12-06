import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/hadith/hadith_database.dart' show Hadith;
import '../../../core/data/hadith/hadith_providers.dart';
import '../../../core/data/hadith/hadith_repository.dart' show hadithMatnOnly;
import '../../../core/theme/app_colors.dart';

final _qiyamVirtueHadithProvider = FutureProvider<Hadith?>((ref) {
  return ref.watch(hadithRepositoryProvider).hadithByBookAndNumber(1, 1145);
});

/// بطاقة فضل قيام الليل الفاخرة — إطار إسلامي ناعم وتنسيق مريح للقراءة
class QiyamVirtueCard extends ConsumerWidget {
  const QiyamVirtueCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final hadithAsync = ref.watch(_qiyamVirtueHadithProvider);
    final hadith = hadithAsync.value;
    if (hadith == null) return const SizedBox.shrink();

    final goldColor = isDark ? const Color(0xFFE2C078) : AppColors.goldDeep;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131D2A) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: goldColor.withValues(alpha: isDark ? 0.25 : 0.3),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: goldColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: goldColor,
                  size: 15,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'فضل قيام الليل وساعة السحر',
                style: TextStyle(
                  color: isDark ? Colors.white : const Color(0xFF1C2B3A),
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'عَنْ أَبِي هُرَيْرَةَ رضى الله عنه، أَنَّ رَسُولَ اللَّهِ صلى الله عليه وسلم:\n${hadithMatnOnly(hadith.content)}',
            textDirection: TextDirection.rtl,
            style: TextStyle(
              color: onSurface.withValues(alpha: 0.88),
              fontSize: 13,
              height: 1.7,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'رواه البخاري (١١٤٥) ومسلم (١٧٧٢)',
            style: TextStyle(
              color: onSurface.withValues(alpha: 0.45),
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
