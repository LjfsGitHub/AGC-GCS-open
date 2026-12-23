import 'dart:async' show unawaited;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 单轴虚拟摇杆：圆形底座 + 可拖拽摇杆头，输出 x、y 在 [-1, 1] 或油门轴 y 在 [0, 1]。
class VirtualJoystickStick extends StatefulWidget {
  /// 是否为油门轴：true 时 y 范围 [0, 1]，松手可回中或保持
  final bool yAxisPositiveRangeOnly;

  /// 松手后是否回中：true 则回中，false 则保持当前位置
  final bool yAxisReCenter;

  /// 摇杆值变化回调：x, y 范围见上
  final void Function(double x, double y)? onValuesChanged;

  /// 触摸状态变化：true=开始触摸，false=松手（用于仅在触摸时发送 MANUAL_CONTROL，避免占用物理 RC）
  final void Function(bool active)? onActiveChanged;

  /// 外部驱动（如键盘）：[-1,1]，为 null 时由触摸/回中逻辑控制
  final double? externalX;
  final double? externalY;

  /// 锁定水平轴（仅垂直移动，用于左手油门）
  final bool lockHorizontalAxis;

  /// 锁定垂直轴（仅水平移动，用于右手转向）
  final bool lockVerticalAxis;

  const VirtualJoystickStick({
    super.key,
    this.yAxisPositiveRangeOnly = false,
    this.yAxisReCenter = true,
    this.onValuesChanged,
    this.onActiveChanged,
    this.externalX,
    this.externalY,
    this.lockHorizontalAxis = false,
    this.lockVerticalAxis = false,
  });

  @override
  State<VirtualJoystickStick> createState() => _VirtualJoystickStickState();
}

class _VirtualJoystickStickState extends State<VirtualJoystickStick> {
  double _stickPositionX = 0.5; // 0..1
  double _stickPositionY = 0.5; // 0..1，顶部=0 底部=1；油门轴时初始在底部（值=0）
  bool _isDragging = false;
  double _centerX = 0.5;
  double _centerY = 0.5;

  /// 最近一次 LayoutBuilder 尺寸，供 didUpdateWidget 中对外部输入做与触摸一致的圆形裁剪
  Size? _lastLayoutSize;

  /// 油门输出 y∈[0,1]，用于逐级与中点穿越触觉
  double? _prevThrottleYOut;
  DateTime? _lastMidCrossHaptic;

  @override
  void initState() {
    super.initState();
    if (widget.yAxisPositiveRangeOnly && !widget.yAxisReCenter) {
      _stickPositionY = 1.0; // 油门保持模式：初始在底部
    }
  }

