import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// بطاقة قسم موحّدة لجسم شاشة قيام الليل (تسجيل/خطة الآيات/التذكير):
/// خلفية سطح فاخرة بإطار إسلامي ناعم وألوان مريحة للعين في الظلام.
class QiyamSectionCard extends StatelessWidget {
  const QiyamSectionCard({super.key, required this.child, this.accent});
  final Widget child;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final goldColor = isDark ? const Color(0xFFE2C078) : AppColors.goldDeep;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131D2A) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: (accent ?? goldColor).withValues(alpha: isDark ? 0.22 : 0.25),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (accent != null)
            Container(
              height: 3.5,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    accent!,
                    accent!.withValues(alpha: 0.4),
                  ],
                ),
              ),
            ),
          Padding(padding: const EdgeInsets.all(18), child: child),
        ],
      ),
    );
  }
}
