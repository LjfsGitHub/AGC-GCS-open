import 'package:flutter/material.dart';

/// 官方 expo 曲线图口径（INAV Configurator）。
///
/// 依据：
/// - `inav-configurator/tabs/pid_tuning.js:47-58` `drawExpoCanvas()`：
///   起点 `(0, height)`、终点 `(width, 0)`，控制点
///   `(width/2, height - height/2 * (1 - value))`，`lineWidth = 2`；
///   `value` 不在 `[0,1]` 时直接 `return`（不画，也不清屏）。
/// - `inav-configurator/tabs/pid_tuning.js:60-100` `drawRollPitchYawExpo()`：
///   稳定 expo 的 roll/pitch 与 yaw 画在**同一张** canvas 上（`.pitch_roll_curve`），
///   roll/pitch `#a00000` 先画并清屏、yaw `#00a000` 后画不清屏；手动 expo 同理
///   （`.manual_expo_curve`）。
/// - 尺寸 `200x117` 见 `tabs/pid_tuning.html:477` 与 `:526`；
///   EZ Tune 预览是 `250x200`（`tabs/pid_tuning.html:190`）。
/// - 外框样式 `src/css/tabs/pid_tuning.css:470-478`：1px silver 边、圆角 3、
///   纸张纹理底（官方用 `images/paper.jpg`，我方无该资源，用同色系浅底近似）。
const double inavExpoChartWidth = 200;
const double inavExpoChartHeight = 117;
const double inavEzExpoChartWidth = 250;
const double inavEzExpoChartHeight = 200;

/// `pid_tuning.js:65,71`：roll/pitch 曲线色 `#a00000`。
const Color inavExpoRollPitchColor = Color(0xFFA00000);

/// `pid_tuning.js:74,86`：yaw 曲线色 `#00a000`。
const Color inavExpoYawColor = Color(0xFF00A000);

/// 官方 `.expo-chart` 边框色（`pid_tuning.css:474` `border: 1px solid silver`）。
const Color inavExpoChartBorder = Color(0xFFC0C0C0);

/// 复刻 `drawExpoCanvas()` 的二次贝塞尔控制点 y 坐标。
///
/// 返回 `null` 表示官方会提前 `return`（值越界，不绘制该曲线）。
double? inavExpoControlY(double value, double height) {
  if (value < 0 || value > 1) return null;
  return height - ((height / 2) * (1 - value));
}

/// 一条 expo 曲线。官方同一张 canvas 可叠两条（roll/pitch + yaw）。
class InavExpoCurve {
  final double value; // 0..1，= expo 百分比 / 100
  final Color color;
  const InavExpoCurve({required this.value, required this.color});

  /// 稳定 expo：`#rate_rollpitch_expo` 与 `#rate_yaw_expo`
  /// （`pid_tuning.js:65-77`）。
  static InavExpoCurve rollPitch(double v) =>
      InavExpoCurve(value: v, color: inavExpoRollPitchColor);
  static InavExpoCurve yaw(double v) =>
      InavExpoCurve(value: v, color: inavExpoYawColor);
}

/// 官方 `.expo-chart > canvas` 的等价实现。
class InavExpoChart extends StatelessWidget {
  final List<InavExpoCurve> curves;
  final double width;
  final double height;

  const InavExpoChart({
    super.key,
    required this.curves,
    this.width = inavExpoChartWidth,
    this.height = inavExpoChartHeight,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFFFAF7EE),
        border: Border.all(color: inavExpoChartBorder),
        borderRadius: BorderRadius.circular(3),
      ),
      child: CustomPaint(
        painter: _InavExpoChartPainter(curves: curves),
        size: Size(width, height),
      ),
    );
  }
}

class _InavExpoChartPainter extends CustomPainter {
  final List<InavExpoCurve> curves;
  const _InavExpoChartPainter({required this.curves});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2; // pid_tuning.js:56
    for (final c in curves) {
      final controlY = inavExpoControlY(c.value, size.height);
      if (controlY == null) continue; // 官方越界直接 return
      final path = Path()
        ..moveTo(0, size.height)
        ..quadraticBezierTo(size.width / 2, controlY, size.width, 0);
      canvas.drawPath(path, paint..color = c.color);
    }
  }

  @override
  bool shouldRepaint(covariant _InavExpoChartPainter oldDelegate) {
    if (oldDelegate.curves.length != curves.length) return true;
    for (var i = 0; i < curves.length; i++) {
      if (oldDelegate.curves[i].value != curves[i].value ||
          oldDelegate.curves[i].color != curves[i].color) {
        return true;
      }
    }
    return false;
  }
}
