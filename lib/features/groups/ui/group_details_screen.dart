import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/widgets/app_confirmation_dialog.dart';
import '../../notifications/adhan_notification_service.dart';
import '../models/faith_group.dart';
import '../providers/groups_providers.dart';
import '../services/groups_service.dart';
import 'widgets/challenge_tab.dart';
import 'widgets/leaderboard_tab.dart';
import 'widgets/nudge_dialog.dart';
import 'widgets/nudges_tab.dart';

/// شاشة تفاصيل مجموعة واحدة: لوحة التنافس اليومي وحائط التواصي.
///
/// الشاشة نفسها مجرّد تنسيق (composition) لتبويبين مستقلين بمجلد
/// `widgets/` (لوحة التنافس وحائط التواصي، وما تحتهما من بطاقة معلومات
/// المجموعة، بطاقة العضو، وحوار التشجيع) — استُخرجت من هون أثناء تفكيك
/// الملف، كان ~٩٢٣ سطراً بكل شي بملف واحد، بلا أي تغيير سلوكي.
class GroupDetailsScreen extends ConsumerStatefulWidget {
  final String groupId;
  final String groupName;

  const GroupDetailsScreen({
    super.key,
    required this.groupId,
    required this.groupName,
  });

  @override
  ConsumerState<GroupDetailsScreen> createState() => _GroupDetailsScreenState();
}

