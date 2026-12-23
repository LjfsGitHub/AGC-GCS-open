import 'dart:async' show unawaited;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/agc_tokens.dart';

/// 长条虚拟摇杆：垂直（油门）或水平（转向），用于车船模式。
enum VirtualJoystickStripOrientation {
  vertical,
  horizontal,
}

class VirtualJoystickStrip extends StatefulWidget {
  final VirtualJoystickStripOrientation orientation;

  /// 主轴长度（垂直时为高度，水平时为宽度）
  final double span;

  /// 垂直条宽度 / 水平条高度
  final double thickness;

  /// 垂直油门：输出 y ∈ [0, 1]
  final bool yAxisPositiveRangeOnly;

  final bool yAxisReCenter;

  final void Function(double x, double y)? onValuesChanged;
  final void Function(bool active)? onActiveChanged;

  final double? externalX;
  final double? externalY;

  const VirtualJoystickStrip({
    super.key,
    required this.orientation,
    required this.span,
    this.thickness = 44,
    this.yAxisPositiveRangeOnly = false,
    this.yAxisReCenter = true,
    this.onValuesChanged,
    this.onActiveChanged,
    this.externalX,
    this.externalY,
  });

  @override
  State<VirtualJoystickStrip> createState() => _VirtualJoystickStripState();
}

class _VirtualJoystickStripState extends State<VirtualJoystickStrip> {
  static const double _thumbCross = 28;
  static const double _thumbAlong = 32;

  /// 0=主轴最小端，1=主轴最大端（垂直：顶=0 底=1；水平：左=0 右=1）
  double _pos = 0.5;
  bool _dragging = false;
  double? _prevThrottleYOut;
  DateTime? _lastMidCrossHaptic;

  bool get _vertical => widget.orientation == VirtualJoystickStripOrientation.vertical;

  @override
  void initState() {
    super.initState();
    if (_vertical && widget.yAxisPositiveRangeOnly && !widget.yAxisReCenter) {
      _pos = 1.0;
    }
  }

