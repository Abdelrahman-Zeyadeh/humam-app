import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/text/time_format.dart';
import '../../../../core/theme/app_card.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/widgets/app_confirmation_dialog.dart';
import '../../models/faith_group.dart';
import '../../services/groups_service.dart';
import '../../services/social_safety_service.dart';
import 'nudge_dialog.dart';

enum _NudgeFilter { all, today, scheduled }

const _kArabicWeekdays = [
  '',
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

const _kArabicMonths = [
  '',
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _dayHeaderLabel(DateTime dt) {
  final now = DateTime.now();
  if (_isSameDay(dt, now)) return 'اليوم';
  final yesterday = now.subtract(const Duration(days: 1));
  if (_isSameDay(dt, yesterday)) return 'أمس';
  final wd = _kArabicWeekdays[dt.weekday];
  final mo = _kArabicMonths[dt.month];
  return '$wd ${toArabicDigits(dt.day)} $mo';
}

String _formatTimeAr(DateTime dt) {
  final hour24 = dt.hour;
  final suffix = hour24 >= 12 ? 'م' : 'ص';
  final h12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  final mm = dt.minute
      .toString()
      .padLeft(2, '0')
      .split('')
      .map((c) => toArabicDigits(int.parse(c)))
      .join();
  return '${toArabicDigits(h12)}:$mm $suffix';
}

/// تبويب "حائط التواصي": فقاعات رسائل منظّمة بفواصل الأيام والتواريخ،
/// فلاتر سريعة، حذف رسالة فردية، وتنظيف السجل بالكامل.
class NudgesTab extends ConsumerStatefulWidget {
  const NudgesTab({
    super.key,
    required this.groupId,
    required this.nudgesAsync,
    required this.membersAsync,
    required this.isDark,
  });

  final String groupId;
  final AsyncValue<List<GroupNudge>> nudgesAsync;
  final AsyncValue<List<GroupMember>> membersAsync;
  final bool isDark;

  @override
  ConsumerState<NudgesTab> createState() => _NudgesTabState();
}

class _NudgesTabState extends ConsumerState<NudgesTab> {
  _NudgeFilter _filter = _NudgeFilter.all;
  DateTime? _clearedAt;
  final Set<String> _hiddenIds = <String>{};

  @override
  void initState() {
    super.initState();
    _loadClearedAt();
  }

  Future<void> _loadClearedAt() async {
    final dt = await GroupsService.instance.getNudgesClearedAt(widget.groupId);
    if (mounted && dt != null) {
      setState(() => _clearedAt = dt);
    }
  }

  Future<void> _confirmClearAll(List<GroupNudge> visible) async {
    if (visible.isEmpty) return;
    final ok = await AppConfirmationDialog.show(
      context,
      title: 'تنظيف سجل التواصي؟',
      message:
          'سيُنظَّف سجل الرسائل الظاهرة الآن وتُحذَف رسائلك من الخادم أيضاً.',
      confirmLabel: 'تنظيف السجل',
      isDestructive: true,
      icon: Icons.cleaning_services_outlined,
    );
    if (ok != true || !mounted) return;
    await GroupsService.instance.clearGroupNudges(
      groupId: widget.groupId,
      nudges: visible,
    );
    if (!mounted) return;
    setState(() {
      _clearedAt = DateTime.now();
      _hiddenIds.addAll(visible.map((n) => n.id));
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم تنظيف سجل رسائل التواصي'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _deleteSingle(GroupNudge n, bool isMine) async {
    final ok = await AppConfirmationDialog.show(
      context,
      title: isMine ? 'حذف الرسالة؟' : 'إخفاء الرسالة؟',
      message: isMine
          ? 'ستُحذف هذه الرسالة من حائط التواصي.'
          : 'ستُخفى هذه الرسالة من سجلك على هذا الجهاز.',
      confirmLabel: isMine ? 'حذف' : 'إخفاء',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (ok != true || !mounted) return;
    if (isMine) {
      await GroupsService.instance.deleteNudge(
        groupId: widget.groupId,
        nudgeId: n.id,
      );
    }
    if (!mounted) return;
    setState(() => _hiddenIds.add(n.id));
  }

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    final blockedUsers = ref.watch(blockedUsersProvider);
    final members = widget.membersAsync.value ?? const <GroupMember>[];
    final myUid = GroupsService.instance.currentUserId;
    final isDark = widget.isDark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'nudge_fab_${widget.groupId}',
        backgroundColor: accent,
        foregroundColor: isDark ? AppColors.bgDark : Colors.white,
        icon: const Icon(Icons.send_rounded, size: 18),
        label: const Text(
          'إرسال تذكير',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
        ),
        onPressed: () => showGroupReminderDialog(
          context,
          ref,
          widget.groupId,
          members,
        ),
      ),
      body: widget.nudgesAsync.when(
        loading: () => const LoadingState(label: 'جارٍ تحميل رسائل التواصي…'),
        error: (_, _) => const Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'تعذّر تحميل رسائل التواصي. يرجى التحقق من اتصال الإنترنت.',
            ),
          ),
        ),
        data: (nudges) {
          final now = DateTime.now();
          final baseVisible = nudges.where((n) {
            if (blockedUsers.contains(n.fromUserId)) return false;
            if (_hiddenIds.contains(n.id)) return false;
            if (_clearedAt != null && !n.sentAt.isAfter(_clearedAt!)) {
              return false;
            }
            return true;
          }).toList();

          final filtered = baseVisible.where((n) {
            return switch (_filter) {
              _NudgeFilter.all => true,
              _NudgeFilter.today => _isSameDay(n.sentAt, now),
              _NudgeFilter.scheduled =>
                n.scheduledHour != null && n.scheduledMinute != null,
            };
          }).toList();

          // بناء قائمة مسطّحة مع فواصل الأيام والتواريخ
          final items = <Object>[];
          String? lastHeader;
          for (final n in filtered) {
            final header = _dayHeaderLabel(n.sentAt);
            if (header != lastHeader) {
              items.add(header);
              lastHeader = header;
            }
            items.add(n);
          }

          return Column(
            children: [
              // شريط الفلاتر + زر تنظيف السجل
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
                child: Row(
                  children: [
                    for (final item in const [
                      (_NudgeFilter.all, 'الكل'),
                      (_NudgeFilter.today, 'اليوم'),
                      (_NudgeFilter.scheduled, 'مجدولة'),
                    ]) ...[
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            item.$2,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          selected: _filter == item.$1,
                          onSelected: (_) => setState(() => _filter = item.$1),
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (baseVisible.isNotEmpty)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: isDark
                              ? const Color(0xFFFF8C82)
                              : const Color(0xFFB3261E),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                        label: const Text(
                          'تنظيف',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onPressed: () => _confirmClearAll(baseVisible),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? EmptyState(
                        icon: Icons.favorite_outline_rounded,
                        message: baseVisible.isEmpty
                            ? 'سجل التواصي نظيف'
                            : 'لا توجد رسائل مطابقة لهذا الفلتر',
                        subtitle: 'استخدم زر «إرسال تذكير» لتشجيع صحبتك بكلمة طيبة',
                        color: accent,
                        padding: const EdgeInsets.all(32),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                        itemCount: items.length,
                        itemBuilder: (ctx, i) {
                          final entry = items[i];
                          if (entry is String) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Divider(
                                      height: 1,
                                      color: onSurface.withValues(alpha: 0.08),
                                    ),
                                  ),
                                  Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 3.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.07)
                                          : Colors.black.withValues(alpha: 0.05),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      entry,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: onSurface.withValues(alpha: 0.65),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Divider(
                                      height: 1,
                                      color: onSurface.withValues(alpha: 0.08),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }

                          final n = entry as GroupNudge;
                          final isMine = myUid != null && n.fromUserId == myUid;
                          final hasSchedule = n.scheduledHour != null &&
                              n.scheduledMinute != null;
                          final hh = (n.scheduledHour ?? 0)
                              .toString()
                              .padLeft(2, '0');
                          final mm = (n.scheduledMinute ?? 0)
                              .toString()
                              .padLeft(2, '0');

                          return Align(
                            alignment: isMine
                                ? AlignmentDirectional.centerStart
                                : AlignmentDirectional.centerEnd,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: MediaQuery.sizeOf(context).width * 0.84,
                              ),
                              child: GestureDetector(
                                onLongPress: () => _deleteSingle(n, isMine),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    10,
                                    12,
                                    8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isMine
                                        ? accent.withValues(
                                            alpha: isDark ? 0.18 : 0.11,
                                          )
                                        : (isDark
                                            ? AppColors.surfaceDark
                                            : Colors.white),
                                    borderRadius: BorderRadius.only(
                                      topLeft: const Radius.circular(16),
                                      topRight: const Radius.circular(16),
                                      bottomLeft:
                                          Radius.circular(isMine ? 16 : 5),
                                      bottomRight:
                                          Radius.circular(isMine ? 5 : 16),
                                    ),
                                    border: Border.all(
                                      color: isMine
                                          ? accent.withValues(alpha: 0.28)
                                          : (isDark
                                              ? AppColors.lineDark
                                              : AppColors.line),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            nudgeIconFor(n.type),
                                            size: 14,
                                            color: accent,
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              isMine
                                                  ? 'أنت ← ${n.toUserName}'
                                                  : n.fromUserName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                color: accent,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          InkWell(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            onTap: () =>
                                                _deleteSingle(n, isMine),
                                            child: Icon(
                                              Icons.close_rounded,
                                              size: 15,
                                              color: onSurface.withValues(
                                                alpha: 0.35,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        n.message,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          height: 1.4,
                                          fontWeight: FontWeight.w600,
                                          color: onSurface,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            _formatTimeAr(n.sentAt),
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: onSurface.withValues(
                                                alpha: 0.5,
                                              ),
                                            ),
                                          ),
                                          if (hasSchedule) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 1.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: accent.withValues(
                                                  alpha: 0.14,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                'مجدول $hh:$mm',
                                                style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: accent,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
