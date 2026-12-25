import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'islamic_pattern.dart';

/// بطاقة المحتوى الرئيسية الموحّدة — تجمّع منطق اللون/الحدود/الظل الذي
/// كان مكرَّراً كدوال خاصة (`_cardSurface`/`_cardBorder`/`_cardShadow`) في
/// أكثر من عشرة ملفات، بنفس القيم تماماً، مع تثبيت نصف قطر الحواف على
/// ١٨ (مطابق لـ`AppTheme.cardTheme` الافتراضي) بدل التذبذب بين ١٤/١٦/٢٠/٢٤.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
    this.borderColor,
    this.borderRadius = 18,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;

  /// لتجاوز لون الحدّ الافتراضي (مثلاً تمييز بطاقة "محقَّقة" بلون الإنجاز).
  final Color? borderColor;
  final double borderRadius;

  static Color surface(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark
          ? AppColors.surfaceDark
          : AppColors.paper;

  static Color border(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark
          ? AppColors.lineDark
          : AppColors.line;

  static List<BoxShadow> shadow(BuildContext c) => [
        BoxShadow(
          color: (Theme.of(c).brightness == Brightness.dark
                  ? Colors.black
                  : AppColors.green)
              .withValues(
            alpha: Theme.of(c).brightness == Brightness.dark ? 0.36 : 0.075,
          ),
          blurRadius: 16,
          offset: const Offset(0, 5),
        ),
        if (Theme.of(c).brightness != Brightness.dark)
          BoxShadow(
            color: AppColors.gold.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
      ];

  static Gradient surfaceGradient(BuildContext c) {
    final isDark = Theme.of(c).brightness == Brightness.dark;
    return LinearGradient(
      begin: Alignment.topRight,
      end: Alignment.bottomLeft,
      colors: isDark
          ? const [Color(0xFF1A2421), AppColors.surfaceDark]
          : const [Color(0xFFFFFFFF), Color(0xFFFAF8F3)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final decoration = BoxDecoration(
      gradient: surfaceGradient(context),
      borderRadius: radius,
      border: Border.all(color: borderColor ?? border(context)),
      boxShadow: shadow(context),
    );

    if (onTap == null) {
      return Container(
        margin: margin,
        padding: padding,
        decoration: decoration,
        child: Material(type: MaterialType.transparency, child: child),
      );
    }

    return _InteractiveAppCard(
      margin: margin,
      padding: padding,
      borderRadius: radius,
      decoration: decoration,
      onTap: onTap!,
      child: child,
    );
  }
}

/// بطاقة تفاعلية بنبضة لمس ناعمة (micro-interaction) تضفي حيوية لطيفة دون إزعاج.
class _InteractiveAppCard extends StatefulWidget {
  const _InteractiveAppCard({
    required this.margin,
    required this.padding,
    required this.borderRadius,
    required this.decoration,
    required this.onTap,
    required this.child,
  });

  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final BoxDecoration decoration;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_InteractiveAppCard> createState() => _InteractiveAppCardState();
}

class _InteractiveAppCardState extends State<_InteractiveAppCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: widget.margin,
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: DecoratedBox(
          decoration: widget.decoration,
          child: Material(
            color: Colors.transparent,
            borderRadius: widget.borderRadius,
            child: InkWell(
              borderRadius: widget.borderRadius,
              onTap: widget.onTap,
              onHighlightChanged: (v) {
                if (mounted && _pressed != v) {
                  setState(() => _pressed = v);
                }
              },
              child: Padding(
                padding: widget.padding,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// شريط علوي بتدرّج (Navy gradient) للشاشات "الخاصة" (مداخل/إحصاءات) —
/// نفس النمط المكرَّر بأكثر من ١٢ شاشة: عنوان أبيض، حواف سفلية دائرية،
/// و`flexibleSpace` بتدرّج لوني.
class GradientAppBar extends StatelessWidget implements PreferredSizeWidget {
  const GradientAppBar({
    super.key,
    required this.title,
    this.colors = const [AppColors.green, AppColors.greenDeep],
    this.centerTitle = false,
    this.actions,
    this.leading,
    this.bottomRadius = 24,
    this.titleWidget,
    this.bottom,
  });

  /// نص العنوان — يُتجاهَل لو مُرِّر [titleWidget].
  final String title;
  final Widget? titleWidget;
  final List<Color> colors;
  final bool centerTitle;
  final List<Widget>? actions;
  final Widget? leading;
  final double bottomRadius;

  /// عنصر أسفل الشريط (مثلاً `TabBar`) — اختياري.
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: titleWidget ??
          // **باج حقيقي مُصلَح هون**: عناوين طويلة (مثلاً "مجموعات الصحبة
          // والتنافس الإيماني") كانت تُقتَص بعلامة "..." لأن `Text` بلا
          // أي تصغير تلقائي بعرض شريط العنوان المحدود — خصوصاً وسط
          // `centerTitle: false` (افتراضي هون) يلي بيحاذي العنوان يمين
          // الشاشة فيقلّل المساحة المتاحة أكتر. `FittedBox` بيصغّر الخط
          // تلقائياً بس لو النص أطول من المساحة، بلا أي تغيير للعناوين
          // القصيرة العادية.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: centerTitle
                ? Alignment.center
                : AlignmentDirectional.centerStart,
            child: Text(
              title,
              maxLines: 1,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
      centerTitle: centerTitle,
      backgroundColor: Colors.transparent,
      elevation: 0,
      iconTheme: const IconThemeData(color: Colors.white),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(bottomRadius),
        ),
      ),
      flexibleSpace: ClipRRect(
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(bottomRadius),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: Theme.of(context).brightness == Brightness.dark
                      ? const [Color(0xFF14221F), Color(0xFF0E1614)]
                      : colors,
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: AndalusiPatternPainter(
                    color: AppColors.goldSoft.withValues(alpha: 0.06),
                    accentColor: Colors.white.withValues(alpha: 0.04),
                    tileSize: 78,
                    strokeWidth: 0.65,
                  ),
                ),
              ),
            ),
            const PositionedDirectional(
              top: -32,
              end: -28,
              child: IslamicRosetteWatermark(
                size: 108,
                color: AppColors.goldSoft,
                opacity: 0.075,
              ),
            ),
            Positioned(
              left: 24,
              right: 24,
              bottom: 0,
              child: Container(
                height: 0.8,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      const Color(0xFFD4AF67).withValues(alpha: 0.42),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: actions,
      leading: leading,
      bottom: bottom,
    );
  }
}

/// زر الإجراء الرئيسي الموحَّد — نصف قطر ١٤ ثابت بكل مكان، ولون تعبئة
/// افتراضي هو لون التمييز الحالي للثيم ([themeAccent])، مع إمكانية تمرير
/// [color] لتجاوزه بالحالات المتعمَّدة (إجراء إتلاف، لون فرع/هدف ديناميكي...).
class AppPrimaryButton extends StatelessWidget {
  const AppPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
    this.foregroundColor,
    this.expanded = false,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;
  final Color? foregroundColor;
  final bool expanded;

  /// لو true، يُستبدَل النص/الأيقونة بمؤشّر تحميل صغير (نفس لون النص) —
  /// لأزرار الإجراءات غير المتزامنة (إنشاء/انضمام...).
  final bool loading;

  static const double radius = 14;

  @override
  Widget build(BuildContext context) {
    // في الوضع الليلي صار `themeAccent` لوناً فاتحاً (زمردي مضيء)، فالأبيض
    // فوقه غير مقروء؛ نأخذ لون النص الافتراضي من الثيم (`onPrimary` داكن
    // هناك وأبيض في النهاري). عند تمرير لون تعبئة صريح نُبقي الأبيض كما كان.
    final defaultForeground =
        color == null ? Theme.of(context).colorScheme.onPrimary : Colors.white;
    final effectiveForeground = foregroundColor ?? defaultForeground;
    final style = FilledButton.styleFrom(
      backgroundColor: color ?? themeAccent(context),
      foregroundColor: effectiveForeground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
      ),
    );

    if (loading) {
      final button = FilledButton(
        onPressed: null,
        style: style,
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: effectiveForeground,
          ),
        ),
      );
      return expanded
          ? SizedBox(width: double.infinity, child: button)
          : button;
    }

    final button = icon != null
        ? FilledButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon),
            label: Text(label),
          )
        : FilledButton(onPressed: onPressed, style: style, child: Text(label));

    return expanded ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// شارة أيقونة دائرية بخلفية ملوَّنة خفيفة الشفافية — بدرجتين: صغيرة
/// (قوائم) وكبيرة (بطاقات مميَّزة/أبطال).
class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.large = false,
    this.iconColor,
    this.tintAlpha,
  });

  final IconData icon;
  final Color color;
  final bool large;

  /// لتمييز الأيقونة عن لون الخلفية (درجة أغمق لضمان تباين كافٍ).
  final Color? iconColor;

  /// لتجاوز شفافية الخلفية الافتراضية للدرجة (مثلاً تمييز حالة "محقَّق").
  final double? tintAlpha;

  double get _size => large ? 44 : 32;
  double get _iconSize => large ? 22 : 17;
  double get _defaultAlpha => large ? 0.15 : 0.12;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _size,
      height: _size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: tintAlpha ?? _defaultAlpha),
      ),
      child: Icon(icon, size: _iconSize, color: iconColor ?? color),
    );
  }
}

