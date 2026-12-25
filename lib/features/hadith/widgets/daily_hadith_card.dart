import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../data/daily_hadith_data.dart';

/// كرت متن الحديث الرئيسي بنمط v2 الفاخر:
/// - شريط المصدر والدرجة بالأعلى
/// - ورقة المتن التراثية بخط الأميري القرآني مع الزخرفة
/// - شريط الدرجة الملكي
/// - أزرار الإجراءات الأربعة (نسخ، مشاركة، بطاقة ستوري، وتحقق بالدرر)
String _formatNarratorWithHonorific(String raw) {
  var name = raw.trim();
  // تصحيح «أبو» بعد حرف الجر «عن» إلى «أبي» (الأسماء الخمسة مجرورة بالياء)
  if (name.startsWith('أبو ')) {
    name = 'أبي ${name.substring(4)}';
  }
  final hasHonorific =
      name.contains('رضي الله') ||
      name.contains('رحمه الله') ||
      name.contains('عليه السلام') ||
      name.contains('عليهم السلام');
  return hasHonorific ? 'عن $name' : 'عن $name رضي الله عنه';
}

class DailyHadithCard extends StatelessWidget {
  const DailyHadithCard({
    super.key,
    required this.hadith,
    required this.onCopy,
    this.onShare,
    this.onDesignCard,
    this.onVerifyDorar,
    this.fontSize = 21.0,
  });

  final DailyHadithItem hadith;
  final VoidCallback onCopy;
  final VoidCallback? onShare;
  final VoidCallback? onDesignCard;
  final VoidCallback? onVerifyDorar;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ١. شريط المصدر والدرجة
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : AppColors.paper,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? AppColors.lineDark : AppColors.line,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.04),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.greenOnDark.withValues(alpha: 0.16)
                      : AppColors.tealSoft,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.menu_book_rounded,
                  color: isDark ? AppColors.greenOnDark : AppColors.green,
                  size: 17,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hadith.source,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: onSurface,
                      ),
                    ),
                    Text(
                      _formatNarratorWithHonorific(hadith.narrator),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.greenOnDark.withValues(alpha: 0.18)
                      : AppColors.tealSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  hadith.grade,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: isDark ? AppColors.greenOnDark : AppColors.green,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // ٢. ورقة المتن الشريف المزخرفة
        Container(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF142420) : const Color(0xFFFFFDF7),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? AppColors.goldSoft.withValues(alpha: 0.25)
                  : const Color(0xFFE7D9BA),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ترويسة المتن
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 22,
                    height: 1,
                    color: AppColors.gold.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '— قَالَ رَسُولُ اللَّهِ ﷺ —',
                    style: TextStyle(
                      fontFamily: 'IBMPlexSansArabic',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: isDark ? AppColors.goldOnDark : AppColors.goldDeep,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 22,
                    height: 1,
                    color: AppColors.gold.withValues(alpha: 0.6),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // متن الحديث الشريف بخط الأميري القرآني
              Text(
                '« ${hadith.matn} »',
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontFamily: 'AmiriQuran',
                  fontSize: fontSize,
                  height: 2.15,
                  fontWeight: FontWeight.w600,
                  color: isDark ? const Color(0xFFF1ECE4) : const Color(0xFF1F3632),
                ),
              ),
              const SizedBox(height: 14),

              // الراوي
              Container(
                padding: const EdgeInsets.only(top: 8),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.1)
                          : const Color(0xFFE9DCC0),
                      width: 1,
                    ),
                  ),
                ),
                child: Text(
                  'أخرجه ${hadith.source}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'IBMPlexSansArabic',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.goldOnDark : AppColors.goldDeep,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // ٣. أزرار الإجراءات الأربعة
        Row(
          children: [
            Expanded(
              child: _ActionBtn(
                icon: Icons.copy_rounded,
                label: 'نسخ',
                color: isDark ? AppColors.greenOnDark : AppColors.tealDeep,
                onTap: onCopy,
              ),
            ),
            if (onShare != null) ...[
              const SizedBox(width: 6),
              Expanded(
                child: _ActionBtn(
                  icon: Icons.share_outlined,
                  label: 'مشاركة',
                  color: AppColors.blue,
                  onTap: onShare!,
                ),
              ),
            ],
            if (onDesignCard != null) ...[
              const SizedBox(width: 6),
              Expanded(
                child: _ActionBtn(
                  icon: Icons.palette_outlined,
                  label: 'بطاقة',
                  color: isDark ? AppColors.goldOnDark : AppColors.goldDeep,
                  onTap: onDesignCard!,
                ),
              ),
            ],
            if (onVerifyDorar != null) ...[
              const SizedBox(width: 6),
              Expanded(
                child: _ActionBtn(
                  icon: Icons.verified_outlined,
                  label: 'تحقق بالدرر',
                  color: AppColors.green,
                  onTap: onVerifyDorar!,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _ActionBtn extends StatelessWidget {
  const _ActionBtn({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: isDark ? AppColors.surfaceDark : AppColors.paper,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? AppColors.lineDark : AppColors.line,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
