import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import 'clean_tasmee_screen.dart';
import 'hifz_mushaf_screen.dart';
import 'hifz_spaced_repetition.dart';
import 'quran_recitation_model_service.dart';

/// واجهة مراجعة وتثبيت الحفظ الذكية (المراجعة المتباعدة بالصفحة الكاملة + مصحف التثبيت)
class HifzReviewScreen extends ConsumerWidget {
  const HifzReviewScreen({super.key, this.planId, this.initialPage});

  final int? planId;
  final int? initialPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (initialPage != null) {
      return HifzMushafScreen(
        initialMode: HifzMushafMode.review,
        planId: planId,
        initialPage: initialPage,
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final modelPaths = ref.watch(quranAsrModelPathsProvider).asData?.value;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Scaffold(
      appBar: GradientAppBar(
        title: 'المراجعة المتباعدة',
        centerTitle: true,
        colors: isDark
            ? const [AppColors.greenDeep, AppColors.bgDark]
            : const [AppColors.green, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(
        child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TodayReviewSectionCard(
            onOpenPage: (page) => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => HifzMushafScreen(
                  initialMode: HifzMushafMode.review,
                  planId: planId,
                  initialPage: page,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          AppPrimaryButton(
            icon: Icons.menu_book_rounded,
            label: 'فتح مصحف المراجعة والتثبيت',
            expanded: true,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => HifzMushafScreen(
                  initialMode: HifzMushafMode.review,
                  planId: planId,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const CleanTasmeeScreen(),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.mic_none_rounded,
                  color: isDark ? AppColors.greenOnDark : AppColors.green,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'التسميع الصوتي المحلي بالصفحة الكاملة',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        modelPaths != null
                            ? 'نموذج ${modelPaths.variant.titleAr} جاهز للعمل دون إنترنت من أيقونة الميكروفون داخل مصحف الحفظ.'
                            : 'متاح من أيقونة الميكروفون داخل مصحف المراجعة — يُنزَّل لمرة واحدة ويعمل على جهازك دون إنترنت.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: onSurface.withValues(alpha: 0.72),
                        ),
                      ),
                    ],
                  ),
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