/// حالة "لا يوجد محتوى" الموحَّدة — أيقونة خافتة فوق رسالة، بنفس الأسلوب
/// المستخدَم أصلاً بـ`qibla_screen.dart`/`mushaf_search_screen.dart`.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.subtitle,
    this.iconSize = 48,
    this.color,
    this.padding = const EdgeInsets.all(24),
    this.action,
  });

  final IconData icon;
  final String message;
  final String? subtitle;
  final double iconSize;
  final Color? color;
  final EdgeInsetsGeometry padding;

  /// زر/إجراء اختياري تحت الرسالة (مثل «ابدأ الآن» أو «افتح المصحف»).
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Center(
      child: Padding(
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: iconSize,
              color: color ?? onSurface.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: onSurface.withValues(alpha: 0.65),
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: onSurface.withValues(alpha: 0.55),
                  fontSize: 13,
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}

/// حالة "جارٍ التحميل" الموحّدة — مؤشر دائري مع تسمية اختيارية تشرح ما
/// ينتظره المستخدم. الشاشات التي كانت تعرض مؤشراً عارياً فقط كانت تبدو
/// كأنها معلَّقة بلا سياق (خصوصاً عند بطء الشبكة).
class LoadingState extends StatelessWidget {
  const LoadingState({
    super.key,
    this.label,
    this.padding = const EdgeInsets.all(24),
  });

  final String? label;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Center(
      child: Padding(
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            if (label != null) ...[
              const SizedBox(height: 14),
              Text(
                label!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// حالة خطأ موحّدة — أيقونة + عنوان + شرح اختياري + زر إعادة محاولة.
/// تستبدل الرسائل المتناثرة التي كانت تعرض `$e` خاماً أو نصاً بلا أي
/// مخرج للمستخدم لإعادة المحاولة.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = Icons.cloud_off_rounded,
    this.onRetry,
    this.retryLabel = 'إعادة المحاولة',
    this.padding = const EdgeInsets.all(28),
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onRetry;
  final String retryLabel;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Center(
      child: Padding(
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: onSurface.withValues(alpha: 0.35)),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: onSurface,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.6,
                  color: onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(retryLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
