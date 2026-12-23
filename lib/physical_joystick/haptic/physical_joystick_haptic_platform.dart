import 'haptic_capabilities.dart';
import 'haptic_effect.dart';

/// 跨平台物理手柄力反馈/震动输出抽象。
abstract class PhysicalJoystickHapticPlatform {
  Future<bool> isSupported();

  Future<HapticCapabilities> queryCapabilities(String deviceId);

  Future<void> playRumble({
    required String deviceId,
    required double left,
    required double right,
    required int durationMs,
    HapticPatternKind? pattern,
  });

  Future<void> setContinuousRumble({
    required String deviceId,
    required double left,
    required double right,
    double? axisX,
    double? axisY,
    double? axisZ,
    bool triAxis = false,
  });

  Future<void> setForceEffect({
    required String deviceId,
    required ForceEffectType type,
    required double magnitude,
    double directionX = 0,
    double directionY = 0,
  });

  Future<void> stopAll(String deviceId);

  Future<void> stopAllDevices();
}
