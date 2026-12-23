import 'dart:convert';

import '../services/storage_service.dart';
import 'models/axis_button_mapping.dart';
import 'models/physical_input_device.dart';

abstract final class PhysicalJoystickStorageKeys {
  static const enabled = 'physical_joystick_enabled';
  static const directControl = 'physical_joystick_direct_control';
  static const mapping = 'physical_joystick_mapping_v1';
  static const devices = 'physical_joystick_devices_v1';
  static const autoDiscover = 'physical_joystick_auto_discover';
}

class PhysicalJoystickMappingStorage {
  PhysicalJoystickMappingStorage({StorageService? storage})
      : _storage = storage ?? StorageService();

  final StorageService _storage;

  Future<void> init() async {
    if (!_storage.isInitialized) {
      await _storage.init();
    }
  }

  bool get enabled => _storage.getPhysicalJoystickEnabled();

  Future<void> setEnabled(bool value) =>
      _storage.setPhysicalJoystickEnabled(value);

  bool get directControl =>
      _storage.getBool(PhysicalJoystickStorageKeys.directControl, false);

  Future<void> setDirectControl(bool value) =>
      _storage.setBool(PhysicalJoystickStorageKeys.directControl, value);

  PhysicalJoystickMappingConfig loadMapping() {
    final raw = _storage.getString(PhysicalJoystickStorageKeys.mapping);
    if (raw == null || raw.isEmpty) {
      return PhysicalJoystickMappingConfig.defaults();
    }
    try {
      return PhysicalJoystickMappingConfig.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return PhysicalJoystickMappingConfig.defaults();
    }
  }

  Future<void> saveMapping(PhysicalJoystickMappingConfig config) async {
    await _storage.setString(
      PhysicalJoystickStorageKeys.mapping,
      jsonEncode(config.toJson()),
    );
  }

  List<PhysicalInputDevice> loadEnabledDevices() {
    final raw = _storage.getString(PhysicalJoystickStorageKeys.devices);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(PhysicalInputDevice.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveEnabledDevices(List<PhysicalInputDevice> devices) async {
    await _storage.setString(
      PhysicalJoystickStorageKeys.devices,
      jsonEncode(devices.map((e) => e.toJson()).toList()),
    );
  }
}
