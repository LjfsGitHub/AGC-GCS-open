import 'dart:async';

import 'models/physical_input_device.dart';

/// 跨平台物理手柄原生 API 抽象。
abstract class PhysicalJoystickPlatform {
  Future<bool> isSupported();

  Future<List<PhysicalInputDevice>> discoverDevices();

  /// 开始轮询；[stateStream] 以 ~25Hz 推送各设备读数。
  Stream<Map<String, DeviceInputState>> startPolling();

  Future<void> stopPolling();
}
