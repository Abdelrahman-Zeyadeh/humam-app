import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/quran/quran_database.dart' show Surah;
import '../../../../core/data/quran/quran_providers.dart'
    show allSurahsProvider;
import '../../../../core/data/user/user_prefs.dart';
import '../../../../core/text/arabic_normalizer.dart'
    show normalizeArabicSearch, sanitizeSurahNameForDisplay;
import '../../../../core/text/time_format.dart';
import '../../../../core/theme/app_card.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/widgets/app_confirmation_dialog.dart';
import '../../../mushaf/mushaf_screen.dart';
import '../../../mushaf/mushaf_surah_index_sheet.dart';
import '../../../notifications/adhan_notification_service.dart';
import '../../models/faith_group.dart';
import '../../services/groups_service.dart';
import '../../services/social_safety_service.dart';

/// تبويب "تحدي جماعي": يعرض التحدي النشط الحالي (إن وُجد) بموعد نهائي
/// وتقدّم كل عضو نحو الهدف الرقمي، مع زر لإنشاء تحدٍ جديد ولإضافة تقدّمك،
/// وسجل قابل للطي للتحديات المؤرشَفة السابقة. راجع توثيق `GroupChallenge`/
/// `GroupsService.createChallenge` لتفاصيل النموذج والأرشفة.
class ChallengeTab extends ConsumerWidget {
  const ChallengeTab({super.key, required this.groupId, required this.isDark});

  final String groupId;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = themeAccent(context);
    final activeAsync = ref.watch(_activeChallengeStreamProvider(groupId));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Icon(Icons.flag_circle_rounded, size: 20, color: accent),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'التحدي الجماعي الحالي',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
            TextButton.icon(
              icon: const Icon(Icons.add_circle_outline, size: 18),
              label: const Text('تحدٍ جديد'),
              onPressed: () =>
                  _showCreateChallengeDialog(context, ref, groupId),
            ),
          ],
        ),
        const SizedBox(height: 12),
        activeAsync.when(
          data: (challenge) {
            if (challenge == null) {
              return _QuickChallengeStarterCard(
                groupId: groupId,
                isDark: isDark,
                onCreateCustom: () =>
                    _showCreateChallengeDialog(context, ref, groupId),
              );
            }
            return _ActiveChallengeCard(
              groupId: groupId,
              challenge: challenge,
              isDark: isDark,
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
              child: Text(
                'تعذّر تحميل التحدي الحالي. يرجى التحقق من اتصال الإنترنت.',
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        _ChallengeHistorySection(groupId: groupId, isDark: isDark),
      ],
    );
  }
}

final _activeChallengeStreamProvider =
    StreamProvider.family<GroupChallenge?, String>((ref, groupId) {
  return GroupsService.instance.streamActiveChallenge(groupId);
});

final _challengeProgressStreamProvider = StreamProvider.family<
    List<ChallengeProgress>,
    ({String groupId, String challengeId})>((ref, args) {
  return GroupsService.instance.streamChallengeProgress(
    groupId: args.groupId,
    challengeId: args.challengeId,
  );
});

class _ActiveChallengeCard extends ConsumerWidget {
  const _ActiveChallengeCard({
    required this.groupId,
    required this.challenge,
    required this.isDark,
  });

  final String groupId;
  final GroupChallenge challenge;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final currentUid = GroupsService.instance.currentUserId;
    final isCreator = challenge.createdBy == currentUid;
    final progressAsync = ref.watch(
      _challengeProgressStreamProvider((
        groupId: groupId,
        challengeId: challenge.id,
      )),
    );

    final remaining = challenge.remaining;
    final isEnded = challenge.isEnded;

    final String endedLabel;
    final Color statusColor;
    if (isEnded) {
      endedLabel = 'انتهت المهلة';
      statusColor = Colors.redAccent;
    } else if (remaining.inDays >= 1) {
      endedLabel =
          'باقي ${remaining.inDays} يوم و${remaining.inHours % 24} ساعة';
      statusColor = remaining.inDays > 2 ? accent : Colors.orangeAccent;
    } else if (remaining.inHours >= 1) {
      endedLabel =
          'باقي ${remaining.inHours} ساعة و${remaining.inMinutes % 60} دقيقة';
      statusColor = Colors.orangeAccent;
    } else {
      endedLabel = 'باقي ${remaining.inMinutes} دقيقة فقط!';
      statusColor = Colors.redAccent;
    }

