import 'models/axis_button_mapping.dart';

/// 比例轴 -1..1 → PWM（默认以 1500 为中位）。
int axisProportionalToPwm(
  double norm, {
  int pwmLow = kPhysicalButtonPwmOffDefault,
  int pwmMid = 1500,
  int pwmHigh = kPhysicalButtonPwmOnDefault,
}) {
  final v = norm.clamp(-1.0, 1.0);
  if (v >= 0) {
    return (pwmMid + v * (pwmHigh - pwmMid)).round().clamp(1000, 2000);
  }
  return (pwmMid + v * (pwmMid - pwmLow)).round().clamp(1000, 2000);
}

/// 三档开关：轴值分区为低/中/高 PWM。
int axisThreePositionToPwm(
  double norm, {
  int pwmLow = kPhysicalButtonPwmOffDefault,
  int pwmMid = 1500,
  int pwmHigh = kPhysicalButtonPwmOnDefault,
  double threshold = 0.33,
}) {
  final v = norm.clamp(-1.0, 1.0);
  if (v < -threshold) return pwmLow.clamp(1000, 2000);
  if (v > threshold) return pwmHigh.clamp(1000, 2000);
  return pwmMid.clamp(1000, 2000);
}

int axisMappingToPwm(double norm, AxisSourceMapping mapping) {
  switch (mapping.rcOutputStyle) {
    case AxisRcOutputStyle.threePosition:
      return axisThreePositionToPwm(
        norm,
        pwmLow: mapping.pwmLow,
        pwmMid: mapping.pwmMid,
        pwmHigh: mapping.pwmHigh,
      );
    case AxisRcOutputStyle.proportional:
      return axisProportionalToPwm(
        norm,
        pwmLow: mapping.pwmLow,
        pwmMid: mapping.pwmMid,
        pwmHigh: mapping.pwmHigh,
      );
  }
}