class _GroupDetailsScreenState extends ConsumerState<GroupDetailsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// نص المشاركة يضمّ **رابط دعوة مباشر** (`humam://join/<code>`) بجانب
  /// الرمز النصي — بطلب "دعوة صديق بلينك مباشر": نقرة على الرابط بواتساب/
  /// الرسائل تفتح هُمَام مباشرة على حوار الانضمام بالرمز مُعبَّأً مسبقاً
  /// (راجع `deep_link_service.dart`)، بدل نسخ الرمز يدوياً فقط كما كان
  /// سابقاً. الرمز النصي أُبقي أيضاً كبديل لمن يفتح الرابط على جهاز بلا
  /// هُمَام مثبَّتاً بعد (الرابط وحده لن يعمل هناك، راجع القيد الموثَّق
  /// بـ`DeepLinkService`).
  void _shareGroupCode(String code, String name) {
    SharePlus.instance.share(
      ShareParams(
        text:
            'انضم معي إلى مجموعة "$name" على تطبيق هُمَام للتنافس في أعمال اليوم والليلة والصلوات والأذكار 🌿\n\n'
            'اضغط الرابط للانضمام مباشرة:\n'
            'https://abdelrahman-zeyadeh.github.io/humam-app/join?code=$code\n\n'
            'أو أدخل رمز الانضمام يدوياً داخل التطبيق: $code',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final groupAsync = ref.watch(groupStreamProvider(widget.groupId));
    final membersAsync = ref.watch(groupMembersStreamProvider(widget.groupId));
    final nudgesAsync = ref.watch(groupNudgesStreamProvider(widget.groupId));

    ref.listen<AsyncValue<List<GroupNudge>>>(
      groupNudgesStreamProvider(widget.groupId),
      (prev, next) {
        final currentUid = GroupsService.instance.currentUserId;
        final list = next.value ?? [];
        if (list.isNotEmpty) {
          final latest = list.first;
          if (latest.toUserId == currentUid &&
              DateTime.now().difference(latest.sentAt).inMinutes < 5) {
            final prevLatestId = prev?.value?.isNotEmpty == true
                ? prev!.value!.first.id
                : null;
            if (latest.id != prevLatestId) {
              if (latest.scheduledHour != null && latest.scheduledMinute != null) {
                AdhanNotificationService.instance.scheduleGroupMemberReminder(
                  key: 'nudge_${latest.id}',
                  title: 'تذكير من ${latest.fromUserName}',
                  body: latest.message,
                  hour: latest.scheduledHour!,
                  minute: latest.scheduledMinute!,
                );
              } else {
                AdhanNotificationService.instance.showInstantAlert(
                  id: 888000 + latest.id.hashCode.abs() % 1000,
                  title: 'تشجيع من ${latest.fromUserName}',
                  body: latest.message,
                );
              }
            }
          }
        }
      },
    );

    return Scaffold(
      // هيدر بتدرّج كحلي موحَّد مع بقية الأقسام ([AppColors.blue, AppColors.navy])
      // — طابَقناه هون مع `groups_hub_screen.dart` بعد توحيد لون هيدرها هي
      // الأخرى (كان تيل بالاثنين، يكسر الهوية اللونية الموحّدة بين الأقسام).
      appBar: GradientAppBar(
        title: widget.groupName,
        colors: const [AppColors.blue, AppColors.navy],
        actions: [
          IconButton(
            tooltip: 'إرسال تذكير للصحبة',
            icon: const Icon(Icons.notifications_active_outlined),
            onPressed: () => showGroupReminderDialog(
              context,
              ref,
              widget.groupId,
              membersAsync.value ?? const [],
            ),
          ),
          groupAsync.when(
            data: (group) => group != null
                ? IconButton(
                    tooltip: 'مشاركة رمز الانضمام',
                    icon: const Icon(Icons.share_outlined),
                    onPressed: () => _shareGroupCode(group.code, group.name),
                  )
                : const SizedBox.shrink(),
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
          PopupMenuButton<String>(
            onSelected: (val) async {
              if (val == 'leave') {
                final confirm = await AppConfirmationDialog.show(
                  context,
                  title: 'مغادرة المجموعة',
                  message: 'هل أنت متأكد من رغبتك في مغادرة هذه المجموعة؟',
                  confirmLabel: 'مغادرة',
                  isDestructive: true,
                  icon: Icons.exit_to_app_rounded,
                );
                if (confirm == true) {
                  await GroupsService.instance.leaveGroup(widget.groupId);
                  ref
                      .read(myGroupIdsProvider.notifier)
                      .removeGroup(widget.groupId);
                  if (context.mounted) Navigator.pop(context);
                }
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'leave',
                child: Row(
                  children: [
                    Icon(Icons.exit_to_app, color: Colors.red, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'مغادرة المجموعة',
                      style: TextStyle(color: Colors.red),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.gold,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(icon: Icon(Icons.leaderboard_rounded), text: 'لوحة التنافس'),
            Tab(icon: Icon(Icons.flag_circle_rounded), text: 'تحدٍ جماعي'),
            Tab(icon: Icon(Icons.favorite_rounded), text: 'حائط التواصي'),
          ],
        ),
      ),
      body: groupAsync.when(
        data: (group) {
          if (group == null) {
            return const Center(child: Text('المجموعة غير متوفرة أو تم حذفها'));
          }

          return TabBarView(
            controller: _tabController,
            children: [
              // 1. لوحة التنافس اليومي
              LeaderboardTab(
                group: group,
                membersAsync: membersAsync,
                isDark: isDark,
              ),

              // 2. التحدي الجماعي بموعد نهائي
              ChallengeTab(groupId: widget.groupId, isDark: isDark),

              // 3. حائط التواصي والدعاء
              NudgesTab(
                groupId: widget.groupId,
                nudgesAsync: nudgesAsync,
                membersAsync: membersAsync,
                isDark: isDark,
              ),
            ],
          );
        },
        loading: () => const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 14),
              Text(
                'جارٍ تحميل بيانات المجموعة…',
                style: TextStyle(fontSize: 13, color: AppColors.inkSoft),
              ),
            ],
          ),
        ),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 40,
                  color: AppColors.inkSoft,
                ),
                const SizedBox(height: 12),
                const Text(
                  'تعذّر تحميل بيانات المجموعة',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'تأكد من اتصالك بالإنترنت وحاول مرة أخرى.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSoft.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () =>
                      ref.invalidate(groupStreamProvider(widget.groupId)),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
