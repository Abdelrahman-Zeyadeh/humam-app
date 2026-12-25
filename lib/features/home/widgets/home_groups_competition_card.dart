import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/text/time_format.dart';
import '../../../core/theme/app_colors.dart';
import '../../groups/providers/groups_providers.dart';
import '../../groups/services/groups_service.dart';
import '../../groups/ui/group_details_screen.dart';
import '../../groups/ui/groups_hub_screen.dart';
import '../../groups/ui/widgets/join_group_dialog.dart';

/// بطاقة إبراز «مجموعات التنافس والصحبة الصالحة» في الشاشة الرئيسية.
/// تمنح لوحة التنافس حضوراً مباشراً وبارزاً بدلاً من اختفائها داخل القوائم.
class HomeGroupsCompetitionCard extends ConsumerWidget {
  const HomeGroupsCompetitionCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final myDeeds = ref.watch(myDailyDeedsProgressProvider);

    List<String> groupIds = const [];
    try {
      groupIds = ref.watch(myGroupIdsProvider).value ?? const [];
    } catch (_) {}

    final hasGroup = groupIds.isNotEmpty;
    final firstGroupId = hasGroup ? groupIds.first : null;
    final groupAsync = firstGroupId != null
        ? ref.watch(groupStreamProvider(firstGroupId))
        : null;
    final membersAsync = firstGroupId != null
        ? ref.watch(groupMembersStreamProvider(firstGroupId))
        : null;

    final activeGroup = groupAsync?.value;
    final members = membersAsync?.value ?? const [];
    final myUid = GroupsService.instance.currentUserId;
    var myRank = 0;
    var azkarDoneToday = 0;
    if (members.isNotEmpty) {
      azkarDoneToday = members
          .where((m) =>
              m.isProgressFromToday &&
              (m.progress.morningAzkar || m.progress.eveningAzkar))
          .length;
    }
    if (myUid != null && members.isNotEmpty) {
      final sorted = [...members]
        ..sort((a, b) => b.progress.scorePercentage.compareTo(
              a.progress.scorePercentage,
            ));
      final idx = sorted.indexWhere((m) => m.userId == myUid);
      if (idx >= 0) myRank = idx + 1;
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        gradient: isDark
            ? const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF173128), Color(0xFF0E211C)],
              )
            : const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF145A4B), Color(0xFF0B3A2F)],
              ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.65),
          width: 1.25,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.greenDeep.withValues(alpha: isDark ? 0.35 : 0.16),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            if (hasGroup && firstGroupId != null) {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => GroupDetailsScreen(
                    groupId: firstGroupId,
                    groupName: activeGroup?.name ?? 'مجموعة التنافس',
                  ),
                ),
              );
            } else {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const GroupsHubScreen()),
              );
            }
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.goldSoft.withValues(alpha: 0.75),
                          width: 1.2,
                        ),
                      ),
                      child: const Icon(
                        Icons.emoji_events_rounded,
                        color: AppColors.goldSoft,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  hasGroup
                                      ? (activeGroup?.name ??
                                          'مجموعة الصحبة والتنافس')
                                      : 'الصحبة والتنافس الإيماني',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.goldSoft
                                      .withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AppColors.goldSoft
                                        .withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Text(
                                  hasGroup
                                      ? (myRank > 0
                                          ? 'المركز #${toArabicDigits(myRank)}'
                                          : '${toArabicDigits(groupIds.length)} مجموعة')
                                      : 'جديد',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.goldSoft,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            hasGroup
                                ? (azkarDoneToday > 0
                                    ? '${toArabicDigits(azkarDoneToday)} من صحبتك أتمّوا أذكارهم اليوم · إنجازك ${toArabicDigits(myDeeds.scorePercentage)}٪'
                                    : 'إنجازك اليوم ${toArabicDigits(myDeeds.scorePercentage)}٪ · ${members.isNotEmpty ? '${toArabicDigits(members.length)} متنافسين' : 'افتح لوحة الصدارة والتحديات'}')
                                : '﴿ وَفِي ذَٰلِكَ فَلْيَتَنَافَسِ الْمُتَنَافِسُونَ ﴾ · نافس أصدقاءك في الطاعات',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.84),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          if (hasGroup && firstGroupId != null) {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => GroupDetailsScreen(
                                  groupId: firstGroupId,
                                  groupName:
                                      activeGroup?.name ?? 'لوحة التنافس',
                                ),
                              ),
                            );
                          } else {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const GroupsHubScreen(),
                              ),
                            );
                          }
                        },
                        icon: Icon(
                          hasGroup
                              ? Icons.leaderboard_rounded
                              : Icons.groups_rounded,
                          size: 16,
                        ),
                        label: Text(
                          hasGroup ? 'لوحة التنافس' : 'إنشاء أو دخول مجموعة',
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: const Color(0xFF16241F),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                          textStyle: const TextStyle(
                            fontFamily: 'IBMPlexSansArabic',
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () {
                        if (hasGroup) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const GroupsHubScreen(),
                            ),
                          );
                        } else {
                          showJoinGroupDialog(context, ref);
                        }
                      },
                      icon: Icon(
                        hasGroup ? Icons.hub_outlined : Icons.qr_code_rounded,
                        size: 15,
                        color: AppColors.goldSoft,
                      ),
                      label: Text(
                        hasGroup ? 'كل المجموعات' : 'انضمام برمز',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.goldSoft,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                          color: AppColors.goldSoft.withValues(alpha: 0.55),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
