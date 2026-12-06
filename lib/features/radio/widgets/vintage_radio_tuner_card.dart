import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../quran_radio_screen.dart';

/// Vintage Living Radio Tuner Card (Variant A)
/// Features analog frequency tuning dial, live waveform visualizer, and walnut/brass chassis.
class VintageRadioTunerCard extends StatefulWidget {
  const VintageRadioTunerCard({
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
  State<VintageRadioTunerCard> createState() => _VintageRadioTunerCardState();
}

class _VintageRadioTunerCardState extends State<VintageRadioTunerCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveAnim;

  @override
  void initState() {
    super.initState();
    _waveAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _waveAnim.dispose();
    super.dispose();
  }

  // Derive pseudo FM frequency from station id
  double _stationFreq(String id) {
    final hash = id.codeUnits.fold(0, (a, b) => a + b);
    return 88.0 + (hash % 200) / 10.0;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final freq = _stationFreq(widget.station.id);
    final needleProgress = ((freq - 88.0) / 20.0).clamp(0.05, 0.95);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: isDark
              ? [const Color(0xFF26190E), const Color(0xFF140D07)]
              : [const Color(0xFF332012), const Color(0xFF1F130A)],
        ),
        border: Border.all(
          color: const Color(0xFFFFAE00).withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFFAE00).withValues(alpha: isDark ? 0.15 : 0.25),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // 1. Top Badges: Live indicator & Sleep Timer
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFAE00).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFFFFAE00).withValues(alpha: 0.45),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: widget.isPlaying
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: (widget.isPlaying
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFEF4444))
                                .withValues(alpha: 0.6),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.isPlaying ? 'بث إذاعي حي ✦' : 'البث متوقف مؤقتاً',
                      style: const TextStyle(
                        color: Color(0xFFFCD34D),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),

              if (widget.onTapSleepTimer != null)
                InkWell(
                  onTap: widget.onTapSleepTimer,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.15),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.bedtime_rounded, size: 12, color: Color(0xFFFCD34D)),
                        const SizedBox(width: 4),
                        Text(
                          widget.remainingMinutes != null
                              ? '${widget.remainingMinutes} د'
                              : 'مؤقت النوم',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),

          // 2. Analog Frequency Tuner Window
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF090604),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFFFAE00).withValues(alpha: 0.3),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.8),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text('88.0', style: TextStyle(fontFamily: 'Outfit', fontSize: 10, color: Color(0xFFFCD34D), fontWeight: FontWeight.w700)),
                    Text('94.5', style: TextStyle(fontFamily: 'Outfit', fontSize: 10, color: Color(0xFFFCD34D), fontWeight: FontWeight.w700)),
                    Text('98.2', style: TextStyle(fontFamily: 'Outfit', fontSize: 10, color: Color(0xFFFCD34D), fontWeight: FontWeight.w700)),
                    Text('104.0', style: TextStyle(fontFamily: 'Outfit', fontSize: 10, color: Color(0xFFFCD34D), fontWeight: FontWeight.w700)),
                    Text('108.0', style: TextStyle(fontFamily: 'Outfit', fontSize: 10, color: Color(0xFFFCD34D), fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 6),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    final needleX = width * needleProgress;
                    return SizedBox(
                      height: 18,
                      child: Stack(
                        children: [
                          // Ticks pattern
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _TunerTicksPainter(),
                            ),
                          ),
                          // Red Tuner Needle
                          Positioned(
                            left: needleX - 1.5,
                            top: 0,
                            bottom: 0,
                            child: Container(
                              width: 3,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444),
                                borderRadius: BorderRadius.circular(2),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFEF4444).withValues(alpha: 0.8),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. Station Name & Reciter (Amiri Font)
          Text(
            widget.station.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Amiri',
              fontSize: 18.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 8),

          // 4. Live Audio Waveform Bars
          SizedBox(
            height: 36,
            child: AnimatedBuilder(
              animation: _waveAnim,
              builder: (context, _) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(14, (index) {
                    final phase = (index * 0.4);
                    final sinVal = widget.isPlaying
                        ? (math.sin(_waveAnim.value * math.pi * 2 + phase).abs())
                        : 0.15;
                    final barHeight = (8.0 + sinVal * 24.0).clamp(6.0, 32.0);

                    return Container(
                      width: 3.5,
                      height: barHeight,
                      margin: const EdgeInsets.symmetric(horizontal: 2.2),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFFFAE00), Color(0xFFD97706)],
                        ),
                        borderRadius: BorderRadius.circular(4),
                        boxShadow: widget.isPlaying
                            ? [
                                BoxShadow(
                                  color: const Color(0xFFFFAE00).withValues(alpha: 0.4),
                                  blurRadius: 4,
                                ),
                              ]
                            : null,
                      ),
                    );
                  }),
                );
              },
            ),
          ),
          const SizedBox(height: 14),

          // 5. Classic Brass Playback Knobs
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Previous Station
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    widget.onPrevious();
                  },
                  borderRadius: BorderRadius.circular(50),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF26190E),
                      border: Border.all(
                        color: const Color(0xFFFFAE00).withValues(alpha: 0.35),
                        width: 1.2,
                      ),
                    ),
                    child: const Icon(Icons.skip_previous_rounded, color: Colors.white, size: 22),
                  ),
                ),
              ),
              const SizedBox(width: 24),

              // Main Big Brass Play Dial
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    widget.onTogglePlay();
                  },
                  borderRadius: BorderRadius.circular(50),
                  child: Container(
                    width: 66,
                    height: 66,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFFFAE00), Color(0xFFD97706)],
                      ),
                      border: Border.all(color: Colors.white, width: 2.5),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFFAE00).withValues(alpha: 0.55),
                          blurRadius: 20,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Center(
                      child: widget.isLoading
                          ? const SizedBox(
                              width: 26,
                              height: 26,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.8,
                                color: Color(0xFF1A1208),
                              ),
                            )
                          : Icon(
                              widget.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              size: 36,
                              color: const Color(0xFF1A1208),
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 24),

              // Next Station
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    widget.onNext();
                  },
                  borderRadius: BorderRadius.circular(50),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF26190E),
                      border: Border.all(
                        color: const Color(0xFFFFAE00).withValues(alpha: 0.35),
                        width: 1.2,
                      ),
                    ),
                    child: const Icon(Icons.skip_next_rounded, color: Colors.white, size: 22),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TunerTicksPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFFFFAE00).withValues(alpha: 0.4)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    final count = 30;
    final step = size.width / count;
    for (int i = 0; i <= count; i++) {
      final x = i * step;
      final isMajor = i % 5 == 0;
      final h = isMajor ? size.height : size.height * 0.55;
      canvas.drawLine(Offset(x, size.height - h), Offset(x, size.height), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
