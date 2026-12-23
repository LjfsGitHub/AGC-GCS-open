import 'dart:math' as math;

/// 将 -1~1 摇杆量映射为 CRSF 脉宽（约 172–1811，中位 992）。
int crsfMapAxis11(double v) {
  return (992.0 + v.clamp(-1.0, 1.0) * 800.0).round().clamp(172, 1811);
}

/// 油门 0~1（底部到顶部）。
int crsfMapThrottle01(double t) {
  return (172.0 + t.clamp(0.0, 1.0) * (1811.0 - 172.0))
      .round()
      .clamp(172, 1811);
}

/// CRSF 脉宽 (172–1811，中位 992) → ArduPilot MAVLink RC PWM (1000–2000，中位 1500)。
int crsfMicrosToMavlinkPwm(int crsfMicros) {
  if (crsfMicros <= 0) return crsfMicros;
  return (1000 + (crsfMicros - 172) * 1000 / (1811 - 172)).round().clamp(1000, 2000);
}

/// 将 CRSF 通道列表转为 MAVLink RC_CHANNELS_OVERRIDE 使用的 PWM 值。
List<int> crsfChannelsToMavlinkPwm(List<int> crsfChannels) =>
    crsfChannels.map(crsfMicrosToMavlinkPwm).toList();

/// 构建 16 路 CRSF 通道。美国手：ch0 横滚, ch1 俯仰, ch2 油门, ch3 偏航。
List<int> buildCrsf16ChannelsUs({
  required double leftX,
  required double leftY,
  required double rightX,
  required double rightY,
  required bool americanHand,
  List<int>? auxDefaults,
}) {
  final roll = americanHand ? rightX : leftX;
  final pitch = americanHand ? rightY : leftY;
  final yaw = americanHand ? leftX : rightX;
  final thr = americanHand ? leftY : rightY;
  final thr01 = (thr + 1.0) * 0.5;

  final ch = List<int>.filled(16, 992);
  if (auxDefaults != null && auxDefaults.length >= 12) {
    for (var i = 0; i < 12; i++) {
      ch[4 + i] = auxDefaults[i].clamp(172, 1811);
    }
  }
  ch[0] = crsfMapAxis11(roll);
  ch[1] = crsfMapAxis11(pitch);
  ch[2] = crsfMapThrottle01(thr01);
  ch[3] = crsfMapAxis11(yaw);
  return ch;
}

/// 与虚拟摇杆一致：对角线组合限制在单位圆内。
(double, double) clampUnitDisk(double x, double y) {
  final d = math.sqrt(x * x + y * y);
  if (d <= 1.0 || d == 0) return (x, y);
  final s = 1.0 / d;
  return (x * s, y * s);
}
