import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/app_theme.dart';
import '../../models/telemetry_data.dart';
import '../../providers/telemetry_provider.dart';
import '../frosted_glass.dart';
import 'telemetry_hud_theme.dart';

class _TelemetryHudAttitudeState {
  const _TelemetryHudAttitudeState({
    required this.vehicleKey,
    required this.roll,
    required this.pitch,
    required this.heading,
    required this.yaw,
    required this.displayAltitudeM,
    required this.verticalSpeed,
  });

  factory _TelemetryHudAttitudeState.fromTelemetryData(
    TelemetryData t, {
    required String vehicleKey,
    required bool useRelativeAltitude,
  }) {
    return _TelemetryHudAttitudeState(
      vehicleKey: vehicleKey,
      roll: t.roll,
      pitch: t.pitch,
      heading: t.heading,
      yaw: t.yaw,
      displayAltitudeM:
          useRelativeAltitude ? t.relativeAltitudeM : t.altitudeM,
      verticalSpeed: t.vz,
    );
  }

  final String vehicleKey;

  final double roll;
  final double pitch;
  final int heading;
  final double yaw;
  final double displayAltitudeM;
  final double verticalSpeed;

  double get headingDeg {
    var headingDeg = (heading / 100.0) % 360;
    if (headingDeg < 0) headingDeg += 360;

    if (heading == 0) {
      final yawDeg = yaw * 180 / math.pi;
      if (yawDeg.abs() > 0.5) {
        var fromYaw = yawDeg % 360;
        if (fromYaw < 0) fromYaw += 360;
        return fromYaw;
      }
    }
    return headingDeg;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is _TelemetryHudAttitudeState &&
            other.vehicleKey == vehicleKey &&
            other.roll == roll &&
            other.pitch == pitch &&
            other.heading == heading &&
            other.yaw == yaw &&
            other.displayAltitudeM == displayAltitudeM &&
            other.verticalSpeed == verticalSpeed;
  }

  @override
  int get hashCode => Object.hash(
        vehicleKey,
        roll,
        pitch,
        heading,
        yaw,
        displayAltitudeM,
        verticalSpeed,
      );
}

/// 罗盘航向：优先 MAVLink heading；无航向报文时用姿态 yaw（桌面 USB 调试常见）。
double telemetryHudCompassHeadingDeg(TelemetryData t) {
  var headingDeg = (t.heading / 100.0) % 360;
  if (headingDeg < 0) headingDeg += 360;

  if (t.heading == 0) {
    final yawDeg = t.yaw * 180 / math.pi;
    if (yawDeg.abs() > 0.5) {
      var fromYaw = yawDeg % 360;
      if (fromYaw < 0) fromYaw += 360;
      return fromYaw;
    }
  }
  return headingDeg;
}

/// 横屏遥测 HUD 左下角姿态球：人工地平仪 + 罗盘航向 + ALT/V.S 竖尺。
class TelemetryHudAttitude extends StatelessWidget {
  const TelemetryHudAttitude({
    super.key,
    this.size = TelemetryHudTheme.attitudeSize,
    this.useRelativeAltitude = true,
  });

  final double size;
  final bool useRelativeAltitude;

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, _TelemetryHudAttitudeState>(
      selector: (_, provider) => _TelemetryHudAttitudeState.fromTelemetryData(
        provider.telemetryData,
        vehicleKey: provider.activeDisplayVehicleKey,
        useRelativeAltitude: useRelativeAltitude,
      ),
      builder: (context, state, _) {
        final headingDeg = state.headingDeg;
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _AttitudeBall(
              size: size,
              rollRad: state.roll,
              pitchRad: state.pitch,
              headingDeg: headingDeg,
            ),
            const SizedBox(width: TelemetryHudTheme.attitudeSideTapeGap),
            _SideTape(
              altitude: state.displayAltitudeM,
              verticalSpeed: state.verticalSpeed,
              useRelativeAltitude: useRelativeAltitude,
            ),
          ],
        );
      },
    );
  }
}

/// HUD 姿态球：对 5Hz ATTITUDE 做 120ms 帧间插值，避免肉眼"一跳一跳"。
///
/// 2026-11-30：与 AttitudeIndicatorWidget 同一策略。上层 Selector 仍按
/// 精确值控制重建；本 widget 只平滑两次数据到达之间的显示值，数据不变时
/// 动画自然停止，不常驻占 CPU。
class _AttitudeBall extends StatefulWidget {
  const _AttitudeBall({
    required this.size,
    required this.rollRad,
    required this.pitchRad,
    required this.headingDeg,
  });

