import 'package:flutter/material.dart';

/// أدوات مشتركة لتزيين إطار اسم السورة (الصورة المولَّدة) — تُستخدَم في
/// وحدتي الترويسة (`mushaf_page_widget.dart`) وشريط الهوية العلوي
/// (`mushaf_chrome_bars.dart`) كي يبقى مظهرهما متطابقاً بمقياسين.
///
/// الشمصتان المركزيتان (أعلى/أسفل منتصف الإطار) وفواصل الدعامة الذهبية
/// كانتا خارج نافذة الشريط الأوسط القابل للتمديد داخل الصورة الأصلية،
/// لذا تُرسَمان بالكود فوق موضعيهما المحسوبين نسبةً لنافذة الأصول
/// (صفوف 235..532 من الصورة الأولى).

/// رسم الشمصتين المركزيتين (معيّنان ذهبيان أعلى/أسفل منتصف الصفحة أو
/// الشريط) — يُصدَّر من `mushaf_page_widget.dart` والمقياس المعطى يحفظ
/// نسبتهما بين الترويسة الكبيرة (42px) وشريط الهوية المصغّر (36px).
class SurahFrameFinialPainter extends CustomPainter {
  const SurahFrameFinialPainter({this.scale = 1.0});

  /// مضاعِف نسبة المقياس بين الاستخدامين (شريط الهوية يعتمد 0.857).
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final cx = size.width / 2;
    _drawDiamond(canvas, Offset(cx, size.height * 0.047), 2.7 * scale, 3.2 * scale);
    _drawDiamond(canvas, Offset(cx, size.height * 0.943), 2.7 * scale, 3.2 * scale);
  }

  void _drawDiamond(Canvas canvas, Offset c, double halfW, double halfH) {
    final p = Path()
      ..moveTo(c.dx, c.dy - halfH)
      ..lineTo(c.dx + halfW, c.dy)
      ..lineTo(c.dx, c.dy + halfH)
      ..lineTo(c.dx - halfW, c.dy)
      ..close();
    canvas.drawPath(p, Paint()..color = const Color(0xFFD9B45C));
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9 * scale
        ..color = const Color(0xFF8A6516),
    );
  }

  @override
  bool shouldRepaint(covariant SurahFrameFinialPainter oldDelegate) =>
      oldDelegate.scale != scale;
}

/// فاصل دعامة ذهبي: معيّن صغير + خط شعرية + معيّن مقابل — إذا اتسع
/// المساحة أكثر من 64px يظهر بوسطه زهرة قرمزية بحلقة ذهبية (نقش المصحف).
/// العرض يُمرَّر عبر `CustomPaint` في `Positioned` فلا يقلق شيء.
class SurahFrameSeam extends StatelessWidget {
  const SurahFrameSeam({super.key});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(painter: const _SurahFrameSeamPainter()),
    );
  }
}

class _SurahFrameSeamPainter extends CustomPainter {
  const _SurahFrameSeamPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 14 || size.height <= 0) return;
    final w = size.width;
    final cy = size.height / 2;
    final hair = Paint()
      ..color = const Color(0xFFC9A85C).withValues(alpha: 0.65)
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(5.0, cy), Offset(w - 5.0, cy), hair);

    _drawDiamond(canvas, Offset(3.2, cy), 2.4, 2.8);
    _drawDiamond(canvas, Offset(w - 3.2, cy), 2.4, 2.8);

    if (w >= 64) {
      canvas.drawCircle(
        Offset(w / 2, cy),
        2.4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = const Color(0xFFC9A85C).withValues(alpha: 0.7),
      );
      canvas.drawCircle(Offset(w / 2, cy), 1.3, Paint()..color = const Color(0xFF8E2334));
    }
  }

  void _drawDiamond(Canvas canvas, Offset c, double halfW, double halfH) {
    final p = Path()
      ..moveTo(c.dx, c.dy - halfH)
      ..lineTo(c.dx + halfW, c.dy)
      ..lineTo(c.dx, c.dy + halfH)
      ..lineTo(c.dx - halfW, c.dy)
      ..close();
    canvas.drawPath(p, Paint()..color = const Color(0xFFC9A85C));
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = const Color(0xFF8A6516),
    );
  }

  @override
  bool shouldRepaint(covariant _SurahFrameSeamPainter oldDelegate) => false;
}

/// قياس عرض نصّ واحد بخطّه مع تشكيله — لضبط مواضع التوسيط في
/// `MushafSurahHeaderBanner` و`PageIdentityBar` (يعطي نفس أفق التدرج
/// الذي يرسمه محرك النص فعلياً، لا تقدير تقريبي).
double measureTextWidth(String text, TextStyle style) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.rtl,
    maxLines: 1,
  )..layout(maxWidth: 4096);
  return tp.width;
}
