import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_card.dart';
import '../../../../core/theme/app_colors.dart';
import '../../models/faith_group.dart';
import '../../services/social_safety_service.dart';
import 'nudge_dialog.dart';

/// تبويب "حائط التواصي": قائمة رسائل التشجيع والتذكيرات المتبادلة بالمجموعة.
class NudgesTab extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = themeAccent(context);
    final blockedUsers = ref.watch(blockedUsersProvider);
    final members = membersAsync.value ?? const <GroupMember>[];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: () =>
                  showGroupReminderDialog(context, ref, groupId, members),
              icon: const Icon(Icons.notifications_active_outlined, size: 19),
              label: const Text('إرسال تذكير أو إشعار لعضو أو للمجموعة'),
            ),
          ),
        ),
        Expanded(
          child: nudgesAsync.when(
            data: (nudges) {
              final visibleNudges = nudges
                  .where((n) => !blockedUsers.contains(n.fromUserId))
                  .toList();

              if (visibleNudges.isEmpty) {
                return EmptyState(
                  icon: Icons.favorite_outline_rounded,
                  message: 'لا توجد رسائل تشجيع أو تذكيرات بعد',
                  subtitle:
                      'اضغط الزر أعلاه لإرسال تذكير فوري أو مجدول لعضو أو لكامل المجموعة',
                  color: accent,
                  padding: const EdgeInsets.all(32),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: visibleNudges.length,
                itemBuilder: (ctx, i) {
                  final n = visibleNudges[i];
                  final hasSchedule =
                      n.scheduledHour != null && n.scheduledMinute != null;
                  final hh = (n.scheduledHour ?? 0).toString().padLeft(2, '0');
                  final mm = (n.scheduledMinute ?? 0).toString().padLeft(2, '0');
                  return AppCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      leading: Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(nudgeIconFor(n.type), color: accent, size: 20),
                      ),
                      title: Text(
                        n.message,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'إلى: ${n.toUserName} • من: ${n.fromUserName}',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white54 : Colors.black45,
                              ),
                            ),
                            if (hasSchedule)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'مجدول $hh:$mm',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
            loading: () => const LoadingState(label: 'جارٍ تحميل رسائل التواصي…'),
            error: (_, __) => const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'تعذّر تحميل رسائل التواصي. يرجى التحقق من اتصال الإنترنت.',
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
