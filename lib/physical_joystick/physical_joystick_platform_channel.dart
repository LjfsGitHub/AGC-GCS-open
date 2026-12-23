import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'models/physical_input_device.dart';
import 'physical_joystick_platform.dart';

const _methodChannel = MethodChannel('com.agc.groundcontrol/physical_joystick');
const _eventChannel = EventChannel('com.agc.groundcontrol/physical_joystick_events');

/// MethodChannel 实现的跨平台物理手柄后端。
class PhysicalJoystickPlatformChannel implements PhysicalJoystickPlatform {
  Stream<Map<String, DeviceInputState>>? _pollStream;

  @override
  Future<bool> isSupported() async {
    if (kIsWeb) return false;
    try {
      final v = await _methodChannel.invokeMethod<bool>('isSupported');
      return v ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<List<PhysicalInputDevice>> discoverDevices() async {
    try {
      final raw = await _methodChannel.invokeMethod<List<dynamic>>(
        'discoverDevices',
      );
      if (raw == null) return [];
      return raw
          .whereType<Map>()
          .map((e) => PhysicalInputDevice.fromJson(
                Map<String, dynamic>.from(e),
              ))
          .toList();
    } on MissingPluginException {
      return [];
    }
  }

  @override
  Stream<Map<String, DeviceInputState>> startPolling() {
    _pollStream ??= _eventChannel
        .receiveBroadcastStream()
        .map(_parseStateEvent)
        .handleError((Object _, StackTrace __) {});
    unawaited(_methodChannel.invokeMethod<void>('startPolling'));
    return _pollStream!;
  }

  @override
  Future<void> stopPolling() async {
    try {
      await _methodChannel.invokeMethod<void>('stopPolling');
    } on MissingPluginException {
      // ignore
    }
  }

  static Map<String, DeviceInputState> _parseStateEvent(dynamic event) {
    if (event is! Map) return {};
    final devicesRaw = event['devices'];
    if (devicesRaw is! Map) return {};
    final out = <String, DeviceInputState>{};
    for (final entry in devicesRaw.entries) {
      final id = entry.key.toString();
      if (entry.value is Map) {
        final m = Map<String, dynamic>.from(entry.value as Map);
        m['deviceId'] = id;
        out[id] = DeviceInputState.fromJson(m);
      }
    }
    return out;
  }
}
