import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/screen_context.dart';
import '../../../providers/ai_context_registry_provider.dart';
import '../../../providers/telemetry_provider.dart';
import '../../../services/fc_settings_param_manifest.dart';
import '../../../services/overview_health_evaluator.dart';
import '../../../theme/agc_tokens.dart';
import '../../../utils/app_text.dart';
import '../../../widgets/agc/agc_center_sheet.dart';
import '../../../widgets/agc/agc_health_status_chip.dart';
import '../../../widgets/fc_settings/fc_settings_ui_kit.dart'
    show FcSettingsScrollBody;
import '../../../widgets/flight_control/fc_settings_ui.dart';
import '../../../widgets/flight_control/overview_live_flight_card.dart';
import '../../../firmware/px4/px4_flight_mode_codec.dart';
import 'px4_airframe_labels.dart';
import 'px4_fc_param_helpers.dart';
import 'px4_section_colors.dart';
import 'px4_settings_scaffold.dart';

/// PX4 概况页（独立分支）。
///
/// 视觉与交互严格对齐 ArduPilot 概况页：
/// 1. 顶部系统状态芯片（可点击看详情 / 跳转对应设置页）
/// 2. 实时飞行与告警大卡（HUD + 报警历史）
/// 3. 设备详情子分区网格（飞控 / 机身 / 飞行模式 / 电源 / 安全）
/// 4. 底部保留常用参数快速编辑。
///
/// 所有可视化组件都来自公共 widget 层（与 AP 页面共用组件，不是共用页面文件）。
class Px4OverviewSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;
  final void Function(String screenId)? onNavigateToScreen;

  const Px4OverviewSettings({
    super.key,
    required this.setParameterSync,
    this.onNavigateToScreen,
  });

  @override
  State<Px4OverviewSettings> createState() => _Px4OverviewSettingsState();
}

class _Px4OverviewSettingsState extends State<Px4OverviewSettings> {
  AiContextRegistryProvider? _aiContextRegistry;

