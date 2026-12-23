import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 圆形测速仪表（km/h）。
class SpeedGaugeWidget extends StatelessWidget {
  final double speedKmh;
  final double maxSpeedKmh;

  const SpeedGaugeWidget({
    super.key,
    required this.speedKmh,
    this.maxSpeedKmh = 120,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = math.min(constraints.maxWidth, constraints.maxHeight);
        return Center(
          child: SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _SpeedGaugePainter(
                speedKmh: speedKmh.clamp(0, maxSpeedKmh),
                maxSpeedKmh: maxSpeedKmh,
                accent: scheme.primary,
                track: scheme.surfaceContainerHighest,
                textColor: scheme.onSurface,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      speedKmh.toStringAsFixed(0),
                      style: TextStyle(
                        fontSize: size * 0.18,
                        fontWeight: FontWeight.bold,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      'km/h',
                      style: TextStyle(
                        fontSize: size * 0.06,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SpeedGaugePainter extends CustomPainter {
  final double speedKmh;
  final double maxSpeedKmh;
  final Color accent;
  final Color track;
  final Color textColor;

  _SpeedGaugePainter({
    required this.speedKmh,
    required this.maxSpeedKmh,
    required this.accent,
    required this.track,
    required this.textColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 * 0.88;
    const startAngle = math.pi * 0.75;
    const sweep = math.pi * 1.5;

    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.12
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweep,
      false,
      trackPaint,
    );

    final progress = maxSpeedKmh <= 0 ? 0.0 : speedKmh / maxSpeedKmh;
    final valuePaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.12
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweep * progress.clamp(0, 1),
      false,
      valuePaint,
    );

    for (var i = 0; i <= 12; i++) {
      final t = i / 12.0;
      final angle = startAngle + sweep * t;
      final outer = radius * 1.02;
      final inner = radius * (i % 3 == 0 ? 0.82 : 0.88);
      final p1 = Offset(
        center.dx + math.cos(angle) * inner,
        center.dy + math.sin(angle) * inner,
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * outer,
        center.dy + math.sin(angle) * outer,
      );
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = textColor.withValues(alpha: 0.35)
          ..strokeWidth = i % 3 == 0 ? 2 : 1,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpeedGaugePainter oldDelegate) {
    return oldDelegate.speedKmh != speedKmh ||
        oldDelegate.maxSpeedKmh != maxSpeedKmh;
  }
}
