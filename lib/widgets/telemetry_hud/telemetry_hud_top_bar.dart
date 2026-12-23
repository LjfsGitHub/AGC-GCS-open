import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../../models/telemetry_data.dart';
import '../../providers/telemetry_provider.dart';
import '../../providers/telemetry_speed_unit_provider.dart';
import '../../config/app_theme.dart';
import '../../services/guided_move_service.dart';
import '../../models/mission_item.dart';
import '../../utils/mavlink_mission_command_catalog.dart';
import '../../utils/mission_current_display.dart';
import '../alert_history_button.dart';
import '../flight_mode_dialog.dart';
import '../frosted_glass.dart';
import 'telemetry_hud_theme.dart';
import 'telemetry_hud_top_bar_config.dart';
import '../telemetry_vehicle_selector.dart';
import '../../theme/agc_tokens.dart';

String telemetryHudGpsFixLabel(TelemetryData t) {
  if (t.gpsFixType >= 6) return 'RTK FIX';
  if (t.gpsFixType == 5) return 'RTK';
  if (t.gpsFixType == 4) return 'DGPS';
  if (t.gpsFixType == 3) return '3D';
  if (t.gpsFixType == 2) return '2D';
  return 'NO FIX';
}

int telemetryHudSignalBars(int qualityPercent) {
  if (qualityPercent >= 85) return 4;
  if (qualityPercent >= 65) return 3;
  if (qualityPercent >= 40) return 2;
  if (qualityPercent > 0) return 1;
  return 0;
}

/// RC 遥控信号：优先 CRSF LQ，否则 MAVLink RSSI（0–255）转百分比。
int telemetryHudRcQuality(TelemetryData t) {
  return t.lq > 0 ? t.lq : (t.rssi > 0 ? (t.rssi * 100 ~/ 255) : 0);
}

/// 图传信号：仅图传 RSSI；无图传时不回退到 MAVLink 链路质量。
int telemetryHudVideoQuality(TelemetryData t) => t.videoRssi.clamp(0, 100);

/// 图传 HUD 主文案；无 RSSI 时显示 `--` 避免空白条。
String telemetryHudVideoQualityLabel(TelemetryData t) {
  final q = telemetryHudVideoQuality(t);
  return q > 0 ? '$q%' : '--';
}

String telemetryHudFormatDistanceM(double meters) {
  if (!meters.isFinite || meters < 0) return '--';
  if (meters >= 1000) return '${(meters / 1000).toStringAsFixed(2)} km';
  if (meters >= 100) return '${meters.round()} m';
  return '${meters.toStringAsFixed(1)} m';
}

/// 下一航点距离：优先 NAV_CONTROLLER_OUTPUT；无效时用当前位置到大圆距离回退。
String telemetryHudNextWaypointDistanceLabel(TelemetryProvider provider) {
  final t = provider.telemetryData;
  if (t.navWpDist > 0.5) {
    return telemetryHudFormatDistanceM(t.navWpDist);
  }
  final fallbackM = _telemetryHudGeographicWpDistanceM(provider);
  if (fallbackM != null && fallbackM > 0.5) {
    return telemetryHudFormatDistanceM(fallbackM);
  }
  if (t.missionCurrent <= 0 && t.missionCount <= 1) return '--';
  if (t.navWpDist == 0) return '--';
  return telemetryHudFormatDistanceM(t.navWpDist);
}

double? _telemetryHudGeographicWpDistanceM(TelemetryProvider provider) {
  final t = provider.telemetryData;
  if (t.latitude.abs() < 1.0 && t.longitude.abs() < 1.0) return null;
  final mission = provider.missionFromFc;
  if (mission == null || mission.items.isEmpty) return null;

  MissionItem? target;
  for (final it in mission.items) {
    if (it.seq < t.missionCurrent) continue;
    if (it.x == 0 && it.y == 0) continue;
    if (!MavlinkMissionCommandCatalog.isNavFlyToCommand(it.command) &&
        it.command != 189) {
      continue;
    }
    target = it;
    break;
  }
  if (target == null) {
    for (final it in mission.items) {
      if (it.seq == 0 || (it.x == 0 && it.y == 0)) continue;
      if (!MavlinkMissionCommandCatalog.isNavFlyToCommand(it.command)) {
        continue;
      }
      target = it;
      break;
    }
  }
  if (target == null) return null;
  return GuidedMoveService.distanceMeters(
    t.latitude,
    t.longitude,
    target.latitude,
    target.longitude,
  );
}

