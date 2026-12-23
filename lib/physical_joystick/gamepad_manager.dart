import 'dart:async';

import 'models/physical_input_device.dart';
import 'physical_joystick_platform.dart';
import 'physical_joystick_platform_io.dart'
    if (dart.library.html) 'physical_joystick_platform_stub.dart';

/// 设备发现与热插拔通知。
class GamepadManager {
  GamepadManager({PhysicalJoystickPlatform? platform})
      : _platform = platform ?? createPhysicalJoystickPlatform();

  final PhysicalJoystickPlatform _platform;
  final _devicesController = StreamController<List<PhysicalInputDevice>>.broadcast();

  List<PhysicalInputDevice> _devices = [];
  Timer? _discoverTimer;

  Stream<List<PhysicalInputDevice>> get devicesStream =>
      _devicesController.stream;

  List<PhysicalInputDevice> get devices => List.unmodifiable(_devices);

  PhysicalJoystickPlatform get platform => _platform;

  Future<bool> isSupported() => _platform.isSupported();

  Future<void> startAutoDiscover({Duration interval = const Duration(seconds: 2)}) async {
    await refreshDevices();
    _discoverTimer?.cancel();
    _discoverTimer = Timer.periodic(interval, (_) => refreshDevices());
  }

  void stopAutoDiscover() {
    _discoverTimer?.cancel();
    _discoverTimer = null;
  }

  Future<List<PhysicalInputDevice>> refreshDevices() async {
    final list = await _platform.discoverDevices();
    if (!_listChanged(_devices, list)) {
      return _devices;
    }
    _devices = list;
    if (!_devicesController.isClosed) {
      _devicesController.add(_devices);
    }
    return _devices;
  }

  bool _listChanged(List<PhysicalInputDevice> a, List<PhysicalInputDevice> b) {
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].name != b[i].name ||
          a[i].axisCount != b[i].axisCount ||
          a[i].buttonCount != b[i].buttonCount) {
        return true;
      }
    }
    return false;
  }

  void dispose() {
    stopAutoDiscover();
    _devicesController.close();
  }
}
