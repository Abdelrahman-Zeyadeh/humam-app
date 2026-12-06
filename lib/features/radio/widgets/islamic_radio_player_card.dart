import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../quran_radio_screen.dart';

/// بطاقة مشغل الإذاعات الإسلامية الفاخرة المستوحاة من الهوية الأندلسية لتطبيق هُمام
/// تتميز بأمواج أثيرية حية، وشارات بث مباشر واضحة، وأزرار تحكم أنيقة
class IslamicRadioPlayerCard extends StatefulWidget {
  const IslamicRadioPlayerCard({
    super.key,
    required this.station,
    required this.isPlaying,
    required this.isLoading,
    required this.onTogglePlay,
    required this.onNext,
    required this.onPrevious,
    this.remainingMinutes,
    this.onTapSleepTimer,
  });

  final QuranRadioStation station;
  final bool isPlaying;
  final bool isLoading;
  final VoidCallback onTogglePlay;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final int? remainingMinutes;
  final VoidCallback? onTapSleepTimer;

  @override
  State<IslamicRadioPlayerCard> createState() => _IslamicRadioPlayerCardState();
}

class _IslamicRadioPlayerCardState extends State<IslamicRadioPlayerCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveAnim;

  @override
  void initState() {
    super.initState();
    _waveAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _waveAnim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: isDark
              ? [const Color(0xFF132B25), const Color(0xFF0F1E1A)]
              : [const Color(0xFF104A3E), const Color(0xFF0A2B24)],
        ),
        border: Border.all(
          color: const Color(0xFFD4AF67).withValues(alpha: 0.45),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1B8A72).withValues(alpha: isDark ? 0.25 : 0.35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // 1. الشريط العلوي: شارة البث المباشر الحي + مؤقت النوم
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF1B8A72).withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: widget.isPlaying
                            ? const Color(0xFF2ECC71)
                            : const Color(0xFFE74C3C),
                        shape: BoxShape.circle,
                        boxShadow: widget.isPlaying
                            ? [
                                BoxShadow(
                                  color: const Color(0xFF2ECC71)
                                      .withValues(alpha: 0.6),
                                  blurRadius: 6,
                                  spreadRadius: 1,
                                ),
                              ]
                            : null,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.isPlaying ? 'بث مباشر عالي النقاوة' : 'متوقف مؤقتاً',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),

              // زر مؤقت النوم
              GestureDetector(
                onTap: widget.onTapSleepTimer,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: widget.remainingMinutes != null
                        ? const Color(0xFFD4AF67).withValues(alpha: 0.25)
                        : Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: widget.remainingMinutes != null
                          ? const Color(0xFFD4AF67)
                          : Colors.white24,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.bedtime_outlined,
                        size: 13,
                        color: widget.remainingMinutes != null
                            ? const Color(0xFFF7E7C4)
                            : Colors.white70,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        widget.remainingMinutes != null
                            ? '${widget.remainingMinutes} د'
                            : 'مؤقت النوم',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: widget.remainingMinutes != null
                              ? const Color(0xFFF7E7C4)
                              : Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 2. اسم المحطة وأيقونة التصنيف
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFD4AF67).withValues(alpha: 0.6),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFD4AF67).withValues(alpha: 0.3),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: widget.station.imageAsset != null
                    ? ClipOval(
                        child: Image.asset(
                          widget.station.imageAsset!,
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Icon(
                            widget.station.icon,
                            color: const Color(0xFFF7E7C4),
                            size: 24,
                          ),
                        ),
                      )
                    : Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFD4AF67).withValues(alpha: 0.18),
                        ),
                        child: Icon(
                          widget.station.icon,
                          color: const Color(0xFFF7E7C4),
                          size: 24,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.station.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'أثير القرآن الكريم والسنّة النبوية',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 3. أشرطة الذبذبات الصوتية التفاعلية
          AnimatedBuilder(
            animation: _waveAnim,
            builder: (context, _) {
              return SizedBox(
                height: 28,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(24, (i) {
                    final factor = widget.isPlaying
                        ? math.sin((_waveAnim.value * math.pi) + (i * 0.4)).abs()
                        : 0.15;
                    final height = 6.0 + (factor * 20.0);
                    final isGold = i % 3 == 0;
                    return Container(
                      width: 3.2,
                      height: height,
                      margin: const EdgeInsets.symmetric(horizontal: 2.2),
                      decoration: BoxDecoration(
                        color: isGold
                            ? const Color(0xFFD4AF67)
                            : const Color(0xFF2ECC71).withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    );
                  }),
                ),
              );
            },
          ),
          const SizedBox(height: 16),

          // 4. أزرار التحكم الرئيسية (السابق · تشغيل/إيقاف · التالي)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                iconSize: 32,
                tooltip: 'المحطة السابقة',
                icon: const Icon(
                  Icons.skip_previous_rounded,
                  color: Colors.white70,
                ),
                onPressed: widget.onPrevious,
              ),
              const SizedBox(width: 18),

              // الزر الرئيسي
              GestureDetector(
                onTap: widget.onTogglePlay,
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFFD4AF67), Color(0xFFB88E3E)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFD4AF67).withValues(alpha: 0.45),
                        blurRadius: 14,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Center(
                    child: widget.isLoading
                        ? const SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Color(0xFF132B25),
                              ),
                            ),
                          )
                        : Icon(
                            widget.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 34,
                            color: const Color(0xFF132B25),
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 18),

              IconButton(
                iconSize: 32,
                tooltip: 'المحطة التالية',
                icon: const Icon(
                  Icons.skip_next_rounded,
                  color: Colors.white70,
                ),
                onPressed: widget.onNext,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
