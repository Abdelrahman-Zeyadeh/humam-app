import 'package:flutter/material.dart';

import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../groups/ui/groups_hub_screen.dart';
import 'profile_shared_widgets.dart';

/// قسم "التحديات والمجموعات": بطاقة دعوة للانضمام إلى تحدٍّ أو مجموعة
/// إيمانية جديدة.
class ChallengesGroupsCard extends StatelessWidget {
  const ChallengesGroupsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    return Column(
      children: [
        const SectionHeader(title: 'التحديات والمجموعات'),
        const SizedBox(height: 10),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const GroupsHubScreen()),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.emoji_events_outlined, color: gold),
              const SizedBox(width: 10),
              const Flexible(
                child: Text(
                  'انضم إلى تحدٍّ أو مجموعة إيمانية جديدة',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
