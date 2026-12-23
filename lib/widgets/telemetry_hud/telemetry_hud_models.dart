import 'package:flutter/material.dart';

/// 侧栏展示的飞行统计（由 GroundStation 根据轨迹等计算后传入）。
class TelemetryHudFlightStats {
  const TelemetryHudFlightStats({
    this.totalDistanceKm = 0,
    this.totalFlightSeconds = 0,
    this.maxAltitudeM = 0,
    this.maxSpeedMs = 0,
    this.remainingDistanceKm,
    this.etaSeconds,
  });

  final double totalDistanceKm;

  /// 本次飞行累计时长（解锁期间，秒）。
  final int totalFlightSeconds;
  final double maxAltitudeM;
  final double maxSpeedMs;
  final double? remainingDistanceKm;

  /// 预计到达时间（秒）；为空时不显示该行。
  final int? etaSeconds;
}

/// GroundStation → HUD 回调集合。
class TelemetryHudCallbacks {
  const TelemetryHudCallbacks({
    this.onBack,
    required this.onFlightModeTap,
    required this.onLockTap,
    required this.onSettingsTap,
    this.onLocate,
    this.onFollowToggle,
    this.onMapLayerTap,
    this.onNorthUpTap,
    this.onCameraTap,
    this.onRecordTap,
    this.onMoreTap,
  });

  final VoidCallback? onBack;
  final VoidCallback onFlightModeTap;
  final VoidCallback onLockTap;
  final VoidCallback onSettingsTap;
  final VoidCallback? onLocate;
  final VoidCallback? onFollowToggle;
  final VoidCallback? onMapLayerTap;
  final VoidCallback? onNorthUpTap;
  final VoidCallback? onCameraTap;
  final VoidCallback? onRecordTap;
  final VoidCallback? onMoreTap;
}
