import 'models/axis_calibration.dart';

/// 将原始轴值（-32767..32767 或 -1..1）归一化到 -1..1。
double normalizeAxisRaw(double raw, AxisCalibration cal) {
  var v = raw;
  if (v.abs() <= 1.01) {
    v = v * 32767.0;
  }
  final min = cal.min.toDouble();
  final max = cal.max.toDouble();
  final center = cal.center.toDouble();
  final deadband = cal.deadband.toDouble();

  double norm;
  if (v >= center) {
    final span = (max - center).abs();
    norm = span < 1 ? 0 : (v - center) / span;
  } else {
    final span = (center - min).abs();
    norm = span < 1 ? 0 : (v - center) / span;
  }

  if (deadband > 0 && norm.abs() * 32767 < deadband) {
    norm = 0;
  }

  norm = norm.clamp(-1.0, 1.0);
  if (cal.reversed) norm = -norm;

  final dz = cal.deadzone.clamp(0.0, 0.45);
  if (dz > 0 && norm.abs() < dz) {
    norm = 0;
  } else if (dz > 0) {
    final s = norm.sign;
    norm = s * ((norm.abs() - dz) / (1.0 - dz)).clamp(0.0, 1.0);
  }

  final expo = cal.expo.clamp(0.0, 1.0);
  if (expo > 0) {
    norm = norm * (1.0 - expo) + norm * norm * norm * expo;
  }

  return norm.clamp(-1.0, 1.0);
}

/// 油门轴：signed -1..1 → 0..1 或 center-zero 模式。
double throttleSignedTo01(double signed, {required bool centerZero}) {
  if (centerZero) {
    return ((signed + 1.0) * 0.5).clamp(0.0, 1.0);
  }
  return signed.clamp(0.0, 1.0);
}
