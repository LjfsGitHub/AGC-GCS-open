import 'dart:convert';

import '../../services/storage_service.dart';

/// 物理手柄力反馈/震动用户配置。
class HapticConfig {
  const HapticConfig({
    this.enabled = false,
    this.intensityGain = 0.7,
    this.eventAlertsEnabled = true,
    this.telemetryRumbleEnabled = true,
    this.attitudeSpringEnabled = false,
    this.lowVoltageThresholdV = 11.0,
    this.telemetryDeadband = 1.0,
    this.telemetryMaxMagnitude = 60.0,
    this.telemetrySmoothing = 0.85,
    this.continuousRumbleCap = 0.55,
    this.telemetryTriAxisMapping = true,
    this.optimizeForPlayStation = true,
    this.playstationHapticBoost = 1.35,
    this.attitudeRumbleEnabled = false,
    this.attitudeRumbleBlend = 0.2,
    this.imuFallbackEnabled = false,
    this.rcLossTimeoutSec = 30,
  });

  final bool enabled;
  /// 全局强度 0.0 – 1.0
  final double intensityGain;
  final bool eventAlertsEnabled;
  final bool telemetryRumbleEnabled;
  final bool attitudeSpringEnabled;
  final double lowVoltageThresholdV;
  /// 241 振动低于此值（与振动分析页 0–90 量纲）不输出 rumble
  final double telemetryDeadband;
  final double telemetryMaxMagnitude;
  /// EMA 系数，越大越平滑（0.85–0.95）
  final double telemetrySmoothing;
  final double continuousRumbleCap;
  /// 双马达以上时将 VIBRATION X/Y/Z 分到独立马达（X→左、Y→右、Z→第三马达或叠加）
  final bool telemetryTriAxisMapping;
  /// 识别到 PS 手柄时启用更强震动曲线与增益
  final bool optimizeForPlayStation;
  final double playstationHapticBoost;
  /// roll→左、pitch→右 低权重混合（与 241 互补）
  final bool attitudeRumbleEnabled;
  final double attitudeRumbleBlend;
  /// 241 流中断时 IMU 高通兜底（默认关）
  final bool imuFallbackEnabled;
  final int rcLossTimeoutSec;

  HapticConfig copyWith({
    bool? enabled,
    double? intensityGain,
    bool? eventAlertsEnabled,
    bool? telemetryRumbleEnabled,
    bool? attitudeSpringEnabled,
    double? lowVoltageThresholdV,
    double? telemetryDeadband,
    double? telemetryMaxMagnitude,
    double? telemetrySmoothing,
    double? continuousRumbleCap,
    bool? telemetryTriAxisMapping,
    bool? optimizeForPlayStation,
    double? playstationHapticBoost,
    bool? attitudeRumbleEnabled,
    double? attitudeRumbleBlend,
    bool? imuFallbackEnabled,
    int? rcLossTimeoutSec,
  }) {
    return HapticConfig(
      enabled: enabled ?? this.enabled,
      intensityGain: intensityGain ?? this.intensityGain,
      eventAlertsEnabled: eventAlertsEnabled ?? this.eventAlertsEnabled,
      telemetryRumbleEnabled:
          telemetryRumbleEnabled ?? this.telemetryRumbleEnabled,
      attitudeSpringEnabled: attitudeSpringEnabled ?? this.attitudeSpringEnabled,
      lowVoltageThresholdV: lowVoltageThresholdV ?? this.lowVoltageThresholdV,
      telemetryDeadband: telemetryDeadband ?? this.telemetryDeadband,
      telemetryMaxMagnitude:
          telemetryMaxMagnitude ?? this.telemetryMaxMagnitude,
      telemetrySmoothing: telemetrySmoothing ?? this.telemetrySmoothing,
      continuousRumbleCap: continuousRumbleCap ?? this.continuousRumbleCap,
      telemetryTriAxisMapping:
          telemetryTriAxisMapping ?? this.telemetryTriAxisMapping,
      optimizeForPlayStation:
          optimizeForPlayStation ?? this.optimizeForPlayStation,
      playstationHapticBoost:
          playstationHapticBoost ?? this.playstationHapticBoost,
      attitudeRumbleEnabled:
          attitudeRumbleEnabled ?? this.attitudeRumbleEnabled,
      attitudeRumbleBlend: attitudeRumbleBlend ?? this.attitudeRumbleBlend,
      imuFallbackEnabled: imuFallbackEnabled ?? this.imuFallbackEnabled,
      rcLossTimeoutSec: rcLossTimeoutSec ?? this.rcLossTimeoutSec,
    );
  }

