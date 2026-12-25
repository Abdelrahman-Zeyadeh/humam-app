import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/user_prefs.dart';
import '../../../core/data/user/user_providers.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/islamic_pattern.dart';
import '../providers/groups_providers.dart';
import '../services/groups_service.dart';
import 'widgets/create_group_dialog.dart';
import 'widgets/group_item_card.dart';
import 'widgets/groups_empty_state.dart';
import 'widgets/join_group_dialog.dart';
import 'widgets/my_deeds_card.dart';

/// مركز مجموعات الصحبة والتنافس الإيماني.
///
/// الشاشة نفسها مجرّد تنسيق (composition) لخمسة أقسام مستقلة بمجلد
/// `widgets/` (بطاقة إنجاز اليوم، حوارا الإنشاء/الانضمام، بطاقة المجموعة
/// الواحدة، وحالة "لا مجموعات بعد") — استُخرجت من هون أثناء تفكيك الملف،
/// كان ~٨٨٤ سطراً بكل شي بملف واحد، بلا أي تغيير سلوكي.
class GroupsHubScreen extends ConsumerStatefulWidget {
  const GroupsHubScreen({super.key});

  @override
  ConsumerState<GroupsHubScreen> createState() => _GroupsHubScreenState();
}

class _GroupsHubScreenState extends ConsumerState<GroupsHubScreen> {
  bool _initialSynced = false;

  Future<void> _syncAllMyGroups([List<String>? explicitIds]) async {
    try {
      final groupIds = explicitIds ?? ref.read(myGroupIdsProvider).value ?? [];
      if (groupIds.isEmpty) return;
      final myProgress = ref.read(myDailyDeedsProgressProvider);
      final userPrefs = ref.read(userPrefsProvider);
      final name = userPrefs.userName.isNotEmpty
          ? userPrefs.userName
          : 'صاحب همّة';
      final avatarIndex = await GroupsService.instance.getMyAvatarIndex();
      final photoBase64 = await GroupsService.encodeAvatarBase64(
        userPrefs.userAvatar,
      );
      final streak = ref.read(userRepositoryProvider).bestCurrentStreakDays();
      for (final id in groupIds) {
        await GroupsService.instance.syncMyProgress(
          groupId: id,
          progress: myProgress,
          displayName: name,
          avatarIndex: avatarIndex,
          photoBase64: photoBase64,
          streak: streak,
        );
      }
    } catch (e) {
      debugPrint('Sync groups error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final myDeeds = ref.watch(myDailyDeedsProgressProvider);
    final groupIdsAsync = ref.watch(myGroupIdsProvider);
    ref.listen<AsyncValue<List<String>>>(myGroupIdsProvider, (_, next) {
      final ids = next.value;
      if (!_initialSynced && ids != null && ids.isNotEmpty) {
        _initialSynced = true;
        _syncAllMyGroups(ids);
      }
    });
    if (!_initialSynced && (groupIdsAsync.value?.isNotEmpty ?? false)) {
      _initialSynced = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _syncAllMyGroups(groupIdsAsync.value),
      );
    }

    return Scaffold(
      appBar: const GradientAppBar(
        title: 'مجموعات الصحبة والتنافس الإيماني',
        colors: [AppColors.green, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(myGroupIdsProvider);
            await _syncAllMyGroups();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              // بطاقة ترحيبية عصرية مدمجة تجمع الآية وإنجاز اليوم وأزرار المجموعات
              Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: isDark
                        ? const [Color(0xFF16352C), Color(0xFF0E231D)]
                        : const [Color(0xFF135B4C), Color(0xFF0B3C31)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.42),
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0B3C31).withValues(
                        alpha: isDark ? 0.35 : 0.18,
                      ),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    const Text(
                      '﴿ وَفِي ذَٰلِكَ فَلْيَتَنَافَسِ الْمُتَنَافِسُونَ ﴾',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.goldSoft,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.goldSoft,
                              foregroundColor: const Color(0xFF0C3A30),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                            ),
                            icon: const Icon(Icons.add_rounded, size: 19),
                            label: const Text(
                              'إنشاء مجموعة',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            onPressed: () =>
                                showCreateGroupDialog(context, ref),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.42),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                            ),
                            icon: const Icon(
                              Icons.group_add_outlined,
                              size: 18,
                            ),
                            label: const Text(
                              'انضمام برمز',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            onPressed: () => showJoinGroupDialog(context, ref),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // بطاقة إنجاز أعمال اليوم الشخصية
              MyDeedsCard(deeds: myDeeds, isDark: isDark),
              const SizedBox(height: 18),

          Row(
            children: [
              Container(
                width: 3.5,
                height: 16,
                decoration: BoxDecoration(
                  color: themeAccent(context),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.groups_rounded, size: 18, color: themeAccent(context)),
              const SizedBox(width: 6),
              const Text(
                'مجموعاتي الإيمانية',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 10),

          groupIdsAsync.when(
            data: (ids) {
              if (ids.isEmpty) {
                return GroupsEmptyState(isDark: isDark);
              }

              return Column(
                children: [
                  for (final id in ids)
                    GroupItemCard(groupId: id, isDark: isDark),
                ],
              );
            },
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (e, _) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              decoration: BoxDecoration(
                color: isDark ? AppColors.surfaceDark : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? AppColors.lineDark : AppColors.line,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: AppColors.teal.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.cloud_off_rounded,
                      size: 26,
                      color: AppColors.teal,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'تعذّر مزامنة المجموعات حالياً',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'يرجى التأكد من اتصال الإنترنت أو المحاولة مجدداً.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('إعادة المحاولة', style: TextStyle(fontSize: 13)),
                    onPressed: () {
                      ref.invalidate(myGroupIdsProvider);
                      _syncAllMyGroups();
                    },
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
}
