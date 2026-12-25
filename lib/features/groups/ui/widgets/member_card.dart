import 'dart:convert' show base64Decode;
import 'dart:io' show File;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/user/user_prefs.dart';
import '../../../../core/text/time_format.dart' show toArabicDigits;
import '../../../../core/theme/app_colors.dart';
import '../../models/faith_group.dart';
import '../../models/group_avatars.dart';

String _lastUpdatedLabel(DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inMinutes < 2) return 'حدّث الآن';
  if (diff.inMinutes < 60) return 'قبل ${toArabicDigits(diff.inMinutes)} د';
  if (diff.inHours < 24 && dt.day == DateTime.now().day) {
    return 'قبل ${toArabicDigits(diff.inHours)} س';
  }
  if (diff.inDays == 1) return 'آخر تحديث: أمس';
  if (diff.inDays < 7) return 'منذ ${toArabicDigits(diff.inDays)} أيام';
  return 'قبل أسبوع+';
}

/// بطاقة عضو واحد بلوحة التنافس: الرتبة، الصورة الشخصية أو الأفاتار، الاسم، إنجاز اليوم،
/// أركان اليوم، وزر التشجيع (لغير المستخدم الحالي).
class MemberCard extends ConsumerWidget {
  const MemberCard({
    super.key,
    required this.member,
    required this.rank,
    required this.totalMembers,
    required this.isMe,
    required this.isDark,
    required this.onNudge,
    this.onQuickReact,
    this.onReport,
    this.onBlock,
    this.isBlocked = false,
  });

  final GroupMember member;
  final int rank;
  final int totalMembers;
  final bool isMe;
  final bool isDark;
  final VoidCallback onNudge;
  final void Function(String emoji, String message)? onQuickReact;
  final VoidCallback? onReport;
  final VoidCallback? onBlock;
  final bool isBlocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final score = member.progress.scorePercentage;
    final accent = themeAccent(context);
    final showRankBadge = totalMembers > 1;

