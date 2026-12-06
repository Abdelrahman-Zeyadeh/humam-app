import 'package:flutter/material.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';

/// بطاقة قسم موحّدة لجسم شاشة قيام الليل — تستخدم سطح `AppCard` المتوافق
/// مع الوضع النهاري والزمردي الداكن وAMOLED.
class QiyamSectionCard extends StatelessWidget {
  const QiyamSectionCard({super.key, required this.child, this.accent});
  final Widget child;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultAccent = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    return AppCard(
      padding: const EdgeInsets.all(16),
      borderColor: (accent ?? defaultAccent).withValues(
        alpha: isDark ? 0.24 : 0.26,
      ),
      child: child,
    );
  }
}