  @override
  void initState() {
    super.initState();
    try {
      _aiContextRegistry = context.read<AiContextRegistryProvider>();
    } catch (_) {}
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _aiContextRegistry?.register(
          ownerToken: this,
          builder: _buildAiScreenContext,
        );
      } catch (e) {
        debugPrint('⚠️ [PX4 概况] 注册 AiContextRegistryProvider 失败: $e');
      }
    });
  }

  @override
  void dispose() {
    _aiContextRegistry?.unregister(this);
    super.dispose();
  }

  ScreenContext? _buildAiScreenContext() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final names = FcSettingsParamManifest.forScreen(
      FcSettingsScreenId.overview,
      provider.telemetryData.mavType,
    );
    final related = <String, double>{};
    for (final key in names) {
      final v = parameters[key];
      if (v is num) {
        related[key.toString()] = (v as num).toDouble();
      }
    }
    if (related.isEmpty) return null;
    return ScreenContext(
      type: ScreenType.flightControlOverview,
      name: AppText.ui('Flight Controller设置 - 概况'),
      description: AppText.ui('PX4 飞控概况：机架、传感器、飞行模式、电源、安全'),
      relatedParameters: related,
    );
  }

  int _healthSignature(TelemetryProvider provider) {
    final t = provider.telemetryData;
    return Object.hash(
      provider.isConnected,
      t.prearmOk,
      t.mavType,
      t.autopilotType,
      t.sensorsPresent,
      t.sensorsEnabled,
      t.sensorsHealth,
      t.gpsFixType,
      t.batteryRemaining,
      t.voltageBattery,
      t.rcChannelCount,
      provider.parameters.length,
      provider.parameters['SYS_AUTOSTART'],
      provider.parameters['CAL_GYRO0_ID'],
      provider.parameters['CAL_ACC0_ID'],
      provider.parameters['CAL_MAG0_ID'],
      provider.parameters['BAT1_SOURCE'],
      provider.parameters['COM_FLTMODE1'],
    );
  }

  OverviewHealthLabels _healthLabels(AppLocalizations l10n) {
    return OverviewHealthLabels(
      gyro: l10n.gyroscope,
      accelerometer: l10n.accelerometer,
      compass: l10n.compass,
      barometer: l10n.barometer,
      airspeed: l10n.airspeed,
      gps: l10n.gps,
      rc: l10n.receiver,
      battery: l10n.battery,
      motor: l10n.overviewHealthMotor,
      prearm: l10n.overviewHealthPrearm,
      logging: l10n.overviewHealthLogging,
      ahrs: l10n.overviewHealthAhrs,
      geofence: l10n.overviewHealthGeofence,
      obstacle: l10n.overviewHealthObstacle,
      notDetected: l10n.notDetected,
      notEnabled: l10n.notEnabled,
      notReady: l10n.notReady,
      unhealthy: l10n.unhealthy,
      notCalibrated: l10n.notCalibrated,
      ready: l10n.ready,
      gpsNotLocked: l10n.gpsNotLocked,
      gpsLocked: l10n.gpsLocked,
      satellites: l10n.satellites,
      rcNotConnected: l10n.overviewHealthRcNotConnected,
      batteryLow: l10n.overviewHealthBatteryLow,
      loggingNotReady: l10n.overviewHealthLoggingNotReady,
      notConfigured: l10n.overviewHealthNotConfigured,
      referenceOnly: l10n.overviewHealthReferenceOnly,
      calibrateCompass: l10n.overviewHealthCalibrateCompass,
      calibrateAccel: l10n.overviewHealthCalibrateAccel,
      waitGps: l10n.overviewHealthWaitGps,
      checkRc: l10n.overviewHealthCheckRc,
      checkPower: l10n.overviewHealthCheckPower,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, _OverviewSelectorState>(
      selector: (context, provider) {
        final names = FcSettingsParamManifest.forScreen(
          FcSettingsScreenId.overview,
          provider.telemetryData.mavType,
        ).toSet();
        return _OverviewSelectorState(
          paramNames: names,
          isLoading: provider.isLoadingParameters,
          isConnected: provider.isConnected,
          healthSignature: _healthSignature(provider),
        );
      },
      shouldRebuild: (prev, next) {
        if (prev.isLoading != next.isLoading) return true;
        if (prev.isConnected != next.isConnected) return true;
        if (prev.paramNames.length != next.paramNames.length) return true;
        if (!prev.paramNames.containsAll(next.paramNames) ||
            !next.paramNames.containsAll(prev.paramNames)) {
          return true;
        }
        if (prev.healthSignature != next.healthSignature) return true;
        return false;
      },
      builder: (context, state, child) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final overviewParameters = <String, dynamic>{};
        for (final name in state.paramNames) {
          final v = provider.parameters[name];
          if (v != null) overviewParameters[name] = v;
        }
        final telemetry = provider.telemetryData;
        final isConnected = provider.isConnected;

        return Px4SettingsScaffold(
          screenId: FcSettingsScreenId.overview,
          isReady: px4CoreParamsReady,
          build: (context, params, mavType) {
            return FcSettingsScrollBody(
              children: [
                // 系统状态芯片
                _buildSystemStatusSection(
                  context,
                  provider: provider,
                  parameters: params,
                ),
                const SizedBox(height: AgcSpacing.md),

                // 实时飞行与告警
                OverviewLiveFlightCard(
                  frameBuilder: () => OverviewFlightFrame.fromProvider(provider),
                  alertService: provider.alertService,
                ),
                const SizedBox(height: AgcSpacing.md),

                // 设备详情子分区
                _buildDeviceDetailsSection(
                  context,
                  parameters: params,
                  telemetry: telemetry,
                  isConnected: isConnected,
                  mavType: mavType,
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildSystemStatusSection(
    BuildContext context, {
    required TelemetryProvider provider,
    required Map<String, dynamic> parameters,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final report = OverviewHealthEvaluator.evaluate(
      telemetry: provider.telemetryData,
      parameters: parameters,
      isConnected: provider.isConnected,
      labels: _healthLabels(l10n),
    );

    return FcSettingsSectionCard(
      title: l10n.overviewSystemStatus,
      icon: Icons.sensors,
      showTitle: true,
      margin: EdgeInsets.zero,
      titleTrailing: Flexible(
        child: Align(
          alignment: Alignment.centerRight,
          child: _buildPrearmTitleTrailing(context, report),
        ),
      ),
      children: [
        AgcHealthStatusLegend(
          okLabel: l10n.overviewHealthOk,
          faultLabel: l10n.overviewHealthFault,
          disabledLabel: l10n.overviewHealthDisabled,
        ),
        const SizedBox(height: AgcSpacing.md),
        Wrap(
          spacing: AgcSpacing.sm,
          runSpacing: AgcSpacing.sm,
          children: report.items
              .where((item) => item.id != 'prearm')
              .map((item) {
            return AgcHealthStatusChip(
              item: item,
              onTap: () => _showHealthDetailSheet(context, item),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildPrearmTitleTrailing(
    BuildContext context,
    OverviewHealthReport report,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final ok = report.prearmOk;
    final color = ok ? AgcStatus.success : AgcStatus.danger;
    final faults = report.faultItems.where((e) => e.id != 'prearm').toList();
    String? subtitle;
    if (!ok && faults.isNotEmpty) {
      final names = faults.take(3).map((e) => e.label).join('、');
      subtitle = faults.length > 3
          ? '$names ${l10n.overviewHealthAndMore(faults.length - 3)}'
          : names;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_circle_outline : Icons.error_outline,
            color: color,
            size: 16,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ok ? l10n.overviewPrearmBannerOk : l10n.overviewPrearmBannerFail,
                  style: TextStyle(
                    color: color,
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: AgcType.micro,
                      height: 1.2,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showHealthDetailSheet(BuildContext context, OverviewHealthItem item) {
    if (item.level == OverviewHealthLevel.ok &&
        (item.detail == null || item.detail!.isEmpty)) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    showAgcCenterSheet<void>(
      context: context,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                item.label,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
              if (item.detail != null) ...[
                const SizedBox(height: 8),
                Text(
                  item.detail!,
                  style: TextStyle(
                    fontSize: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (item.suggestion != null) ...[
                const SizedBox(height: 8),
                Text(
                  item.suggestion!,
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              if (item.relatedScreen != null &&
                  widget.onNavigateToScreen != null) ...[
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onNavigateToScreen!(item.relatedScreen!);
                  },
                  child: Text(l10n.overviewHealthGoToSettings),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildDeviceDetailsSection(
    BuildContext context, {
    required Map<String, dynamic> parameters,
    required dynamic telemetry,
    required bool isConnected,
    required int mavType,
  }) {
    final l10n = AppLocalizations.of(context)!;

    final sections = <Widget>[
      _buildFlightControllerSection(context, telemetry),
      _buildAirframeSection(context, parameters, mavType),
      _buildFlightModeSection(context, parameters),
      _buildPowerSection(context, parameters),
      _buildSafetySection(context, parameters, mavType),
    ];

    return FcSettingsSectionCard(
      title: l10n.overviewDeviceDetails,
      icon: Icons.dashboard_customize_outlined,
      showTitle: true,
      margin: EdgeInsets.zero,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final portrait =
                MediaQuery.orientationOf(context) == Orientation.portrait;
            final twoCol = !portrait && constraints.maxWidth >= 560;

            if (!twoCol) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < sections.length; i++) ...[
                    if (i > 0) const SizedBox(height: AgcSpacing.md),
                    sections[i],
                  ],
                ],
              );
            }

            final rows = <Widget>[];
            for (var i = 0; i < sections.length; i += 2) {
              if (i > 0) rows.add(const SizedBox(height: AgcSpacing.md));
              rows.add(
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: sections[i]),
                      const SizedBox(width: AgcSpacing.md),
                      Expanded(
                        child: i + 1 < sections.length
                            ? sections[i + 1]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            );
          },
        ),
      ],
    );
  }

  Widget _buildFlightControllerSection(BuildContext context, dynamic telemetry) {
    final name = (telemetry?.flightControllerName as String?)?.trim();
    final id = (telemetry?.flightControllerId as String?)?.trim();
    var firmware = (telemetry?.firmwareDisplay as String?)?.trim();
    if (firmware == null || firmware.isEmpty) {
      final n = (telemetry?.firmwareName as String?)?.trim() ?? 'PX4';
      final v = (telemetry?.firmwareVersion as String?)?.trim();
      firmware = v != null && v.isNotEmpty ? '$n $v' : n;
    }

    return FcSettingsOverviewSection(
      title: AppText.tr('飞控', 'Flight Controller'),
      icon: Icons.memory,
      accent: Px4SectionColors.sensor,
      status: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FcSettingsOverviewItem(
            label: AppText.tr('飞控名称', 'Flight Controller Name'),
            value: name?.isNotEmpty == true ? name! : AppText.tr('未知', 'Unknown'),
          ),
          if (id != null && id.isNotEmpty)
            FcSettingsOverviewItem(
              label: AppText.tr('飞控ID', 'Flight Controller ID'),
              value: id,
              maxLines: 3,
            ),
          FcSettingsOverviewItem(
            label: AppText.tr('固件版本', 'Firmware Version'),
            value: firmware,
          ),
        ],
      ),
    );
  }

  Widget _buildAirframeSection(
    BuildContext context,
    Map<String, dynamic> parameters,
    int mavType,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final autostart = px4ParamInt(parameters, 'SYS_AUTOSTART');
    final ok = autostart != null && autostart > 0;

    final (typeText, typeIcon) = switch (mavType) {
      1 => (AppText.tr('固定翼', 'Fixed wing'), Icons.airplanemode_active),
      2 => (AppText.tr('多旋翼', 'Multirotor'), Icons.flight),
      10 => (AppText.tr('地面车', 'Ground rover'), Icons.directions_car),
      11 => (AppText.tr('船', 'Boat'), Icons.directions_boat),
      13 => (AppText.tr('六旋翼', 'Hexarotor'), Icons.flight),
      14 => (AppText.tr('八旋翼', 'Octorotor'), Icons.flight),
      19 || 20 || 21 || 22 => (AppText.tr('垂直起降', 'VTOL'), Icons.flight_takeoff),
      _ => (AppText.tr('其他', 'Other'), Icons.help_outline),
    };

    return FcSettingsOverviewSection(
      title: l10n.frame,
      icon: Icons.directions_car,
      accent: Px4SectionColors.flight,
      status: ok,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(typeIcon, size: 20, color: Px4SectionColors.flight),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  typeText,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: AgcType.body,
                    fontWeight: AgcType.semibold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FcSettingsOverviewItem(
            label: AppText.tr('机架 (SYS_AUTOSTART)', 'Airframe (SYS_AUTOSTART)'),
            value: ok
                ? px4AirframeLabel(l10n, autostart)
                : l10n.notSet,
            isReady: ok,
          ),
          FcSettingsOverviewItem(
            label: AppText.tr('安装方向', 'Rotation'),
            value: '${px4ParamInt(parameters, 'SENS_BOARD_ROT') ?? 0}°',
          ),
        ],
      ),
    );
  }

  Widget _buildFlightModeSection(
    BuildContext context,
    Map<String, dynamic> parameters,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final items = <Widget>[];
    var anyConfigured = false;

    for (int i = 1; i <= 6; i++) {
      if (!px4HasParam(parameters, 'COM_FLTMODE$i')) continue;
      final v = px4ParamInt(parameters, 'COM_FLTMODE$i') ?? 0;
      if (v != 0) anyConfigured = true;
      final label = v == 0
          ? AppText.tr('未使用', 'Unused')
          : (Px4FlightModeCodec.labelForCustomMode(v) ?? '#$v');
      final active = v != 0;
      final accent = active ? Px4SectionColors.mode : AgcStatus.neutral;

      items.add(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: active ? 0.10 : 0.04),
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: accent.withValues(alpha: active ? 0.30 : 0.15),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$i',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: AgcType.caption - 1,
                  fontWeight: AgcType.semibold,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: active
                      ? Theme.of(context).colorScheme.onSurface
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: AgcType.caption,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return FcSettingsOverviewSection(
      title: l10n.flightMode,
      icon: Icons.flight,
      accent: Px4SectionColors.flight,
      status: anyConfigured,
      child: items.isEmpty
          ? Text(
              AppText.tr('未加载', 'Not loaded'),
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: AgcType.caption,
              ),
            )
          : Wrap(spacing: 5, runSpacing: 5, children: items),
    );
  }

  Widget _buildPowerSection(BuildContext context, Map<String, dynamic> parameters) {
    final l10n = AppLocalizations.of(context)!;
    final cells = px4ParamInt(parameters, 'BAT1_N_CELLS');
    final source = px4ParamInt(parameters, 'BAT1_SOURCE') ?? 0;
    final capacity = px4ParamInt(parameters, 'BAT1_CAPACITY');
    final vDiv = parameters['BAT1_V_DIV'];
    final hasCells = cells != null && cells > 0;

    return FcSettingsOverviewSection(
      title: l10n.power,
      icon: Icons.battery_charging_full,
      accent: AgcStatus.warning,
      status: source > 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasCells ? Icons.battery_full : Icons.battery_unknown_outlined,
                size: 20,
                color: hasCells ? AgcStatus.warning : AgcStatus.neutral,
              ),
              const SizedBox(width: 6),
              Text(
                hasCells ? '${cells}S' : l10n.notSet,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: AgcType.body,
                  fontWeight: AgcType.semibold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FcSettingsOverviewItem(
            label: l10n.battery1Monitor,
            value: source > 0
                ? AppText.tr('已启用 (来源 $source)', 'Enabled (source $source)')
                : l10n.disabled,
          ),
          if (capacity != null && capacity > 0)
            FcSettingsOverviewItem(
              label: l10n.battery1Capacity,
              value: '$capacity mAh',
            ),
          FcSettingsOverviewItem(
            label: AppText.tr('电压系数', 'V divider'),
            value: vDiv?.toString() ?? '—',
          ),
        ],
      ),
    );
  }

  Widget _buildSafetySection(
    BuildContext context,
    Map<String, dynamic> parameters,
    int mavType,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final armWoGps = px4ParamInt(parameters, 'COM_ARM_WO_GPS');
    final rcLoss = px4ParamInt(parameters, 'NAV_RCL_ACT');
    final lowBat = px4ParamInt(parameters, 'COM_LOW_BAT_ACT');
    final rtlAlt = parameters['RTL_RETURN_ALT'];
    final descendAlt = parameters['RTL_DESCEND_ALT'];

    return FcSettingsOverviewSection(
      title: l10n.safety,
      icon: Icons.security,
      accent: AgcStatus.danger,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FcSettingsOverviewItem(
            label: l10n.armingCheck,
            value: (armWoGps == null || armWoGps == 0)
                ? AppText.tr('需 GPS 解锁', 'GPS required to arm')
                : AppText.tr('允许无 GPS 解锁', 'Arm without GPS allowed'),
          ),
          FcSettingsOverviewItem(
            label: l10n.throttleFailsafe,
            value: (rcLoss != null && rcLoss > 0) ? l10n.enabled : l10n.disabled,
          ),
          if (lowBat != null && lowBat > 0)
            FcSettingsOverviewItem(
              label: l10n.battery1LowFailsafe,
              value: _batteryFailsafeLabel(lowBat, l10n),
            ),
          if (rtlAlt != null)
            FcSettingsOverviewItem(
              label: l10n.rtlMinAltitude,
              value: '${rtlAlt}m',
            ),
          if (descendAlt != null)
            FcSettingsOverviewItem(
              label: AppText.tr('降落高度', 'Descend alt'),
              value: '${descendAlt}m',
            ),
        ],
      ),
    );
  }

  String _batteryFailsafeLabel(int action, AppLocalizations l10n) {
    return switch (action) {
      0 => l10n.none,
      1 => AppText.tr('警告', 'Warning'),
      2 => AppText.tr('返航（RTL）', 'RTL'),
      3 => l10n.land,
      _ => '${l10n.unknown} ($action)',
    };
  }
}

class _OverviewSelectorState {
  final Set<String> paramNames;
  final bool isLoading;
  final bool isConnected;
  final int healthSignature;

  _OverviewSelectorState({
    required this.paramNames,
    required this.isLoading,
    required this.isConnected,
    required this.healthSignature,
  });
}