  final double size;
  final double rollRad;
  final double pitchRad;
  final double headingDeg;

  @override
  State<_AttitudeBall> createState() => _AttitudeBallState();
}

class _AttitudeBallState extends State<_AttitudeBall>
    with SingleTickerProviderStateMixin {
  static const double _angleEpsilon = 0.002; // rad
  static const double _headingEpsilon = 0.1; // deg

  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
    value: 1,
  );

  double _fromRoll = 0, _fromPitch = 0, _fromHeading = 0;
  double _targetRoll = 0, _targetPitch = 0, _targetHeading = 0;
  double _shownRoll = 0, _shownPitch = 0, _shownHeading = 0;

  @override
  void initState() {
    super.initState();
    _shownRoll = _fromRoll = _targetRoll = widget.rollRad;
    _shownPitch = _fromPitch = _targetPitch = widget.pitchRad;
    _shownHeading = _fromHeading = _targetHeading = widget.headingDeg;
  }

  @override
  void didUpdateWidget(covariant _AttitudeBall old) {
    super.didUpdateWidget(old);
    final rollChanged =
        (widget.rollRad - _targetRoll).abs() > _angleEpsilon;
    final pitchChanged =
        (widget.pitchRad - _targetPitch).abs() > _angleEpsilon;
    final headingChanged =
        (widget.headingDeg - _targetHeading).abs() > _headingEpsilon;
    if (!rollChanged && !pitchChanged && !headingChanged) return;

    // 从"当前显示值"出发，避免快速连续更新时回跳。
    _fromRoll = _shownRoll;
    _fromPitch = _shownPitch;
    _fromHeading = _shownHeading;
    _targetRoll = widget.rollRad;
    _targetPitch = widget.pitchRad;
    // heading 走最短弧，避免 359°→1° 倒转一整圈。
    var delta = widget.headingDeg - _fromHeading;
    while (delta > 180) {
      delta -= 360;
    }
    while (delta < -180) {
      delta += 360;
    }
    _targetHeading = _fromHeading + delta;
    _ctrl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = Curves.easeOut.transform(_ctrl.value);
        _shownRoll = _fromRoll + (_targetRoll - _fromRoll) * t;
        _shownPitch = _fromPitch + (_targetPitch - _fromPitch) * t;
        _shownHeading = _fromHeading + (_targetHeading - _fromHeading) * t;
        final headingDeg = ((_shownHeading % 360) + 360) % 360;
        final size = widget.size;
        final badgeHeight = size * 0.14;
        return SizedBox(
          width: size,
          height: size + badgeHeight,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Positioned(
                top: 0,
                child: _HeadingBadge(headingDeg: headingDeg),
              ),
              Positioned(
                bottom: 0,
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.34),
                      width: 1.4,
                    ),
                    color: Colors.black.withValues(alpha: 0.58),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.38),
                        blurRadius: 18,
                      ),
                    ],
                  ),
                  child: CustomPaint(
                    painter: _CompassPainter(headingDeg: headingDeg),
                    foregroundPainter:
                        _CompassCardinalPainter(headingDeg: headingDeg),
                    child: Center(
                      child: SizedBox(
                        width: size * 0.77,
                        height: size * 0.77,
                        child: ClipOval(
                          child: CustomPaint(
                            painter: _AttitudePainter(
                              rollRad: _shownRoll,
                              pitchRad: _shownPitch,
                              headingDeg: headingDeg,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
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

class _HeadingBadge extends StatelessWidget {
  const _HeadingBadge({required this.headingDeg});

  final double headingDeg;

  @override
  Widget build(BuildContext context) {
    final text = '${headingDeg.round().toString().padLeft(3, '0')}°';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        // 姿态/罗盘仪表恒为深色，避免在卫星地图上随主题变白影响可读性。
        color: const Color(0xE60D141D).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(5),
        border:
            Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.72)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF00E5FF).withValues(alpha: 0.16),
            blurRadius: 10,
          ),
        ],
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF00E5FF),
          fontSize: 18,
          fontWeight: FontWeight.w500,
          height: 1,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _AttitudePainter extends CustomPainter {
  _AttitudePainter({
    required this.rollRad,
    required this.pitchRad,
    required this.headingDeg,
  });

  final double rollRad;
  final double pitchRad;
  final double headingDeg;

  static const Color _skyTop = Color(0xFF2498E8);
  static const Color _skyBottom = Color(0xFF0F6BB5);
  static const Color _groundTop = Color(0xFFA36323);
  static const Color _groundBottom = Color(0xFF6E3C13);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    // 每度对应像素（俯仰位移）。
    final pxPerDeg = radius / 35.0;
    final pitchDeg = pitchRad * 180 / math.pi;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-rollRad);
    final pitchOffset = pitchDeg * pxPerDeg;

    // 天空 / 地面（大矩形保证旋转后铺满）。
    final big = radius * 3;
    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_skyTop, _skyBottom],
      ).createShader(Rect.fromLTWH(-big, -big, big * 2, big));
    final groundPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_groundTop, _groundBottom],
      ).createShader(Rect.fromLTWH(-big, 0, big * 2, big));
    canvas.drawRect(
      Rect.fromLTRB(-big, -big + pitchOffset, big, pitchOffset),
      skyPaint,
    );
    canvas.drawRect(
      Rect.fromLTRB(-big, pitchOffset, big, big + pitchOffset),
      groundPaint,
    );
    // 地平线。
    final horizonPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.8;
    canvas.drawLine(
      Offset(-big, pitchOffset),
      Offset(big, pitchOffset),
      horizonPaint,
    );

    // 俯仰刻度。
    final tickPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.78)
      ..strokeWidth = 1.2;
    final labelStyle = TextStyle(
      color: Colors.white.withValues(alpha: 0.68),
      fontSize: 11,
      fontWeight: FontWeight.w500,
      height: 1,
    );
    for (var deg = -45; deg <= 45; deg += 5) {
      if (deg == 0) continue;
      final y = pitchOffset - deg * pxPerDeg;
      final major = deg % 10 == 0;
      final half = major ? 25.0 : 13.0;
      canvas.drawLine(Offset(-half, y), Offset(half, y), tickPaint);
      if (major && deg.abs() <= 40) {
        final label = '${deg.abs()}';
        _paintCenteredText(
          canvas,
          label,
          Offset(-half - 18, y - 5),
          labelStyle,
        );
        _paintCenteredText(
          canvas,
          label,
          Offset(half + 18, y - 5),
          labelStyle,
        );
      }
    }
    canvas.restore();

    // 固定飞机标记（黄）。
    final markPaint = Paint()
      ..color = const Color(0xFFFFD600)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(center.dx - 26, center.dy),
        Offset(center.dx - 10, center.dy), markPaint);
    canvas.drawLine(Offset(center.dx + 10, center.dy),
        Offset(center.dx + 26, center.dy), markPaint);
    canvas.drawLine(
      Offset(center.dx - 9, center.dy + 4),
      Offset(center.dx, center.dy - 7),
      markPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - 7),
      Offset(center.dx + 9, center.dy + 4),
      markPaint,
    );

    final ringPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.20)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, radius - 0.8, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _AttitudePainter old) {
    return old.rollRad != rollRad ||
        old.pitchRad != pitchRad ||
        old.headingDeg != headingDeg;
  }
}

