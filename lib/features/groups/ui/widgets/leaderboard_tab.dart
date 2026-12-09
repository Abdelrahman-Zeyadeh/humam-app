import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/user/user_prefs.dart';
import '../../../../core/data/user/user_providers.dart';
import '../../../../core/text/time_format.dart';
import '../../../../core/theme/app_card.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../mushaf/mushaf_screen.dart';
import '../../models/faith_group.dart';
import '../../providers/groups_providers.dart';
import '../../services/groups_service.dart';
import '../../services/social_safety_service.dart';
import 'group_info_card.dart';
import 'member_card.dart';
import 'nudge_dialog.dart';
import 'report_and_block_dialogs.dart';

/// تبويب "لوحة التنافس": بطاقة معلومات المجموعة، موسم البركة التلقائي،
/// إعداد الخصوصية، نبض النشاط، وقائمة الأعضاء المرتّبة.
class LeaderboardTab extends ConsumerStatefulWidget {
  const LeaderboardTab({
    super.key,
    required this.group,
    required this.membersAsync,
    required this.isDark,
  });

  final FaithGroup group;
  final AsyncValue<List<GroupMember>> membersAsync;
  final bool isDark;

  @override
  ConsumerState<LeaderboardTab> createState() => _LeaderboardTabState();
}

class _LeaderboardTabState extends ConsumerState<LeaderboardTab> {
  final Map<String, DateTime> _lastReactionSent = {};
  bool _hideDetails = false;

  @override
  void initState() {
    super.initState();
    GroupsService.instance.getHideDetailedBreakdown().then((v) {
      if (mounted) setState(() => _hideDetails = v);
    });
  }

  Future<void> _syncNow() async {
    final myProgress = ref.read(myDailyDeedsProgressProvider);
    final userPrefs = ref.read(userPrefsProvider);
    final myName = userPrefs.userName.isNotEmpty
        ? userPrefs.userName
        : 'صاحب همّة';
    final photoBase64 = await GroupsService.encodeAvatarBase64(
      userPrefs.userAvatar,
    );
    await GroupsService.instance.syncMyProgress(
      groupId: widget.group.id,
      progress: myProgress,
      displayName: myName,
      avatarIndex: await GroupsService.instance.getMyAvatarIndex(),
      photoBase64: photoBase64,
      hideDetailedBreakdown: _hideDetails,
      streak: ref.read(userRepositoryProvider).bestCurrentStreakDays(),
    );
  }

