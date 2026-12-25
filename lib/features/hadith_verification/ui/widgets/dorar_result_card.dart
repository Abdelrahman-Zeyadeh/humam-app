import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_card.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/search_highlight_text.dart';
import '../../../favorites/favorite_button.dart';
import '../../../favorites/favorites_providers.dart';
import '../../../shared/native_template_share_sheet.dart';
import '../../../story_maker/models/story_content.dart';
import '../../../story_maker/ui/ayah_story_maker_screen.dart';
import '../../models/dorar_hadith_result.dart';

/// بطاقة نتيجة واحدة **قابلة للطي** — النص (المتن) والدرجة يظهران أولاً
/// فقط، وبقية التفاصيل (الراوي/المحدث/المصدر/التخريج/التصنيفات/أزرار
/// الإجراءات) تظهر فقط بعد الضغط على البطاقة، بطلب صريح ("النص أولاً...
/// اذا كبست بتوسع"، مطابقة لتجربة تطبيقات تحقّق حديث مشابهة). **بلا أي
/// طلب شبكة إضافي عند التوسيع** — كل الحقول مُستخرَجة أصلاً دفعة وحدة من
/// نفس صفحة نتائج البحث (`DorarSearchService.parseSearchResults`)، فطلب
/// جلب منفصل لكل بطاقة عبر الـWebView الهش أصلاً (راجع توثيق
/// `DorarWebViewFetcher`) كان سيُبطئ التوسيع ويُضاعف نقاط فشل الشبكة بلا
/// أي معلومة جديدة فعلياً — "التوسيع" هون كشف لبيانات محلية جاهزة، لا
/// إعادة جلب.
///
/// انُتزِعت من `hadith_verification_screen.dart` (كانت ٨٧٠ سطراً بملف
/// واحد) لتطابق عادة المشروع بتجزئة الشاشات الكبيرة — راجع سجل commits
/// المشابهة (`daily_hadith_screen`, `qiyam_screen`, `groups_hub_screen`...).
class DorarResultCard extends StatefulWidget {
  const DorarResultCard({
    super.key,
    required this.result,
    required this.accent,
    required this.isDark,
    this.query = '',
    required this.onOpenFullPage,
    required this.onShare,
  });

  final DorarHadithResult result;
  final Color accent;
  final bool isDark;

  /// كلمة البحث — تُظلَّل داخل المتن بدل إعادة عرض النص بلا تمييز.
  final String query;
  final VoidCallback onOpenFullPage;
  final VoidCallback onShare;

  @override
  State<DorarResultCard> createState() => _DorarResultCardState();
}

class _DorarResultCardState extends State<DorarResultCard> {
  bool _expanded = false;

  Color _gradeColor(String? grade) {
    if (grade == null) return Colors.grey;
    if (grade.contains('صحيح')) return Colors.green.shade600;
    if (grade.contains('حسن')) return AppColors.goldDeep;
    if (grade.contains('ضعيف') ||
        grade.contains('منكر') ||
        grade.contains('باطل') ||
        grade.contains('موضوع') ||
        grade.contains('لا يصح') ||
        grade.contains('لا أصل له')) {
      return Colors.redAccent.shade200;
    }
    return Colors.blueGrey;
  }

