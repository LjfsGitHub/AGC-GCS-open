import 'physical_joystick_platform.dart';
import 'models/physical_input_device.dart';

/// Web / 不支持平台 stub。
class PhysicalJoystickPlatformStub implements PhysicalJoystickPlatform {
  @override
  Future<bool> isSupported() async => false;

  @override
  Future<List<PhysicalInputDevice>> discoverDevices() async => [];

  @override
  Stream<Map<String, DeviceInputState>> startPolling() async* {}

  @override
  Future<void> stopPolling() async {}
}

PhysicalJoystickPlatform createPhysicalJoystickPlatform() =>
    PhysicalJoystickPlatformStub();
