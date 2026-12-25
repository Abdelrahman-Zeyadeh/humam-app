import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../../core/theme/widgets/app_confirmation_dialog.dart';
import '../azkar/azkar_repository.dart';
import '../azkar/azkar_screen.dart';
import '../khatma/khatma_screen.dart';
import '../more/reminders_screen.dart';
import '../mushaf/mushaf_screen.dart';
import '../prayer/prayer_screen.dart';
import 'notification_history_service.dart';

/// شاشة الإشعارات مطابقة تماماً للتصميم المعتمد في الصورة
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  NotificationCategory _selectedCategory = NotificationCategory.all;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final now = DateTime.now();
    // السجل يتضمن إشعارات مجدولة مستقبلاً (أذان اليوم/الغد بمعرّف حتمي) —
    // لا تُعرض إلا بعد حلول وقتها كأنها وصلت فعلاً (بند ٤-١).
    final allNotifications = ref
        .watch(notificationHistoryProvider)
        .where((item) => !item.timestamp.isAfter(now))
        .toList();

    // فلترة الإشعارات بحسب الفئة المختارة
    final filteredNotifications = allNotifications.where((item) {
      if (_selectedCategory == NotificationCategory.all) return true;
      final cat = NotificationCategory.fromString(item.category);
      return cat == _selectedCategory;
    }).toList();

    return Scaffold(
      appBar: GradientAppBar(
        title: 'الإشعارات',
        colors: const [AppColors.green, AppColors.greenDeep],
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded, color: Colors.white, size: 22),
            tooltip: 'تخصيص وضبط الإشعارات',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const RemindersScreen()),
              );
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: IslamicPatternBackground(
        child: Column(
          children: [
            const SizedBox(height: 8),

          // شريط أزرار الإجراءات العلوية: تمييز الكل / تحديث / حذف الكل
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: MediaQuery.sizeOf(context).width - 24,
                ),
                child: Row(
              children: [
                // حذف الكل
                _TopActionButton(
                  icon: Icons.delete_outline_rounded,
                  label: 'حذف الكل',
                  textColor: isDark
                      ? const Color(0xFFF08A8A)
                      : const Color(0xFFB3261E),
                  bgColor: AppCard.surface(context),
                  borderColor: (isDark
                          ? const Color(0xFFF08A8A)
                          : const Color(0xFFB3261E))
                      .withValues(alpha: 0.25),
                  enabled: allNotifications.isNotEmpty,
                  onTap: () => _confirmClearAll(context),
                ),
                const Spacer(),

                // تحديث
                _TopActionButton(
                  icon: Icons.refresh_rounded,
                  label: 'تحديث',
                  textColor: isDark ? AppColors.inkOnDark : AppColors.inkSoft,
                  bgColor: AppCard.surface(context),
                  borderColor: AppCard.border(context),
                  onTap: () {
                    ref.read(notificationHistoryProvider.notifier).refresh();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم تحديث قائمة الإشعارات'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 8),

                // تمييز الكل
                _TopActionButton(
                  icon: Icons.done_all_rounded,
                  label: 'تمييز الكل',
                  textColor: isDark ? AppColors.greenOnDark : AppColors.green,
                  bgColor: AppCard.surface(context),
                  borderColor: (isDark ? AppColors.greenOnDark : AppColors.green)
                      .withValues(alpha: 0.28),
                  enabled: allNotifications.any((n) => !n.isRead),
                  onTap: () {
                    ref
                        .read(notificationHistoryProvider.notifier)
                        .markAllAsRead();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم تمييز كل الإشعارات كمقروءة'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                ),
              ],
            ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // شريط تبويبات الفئات
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _CategoryChip(
                  label: 'الكل',
                  isSelected: _selectedCategory == NotificationCategory.all,
                  onTap: () => setState(
                    () => _selectedCategory = NotificationCategory.all,
                  ),
                ),
                const SizedBox(width: 8),
                _CategoryChip(
                  label: 'الصلاة',
                  isSelected: _selectedCategory == NotificationCategory.prayer,
                  onTap: () => setState(
                    () => _selectedCategory = NotificationCategory.prayer,
                  ),
                ),
                const SizedBox(width: 8),
                _CategoryChip(
                  label: 'الأذكار',
                  isSelected: _selectedCategory == NotificationCategory.azkar,
                  onTap: () => setState(
                    () => _selectedCategory = NotificationCategory.azkar,
                  ),
                ),
                const SizedBox(width: 8),
                _CategoryChip(
                  label: 'القرآن',
                  isSelected: _selectedCategory == NotificationCategory.quran,
                  onTap: () => setState(
                    () => _selectedCategory = NotificationCategory.quran,
                  ),
                ),
                const SizedBox(width: 8),
                _CategoryChip(
                  label: 'المناسبات',
                  isSelected:
                      _selectedCategory == NotificationCategory.occasions,
                  onTap: () => setState(
                    () => _selectedCategory = NotificationCategory.occasions,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // قائمة الإشعارات
          Expanded(
            child: filteredNotifications.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.notifications_off_outlined,
                          size: 54,
                          color: onSurface.withValues(alpha: 0.3),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'لا توجد إشعارات وصلت بعد',
                          style: TextStyle(
                            fontSize: 15,
                            color: onSurface.withValues(alpha: 0.6),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 36),
                          child: Text(
                            'تُحفَظ هنا تلقائياً إشعارات الأذان والأذكار والتذكيرات عند حلول وقتها',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: onSurface.withValues(alpha: 0.45),
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    itemCount: filteredNotifications.length,
                    itemBuilder: (context, index) {
                      final item = filteredNotifications[index];
                      return StaggeredEntrance(
                        index: index,
                        child: _NotificationCard(
                          item: item,
                          onTap: () => _handleNotificationTap(context, ref, item),
                        ),
                      );
                    },
                  ),
          ),

          // الملاحظة السفلية الصادقة: يُحفظ سجل الإشعارات هنا للرجوع إليه
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              16 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 14,
                  color: onSurface.withValues(alpha: 0.45),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'يُحفظ سجل الإشعارات هنا للرجوع إليه متى شئت',
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: onSurface.withValues(alpha: 0.5),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  void _handleNotificationTap(
    BuildContext context,
    WidgetRef ref,
    AppNotificationItem item,
  ) {
    // تمييز كمقروء
    ref.read(notificationHistoryProvider.notifier).markAsRead(item.id);

    // توجيه ذكي حسب محتوى الإشعار
    final title = item.title;
    if (title.contains('المساء')) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => const AzkarScreen(period: AzkarPeriod.evening),
        ),
      );
    } else if (title.contains('الصباح')) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => const AzkarScreen(period: AzkarPeriod.morning),
        ),
      );
    } else if (item.category == 'prayer' || title.contains('صلاة')) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const PrayerScreen()));
    } else if (title.contains('ختمتك') || title.contains('الختمة')) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const KhatmaScreen()));
    } else if (item.category == 'quran') {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const MushafScreen()));
    } else {
      // إشعار ذكر أو حديث أو أثر أو تنبيه عام — عرض تفاصيل أنيقة وموثوقة
      _showDhikrAtharSheet(context, item);
    }
  }

  void _showDhikrAtharSheet(BuildContext context, AppNotificationItem item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final bg = isDark ? AppColors.bgDark : AppColors.paper;
    final cardBg = isDark ? AppColors.surfaceDark : const Color(0xFFF1EAE0);
    final goldAccent = isDark
        ? const Color(0xFFE4C389)
        : const Color(0xFF8C6D3F);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border.all(
              color: goldAccent.withValues(alpha: 0.3),
              width: 1.2,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4.5,
                decoration: BoxDecoration(
                  color: onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: goldAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: goldAccent.withValues(alpha: 0.35),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.verified_outlined, size: 16, color: goldAccent),
                    const SizedBox(width: 6),
                    Text(
                      'مِنَ الْمَأْثُورَاتِ وَصَحِيحِ السُّنَّةِ النَّبَوِيَّةِ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: goldAccent,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                item.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: onSurface,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: goldAccent.withValues(alpha: 0.25),
                    width: 1.1,
                  ),
                ),
                child: Text(
                  item.body,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 19,
                    height: 1.85,
                    fontWeight: FontWeight.w600,
                    color: onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: BorderSide(
                          color: goldAccent.withValues(alpha: 0.5),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: Icon(
                        Icons.copy_rounded,
                        size: 18,
                        color: goldAccent,
                      ),
                      label: Text(
                        'نسخ الذكر',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: goldAccent,
                        ),
                      ),
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: '${item.title}\n${item.body}'),
                        );
                        Navigator.of(ctx).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('تم نسخ الذكر إلى الحافظة'),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: goldAccent,
                        foregroundColor: isDark ? Colors.black87 : Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.menu_book_rounded, size: 18),
                      label: const Text(
                        'فتح الأذكار',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AzkarScreen(
                              period: DateTime.now().hour < 15
                                  ? AzkarPeriod.morning
                                  : AzkarPeriod.evening,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmClearAll(BuildContext context) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'حذف جميع الإشعارات',
      message: 'هل تريد بالتأكيد مسح كافة سجل الإشعارات؟',
      confirmLabel: 'حذف',
      isDestructive: true,
      icon: Icons.delete_sweep_rounded,
    );
    if (confirmed == true) {
      ref.read(notificationHistoryProvider.notifier).clearAll();
    }
  }
}

