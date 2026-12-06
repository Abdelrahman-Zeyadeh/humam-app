import 'package:flutter/material.dart';

import 'hifz_center_screen.dart';

export 'hifz_center_screen.dart' show HifzCenterScreen, HifzHubScreen;
export 'widgets/hifz_plans_overview.dart';

/// واجهة قسم الحفظ الموحدة — تعيد التوجيه نحو [HifzCenterScreen] مع التبويب الافتراضي
class HifzScreen extends StatelessWidget {
  const HifzScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const HifzCenterScreen(initialTab: 0);
  }
}
