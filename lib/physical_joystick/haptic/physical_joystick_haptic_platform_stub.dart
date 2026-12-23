import 'haptic_capabilities.dart';
import 'haptic_effect.dart';
import 'physical_joystick_haptic_platform.dart';

class PhysicalJoystickHapticPlatformStub
    implements PhysicalJoystickHapticPlatform {
  @override
  Future<bool> isSupported() async => false;

  @override
  Future<HapticCapabilities> queryCapabilities(String deviceId) async =>
      const HapticCapabilities.none();

  @override
  Future<void> playRumble({
    required String deviceId,
    required double left,
    required double right,
    required int durationMs,
    HapticPatternKind? pattern,
  }) async {}

  @override
  Future<void> setContinuousRumble({
    required String deviceId,
    required double left,
    required double right,
    double? axisX,
    double? axisY,
    double? axisZ,
    bool triAxis = false,
  }) async {}

  @override
  Future<void> setForceEffect({
    required String deviceId,
    required ForceEffectType type,
    required double magnitude,
    double directionX = 0,
    double directionY = 0,
  }) async {}

  @override
  Future<void> stopAll(String deviceId) async {}

  @override
  Future<void> stopAllDevices() async {}
}

PhysicalJoystickHapticPlatform createPhysicalJoystickHapticPlatform() =>
    PhysicalJoystickHapticPlatformStub();