  @override
  void didUpdateWidget(VirtualJoystickStick oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.yAxisPositiveRangeOnly != widget.yAxisPositiveRangeOnly) {
      _prevThrottleYOut = null;
      _lastMidCrossHaptic = null;
    }
    if (_isDragging) return;
    final hasExt = widget.externalX != null || widget.externalY != null;
    final hadExt = oldWidget.externalX != null || oldWidget.externalY != null;
    if (hasExt) {
      final ex = widget.externalX;
      final ey = widget.externalY;
      var newX =
          ex != null ? ((ex + 1.0) / 2.0).clamp(0.0, 1.0) : _stickPositionX;
      double newY;
      if (ey != null) {
        if (widget.yAxisPositiveRangeOnly) {
          // 外部 ey ∈ [-1,1] → 与触摸一致的内部 Y（顶小底大）
          newY = ((1.0 - ey) / 2.0).clamp(0.0, 1.0);
        } else {
          newY = (1.0 - (ey + 1.0) / 2.0).clamp(0.0, 1.0);
        }
      } else {
        newY = _stickPositionY;
      }
      // 与 _onPanUpdate 相同：摇杆头必须在底座圆内（键盘对角线否则会到矩形角点）
      final sz = _lastLayoutSize;
      if (sz != null) {
        final clamped = _clampNormXYToCircle(newX, newY, sz);
        final locked = _applyAxisLocks(clamped.$1, clamped.$2);
        newX = locked.$1;
        newY = locked.$2;
      } else {
        final iso = _clampNormXYIsotropic(newX, newY);
        final locked = _applyAxisLocks(iso.$1, iso.$2);
        newX = locked.$1;
        newY = locked.$2;
      }
      if ((newX - _stickPositionX).abs() > 0.001 ||
          (newY - _stickPositionY).abs() > 0.001) {
        setState(() {
          _stickPositionX = newX;
          _stickPositionY = newY;
        });
        // 勿调 _notifyValues()：会触发父级 setState，且可能处于父 build 中（非法）。
      }
    } else if (hadExt) {
      setState(() {
        _stickPositionX = _centerX;
        if (widget.yAxisPositiveRangeOnly && !widget.yAxisReCenter) {
          _stickPositionY = 1.0;
        } else {
          _stickPositionY = _centerY;
        }
      });
    }
  }

  double get _radius => 0.5; // 摇杆头可移动半径（相对宽高较小边的一半）

  /// 将归一化杆位 (0..1) 限制在圆心 [_centerX,_centerY]、半径 shortestSide*_radius 的圆内
  (double, double) _clampNormXYToCircle(double nx, double ny, Size size) {
    final r = size.shortestSide * _radius;
    final cx = size.width * _centerX;
    final cy = size.height * _centerY;
    var dx = nx * size.width - cx;
    var dy = ny * size.height - cy;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d > r && d > 0) {
      final scale = r / d;
      dx *= scale;
      dy *= scale;
    }
    return ((cx + dx) / size.width, (cy + dy) / size.height);
  }

  /// 尚无 layout 时的近似裁剪（等比正方形），避免首帧飞出圆盘
  (double, double) _clampNormXYIsotropic(double nx, double ny) {
    final dx = nx - _centerX;
    final dy = ny - _centerY;
    const maxD = 0.5;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d <= maxD || d == 0) return (nx, ny);
    final s = maxD / d;
    return (_centerX + dx * s, _centerY + dy * s);
  }

  void _notifyValues() {
    if (widget.onValuesChanged == null) return;
    var x = _stickPositionX * 2.0 - 1.0; // [0,1] -> [-1,1]
    double y;
    if (widget.yAxisPositiveRangeOnly) {
      // 油门：底部=0，顶部=1
      y = 1.0 - _stickPositionY; // [0,1]
    } else {
      y = 1.0 - _stickPositionY; // [0,1] 上=1 下=0
      y = y * 2.0 - 1.0; // [-1,1]
    }
    if (widget.lockHorizontalAxis) x = 0.0;
    if (widget.lockVerticalAxis && !widget.yAxisPositiveRangeOnly) y = 0.0;
    final xc = x.clamp(-1.0, 1.0);
    final yc = y.clamp(-1.0, 1.0);
    if (widget.yAxisPositiveRangeOnly) {
      _applyThrottleHaptics(yc.clamp(0.0, 1.0));
    } else {
      _prevThrottleYOut = null;
      _lastMidCrossHaptic = null;
    }
    widget.onValuesChanged!(xc, yc);
  }

  /// 油门从低到高：每跨一档轻震；输出 y 穿越 0.5 中点时两次较强短震
  void _applyThrottleHaptics(double throttle01) {
    const steps = 10;
    final y = throttle01;
    if (_prevThrottleYOut != null) {
      final prev = _prevThrottleYOut!;
      final prevStep = (prev * steps).floor().clamp(0, steps - 1);
      final newStep = (y * steps).floor().clamp(0, steps - 1);
      if (newStep > prevStep) {
        final n = newStep - prevStep;
        final capped = n > 5 ? 5 : n;
        for (var i = 0; i < capped; i++) {
          try {
            HapticFeedback.lightImpact();
          } catch (_) {}
        }
      }
      const mid = 0.5;
      final crossedMid = (prev - mid) * (y - mid) < 0;
      if (crossedMid) {
        final now = DateTime.now();
        final last = _lastMidCrossHaptic;
        if (last == null ||
            now.difference(last) > const Duration(milliseconds: 380)) {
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

  (double, double) _applyAxisLocks(double nx, double ny) {
    if (widget.lockHorizontalAxis) nx = _centerX;
    if (widget.lockVerticalAxis) ny = _centerY;
    return (nx, ny);
  }

  void _clampToCircle(Size size) {
    final clamped =
        _clampNormXYToCircle(_stickPositionX, _stickPositionY, size);
    final locked = _applyAxisLocks(clamped.$1, clamped.$2);
    if ((locked.$1 - _stickPositionX).abs() > 1e-9 ||
        (locked.$2 - _stickPositionY).abs() > 1e-9) {
      setState(() {
        _stickPositionX = locked.$1;
        _stickPositionY = locked.$2;
      });
    }
    _notifyValues();
  }

  bool _isInsideBaseCircle(Offset local, Size size) {
    final r = size.shortestSide * _radius;
    final cx = size.width * _centerX;
    final cy = size.height * _centerY;
    final d =
        math.sqrt(math.pow(local.dx - cx, 2) + math.pow(local.dy - cy, 2));
    return d <= r;
  }

  void _onPanStart(DragStartDetails details, Size size) {
    if (!_isInsideBaseCircle(details.localPosition, size)) return;
    final pos = details.localPosition;
    setState(() {
      _isDragging = true;
      _stickPositionX = widget.lockHorizontalAxis
          ? _centerX
          : (pos.dx / size.width).clamp(0.0, 1.0);
      _stickPositionY = widget.lockVerticalAxis
          ? _centerY
          : (pos.dy / size.height).clamp(0.0, 1.0);
    });
    widget.onActiveChanged?.call(true);
    if (widget.yAxisPositiveRangeOnly) {
      try {
        HapticFeedback.lightImpact();
      } catch (_) {}
    }
    _clampToCircle(size);
  }

  void _onPanUpdate(DragUpdateDetails details, Size size) {
    if (!_isDragging) return;
    final delta = details.delta;
    setState(() {
      if (!widget.lockHorizontalAxis) {
        _stickPositionX =
            (_stickPositionX + delta.dx / size.width).clamp(0.0, 1.0);
      }
      if (!widget.lockVerticalAxis) {
        _stickPositionY =
            (_stickPositionY + delta.dy / size.height).clamp(0.0, 1.0);
      }
    });
    _clampToCircle(size);
  }

  void _onPanEnd(DragEndDetails details, Size size) {
    if (!_isDragging) return;
    setState(() => _isDragging = false);
    widget.onActiveChanged?.call(false);
    setState(() {
      if (!widget.lockHorizontalAxis || !widget.yAxisPositiveRangeOnly) {
        _stickPositionX = _centerX;
      }
      if (widget.yAxisReCenter) {
        // 油门轴：回中=回到 50%；非油门轴：回到屏幕中心
        _stickPositionY = widget.yAxisPositiveRangeOnly ? 0.5 : _centerY;
      } else if (widget.lockVerticalAxis) {
        _stickPositionY = _centerY;
      }
      // yAxisReCenter=false 时仅油门 Y 保持，X 已在上方回中
    });
    _notifyValues();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    // 提高不透明度，避免在地图/视频上几乎看不见
    final bgColor = isDark
        ? Colors.white.withOpacity(0.35)
        : Colors.black.withOpacity(0.35);
    final borderColor =
        isDark ? Colors.white.withOpacity(0.7) : Colors.black.withOpacity(0.5);
    final stickColor =
        isDark ? Colors.white.withOpacity(0.9) : Colors.black.withOpacity(0.75);

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        _lastLayoutSize = size;
        _centerX = 0.5;
        _centerY = widget.yAxisPositiveRangeOnly ? 0.5 : 0.5;
        final r = size.shortestSide * _radius;
        final cx = size.width * _centerX;
        final cy = size.height * _centerY;
        final circleLeft = cx - r;
        final circleTop = cy - r;
        final circleSize = r * 2;

        return Stack(
          clipBehavior: Clip.none,
          children: [
            IgnorePointer(
              child: CustomPaint(
                size: size,
                painter: _JoystickPainter(
                  stickX: _stickPositionX,
                  stickY: _stickPositionY,
                  centerX: _centerX,
                  centerY: _centerY,
                  radiusFraction: _radius,
                  backgroundColor: bgColor,
                  borderColor: borderColor,
                  stickColor: stickColor,
                  isDark: theme.brightness == Brightness.dark,
                ),
              ),
            ),
            Positioned(
              left: circleLeft,
              top: circleTop,
              width: circleSize,
              height: circleSize,
              child: ClipOval(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (d) {
                    final fullLocal = Offset(d.localPosition.dx + circleLeft,
                        d.localPosition.dy + circleTop);
                    _onPanStart(
                        DragStartDetails(
                            localPosition: fullLocal,
                            globalPosition: d.globalPosition),
                        size);
                  },
                  onPanUpdate: (d) => _onPanUpdate(d, size),
                  onPanEnd: (d) => _onPanEnd(d, size),
                  onPanCancel: () {
                    if (_isDragging) {
                      setState(() {
                        _isDragging = false;
                        _stickPositionX = _centerX;
                        if (widget.yAxisReCenter) {
                          _stickPositionY =
                              widget.yAxisPositiveRangeOnly ? 0.5 : _centerY;
                        }
                      });
                      widget.onActiveChanged?.call(false);
                      _notifyValues();
                    }
                  },
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _JoystickPainter extends CustomPainter {
  final double stickX;
  final double stickY;
  final double centerX;
  final double centerY;
  final double radiusFraction;
  final Color backgroundColor;
  final Color borderColor;
  final Color stickColor;
  final bool isDark;

  _JoystickPainter({
    required this.stickX,
    required this.stickY,
    required this.centerX,
    required this.centerY,
    required this.radiusFraction,
    required this.backgroundColor,
    required this.borderColor,
    required this.stickColor,
    this.isDark = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide * radiusFraction;
    final cx = size.width * centerX;
    final cy = size.height * centerY;
    final center = Offset(cx, cy);

    // 底座外阴影（轻微下沉感）
    canvas.saveLayer(Rect.fromCircle(center: center, radius: r + 8), Paint());
    final shadowPaint = Paint()
      ..color = (isDark ? Colors.black : Colors.black26).withOpacity(0.4)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(center, r, shadowPaint);
    canvas.restore();

    // 底座渐变（上略亮、下略暗）
    final baseGradient = RadialGradient(
      center: const Alignment(0, -0.3),
      radius: 1.2,
      colors: [
        borderColor.withOpacity(0.25),
        backgroundColor,
      ],
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = baseGradient
            .createShader(Rect.fromCircle(center: center, radius: r))
        ..style = PaintingStyle.fill,
    );

    // 底座外圈描边
    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawCircle(center, r, borderPaint);

    // 内圈十字辅助线（细线）
    final innerLine = Paint()
      ..color = borderColor.withOpacity(0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(center, r * 0.48, innerLine);

    // 摇杆头
    final sx = size.width * stickX;
    final sy = size.height * stickY;
    final stickCenter = Offset(sx, sy);
    final stickR = r * 0.38;

    // 摇杆头阴影
    canvas.saveLayer(
        Rect.fromCircle(center: stickCenter, radius: stickR + 4), Paint());
    final stickShadow = Paint()
      ..color = Colors.black.withOpacity(isDark ? 0.5 : 0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawCircle(stickCenter, stickR, stickShadow);
    canvas.restore();

    // 摇杆头渐变（小高光）
    final stickGradient = RadialGradient(
      center: const Alignment(-0.3, -0.3),
      radius: 1.4,
      colors: [
        (isDark ? Colors.white : Colors.white70).withOpacity(0.5),
        stickColor,
      ],
    );
    canvas.drawCircle(
      stickCenter,
      stickR,
      Paint()
        ..shader = stickGradient
            .createShader(Rect.fromCircle(center: stickCenter, radius: stickR))
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(stickCenter, stickR, borderPaint..strokeWidth = 1.8);
  }

  @override
  bool shouldRepaint(covariant _JoystickPainter old) {
    return old.stickX != stickX ||
        old.stickY != stickY ||
        old.centerX != centerX ||
        old.centerY != centerY ||
        old.isDark != isDark;
  }
}
