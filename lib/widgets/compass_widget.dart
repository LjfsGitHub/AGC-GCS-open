import 'package:flutter/material.dart';
import 'dart:math' as math;

class CompassWidget extends StatelessWidget {
  final double heading; // 航向（度）
  final double yaw; // 偏航角（弧度）

  const CompassWidget({
    super.key,
    required this.heading,
    required this.yaw,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.black.withOpacity(0.7),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 指南针背景
          CustomPaint(
            size: const Size(120, 120),
            painter: CompassPainter(heading: heading, yaw: yaw),
          ),
          // 中心点
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.red,
            ),
          ),
        ],
      ),
    );
  }
}

class CompassPainter extends CustomPainter {
  final double heading;
  final double yaw;

  CompassPainter({required this.heading, required this.yaw});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 10;

    // 绘制方向标记
    final directions = ['N', 'E', 'S', 'W'];
    final directionAngles = [0.0, 90.0, 180.0, 270.0];

    final textPainter = TextPainter(
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    );

    for (int i = 0; i < directions.length; i++) {
      final angle = (directionAngles[i] - heading) * math.pi / 180.0;
      final x = center.dx + radius * math.sin(angle);
      final y = center.dy - radius * math.cos(angle);

      textPainter.text = TextSpan(
        text: directions[i],
        style: TextStyle(
          color: directions[i] == 'N' ? Colors.red : Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(x - textPainter.width / 2, y - textPainter.height / 2),
      );
    }

    // 绘制航向指针
    final headingAngle = (yaw * 180 / math.pi - heading) * math.pi / 180.0;
    final paint = Paint()
      ..color = Colors.orange
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;

    final path = Path();
    path.moveTo(center.dx, center.dy - radius);
    path.lineTo(center.dx - 10, center.dy - radius + 20);
    path.lineTo(center.dx, center.dy - radius + 15);
    path.lineTo(center.dx + 10, center.dy - radius + 20);
    path.close();

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(headingAngle);
    canvas.translate(-center.dx, -center.dy);
    canvas.drawPath(path, paint);
    canvas.restore();

    // 绘制刻度
    final tickPaint = Paint()
      ..color = Colors.white70
      ..strokeWidth = 1;

    for (int i = 0; i < 36; i++) {
      final angle = (i * 10 - heading) * math.pi / 180.0;
      final startRadius = i % 3 == 0 ? radius - 8 : radius - 5;
      final endRadius = radius;

      final startX = center.dx + startRadius * math.sin(angle);
      final startY = center.dy - startRadius * math.cos(angle);
      final endX = center.dx + endRadius * math.sin(angle);
      final endY = center.dy - endRadius * math.cos(angle);

      canvas.drawLine(
        Offset(startX, startY),
        Offset(endX, endY),
        tickPaint,
      );
    }
  }

  @override
  bool shouldRepaint(CompassPainter oldDelegate) {
    return oldDelegate.heading != heading || oldDelegate.yaw != yaw;
  }
}
