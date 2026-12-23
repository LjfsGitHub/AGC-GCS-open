import 'dart:math' as math;

import 'models/axis_button_mapping.dart';
import 'models/axis_calibration.dart';
import 'models/physical_input_device.dart';
import 'models/rc_function.dart';

/// Sony PlayStation 手柄类型。
enum PlayStationProfileKind {
  generic,
  ds4,
  dualsense,
}

/// PlayStation 识别、震动增益与默认映射。
abstract final class PlayStationProfile {
  static const int sonyVendorId = 0x054C;

  static PlayStationProfileKind detect({
    required String name,
    int? vendorId,
    String? controllerProfile,
  }) {
    if (controllerProfile != null && controllerProfile.isNotEmpty) {
      switch (controllerProfile) {
        case 'playstation_dualsense':
          return PlayStationProfileKind.dualsense;
        case 'playstation_ds4':
          return PlayStationProfileKind.ds4;
      }
    }

    final n = name.toLowerCase();
    if (vendorId == sonyVendorId || n.contains('sony')) {
      if (n.contains('dualsense')) return PlayStationProfileKind.dualsense;
      return PlayStationProfileKind.ds4;
    }
    if (n.contains('dualsense')) return PlayStationProfileKind.dualsense;
    if (n.contains('dualshock') ||
        n.contains('ps4') ||
        n.contains('ps5')) {
      return n.contains('dualsense') || n.contains('ps5')
          ? PlayStationProfileKind.dualsense
          : PlayStationProfileKind.ds4;
    }
    // Android 蓝牙 PS 常显示为 "Wireless Controller"
    if (n.contains('wireless controller') && !n.contains('xbox')) {
      return PlayStationProfileKind.ds4;
    }
    return PlayStationProfileKind.generic;
  }

  static PlayStationProfileKind fromDevice(PhysicalInputDevice device) {
    return detect(
      name: device.name,
      vendorId: device.vendorId,
      controllerProfile: device.controllerProfile,
    );
  }

  static bool isPlayStation(PlayStationProfileKind kind) =>
      kind != PlayStationProfileKind.generic;

  static String profileId(PlayStationProfileKind kind) {
    switch (kind) {
      case PlayStationProfileKind.dualsense:
        return 'playstation_dualsense';
      case PlayStationProfileKind.ds4:
        return 'playstation_ds4';
      case PlayStationProfileKind.generic:
        return 'generic';
    }
  }

  /// 相对通用手柄的震动强度倍率（DualSense 马达响应更细腻，略再加强）。
  static double hapticGainMultiplier(
    PlayStationProfileKind kind, {
    required bool optimizeEnabled,
    required double configuredBoost,
  }) {
    return effectiveGain(
      kind,
      optimizeEnabled: optimizeEnabled,
      configuredBoost: configuredBoost,
    );
  }

  /// 统一 PS 增益入口（Dart 层唯一倍率表）。
  static double effectiveGain(
    PlayStationProfileKind kind, {
    required bool optimizeEnabled,
    required double configuredBoost,
  }) {
    if (!optimizeEnabled || !isPlayStation(kind)) return 1.0;
    final boost = configuredBoost.clamp(1.0, 2.0);
    return kind == PlayStationProfileKind.dualsense ? boost * 1.08 : boost;
  }

  /// 低幅感知曲线（原生层不再叠乘 boost，仅做 shaping）。
  static double shapingCurve(double intensity, PlayStationProfileKind kind) {
    final v = intensity.clamp(0.0, 1.0);
    if (v <= 0.001) return 0.0;
    if (!isPlayStation(kind)) return v;
    return (math.sqrt(v) * 0.28 + v * 0.82).clamp(0.0, 1.0);
  }

  /// 遥测 minFeel 按 profile 区分。
  static double minFeelForProfile(PlayStationProfileKind kind) {
    switch (kind) {
      case PlayStationProfileKind.dualsense:
        return 0.05;
      case PlayStationProfileKind.ds4:
        return 0.06;
      case PlayStationProfileKind.generic:
        return 0.07;
    }
  }

  static double applyGain(double value, double gain) =>
      (value * gain).clamp(0.0, 1.0);

  /// PS 标准 Android/PC 轴序：0/1 左杆，2/3 右杆；Mode2 美国手。
  static PhysicalJoystickMappingConfig mode2PresetForDevice(
    PhysicalInputDevice device,
  ) {
    final cal = device.isGamepad
        ? AxisCalibration.gamepadDefault()
        : const AxisCalibration();
    final throttleCal = cal.copyWith(reversed: true);

    AxisSourceMapping axis(int index, {AxisCalibration? calibration}) {
      return AxisSourceMapping(
        deviceId: device.id,
        axisIndex: index,
        calibration: calibration ?? cal,
      );
    }

    final axisMap = <RcFunction, AxisSourceMapping?>{
      RcFunction.yaw: axis(0),
      RcFunction.throttle: axis(1, calibration: throttleCal),
      RcFunction.roll: axis(2),
      RcFunction.pitch: axis(3),
    };

    return PhysicalJoystickMappingConfig.defaults().copyWith(
      txMode: TxStickMode.mode2,
      axisMappings: axisMap,
    );
  }

  static String displayLabel(PlayStationProfileKind kind, {required bool zh}) {
    switch (kind) {
      case PlayStationProfileKind.dualsense:
        return zh ? 'PlayStation DualSense' : 'PlayStation DualSense';
      case PlayStationProfileKind.ds4:
        return zh ? 'PlayStation DS4' : 'PlayStation DS4';
      case PlayStationProfileKind.generic:
        return zh ? '通用手柄' : 'Generic';
    }
  }
}
