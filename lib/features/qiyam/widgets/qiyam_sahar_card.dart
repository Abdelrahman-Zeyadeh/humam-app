import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/text/time_format.dart';
import '../../../core/theme/app_colors.dart';

/// بطاقة ساعة السحر والاستغفار المبارك:
/// ﴿وَبِالأَسْحَارِ هُمْ يَسْتَغْفِرُونَ﴾
/// تتضمن عداد استغفار تفاعلي مع ردود لمسية واضحة
class QiyamSaharCard extends StatefulWidget {
  const QiyamSaharCard({super.key});

  @override
  State<QiyamSaharCard> createState() => _QiyamSaharCardState();
}

class _QiyamSaharCardState extends State<QiyamSaharCard> {
  int _count = 0;
  static const int _targetCount = 70; // سنة النبي ﷺ في الاستغفار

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
    final progress = (_count / _targetCount).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131D28) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppColors.tealDeep.withValues(alpha: isDark ? 0.3 : 0.25),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ترويسة الآية القرآنية الكريمة
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.tealDeep.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.tealDeep,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '﴿وَبِالأَسْحَارِ هُمْ يَسْتَغْفِرُونَ﴾',
                  style: TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? const Color(0xFFFFD67A) : AppColors.goldDeep,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.goldDeep.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'الذاريات: ١٨',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.goldDeep,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // نص صيغة الاستغفار
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1B2836) : const Color(0xFFF7F5F0),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? AppColors.lineDark : AppColors.line,
              ),
            ),
            child: Column(
              children: [
                Text(
                  '«أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ الَّذِي لا إِلَهَ إِلا هُوَ الْحَيُّ الْقَيُّومُ وَأَتُوبُ إِلَيْهِ»',
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 15.5,
                    height: 1.8,
                    fontWeight: FontWeight.w700,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'ساعة السحر قبل الفجر هي أرجى ساعات إجابة الدعاء والمغفرة',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // شريط التقدم وزر التسبيح التفاعلي
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _increment,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.tealDeep, Color(0xFF1F5C54)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.tealDeep.withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.touch_app_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'استغفار: ${toArabicDigits(_count)} / ${toArabicDigits(_targetCount)}',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (_count > 0)
                IconButton(
                  tooltip: 'إعادة التعيين',
                  icon: const Icon(Icons.refresh_rounded),
                  color: onSurface.withValues(alpha: 0.6),
                  onPressed: _reset,
                ),
            ],
          ),

          if (progress > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                backgroundColor: isDark ? const Color(0xFF1B2836) : const Color(0xFFE8E4DA),
                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.tealDeep),
                minHeight: 5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
