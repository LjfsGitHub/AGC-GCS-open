import 'package:flutter/material.dart';
import 'dart:math' as math;

/// 地平仪组件，支持默认和 MP 地面站两种风格。
///
/// 2026-11-27：BLE 数传实测飞控只发 5Hz ATTITUDE（200ms/帧），原来纯
/// StatelessWidget 直接画这 5Hz 数据 → 肉眼"一跳一跳"，竞品做了插值所以
/// 看起来流畅得多。这里加帧间插值：数据变了启动一次 120ms 动画，用 60fps
/// 平滑逼近新值；数据没到时动画自然停在上一帧。风险：动画只在角度变化时
/// 启动，不额外常驻占用 CPU。
class AttitudeIndicatorWidget extends StatefulWidget {
  final double pitch; // 俯仰角（弧度）
  final double roll; // 滚转角（弧度）
  final double yaw; // 偏航角（弧度）
  final double phoneBearing; // 手机方位角（度，0-360）
  final double size; // 姿态球尺寸（像素）
  final int style; // 0=默认 1=MP地面站风格

  const AttitudeIndicatorWidget({
    super.key,
    this.pitch = 0.0,
    this.roll = 0.0,
    this.yaw = 0.0,
    this.phoneBearing = 0.0,
    this.size = 214.84375, // 默认大小（大）
    this.style = 0,
  });

  @override
  State<AttitudeIndicatorWidget> createState() =>
      _AttitudeIndicatorWidgetState();
}

