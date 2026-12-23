import '../utils/rc_crsf_channels.dart';
import 'model/elrs_channel_models.dart';

/// CRSF 相关存储键（与 UI 写入一致）。
abstract final class ElrsRcStorageKeys {
  static const input = 'elrs_channel_input_v1';
  static const mix = 'elrs_channel_mix_v1';
  static const output = 'elrs_channel_output_v1';
  static const trim = 'elrs_stick_trim_v1';
}

double _applyDeadzone(double v, double dz) {
  if (dz <= 0) return v;
  if (v.abs() < dz) return 0;
  final s = v.sign;
  return s * ((v.abs() - dz) / (1.0 - dz)).clamp(0.0, 1.0);
}

double _applyExpo(double v, double expo01) {
  final e = expo01.clamp(0.0, 1.0);
  if (e <= 0) return v;
  return v * (1.0 - e) + v * v * v * e;
}

double _applyAxisInput(double v, ElrsAxisInput t) {
  final dz = _applyDeadzone(v, t.deadzone.clamp(0.0, 0.45));
  final ex = _applyExpo(dz, t.expo.clamp(0.0, 1.0));
  return (ex * t.ratio.clamp(0.25, 2.0)).clamp(-1.0, 1.0);
}

double _logicalThrottle01(double leftY, double rightY, bool american) {
  final thrStick = american ? leftY : rightY;
  return (thrStick + 1.0) * 0.5;
}

Map<String, double> _rawAxes({
  required double leftX,
  required double leftY,
  required double rightX,
  required double rightY,
  required bool americanHand,
  required ElrsStickTrimV1 trim,
}) {
  final lx = (leftX + trim.leftX).clamp(-1.0, 1.0);
  final ly = (leftY + trim.leftY).clamp(-1.0, 1.0);
  final rx = (rightX + trim.rightX).clamp(-1.0, 1.0);
  final ry = (rightY + trim.rightY).clamp(-1.0, 1.0);

  final roll = americanHand ? rx : lx;
  final pitch = americanHand ? ry : ly;
  final yaw = americanHand ? lx : rx;
  final thr01 = _logicalThrottle01(ly, ry, americanHand);
  final thrSigned = thr01 * 2.0 - 1.0;
  return {
    'roll': roll,
    'pitch': pitch,
    'yaw': yaw,
    'throttle': thrSigned,
  };
}

double _mixChannel(
    int chIdx, Map<String, double> logical, ElrsChannelMixConfigV1 mix) {
  final sources = mix.perChannel[chIdx] ??
      const [ElrsMixSource(sourceId: 'roll', weight: 100)];
  var sum = 0.0;
  var wsum = 0.0;
  for (final s in sources) {
    final w = s.weight / 100.0;
    final v = logical[s.sourceId] ?? 0.0;
    sum += v * w;
    wsum += w.abs();
  }
  if (wsum < 1e-6) return 0;
  return (sum / wsum).clamp(-1.0, 1.0);
}

int _mapAxisToCrsf(double v01Signed, ElrsChannelOutputRow row) {
  var t = (v01Signed.clamp(-1.0, 1.0) + 1.0) * 0.5;
  if (row.reverse) t = 1.0 - t;
  final lo = row.minUs.clamp(172, 1810);
  final hi = row.maxUs.clamp(lo + 1, 1811);
  return (lo + t * (hi - lo)).round().clamp(172, 1811);
}

int _mapThrottleToCrsf(double thr01, ElrsChannelOutputRow row) {
  var t = thr01.clamp(0.0, 1.0);
  if (row.reverse) t = 1.0 - t;
  final lo = row.minUs.clamp(172, 1810);
  final hi = row.maxUs.clamp(lo + 1, 1811);
  return (lo + t * (hi - lo)).round().clamp(172, 1811);
}

/// 将摇杆 + CH5–10 辅助量经 trim / input / mix / output 后得到 16 路 CRSF 脉宽。
///
/// [auxCh5to9] 为 CH5 起连续脉宽列表，长度 5 时仅写 CH5–9；长度 ≥6 时写 CH5–10（索引 4–9）。
List<int> elrsBuildChannels({
  required double leftX,
  required double leftY,
  required double rightX,
  required double rightY,
  required bool americanHand,
  required List<int> auxCh5to9,
  ElrsRcConfigBundle? config,
}) {
  final c = config ?? ElrsRcConfigBundle.defaults();
  final diskL = clampUnitDisk(leftX, leftY);
  final diskR = clampUnitDisk(rightX, rightY);
  final axes = _rawAxes(
    leftX: diskL.$1,
    leftY: diskL.$2,
    rightX: diskR.$1,
    rightY: diskR.$2,
    americanHand: americanHand,
    trim: c.trim,
  );

  final inp = c.input;
  final rollIn = _applyAxisInput(axes['roll']!, inp.roll);
  final pitchIn = _applyAxisInput(axes['pitch']!, inp.pitch);
  final yawIn = _applyAxisInput(axes['yaw']!, inp.yaw);
  final thrStick = axes['throttle']!;
  final thrIn = _applyAxisInput(thrStick, inp.throttle);

  final logical = <String, double>{
    'roll': rollIn,
    'pitch': pitchIn,
    'yaw': yawIn,
    'throttle': thrIn,
  };

  final m = c.mix;
  final mixedRoll = _mixChannel(0, logical, m);
  final mixedPitch = _mixChannel(1, logical, m);
  final mixedThrSigned = _mixChannel(2, logical, m);
  final mixedYaw = _mixChannel(3, logical, m);

  final out = c.output;
  final ch = List<int>.filled(16, 992);
  ch[0] =
      _mapAxisToCrsf(mixedRoll, out.rows[0] ?? const ElrsChannelOutputRow());
  ch[1] =
      _mapAxisToCrsf(mixedPitch, out.rows[1] ?? const ElrsChannelOutputRow());
  final thr01 = (mixedThrSigned + 1.0) * 0.5;
  ch[2] =
      _mapThrottleToCrsf(thr01, out.rows[2] ?? const ElrsChannelOutputRow());
  ch[3] = _mapAxisToCrsf(mixedYaw, out.rows[3] ?? const ElrsChannelOutputRow());

  final auxN = auxCh5to9.length >= 6 ? 6 : 5;
  for (var i = 0; i < auxN && i < auxCh5to9.length; i++) {
    ch[4 + i] = auxCh5to9[i].clamp(172, 1811);
  }
  return ch;
}
