import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// بطاقة إحصائية فاخرة (الدورات المكتملة / إجمالي التسبيحات) بأعلى شاشة المسبحة:
/// بتدرج إسلامي ناعم، إطار مذهب خافت، وأيقونة دائرية مضيئة.
class TasbihStatBadge extends StatelessWidget {
  const TasbihStatBadge({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    required this.surface,
    required this.border,
    required this.fg,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final Color surface;
  final Color border;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final goldColor = isDark ? const Color(0xFFE2C078) : AppColors.goldDeep;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: goldColor.withValues(alpha: isDark ? 0.2 : 0.25),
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
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? [
                        goldColor.withValues(alpha: 0.25),
                        goldColor.withValues(alpha: 0.08),
                      ]
                    : [
                        accent.withValues(alpha: 0.14),
                        accent.withValues(alpha: 0.05),
                      ],
              ),
              shape: BoxShape.circle,
              border: Border.all(
                color: goldColor.withValues(alpha: 0.3),
                width: 0.8,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 18,
              color: isDark ? goldColor : accent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: fg.withValues(alpha: 0.65),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: isDark ? Colors.white : const Color(0xFF1C2B3A),
                    fontFamily: 'IBMPlexSansArabic',
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
