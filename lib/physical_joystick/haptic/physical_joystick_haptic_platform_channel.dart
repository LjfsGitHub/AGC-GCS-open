import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'haptic_capabilities.dart';
import 'haptic_effect.dart';
import 'physical_joystick_haptic_platform.dart';

const _methodChannel = MethodChannel('com.agc.groundcontrol/physical_joystick_haptic');

/// MethodChannel 实现的力反馈/震动输出后端。
class PhysicalJoystickHapticPlatformChannel
    implements PhysicalJoystickHapticPlatform {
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
  Future<HapticCapabilities> queryCapabilities(String deviceId) async {
    try {
      final raw = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
        'queryCapabilities',
        {'deviceId': deviceId},
      );
      if (raw == null) return const HapticCapabilities.none();
      return HapticCapabilities.fromJson(Map<String, dynamic>.from(raw));
    } on MissingPluginException {
      return const HapticCapabilities.none();
    }
  }

  @override
  Future<void> playRumble({
    required String deviceId,
    required double left,
    required double right,
    required int durationMs,
    HapticPatternKind? pattern,
  }) async {
    try {
      await _methodChannel.invokeMethod<void>('playRumble', {
        'deviceId': deviceId,
        'left': left.clamp(0.0, 1.0),
        'right': right.clamp(0.0, 1.0),
        'durationMs': durationMs,
        if (pattern != null) 'pattern': pattern.name,
      });
    } on MissingPluginException {
      // ignore
    }
  }

  @override
  Future<void> setContinuousRumble({
    required String deviceId,
    required double left,
    required double right,
    double? axisX,
    double? axisY,
    double? axisZ,
    bool triAxis = false,
  }) async {
    try {
      await _methodChannel.invokeMethod<void>('setContinuousRumble', {
        'deviceId': deviceId,
        'left': left.clamp(0.0, 1.0),
        'right': right.clamp(0.0, 1.0),
        if (axisX != null) 'axisX': axisX.clamp(0.0, 1.0),
        if (axisY != null) 'axisY': axisY.clamp(0.0, 1.0),
        if (axisZ != null) 'axisZ': axisZ.clamp(0.0, 1.0),
        'triAxis': triAxis,
      });
    } on MissingPluginException {
      // ignore
    }
  }

  @override
  Future<void> setForceEffect({
    required String deviceId,
    required ForceEffectType type,
    required double magnitude,
    double directionX = 0,
    double directionY = 0,
  }) async {
    try {
      await _methodChannel.invokeMethod<void>('setForceEffect', {
        'deviceId': deviceId,
        'type': type.name,
        'magnitude': magnitude,
        'directionX': directionX,
        'directionY': directionY,
      });
    } on MissingPluginException {
      // ignore
    }
  }

  @override
  Future<void> stopAll(String deviceId) async {
    try {
      await _methodChannel.invokeMethod<void>('stopAll', {
        'deviceId': deviceId,
      });
    } on MissingPluginException {
      // ignore
    }
  }

  @override
  Future<void> stopAllDevices() async {
    try {
      await _methodChannel.invokeMethod<void>('stopAllDevices');
    } on MissingPluginException {
      // ignore
    }
  }
}
