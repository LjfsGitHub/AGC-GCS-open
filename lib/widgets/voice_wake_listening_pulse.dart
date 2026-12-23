import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 唤醒后的聆听动效（多层扩散环 + 中心麦克风），不拦截触摸。
class VoiceWakeListeningPulse extends StatefulWidget {
  final String hint;
  final Color? ringColor;

  const VoiceWakeListeningPulse({
    super.key,
    required this.hint,
    this.ringColor,
  });

  @override
  State<VoiceWakeListeningPulse> createState() =>
      _VoiceWakeListeningPulseState();
}

class _VoiceWakeListeningPulseState extends State<VoiceWakeListeningPulse>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ring = widget.ringColor ?? theme.colorScheme.primary;

    return IgnorePointer(
      child: Material(
        color: Colors.transparent,
        child: Align(
          alignment: const Alignment(0, -0.38),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 132,
                height: 132,
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    return CustomPaint(
                      painter: _WakePulsePainter(
                        progress: _controller.value,
                        ringColor: ring,
                      ),
                      child: Center(
                        child: Icon(
                          Icons.mic_rounded,
                          size: 36,
                          color: ring.withValues(alpha: 0.92),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  widget.hint,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.88),
                    fontWeight: FontWeight.w500,
                    shadows: const [
                      Shadow(
                        blurRadius: 8,
                        color: Color(0x66000000),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WakePulsePainter extends CustomPainter {
  final double progress;
  final Color ringColor;

  _WakePulsePainter({
    required this.progress,
    required this.ringColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final maxR = size.shortestSide * 0.52;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8;

    for (var i = 0; i < 4; i++) {
      final t = (progress + i * 0.22) % 1.0;
      final ease = Curves.easeOut.transform(t);
      final radius = 22 + ease * maxR;
      final opacity = (1 - ease) * 0.55;
      paint.color = ringColor.withValues(alpha: opacity);
      canvas.drawCircle(c, radius, paint);
    }

    final glow = Paint()
      ..color = ringColor.withValues(alpha: 0.12)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawCircle(c, 28 + math.sin(progress * math.pi * 2) * 3, glow);
  }

  @override
  bool shouldRepaint(covariant _WakePulsePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.ringColor != ringColor;
  }
}