class _AttitudeIndicatorWidgetState extends State<AttitudeIndicatorWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
    value: 1,
  );

  // 上一次动画的起止值；新数据到达时从"当前显示值"插值到新值。
  double _fromPitch = 0, _fromRoll = 0, _fromYaw = 0, _fromBearing = 0;
  double _targetPitch = 0, _targetRoll = 0, _targetYaw = 0, _targetBearing = 0;
  double _shownPitch = 0, _shownRoll = 0, _shownYaw = 0, _shownBearing = 0;
  bool _initialized = false;

  @override
  void didUpdateWidget(covariant AttitudeIndicatorWidget old) {
    super.didUpdateWidget(old);
    final pitchChanged = (widget.pitch - _targetPitch).abs() > 0.002;
    final rollChanged = (widget.roll - _targetRoll).abs() > 0.002;
    final yawChanged = (widget.yaw - _targetYaw).abs() > 0.002;
    final bearingChanged =
        (widget.phoneBearing - _targetBearing).abs() > 0.1;
    if (!pitchChanged && !rollChanged && !yawChanged && !bearingChanged) return;

    if (!_initialized) {
      _initialized = true;
      _shownPitch = _fromPitch = _targetPitch = widget.pitch;
      _shownRoll = _fromRoll = _targetRoll = widget.roll;
      _shownYaw = _fromYaw = _targetYaw = widget.yaw;
      _shownBearing = _fromBearing = _targetBearing = widget.phoneBearing;
      // 首帧也要触发一次重建，把真实值画出来（否则停在 0。直到下一次数据）。
      if (mounted) setState(() {});
      return;
    }
    // 从当前显示值出发，避免快速连续更新时"回跳"。
    _fromPitch = _shownPitch;
    _fromRoll = _shownRoll;
    _fromYaw = _shownYaw;
    _fromBearing = _shownBearing;
    _targetPitch = widget.pitch;
    _targetRoll = widget.roll;
    // yaw 取最短弧，避免 359°→1° 时倒转一整圈（以当前显示值为基准）。
    var dyaw = widget.yaw - _fromYaw;
    while (dyaw > math.pi) dyaw -= 2 * math.pi;
    while (dyaw < -math.pi) dyaw += 2 * math.pi;
    _targetYaw = _fromYaw + dyaw;
    // 手机方位角同理（度）。
    var dbearing = widget.phoneBearing - _fromBearing;
    while (dbearing > 180) dbearing -= 360;
    while (dbearing < -180) dbearing += 360;
    _targetBearing = _fromBearing + dbearing;
    _ctrl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = Curves.easeOut.transform(_ctrl.value);
        _shownPitch = _fromPitch + (_targetPitch - _fromPitch) * t;
        _shownRoll = _fromRoll + (_targetRoll - _fromRoll) * t;
        _shownYaw = _fromYaw + (_targetYaw - _fromYaw) * t;
        _shownBearing = _fromBearing + (_targetBearing - _fromBearing) * t;
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: const BoxDecoration(shape: BoxShape.circle),
          child: CustomPaint(
            painter: AttitudeIndicatorPainter(
              pitch: _shownPitch,
              roll: _shownRoll,
              yaw: _shownYaw,
              phoneBearing: _shownBearing,
              style: widget.style,
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }
}

class AttitudeIndicatorPainter extends CustomPainter {
  final double pitch;
  final double roll;
  final double yaw;
  final double phoneBearing;
  final int style; // 0=默认 1=MP地面站

  // 默认风格颜色
  static const Color _colorSkyDefault = Color(0xFF1E3A8A); // 深蓝色（天空）
  static const Color _colorGroundDefault = Color(0xFF000000); // 黑色（地面）
  static const Color _colorHorizonDefault = Colors.white;
  static const Color _colorTextDefault = Colors.white;
  static const Color _colorTickDefault = Colors.white;
  static const Color _colorNorthDefault = Colors.red;

  // MP 地面站风格颜色（浅蓝天空、棕褐地面）
  static const Color _colorSkyMp = Color(0xFF87CEEB); // 浅蓝色（天空）
  static const Color _colorGroundMp = Color(0xFF8B7355); // 棕褐色（地面）
  static const Color _colorHorizonMp = Colors.white;
  static const Color _colorTextMp = Colors.white;
  static const Color _colorTickMp = Colors.white;
  static const Color _colorNorthMp = Colors.red;

  AttitudeIndicatorPainter({
    required this.pitch,
    required this.roll,
    required this.yaw,
    required this.phoneBearing,
    this.style = 0,
  });

  bool get _isMpStyle => style == 1;
  Color get _colorSky => _isMpStyle ? _colorSkyMp : _colorSkyDefault;
  Color get _colorGround => _isMpStyle ? _colorGroundMp : _colorGroundDefault;
  Color get _colorHorizon =>
      _isMpStyle ? _colorHorizonMp : _colorHorizonDefault;
  Color get _colorText => _isMpStyle ? _colorTextMp : _colorTextDefault;
  Color get _colorTick => _isMpStyle ? _colorTickMp : _colorTickDefault;
  Color get _colorNorth => _isMpStyle ? _colorNorthMp : _colorNorthDefault;

  @override
  void paint(Canvas canvas, Size size) {
    // 检查尺寸是否有效，避免宽度或高度为0时导致渲染错误
    // 注意：在布局阶段，size 可能暂时为0，这是正常的，此时应该跳过绘制
    if (size.width <= 0 || size.height <= 0) {
      return; // 尺寸无效，不进行绘制（避免渲染错误）
    }

    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 10;

    // 确保 radius 至少为 1，避免负数导致字体大小错误
    if (radius <= 0) {
      return; // radius 无效，不进行绘制（避免渲染错误）
    }

    // 保存画布状态
    canvas.save();

    // 绘制外围白色圆环（宽度减小 3：从 10 改为 7）
    final ringPaint = Paint()
      ..color = _colorText
      ..style = PaintingStyle.fill;

    final outerRadius = radius + 7;
    // 绘制外圆
    canvas.drawCircle(center, outerRadius, ringPaint);
    // 绘制内圆（挖空效果）
    final innerPaint = Paint()
      ..color = Colors.black
      ..blendMode = BlendMode.clear;
    canvas.drawCircle(center, radius, innerPaint);
    // 重新设置颜色用于后续绘制
    ringPaint.color = _colorText;

    // 绘制圆形外框（内圈边界）
    final borderPaint = Paint()
      ..color = _colorText
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(center, radius, borderPaint);

    // Apply横滚旋转（反向旋转以匹配飞控的横滚方向）
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-roll);

    // 计算地平线位置（根据俯仰角）
    final pitchDegrees = pitch * 180 / math.pi;
    final horizonOffset = pitchDegrees * radius / 60.0; // 60度对应整个半径
    final horizonY = horizonOffset;

    // 绘制天空和地面
    // 先绘制整个圆形的天空（蓝色）
    final skyPaint = Paint()
      ..color = _colorSky
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset.zero, radius, skyPaint);

    // 绘制地面部分（黑色）
    final groundPaint = Paint()
      ..color = _colorGround
      ..style = PaintingStyle.fill;

    if (horizonY >= -radius && horizonY <= radius) {
      // 使用clipPath来裁剪圆形区域
      canvas.save();
      final circlePath = Path()
        ..addOval(Rect.fromCircle(center: Offset.zero, radius: radius));
      canvas.clipPath(circlePath);
      // 绘制地平线以下的矩形区域（地面）
      canvas.drawRect(
        Rect.fromLTRB(-radius, horizonY, radius, radius),
        groundPaint,
      );
      canvas.restore();
    } else if (horizonY < -radius) {
      // 地平线在圆外上方，全部是地面
      canvas.drawCircle(Offset.zero, radius, groundPaint);
    }

    // 绘制地平线（MP风格为实线，默认风格为虚线）
    if (horizonY >= -radius && horizonY <= radius) {
      final horizonPaint = Paint()
        ..color = _colorHorizon
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;

      // 计算地平线在圆内的长度
      final horizonRadius = math.sqrt(radius * radius - horizonY * horizonY);

      if (_isMpStyle) {
        // MP 风格：实线
        canvas.drawLine(
          Offset(-horizonRadius, horizonY),
          Offset(horizonRadius, horizonY),
          horizonPaint,
        );
      } else {
        // 默认风格：虚线
        const dashLength = 10.0;
        const gapLength = 5.0;
        double currentX = -horizonRadius;
        bool drawDash = true;
        while (currentX < horizonRadius) {
          if (drawDash) {
            final endX = math.min(currentX + dashLength, horizonRadius);
            canvas.drawLine(
              Offset(currentX, horizonY),
              Offset(endX, horizonY),
              horizonPaint,
            );
            currentX = endX;
          } else {
            currentX += gapLength;
          }
          drawDash = !drawDash;
        }
      }
    }

    // 绘制俯仰刻度线
    final tickPaint = Paint()
      ..color = _colorTick
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    final textStyle = TextStyle(
      color: _colorText,
      fontSize: radius * 0.12,
      fontWeight: FontWeight.normal,
    );

    for (int pitchAngle = -60; pitchAngle <= 60; pitchAngle += 10) {
      if (pitchAngle == 0) continue; // 跳过地平线

      final tickY = -(pitchDegrees - pitchAngle) * radius / 60.0;
      if (tickY >= -radius && tickY <= radius) {
        // 计算刻度线在圆内的长度
        final tickRadius = math.sqrt(radius * radius - tickY * tickY);
        final tickLength =
            (pitchAngle.abs() % 30 == 0) ? radius * 0.15 : radius * 0.08;

        // 绘制刻度线
        canvas.drawLine(
          Offset(-tickRadius, tickY),
          Offset(-tickRadius + tickLength, tickY),
          tickPaint,
        );
        canvas.drawLine(
          Offset(tickRadius - tickLength, tickY),
          Offset(tickRadius, tickY),
          tickPaint,
        );

        // 绘制数字（只在30度倍数时显示）
        if (pitchAngle.abs() % 30 == 0 && pitchAngle.abs() > 0) {
          final textSpan = TextSpan(
            text: pitchAngle.abs().toString(),
            style: textStyle.copyWith(fontSize: radius * 0.1),
          );
          final textPainter = TextPainter(
            text: textSpan,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
          );
          textPainter.layout();

          // 左侧数字
          canvas.save();
          canvas.translate(-tickRadius + tickLength + radius * 0.05, tickY);
          canvas.rotate(math.pi / 2); // 旋转90度使文字朝向中心
          textPainter.paint(
              canvas, Offset(-textPainter.width / 2, -textPainter.height / 2));
          canvas.restore();

          // 右侧数字
          canvas.save();
          canvas.translate(tickRadius - tickLength - radius * 0.05, tickY);
          canvas.rotate(-math.pi / 2); // 旋转-90度使文字朝向中心
          textPainter.paint(
              canvas, Offset(-textPainter.width / 2, -textPainter.height / 2));
          canvas.restore();
        }
      }
    }

    // 恢复画布状态（取消横滚旋转）
    canvas.restore();

    // 绘制方向标记（N, S, E, W）- 根据手机方位角旋转
    final directionAngles = [0.0, 90.0, 180.0, 270.0]; // N, E, S, W
    final labels = ['N', 'E', 'S', 'W'];
    final directionTextStyle = TextStyle(
      color: _colorText,
      fontSize: radius * 0.2,
      fontWeight: FontWeight.bold,
    );

    for (int i = 0; i < directionAngles.length; i++) {
      // 计算相对于手机朝向的角度
      double angle = directionAngles[i] - phoneBearing;
      // 归一化角度到0-360度范围
      while (angle < 0) {
        angle += 360;
      }
      while (angle >= 360) {
        angle -= 360;
      }
      // 转换为弧度
      final angleRad = angle * math.pi / 180.0;
      // 计算位置（在半径的0.75倍处）
      final x = center.dx + radius * 0.75 * math.sin(angleRad);
      final y = center.dy - radius * 0.75 * math.cos(angleRad);

      // N标记用红色，其他用白色
      final textSpan = TextSpan(
        text: labels[i],
        style: directionTextStyle.copyWith(
          color: i == 0 ? _colorNorth : _colorText,
        ),
      );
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

    // 绘制航向刻度（外圈数字：30, 60, 90, 120, 150, 210, 240, 300, 330）
    final headingTextStyle = TextStyle(
      color: _colorText,
      fontSize: radius * 0.11,
      fontWeight: FontWeight.normal,
    );
    final headings = [30, 60, 90, 120, 150, 210, 240, 300, 330];
    double yawDegrees = yaw * 180 / math.pi;
    // 确保yawDegrees在0-360度范围内
    while (yawDegrees < 0) {
      yawDegrees += 360;
    }
    while (yawDegrees >= 360) {
      yawDegrees -= 360;
    }

    for (final heading in headings) {
      // 计算角度差（相对于北，顺时针为正）
      double angleDiff = heading - yawDegrees;
      // 归一化角度差到-180到180度范围
      while (angleDiff > 180) {
        angleDiff -= 360;
      }
      while (angleDiff < -180) {
        angleDiff += 360;
      }
      final angle = angleDiff * math.pi / 180.0;

      final x = center.dx + radius * 0.82 * math.sin(angle);
      final y = center.dy - radius * 0.82 * math.cos(angle);

      // 绘制数字，朝向中心
      canvas.save();
      canvas.translate(x, y);
      // 计算朝向中心的角度
      final textAngle = math.atan2(center.dx - x, center.dy - y);
      canvas.rotate(textAngle);
      final textSpan = TextSpan(
        text: heading.toString(),
        style: headingTextStyle,
      );
      final textPainter = TextPainter(
        text: textSpan,
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(-textPainter.width / 2, -textPainter.height / 2),
      );
      canvas.restore();
    }

    // 绘制中心H标记（返航点）- 在地平线上方
    final hTextStyle = TextStyle(
      color: _colorText,
      fontSize: radius * 0.22,
      fontWeight: FontWeight.bold,
    );
    final hTextSpan = TextSpan(text: 'H', style: hTextStyle);
    final hTextPainter = TextPainter(
      text: hTextSpan,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );
    hTextPainter.layout();
    hTextPainter.paint(
      canvas,
      Offset(center.dx - hTextPainter.width / 2,
          center.dy - radius * 0.05 - hTextPainter.height / 2),
    );

    // 绘制中心水平线（飞机参考线）
    final crossPaint = Paint()
      ..color = _colorText
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final crossLength = radius * 0.2;
    canvas.drawLine(
      Offset(center.dx - crossLength, center.dy),
      Offset(center.dx + crossLength, center.dy),
      crossPaint,
    );
  }

  @override
  bool shouldRepaint(AttitudeIndicatorPainter oldDelegate) {
    // 修复地平仪刷新慢：移除阈值检查，确保每次数据更新都重绘
    // 地平仪需要实时显示姿态变化，即使变化很小也要更新
    // 注意：这可能会增加重绘频率，但能确保地平仪流畅显示
    // 如果性能有问题，可以恢复阈值检查并优化paint方法

    // 方案1：完全移除阈值检查（最流畅，但可能影响性能）
    // return true; // 总是重绘

    // 方案2：使用很小的阈值（平衡性能和流畅度）
    const double attitudeEpsilon = 0.0001; // 0.0001弧度 ≈ 0.0057度，非常敏感
    const double bearingEpsilon = 0.1; // 手机方位角0.1度变化才重绘

    bool shouldRepaint = (oldDelegate.pitch - pitch).abs() > attitudeEpsilon ||
        (oldDelegate.roll - roll).abs() > attitudeEpsilon ||
        (oldDelegate.yaw - yaw).abs() > attitudeEpsilon ||
        (oldDelegate.phoneBearing - phoneBearing).abs() > bearingEpsilon ||
        oldDelegate.style != style;

    return shouldRepaint;
  }
}
