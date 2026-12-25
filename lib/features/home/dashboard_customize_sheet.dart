import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/dashboard_prefs.dart';
import '../../core/theme/app_colors.dart';

/// نافذة سفلية مبسّطة لتخصيص بطاقات الواجهة الرئيسية (بدون تبويب السلاسل غير الفعّال).
class DashboardCustomizeSheet extends ConsumerWidget {
  const DashboardCustomizeSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeCards = ref.watch(dashboardCardsPrefsProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);

    return SafeArea(
      child: Container(
        height: MediaQuery.of(context).size.height * 0.72,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.dashboard_customize_outlined, color: accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'تخصيص البطاقات الرئيسية',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: onSurface,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    ref
                        .read(dashboardCardsPrefsProvider.notifier)
                        .resetToDefaults();
                  },
                  child: const Text(
                    'استعادة الافتراضي',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.separated(
                itemCount: kAvailableDashboardCards.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final card = kAvailableDashboardCards[index];
                  final isEnabled = activeCards.contains(card.key);

                  return SwitchListTile.adaptive(
                    value: isEnabled,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: (isDark ? AppColors.lineDark : AppColors.line)
                            .withValues(alpha: 0.7),
                      ),
                    ),
                    tileColor: (isDark ? Colors.white : Colors.black)
                        .withValues(alpha: 0.02),
                    activeThumbColor: accent,
                    secondary: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(card.icon, color: accent, size: 20),
                    ),
                    title: Text(
                      card.label,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: onSurface,
                      ),
                    ),
                    subtitle: Text(
                      card.description,
                      style: TextStyle(
                        fontSize: 11,
                        color: onSurface.withValues(alpha: 0.58),
                      ),
                    ),
                    onChanged: (_) => ref
                        .read(dashboardCardsPrefsProvider.notifier)
                        .toggle(card.key),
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