    return AppCard(
      child: Padding(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    challenge.title,
                    style: const TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 17.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isEnded
                            ? Icons.timer_off_outlined
                            : Icons.timer_outlined,
                        size: 13,
                        color: statusColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        endedLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'الهدف: ${challenge.targetValue} ${challenge.unit} لكل عضو — أنشأه ${challenge.createdByName}',
              style: TextStyle(
                fontSize: 12,
                color: onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 16),
            progressAsync.when(
              data: (progressList) {
                final mine =
                    progressList.where((p) => p.userId == currentUid).toList();
                final myValue = mine.isEmpty ? 0 : mine.first.value;
                final myPercent = (myValue / challenge.targetValue).clamp(
                  0.0,
                  1.0,
                );

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'تقدّمك: $myValue / ${challenge.targetValue} ${challenge.unit}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                        Text(
                          '${(myPercent * 100).toInt()}%',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: myPercent,
                        minHeight: 8,
                        backgroundColor: onSurface.withValues(alpha: 0.08),
                        valueColor: AlwaysStoppedAnimation(accent),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'لوحة شرف وإنجاز الأعضاء',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (progressList.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'لا أحد بدأ التقدّم بعد — كن أول من يشارك',
                          style: TextStyle(
                            fontSize: 12,
                            color: onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                      )
                    else
                      for (var i = 0; i < progressList.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 22,
                                child: i < 3
                                    ? Icon(
                                        Icons.workspace_premium_rounded,
                                        size: 16,
                                        color: i == 0
                                            ? const Color(0xFFD4AF37)
                                            : i == 1
                                                ? const Color(0xFFA8B2B8)
                                                : const Color(0xFFCD7F32),
                                      )
                                    : Text(
                                        '${i + 1}.',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  progressList[i].displayName,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight:
                                        progressList[i].userId == currentUid
                                            ? FontWeight.w800
                                            : FontWeight.w500,
                                    color: progressList[i].userId == currentUid
                                        ? accent
                                        : onSurface,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                '${progressList[i].value} ${challenge.unit}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: onSurface.withValues(alpha: 0.75),
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                );
              },
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              ),
              error: (e, _) =>
                  const Text('تعذّر جلب التقدّم — أعد المحاولة بعد لحظات'),
            ),
            const SizedBox(height: 16),
            // الزر الأساسي بعرض كامل، والأزرار الثانوية في `Wrap` تحته —
            // ثلاثة أزرار بصف واحد كانت تنهار بـoverflow على الشاشات الضيقة.
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.add_task_rounded, size: 18),
                label: const Text('تسجيل إنجاز'),
                onPressed: () =>
                    _showContributeDialog(context, ref, groupId, challenge),
              ),
            ),
            if (challenge.surahStartPage != null ||
                challenge.title.startsWith('حفظ جماعي') ||
                (isCreator && challenge.isEnded)) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (challenge.surahStartPage != null ||
                      challenge.title.startsWith('حفظ جماعي'))
                    OutlinedButton.icon(
                      icon: const Icon(Icons.menu_book_rounded, size: 18),
                      label: const Text('المصحف'),
                      onPressed: () async {
                        if (challenge.surahStartPage != null) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => MushafScreen(
                                initialPage: challenge.surahStartPage,
                              ),
                            ),
                          );
                        } else {
                          final page = await MushafSurahIndexSheet.show(
                            context,
                            currentPage: 1,
                          );
                          if (page != null && context.mounted) {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => MushafScreen(initialPage: page),
                              ),
                            );
                          }
                        }
                      },
                    ),
                  if (isCreator && challenge.isEnded)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.archive_outlined, size: 18),
                      label: const Text('أرشفة'),
                      onPressed: () => GroupsService.instance.archiveChallenge(
                        groupId: groupId,
                        challengeId: challenge.id,
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChallengeHistorySection extends ConsumerWidget {
  const _ChallengeHistorySection({required this.groupId, required this.isDark});

  final String groupId;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(_challengeHistoryStreamProvider(groupId));
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return historyAsync.when(
      data: (history) {
        if (history.isEmpty) return const SizedBox.shrink();
        return ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(
            'سجل التحديات السابقة (${history.length})',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
          ),
          children: [
            for (final c in history)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.emoji_events_outlined),
                title: Text(c.title, style: const TextStyle(fontSize: 13)),
                subtitle: Text(
                  'الهدف ${c.targetValue} ${c.unit} — انتهى ${_formatDate(c.endDate)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ),
          ],
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }

  static String _formatDate(DateTime d) => '${d.year}/${d.month}/${d.day}';
}

final _challengeHistoryStreamProvider =
    StreamProvider.family<List<GroupChallenge>, String>((ref, groupId) {
  return GroupsService.instance.streamChallengeHistory(groupId);
});

Future<void> _showCreateChallengeDialog(
  BuildContext context,
  WidgetRef ref,
  String groupId,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CreateChallengeSheet(groupId: groupId, parentRef: ref),
  );
}

class _ChallengePreset {
  const _ChallengePreset({
    required this.label,
    required this.title,
    required this.target,
    required this.unit,
    required this.days,
    required this.icon,
  });

  final String label;
  final String title;
  final int target;
  final String unit;
  final int days;
  final IconData icon;
}

const List<_ChallengePreset> _kChallengePresets = [
  _ChallengePreset(
    label: 'ختمة قرآن',
    title: 'ختمة القرآن الجماعية',
    target: 604,
    unit: 'صفحة',
    days: 30,
    icon: Icons.menu_book_rounded,
  ),
  _ChallengePreset(
    label: 'أذكار وتسبيح',
    title: 'تحدي الأذكار والاستغفار',
    target: 1000,
    unit: 'تسبيحة',
    days: 7,
    icon: Icons.fingerprint_rounded,
  ),
  _ChallengePreset(
    label: 'صلاة الضحى',
    title: 'المحافظة على صلاة الضحى',
    target: 10,
    unit: 'أيام',
    days: 10,
    icon: Icons.wb_sunny_outlined,
  ),
  _ChallengePreset(
    label: 'قيام الليل',
    title: 'تحدي إحياء قيام الليل',
    target: 14,
    unit: 'ركعة',
    days: 7,
    icon: Icons.nights_stay_outlined,
  ),
];

class _CreateChallengeSheet extends StatefulWidget {
  const _CreateChallengeSheet({required this.groupId, required this.parentRef});

  final String groupId;
  final WidgetRef parentRef;

  @override
  State<_CreateChallengeSheet> createState() => _CreateChallengeSheetState();
}

class _CreateChallengeSheetState extends State<_CreateChallengeSheet> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _unitCtrl = TextEditingController(text: 'صفحة');
  final TextEditingController _targetCtrl = TextEditingController(text: '100');
  final TextEditingController _surahCtrl = TextEditingController(
    text: 'سورة الملك',
  );
  final TextEditingController _dailyQuotaCtrl = TextEditingController(
    text: '5',
  );
  final TextEditingController _daysCtrl = TextEditingController(text: '7');

  bool _isHifzTask = false;
  String _hifzUnit = 'آية';
  int _durationDays = 7;
  int? _selectedSurahNumber = 67;
  int? _selectedSurahStartPage = 562;
  final List<TimeOfDay> _hifzReminderTimes = [
    const TimeOfDay(hour: 6, minute: 0),
    const TimeOfDay(hour: 20, minute: 0),
  ];
  bool _saving = false;

  Future<void> _pickSurahWithSearch() async {
    final surahs = await widget.parentRef.read(allSurahsProvider.future);
    if (!mounted) return;
    final picked = await showModalBottomSheet<Surah>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => _GroupSurahPickerSheet(
        surahs: surahs,
        selectedSurahNumber: _selectedSurahNumber,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedSurahNumber = picked.id;
        _selectedSurahStartPage = picked.startPage;
        _surahCtrl.text = 'سورة ${sanitizeSurahNameForDisplay(picked.nameAr)}';
      });
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _unitCtrl.dispose();
    _targetCtrl.dispose();
    _surahCtrl.dispose();
    _dailyQuotaCtrl.dispose();
    _daysCtrl.dispose();
    super.dispose();
  }

  void _setDurationDays(int days) {
    final clamped = days.clamp(1, 365);
    setState(() {
      _durationDays = clamped;
      _daysCtrl.text = '$clamped';
      _daysCtrl.selection = TextSelection.fromPosition(
        TextPosition(offset: _daysCtrl.text.length),
      );
    });
  }

  Future<void> _pickEndDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = today.add(Duration(days: _durationDays));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today.add(const Duration(days: 1)),
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      final diff = picked.difference(today).inDays;
      if (diff >= 1) {
        _setDurationDays(diff);
      }
    }
  }

  String _formatEndDatePreview() {
    final end = DateTime.now().add(Duration(days: _durationDays));
    const weekdays = [
      'الإثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    final wd = weekdays[end.weekday - 1];
    return 'ينتهي يوم $wd ${toArabicDigits(end.year)}/${toArabicDigits(end.month)}/${toArabicDigits(end.day)}';
  }

  Future<void> _submit() async {
    String title;
    String unit;
    int target;
    final effectiveDays =
        (int.tryParse(_daysCtrl.text.trim()) ?? _durationDays).clamp(1, 365);

    if (_isHifzTask) {
      final scope = _surahCtrl.text.trim();
      final quota = int.tryParse(_dailyQuotaCtrl.text.trim()) ?? 0;
      if (scope.isEmpty || quota <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('يرجى إدخال اسم السورة/الورد والكمية اليومية'),
          ),
        );
        return;
      }
      unit = _hifzUnit;
      target = (quota * effectiveDays).clamp(1, 100000);
      final rawTitle = 'حفظ جماعي: $scope ($quota $unit/يوم)';
      title = rawTitle.length > 80 ? rawTitle.substring(0, 80) : rawTitle;
    } else {
      title = _titleCtrl.text.trim();
      unit = _unitCtrl.text.trim().isEmpty ? 'نقطة' : _unitCtrl.text.trim();
      target = int.tryParse(_targetCtrl.text.trim()) ?? 0;
      if (title.isEmpty || target <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('يرجى إدخال عنوان التحدي وهدف رقمي صحيح'),
          ),
        );
        return;
      }
      if (title.length > 80) title = title.substring(0, 80);
    }

    setState(() => _saving = true);
    final userPrefs = widget.parentRef.read(userPrefsProvider);
    final startDate = DateTime.now();
    final endDate = startDate.add(Duration(days: effectiveDays));

    try {
      final challenge = await GroupsService.instance.createChallenge(
        groupId: widget.groupId,
        title: title,
        unit: unit,
        targetValue: target,
        startDate: startDate,
        endDate: endDate,
        creatorName:
            userPrefs.userName.isNotEmpty ? userPrefs.userName : 'صاحب همّة',
        surahNumber: _isHifzTask ? _selectedSurahNumber : null,
        surahStartPage: _isHifzTask ? _selectedSurahStartPage : null,
      );
      await AdhanNotificationService.instance
          .scheduleGroupChallengeDeadlineReminder(
        challengeId: challenge.id,
        challengeTitle: challenge.title,
        endDate: challenge.endDate,
      );

      if (_isHifzTask) {
        for (var i = 0; i < _hifzReminderTimes.length; i++) {
          final t = _hifzReminderTimes[i];
          await AdhanNotificationService.instance.scheduleGroupMemberReminder(
            key: 'hifz_${challenge.id}_$i',
            title: 'موعد ورد الحفظ الجماعي',
            body: challenge.title,
            hour: t.hour,
            minute: t.minute,
            daily: true,
          );
        }
      }

      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('تعذّر إنشاء التحدي: $e')));
      setState(() => _saving = false);
    }
  }

  InputDecoration _fieldDecoration(
    BuildContext context, {
    required String label,
    String? hint,
    IconData? icon,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon != null ? Icon(icon, size: 19, color: accent) : null,
      filled: true,
      fillColor:
          isDark ? Colors.white.withValues(alpha: 0.05) : AppColors.paper2,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppCard.border(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppCard.border(context)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: accent, width: 1.4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = themeAccent(context);
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;
    final sheetBg = Theme.of(context).scaffoldBackgroundColor;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.40),
          width: 1.1,
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: onSurface.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 1. الرأس
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            accent.withValues(alpha: 0.20),
                            goldColor.withValues(alpha: 0.14),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: goldColor.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Icon(
                        _isHifzTask
                            ? Icons.menu_book_rounded
                            : Icons.emoji_events_rounded,
                        color: goldColor,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isHifzTask
                                ? 'مهمة حفظ جماعية'
                                : 'إنشاء تحدٍ جماعي جديد',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: onSurface,
                            ),
                          ),
                          Text(
                            'حدّد الهدف والمدة التي تناسب مجموعتك',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: onSurface.withValues(alpha: 0.62),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // 2. محوّل نوع التحدي بتصميم متوازن
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : AppColors.paper2,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppCard.border(context)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ModeTabPill(
                          label: 'تحدٍ عام',
                          icon: Icons.flag_rounded,
                          selected: !_isHifzTask,
                          accent: accent,
                          onTap: () => setState(() => _isHifzTask = false),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _ModeTabPill(
                          label: 'مهمة حفظ جماعية',
                          icon: Icons.menu_book_rounded,
                          selected: _isHifzTask,
                          accent: accent,
                          onTap: () => setState(() => _isHifzTask = true),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 3. الحقول حسب النوع
                if (!_isHifzTask) ...[
                  Text(
                    'قوالب سريعة (اختياري):',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: onSurface.withValues(alpha: 0.72),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _kChallengePresets.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, idx) {
                        final p = _kChallengePresets[idx];
                        return ActionChip(
                          avatar: Icon(p.icon, size: 15, color: goldColor),
                          label: Text(
                            p.label,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          onPressed: () {
                            setState(() {
                              _titleCtrl.text = p.title;
                              _targetCtrl.text = '${p.target}';
                              _unitCtrl.text = p.unit;
                            });
                            _setDurationDays(p.days);
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _titleCtrl,
                    decoration: _fieldDecoration(
                      context,
                      label: 'عنوان التحدي',
                      hint: 'مثلاً: ختمة جماعية أو قراءة سورة البقرة',
                      icon: Icons.edit_outlined,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _targetCtrl,
                          keyboardType: TextInputType.number,
                          decoration: _fieldDecoration(
                            context,
                            label: 'الهدف الرقمي',
                            icon: Icons.track_changes_rounded,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _unitCtrl,
                          decoration: _fieldDecoration(
                            context,
                            label: 'الوحدة',
                            hint: 'صفحة / تسبيحة / ركعة',
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  TextField(
                    controller: _surahCtrl,
                    onChanged: (_) {
                      _selectedSurahNumber = null;
                      _selectedSurahStartPage = null;
                    },
                    decoration: _fieldDecoration(
                      context,
                      label: 'السورة أو نطاق الحفظ',
                      hint: 'مثلاً: سورة الملك / جزء عمّ',
                      icon: Icons.menu_book_outlined,
                    ).copyWith(
                      suffixIcon: TextButton.icon(
                        onPressed: _pickSurahWithSearch,
                        icon: const Icon(Icons.search_rounded, size: 18),
                        label: const Text('المصحف'),
                      ),
                    ),
                  ),
                  if (_selectedSurahStartPage != null) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => MushafScreen(
                              initialPage: _selectedSurahStartPage,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.visibility_outlined, size: 16),
                        label: Text(
                          'معاينة السورة في المصحف (ص ${toArabicDigits(_selectedSurahStartPage!)})',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _dailyQuotaCtrl,
                          keyboardType: TextInputType.number,
                          decoration: _fieldDecoration(
                            context,
                            label: 'الورد اليومي',
                            icon: Icons.repeat_rounded,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _hifzUnit,
                          decoration: _fieldDecoration(
                            context,
                            label: 'الوحدة',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'آية',
                              child: Text('آية/يوم'),
                            ),
                            DropdownMenuItem(
                              value: 'صفحة',
                              child: Text('صفحة/يوم'),
                            ),
                          ],
                          onChanged: (v) =>
                              setState(() => _hifzUnit = v ?? _hifzUnit),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'مواعيد التذكير اليومية:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: onSurface.withValues(alpha: 0.78),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var i = 0; i < _hifzReminderTimes.length; i++)
                        InputChip(
                          label: Text(
                            '${toArabicDigits(_hifzReminderTimes[i].hour.toString().padLeft(2, '0'))}:${toArabicDigits(_hifzReminderTimes[i].minute.toString().padLeft(2, '0'))}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          onDeleted: _hifzReminderTimes.length > 1
                              ? () => setState(
                                    () => _hifzReminderTimes.removeAt(i),
                                  )
                              : null,
                        ),
                      if (_hifzReminderTimes.length < 4)
                        ActionChip(
                          avatar: const Icon(Icons.add_alarm_rounded, size: 16),
                          label: const Text(
                            'إضافة موعد',
                            style: TextStyle(fontSize: 11.5),
                          ),
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: context,
                              initialTime: const TimeOfDay(hour: 16, minute: 0),
                            );
                            if (picked != null && mounted) {
                              setState(() => _hifzReminderTimes.add(picked));
                            }
                          },
                        ),
                    ],
                  ),
                ],

                const SizedBox(height: 18),

                // 4. اختيار المدة المرن بالكامل (أيام مخصصة + أزرار سريعة + تقويم)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : AppColors.paper2,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_month_rounded,
                            size: 18,
                            color: goldColor,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              'مدة التحدي (اختر أي عدد أيام يناسبك)',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: onSurface,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                            onPressed: _pickEndDate,
                            icon: Icon(
                              Icons.date_range_rounded,
                              size: 16,
                              color: accent,
                            ),
                            label: Text(
                              'من التقويم',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // عدّاد تفاعلي + إدخال رقمي حر لأي مدة (1..365 يوم)
                      Row(
                        children: [
                          _DurationStepBtn(
                            icon: Icons.remove_rounded,
                            onTap: () => _setDurationDays(_durationDays - 1),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _daysCtrl,
                              textAlign: TextAlign.center,
                              keyboardType: TextInputType.number,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: accent,
                              ),
                              decoration: InputDecoration(
                                suffixText: 'يوم',
                                suffixStyle: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: onSurface.withValues(alpha: 0.6),
                                ),
                                isDense: true,
                                filled: true,
                                fillColor: AppCard.surface(context),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                    color: AppCard.border(context),
                                  ),
                                ),
                              ),
                              onChanged: (v) {
                                final parsed = int.tryParse(v.trim());
                                if (parsed != null && parsed >= 1) {
                                  setState(
                                    () => _durationDays = parsed.clamp(1, 365),
                                  );
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          _DurationStepBtn(
                            icon: Icons.add_rounded,
                            onTap: () => _setDurationDays(_durationDays + 1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // اختصارات سريعة
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final d in const [1, 3, 5, 7, 10, 14, 21, 30])
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => _setDurationDays(d),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: _durationDays == d
                                      ? accent
                                      : AppCard.surface(context),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: _durationDays == d
                                        ? accent
                                        : AppCard.border(context),
                                  ),
                                ),
                                child: Text(
                                  d == 1
                                      ? 'يوم واحد'
                                      : (d == 2
                                          ? 'يومان'
                                          : '${toArabicDigits(d)} أيام'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _durationDays == d
                                        ? Colors.white
                                        : onSurface.withValues(alpha: 0.8),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(
                            Icons.event_available_rounded,
                            size: 14,
                            color: accent,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _formatEndDatePreview(),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                AppPrimaryButton(
                  label: _saving ? 'جارٍ الإنشاء...' : 'إطلاق التحدي الجماعي',
                  icon: Icons.rocket_launch_rounded,
                  loading: _saving,
                  onPressed: _saving ? null : _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeTabPill extends StatelessWidget {
  const _ModeTabPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color:
                  selected ? Colors.white : onSurface.withValues(alpha: 0.65),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color:
                    selected ? Colors.white : onSurface.withValues(alpha: 0.78),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DurationStepBtn extends StatelessWidget {
  const _DurationStepBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    return Material(
      color: AppCard.surface(context),
      shape: CircleBorder(
        side: BorderSide(color: accent.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, size: 20, color: accent),
        ),
      ),
    );
  }
}

Future<void> _showContributeDialog(
  BuildContext context,
  WidgetRef ref,
  String groupId,
  GroupChallenge challenge,
) async {
  final addValue = await showDialog<int>(
    context: context,
    builder: (_) => _ContributeDialog(challenge: challenge),
  );
  if (addValue == null || addValue <= 0) return;

  final validation = ProgressValidator.validateChallengeContribution(
    unit: challenge.unit,
    addValue: addValue,
  );
  if (!validation.isValid) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(validation.error ?? 'قيمة غير صالحة'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
    return;
  }

  final userPrefs = ref.read(userPrefsProvider);
  await GroupsService.instance.contributeToChallenge(
    groupId: groupId,
    challengeId: challenge.id,
    addValue: addValue,
    displayName:
        userPrefs.userName.isNotEmpty ? userPrefs.userName : 'صاحب همّة',
    avatarIndex: await GroupsService.instance.getMyAvatarIndex(),
  );
  await AdhanNotificationService.instance
      .scheduleGroupChallengeDeadlineReminder(
    challengeId: challenge.id,
    challengeTitle: challenge.title,
    endDate: challenge.endDate,
  );
}

class _ContributeDialog extends StatefulWidget {
  const _ContributeDialog({required this.challenge});

  final GroupChallenge challenge;

  @override
  State<_ContributeDialog> createState() => _ContributeDialogState();
}

class _ContributeDialogState extends State<_ContributeDialog> {
  final TextEditingController _valueCtrl = TextEditingController();

  @override
  void dispose() {
    _valueCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppConfirmationDialog(
      title: 'أضف تقدّمك',
      icon: Icons.trending_up_rounded,
      confirmLabel: 'إضافة',
      cancelLabel: 'إلغاء',
      onConfirm: () {
        final v = int.tryParse(_valueCtrl.text.trim()) ?? 0;
        Navigator.pop(context, v);
      },
      onCancel: () => Navigator.pop(context),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _valueCtrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'عدد ${widget.challenge.unit} المنجَزة الآن',
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            children: [
              for (final preset in const [1, 5, 10])
                ActionChip(
                  label: Text('+$preset ${widget.challenge.unit}'),
                  onPressed: () => Navigator.pop(context, preset),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GroupSurahPickerSheet extends StatefulWidget {
  const _GroupSurahPickerSheet({
    required this.surahs,
    this.selectedSurahNumber,
  });

  final List<Surah> surahs;
  final int? selectedSurahNumber;

  @override
  State<_GroupSurahPickerSheet> createState() => _GroupSurahPickerSheetState();
}

class _GroupSurahPickerSheetState extends State<_GroupSurahPickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Surah> get _filtered {
    final raw = _searchCtrl.text.trim();
    if (raw.isEmpty) return widget.surahs;
    final normQ = normalizeArabicSearch(raw);
    return widget.surahs.where((s) {
      return '${s.id}' == raw ||
          normalizeArabicSearch(s.nameArPlain).contains(normQ) ||
          normalizeArabicSearch(s.nameAr).contains(normQ);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final items = _filtered;

    final media = MediaQuery.of(context);
    // لوحة المفاتيح كانت تدفع الشيت للأعلى بينما ارتفاعه ثابت 72% من الشاشة
    // كاملة → overflow. نحسب الارتفاع من المساحة المتبقية فعلياً.
    final availableHeight =
        media.size.height - media.viewInsets.bottom - media.padding.top;
    final preferredHeight = availableHeight * 0.72;
    final sheetHeight = availableHeight <= 260
        ? availableHeight
        : (preferredHeight < 260 ? 260.0 : preferredHeight);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: SizedBox(
          height: sheetHeight,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Icon(Icons.menu_book_rounded, color: accent),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'اختر السورة للحفظ من المصحف',
                        style: TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'ابحث باسم السورة أو رقمها...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () =>
                                setState(() => _searchCtrl.clear()),
                          )
                        : null,
                    isDense: true,
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: items.isEmpty
                    ? const Center(child: Text('لا توجد سورة مطابقة للبحث'))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final s = items[idx];
                          final selected = s.id == widget.selectedSurahNumber;
                          return ListTile(
                            leading: CircleAvatar(
                              radius: 16,
                              backgroundColor: selected
                                  ? accent
                                  : accent.withValues(alpha: 0.12),
                              child: Text(
                                toArabicDigits(s.id),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: selected ? Colors.white : accent,
                                ),
                              ),
                            ),
                            title: Text(
                              'سورة ${sanitizeSurahNameForDisplay(s.nameAr)}',
                              style: const TextStyle(
                                fontFamily: 'Amiri',
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              'الصفحة ${toArabicDigits(s.startPage)} · ${toArabicDigits(s.ayahCount)} آية',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: onSurface.withValues(alpha: 0.6),
                              ),
                            ),
                            trailing: selected
                                ? Icon(
                                    Icons.check_circle_rounded,
                                    color: accent,
                                  )
                                : const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.of(context).pop(s),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickChallengeStarterCard extends ConsumerStatefulWidget {
  const _QuickChallengeStarterCard({
    required this.groupId,
    required this.isDark,
    required this.onCreateCustom,
  });

  final String groupId;
  final bool isDark;
  final VoidCallback onCreateCustom;

  @override
  ConsumerState<_QuickChallengeStarterCard> createState() =>
      _QuickChallengeStarterCardState();
}

class _QuickChallengeStarterCardState
    extends ConsumerState<_QuickChallengeStarterCard> {
  bool _launching = false;

  static const _quickTemplates = [
    (
      // سورة الملك ٣٠ آية بالضبط — الهدف ٣٠ خلال ٧ أيام (~٤-٥ آيات يومياً).
      // كان سابقاً وسم "١ آية/يوم" مع هدف ٣٠/٧ أيام (تناقض واضح).
      title: 'حفظ جماعي: سورة الملك',
      unit: 'آية',
      target: 30,
      days: 7,
      icon: Icons.menu_book_rounded,
      surahNumber: 67,
      surahStartPage: 562,
      subtitle: 'سورة الملك · ٣٠ آية · ٧ أيام',
    ),
    (
      title: 'ورد التلاوة اليومي (٤ صفحات/يوم)',
      unit: 'صفحة',
      target: 28,
      days: 7,
      icon: Icons.auto_stories_rounded,
      surahNumber: null,
      surahStartPage: null,
      subtitle: '٢٨ صفحة · ٧ أيام',
    ),
    (
      title: 'أذكار الصباح والمساء',
      unit: 'ورد',
      target: 6,
      days: 3,
      icon: Icons.wb_sunny_outlined,
      surahNumber: null,
      surahStartPage: null,
      subtitle: '٦ أوراد · ٣ أيام',
    ),
  ];

  Future<void> _startInstant(
    ({
      String title,
      String unit,
      int target,
      int days,
      IconData icon,
      int? surahNumber,
      int? surahStartPage,
      String subtitle,
    }) template,
  ) async {
    if (_launching) return;
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'بدء التحدي الجماعي؟',
      message: '${template.title}\n(${template.subtitle})',
      confirmLabel: 'بدء التحدي',
      icon: template.icon,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _launching = true);
    try {
      final userPrefs = ref.read(userPrefsProvider);
      final creator =
          userPrefs.userName.isNotEmpty ? userPrefs.userName : 'صاحب همّة';
      final now = DateTime.now();
      final challenge = await GroupsService.instance.createChallenge(
        groupId: widget.groupId,
        title: template.title,
        unit: template.unit,
        targetValue: template.target,
        startDate: now,
        endDate: now.add(Duration(days: template.days)),
        creatorName: creator,
        surahNumber: template.surahNumber,
        surahStartPage: template.surahStartPage,
      );
      await AdhanNotificationService.instance
          .scheduleGroupChallengeDeadlineReminder(
        challengeId: challenge.id,
        challengeTitle: challenge.title,
        endDate: challenge.endDate,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('تم بدء التحدي: ${template.title}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر بدء التحدي، حاول مرة أخرى')),
      );
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.rocket_launch_rounded, size: 20, color: accent),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'ابدأ تحدياً سريعاً بضغطة واحدة',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'لا يوجد تحدٍ نشط حالياً — اختر أحد القوالب الجاهزة أو صمّم تحديك الخاص:',
            style: TextStyle(
              fontSize: 12,
              color: onSurface.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 12),
          for (final t in _quickTemplates)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: widget.isDark ? 0.08 : 0.05),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent.withValues(alpha: 0.22)),
              ),
              child: ListTile(
                dense: true,
                leading: Icon(t.icon, color: accent),
                title: Text(
                  t.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  t.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: onSurface.withValues(alpha: 0.6),
                  ),
                ),
                trailing: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: _launching ? null : () => _startInstant(t),
                  child: const Text('بدء', style: TextStyle(fontSize: 12)),
                ),
              ),
            ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: _launching ? null : widget.onCreateCustom,
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: const Text('إنشاء تحدٍ مخصّص'),
          ),
        ],
      ),
    );
  }
}
