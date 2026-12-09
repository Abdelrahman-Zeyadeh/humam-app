import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/user_prefs.dart';
import '../../../core/data/user/user_providers.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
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
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncAllMyGroups();
    });
  }

  Future<void> _syncAllMyGroups() async {
    try {
      final groupIds = ref.read(myGroupIdsProvider).value ?? [];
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

    return Scaffold(
      // هيدر بتدرّج كحلي موحَّد مع بقية الأقسام (`khatma`/`azkar`/"أدواتي"/`hifz`:
      // [AppColors.blue, AppColors.navy]) — كان تيل/كحلي هون وحده بلا سبب
      // موحِّد. `teal` بقي كلون تمييز محلي (شارات/أيقونات القسم) لا كخلفية هيدر.
      appBar: const GradientAppBar(
        title: 'مجموعات الصحبة والتنافس الإيماني',
        colors: [AppColors.blue, AppColors.navy],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // بنر الآية المحفزة للصحبة الصالحة
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.teal.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.teal.withValues(alpha: 0.22),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: AppColors.teal,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '﴿ وَفِي ذَٰلِكَ فَلْيَتَنَافَسِ الْمُتَنَافِسُونَ ﴾ — تنافسوا في الطاعات وأحيوا سنن اليوم والليلة معاً',
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white70 : AppColors.ink,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // بطاقة إنجاز أعمال اليوم والليلة الشخصية
          MyDeedsCard(deeds: myDeeds, isDark: isDark),
          const SizedBox(height: 18),

          // أزرار إنشاء / انضمام لمجموعة
          Row(
            children: [
              Expanded(
                child: AppPrimaryButton(
                  label: 'إنشاء مجموعة',
                  icon: Icons.add,
                  color: AppColors.gold,
                  onPressed: () => showCreateGroupDialog(context, ref),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.group_add_outlined, size: 18),
                  label: const Text('الانضمام برمز'),
                  onPressed: () => showJoinGroupDialog(context, ref),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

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
    );
  }
}