  Map<String, dynamic> toJson() => {
        'configVersion': 3,
        'enabled': enabled,
        'intensityGain': intensityGain,
        'eventAlertsEnabled': eventAlertsEnabled,
        'telemetryRumbleEnabled': telemetryRumbleEnabled,
        'attitudeSpringEnabled': attitudeSpringEnabled,
        'lowVoltageThresholdV': lowVoltageThresholdV,
        'telemetryDeadband': telemetryDeadband,
        'telemetryMaxMagnitude': telemetryMaxMagnitude,
        'telemetrySmoothing': telemetrySmoothing,
        'continuousRumbleCap': continuousRumbleCap,
        'telemetryTriAxisMapping': telemetryTriAxisMapping,
        'optimizeForPlayStation': optimizeForPlayStation,
        'playstationHapticBoost': playstationHapticBoost,
        'attitudeRumbleEnabled': attitudeRumbleEnabled,
        'attitudeRumbleBlend': attitudeRumbleBlend,
        'imuFallbackEnabled': imuFallbackEnabled,
        'rcLossTimeoutSec': rcLossTimeoutSec,
      };

  factory HapticConfig.fromJson(Map<String, dynamic> json) {
    final configVersion = (json['configVersion'] as num?)?.toInt() ?? 1;
    var maxMag =
        (json['telemetryMaxMagnitude'] as num?)?.toDouble() ?? 60.0;
    if (configVersion < 2 && maxMag <= 30.0) {
      maxMag = 60.0;
    }

    var deadband =
        (json['telemetryDeadband'] as num?)?.toDouble() ?? 1.0;
    if (configVersion < 2 && deadband >= 10.0) {
      deadband = 1.0;
    }

    var rumbleCap =
        (json['continuousRumbleCap'] as num?)?.toDouble() ?? 0.55;
    if (configVersion < 2 && rumbleCap <= 0.36) {
      rumbleCap = 0.55;
    }

    return HapticConfig(
      enabled: json['enabled'] as bool? ?? false,
      intensityGain: (json['intensityGain'] as num?)?.toDouble() ?? 0.7,
      eventAlertsEnabled: json['eventAlertsEnabled'] as bool? ?? true,
      telemetryRumbleEnabled: json['telemetryRumbleEnabled'] as bool? ?? true,
      attitudeSpringEnabled: json['attitudeSpringEnabled'] as bool? ?? false,
      lowVoltageThresholdV:
          (json['lowVoltageThresholdV'] as num?)?.toDouble() ?? 11.0,
      telemetryDeadband: deadband,
      telemetryMaxMagnitude: maxMag,
      telemetrySmoothing:
          (json['telemetrySmoothing'] as num?)?.toDouble() ?? 0.85,
      continuousRumbleCap: rumbleCap,
      telemetryTriAxisMapping:
          json['telemetryTriAxisMapping'] as bool? ?? true,
      optimizeForPlayStation:
          json['optimizeForPlayStation'] as bool? ?? true,
      playstationHapticBoost:
          (json['playstationHapticBoost'] as num?)?.toDouble() ?? 1.35,
      attitudeRumbleEnabled:
          json['attitudeRumbleEnabled'] as bool? ?? false,
      attitudeRumbleBlend:
          (json['attitudeRumbleBlend'] as num?)?.toDouble() ?? 0.2,
      imuFallbackEnabled: json['imuFallbackEnabled'] as bool? ?? false,
      rcLossTimeoutSec: (json['rcLossTimeoutSec'] as num?)?.toInt() ?? 30,
    );
  }
}

abstract final class HapticStorageKeys {
  static const config = 'physical_joystick_haptic_config_v1';
}

class HapticConfigStorage {
  HapticConfigStorage({StorageService? storage})
      : _storage = storage ?? StorageService();

  final StorageService _storage;

  Future<void> init() async {
    if (!_storage.isInitialized) {
      await _storage.init();
    }
  }

  HapticConfig load() {
    final raw = _storage.getString(HapticStorageKeys.config);
    if (raw == null || raw.isEmpty) {
      return const HapticConfig();
    }
    try {
      return HapticConfig.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const HapticConfig();
    }
  }

  Future<void> save(HapticConfig config) async {
    await _storage.setString(
      HapticStorageKeys.config,
      jsonEncode(config.toJson()),
    );
  }
}
