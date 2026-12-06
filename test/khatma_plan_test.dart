import 'package:flutter_test/flutter_test.dart';
import 'package:humam_app/core/data/user/user_repository.dart' show KhatmaPlan;

/// اختبارات `KhatmaPlan` — صنف بيانات نقي (لا قاعدة بيانات ولا شبكة) بعدة
/// حسابات مركّبة (نِسَب تقدّم، تواريخ متوقَّعة، توزيع الورد) كان بلا أي
/// اختبار آلي رغم أنه يغذّي التقرير الأسبوعي مباشرة (راجع
/// `weekly_report_screen.dart`: `khatmaProgressPercent`).
void main() {
  KhatmaPlan plan({
    int id = 1,
    DateTime? startDate,
    int targetDays = 30,
    int startPage = 1,
    int currentPage = 0,
    int? pagesReadCount,
    int? todayPagesRead,
    int? lastPositionPage,
    int? baselinePage,
    int? compensationPagesPerDay,
    DateTime? compensationStartDate,
  }) {
    final total = 604 - startPage + 1;
    final readPages =
        pagesReadCount ?? (currentPage - (startPage - 1)).clamp(0, total);
    return KhatmaPlan(
      id: id,
      startDate: startDate ?? DateTime.now(),
      targetDays: targetDays,
      startPage: startPage,
      currentPage: currentPage,
      // الموضع الافتراضي = الصفحة التالية لما قُرئ (كما بعد قلب الصفحة).
      lastPositionPage:
          lastPositionPage ??
          (currentPage >= startPage
              ? (currentPage + 1).clamp(1, 604)
              : currentPage.clamp(0, 604)),
      baselinePage: baselinePage ?? (startPage - 1),
      pagesReadCount: readPages,
      // الافتراضي يحاكي قراءة اليوم مساوية للتقدّم الكلي (مقيّدة بالورد).
      todayPagesRead:
          todayPagesRead ??
          readPages.clamp(0, (targetDays <= 0 ? total : (total / targetDays).ceil())),
      compensationPagesPerDay: compensationPagesPerDay,
      compensationStartDate: compensationStartDate,
    );
  }

  group('totalPagesToRead / dailyPages', () {
    test('البدء من الصفحة ١ يعطي ٦٠٤ صفحة كاملة', () {
      final p = plan();
      expect(p.totalPagesToRead, 604);
      expect(p.dailyPages, (604 / 30).ceil());
    });

    test('البدء من صفحة متأخرة يقلّل العدد الكلي المطلوب بشكل صحيح', () {
      final p = plan(targetDays: 10, startPage: 500);
      expect(p.totalPagesToRead, 105);
      expect(p.dailyPages, 11);
    });
  });

  group('توزيع الورد بالعدل', () {
    test('pagesByEndOfDay يصل إلى ٦٠٤ بالضبط بنهاية الخطة', () {
      final p = plan();
      expect(p.pagesByEndOfDay(0), 0);
      expect(p.pagesByEndOfDay(1), 21);
      expect(p.pagesByEndOfDay(15), 302);
      expect(p.pagesByEndOfDay(30), 604);
    });

    test(
      'مجموع todayTarget على كل أيام الخطة = totalPagesToRead بلا تجاوز',
      () {
        final p = plan();
        var sum = 0;
        for (var day = 1; day <= p.targetDays; day++) {
          final start = p.pagesByEndOfDay(day - 1);
          final end = p.pagesByEndOfDay(day);
          sum += end - start;
        }
        expect(sum, p.totalPagesToRead);
        expect(sum, 604);
      },
    );

    test('التوزيع يصحّح خطأ التقريب القديم (٣٠ × ٢١ = ٦٣٠)', () {
      final p = plan();
      expect(p.todayTarget, 21);
      expect(p.pagesByEndOfDay(30), lessThanOrEqualTo(604));
      expect(p.pagesByEndOfDay(30), 604);
    });

    test('خطة جزئية من صفحة ٥٠٠: اليوم الأول ١١ صفحة والأخير يكمل ١٠٥', () {
      final p = plan(targetDays: 10, startPage: 500);
      expect(p.todayTarget, 11);
      expect(p.pagesByEndOfDay(10), 105);
      expect(p.pageAtStartOfToday, 499);
      expect(p.expectedPageByNow, 510);
    });
  });

  group('خطة التعويض', () {
    test('تفعيل التعويض يغيّر الورد ويحسب تاريخ انتهاء جديدًا', () {
      final start = DateTime(2026, 1, 1);
      final compStart = DateTime(2026, 2, 1);
      final p = plan(
        startDate: start,
        targetDays: 30,
        startPage: 1,
        currentPage: 100,
        pagesReadCount: 100,
        compensationPagesPerDay: 4,
        compensationStartDate: compStart,
      );

      expect(p.isCompensating, isTrue);
      expect(p.todayTarget, 4);
      expect(p.dailyPages, 4);
      expect(p.remainingPages, 504);
      expect(p.compensationDaysNeeded, 126);
      expect(
        p.expectedEndDate,
        compStart.add(const Duration(days: 125)),
      );
    });

    test('المتبقّي الأقل من الوتيرة يصبح ورد اليوم كاملاً', () {
      final p = plan(
        startPage: 1,
        currentPage: 602,
        pagesReadCount: 602,
        compensationPagesPerDay: 6,
        compensationStartDate: DateTime(2026, 3, 1),
      );
      expect(p.remainingPages, 2);
      expect(p.compensationDaysNeeded, 1);
      expect(p.todayTarget, 2);
      expect(p.expectedEndDate, DateTime(2026, 3, 1));
    });

    test('إلغاء التعويض يعيد توزيع الجدول الأصلي', () {
      final p = plan(
        targetDays: 30,
        startPage: 1,
        currentPage: 100,
        pagesReadCount: 100,
        compensationPagesPerDay: 4,
        compensationStartDate: DateTime(2026, 2, 1),
      );
      final cleared = p.copyWith(clearCompensation: true);

      expect(cleared.isCompensating, isFalse);
      expect(cleared.compensationPagesPerDay, isNull);
      expect(cleared.compensationStartDate, isNull);
      expect(cleared.todayTarget, 21);
      expect(cleared.expectedEndDate, p.startDate.add(const Duration(days: 29)));
    });

    test('الختمة المكتملة لا تظهر كتعويض نشط', () {
      final p = plan(
        currentPage: 604,
        pagesReadCount: 604,
        compensationPagesPerDay: 4,
        compensationStartDate: DateTime(2026, 2, 1),
      );
      expect(p.isCompleted, isTrue);
      expect(p.isCompensating, isFalse);
      expect(p.remainingToday, 0);
    });
  });

  group('progress', () {
    test('الخطة الجديدة تبدأ من صفحة startPage - 1 وتقدّمها صفر', () {
      final p = plan(startPage: 100, currentPage: 99);
      expect(p.pagesRead, 0);
      expect(p.progress, 0.0);
      expect(p.remainingPages, 505);
      expect(p.displayPage, 100);
    });

    test('قراءة صفحة البداية وحدها = صفحة واحدة من الإجمالي', () {
      final p = plan(currentPage: 1);
      expect(p.pagesRead, 1);
      expect(p.progress, closeTo(1 / 604, 0.0001));
    });

    test('عند آخر صفحة (الختمة اكتملت) ⇒ تقدّم = 1.0 بالضبط', () {
      expect(plan(currentPage: 604).progress, 1.0);
      expect(plan(currentPage: 604).isCompleted, isTrue);
      expect(plan(currentPage: 604).remainingPages, 0);
    });

    test('currentPage تجاوز 604 خطأً لا يرفع التقدّم فوق 1.0 (clamp)', () {
      expect(plan(currentPage: 700).progress, 1.0);
      expect(plan(currentPage: 700).isCompleted, isTrue);
    });

    test(
      'currentPage أقل من startPage خطأً لا ينزل التقدّم تحت 0.0 (clamp)',
      () {
        final p = plan(startPage: 100, currentPage: 50);
        expect(p.progress, 0.0);
        expect(p.pagesRead, 0);
        expect(p.displayPage, 100);
      },
    );
  });

  group('الورد اليومي', () {
    test('الخطة الجديدة: لم يُقرأ شيء اليوم والورد ٢١ صفحة', () {
      final p = plan();
      expect(p.todayTarget, 21);
      expect(p.readToday, 0);
      expect(p.remainingToday, 21);
      expect(p.isTodayDone, isFalse);
    });

    test('بلوغ صفحة نهاية اليوم يُعتبر إتماماً للورد', () {
      final p = plan(currentPage: 21);
      expect(p.readToday, 21);
      expect(p.remainingToday, 0);
      expect(p.isTodayDone, isTrue);
      expect(p.isCompleted, isFalse);
    });

    test('القراءة الزائدة تُقيَّد بحجم الورد', () {
      final p = plan(currentPage: 30, todayPagesRead: 30);
      expect(p.readToday, 21);
      expect(p.remainingToday, 0);
      expect(p.isTodayDone, isTrue);
    });

    test('خطة مكتملة: الورد المتبقّي صفر', () {
      final p = plan(currentPage: 604);
      expect(p.remainingToday, 0);
      expect(p.isTodayDone, isTrue);
    });
  });

  group('daysElapsed', () {
    test('يوم البدء نفسه ⇒ يوم واحد منقضٍ على الأقل، لا صفر', () {
      final p = plan(startDate: DateTime.now());
      expect(p.daysElapsed, 1);
    });

    test(
      'تجاوز موعد انتهاء الخطة بكثير لا يرفع daysElapsed فوق targetDays (clamp)',
      () {
        final p = plan(
          startDate: DateTime.now().subtract(const Duration(days: 100)),
          targetDays: 30,
        );
        expect(p.daysElapsed, 30);
      },
    );
  });

  group('expectedPageByNow', () {
    test('الصفحة المتوقّعة لا تتجاوز ٦٠٤ حتى لو الخطة متأخرة جداً (clamp)', () {
      final p = plan(
        startDate: DateTime.now().subtract(const Duration(days: 365)),
        targetDays: 10,
      );
      expect(p.expectedPageByNow, 604);
    });

    test('الصفحة المتوقّعة يوم البدء = نهاية أول ورد لا startPage نفسها', () {
      final p = plan(startPage: 200);
      // ٤٠٥ صفحة متبقّية ÷ ٣٠ يوماً ⇒ أول ورد ١٤ صفحة.
      expect(p.todayTarget, 14);
      expect(p.pageAtStartOfToday, 199);
      expect(p.expectedPageByNow, 213);
    });
  });

  group('نطاق جلسة الورد (متابعة/التالي)', () {
    test('خطة جديدة: أول صفحة غير مقروءة = صفحة البداية', () {
      final p = plan(startPage: 100, currentPage: 99);
      expect(p.nextReadPage, 100);
      expect(
        p.nextScheduledEndPage,
        99 + p.pagesByEndOfDay(1),
      );
    });

    test('قبل إتمام اليوم: نهاية الجلسة = نهاية ورد اليوم', () {
      final p = plan(currentPage: 5);
      expect(p.activePortionEndPage, p.expectedPageByNow);
      expect(p.activePortionEndPage, 21);
    });

    test('بعد إتمام اليوم: «التالي» يفتح ورد الغد', () {
      final p = plan(currentPage: 21);
      expect(p.isTodayDone, isTrue);
      expect(p.nextReadPage, 22);
      expect(p.activePortionEndPage, p.pagesByEndOfDay(2));
      expect(p.activePortionEndPage, 41);
    });

    test('قراءة متقدّمة عدة أيام: «التالي» يتخطّى الأيام المنجزة', () {
      final p = plan(currentPage: 45);
      expect(p.nextReadPage, 46);
      expect(p.activePortionEndPage, p.pagesByEndOfDay(3));
      expect(p.activePortionEndPage, 61);
    });

    test('خطة جزئية بدأت من صفحة ٥٠٠: النطاق يتبع صفحة البداية', () {
      final p = plan(targetDays: 10, startPage: 500, currentPage: 510);
      expect(p.nextReadPage, 511);
      expect(p.activePortionEndPage, 499 + p.pagesByEndOfDay(2));
      expect(p.activePortionEndPage, 520);
    });

    test('خطة مكتملة: لا صفحة تالية وتنتهي الجلسة عند ٦٠٤', () {
      final p = plan(currentPage: 604);
      expect(p.nextReadPage, 604);
      expect(p.nextScheduledEndPage, 604);
      expect(p.activePortionEndPage, 604);
    });
  });

  test('expectedEndDate = آخر يوم داخل الخطة (start + targetDays - 1)', () {
    final start = DateTime(2026, 3, 1);
    final p = plan(startDate: start, targetDays: 40);
    expect(p.expectedEndDate, DateTime(2026, 4, 9));
  });
}
