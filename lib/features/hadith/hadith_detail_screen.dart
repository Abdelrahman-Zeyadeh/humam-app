import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/hadith/hadith_book_catalog.dart';
import '../../core/data/hadith/hadith_database.dart';
import '../../core/data/hadith/hadith_providers.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../mushaf/mushaf_settings.dart';
import '../favorites/favorite_button.dart';
import '../favorites/favorites_providers.dart';
import '../hadith_verification/ui/hadith_verification_screen.dart';
import '../shared/native_template_share_sheet.dart';
import '../story_maker/models/story_content.dart';
import '../story_maker/ui/ayah_story_maker_screen.dart';

String _cleanQueryForVerification(String content) {
  var text = content;
  final markers = [
    'قال رسول الله ﷺ:',
    'قال رسول الله ﷺ',
    'قال النبي ﷺ:',
    'قال النبي ﷺ',
    'سمعت رسول الله ﷺ يقول:',
    'عن النبي ﷺ قال:',
    'أنه قال:',
  ];
  for (final marker in markers) {
    final idx = text.indexOf(marker);
    if (idx != -1) {
      text = text.substring(idx + marker.length).trim();
      break;
    }
  }
  text = text.replaceAll(RegExp(r'[«»"“”\(\)\.]'), ' ').trim();
  final words = text.split(RegExp(r'\s+')).where((w) => w.length > 1).toList();
  if (words.length > 7) {
    return words.take(6).join(' ');
  }
  return text.isNotEmpty ? text : content;
}

final _hadithByIdProvider =
    FutureProvider.family<Hadith, (int bookId, int hadithId)>((ref, args) {
      return ref.watch(hadithRepositoryProvider).hadithById(args.$1, args.$2);
    });

class HadithDetailScreen extends ConsumerWidget {
  const HadithDetailScreen({
    super.key,
    required this.bookId,
    required this.hadithId,
  });

  final int bookId;
  final int hadithId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hadithAsync = ref.watch(_hadithByIdProvider((bookId, hadithId)));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseFontSize = ref.watch(tafsirFontSizeProvider);
    final fontSize = baseFontSize + 1.0;
    final book = hadithBookCatalogById(bookId);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF0B1B18) : AppColors.cream,
        appBar: GradientAppBar(
          title: 'الحديث الشريف',
          centerTitle: true,
          colors: const [AppColors.green, AppColors.greenDeep],
          actions: [
            if (hadithAsync.value case final h?)
              FavoriteToggleButton(
                itemType: FavoriteItemTypes.localHadith,
                itemKey: 'local_${bookId}_${h.id}',
                title: '${book.nameAr} · حديث ${h.hadithNumber}',
                bodyText: h.content,
                sourceMeta: book.nameAr,
                refId: bookId,
                refSubId: h.id,
                activeColor: AppColors.goldSoft,
                inactiveColor: Colors.white,
              ),
            IconButton(
              icon: const Icon(Icons.text_decrease_rounded, size: 20),
              tooltip: 'تصغير الخط',
              onPressed: () {
                ref
                    .read(tafsirFontSizeProvider.notifier)
                    .setSize(baseFontSize - 1.5);
              },
            ),
            IconButton(
              icon: const Icon(Icons.text_increase_rounded, size: 22),
              tooltip: 'تكبير الخط',
              onPressed: () {
                ref
                    .read(tafsirFontSizeProvider.notifier)
                    .setSize(baseFontSize + 1.5);
              },
            ),
          ],
        ),
        body: IslamicPatternBackground(
          child: hadithAsync.when(
          loading: () => const LoadingState(label: 'جارٍ تحميل الحديث…'),
          error: (e, _) => ErrorState(
            title: 'تعذّر تحميل الحديث',
            subtitle: 'تعذّرت قراءة الحديث من قاعدة البيانات المحلية، حاول مجدداً.',
            onRetry: () =>
                ref.invalidate(_hadithByIdProvider((bookId, hadithId))),
          ),
          data: (hadith) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                _SourceStrip(book: book, hadithNumber: hadith.hadithNumber),
                const SizedBox(height: 12),
                _HadithPaper(
                  content: hadith.content,
                  fontSize: fontSize,
                  isDark: isDark,
                  book: book,
                  hadithNumber: hadith.hadithNumber,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _ActionButton(
                        icon: Icons.copy_rounded,
                        label: 'نسخ',
                        color: AppColors.tealDeep,
                        onTap: () async {
                          await Clipboard.setData(
                            ClipboardData(text: hadith.content),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('نُسخ الحديث'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ActionButton(
                        icon: Icons.share_outlined,
                        label: 'مشاركة',
                        color: AppColors.blue,
                        onTap: () => SharePlus.instance.share(
                          ShareParams(
                            text:
                                '${hadith.content}\n\n[${book.nameAr} - حديث ${hadith.hadithNumber}]',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ActionButton(
                        icon: Icons.image_outlined,
                        label: 'بطاقة',
                        color: AppColors.goldDeep,
                        onTap: () => NativeTemplateShareSheet.showHadith(
                          context,
                          hadithText: hadith.content,
                          sourceBook: '${book.nameAr} · حديث ${hadith.hadithNumber}',
                          shareText: '${hadith.content}\n\n[${book.nameAr} - حديث ${hadith.hadithNumber}]\nتطبيق هُمَام',
                          onOpenStoryMaker: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => AyahStoryMakerScreen(
                                initialContent: HadithContent(
                                  hadithText: hadith.content,
                                  narrator: '',
                                  sourceBook: '${book.nameAr} · حديث ${hadith.hadithNumber}',
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => HadithVerificationScreen(
                          initialQuery: _cleanQueryForVerification(
                            hadith.content,
                          ),
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.verified_outlined, size: 18),
                    label: const Text(
                      'تحقق بالدرر',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.tealDeep,
                      side: BorderSide(
                        color: AppColors.tealDeep.withValues(alpha: 0.35),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'لا تصنيف صحّة لكل حديث بهذا المصدر — البخاري ومسلم "صحيحان" بمجملهما باتفاق العلماء',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.4),
                    fontSize: 10,
                    height: 1.5,
                  ),
                ),
              ],
            );
          },
        ),
        ),
      ),
    );
  }
}

class _SourceStrip extends StatelessWidget {
  const _SourceStrip({required this.book, required this.hadithNumber});

  final HadithBookCatalogEntry book;
  final int hadithNumber;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: AppColors.tealDeep.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.auto_stories_rounded,
                size: 14,
                color: AppColors.tealDeep,
              ),
              const SizedBox(width: 5),
              Text(
                book.nameAr,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.tealDeep,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'حديث $hadithNumber',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: onSurface.withValues(alpha: 0.5),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            book.authorAr,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.left,
            style: TextStyle(
              fontSize: 10.5,
              color: onSurface.withValues(alpha: 0.42),
            ),
          ),
        ),
      ],
    );
  }
}

