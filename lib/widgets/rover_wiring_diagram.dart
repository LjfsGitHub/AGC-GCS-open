import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/rover_parameter_config.dart';
import '../utils/app_text.dart';

/// ROVER/车船舵机接线布局图
///
/// 与 ArduPilot `AP_MotorsUGV` 驱动布局一致
/// 支持：阿克曼转向、差速履带、Omni全向轮、船艇
class RoverWiringDiagram extends StatelessWidget {
  final RoverMainType mainType;
  final OmniFrameType? omniType;
  final double size;
  final Color color;

  const RoverWiringDiagram({
    super.key,
    required this.mainType,
    this.omniType,
    this.size = 150,
    this.color = const Color(0xFF4CAF50),
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RoverWiringPainter(
          mainType: mainType,
          omniType: omniType,
          color: color,
        ),
      ),
    );
  }
}

class _RoverWiringPainter extends CustomPainter {
  final RoverMainType mainType;
  final OmniFrameType? omniType;
  final Color color;

  _RoverWiringPainter({
    required this.mainType,
    this.omniType,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;

    final bodyPaint = Paint()
      ..color = color.withValues(alpha: 0.3)
      ..style = PaintingStyle.fill;

    final bodyStroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final servoPaint = Paint()
      ..color = color.withValues(alpha: 0.8)
      ..style = PaintingStyle.fill;

    final servoStroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final labelPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final textStyle = TextStyle(
      color: color,
      fontSize: w * 0.08,
      fontWeight: FontWeight.bold,
    );

    // 绘制车体轮廓
    final bodyWidth = w * 0.7;
    final bodyHeight = h * 0.45;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(cx, cy), width: bodyWidth, height: bodyHeight),
        Radius.circular(w * 0.05),
      ),
      bodyPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(cx, cy), width: bodyWidth, height: bodyHeight),
        Radius.circular(w * 0.05),
      ),
      bodyStroke,
    );

    // 绘制方向箭头
    final arrowPaint = Paint()
      ..color = color.withValues(alpha: 0.5)
      ..style = PaintingStyle.fill;
    final arrowPath = Path()
      ..moveTo(cx, cy - bodyHeight * 0.8)
      ..lineTo(cx - w * 0.06, cy - bodyHeight * 0.5)
      ..lineTo(cx + w * 0.06, cy - bodyHeight * 0.5)
      ..close();
    canvas.drawPath(arrowPath, arrowPaint);

    // 根据车型绘制不同的电机/舵机布局
    switch (mainType) {
      case RoverMainType.ackermann:
        _drawAckermannLayout(canvas, size, cx, cy, bodyWidth, bodyHeight,
            servoPaint, servoStroke, textStyle);
        break;
      case RoverMainType.skidSteering:
        _drawSkidLayout(canvas, size, cx, cy, bodyWidth, bodyHeight, servoPaint,
            servoStroke, textStyle);
        break;
      case RoverMainType.omni:
        _drawOmniLayout(canvas, size, cx, cy, bodyWidth, bodyHeight, servoPaint,
            servoStroke, textStyle);
        break;
      case RoverMainType.boat:
        _drawBoatLayout(canvas, size, cx, cy, bodyWidth, bodyHeight, servoPaint,
            servoStroke, textStyle);
        break;
    }
  }

  void _drawAckermannLayout(
    Canvas canvas,
    Size size,
    double cx,
    double cy,
    double bodyWidth,
    double bodyHeight,
    Paint servoPaint,
    Paint servoStroke,
    TextStyle textStyle,
  ) {
    final w = size.width;
    final h = size.height;

    // 前轮转向舵机 (SERVO1 - 前部)
    final frontWheelX = cx;
    final frontWheelY = cy - bodyHeight * 0.6;
    _drawWheel(
        canvas, frontWheelX, frontWheelY, w * 0.08, servoPaint, servoStroke);
    _drawLabel(canvas, 'S1', frontWheelX, frontWheelY - w * 0.12, textStyle);
    _drawLabel(canvas, AppText.ui('转向'), frontWheelX, frontWheelY + w * 0.14,
        textStyle.copyWith(fontSize: w * 0.06));

    // 前左轮
    _drawWheel(canvas, cx - bodyWidth * 0.35, cy - bodyHeight * 0.5, w * 0.06,
        servoPaint, servoStroke);
    // 前右轮
    _drawWheel(canvas, cx + bodyWidth * 0.35, cy - bodyHeight * 0.5, w * 0.06,
        servoPaint, servoStroke);

    // 后驱电机 (SERVO3 - 后部)
    final rearLeftX = cx - bodyWidth * 0.3;
    final rearRightX = cx + bodyWidth * 0.3;
    final rearY = cy + bodyHeight * 0.5;

    _drawWheel(canvas, rearLeftX, rearY, w * 0.08, servoPaint, servoStroke);
    _drawLabel(canvas, 'S3', rearLeftX - w * 0.12, rearY, textStyle);

    _drawWheel(canvas, rearRightX, rearY, w * 0.08, servoPaint, servoStroke);
    _drawLabel(canvas, 'S3', rearRightX + w * 0.12, rearY, textStyle);

    // 绘制连接线
    final linePaint = Paint()
      ..color = color.withValues(alpha: 0.5)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    // 转向连杆
    canvas.drawLine(
      Offset(frontWheelX - w * 0.08, frontWheelY),
      Offset(frontWheelX + w * 0.08, frontWheelY),
      linePaint,
    );
  }

  void _drawSkidLayout(
    Canvas canvas,
    Size size,
    double cx,
    double cy,
    double bodyWidth,
    double bodyHeight,
    Paint servoPaint,
    Paint servoStroke,
    TextStyle textStyle,
  ) {
    final w = size.width;

    // 左侧履带/电机 (SERVO1)
    final leftX = cx - bodyWidth * 0.35;
    final motorY = cy;

    _drawTrackedWheel(canvas, leftX, motorY - bodyHeight * 0.3, w * 0.1,
        servoPaint, servoStroke);
    _drawTrackedWheel(canvas, leftX, motorY + bodyHeight * 0.3, w * 0.1,
        servoPaint, servoStroke);
    _drawLabel(canvas, 'S1', leftX - w * 0.15, motorY, textStyle);
    _drawLabel(canvas, AppText.ui('左'), leftX - w * 0.1, motorY + w * 0.12,
        textStyle.copyWith(fontSize: w * 0.06));

    // 履带线条
    final trackPaint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(leftX - w * 0.12, cy - bodyHeight * 0.4),
      Offset(leftX - w * 0.12, cy + bodyHeight * 0.4),
      trackPaint,
    );
    canvas.drawLine(
      Offset(leftX + w * 0.12, cy - bodyHeight * 0.4),
      Offset(leftX + w * 0.12, cy + bodyHeight * 0.4),
      trackPaint,
    );

    // 右侧履带/电机 (SERVO3)
    final rightX = cx + bodyWidth * 0.35;

    _drawTrackedWheel(canvas, rightX, motorY - bodyHeight * 0.3, w * 0.1,
        servoPaint, servoStroke);
    _drawTrackedWheel(canvas, rightX, motorY + bodyHeight * 0.3, w * 0.1,
        servoPaint, servoStroke);
    _drawLabel(canvas, 'S3', rightX + w * 0.15, motorY, textStyle);
    _drawLabel(canvas, AppText.ui('右'), rightX + w * 0.1, motorY + w * 0.12,
        textStyle.copyWith(fontSize: w * 0.06));

    // 右侧履带线条
    canvas.drawLine(
      Offset(rightX - w * 0.12, cy - bodyHeight * 0.4),
      Offset(rightX - w * 0.12, cy + bodyHeight * 0.4),
      trackPaint,
    );
    canvas.drawLine(
      Offset(rightX + w * 0.12, cy - bodyHeight * 0.4),
      Offset(rightX + w * 0.12, cy + bodyHeight * 0.4),
      trackPaint,
    );
  }

  void _drawOmniLayout(
    Canvas canvas,
    Size size,
    double cx,
    double cy,
    double bodyWidth,
    double bodyHeight,
    Paint servoPaint,
    Paint servoStroke,
    TextStyle textStyle,
  ) {
    final w = size.width;
    final type = omniType ?? OmniFrameType.omniX;

    // 根据Omni类型绘制不同布局
    switch (type) {
      case OmniFrameType.omni3:
        _drawOmni3Layout(canvas, size, cx, cy, bodyWidth, bodyHeight,
            servoPaint, servoStroke, textStyle);
        break;
      case OmniFrameType.omni3Mecanum:
        _drawOmni3MecanumLayout(canvas, size, cx, cy, bodyWidth, bodyHeight,
            servoPaint, servoStroke, textStyle);
        break;
      case OmniFrameType.omniX:
      case OmniFrameType.omniPlus:
        _drawOmni4Layout(canvas, size, cx, cy, bodyWidth, bodyHeight,
            servoPaint, servoStroke, textStyle, type);
        break;
    }
  }

  void _drawOmni3Layout(
    Canvas canvas,
    Size size,
    double cx,
    double cy,
    double bodyWidth,
    double bodyHeight,
    Paint servoPaint,
    Paint servoStroke,
    TextStyle textStyle,
  ) {
    final w = size.width;

    // Omni3: 前1 + 后2布局
    // 前轮
    final frontX = cx;
    final frontY = cy - bodyHeight * 0.55;
    _drawOmniWheel(canvas, frontX, frontY, w * 0.08, servoPaint, servoStroke);
    _drawLabel(canvas, 'S1', frontX + w * 0.12, frontY, textStyle);

    // 左后轮
    final leftX = cx - bodyWidth * 0.3;
    final rearY = cy + bodyHeight * 0.45;
    _drawOmniWheel(canvas, leftX, rearY, w * 0.08, servoPaint, servoStroke);
    _drawLabel(canvas, 'S2', leftX - w * 0.12, rearY, textStyle);

    // 右后轮
    final rightX = cx + bodyWidth * 0.3;
    _drawOmniWheel(canvas, rightX, rearY, w * 0.08, servoPaint, servoStroke);
    _drawLabel(canvas, 'S3', rightX + w * 0.12, rearY, textStyle);

    // 绘制连线
    final linePaint = Paint()
      ..color = color.withValues(alpha: 0.4)
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(frontX, frontY), Offset(leftX, rearY), linePaint);
    canvas.drawLine(Offset(frontX, frontY), Offset(rightX, rearY), linePaint);
    canvas.drawLine(Offset(leftX, rearY), Offset(rightX, rearY), linePaint);
  }

  void _drawOmni3MecanumLayout(
    Canvas canvas,
    Size size,
    double cx,
    double cy,
    double bodyWidth,
    double bodyHeight,
    Paint servoPaint,
    Paint servoStroke,
    TextStyle textStyle,
  ) {
    final w = size.width;

    // Omni3Mecanum: 与Omni3类似，但轮子带麦克纳姆辊子标记
    // 前轮
    final frontX = cx;
    final frontY = cy - bodyHeight * 0.55;
    _drawMecanumWheel(
        canvas, frontX, frontY, w * 0.08, servoPaint, servoStroke);
    _drawLabel(canvas, 'S1', frontX + w * 0.12, frontY, textStyle);

    // 左后轮
    final leftX = cx - bodyWidth * 0.3;
    final rearY = cy + bodyHeight * 0.45;
    _drawMecanumWheel(canvas, leftX, rearY, w * 0.08, servoPaint, servoStroke);
    _drawLabel(canvas, 'S2', leftX - w * 0.12, rearY, textStyle);

    // 右后轮
    final rightX = cx + bodyWidth * 0.3;
    _drawMecanumWheel(canvas, rightX, rearY, w * 0.08, servoPaint, servoStroke);
    _drawLabel(canvas, 'S3', rightX + w * 0.12, rearY, textStyle);

    // 绘制连线
    final linePaint = Paint()
      ..color = color.withValues(alpha: 0.4)
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(frontX, frontY), Offset(leftX, rearY), linePaint);
    canvas.drawLine(Offset(frontX, frontY), Offset(rightX, rearY), linePaint);
    canvas.drawLine(Offset(leftX, rearY), Offset(rightX, rearY), linePaint);
  }

  void _drawOmni4Layout(
    Canvas canvas,
    Size size,
    double cx,
    double cy,
    double bodyWidth,
    double bodyHeight,
    Paint servoPaint,
    Paint servoStroke,
    TextStyle textStyle,
    OmniFrameType type,
  ) {
    final w = size.width;
    final isOmniX = type == OmniFrameType.omniX;

    // 四角布局
    final leftX = cx - bodyWidth * 0.4;
    final rightX = cx + bodyWidth * 0.4;
    final frontY = cy - bodyHeight * 0.45;
    final rearY = cy + bodyHeight * 0.45;

    // 左前
    if (isOmniX) {
      _drawMecanumWheel(
          canvas, leftX, frontY, w * 0.08, servoPaint, servoStroke,
          isLeft: true, isFront: true);
    } else {
      _drawMecanumWheel(
          canvas, leftX, frontY, w * 0.08, servoPaint, servoStroke,
          isLeft: true, isFront: true, isPlus: true);
    }
    _drawLabel(canvas, 'S1', leftX - w * 0.12, frontY - w * 0.1, textStyle);

    // 右前
    if (isOmniX) {
      _drawMecanumWheel(
          canvas, rightX, frontY, w * 0.08, servoPaint, servoStroke,
          isLeft: false, isFront: true);
    } else {
      _drawMecanumWheel(
          canvas, rightX, frontY, w * 0.08, servoPaint, servoStroke,
          isLeft: false, isFront: true, isPlus: true);
    }
    _drawLabel(canvas, 'S2', rightX + w * 0.12, frontY - w * 0.1, textStyle);

    // 左后
    if (isOmniX) {
      _drawMecanumWheel(canvas, leftX, rearY, w * 0.08, servoPaint, servoStroke,
          isLeft: true, isFront: false);
    } else {
      _drawMecanumWheel(canvas, leftX, rearY, w * 0.08, servoPaint, servoStroke,
          isLeft: true, isFront: false, isPlus: true);
    }
    _drawLabel(canvas, 'S3', leftX - w * 0.12, rearY + w * 0.1, textStyle);

    // 右后
    if (isOmniX) {
      _drawMecanumWheel(
          canvas, rightX, rearY, w * 0.08, servoPaint, servoStroke,
          isLeft: false, isFront: false);
    } else {
      _drawMecanumWheel(
          canvas, rightX, rearY, w * 0.08, servoPaint, servoStroke,
          isLeft: false, isFront: false, isPlus: true);
    }
    _drawLabel(canvas, 'S4', rightX + w * 0.12, rearY + w * 0.1, textStyle);
  }

  void _drawBoatLayout(
    Canvas canvas,
    Size size,
    double cx,
    double cy,
    double bodyWidth,
    double bodyHeight,
    Paint servoPaint,
    Paint servoStroke,
    TextStyle textStyle,
  ) {
    final w = size.width;

    // 船体形状（更细长）
    final boatPaint = Paint()
      ..color = color.withValues(alpha: 0.25)
      ..style = PaintingStyle.fill;

    final boatPath = Path()
      ..moveTo(cx, cy - bodyHeight * 0.6)
      ..lineTo(cx + bodyWidth * 0.4, cy + bodyHeight * 0.3)
      ..lineTo(cx + bodyWidth * 0.3, cy + bodyHeight * 0.6)
      ..lineTo(cx - bodyWidth * 0.3, cy + bodyHeight * 0.6)
      ..lineTo(cx - bodyWidth * 0.4, cy + bodyHeight * 0.3)
      ..close();

    canvas.drawPath(boatPath, boatPaint);
    canvas.drawPath(boatPath, servoStroke);

    // 舵机（船尾）
    final rudderX = cx;
    final rudderY = cy + bodyHeight * 0.55;
    _drawRudder(canvas, rudderX, rudderY, w * 0.06, servoPaint, servoStroke);
    _drawLabel(canvas, 'S1', rudderX - w * 0.15, rudderY, textStyle);
    _drawLabel(canvas, AppText.ui('舵机'), rudderX, rudderY + w * 0.12,
        textStyle.copyWith(fontSize: w * 0.06));

    // 螺旋桨/电机（船底）
    final motorY = cy + bodyHeight * 0.3;
    _drawPropeller(canvas, cx, motorY, w * 0.1, servoPaint, servoStroke);
    _drawLabel(canvas, 'S3', cx + w * 0.15, motorY, textStyle);
    _drawLabel(canvas, AppText.ui('电调'), cx, motorY + w * 0.12,
        textStyle.copyWith(fontSize: w * 0.06));
  }

  void _drawWheel(
      Canvas canvas, double x, double y, double r, Paint fill, Paint stroke) {
    canvas.drawCircle(Offset(x, y), r, fill);
    canvas.drawCircle(Offset(x, y), r, stroke);
    // 轮毂
    canvas.drawCircle(
        Offset(x, y), r * 0.4, stroke..style = PaintingStyle.fill);
    canvas.drawCircle(
        Offset(x, y),
        r * 0.4,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.fill);
  }

  void _drawTrackedWheel(
      Canvas canvas, double x, double y, double r, Paint fill, Paint stroke) {
    // 履带轮（扁圆）
    final rect =
        Rect.fromCenter(center: Offset(x, y), width: r * 2, height: r * 1.4);
    canvas.drawOval(rect, fill);
    canvas.drawOval(rect, stroke);
    // 轮毂
    canvas.drawCircle(
        Offset(x, y),
        r * 0.3,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.fill);
  }

  void _drawOmniWheel(
      Canvas canvas, double x, double y, double r, Paint fill, Paint stroke) {
    // 全向轮
    canvas.drawCircle(Offset(x, y), r, fill);
    canvas.drawCircle(Offset(x, y), r, stroke);
    // 内圆
    canvas.drawCircle(
        Offset(x, y),
        r * 0.6,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.fill);
    canvas.drawCircle(Offset(x, y), r * 0.6, stroke);
    // 辊子示意
    final rollerPaint = Paint()
      ..color = color.withValues(alpha: 0.6)
      ..strokeWidth = 1.5;
    canvas.drawLine(
        Offset(x - r * 0.4, y), Offset(x + r * 0.4, y), rollerPaint);
    canvas.drawLine(
        Offset(x, y - r * 0.4), Offset(x, y + r * 0.4), rollerPaint);
  }

  void _drawMecanumWheel(
    Canvas canvas,
    double x,
    double y,
    double r,
    Paint fill,
    Paint stroke, {
    bool isLeft = false,
    bool isFront = false,
    bool isPlus = false,
  }) {
    // 麦克纳姆轮
    canvas.drawCircle(Offset(x, y), r, fill);
    canvas.drawCircle(Offset(x, y), r, stroke);

    // 内圆
    canvas.drawCircle(
        Offset(x, y),
        r * 0.5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.fill);
    canvas.drawCircle(Offset(x, y), r * 0.5, stroke);

    // 根据位置绘制不同角度的辊子
    final rollerPaint = Paint()
      ..color = color.withValues(alpha: 0.7)
      ..strokeWidth = 2.0;

    // 计算辊子角度（弧度）
    // OmniX: 左上↘、右上↙、左下↗、右下↖
    // OmniPlus: 左上↗、右上↖、左下↙、右下↘
    double angle;

    if (isPlus) {
      // Plus型
      if (isLeft && isFront)
        angle = 0.785; // ↗
      else if (!isLeft && isFront)
        angle = -0.785; // ↖
      else if (isLeft && !isFront)
        angle = -0.785; // ↙
      else
        angle = 0.785; // ↘
    } else {
      // X型
      if (isLeft && isFront)
        angle = -0.785; // ↘
      else if (!isLeft && isFront)
        angle = 0.785; // ↙
      else if (isLeft && !isFront)
        angle = 0.785; // ↗
      else
        angle = -0.785; // ↖
    }

    final len = r * 0.7;
    final cosA = math.cos(angle);
    final sinA = math.sin(angle);

    canvas.drawLine(
      Offset(x - len * 0.5 * cosA, y - len * 0.5 * sinA),
      Offset(x + len * 0.5 * cosA, y + len * 0.5 * sinA),
      rollerPaint,
    );

    // 多条辊子线
    for (int i = -1; i <= 1; i++) {
      final offset = i * r * 0.3;
      canvas.drawLine(
        Offset(x - len * 0.5 * cosA + offset * sinA,
            y - len * 0.5 * sinA - offset * cosA),
        Offset(x + len * 0.5 * cosA + offset * sinA,
            y + len * 0.5 * sinA - offset * cosA),
        rollerPaint..strokeWidth = 1.0,
      );
    }
  }

  void _drawRudder(
      Canvas canvas, double x, double y, double r, Paint fill, Paint stroke) {
    // 舵
    canvas.drawCircle(Offset(x, y), r, fill);
    canvas.drawCircle(Offset(x, y), r, stroke);

    // 舵板
    final rudderPaint = Paint()
      ..color = color.withValues(alpha: 0.6)
      ..style = PaintingStyle.fill;

    final rudderPath = Path()
      ..moveTo(x, y + r)
      ..lineTo(x - r * 0.6, y + r * 2.5)
      ..lineTo(x + r * 0.6, y + r * 2.5)
      ..close();
    canvas.drawPath(rudderPath, rudderPaint);
    canvas.drawPath(rudderPath, stroke..style = PaintingStyle.stroke);
  }

  void _drawPropeller(
      Canvas canvas, double x, double y, double r, Paint fill, Paint stroke) {
    // 螺旋桨示意
    canvas.drawCircle(Offset(x, y), r * 0.3, fill);
    canvas.drawCircle(Offset(x, y), r * 0.3, stroke);

    // 桨叶
    final bladePaint = Paint()
      ..color = color.withValues(alpha: 0.5)
      ..style = PaintingStyle.fill;

    // 左桨叶
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(x - r * 0.5, y), width: r, height: r * 0.3),
      bladePaint,
    );
    // 右桨叶
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(x + r * 0.5, y), width: r, height: r * 0.3),
      bladePaint,
    );
  }

  void _drawLabel(
      Canvas canvas, String text, double x, double y, TextStyle style) {
    final textSpan = TextSpan(text: text, style: style);
    final textPainter = TextPainter(
      text: textSpan,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(x - textPainter.width / 2, y - textPainter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _RoverWiringPainter oldDelegate) {
    return oldDelegate.mainType != mainType ||
        oldDelegate.omniType != omniType ||
        oldDelegate.color != color;
  }
}
