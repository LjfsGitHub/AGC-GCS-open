import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/agc_tokens.dart';

/// AI 助手悬浮钮专用图标：紫→青渐变圆底 + 星芒点缀 + 「AI」字标。
class AiAssistantButtonIcon extends StatelessWidget {
  const AiAssistantButtonIcon({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    final fontSize = (size * 0.34).clamp(14.0, 22.0);

    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AgcSpaceColors.orbitalPurple,
              AgcSpaceColors.electricBlue,
              AgcSpaceColors.cyan,
            ],
            stops: [0.05, 0.52, 1.0],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.42),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: AgcSpaceColors.orbitalPurple.withValues(alpha: 0.42),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: AgcSpaceColors.cyan.withValues(alpha: 0.28),
              blurRadius: 16,
              spreadRadius: -2,
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: Size.square(size),
              painter: _AiGlyphAccentPainter(),
            ),
            Text(
              'AI',
              style: TextStyle(
                color: Colors.white,
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
                height: 1,
                shadows: [
                  Shadow(
                    color: Colors.black.withValues(alpha: 0.38),
                    blurRadius: 4,
                    offset: const Offset(0, 1.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiGlyphAccentPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    _drawSparkle(canvas, Offset(w * 0.76, h * 0.24), 5.5, 0.95);
    _drawSparkle(canvas, Offset(w * 0.18, h * 0.74), 3.2, 0.5);

    final arcPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(w / 2, h / 2), radius: w * 0.36),
      -math.pi * 0.78,
      math.pi * 0.52,
      false,
      arcPaint,
    );
  }

  void _drawSparkle(Canvas canvas, Offset center, double radius, double alpha) {
    final rayPaint = Paint()
      ..color = Colors.white.withValues(alpha: alpha)
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 4; i++) {
      final angle = i * math.pi / 2 + math.pi / 4;
      final end = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );
      canvas.drawLine(center, end, rayPaint);
    }

    canvas.drawCircle(
      center,
      radius * 0.2,
      Paint()..color = Colors.white.withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 列表/工具栏用的小型 AI 分析图标（紫青渐变 + 星芒，区别于调参滑块图标）。
class AiLogAnalysisActionIcon extends StatelessWidget {
  const AiLogAnalysisActionIcon({super.key, this.size = 26});

  final double size;

  @override
  Widget build(BuildContext context) {
    final iconSize = (size * 0.52).clamp(12.0, 18.0);
    final radius = size * 0.28;

    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AgcSpaceColors.orbitalPurple,
              AgcSpaceColors.electricBlue,
              AgcSpaceColors.cyan,
            ],
            stops: [0.0, 0.55, 1.0],
          ),
          boxShadow: [
            BoxShadow(
              color: AgcSpaceColors.orbitalPurple.withValues(alpha: 0.28),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Icon(
          Icons.auto_awesome,
          size: iconSize,
          color: Colors.white,
        ),
      ),
    );
  }
}