class _HadithPaper extends StatelessWidget {
  const _HadithPaper({
    required this.content,
    required this.fontSize,
    required this.isDark,
    required this.book,
    required this.hadithNumber,
  });

  final String content;
  final double fontSize;
  final bool isDark;
  final HadithBookCatalogEntry book;
  final int hadithNumber;

  @override
  Widget build(BuildContext context) {
    final onPaper = isDark ? AppColors.inkOnDark : AppColors.ink;
    final muted = isDark ? AppColors.inkSoftOnDark : AppColors.inkSoft;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
          decoration: BoxDecoration(
            color: isDark ? AppColors.paperDark : const Color(0xFFFFFDF7),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? AppColors.goldSoft.withValues(alpha: 0.25)
                  : const Color(0xFFE7D9BA),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.05),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // كيكر ترويسة المتن
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 22,
                    height: 1,
                    color: AppColors.gold.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    '— قَالَ رَسُولُ اللَّهِ ﷺ —',
                    style: TextStyle(
                      fontFamily: 'IBMPlexSansArabic',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.goldDeep,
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

              SelectableText(
                content,
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontFamily: 'AmiriQuran',
                  color: onPaper,
                  fontSize: fontSize + 2.0,
                  height: 2.15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: Divider(
                      height: 0.7,
                      thickness: 0.7,
                      color: muted.withValues(alpha: 0.22),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    child: Text(
                      '${book.nameAr} · حديث $hadithNumber',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: muted.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Divider(
                      height: 0.7,
                      thickness: 0.7,
                      color: muted.withValues(alpha: 0.22),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // شريط الدرجة الملكي من تصميم v2
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? const [Color(0xFF262013), Color(0xFF1E1C16)]
                  : const [Color(0xFFFBF1DC), Color(0xFFF6E8C9)],
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? const Color(0xFF4A3C1C) : const Color(0xFFE9D6AB),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: isDark ? 0.12 : 0.75),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.verified_rounded,
                  size: 17,
                  color: AppColors.goldDeep,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${book.nameAr} · حديث $hadithNumber',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: isDark
                            ? AppColors.goldPale
                            : const Color(0xFF332A15),
                      ),
                    ),
                    Text(
                      book.authorAr,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? Colors.white60
                            : const Color(0xFF7F6525),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.goldDeep,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'مُعْتَمَد',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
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
    return Material(
      color: AppCard.surface(context),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppCard.border(context)),
          ),
          child: Column(
            children: [
              Icon(icon, size: 19, color: color),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.68),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
