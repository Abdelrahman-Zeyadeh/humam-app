import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';

/// بطاقة ساعة السحر والاستغفار المبارك:
/// ﴿وَبِالأَسْحَارِ هُمْ يَسْتَغْفِرُونَ﴾
class QiyamSaharCard extends StatefulWidget {
  const QiyamSaharCard({super.key});

  @override
  State<QiyamSaharCard> createState() => _QiyamSaharCardState();
}

class _QiyamSaharCardState extends State<QiyamSaharCard> {
  int _count = 0;
  static const int _targetCount = 70;

  void _increment() {
    HapticFeedback.lightImpact();
    setState(() => _count++);
  }

  void _reset() {
    HapticFeedback.selectionClick();
    setState(() => _count = 0);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = isDark ? AppColors.greenOnDark : AppColors.green;
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;
    final progress = (_count / _targetCount).clamp(0.0, 1.0);

    return AppCard(
      padding: const EdgeInsets.all(16),
      borderColor: accent.withValues(alpha: isDark ? 0.25 : 0.2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '﴿وَبِالأَسْحَارِ هُمْ يَسْتَغْفِرُونَ﴾',
                  style: TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: goldColor,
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
                  'ساعة السحر · الذاريات ١٨',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: goldColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surface2Dark : AppColors.paper2,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppCard.border(context)),
            ),
            child: Text(
              '«أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ الَّذِي لا إِلَهَ إِلا هُوَ الْحَيُّ الْقَيُّومُ وَأَتُوبُ إِلَيْهِ»',
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: 15,
                height: 1.75,
                fontWeight: FontWeight.w700,
                color: onSurface,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppPrimaryButton(
                  icon: Icons.touch_app_rounded,
                  label:
                      'استغفار السحر: ${toArabicDigits(_count)} / ${toArabicDigits(_targetCount)}',
                  onPressed: _increment,
                ),
              ),
              if (_count > 0) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'إعادة التعيين',
                  icon: const Icon(Icons.refresh_rounded),
                  color: onSurface.withValues(alpha: 0.6),
                  onPressed: _reset,
                ),
              ],
            ],
          ),
          if (progress > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                backgroundColor: isDark ? AppColors.lineDark : AppColors.line,
                valueColor: AlwaysStoppedAnimation<Color>(accent),
                minHeight: 5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
