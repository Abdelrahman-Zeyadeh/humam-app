import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/hadith/hadith_database.dart' show Hadith;
import '../../../core/data/hadith/hadith_providers.dart';
import '../../../core/data/hadith/hadith_repository.dart' show hadithMatnOnly;
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';

final _qiyamVirtueHadithProvider = FutureProvider<Hadith?>((ref) {
  return ref.watch(hadithRepositoryProvider).hadithByBookAndNumber(1, 1145);
});

/// بطاقة فضل قيام الليل وساعة السحر — تُعرض في صدارة الشاشة بإطار أندلسي هادئ.
class QiyamVirtueCard extends ConsumerWidget {
  const QiyamVirtueCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final hadithAsync = ref.watch(_qiyamVirtueHadithProvider);
    final hadith = hadithAsync.value;
    if (hadith == null) return const SizedBox.shrink();

    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      borderColor: goldColor.withValues(alpha: isDark ? 0.28 : 0.34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: goldColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: goldColor,
                  size: 15,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'فضل قيام الليل وساعة السحر',
                  style: TextStyle(
                    color: onSurface,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: goldColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'البخاري ١١٤٥',
                  style: TextStyle(
                    color: goldColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'عَنْ أَبِي هُرَيْرَةَ رضي الله عنه، أَنَّ رَسُولَ اللَّهِ صلى الله عليه وسلم قَالَ:\n${hadithMatnOnly(hadith.content)}',
            textDirection: TextDirection.rtl,
            style: TextStyle(
              color: onSurface.withValues(alpha: 0.88),
              fontSize: 13,
              height: 1.75,
            ),
          ),
        ],
      ),
    );
  }
}