    Color rankColor;
    String rankLabel = '$rank';
    if (rank == 1) {
      rankColor = const Color(0xFFD4AF37); // Gold
      rankLabel = 'الأول';
    } else if (rank == 2) {
      rankColor = const Color(0xFFA0A0A0); // Silver
      rankLabel = 'الثاني';
    } else if (rank == 3) {
      rankColor = const Color(0xFFCD7F32); // Bronze
      rankLabel = 'الثالث';
    } else {
      rankColor = isDark ? Colors.white38 : Colors.black38;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: isMe
            ? LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: isDark
                    ? [
                        accent.withValues(alpha: 0.18),
                        const Color(0xFF14211D),
                      ]
                    : [
                        accent.withValues(alpha: 0.09),
                        const Color(0xFFFBF8F0),
                      ],
              )
            : null,
        color: isMe
            ? null
            : (isDark ? AppColors.surfaceDark : Colors.white),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isMe
              ? accent.withValues(alpha: 0.75)
              : (showRankBadge && rank <= 3
                  ? rankColor.withValues(alpha: 0.55)
                  : (isDark ? AppColors.lineDark : AppColors.line)),
          width: isMe ? 1.5 : 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: (showRankBadge && rank == 1
                    ? rankColor
                    : Colors.black)
                .withValues(alpha: isDark ? 0.22 : (rank == 1 ? 0.1 : 0.04)),
            blurRadius: rank == 1 ? 12 : 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          if (showRankBadge && rank <= 3)
            Container(
              height: 3,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [rankColor, rankColor.withValues(alpha: 0.35)],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
          children: [
            Row(
              children: [
                // رتبة العضو — تُخفى كلياً لو كان المستخدم العضو الوحيد
                // بالمجموعة (راجع توثيق [totalMembers] أعلاه).
                if (showRankBadge) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: rankColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: rankColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      rankLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: rankColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],

                // الصورة الشخصية للعضو (إن وُجدت) أو أفاتاره المختار كبديل.
                Builder(
                  builder: (context) {
                    final avatar = groupAvatarByIndex(member.avatarIndex);
                    ImageProvider? photoProvider;
                    if (member.photoBase64 != null &&
                        member.photoBase64!.isNotEmpty) {
                      try {
                        photoProvider = MemoryImage(
                          base64Decode(member.photoBase64!),
                        );
                      } catch (_) {}
                    } else if (isMe) {
                      final localPath = ref.read(userPrefsProvider).userAvatar;
                      if (localPath.isNotEmpty &&
                          File(localPath).existsSync()) {
                        photoProvider = FileImage(File(localPath));
                      }
                    }
                    return CircleAvatar(
                      radius: 19,
                      backgroundColor: avatar.color.withValues(alpha: 0.18),
                      backgroundImage: photoProvider,
                      onBackgroundImageError:
                          photoProvider == null ? null : (_, __) {},
                      child: photoProvider == null
                          ? Icon(avatar.icon, color: avatar.color, size: 18)
                          : null,
                    );
                  },
                ),
                const SizedBox(width: 10),

                // اسم العضو والشارة
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              member.displayName,
                              style: TextStyle(
                                fontFamily: 'Amiri',
                                fontSize: 15.5,
                                fontWeight:
                                    isMe ? FontWeight.bold : FontWeight.w700,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isMe) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'أنت',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: accent,
                                ),
                              ),
                            ),
                          ] else if (isBlocked) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.grey.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'محظور',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'إنجاز اليوم: ${toArabicDigits(score)}٪',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: score >= 80
                                  ? const Color(0xFF2E7D32)
                                  : (isDark ? Colors.white60 : Colors.black54),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            _lastUpdatedLabel(member.lastUpdated),
                            style: TextStyle(
                              fontSize: 10.5,
                              color: isDark ? Colors.white38 : Colors.black45,
                            ),
                          ),
                          // سلسلة استمرار حقيقية (يومان متتاليان فأكثر — لا تُعرض
                          // في اليوم الأول بمفرده حتى لا يظهر ستريك 1 فور الإنشاء).
                          if (member.currentStreak >= 2)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.local_fire_department_rounded,
                                  size: 13.5,
                                  color: isDark
                                      ? AppColors.goldOnDark
                                      : const Color(0xFFB5622A),
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  '${member.currentStreak} أيام',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? AppColors.goldOnDark
                                        : const Color(0xFFB5622A),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      if (_badgesFor(member, rank, totalMembers).isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final b in _badgesFor(member, rank, totalMembers))
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: b.$3.withValues(
                                    alpha: isDark ? 0.14 : 0.09,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: b.$3.withValues(alpha: 0.28),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(b.$2, size: 11.5, color: b.$3),
                                    const SizedBox(width: 3),
                                    Text(
                                      b.$1,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: b.$3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                // مؤشر النسبة الدائري
                Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 42,
                      height: 42,
                      child: CircularProgressIndicator(
                        value: score / 100.0,
                        strokeWidth: 3.5,
                        backgroundColor: isDark
                            ? Colors.white12
                            : Colors.black.withValues(alpha: 0.06),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          score >= 80 ? const Color(0xFF2E7D32) : accent,
                        ),
                      ),
                    ),
                    Text(
                      '$score%',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 12),
            Divider(
              height: 1,
              color: isDark ? AppColors.lineDark : AppColors.line,
            ),
            const SizedBox(height: 10),

            // تفاصيل أركان اليوم (أو إشعار الخصوصية إن اختار العضو إخفاء التفصيل)
            if (member.hideDetailedBreakdown && !isMe)
              Row(
                children: [
                  Icon(
                    Icons.visibility_off_outlined,
                    size: 15,
                    color: isDark
                        ? AppColors.inkSoftOnDark
                        : AppColors.inkSoft,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'يفضّل الاكتفاء بعرض نسبة الالتزام العامة',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark
                            ? AppColors.inkSoftOnDark
                            : AppColors.inkSoft,
                      ),
                    ),
                  ),
                ],
              )
            else
            Row(
              children: [
                Expanded(
                  child: _MiniPillar(
                    icon: Icons.mosque_outlined,
                    label: '${member.progress.prayersCompleted}/5 صلوات',
                    done: member.progress.prayersCompleted > 0,
                  ),
                ),
                Expanded(
                  child: _MiniPillar(
                    icon: Icons.wb_sunny_outlined,
                    label: '${member.progress.sunnahCount} سنن',
                    done: member.progress.sunnahCount > 0,
                  ),
                ),
                Expanded(
                  child: _MiniPillar(
                    icon: Icons.touch_app_outlined,
                    label: 'الأذكار ${member.progress.azkarPoints.round()}/20',
                    done: member.progress.azkarPoints > 0,
                  ),
                ),
                Expanded(
                  child: _MiniPillar(
                    icon: Icons.menu_book_outlined,
                    label: '${member.progress.quranPages} ص',
                    done: member.progress.quranPages > 0,
                  ),
                ),
              ],
            ),
            if (!isMe) ...[
              const SizedBox(height: 8),
              // `Wrap` بدل `Row`: ثلاثة إيموجي + زر تشجيع + قائمة الخيارات
              // تتجاوز عرض الشاشات الضيقة/الخط المكبَّر فتنهار بـoverflow —
              // الآن تنزل للّسطر التالي بأناقة.
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 5,
                runSpacing: 6,
                children: [
                  if (isBlocked)
                    InkWell(
                      onTap: onBlock,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.grey.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.grey.withValues(alpha: 0.3),
                          ),
                        ),
                        child: const Text(
                          'إلغاء الحظر',
                          style: TextStyle(fontSize: 11.5, color: Colors.grey),
                        ),
                      ),
                    )
                  else ...[
                    if (onQuickReact != null) ...[
                      for (final q in const [
                        ('تقبّل الله', Icons.favorite_outline_rounded, 'تقبّل الله طاعتك وزادك بركة'),
                        ('همّة', Icons.bolt_rounded, 'ما شاء الله همّة عالية! واصل الطاعة'),
                        ('دعاء', Icons.auto_awesome_outlined, 'أسأل الله لك الثبات والتوفيق'),
                      ])
                        InkWell(
                          onTap: () => onQuickReact!(q.$1, q.$3),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : accent.withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isDark
                                    ? AppColors.lineDark
                                    : accent.withValues(alpha: 0.18),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(q.$2, size: 13, color: accent),
                                const SizedBox(width: 4),
                                Text(
                                  q.$1,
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
                    InkWell(
                      onTap: onNudge,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.favorite_rounded,
                              size: 14,
                              color: accent,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'تشجيع وتذكير',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_vert,
                        size: 18,
                        color: isDark ? Colors.white54 : Colors.black45,
                      ),
                      padding: EdgeInsets.zero,
                      tooltip: 'خيارات العضو',
                      onSelected: (val) {
                        if (val == 'report') onReport?.call();
                        if (val == 'block') onBlock?.call();
                      },
                      itemBuilder: (ctx) => [
                        const PopupMenuItem(
                          value: 'report',
                          child: Row(
                            children: [
                              Icon(
                                Icons.flag_outlined,
                                size: 18,
                                color: Colors.amber,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'إبلاغ عن محتوى أو سلوك',
                                style: TextStyle(fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'block',
                          child: Row(
                            children: [
                              Icon(
                                Icons.block,
                                size: 18,
                                color: Colors.redAccent,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'حظر هذا العضو',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.redAccent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ],
          ],
            ),
          ),
        ],
      ),
    );
  }
  static List<(String, IconData, Color)> _badgesFor(
    GroupMember m,
    int rank,
    int totalMembers,
  ) {
    final badges = <(String, IconData, Color)>[];
    if (totalMembers > 1 && rank == 1 && m.progress.scorePercentage >= 60) {
      badges.add((
        'متصدّر اليوم',
        Icons.workspace_premium_rounded,
        const Color(0xFFB88B2A),
      ));
    }
    if (m.currentStreak >= 7) {
      badges.add((
        'مواظب ٧+ أيام',
        Icons.verified_rounded,
        const Color(0xFF1F7A5D),
      ));
    }
    if (m.progress.scorePercentage >= 90) {
      badges.add((
        'همّة عالية',
        Icons.star_rounded,
        const Color(0xFF2B6CB0),
      ));
    } else if (!m.hideDetailedBreakdown && m.progress.prayersCompleted == 5) {
      badges.add((
        'محافظ الفرائض',
        Icons.mosque_outlined,
        const Color(0xFF2B7A62),
      ));
    }
    return badges.take(2).toList();
  }
}

class _MiniPillar extends StatelessWidget {
  const _MiniPillar({
    required this.icon,
    required this.label,
    required this.done,
  });

  final IconData icon;
  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    return Row(
      children: [
        Icon(icon, size: 14, color: done ? accent : Colors.grey),
        const SizedBox(width: 4),
        // تدعم تكبير الخط بدون كسر الصف — تُقصّ بنقاط بدل overflow.
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: done ? null : Colors.grey,
              fontWeight: done ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
      ],
    );
  }
}