void _paintCenteredText(
  Canvas canvas,
  String text,
  Offset offset,
  TextStyle style,
) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, Offset(offset.dx - tp.width / 2, offset.dy));
}

class _SideTape extends StatelessWidget {
  const _SideTape({
    required this.altitude,
    required this.verticalSpeed,
    required this.useRelativeAltitude,
  });

  final double altitude;
  final double verticalSpeed;
  final bool useRelativeAltitude;

  @override
  Widget build(BuildContext context) {
    return FrostedGlassContainer(
      borderRadius: BorderRadius.circular(10),
      backgroundColor: FrostedGlassTheme.of(context).buttonBackground,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _VerticalScaleReadout(
            label: useRelativeAltitude ? 'ALT' : 'ASL',
            value: altitude.toStringAsFixed(0),
            unit: 'm',
            normalized: altitude / 500.0,
          ),
          const SizedBox(height: 6),
          _VerticalScaleReadout(
            label: 'V.S',
            value: verticalSpeed.toStringAsFixed(1),
            unit: 'm/s',
            normalized: verticalSpeed / 6.0,
          ),
        ],
      ),
    );
  }
}

class _VerticalScaleReadout extends StatelessWidget {
  const _VerticalScaleReadout({
    required this.label,
    required this.value,
    required this.unit,
    required this.normalized,
  });

