import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:share_plus/share_plus.dart';

import '../../core/services/github_update_service.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';

/// شاشة عن التطبيق والتوثيق والشفافية والتراخيص وسياسة الخصوصية
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Scaffold(
      appBar: const GradientAppBar(
        title: 'عن هُمَام والمصادر',
        centerTitle: true,
        colors: [AppColors.green, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
        children: [
          // بطاقة الهوية والشعار
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: isDark
                    ? [const Color(0xFF0E4D40), const Color(0xFF082E26)]
                    : [
                        const Color(0xFF0E4D40),
                        const Color(0xFF156956),
                        const Color(0xFF09352B),
                      ],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: const Color(0xFFD4AF67).withValues(alpha: 0.45),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0E4D40).withValues(alpha: 0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFFD4AF67),
                      width: 1.8,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.asset(
                      'assets/icon/icon.png',
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'تطبيق هُمَام',
                  style: TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'رفيقك اليومي للقرآن والعبادات • خفيف وسريع ومريح',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'الإصدار 1.0.14 (نسخة هُمَام)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFFFE082),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // فلسفة هُمَام
          _sectionTitle('فلسفة ورؤية التطبيق'),
          _CardContainer(
            isDark: isDark,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _FeatureBullet(
                  icon: Icons.offline_pin_outlined,
                  title: 'محلي بالكامل (Offline-First)',
                  desc:
                      'المصحف، المواقيت، الأذكار، والتفاسير تعمل بالكامل بدون إنترنت في المساجد والسفر.',
                ),
                _FeatureBullet(
                  icon: Icons.speed_rounded,
                  title: 'أداء فائق واستجابة لحظية',
                  desc:
                      'بناء تقني متطور بدون أي إعلانات مزعجة وبلا استهلاك للبطارية أو الذاكرة.',
                ),
                _FeatureBullet(
                  icon: Icons.shield_outlined,
                  title: 'خصوصية وأمان 100%',
                  desc:
                      'بياناتك المحلية محفوظة على جهازك، مع مزامنة سحابية اختيارية بالكامل عند تسجيل الدخول، والميكروفون في التسميع يُعالج محلياً على الجهاز ولا يُرفع أبداً.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // المصادر الدينية المعتمدة
          _sectionTitle('المصادر والبيانات المعتمدة'),
          _CardContainer(
            isDark: isDark,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SourceItem(
                  title: 'المصحف الشريف وخطوط QCF v2',
                  source:
                      'مجمع الملك فهد لطباعة المصحف الشريف بالمدينة المنورة برواية حفص عن عاصم (مصحف المدينة النبوية 604 صفحات).',
                ),
                const Divider(height: 20),
                _SourceItem(
                  title: 'التفاسير والعلوم القرآنية',
                  source:
                      'التفسير الميسر (مجمع الملك فهد)، تفسير السعدي، تفسير ابن كثير، تفسير الطبري (جامع البيان)، تفسير القرطبي (الجامع لأحكام القرآن)، تفسير البغوي (معالم التنزيل)، أضواء البيان (الشنقيطي)، تفسير ابن عثيمين، المختصر في التفسير، وتفسير الجلالين — إضافة إلى إعراب القرآن (الجدول لمحمود صافي، ودرويش، والإعراب الميسر) ومعاني الكلمات وغريب القرآن.',
                ),
                const Divider(height: 20),
                _SourceItem(
                  title: 'موسوعة الأحاديث النبوية',
                  source:
                      'صحيح البخاري، صحيح مسلم، سنن أبي داود، جامع الترمذي، سنن النسائي، سنن ابن ماجه، وموطأ مالك، مع توثيق الأبواب والأرقام.',
                ),
                const Divider(height: 20),
                _SourceItem(
                  title: 'الأذكار والمأثورات',
                  source:
                      'أذكار اليوم والليلة مستخرجة من الأحاديث النبوية الصحيحة والمحققة (صحيح الكلم الطيب، حصن المسلم).',
                ),
                const Divider(height: 20),
                _SourceItem(
                  title: 'حساب مواقيت الصلاة والقبلة',
                  source:
                      'معادلات فلكية دقيقة معتمدة وفق تقويم أم القرى بمكة المكرمة، رابطة العالم الإسلامي، والهيئات الفلكية الرسمية (عبر حزمة adhan_dart).',
                ),
                const Divider(height: 20),
                _SourceItem(
                  title: 'محرّك التسميع والخدمات والمشاريع المفتوحة',
                  source:
                      'محرّك التسميع الصوتي المحلي Golden-Quran/tasmee-engine (مرخّص تحت CC BY-SA 4.0) · نماذج وخطوط Tarteel AI / QUL · التلاوات من EveryAyah وMp3Quran · التحقق من الحديث عبر الدرر السنية (dorar.net) · الدروس عبر إسلام ويب ومداد · الخطوط العربية (Amiri وIBM Plex Sans Arabic تحت SIL OFL 1.1) · صور العلماء من Wikimedia Commons.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // التراخيص والمصادر المفتوحة
          _sectionTitle('التراخيص والبرمجيات'),
          _CardContainer(
            isDark: isDark,
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.source_outlined,
                    color: Color(0xFF2E8071),
                  ),
                  title: const Text(
                    'تراخيص المكتبات مفتوحة المصدر',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  subtitle: const Text(
                    'استعراض حزم وتراخيص Flutter و Dart المستخدمة في البناء',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: 'هُمَام',
                    applicationVersion: '1.0.14',
                    applicationIcon: const Padding(
                      padding: EdgeInsets.all(8.0),
                      child: Icon(
                        Icons.menu_book_rounded,
                        color: AppColors.goldDeep,
                        size: 36,
                      ),
                    ),
                  ),
                ),
                const Divider(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.system_update_rounded,
                    color: AppColors.goldDeep,
                  ),
                  title: const Text(
                    'التحقق من التحديثات',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  subtitle: const Text(
                    'التنزيل والتثبيت المباشر لآخر إصدار بدون فتح المتصفح',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => GithubUpdateService.instance.checkForUpdate(
                    context,
                    manual: true,
                  ),
                ),
                const Divider(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.share_outlined,
                    color: AppColors.infoBlue,
                  ),
                  title: const Text(
                    'مشاركة التطبيق واحتساب الأجر',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  subtitle: const Text(
                    'الدال على الخير كفاعله، شارك تطبيق هُمَام مع من تحب',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    SharePlus.instance.share(
                      ShareParams(
                        text:
                            'تطبيق «هُمَام» — رفيقك اليومي للقرآن ومواقيت الصلاة والأذكار، خفيف وسريع وبلا إنترنت ولا إعلانات',
                      ),
                    );
                  },
                ),
                const Divider(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.rate_review_outlined,
                    color: Color(0xFFD4AF37),
                  ),
                  title: const Text(
                    'تقييم التطبيق على المتجر',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  subtitle: const Text(
                    'تقييمك الإيجابي يسهم في إيصال التطبيق لعدد أكبر من المسلمين',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'جزاك الله خيراً! سيتم فتح صفحة التقييم فور اعتماد ونشر التطبيق',
                        ),
                        backgroundColor: Color(0xFF1B8A72),
                      ),
                    );
                  },
                ),
                const Divider(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.bug_report_outlined,
                    color: Color(0xFFC0392B),
                  ),
                  title: const Text(
                    'الإبلاغ عن خطأ شرعي أو تقني',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  subtitle: const Text(
                    'أمانة علمية وصيانة لكتاب الله وسنة نبيه ﷺ',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showFeedbackDialog(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // دعاء الختام
          Center(
            child: Text(
              'اللهم اجعل هذا العمل خالصاً لوجهك الكريم وانفع به الإسلام والمسلمين.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, right: 4),
      child: Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _CardContainer extends StatelessWidget {
  const _CardContainer({required this.isDark, required this.child});

  final bool isDark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCard.surface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppCard.border(context),
        ),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class _FeatureBullet extends StatelessWidget {
  const _FeatureBullet({
    required this.icon,
    required this.title,
    required this.desc,
  });

  final IconData icon;
  final String title;
  final String desc;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: goldColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 18, color: goldColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 12,
                    color: onSurface.withValues(alpha: 0.7),
                    height: 1.5,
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

class _SourceItem extends StatelessWidget {
  const _SourceItem({required this.title, required this.source});

  final String title;
  final String source;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.bold,
            color: goldColor,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          source,
          style: TextStyle(
            fontSize: 12,
            color: onSurface.withValues(alpha: 0.8),
            height: 1.55,
          ),
        ),
      ],
    );
  }
}

void _showFeedbackDialog(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  const feedbackEmail = 'contact@humam-app.com';

  showDialog(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        backgroundColor: AppCard.surface(ctx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: const [
            Icon(
              Icons.report_problem_rounded,
              color: Color(0xFFC0392B),
              size: 24,
            ),
            SizedBox(width: 8),
            Text(
              'الإبلاغ عن خطأ أو ملاحظة',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'أمانة الكلمة وصيانة الوحيين الشريفين غايتنا الأولى. إن لاحظت أي خطأ لغوي، شرعي، أو خلل تقني، نرجو مراسلتنا فوراً لتصحيحه.',
              style: TextStyle(fontSize: 12.5, height: 1.5),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.surface2Dark
                    : AppColors.paper2,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? AppColors.lineDark : AppColors.line,
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.email_outlined,
                    size: 20,
                    color: Color(0xFF1B8A72),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      feedbackEmail,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    tooltip: 'نسخ البريد',
                    onPressed: () {
                      Clipboard.setData(
                        const ClipboardData(text: feedbackEmail),
                      );
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم نسخ بريد الملاحظات إلى الحافظة'),
                          backgroundColor: AppColors.greenMid,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'إغلاق',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      );
    },
  );
}
