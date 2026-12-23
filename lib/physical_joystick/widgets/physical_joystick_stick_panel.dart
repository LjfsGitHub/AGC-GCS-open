import 'package:flutter/material.dart';

import '../../config/app_theme.dart';
import '../models/rc_function.dart';
import '../../theme/agc_tokens.dart';

/// QGC 校准页双摇杆示意图（根据 TX 模式显示四主通道位置）。
class PhysicalJoystickStickPanel extends StatelessWidget {
  const PhysicalJoystickStickPanel({
    super.key,
    required this.txMode,
    required this.roll,
    required this.pitch,
    required this.yaw,
    required this.throttle,
    this.highlightLeft = false,
    this.highlightRight = false,
  });

  final TxStickMode txMode;
  final double roll;
  final double pitch;
  final double yaw;
  final double throttle;
  final bool highlightLeft;
  final bool highlightRight;

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);

    final leftFn = _leftStick(txMode);
    final rightFn = _rightStick(txMode);

    return AspectRatio(
      aspectRatio: 2.0,
      child: Container(
        decoration: BoxDecoration(
          color: glass.panelBackground.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(AgcRadius.md),
          border: Border.all(color: glass.panelBorder.withValues(alpha: 0.35)),
        ),
        child: Stack(
          children: [
            _stickWell(
              context,
              left: 0.25,
              xNorm: _norm(leftFn.$1),
              yNorm: _norm(leftFn.$2),
              highlight: highlightLeft,
            ),
            _stickWell(
              context,
              left: 0.75,
              xNorm: _norm(rightFn.$1),
              yNorm: _norm(rightFn.$2),
              highlight: highlightRight,
            ),
            Positioned(
              bottom: 6,
              left: 0,
              right: 0,
              child: Text(
                'L: ${leftFn.$3}  ·  R: ${rightFn.$3}',
                textAlign: TextAlign.center,
                style: TextStyle(color: glass.textSecondary, fontSize: 9),
              ),
            ),
          ],
        ),
      ),
    );
  }

  double _norm(double v) => ((v + 1) * 0.5).clamp(0.0, 1.0);

  (double, double, String) _leftStick(TxStickMode mode) {
    switch (mode) {
      case TxStickMode.mode1:
        return (_valueFor(RcFunction.yaw), _valueFor(RcFunction.pitch), 'Y/P');
      case TxStickMode.mode2:
        return (_valueFor(RcFunction.yaw), _valueFor(RcFunction.throttle), 'Y/T');
      case TxStickMode.mode3:
        return (_valueFor(RcFunction.yaw), _valueFor(RcFunction.throttle), 'Y/T');
      case TxStickMode.mode4:
        return (_valueFor(RcFunction.yaw), _valueFor(RcFunction.throttle), 'Y/T');
    }
  }

  (double, double, String) _rightStick(TxStickMode mode) {
    switch (mode) {
      case TxStickMode.mode1:
        return (_valueFor(RcFunction.roll), _valueFor(RcFunction.throttle), 'R/T');
      case TxStickMode.mode2:
        return (_valueFor(RcFunction.roll), _valueFor(RcFunction.pitch), 'R/P');
      case TxStickMode.mode3:
        return (_valueFor(RcFunction.roll), _valueFor(RcFunction.pitch), 'R/P');
      case TxStickMode.mode4:
        return (_valueFor(RcFunction.roll), _valueFor(RcFunction.pitch), 'R/P');
    }
  }

  double _valueFor(RcFunction fn) {
    switch (fn) {
      case RcFunction.roll:
        return roll;
      case RcFunction.pitch:
        return pitch;
      case RcFunction.yaw:
        return yaw;
      case RcFunction.throttle:
        return throttle;
      default:
        return 0;
    }
  }

  Widget _stickWell(
    BuildContext context, {
    required double left,
    required double xNorm,
    required double yNorm,
    required bool highlight,
  }) {
    final cs = Theme.of(context).colorScheme;
    final glass = FrostedGlassTheme.of(context);
    const wellSize = 0.22;

    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final h = c.maxHeight;
        final d = w * wellSize;
        final cx = w * left;
        final cy = h * 0.48;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: cx - d / 2,
              top: cy - d / 2,
              child: Container(
                width: d,
                height: d,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: highlight
                      ? cs.primary.withValues(alpha: 0.08)
                      : glass.panelBackground.withValues(alpha: 0.3),
                  border: Border.all(
                    color: highlight
                        ? cs.primary.withValues(alpha: 0.55)
                        : glass.textPrimary.withValues(alpha: 0.35),
                    width: highlight ? 2 : 1,
                  ),
                ),
              ),
            ),
            Positioned(
              left: cx + (xNorm - 0.5) * d * 0.72 - d * 0.035,
              top: cy + (yNorm - 0.5) * d * 0.72 - d * 0.035,
              child: Container(
                width: d * 0.07,
                height: d * 0.07,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cs.primary,
                  boxShadow: [
                    BoxShadow(
                      color: cs.primary.withValues(alpha: 0.45),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
