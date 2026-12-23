import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/telemetry_speed_unit_provider.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 实时 3D「机头 HUD」叠加层：姿态线 + 左速右高。
class Live3dHudOverlay extends StatelessWidget {
  const Live3dHudOverlay({
    super.key,
    required this.rollDeg,
    required this.pitchDeg,
    required this.speedMs,
    required this.altitudeM,
    required this.headingDeg,
    this.isEn = false,
  });

  final double rollDeg;
  final double pitchDeg;
  final double speedMs;
  final double altitudeM;
  final double headingDeg;
  final bool isEn;

  @override
  Widget build(BuildContext context) {
    final speedUnit = context.watch<TelemetrySpeedUnitProvider>().unit;
    final speedValue = TelemetrySpeedUnitProvider.convertFromMs(
      speedMs,
      speedUnit,
    );
    final speedUnitLabel = TelemetrySpeedUnitProvider.unitLabelOf(speedUnit);
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _HudHorizonPainter(
                  rollDeg: rollDeg,
                  pitchDeg: pitchDeg,
                ),
                size: Size(w, h),
              ),
              // 固定机头准星（不随姿态旋转）
              Center(
                child: CustomPaint(
                  painter: _HudReticlePainter(),
                  size: const Size(120, 120),
                ),
              ),
              Positioned(
                left: 16,
                top: h * 0.42,
                child: _HudSideReadout(
                  label: isEn ? 'SPD' : AppText.ui('速度'),
                  value: speedValue.toStringAsFixed(1),
                  unit: speedUnitLabel,
                ),
              ),
              Positioned(
                right: 16,
                top: h * 0.42,
                child: _HudSideReadout(
                  label: isEn ? 'ALT' : AppText.ui('高度'),
                  value: altitudeM.toStringAsFixed(0),
                  unit: 'm',
                  alignRight: true,
                ),
              ),
              Positioned(
                top: 12,
                left: 0,
                right: 0,
                child: Center(
                  child: Text(
                    '${headingDeg.round().toString().padLeft(3, '0')}°',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HudSideReadout extends StatelessWidget {
  const _HudSideReadout({
    required this.label,
    required this.value,
    required this.unit,
    this.alignRight = false,
  });

  final String label;
  final String value;
  final String unit;
  final bool alignRight;

  @override
  Widget build(BuildContext context) {
    final cross = alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    return Column(
      crossAxisAlignment: cross,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white60,
            fontSize: 11,
            letterSpacing: 1.2,
            shadows: [Shadow(color: Colors.black54, blurRadius: 3)],
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w700,
            height: 1.05,
            shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
          ),
        ),
        Text(
          unit,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: AgcType.bodySmall,
            shadows: [Shadow(color: Colors.black54, blurRadius: 3)],
          ),
        ),
      ],
    );
  }
}

class _HudHorizonPainter extends CustomPainter {
  _HudHorizonPainter({
    required this.rollDeg,
    required this.pitchDeg,
  });

  final double rollDeg;
  final double pitchDeg;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final pxPerDeg = size.height / 90.0;

    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(-rollDeg * math.pi / 180.0);
    canvas.translate(0, pitchDeg * pxPerDeg);

    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final halfW = size.width * 0.75;
    canvas.drawLine(Offset(-halfW, 0), Offset(halfW, 0), line);

    // 俯仰刻度（无天空/地面色块，保持透明以露出 3D 场景）
    final tick = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = 1.2;
    for (final deg in [-20.0, -10.0, 10.0, 20.0]) {
      final y = -deg * pxPerDeg;
      canvas.drawLine(Offset(-40, y), Offset(40, y), tick);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HudHorizonPainter oldDelegate) {
    return (oldDelegate.rollDeg - rollDeg).abs() > 0.2 ||
        (oldDelegate.pitchDeg - pitchDeg).abs() > 0.2;
  }
}

class _HudReticlePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    canvas.drawLine(Offset(cx - 28, cy), Offset(cx - 8, cy), paint);
    canvas.drawLine(Offset(cx + 8, cy), Offset(cx + 28, cy), paint);
    canvas.drawLine(Offset(cx, cy - 6), Offset(cx, cy + 14), paint);

    final wing = Paint()
      ..color = Colors.amber.withValues(alpha: 0.85)
      ..strokeWidth = 2.5;
    canvas.drawLine(Offset(cx - 50, cy + 8), Offset(cx - 18, cy + 8), wing);
    canvas.drawLine(Offset(cx + 18, cy + 8), Offset(cx + 50, cy + 8), wing);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