  final String label;
  final String value;
  final String unit;
  final double normalized;

  @override
  Widget build(BuildContext context) {
    final clamped = normalized.clamp(-1.0, 1.0);
    return SizedBox(
      width: 62,
      height: 66,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 18,
            child: CustomPaint(
              painter: _ScaleTapePainter(value: clamped),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFFA7B4C2),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    height: 1,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    height: 1,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  unit,
                  style: const TextStyle(
                    color: Color(0xFFA7B4C2),
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    height: 1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompassPainter extends CustomPainter {
  const _CompassPainter({required this.headingDeg});

  final double headingDeg;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final tickPaint = Paint()
      ..color = TelemetryHudTheme.compassTick.withValues(alpha: 0.62)
      ..strokeWidth = 1.1;
    final majorPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.86)
      ..strokeWidth = 1.7;
    final outerRing = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-headingDeg * math.pi / 180);
    canvas.translate(-center.dx, -center.dy);

    canvas.drawCircle(center, radius - 8, outerRing);
    canvas.drawCircle(center, radius - 23, outerRing);

    for (var deg = 0; deg < 360; deg += 5) {
      final angle = (deg - 90) * math.pi / 180;
      final isMajor = deg % 30 == 0;
      final isMedium = deg % 10 == 0;
      final outer = Offset(
        center.dx + math.cos(angle) * (radius - 11),
        center.dy + math.sin(angle) * (radius - 11),
      );
      final inner = Offset(
        center.dx +
            math.cos(angle) * (radius - (isMajor ? 25 : (isMedium ? 19 : 15))),
        center.dy +
            math.sin(angle) * (radius - (isMajor ? 25 : (isMedium ? 19 : 15))),
      );
      canvas.drawLine(inner, outer, isMajor ? majorPaint : tickPaint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CompassPainter oldDelegate) =>
      oldDelegate.headingDeg != headingDeg;
}

/// 方位字（N/E/S/W）前景画笔：绘制在姿态球之上，随航向旋转。
class _CompassCardinalPainter extends CustomPainter {
  const _CompassCardinalPainter({required this.headingDeg});

  final double headingDeg;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    const labels = {0: 'N', 90: 'E', 180: 'S', 270: 'W'};

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-headingDeg * math.pi / 180);
    canvas.translate(-center.dx, -center.dy);

    labels.forEach((deg, label) {
      final angle = (deg - 90) * math.pi / 180;
      final isNorth = deg == 0;
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: isNorth ? const Color(0xFFFFD600) : Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            height: 1,
            shadows: const [
              Shadow(color: Color(0xCC000000), blurRadius: 3),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final pos = Offset(
        center.dx + math.cos(angle) * (radius - 18) - tp.width / 2,
        center.dy + math.sin(angle) * (radius - 18) - tp.height / 2,
      );
      tp.paint(canvas, pos);
    });
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CompassCardinalPainter oldDelegate) =>
      oldDelegate.headingDeg != headingDeg;
}

class _ScaleTapePainter extends CustomPainter {
  const _ScaleTapePainter({required this.value});

  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    const axisX = 9.0;
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.62)
      ..strokeWidth = 1.3;
    canvas.drawLine(
        const Offset(axisX, 3), Offset(axisX, size.height - 3), paint);
    for (var i = 0; i <= 6; i++) {
      final y = 7 + i * (size.height - 14) / 6;
      final major = i == 0 || i == 3 || i == 6;
      canvas.drawLine(
        Offset(axisX - (major ? 6 : 3), y),
        Offset(axisX + (major ? 11 : 7), y),
        paint,
      );
    }
    final markerY = size.height / 2 - value * (size.height * 0.36);
    final markerPaint = Paint()
      ..color = const Color(0xFF63F29A)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
        Offset(axisX - 5, markerY), Offset(axisX + 10, markerY), markerPaint);
  }

  @override
  bool shouldRepaint(covariant _ScaleTapePainter oldDelegate) =>
      oldDelegate.value != value;
}