  IconData _gradeIcon(String? grade) {
    if (grade == null) return Icons.help_outline_rounded;
    if (grade.contains('صحيح')) return Icons.check_circle_rounded;
    if (grade.contains('حسن')) return Icons.thumb_up_rounded;
    if (grade.contains('ضعيف') ||
        grade.contains('منكر') ||
        grade.contains('باطل') ||
        grade.contains('موضوع') ||
        grade.contains('لا يصح') ||
        grade.contains('لا أصل له')) {
      return Icons.cancel_rounded;
    }
    return Icons.info_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final isDark = widget.isDark;
    final gradeColor = _gradeColor(result.grade);
    final hasMoreDetails =
        result.narrator != null ||
        result.muhaddith != null ||
        result.source != null ||
        result.takhrij != null ||
        result.categories.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: AppCard.surface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppCard.border(context),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // شريط علوي رفيع بلون الدرجة مطابق لتصميم موسوعة الحديث
              Container(
                height: 3.5,
                color: gradeColor.withValues(alpha: 0.85),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (result.grade != null)
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: gradeColor.withValues(alpha: 0.13),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _gradeIcon(result.grade),
                                    size: 13.5,
                                    color: gradeColor,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      result.grade!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: gradeColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (result.muhaddith != null) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              result.muhaddith!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? Colors.white60
                                    : AppColors.inkSoft,
                              ),
                            ),
                          ),
                        ],
                        const Spacer(),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          padding: EdgeInsets.zero,
                          iconSize: 18,
                          tooltip: 'نسخ الحديث',
                          icon: Icon(
                            Icons.copy_rounded,
                            color: isDark ? Colors.white54 : AppColors.inkSoft,
                          ),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(
                                text:
                                    '${result.matn}\n\n[الراوي: ${result.narrator ?? 'غير محدد'} | المحدث: ${result.muhaddith ?? 'غير محدد'} | الدرجة: ${result.grade ?? 'غير محدد'}]',
                              ),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('تم نسخ الحديث بنجاح'),
                                  duration: Duration(seconds: 2),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          },
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          padding: EdgeInsets.zero,
                          iconSize: 18,
                          tooltip: 'مشاركة',
                          icon: Icon(
                            Icons.ios_share_rounded,
                            color: isDark ? Colors.white54 : AppColors.inkSoft,
                          ),
                          onPressed: widget.onShare,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SearchHighlightText(
                      text: result.matn,
                      query: widget.query,
                      maxLines: _expanded ? null : 5,
                      overflow: _expanded
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      highlightColor: widget.accent,
                      style: TextStyle(
                        fontFamily: 'AmiriQuran',
                        fontSize: 17.5,
                        height: 1.85,
                        fontWeight: FontWeight.w500,
                        color: isDark
                            ? const Color(0xFFE8EEF5)
                            : const Color(0xFF1E2835),
                      ),
                    ),
                    if (result.narrator != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'الراوي: ${result.narrator!}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white60 : AppColors.inkSoft,
                        ),
                      ),
                    ],
                    if (result.source != null || result.pageOrNumber != null) ...[
                      const SizedBox(height: 8),
                      Divider(
                        height: 1,
                        color: (isDark ? Colors.white : Colors.black)
                            .withValues(alpha: 0.06),
                      ),
                      const SizedBox(height: 8),
                      if (result.source != null)
                        _metaLine('المصدر:', result.source!, isDark),
                      if (result.pageOrNumber != null)
                        _metaLine('الصفحة أو الرقم:', result.pageOrNumber!, isDark),
                    ],
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeInOut,
                alignment: Alignment.topCenter,
                child: !_expanded
                    ? const SizedBox.shrink()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 14,
                            runSpacing: 6,
                            children: [
                              if (result.narrator != null)
                                _detailChip(
                                  Icons.person_rounded,
                                  result.narrator!,
                                  isDark,
                                ),
                              if (result.muhaddith != null)
                                _detailChip(
                                  Icons.school_rounded,
                                  result.muhaddith!,
                                  isDark,
                                ),
                              if (result.source != null)
                                _detailChip(
                                  Icons.menu_book_rounded,
                                  result.pageOrNumber != null
                                      ? '${result.source} (${result.pageOrNumber})'
                                      : result.source!,
                                  isDark,
                                ),
                            ],
                          ),
                          if (result.takhrij != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              'التخريج: ${result.takhrij}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white60 : AppColors.inkSoft,
                              ),
                            ),
                          ],
                          if (result.categories.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: result.categories.take(4).map((c) {
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? Colors.white10
                                        : Colors.black.withValues(alpha: 0.05),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    c,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? Colors.white70 : Colors.black87,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: widget.onOpenFullPage,
                                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                                  label: const Text(
                                    'الصفحة الكاملة',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: widget.accent,
                                    side: BorderSide(color: widget.accent.withValues(alpha: 0.5)),
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              // زر مشاركة كبطاقة بقالب التطبيق
                              IconButton.filledTonal(
                                onPressed: () {
                                  NativeTemplateShareSheet.showHadith(
                                    context,
                                    hadithText: result.matn,
                                    narrator: result.narrator,
                                    sourceBook: result.source ?? 'الدرر السنية',
                                    grade: result.grade,
                                    benefit: result.takhrij,
                                    shareText: result.shareText,
                                    onOpenStoryMaker: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => AyahStoryMakerScreen(
                                            initialContent: HadithContent(
                                              hadithText: result.matn,
                                              narrator:
                                                  result.narrator ?? 'غير محدد',
                                              sourceBook:
                                                  '${result.source ?? 'الدرر السنية'} · [${result.grade ?? ''}]',
                                              explanation: result.takhrij,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  );
                                },
                                icon: const Icon(Icons.image_outlined, size: 18),
                                tooltip: 'مشاركة البطاقة كصورة',
                              ),
                              const SizedBox(width: 8),
                              FavoriteToggleButton(
                                itemType: FavoriteItemTypes.dorarHadith,
                                itemKey: 'dorar_${result.matn.hashCode}_${result.source.hashCode}',
                                title: result.grade != null
                                    ? 'حديث (${result.grade})'
                                    : 'حديث من الدرر السنية',
                                bodyText: result.matn,
                                sourceMeta: [
                                  if (result.narrator != null && result.narrator!.isNotEmpty)
                                    'الراوي: ${result.narrator}',
                                  if (result.source != null && result.source!.isNotEmpty)
                                    result.source!,
                                  if (result.grade != null && result.grade!.isNotEmpty)
                                    result.grade!,
                                ].join(' · '),
                                iconSize: 19,
                              ),
                              const SizedBox(width: 4),
                              IconButton.filledTonal(
                                onPressed: widget.onShare,
                                icon: const Icon(Icons.share_rounded, size: 18),
                                tooltip: 'مشاركة الحديث',
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
              // إشارة قابلية الطي/الفتح — تظهر فقط لو فيه فعلاً تفاصيل
              // إضافية تستحق التوسيع (بعض النتائج بلا أي حقل إضافي أصلاً).
              if (hasMoreDetails) ...[
                const SizedBox(height: 6),
                Center(
                  child: AnimatedRotation(
                    duration: const Duration(milliseconds: 220),
                    turns: _expanded ? 0.5 : 0,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: (isDark ? Colors.white54 : AppColors.inkSoft),
                    ),
                  ),
                ),
              ],
            ],
          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metaLine(String label, String value, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$label ',
              style: TextStyle(
                fontFamily: 'IBMPlexSansArabic',
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: isDark ? Colors.white70 : AppColors.ink,
              ),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                fontFamily: 'IBMPlexSansArabic',
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white60 : AppColors.inkSoft,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailChip(IconData icon, String value, bool isDark) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 13,
          color: isDark ? Colors.white54 : AppColors.inkSoft,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white70 : AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}