/// زر إجراء علوي صغير (تمييز الكل / تحديث / حذف)
class _TopActionButton extends StatelessWidget {
  const _TopActionButton({
    required this.icon,
    required this.label,
    required this.textColor,
    required this.bgColor,
    required this.borderColor,
    required this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final Color textColor;
  final Color bgColor;
  final Color borderColor;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 1.1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: textColor),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// شريحة فلترة الفئات (الكل / الصلاة / الأذكار / القرآن / المناسبات)
class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    final activeBg = isDark ? accent : AppColors.green;
    final inactiveBg = AppCard.surface(context);
    final inactiveText = Theme.of(context)
        .colorScheme
        .onSurface
        .withValues(alpha: 0.72);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? activeBg : inactiveBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? activeBg : AppCard.border(context),
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            color: isSelected ? Colors.white : inactiveText,
          ),
        ),
      ),
    );
  }
}

/// بطاقة الإشعار المفردة كما بالصورة المرفقة
class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.item, required this.onTap});

  final AppNotificationItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final catColor = _categoryAccent(item.category, isDark);
    final hasIslamicQuotes = item.body.contains('«') || item.body.contains('»');
    final formattedDate = _formatTimestamp(item.timestamp);

    return AppCard(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: EdgeInsets.zero,
      borderColor: item.isRead
          ? AppCard.border(context)
          : catColor.withValues(alpha: 0.45),
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // شريط جانبي رشيق يميز الفئة وحالة القراءة
              Container(
                width: 4,
                color: item.isRead
                    ? catColor.withValues(alpha: 0.25)
                    : catColor,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: catColor.withValues(alpha: isDark ? 0.16 : 0.10),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          _categoryIcon(item.category),
                          size: 20,
                          color: catColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.title,
                                    textDirection: TextDirection.rtl,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: item.isRead
                                          ? FontWeight.w700
                                          : FontWeight.w800,
                                      color: onSurface,
                                    ),
                                  ),
                                ),
                                if (!item.isRead)
                                  Container(
                                    width: 7,
                                    height: 7,
                                    margin: const EdgeInsets.only(right: 6),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: catColor,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.body,
                              textDirection: TextDirection.rtl,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: hasIslamicQuotes ? 'Amiri' : null,
                                fontSize: hasIslamicQuotes ? 14 : 12.5,
                                height: hasIslamicQuotes ? 1.55 : 1.45,
                                fontWeight: FontWeight.w500,
                                color: onSurface.withValues(alpha: 0.76),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              formattedDate,
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                fontSize: 11,
                                color: onSurface.withValues(alpha: 0.45),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _categoryAccent(String category, bool isDark) {
    switch (category.toLowerCase()) {
      case 'prayer':
      case 'salah':
        return isDark ? AppColors.greenOnDark : AppColors.green;
      case 'quran':
      case 'khatma':
        return isDark ? AppColors.goldOnDark : AppColors.goldDeep;
      case 'occasions':
      case 'hadith':
        return const Color(0xFF4B84A8);
      case 'azkar':
      default:
        return isDark ? AppColors.teal : AppColors.tealDeep;
    }
  }

  IconData _categoryIcon(String category) {
    switch (category.toLowerCase()) {
      case 'prayer':
      case 'salah':
        return Icons.mosque_outlined;
      case 'quran':
      case 'khatma':
        return Icons.auto_stories_rounded;
      case 'occasions':
      case 'hadith':
        return Icons.event_note_rounded;
      case 'azkar':
      default:
        return Icons.menu_book_rounded;
    }
  }

  String _formatTimestamp(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'م' : 'ص';
    // يعرض التاريخ والساعة بدقة كما طلب المستخدم: "بقلك شو بعث التطبيق اشعارات وباي ساعة"
    return '$y/$m/$d • $h:$min $period';
  }
}