(double, double)? telemetryHudHomeLatLon(TelemetryProvider p) {
  final mission = p.missionPlanningHome;
  final mLat = mission.$1;
  final mLon = mission.$2;
  if (mLat != null && mLon != null && (mLat != 0.0 || mLon != 0.0)) {
    return (mLat, mLon);
  }
  final tel = p.lastTelemetryHomePosition;
  if (tel != null) return (tel.lat, tel.lon);
  final t = p.telemetryData;
  if (t.homeLatitude != 0.0 || t.homeLongitude != 0.0) {
    return (t.homeLatitude, t.homeLongitude);
  }
  return null;
}

String _telemetryHudChipDigest(
  TelemetryHudMetric m,
  TelemetryProvider p,
  SpeedUnit speedUnit,
  int batteryS,
) {
  final t = p.telemetryData;
  switch (m) {
    case TelemetryHudMetric.mode:
      return '${t.flightMode}|${t.mavType}';
    case TelemetryHudMetric.battery:
    case TelemetryHudMetric.voltage:
      final soc = BatterySHelper.displayRemainingPercent(
        totalVolts: t.voltage,
        selectedS: batteryS,
        fcRemaining: t.batteryRemaining,
      );
      return '${(t.voltage * 10).round()}|${batteryS}|$soc';
    case TelemetryHudMetric.gps:
      return '${t.satellitesVisible}|${t.gpsFixType}';
    case TelemetryHudMetric.altitudeRel:
    case TelemetryHudMetric.altitudeAbs:
      return '${(t.relativeAltitudeM * 10).round()}|${(t.altitudeM * 10).round()}';
    case TelemetryHudMetric.groundSpeed:
      return '${(t.displayGroundSpeedMs * 10).round()}|${speedUnit.index}';
    case TelemetryHudMetric.airSpeed:
      return '${(t.displayAirSpeedMs * 10).round()}|${speedUnit.index}';
    case TelemetryHudMetric.heading:
      return '${(t.heading / 100).round()}';
    case TelemetryHudMetric.current:
      return '${(t.current * 10).round()}';
    case TelemetryHudMetric.throttle:
      return '${t.throttle}';
    case TelemetryHudMetric.verticalSpeed:
      return '${(t.vz * 10).round()}';
    case TelemetryHudMetric.homeDistance:
      final home = telemetryHudHomeLatLon(p);
      return '${home?.$1}|${home?.$2}|${t.latitude}|${t.longitude}';
    case TelemetryHudMetric.waypoint:
      return '${t.missionCurrent}|${(t.navWpDist * 10).round()}';
    case TelemetryHudMetric.gpsHdop:
      return '${(t.gpsEph * 10).round()}';
    case TelemetryHudMetric.consumedMah:
      return '${t.currentConsumedMah}';
    case TelemetryHudMetric.pitch:
      return '${(t.pitch * 100).round()}';
    case TelemetryHudMetric.roll:
      return '${(t.roll * 100).round()}';
    case TelemetryHudMetric.rangefinder:
      return '${(t.distanceSensorDistance * 10).round()}';
    case TelemetryHudMetric.xtrack:
      return '${(t.navXtrackError * 10).round()}';
    case TelemetryHudMetric.cpuLoad:
      return '${t.load}';
  }
}

/// 高保真遥测顶栏（手机 / 桌面共用）。
class TelemetryHudTopBar extends StatelessWidget {
  const TelemetryHudTopBar({
    super.key,
    this.showBack = false,
    required this.onBack,
    required this.onFlightModeTap,
    required this.onLockTap,
    required this.onAlertHistoryTap,
    required this.onSettingsTap,
    this.alertHistoryExpanded = false,
    this.lockButtonKey,
    this.topBarKey,
    this.useRelativeAltitude = true,
  });

