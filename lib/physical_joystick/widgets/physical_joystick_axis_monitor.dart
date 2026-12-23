import 'package:flutter/material.dart';

import '../../config/app_theme.dart';

/// QGC [AxisMonitor.qml] 风格轴监视条。
class PhysicalJoystickAxisMonitor extends StatelessWidget {
  const PhysicalJoystickAxisMonitor({
    super.key,
    required this.label,
    required this.rawValue,
    this.deadband = 0,
    this.showDeadband = false,
    this.mapped = true,
    this.onDeadbandChanged,
  });

  /// 轴标签，如 `0` 或 `Xbox·2`。
  final String label;
  /// 原始值 -32767..32767（或 -1..1 会自动缩放）。
  final double rawValue;
  final int deadband;
  final bool showDeadband;
  final bool mapped;
  final ValueChanged<int>? onDeadbandChanged;

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final cs = Theme.of(context).colorScheme;
    var v = rawValue;
    if (v.abs() <= 1.01) v *= 32767.0;
    final t = ((v + 32767) / 65534).clamp(0.0, 1.0);
    final dbFrac = showDeadband ? (deadband / 32768.0).clamp(0.0, 0.45) : 0.0;

    Widget bar = SizedBox(
      height: 22,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final dbW = w * dbFrac;
          final dbX = (w - dbW) / 2;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Align(
                alignment: Alignment.center,
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: glass.textSecondary.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              if (showDeadband && dbW > 0)
                Positioned(
                  left: dbX,
                  top: 7,
                  child: Container(
                    width: dbW,
                    height: 8,
                    decoration: BoxDecoration(
                      color: cs.error.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              Positioned(
                left: w * t - 3,
                top: 4,
                child: Container(
                  width: 6,
                  height: 14,
                  decoration: BoxDecoration(
                    color: mapped ? cs.primary : glass.textSecondary,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: 2,
                  height: 14,
                  color: glass.textPrimary.withValues(alpha: 0.35),
                ),
              ),
            ],
          );
        },
      ),
    );

    if (onDeadbandChanged != null && showDeadband) {
      bar = GestureDetector(
        onHorizontalDragUpdate: (d) {
          final delta = d.delta.dx > 0 ? 200 : -200;
          onDeadbandChanged!((deadband + delta).clamp(0, 32767));
        },
        child: bar,
      );
    }

    return Row(
      children: [
        SizedBox(
          width: 52,
          child: Text(
            label,
            style: TextStyle(color: glass.textSecondary, fontSize: 11),
          ),
        ),
        Expanded(child: bar),
      ],
    );
  }
}
