// اختبار "ورد اليوم" (khatma_prefs.dart.wirdPagesForToday) — دالة نقيّة
// بلا قاعدة بيانات، تعكس الجدول العادل الثابت لخطة الختمة (KhatmaPlan).

import 'package:flutter_test/flutter_test.dart';
import 'package:humam_app/core/data/user/user_repository.dart' show KhatmaPlan;
import 'package:humam_app/features/home/widgets/home_goals_group.dart'
    show wirdPagesForToday;

void main() {
  KhatmaPlan plan({
    int id = 1,
    DateTime? startDate,
    int targetDays = 30,
    int startPage = 1,
    int currentPage = 0,
  }) {
    return KhatmaPlan(
      id: id,
      startDate: startDate ?? DateTime.now(),
      targetDays: targetDays,
      startPage: startPage,
      currentPage: currentPage,
    );
  }

  test('خطة بدأت اليوم بهدف ٣٠ يوماً من الصفحة ١: ورد اليوم = ٢١ صفحة', () {
    expect(wirdPagesForToday(plan()), 21);
  });

  test('لا صفحات متبقّية (وصل ٦٠٤) — ورد اليوم صفر', () {
    // التقدّم المحسوب صار من `baselinePage` + سجل القراءة، لا من
    // `currentPage` وحده (قفزة «انتقال فقط» لا تحتسب قراءة).
    final p = KhatmaPlan(
      id: 1,
      startDate: DateTime.now().subtract(const Duration(days: 5)),
      targetDays: 10,
      startPage: 1,
      currentPage: 604,
      baselinePage: 604,
    );
    expect(p.isCompleted, isTrue);
    expect(wirdPagesForToday(p), 0);
  });

  test('التأخّر لا يضخّم ورد اليوم: يبقى بحجم حصة اليوم الثابتة', () {
    // خطة ١٠ أيام، اليوم الخامس، والتقدّم واقف عند ١٠٠ صفحة فقط —
    // الحصة الثابتة لليوم الخامس = ٦٠ صفحة (وليست ١٢٦ للتعويض).
    final p = plan(
      startDate: DateTime.now().subtract(const Duration(days: 4)),
      targetDays: 10,
      currentPage: 100,
    );
    expect(wirdPagesForToday(p), 60);
    expect(wirdPagesForToday(p), lessThanOrEqualTo(p.dailyPages));
  });

  test(
    'انتهت المدّة الأصلية ولم تكتمل الختمة — لا ينفجر الورد إلى مئات الصفحات',
    () {
      final p = plan(
        startDate: DateTime.now().subtract(const Duration(days: 40)),
        targetDays: 30,
        currentPage: 100,
      );
      expect(wirdPagesForToday(p), lessThan(60));
      expect(wirdPagesForToday(p), p.todayTarget);
    },
  );
}