  Future<void> _togglePrivacy(bool next) async {
    setState(() => _hideDetails = next);
    await GroupsService.instance.setHideDetailedBreakdown(next);
    await _syncNow();
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          next
              ? 'تم تفعيل الخصوصية — يظهر لصحبتك النسبة العامة فقط'
              : 'تم إظهار تفصيل الطاعات في لوحة المجموعة',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = GroupsService.instance.currentUserId;
    final accent = themeAccent(context);
    final blockedUsers = ref.watch(blockedUsersProvider);
    final isDark = widget.isDark;
    final group = widget.group;

    return RefreshIndicator(
      onRefresh: _syncNow,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GroupInfoCard(group: group, isDark: isDark),
          const SizedBox(height: 12),

          // بطاقة مواسم وأيام البركة التلقائية (الجمعة / الإثنين والخميس)
          _SeasonalBlessingBanner(
            isDark: isDark,
            members: widget.membersAsync.value ?? const [],
            groupId: group.id,
          ),

          // عنوان لوحة التنافس + زر وضع الخصوصية
          Row(
            children: [
              Icon(Icons.workspace_premium_rounded, size: 20, color: accent),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'لوحة التنافس في الطاعات اليومية',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _togglePrivacy(!_hideDetails),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _hideDetails
                        ? accent.withValues(alpha: 0.14)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark ? AppColors.lineDark : AppColors.line,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _hideDetails
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 14,
                        color: accent,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _hideDetails ? 'خصوصية مفعّلة' : 'وضع الخصوصية',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          widget.membersAsync.when(
            data: (members) {
              if (members.isEmpty) {
                return const EmptyState(
                  icon: Icons.group_outlined,
                  message: 'لا يوجد أعضاء بعد',
                  padding: EdgeInsets.all(32),
                );
              }

              final activeTodayCount = members
                  .where((m) => m.progress.scorePercentage >= 50)
                  .length;
              final activeFeedMembers = members
                  .where((m) => m.progress.scorePercentage > 0)
                  .toList()
                ..sort((a, b) => b.lastUpdated.compareTo(a.lastUpdated));

              Future<void> sendQuickReaction(
                GroupMember member,
                String label,
                String message,
              ) async {
                final now = DateTime.now();
                final prev = _lastReactionSent[member.userId];
                if (prev != null && now.difference(prev).inSeconds < 10) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        behavior: SnackBarBehavior.floating,
                        content: Text('انتظر ثوانٍ قبل إرسال تشجيع آخر لنفس العضو'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  }
                  return;
                }
                _lastReactionSent[member.userId] = now;
                final userPrefs = ref.read(userPrefsProvider);
                final fromName = userPrefs.userName.isNotEmpty
                    ? userPrefs.userName
                    : 'صاحب همّة';
                await GroupsService.instance.sendNudge(
                  groupId: group.id,
                  toUserId: member.userId,
                  toUserName: member.displayName,
                  fromUserName: fromName,
                  message: message,
                  type: 'dua',
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text(
                      'تم إرسال «$label» لـ ${member.displayName}',
                    ),
                    duration: const Duration(seconds: 2),
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (members.length > 1) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.12 : 0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.auto_graph_rounded,
                            size: 18,
                            color: accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'أنجز ${toArabicDigits(activeTodayCount)} من ${toArabicDigits(members.length)} في مجموعتك نصف أوراد اليوم فأكثر',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => showGroupReminderDialog(
                              context,
                              ref,
                              group.id,
                              members,
                            ),
                            child: const Text(
                              'شجّع الجميع',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (activeFeedMembers.isNotEmpty) ...[
                    AppCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      margin: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.bolt_rounded, size: 17, color: accent),
                              const SizedBox(width: 6),
                              const Text(
                                'نبض النشاط اليوم',
                                style: TextStyle(
                                  fontFamily: 'Amiri',
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          for (final m in activeFeedMembers.take(3))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _describeMemberActivity(m),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? AppColors.inkSoftOnDark
                                            : AppColors.inkSoft,
                                      ),
                                    ),
                                  ),
                                  if (m.userId != currentUid &&
                                      !blockedUsers.contains(m.userId))
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      onPressed: () => sendQuickReaction(
                                        m,
                                        'بارك الله فيك',
                                        'بارك الله فيك وثبّتك على الطاعة',
                                      ),
                                      child: const Text(
                                        'بارك الله فيك',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  for (var i = 0; i < members.length; i++) ...[
                    Builder(
                      builder: (ctx) {
                        final member = members[i];
                        final isBlocked = blockedUsers.contains(member.userId);
                        return MemberCard(
                          member: member,
                          rank: i + 1,
                          totalMembers: members.length,
                          isMe: member.userId == currentUid,
                          isDark: isDark,
                          isBlocked: isBlocked,
                          onNudge: () =>
                              showNudgeDialog(context, ref, group.id, member),
                          onQuickReact: (emoji, msg) =>
                              sendQuickReaction(member, emoji, msg),
                          onReport: () => showReportMemberDialog(
                            context,
                            ref,
                            member: member,
                            groupId: group.id,
                          ),
                          onBlock: () {
                            if (isBlocked) {
                              ref.read(blockedUsersProvider.notifier).unblockUser(member.userId);
                            } else {
                              showBlockMemberDialog(context, ref, member: member);
                            }
                          },
                        );
                      },
                    ),
                  ],
                ],
              );
            },
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (_, __) => const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text('تعذّر تحميل قائمة الأعضاء. يرجى التحقق من اتصال الإنترنت.'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _describeMemberActivity(GroupMember m) {
    final p = m.progress;
    if (m.hideDetailedBreakdown) {
      return '• ${m.displayName}: أنجز ${toArabicDigits(p.scorePercentage)}% من أوراده اليوم';
    }
    final parts = <String>[];
    if (p.prayersCompleted > 0) {
      parts.add('${toArabicDigits(p.prayersCompleted)} فرائض');
    }
    if (p.morningAzkar || p.eveningAzkar) {
      parts.add('الأذكار');
    }
    if (p.sunnahCount > 0) {
      parts.add('${toArabicDigits(p.sunnahCount)} سنن');
    }
    final summary = parts.isEmpty
        ? 'نسبة إنجاز ${toArabicDigits(p.scorePercentage)}%'
        : parts.join(' · ');
    return '• ${m.displayName}: أتمّ $summary';
  }
}

class _SeasonalBlessingBanner extends ConsumerWidget {
  const _SeasonalBlessingBanner({
    required this.isDark,
    required this.members,
    required this.groupId,
  });

  final bool isDark;
  final List<GroupMember> members;
  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final isFridaySeason =
        now.weekday == DateTime.friday ||
        (now.weekday == DateTime.thursday && now.hour >= 18);
    final isSunnahFastSeason =
        now.weekday == DateTime.monday ||
        now.weekday == DateTime.thursday ||
        (now.weekday == DateTime.sunday && now.hour >= 18) ||
        (now.weekday == DateTime.wednesday && now.hour >= 18);

    if (!isFridaySeason && !isSunnahFastSeason) {
      return const SizedBox.shrink();
    }

    final accent = themeAccent(context);
    final title = isFridaySeason
        ? 'موسم يوم الجمعة المبارك'
        : 'موسم صيام التطوع والبركة';
    final subtitle = isFridaySeason
        ? 'سورة الكهف · الإكثار من الصلاة على النبي ﷺ · ساعة الإجابة'
        : 'صيام الإثنين والخميس وتواصي الصحبة بالطاعات اليوم';

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      margin: const EdgeInsets.only(bottom: 14),
      borderColor: accent.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isFridaySeason
                    ? Icons.mosque_rounded
                    : Icons.nights_stay_outlined,
                size: 18,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? AppColors.inkSoftOnDark : AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (isFridaySeason)
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.menu_book_rounded, size: 15),
                  label: const Text(
                    'قراءة سورة الكهف',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const MushafScreen(initialPage: 293),
                    ),
                  ),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.campaign_outlined, size: 15),
                label: Text(
                  isFridaySeason
                      ? 'تذكير الصحبة بالجمعة'
                      : 'تذكير الصحبة بالنافلة',
                  style: const TextStyle(fontSize: 11.5),
                ),
                onPressed: () =>
                    showGroupReminderDialog(context, ref, groupId, members),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
