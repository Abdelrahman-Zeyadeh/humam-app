import 'package:flutter/material.dart';

import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';

/// دليل ومزايا تطبيق «هُمَام» — كتالوج خفيف ومريح يستعرض أقسام التطبيق الأساسية.
class AppCatalogScreen extends StatelessWidget {
  const AppCatalogScreen({super.key});

  static const _features = [
    (
      icon: Icons.menu_book_rounded,
      title: 'المصحف والتفسير',
      desc: 'قراءة واضحة بخطوط المدينة مع التفاسير والتجويد والبحث السريع.',
    ),
    (
      icon: Icons.access_time_rounded,
      title: 'مواقيت الصلاة والأذان',
      desc: 'جميع الصلوات مع الشروق والضحى، أذان مخصّص لكل صلاة، والقبلة.',
    ),
    (
      icon: Icons.mic_rounded,
      title: 'الحفظ والتسميع الذكي',
      desc: 'خطط حفظ مرنة، تثبيت الصفحات، اختبارات، وتسميع صوتي بلا إنترنت.',
    ),
    (
      icon: Icons.fingerprint_rounded,
      title: 'الأذكار والمسبحة',
      desc: 'أذكار الصباح والمساء والنوم وما بعد الصلاة مع مسبحة مريحة.',
    ),
    (
      icon: Icons.nights_stay_rounded,
      title: 'قيام الليل والسحر',
      desc: 'حساب الثلث الأخير، عدّاد الركعات والوتر، ومراتب القيام بالقرآن.',
    ),
    (
      icon: Icons.auto_stories_rounded,
      title: 'وِرد الختمة',
      desc: 'خطط ختمة متعددة حسب المدة أو الورد اليومي مع تعويض مرن.',
    ),
    (
      icon: Icons.verified_outlined,
      title: 'الحديث والدروس',
      desc: 'كتب الحديث، التحقق من صحة الحديث عبر الدرر، ومحاضرات مختارة.',
    ),
    (
      icon: Icons.cloud_done_outlined,
      title: 'المزامنة السحابية',
      desc: 'حفظ تلقائي لسلاسل الالتزام والصلوات والأذكار والخطط على حسابك.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final green = isDark ? AppColors.greenOnDark : AppColors.green;
    final gold = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: const GradientAppBar(
          title: 'دليل هُمَام ومميزاته',
          centerTitle: true,
        ),
        body: IslamicPatternBackground(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              HumamOrnamentCard(
                radius: 20,
                rosetteSize: 96,
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      'رفيقك اليومي في العبادة والقرآن',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'كل أدواتك الإيمانية منظَّمة بهدوء وبدون إعلانات أو ازدحام.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        color: onSurface.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _features.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: 126,
                ),
                itemBuilder: (context, i) {
                  final f = _features[i];
                  return AppCard(
                    padding: const EdgeInsets.all(12),
                    borderRadius: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: (i.isEven ? green : gold)
                                .withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            f.icon,
                            size: 19,
                            color: i.isEven ? green : gold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          f.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Expanded(
                          child: Text(
                            f.desc,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              height: 1.4,
                              color: onSurface.withValues(alpha: 0.65),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
