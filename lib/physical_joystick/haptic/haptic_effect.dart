/// 力反馈/震动效果优先级（数值越小越高）。
enum HapticPriority {
  emergencyAlert(0),
  safetyEvent(1),
  statusHint(2),
  telemetryFfb(3);

  const HapticPriority(this.level);
  final int level;
}

/// 预定义震动模式。
enum HapticPatternKind {
  lightPulse,
  mediumPulse,
  heavyPulse,
  tripleHeavy,
  doubleLight,
  continuousStrong,
  periodicMedium,
}

/// 力反馈效果类型（Windows DirectInput）。
enum ForceEffectType {
  spring,
  constant,
  periodic,
}

/// 待执行的震动请求。
class HapticRumbleRequest {
  const HapticRumbleRequest({
    required this.priority,
    required this.left,
    required this.right,
    required this.durationMs,
    this.pattern,
  });

  final HapticPriority priority;
  /// 0.0 – 1.0
  final double left;
  /// 0.0 – 1.0
  final double right;
  final int durationMs;
  final HapticPatternKind? pattern;
}

/// 持续 rumble 请求（遥测通道）。
class HapticContinuousRequest {
  const HapticContinuousRequest({
    required this.left,
    required this.right,
    this.axisX,
    this.axisY,
    this.axisZ,
    this.triAxis = false,
  });

  /// 左握把马达（兼容单/双马达设备）
  final double left;
  /// 右握把马达
  final double right;
  /// VIBRATION 241 X 轴强度 0–1（双马达以上可独立驱动）
  final double? axisX;
  final double? axisY;
  final double? axisZ;
  final bool triAxis;
}

/// 力反馈 Effect 请求（Windows DI）。
class HapticForceRequest {
  const HapticForceRequest({
    required this.type,
    required this.magnitude,
    this.directionX = 0,
    this.directionY = 0,
  });

  final ForceEffectType type;
  /// 0.0 – 1.0
  final double magnitude;
  final double directionX;
  final double directionY;
}
