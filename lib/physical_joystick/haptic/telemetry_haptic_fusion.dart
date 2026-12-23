import 'dart:math' as math;

import '../../models/telemetry_data.dart';
import '../../providers/vibration_provider.dart';
import 'haptic_config.dart';
import 'haptic_effect.dart';

/// 241 主路径 + ATTITUDE 方向增强 + IMU fallback 融合。
class TelemetryHapticFusion {
  double _imuHpX = 0;
  double _imuHpY = 0;
  double _imuHpZ = 0;
  double _imuPrevX = 0;
  double _imuPrevY = 0;
  double _imuPrevZ = 0;
  bool _imuInitialized = false;

  void reset() {
    _imuHpX = 0;
    _imuHpY = 0;
    _imuHpZ = 0;
    _imuPrevX = 0;
    _imuPrevY = 0;
    _imuPrevZ = 0;
    _imuInitialized = false;
  }

  HapticContinuousRequest fuse({
    required HapticContinuousRequest base,
    required HapticConfig config,
    required TelemetryData telemetry,
    required VibrationProvider vibration,
  }) {
    var left = base.left;
    var right = base.right;
    var axisX = base.axisX ?? base.left;
    var axisY = base.axisY ?? base.right;
    var axisZ = base.axisZ ?? 0.0;
    final cap = config.continuousRumbleCap;

    if (config.attitudeRumbleEnabled) {
      final blend = config.attitudeRumbleBlend.clamp(0.0, 0.35);
      final roll = telemetry.roll.abs().clamp(0.0, 1.0);
      final pitch = telemetry.pitch.abs().clamp(0.0, 1.0);
      final yawRate = (telemetry.yawSpeed.abs() / 3.0).clamp(0.0, 0.5);
      left = (left + roll * blend * cap).clamp(0.0, cap);
      right = (right + pitch * blend * cap).clamp(0.0, cap);
      if (base.triAxis) {
        axisZ = (axisZ + yawRate * blend * cap).clamp(0.0, cap);
      }
    }

    if (config.imuFallbackEnabled && _shouldUseImuFallback(vibration)) {
      final imu = _ingestImuHighPass(telemetry);
      final fallbackCap = cap * 0.5;
      left = math.max(left, imu.$1 * fallbackCap);
      right = math.max(right, imu.$2 * fallbackCap);
      if (base.triAxis) {
        axisZ = math.max(axisZ, imu.$3 * fallbackCap);
      }
    }

    if (base.triAxis) {
      return HapticContinuousRequest(
        left: left,
        right: right,
        axisX: axisX,
        axisY: axisY,
        axisZ: axisZ,
        triAxis: true,
      );
    }
    return HapticContinuousRequest(left: left, right: right);
  }

  bool _shouldUseImuFallback(VibrationProvider vibration) {
    if (!vibration.hasData) return true;
    final at = vibration.lastUpdateAt;
    if (at == null) return true;
    return DateTime.now().difference(at) > const Duration(seconds: 2);
  }

  (double, double, double) _ingestImuHighPass(TelemetryData telemetry) {
    const alpha = 0.92;
    const scale = 0.08;
    final ax = telemetry.imuXacc;
    final ay = telemetry.imuYacc;
    final az = (telemetry.imuZacc - 9.81).abs();

    if (!_imuInitialized) {
      _imuPrevX = ax;
      _imuPrevY = ay;
      _imuPrevZ = az;
      _imuInitialized = true;
      return (0, 0, 0);
    }

    final dx = (ax - _imuPrevX).abs();
    final dy = (ay - _imuPrevY).abs();
    final dz = (az - _imuPrevZ).abs();
    _imuPrevX = ax;
    _imuPrevY = ay;
    _imuPrevZ = az;

    _imuHpX = _imuHpX * alpha + dx * (1 - alpha);
    _imuHpY = _imuHpY * alpha + dy * (1 - alpha);
    _imuHpZ = _imuHpZ * alpha + dz * (1 - alpha);

    return (
      (_imuHpX * scale).clamp(0.0, 1.0),
      (_imuHpY * scale).clamp(0.0, 1.0),
      (_imuHpZ * scale).clamp(0.0, 1.0),
    );
  }
}
