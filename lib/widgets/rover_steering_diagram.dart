import 'package:flutter/material.dart';

/// 俯视示意图：与 ArduPilot `AP_MotorsUGV::frame_type`（`FRAME_TYPE`）一致。
/// 0=UNDEFINED，1=OMNI3，2=OMNIX，3=OMNIPLUS，4=OMNI3MECANUM；阿克曼等用 0 + 舵机配置。
class RoverSteeringDiagram extends StatelessWidget {
  final int frameType;
  final double size;
  final Color color;

  const RoverSteeringDiagram({
    super.key,
    required this.frameType,
    this.size = 56,
    this.color = const Color(0xFF2196F3),
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RoverSteeringPainter(frameType: frameType, color: color),
      ),
    );
  }
}

class _RoverSteeringPainter extends CustomPainter {
  final int frameType;
  final Color color;

  _RoverSteeringPainter({required this.frameType, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final body = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final wheel = Paint()
      ..color = color.withValues(alpha: 0.9)
      ..style = PaintingStyle.fill;

    void wheelDot(Offset c, double r) {
      canvas.drawCircle(c, r, wheel);
    }

    final cx = w / 2;
    final cy = h / 2;
    final rw = w * 0.38;
    final rh = h * 0.22;
    final r = w * 0.06;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy), width: rw * 2, height: rh * 2),
        Radius.circular(r),
      ),
      body,
    );

    switch (frameType) {
      case 0:
        canvas.drawLine(Offset(cx - rw, cy), Offset(cx + rw, cy), stroke);
        break;
      case 1:
        wheelDot(Offset(cx, cy - rh - r * 0.2), r);
        wheelDot(Offset(cx - rw * 0.85, cy + rh * 0.9), r);
        wheelDot(Offset(cx + rw * 0.85, cy + rh * 0.9), r);
        canvas.drawArc(
          Rect.fromCircle(center: Offset(cx, cy + rh * 0.3), radius: rw * 0.9),
          -2.6,
          1.2,
          false,
          stroke,
        );
        break;
      case 2:
      case 3:
        wheelDot(Offset(cx - rw * 0.95, cy - rh * 0.95), r);
        wheelDot(Offset(cx + rw * 0.95, cy - rh * 0.95), r);
        wheelDot(Offset(cx - rw * 0.95, cy + rh * 0.95), r);
        wheelDot(Offset(cx + rw * 0.95, cy + rh * 0.95), r);
        if (frameType == 2) {
          canvas.drawLine(Offset(cx - rw, cy), Offset(cx + rw, cy), stroke);
          canvas.drawLine(Offset(cx, cy - rh), Offset(cx, cy + rh), stroke);
        } else {
          canvas.drawLine(Offset(cx - rw * 0.7, cy - rh * 0.7),
              Offset(cx + rw * 0.7, cy + rh * 0.7), stroke);
          canvas.drawLine(Offset(cx + rw * 0.7, cy - rh * 0.7),
              Offset(cx - rw * 0.7, cy + rh * 0.7), stroke);
        }
        break;
      case 4:
        {
          // OMNI3MECANUM：三轮布局 + 各轮处简化的麦克纳姆辊子示意
          void mecanumTriWheel(Offset p) {
            wheelDot(p, r);
            final d = r * 1.35;
            canvas.drawLine(p + Offset(-d, -d), p + Offset(d, d), stroke);
            canvas.drawLine(p + Offset(-d, d), p + Offset(d, -d), stroke);
          }

          mecanumTriWheel(Offset(cx, cy - rh - r * 0.2));
          mecanumTriWheel(Offset(cx - rw * 0.85, cy + rh * 0.9));
          mecanumTriWheel(Offset(cx + rw * 0.85, cy + rh * 0.9));
          break;
        }
      default:
        canvas.drawCircle(Offset(cx, cy), w * 0.08, stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _RoverSteeringPainter oldDelegate) {
    return oldDelegate.frameType != frameType || oldDelegate.color != color;
  }
}