  final bool showBack;
  final VoidCallback onBack;
  final VoidCallback onFlightModeTap;
  final VoidCallback onLockTap;
  final VoidCallback onAlertHistoryTap;
  final VoidCallback onSettingsTap;
  final bool alertHistoryExpanded;
  final Key? lockButtonKey;
  final Key? topBarKey;

  /// 与遥测设置「高度设置」一致：true=相对起飞点，false=海平面海拔。
  final bool useRelativeAltitude;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    return Material(
      color: Colors.transparent,
      child: FrostedGlassContainer(
        borderRadius: BorderRadius.zero,
        showBorder: true,
        borderColor: TelemetryHudTheme.chipBorder.withValues(alpha: 0.8),
        backgroundColor: FrostedGlassTheme.of(context).buttonBackground,
        child: SizedBox(
          key: topBarKey,
          height: TelemetryHudTheme.topBarHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                AlertHistoryIconButton(
                  hudStyle: true,
                  isExpanded: alertHistoryExpanded,
                  onTap: onAlertHistoryTap,
                ),
                const SizedBox(width: 6),
                if (showBack)
                  _CircleIconButton(
                    icon: Icons.arrow_back,
                    tooltip: loc.back,
                    onTap: onBack,
                  )
                else
                  const SizedBox(width: 0),
                Expanded(
                  child: _HudTopBarReorderStrip(
                    onFlightModeTap: onFlightModeTap,
                    useRelativeAltitude: useRelativeAltitude,
                  ),
                ),
                _HudTopBarTrailingActions(
                  lockButtonKey: lockButtonKey,
                  onLockTap: onLockTap,
                  onSettingsTap: onSettingsTap,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _chipForMetric(
    BuildContext context,
    TelemetryHudMetric m,
    TelemetryData t,
    String modeLabel,
    VoidCallback onFlightModeTap,
    SpeedUnit speedUnit, {
    required bool useRelativeAltitude,
  }) {
    final loc = AppLocalizations.of(context)!;
    final icon = TelemetryHudMetricMeta.icon(m);
    switch (m) {
      case TelemetryHudMetric.mode:
        final rawMode = t.flightMode.trim().toUpperCase();
        return _MetricChip(
          icon: icon,
          primary: modeLabel,
          secondary: rawMode == 'AUTO'
              ? loc.telemetryHudMetricAutoMission
              : loc.telemetryHudMetricModeLabel,
          accent: TelemetryHudTheme.cyan,
          onTap: onFlightModeTap,
        );
      case TelemetryHudMetric.battery:
        // 电池芯片固定显示总电压；单节电压只在右边的电压芯片里按 S 数换算。
        final cfg = context.read<TelemetryHudTopBarConfig>();
        final s = BatterySHelper.resolvedS(t.voltage, cfg.batteryS);
        final soc = BatterySHelper.displayRemainingPercent(
          totalVolts: t.voltage,
          selectedS: cfg.batteryS,
          fcRemaining: t.batteryRemaining,
        );
        return _MetricChip(
          icon: icon,
          primary: '${t.voltage.toStringAsFixed(2)}V',
          secondary: s != null ? '${s}S · $soc%' : '$soc%',
          accent: TelemetryHudTheme.signalGood,
        );
      case TelemetryHudMetric.gps:
        return _MetricChip(
          icon: icon,
          primary: 'GPS ${t.satellitesVisible}',
          secondary: telemetryHudGpsFixLabel(t),
          accent: TelemetryHudTheme.cyan,
        );
      case TelemetryHudMetric.altitudeRel:
        return _MetricChip(
          icon: icon,
          primary:
              '${(useRelativeAltitude ? t.relativeAltitudeM : t.altitudeM).toStringAsFixed(0)} m',
          secondary: useRelativeAltitude ? 'ALT' : 'ASL',
        );
      case TelemetryHudMetric.altitudeAbs:
        return _MetricChip(
          icon: icon,
          primary:
              '${(useRelativeAltitude ? t.altitudeM : t.relativeAltitudeM).toStringAsFixed(0)} m',
          secondary: useRelativeAltitude ? 'ASL' : 'ALT',
        );
      case TelemetryHudMetric.groundSpeed:
        return _MetricChip(
          icon: icon,
          primary: TelemetrySpeedUnitProvider.formatMs(
            t.displayGroundSpeedMs,
            speedUnit,
          ),
          secondary: 'SPD',
        );
      case TelemetryHudMetric.airSpeed:
        return _MetricChip(
          icon: icon,
          primary: TelemetrySpeedUnitProvider.formatMs(
            t.displayAirSpeedMs,
            speedUnit,
          ),
          secondary: 'AIR',
        );
      case TelemetryHudMetric.heading:
        return _MetricChip(
          icon: icon,
          primary: '${(t.heading / 100).round()}°',
          secondary: 'HDG',
          accent: TelemetryHudTheme.cyan,
        );
      case TelemetryHudMetric.voltage:
        final cfg = context.read<TelemetryHudTopBarConfig>();
        final cell = BatterySHelper.cellVoltage(t.voltage, cfg.batteryS);
        if (cell != null) {
          final s = BatterySHelper.resolvedS(t.voltage, cfg.batteryS);
          return _MetricChip(
            icon: icon,
            primary: '${cell.toStringAsFixed(2)} V',
            secondary: s != null ? '${s}S' : 'CELL',
            accent: TelemetryHudTheme.signalGood,
          );
        }
        return _MetricChip(
          icon: icon,
          primary: '${t.voltage.toStringAsFixed(1)} V',
          secondary: 'VOLT',
          accent: TelemetryHudTheme.signalGood,
        );
      case TelemetryHudMetric.current:
        return _MetricChip(
          icon: icon,
          primary: '${t.current.toStringAsFixed(1)} A',
          secondary: 'CURR',
          accent: TelemetryHudTheme.signalGood,
        );
      case TelemetryHudMetric.throttle:
        return _MetricChip(
          icon: icon,
          primary: '${t.throttle}%',
          secondary: 'THR',
        );
      case TelemetryHudMetric.verticalSpeed:
        final vs = t.vz;
        return _MetricChip(
          icon: icon,
          primary: '${vs >= 0 ? '+' : ''}${vs.toStringAsFixed(1)} m/s',
          secondary: 'VS',
        );
      case TelemetryHudMetric.homeDistance:
        final home = telemetryHudHomeLatLon(
          context.read<TelemetryProvider>(),
        );
        String text = '--';
        if (home != null && (t.latitude != 0.0 || t.longitude != 0.0)) {
          text = telemetryHudFormatDistanceM(
            GuidedMoveService.distanceMeters(
              t.latitude,
              t.longitude,
              home.$1,
              home.$2,
            ),
          );
        }
        return _MetricChip(
          icon: icon,
          primary: text,
          secondary: 'HOME',
        );
      case TelemetryHudMetric.waypoint:
        return _MetricChip(
          icon: icon,
          primary: telemetryHudNextWaypointDistanceLabel(
            context.read<TelemetryProvider>(),
          ),
          secondary: MissionCurrentDisplay.hudWaypointLabel(t.missionCurrent),
        );
      case TelemetryHudMetric.gpsHdop:
        return _MetricChip(
          icon: icon,
          primary: t.gpsEph > 0 ? t.gpsEph.toStringAsFixed(1) : '--',
          secondary: 'EPH',
          accent: TelemetryHudTheme.cyan,
        );
      case TelemetryHudMetric.consumedMah:
        final mah = t.currentConsumedMah;
        final used = mah < 0
            ? '--'
            : (mah >= 10000
                ? '${(mah / 1000).toStringAsFixed(1)} Ah'
                : '$mah mAh');
        return _MetricChip(
          icon: icon,
          primary: used,
          secondary: 'USED',
          accent: TelemetryHudTheme.signalGood,
        );
      case TelemetryHudMetric.pitch:
        return _MetricChip(
          icon: icon,
          primary: '${(t.pitch * 180 / math.pi).toStringAsFixed(1)}°',
          secondary: 'PIT',
        );
      case TelemetryHudMetric.roll:
        return _MetricChip(
          icon: icon,
          primary: '${(t.roll * 180 / math.pi).toStringAsFixed(1)}°',
          secondary: 'ROL',
        );
      case TelemetryHudMetric.rangefinder:
        return _MetricChip(
          icon: icon,
          primary: t.distanceSensorDistance > 0
              ? telemetryHudFormatDistanceM(t.distanceSensorDistance)
              : '--',
          secondary: 'AGL',
        );
      case TelemetryHudMetric.xtrack:
        return _MetricChip(
          icon: icon,
          primary: telemetryHudFormatDistanceM(t.navXtrackError.abs()),
          secondary: 'XT',
        );
      case TelemetryHudMetric.cpuLoad:
        return _MetricChip(
          icon: icon,
          primary: '${t.load}%',
          secondary: 'CPU',
        );
    }
}

bool get _hudReorderUsesImmediateDrag {
  return switch (defaultTargetPlatform) {
    TargetPlatform.windows ||
    TargetPlatform.linux ||
    TargetPlatform.macOS =>
      true,
    _ => false,
  };
}

class _HudReorderDragStartListener extends ReorderableDragStartListener {
  const _HudReorderDragStartListener({
    required super.child,
    required super.index,
    this.delay,
    super.key,
  });

  final Duration? delay;

  @override
  MultiDragGestureRecognizer createRecognizer() {
    if (delay == null) {
      return ImmediateMultiDragGestureRecognizer(debugOwner: this);
    }
    return DelayedMultiDragGestureRecognizer(
      delay: delay!,
      debugOwner: this,
    );
  }
}

class _HudTopBarReorderStrip extends StatelessWidget {
  const _HudTopBarReorderStrip({
    required this.onFlightModeTap,
    required this.useRelativeAltitude,
  });

  final VoidCallback onFlightModeTap;
  final bool useRelativeAltitude;

  @override
  Widget build(BuildContext context) {
    context.select<TelemetryHudTopBarConfig, String>((c) => c.hudSignature);
    final config = context.read<TelemetryHudTopBarConfig>();
    final metrics = config.enabledOrdered;
    final immediate = _hudReorderUsesImmediateDrag;
    return ReorderableListView.builder(
      scrollDirection: Axis.horizontal,
      shrinkWrap: true,
      buildDefaultDragHandles: false,
      padding: EdgeInsets.zero,
      physics: immediate
          ? const ClampingScrollPhysics()
          : const BouncingScrollPhysics(),
      onReorder: config.reorderEnabled,
      proxyDecorator: (child, index, animation) {
        return AnimatedBuilder(
          animation: animation,
          builder: (context, _) {
            final t = Curves.easeOut.transform(animation.value);
            return Material(
              color: Colors.transparent,
              elevation: 2 + 6 * t,
              shadowColor: Colors.black26,
              child: Transform.scale(
                scale: 1 + 0.06 * t,
                child: child,
              ),
            );
          },
        );
      },
      itemCount: metrics.length,
      itemBuilder: (context, index) {
        final m = metrics[index];
        return _HudReorderDragStartListener(
          key: ValueKey(m),
          index: index,
          delay: immediate ? null : const Duration(milliseconds: 150),
          child: _HudMetricReorderItem(
            metric: m,
            onFlightModeTap: onFlightModeTap,
            useRelativeAltitude: useRelativeAltitude,
          ),
        );
      },
    );
  }
}

class _HudMetricReorderItem extends StatelessWidget {
  const _HudMetricReorderItem({
    required this.metric,
    required this.onFlightModeTap,
    required this.useRelativeAltitude,
  });

  final TelemetryHudMetric metric;
  final VoidCallback onFlightModeTap;
  final bool useRelativeAltitude;

  @override
  Widget build(BuildContext context) {
    final speedUnit = context.select<TelemetrySpeedUnitProvider, SpeedUnit>(
      (s) => s.unit,
    );
    final batteryS = context.select<TelemetryHudTopBarConfig, int>(
      (c) => c.batteryS,
    );
    return Selector<TelemetryProvider, String>(
      selector: (_, p) =>
          _telemetryHudChipDigest(metric, p, speedUnit, batteryS),
      builder: (context, _, __) {
        final p = context.read<TelemetryProvider>();
        final t = p.telemetryData;
        final modeLabel = FlightModeItem.getDisplayLabelForModeName(
          t.flightMode,
          context,
          mavType: t.mavType,
        );
        return _chipForMetric(
          context,
          metric,
          t,
          modeLabel,
          onFlightModeTap,
          speedUnit,
          useRelativeAltitude: useRelativeAltitude,
        );
      },
    );
  }
}

class _HudTopBarTrailingActions extends StatelessWidget {
  const _HudTopBarTrailingActions({
    required this.lockButtonKey,
    required this.onLockTap,
    required this.onSettingsTap,
  });

  final Key? lockButtonKey;
  final VoidCallback onLockTap;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, String>(
      selector: (_, p) =>
          '${p.isArmedForDisplay ? 1 : 0}|${telemetryHudRcQuality(p.telemetryData)}|${p.activeDisplayVehicleKey}',
      builder: (context, _, __) {
        final p = context.read<TelemetryProvider>();
        final loc = AppLocalizations.of(context)!;
        final isArmed = p.isArmedForDisplay;
        final rcQuality = telemetryHudRcQuality(p.telemetryData);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const TelemetryVehicleSelector(hudStyle: true),
            KeyedSubtree(
              key: lockButtonKey,
              child: _MetricChip(
                icon: isArmed ? Icons.lock_open : Icons.lock,
                primary: isArmed ? loc.armed : loc.disarmed,
                secondary: isArmed ? 'ARM' : 'DISARM',
                accent:
                    isArmed ? Colors.orangeAccent : TelemetryHudTheme.cyan,
                onTap: onLockTap,
              ),
            ),
            const SizedBox(width: 4),
            _SignalBadge(label: 'RC', quality: rcQuality),
            const SizedBox(width: 4),
            _CircleIconButton(
              icon: Icons.settings_outlined,
              tooltip: loc.settings,
              onTap: onSettingsTap,
            ),
          ],
        );
      },
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? '',
      child: Material(
        color: FrostedGlassTheme.of(context).buttonBackground,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 24,
            height: 24,
            child: Icon(icon, color: TelemetryHudTheme.textPrimary, size: 14),
          ),
        ),
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.icon,
    required this.primary,
    required this.secondary,
    this.accent,
    this.onTap,
  });

  final IconData icon;
  final String primary;
  final String secondary;
  final Color? accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = this.accent ?? TelemetryHudTheme.cyan;
    final glass = FrostedGlassTheme.of(context);
    final child = FrostedGlassContainer(
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      showBorder: true,
      borderColor: TelemetryHudTheme.chipBorder.withValues(alpha: 0.8),
      backgroundColor: glass.buttonBackground,
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: accent.withValues(alpha: 0.75)),
            ),
            child: Icon(icon, size: 11, color: accent),
          ),
          const SizedBox(width: 4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                primary,
                style: TextStyle(
                  color: TelemetryHudTheme.textPrimary,
                  fontSize: AgcType.micro,
                  fontWeight: FontWeight.w500,
                  height: 1.0,
                  letterSpacing: 0.05,
                ),
              ),
              Text(
                secondary,
                style: TextStyle(
                  color: TelemetryHudTheme.labelMuted,
                  fontSize: 8,
                  height: 1.0,
                ),
              ),
            ],
          ),
        ],
      ),
    );
    final spaced = Padding(
      padding: const EdgeInsets.only(right: 6),
      child: child,
    );
    if (onTap == null) return spaced;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: spaced,
    );
  }
}

class _SignalBadge extends StatelessWidget {
  const _SignalBadge({required this.label, required this.quality});

  final String label;
  final int quality;

  @override
  Widget build(BuildContext context) {
    final bars = telemetryHudSignalBars(quality);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: TelemetryHudTheme.labelMuted,
            fontSize: 9,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(width: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List.generate(4, (i) {
            final active = i < bars;
            return Container(
              width: 2.5,
              height: 5 + i * 2.4,
              margin: const EdgeInsets.only(left: 2),
              decoration: BoxDecoration(
                color: active
                    ? TelemetryHudTheme.signalGood
                    : TelemetryHudTheme.chipBorder,
                borderRadius: BorderRadius.circular(1),
              ),
            );
          }),
        ),
      ],
    );
  }
}