  @override
  void didUpdateWidget(VirtualJoystickStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.yAxisPositiveRangeOnly != widget.yAxisPositiveRangeOnly ||
        oldWidget.yAxisReCenter != widget.yAxisReCenter) {
      _prevThrottleYOut = null;
      _lastMidCrossHaptic = null;
      if (!_dragging && _vertical && widget.yAxisPositiveRangeOnly) {
        final target = widget.yAxisReCenter ? 0.5 : 1.0;
        if ((_pos - target).abs() > 0.001) {
          setState(() => _pos = target);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _notifyValues();
          });
        }
      }
    }
    if (_dragging) return;
    final hasExt = widget.externalX != null || widget.externalY != null;
    final hadExt = oldWidget.externalX != null || oldWidget.externalY != null;
      if (hasExt) {
      double newPos;
      if (_vertical) {
        final ey = widget.externalY;
        if (ey != null && widget.yAxisPositiveRangeOnly) {
          if (ey < 0 || ey > 1) {
            newPos = ((1.0 - ey) / 2.0).clamp(0.0, 1.0);
          } else {
            newPos = (1.0 - ey).clamp(0.0, 1.0);
          }
        } else if (ey != null) {
          newPos = (1.0 - (ey + 1.0) / 2.0).clamp(0.0, 1.0);
        } else {
          newPos = _pos;
        }
      } else {
        final ex = widget.externalX;
        newPos = ex != null ? ((ex + 1.0) / 2.0).clamp(0.0, 1.0) : _pos;
      }
      if ((newPos - _pos).abs() > 0.001) {
        setState(() => _pos = newPos.clamp(0.0, 1.0));
      }
    } else if (hadExt) {
      setState(() {
        _pos = _vertical && widget.yAxisPositiveRangeOnly && !widget.yAxisReCenter
            ? 1.0
            : 0.5;
      });
    }
  }

  void _notifyValues() {
    if (widget.onValuesChanged == null) return;
    double x;
    double y;
    if (_vertical) {
      x = 0.0;
      if (widget.yAxisPositiveRangeOnly) {
        y = (1.0 - _pos).clamp(0.0, 1.0);
        _applyThrottleHaptics(y);
      } else {
        y = ((1.0 - _pos) * 2.0 - 1.0).clamp(-1.0, 1.0);
        _prevThrottleYOut = null;
      }
    } else {
      x = (_pos * 2.0 - 1.0).clamp(-1.0, 1.0);
      y = 0.0;
      _prevThrottleYOut = null;
    }
    widget.onValuesChanged!(x, y);
  }

  void _applyThrottleHaptics(double throttle01) {
    const steps = 10;
    final y = throttle01;
    if (_prevThrottleYOut != null) {
      final prev = _prevThrottleYOut!;
      final prevStep = (prev * steps).floor().clamp(0, steps - 1);
      final newStep = (y * steps).floor().clamp(0, steps - 1);
      if (newStep > prevStep) {
        final n = newStep - prevStep;
        for (var i = 0; i < (n > 5 ? 5 : n); i++) {
          try {
            HapticFeedback.lightImpact();
          } catch (_) {}
        }
      }
      const mid = 0.5;
      if ((prev - mid) * (y - mid) < 0) {
        final now = DateTime.now();
        if (_lastMidCrossHaptic == null ||
            now.difference(_lastMidCrossHaptic!) >
                const Duration(milliseconds: 380)) {
          _lastMidCrossHaptic = now;
          unawaited(_doubleHeavyCenterPulse());
        }
      }
    }
    _prevThrottleYOut = y;
  }

  Future<void> _doubleHeavyCenterPulse() async {
    try {
      HapticFeedback.heavyImpact();
      await Future<void>.delayed(const Duration(milliseconds: 32));
      HapticFeedback.heavyImpact();
    } catch (_) {}
  }

  double _posFromLocal(Offset local, Size size) {
    if (_vertical) {
      return (local.dy / size.height).clamp(0.0, 1.0);
    }
    return (local.dx / size.width).clamp(0.0, 1.0);
  }

  void _onDragStart(Offset local, Size size) {
    setState(() {
      _dragging = true;
      _pos = _posFromLocal(local, size);
    });
    widget.onActiveChanged?.call(true);
    if (widget.yAxisPositiveRangeOnly) {
      try {
        HapticFeedback.lightImpact();
      } catch (_) {}
    }
    _notifyValues();
  }

  void _onDragUpdate(DragUpdateDetails details, Size size) {
    if (!_dragging) return;
    setState(() {
      if (_vertical) {
        _pos = (_pos + details.delta.dy / size.height).clamp(0.0, 1.0);
      } else {
        _pos = (_pos + details.delta.dx / size.width).clamp(0.0, 1.0);
      }
    });
    _notifyValues();
  }

  void _onDragEnd() {
    if (!_dragging) return;
    setState(() {
      _dragging = false;
      if (_vertical) {
        if (widget.yAxisReCenter) {
          _pos = widget.yAxisPositiveRangeOnly ? 0.5 : 0.5;
        }
      } else {
        _pos = 0.5;
      }
    });
    _notifyValues();
    widget.onActiveChanged?.call(false);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trackBg = Colors.black.withValues(alpha: 0.48);
    final trackFill = isDark
        ? Colors.white.withValues(alpha: 0.35)
        : Colors.blue.withValues(alpha: 0.55);
    final borderColor = Colors.white.withValues(alpha: 0.35);
    final thumbColor = Colors.white.withValues(alpha: 0.92);

    final w = _vertical ? widget.thickness : widget.span;
    final h = _vertical ? widget.span : widget.thickness;

    final thumbAlong = _thumbAlong.clamp(0.0, (_vertical ? h : w) * 0.45);
    final thumbCross = _thumbCross.clamp(0.0, (_vertical ? w : h) - 4);

    final travel = (_vertical ? h : w) - thumbAlong;
    final thumbOffset = _pos.clamp(0.0, 1.0) * travel.clamp(0.0, double.infinity);

    return SizedBox(
      width: w,
      height: h,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (d) => _onDragStart(d.localPosition, Size(w, h)),
        onPanUpdate: (d) => _onDragUpdate(d, Size(w, h)),
        onPanEnd: (_) => _onDragEnd(),
        onPanCancel: _onDragEnd,
        onTapDown: (d) => _onDragStart(d.localPosition, Size(w, h)),
        onTapUp: (_) => _onDragEnd(),
        onTapCancel: _onDragEnd,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: trackBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor, width: 1.5),
                ),
              ),
            ),
            if (_vertical)
              Positioned(
                left: 4,
                right: 4,
                bottom: 4,
                height: (h - 8) * (1.0 - _pos).clamp(0.0, 1.0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: trackFill,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              )
            else ...[
              Builder(
                builder: (context) {
                  final innerW = w - 8;
                  final centerX = 4 + innerW * 0.5;
                  final thumbCenter = 4 + innerW * _pos.clamp(0.0, 1.0);
                  final fillLeft =
                      _pos <= 0.5 ? thumbCenter : centerX;
                  final fillRight =
                      _pos <= 0.5 ? centerX : thumbCenter;
                  return Positioned(
                    top: 4,
                    bottom: 4,
                    left: fillLeft,
                    width: (fillRight - fillLeft).clamp(0.0, innerW),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: trackFill,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  );
                },
              ),
            ],
            if (_vertical)
              Positioned(
                top: thumbOffset,
                left: (w - thumbCross) * 0.5,
                width: thumbCross,
                height: thumbAlong,
                child: _StripThumb(color: thumbColor, vertical: true),
              )
            else
              Positioned(
                left: thumbOffset,
                top: (h - thumbCross) * 0.5,
                width: thumbAlong,
                height: thumbCross,
                child: _StripThumb(color: thumbColor, vertical: false),
              ),
          ],
        ),
      ),
    );
  }
}

class _StripThumb extends StatelessWidget {
  const _StripThumb({required this.color, required this.vertical});

  final Color color;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: Colors.black.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: vertical
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  3,
                  (_) => Container(
                    margin: const EdgeInsets.symmetric(vertical: 1.5),
                    width: 14,
                    height: 2,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  3,
                  (_) => Container(
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    width: 2,
                    height: 14,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
