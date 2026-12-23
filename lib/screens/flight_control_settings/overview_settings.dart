import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../widgets/flight_mode_dialog.dart';
import '../../services/parameter_translation_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../widgets/parameter_load_circular_indicator.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../utils/vehicle_type_detector.dart';
import '../../utils/rc_link_health.dart';
import '../../services/overview_health_evaluator.dart';
import '../../services/fc_settings_param_manifest.dart';
import '../../widgets/agc/agc_health_status_chip.dart';
import '../../widgets/agc/agc_center_sheet.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../widgets/flight_control/overview_live_flight_card.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../firmware/apm/ap_arming_check_mask.dart';
import '../../firmware/px4/px4_flight_mode_codec.dart';
import 'px4/px4_airframe_labels.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/app_text.dart';

/// 概览设置状态数据（用于Selector优化性能）
class _OverviewSettingsSelectorState {
  final Set<String> overviewParamNames; // 只保存总览需要的参数名集合，而不是所有参数值
  final bool isLoading;
  final bool isConnected;
  final bool isDtuCloudLink;

  /// 参数加载进度 0~1，与 [TelemetryProvider.parameterLoadProgress] 一致
  final double parameterLoadProgress;

  _OverviewSettingsSelectorState({
    required this.overviewParamNames,
    required this.isLoading,
    required this.isConnected,
    required this.isDtuCloudLink,
    required this.parameterLoadProgress,
  });
}

int _overviewHealthSignature(TelemetryProvider provider) {
  final t = provider.telemetryData;
  final rcLinkOk = RcLinkHealth.isGcsRcLinkOk(t);
  final rcSysHealthy = RcLinkHealth.isRcReceiverHealthy(t);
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
    rcLinkOk,
    rcSysHealthy,
    provider.parameters.length,
  );
}

/// 概览设置Widget
class OverviewSettings extends StatefulWidget {
  final String Function(int deviceId) getCompassDeviceName;
  final void Function(String screenId)? onNavigateToScreen;

  const OverviewSettings({
    super.key,
    required this.getCompassDeviceName,
    this.onNavigateToScreen,
  });

  @override
  State<OverviewSettings> createState() => _OverviewSettingsState();
}

class _OverviewSettingsState extends State<OverviewSettings> {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  String _unknownWithValue(int value) {
    final unknown = AppLocalizations.of(context)!.unknown;
    return _t(zh: '$unknown（$value）', en: '$unknown($value)');
  }

  bool _isPx4Autopilot(dynamic telemetry) =>
      (telemetry?.autopilotType as int? ?? 0) ==
      MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;

  int? _readIntParam(Map<String, dynamic> parameters, String name) {
    try {
      final key = parameters.keys.firstWhere(
        (k) => k.toString().toUpperCase() == name.toUpperCase(),
      );
      final v = parameters[key];
      if (v == null) return null;
      return v is int ? v : (v as num).toInt();
    } catch (_) {
      return null;
    }
  }

  String _normalizeOverviewValue(String value) {
    final text = value.trim();
    if (text.toLowerCase() == 'disabled') {
      return _t(zh: '未启用', en: 'Disabled');
    }
    if (text.toLowerCase() == 'warning') {
      return _t(zh: '警告', en: 'Warning');
    }
    if (text.toUpperCase() == 'RTL') {
      return _t(zh: '返航（RTL）', en: 'RTL');
    }
    final unknown = RegExp(r'^Unknown(?:\s*\((.+)\))?$', caseSensitive: false)
        .firstMatch(text);
    if (unknown != null) {
      final detail = unknown.group(1);
      if (detail != null && detail.isNotEmpty) {
        return _t(zh: '未知（$detail）', en: 'Unknown ($detail)');
      }
      return _t(zh: '未知', en: 'Unknown');
    }
    return value;
  }

  // 概览设置更新节流机制（降低刷新频率）
  Timer? _overviewUpdateTimer;
  Map<String, dynamic>? _pendingParameters;
  bool? _pendingIsLoading;
  bool? _pendingIsConnected;
  static const Duration _overviewUpdateThrottle =
      Duration(milliseconds: 500); // 概览设置500ms更新一次（减少延迟）

  @override
  void initState() {
    super.initState();
    // 该页在部分宿主（如固件页单独复用）里没有注册表，取不到就跳过——
    // 与之前 dispose 里的 try/catch 行为一致，但不影响正常宿主里的注销。
    try {
      _aiContextRegistry = context.read<AiContextRegistryProvider>();
    } catch (_) {}
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [概况] 注册 AiContextRegistryProvider 失败: $e');
      }
    });
  }

  @override
  void dispose() {
    _aiContextRegistry?.unregister(this);
    _overviewUpdateTimer?.cancel();
    super.dispose();
  }

  /// 概况页内容区最顶部：参数加载细线进度条
  Widget _overviewParameterLoadThinLine(
    BuildContext context, {
    required bool visible,
    required bool showDeterminate,
    required double progress,
  }) {
    if (!visible) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final primary = Theme.of(context).colorScheme.primary;
    final track = scheme.outlineVariant.withValues(alpha: 0.22);
    return SizedBox(
      height: 3,
      width: double.infinity,
      child: showDeterminate
          ? LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 3,
              backgroundColor: track,
              color: primary,
            )
          : LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: track,
              color: primary,
            ),
    );
  }

  ScreenContext? _buildAiScreenContext() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final names = _getOverviewParamNames(parameters);
    final related = <String, double>{};
    for (final key in names) {
      final v = parameters[key];
      if (v != null && v is num) {
        related[key.toString()] = v.toDouble();
      }
    }
    if (related.isEmpty) return null;
    return ScreenContext(
      type: ScreenType.flightControlOverview,
      name: AppText.ui('Flight Controller设置 - 概况'),
      description: AppText.ui('Flight Controller概况展示用到的参数（机架、传感器、RC、电源、失控等）'),
      relatedParameters: related,
    );
  }

  /// 节流更新概览设置参数（降低刷新频率）
  void _throttledUpdateOverviewParameters(
      Map<String, dynamic> parameters, bool isLoading, bool isConnected) {
    _pendingParameters = parameters;
    _pendingIsLoading = isLoading;
    _pendingIsConnected = isConnected;

    // 取消之前的定时器
    _overviewUpdateTimer?.cancel();

    // 启动新的定时器，延迟更新
    _overviewUpdateTimer = Timer(_overviewUpdateThrottle, () {
      if (mounted) {
        setState(() {
          // 触发UI更新
        });
      }
    });
  }

  /// 获取总览设置需要的参数名集合
  Set<String> _getOverviewParamNames(Map<String, dynamic> allParameters) {
    final overviewParamNames = <String>{};
    for (final entry in allParameters.entries) {
      final key = entry.key.toString();
      // 总览设置主要使用以下参数：
      // - 机架相关：FRAME_CLASS, FRAME_TYPE
      // - 传感器相关：COMPASS_*, INS_*, ACC_*, BARO_*, GYRO_*, ARSPD_*, CAL_ACC*
      // - RC相关：RC_*
      // - 飞行模式相关：FLTMODE1~6 / FLIGHT_MODE_1~6, MODE_CH
      // - 电源相关：BATT_*, BATT2_*
      // - 安全/失控相关：ARMING_*, FS_*, RTL_*
      if (key.startsWith('FRAME_') ||
          key.startsWith('COMPASS_') ||
          key.startsWith('INS_') ||
          key.startsWith('ACC_') ||
          key.startsWith('BARO_') ||
          key.startsWith('GYRO_') ||
          key.startsWith('ARSPD_') ||
          key.startsWith('CAL_ACC') ||
          key.startsWith('BATT') ||
          key.startsWith('BAT1') ||
          key.startsWith('BAT2') || // AP BATT_* / PX4 BAT1_*
          key.startsWith('ARMING_') ||
          key.startsWith('FS_') ||
          key.startsWith('RTL_') ||
          key.startsWith('RC_') ||
          // ArduPilot: FLTMODE1..FLTMODE6（无下划线）
          key.startsWith('FLTMODE') ||
          // 兼容其它固件/旧命名：FLIGHT_MODE_1..6（有下划线）
          key.startsWith('FLIGHT_MODE_') ||
          key.startsWith('MODE_CH') ||
          key.startsWith('COM_') ||
          key.startsWith('CAL_') ||
          key.startsWith('SYS_') ||
          key.startsWith('CBRK_') ||
          key.startsWith('NAV_') ||
          key.startsWith('GF_') ||
          key.startsWith('EKF2_') ||
          key.startsWith('SENS_')) {
        overviewParamNames.add(entry.key);
      }
    }
    return overviewParamNames;
  }

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, _OverviewSettingsSelectorState>(
      selector: (context, provider) {
        // 使用 manifest 固定清单（4G 无全量缓存时仍可展示/拉参）
        final overviewParamNames = FcSettingsParamManifest.forScreen(
          FcSettingsScreenId.overview,
          provider.telemetryData.mavType,
        ).toSet();
        return _OverviewSettingsSelectorState(
          overviewParamNames: overviewParamNames, // 只保存参数名集合
          isLoading: provider.isLoadingParameters,
          isDtuCloudLink: provider.isDtuCloudLink,
          isConnected: provider.isConnected,
          parameterLoadProgress: provider.parameterLoadProgress,
        );
      },
      shouldRebuild: (prev, next) {
        // 检查参数是否变化
        if (prev.isLoading != next.isLoading) return true;
        if (prev.isConnected != next.isConnected) return true;
        if (prev.isLoading || next.isLoading) {
          final a = (prev.parameterLoadProgress * 100).floor();
          final b = (next.parameterLoadProgress * 100).floor();
          if (a != b) return true;
        }
        // 第一层优化：只检查总览参数名集合是否变化（参数名集合变化时重建，用于显示/隐藏输入框）
        if (prev.overviewParamNames.length != next.overviewParamNames.length)
          return true;
        // 检查参数名集合是否变化（用于显示/隐藏参数输入框）
        if (!prev.overviewParamNames.containsAll(next.overviewParamNames) ||
            !next.overviewParamNames.containsAll(prev.overviewParamNames)) {
          return true;
        }
        // 参数值的变化由内层Selector处理（第二层优化），这里不需要检查
        return false;
      },
      builder: (context, selectorState, child) {
        final scheme = Theme.of(context).colorScheme;
        // 从provider获取参数值
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final overviewParameters = <String, dynamic>{};
        for (final paramName in selectorState.overviewParamNames) {
          final paramValue = provider.parameters[paramName];
          if (paramValue != null) {
            overviewParameters[paramName] = paramValue;
          }
        }

        // 使用节流更新概览参数（降低刷新频率）
        _throttledUpdateOverviewParameters(overviewParameters,
            selectorState.isLoading, selectorState.isConnected);

        // 使用缓存的参数或当前参数
        final parameters = _pendingParameters ?? overviewParameters;
        final isLoading = _pendingIsLoading ?? selectorState.isLoading;
        final isConnected = _pendingIsConnected ?? selectorState.isConnected;
        final telemetry = provider.telemetryData;

        final manifestLoaded = selectorState.overviewParamNames
            .where((n) => provider.parameters.containsKey(n))
            .length;
        final waitingManifest = selectorState.isDtuCloudLink &&
            isConnected &&
            manifestLoaded == 0 &&
            parameters.isEmpty &&
            !provider.dtuFullParameterCacheReady;

        // 检查参数是否已加载
        if (isLoading || waitingManifest) {
          final stripVisible = isConnected;
          final p = selectorState.parameterLoadProgress;
          final determinate = isLoading && p > 0;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _overviewParameterLoadThinLine(
                context,
                visible: stripVisible,
                showDeterminate: determinate,
                progress: p,
              ),
              Expanded(
                child: Center(
                  child: FlightControlParameterLoadingColumn(
                    loadingMessage:
                        AppLocalizations.of(context)!.refreshingParameters,
                    message: AppLocalizations.of(context)!.noParametersData,
                    messageColor: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          );
        }

        final refreshStripVisible = isConnected && selectorState.isLoading;
        final refreshP = selectorState.parameterLoadProgress;
        final refreshDeterminate = refreshP > 0;
        const int mavTypeFixedWing = 1;
        final bool isFixedWing = telemetry.mavType == mavTypeFixedWing;
        final bool isPx4 = _isPx4Autopilot(telemetry);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _overviewParameterLoadThinLine(
              context,
              visible: refreshStripVisible,
              showDeterminate: refreshDeterminate,
              progress: refreshP,
            ),
            Expanded(
              child: RepaintBoundary(
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.all(AgcSpacing.lg),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate.fixed([
                          Selector<TelemetryProvider, int>(
                            selector: (_, p) => _overviewHealthSignature(p),
                            builder: (context, _, __) {
                              final provider = Provider.of<TelemetryProvider>(
                                  context,
                                  listen: false);
                              final report = OverviewHealthEvaluator.evaluate(
                                telemetry: provider.telemetryData,
                                parameters: provider.parameters,
                                isConnected: provider.isConnected,
                                labels: _healthLabels(
                                    AppLocalizations.of(context)!),
                              );
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildSystemStatusSection(context, report),
                                  const SizedBox(height: AgcSpacing.lg),
                                  // 健康 → 实时 → 历史 → 配置。高频遥测与告警洪峰
                                  // 都由卡片内部独立订阅，不进这层 Selector 的重建链。
                                  OverviewLiveFlightCard(
                                    frameBuilder: () =>
                                        OverviewFlightFrame.fromProvider(
                                            provider),
                                    alertService: provider.alertService,
                                  ),
                                  const SizedBox(height: AgcSpacing.lg),
                                  _buildDeviceDetailsSection(
                                    context,
                                    parameters: parameters,
                                    telemetry: telemetry,
                                    isConnected: isConnected,
                                    provider: provider,
                                    isFixedWing: isFixedWing,
                                    isPx4: isPx4,
                                  ),
                                ],
                              );
                            },
                          ),
                        ]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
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

  Widget _buildPrearmTitleTrailing(
      BuildContext context, OverviewHealthReport report) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final ok = report.prearmOk;
    final color = ok ? AgcStatus.success : AgcStatus.danger;
    final faults = report.faultItems.where((e) => e.id != 'prearm').toList();
    String? subtitle;
    if (!ok && faults.isNotEmpty) {
      final names = faults.take(3).map((e) => e.label).join('、');
      if (faults.length > 3) {
        subtitle = '$names ${l10n.overviewHealthAndMore(faults.length - 3)}';
      } else {
        subtitle = names;
      }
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
                  ok
                      ? l10n.overviewPrearmBannerOk
                      : l10n.overviewPrearmBannerFail,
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

  Widget _buildSystemStatusSection(
      BuildContext context, OverviewHealthReport report) {
    final l10n = AppLocalizations.of(context)!;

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
    required TelemetryProvider provider,
    required bool isFixedWing,
    required bool isPx4,
  }) {
    final l10n = AppLocalizations.of(context)!;

    final sections = <Widget>[
      Selector<TelemetryProvider, int>(
        selector: (_, p) => Object.hash(
          p.isConnected,
          p.telemetryData.firmwareVersion,
          p.telemetryData.firmwareName,
          p.telemetryData.flightMode,
          p.telemetryData.mavType,
          p.telemetryData.autopilotType,
        ),
        builder: (context, _, __) {
          final p =
              Provider.of<TelemetryProvider>(context, listen: false);
          return _OverviewSection(
            title: _t(zh: '飞控', en: 'Flight Controller'),
            icon: Icons.memory,
            accent: AgcPalette.connection,
            status: isConnected,
            child: _buildFlightControllerOverview(p.telemetryData),
          );
        },
      ),
      if (!isFixedWing || isPx4)
        _OverviewSection(
          title: l10n.frame,
          icon: Icons.directions_car,
          accent: AgcPalette.flightControl,
          status: _getAirframeStatus(parameters, telemetry),
          child: _buildAirframeOverview(parameters, telemetry),
        ),
      _OverviewSection(
        title: l10n.flightMode,
        icon: Icons.flight,
        accent: AgcPalette.mission,
        status: _getFlightModeStatus(parameters, telemetry),
        child: _buildFlightModeOverview(parameters, telemetry, provider),
      ),
      _OverviewSection(
        title: l10n.power,
        icon: Icons.battery_charging_full,
        accent: AgcStatus.warning,
        child: _buildPowerOverview(),
      ),
      _OverviewSection(
        title: l10n.safety,
        icon: Icons.security,
        accent: AgcStatus.danger,
        child: _buildSafetyOverview(),
      ),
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
            final twoCol =
                !portrait && constraints.maxWidth >= 560;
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

  // 以下方法从原文件复制，但需要调整以使用传入的getCompassDeviceName函数
  bool _getAirframeStatus(Map<String, dynamic> parameters, dynamic telemetry) {
    if (_isPx4Autopilot(telemetry)) {
      final autostart = _readIntParam(parameters, 'SYS_AUTOSTART');
      return autostart != null && autostart > 0;
    }
    final frameType = parameters['FRAME_TYPE']?.toInt();
    return frameType != null && frameType >= 0;
  }

  bool _getFlightModeStatus(
      Map<String, dynamic> parameters, dynamic telemetry) {
    final isPx4 = _isPx4Autopilot(telemetry);
    for (int i = 1; i <= 6; i++) {
      final paramName = isPx4 ? 'COM_FLTMODE$i' : 'FLTMODE$i';
      var paramValue = _readIntParam(parameters, paramName);
      if (paramValue == null && !isPx4) {
        paramValue = _readIntParam(parameters, 'FLIGHT_MODE_$i');
      }
      // 注意：飞行模式取值 0 也是合法值（如 Plane: Manual=0，Copter: STABILIZE=0）
      // 这里判断“是否已检测到/可读取”，不应把 0 误判为未设置。
      if (paramValue != null && paramValue >= 0) {
        return true;
      }
    }
    return false;
  }

  Widget _buildAirframeOverview(
      Map<String, dynamic> parameters, dynamic telemetry) {
    final localizations = AppLocalizations.of(context)!;

    if (_isPx4Autopilot(telemetry)) {
      final autostart = _readIntParam(parameters, 'SYS_AUTOSTART');
      final autoconfig = _readIntParam(parameters, 'SYS_AUTOCONFIG');
      final firmwareVersion = (telemetry?.firmwareDisplay as String?) ??
          (telemetry?.firmwareName != null
              ? '${telemetry!.firmwareName} ${telemetry.firmwareVersion ?? ''}'
                  .trim()
              : _t(zh: '未知', en: 'Unknown'));

      String frameName = localizations.notSet;
      if (autostart != null && autostart > 0) {
        frameName = px4AirframeLabel(localizations, autostart);
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildOverviewItem(
            _t(zh: '机架 (SYS_AUTOSTART)', en: 'Airframe (SYS_AUTOSTART)'),
            frameName,
          ),
          if (autoconfig != null)
            _buildOverviewItem(
              _t(zh: '自动配置', en: 'Auto config'),
              autoconfig == 0
                  ? localizations.disabled
                  : localizations.enabled,
            ),
          _buildOverviewItem(
            _t(zh: '固件版本', en: 'Firmware Version'),
            firmwareVersion,
          ),
        ],
      );
    }

    final frameType = parameters['FRAME_TYPE']?.toInt();
    final frameClass = parameters['FRAME_CLASS']?.toInt();
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      parameters,
      telemetry?.mavType ?? 0,
      firmwareVersion: telemetry?.firmwareVersion,
      firmwareName: telemetry?.firmwareName,
    );

    String frameTypeName = localizations.notSet;
    String frameModel = 'Not set';
    String frameClassName = 'Not set';

    // 根据固件类型显示不同的机架信息
    switch (vehicleType) {
      case VehicleType.rover:
      case VehicleType.boat:
        // Rover/Boat机架信息
        if (frameClass != null) {
          // FRAME_CLASS映射
          final classMap = {
            1: vehicleType == VehicleType.boat ? 'Boat' : 'Ground vehicle',
            2: 'Boat',
            3: 'Balance bot',
          };
          frameClassName = classMap[frameClass] ?? 'Type $frameClass';

          // Rover `FRAME_TYPE`：与 AP_MotorsUGV::frame_type 一致（0–4）
          if (frameType != null) {
            final ft = frameType;
            final roverFtName = switch (ft) {
              0 => localizations.roverFrameTypeList0,
              1 => localizations.roverFrameTypeList1,
              2 => localizations.roverFrameTypeList2,
              3 => localizations.roverFrameTypeList3,
              4 => localizations.roverFrameTypeList4,
              _ => localizations.unknownFrameType(ft),
            };
            frameTypeName = roverFtName;
            frameModel = roverFtName;
          }
        }

      case VehicleType.copter:
        // 多旋翼机架信息（原有逻辑）
        if (frameType != null) {
          final frameTypes = [
            'Plus',
            'X',
            'V-Tail',
            'H-Tail',
            'Y6',
            'Octa',
            'OctaX',
            'OctaQuad',
            'Y6B',
            'Tri',
          ];

          if (frameType >= 0 && frameType < frameTypes.length) {
            frameTypeName = frameTypes[frameType];
            final modelMap = {
              0: 'Plus',
              1: 'X',
              2: 'V-Tail',
              3: 'H-Tail',
              4: 'Y6',
              5: 'Octa',
              6: 'OctaX',
              7: 'OctaQuad',
              8: 'Y6B',
              10: 'Tri',
            };
            frameModel = modelMap[frameType] ?? 'Unknown';
          } else if (frameType >= 10) {
            frameTypeName = 'Type $frameType';
            frameModel = 'Type $frameType';
          }
        }
        // 多旋翼的FRAME_CLASS
        if (frameClass != null) {
          final copterClassMap = {
            1: 'Quadcopter',
            2: 'Hexacopter',
            3: 'Octocopter',
            4: 'OctaQuad',
            5: 'Y6',
            7: 'Tricopter',
            10: 'Tricopter',
          };
          frameClassName = copterClassMap[frameClass] ?? 'Type $frameClass';
        }

      case VehicleType.helicopter:
        // 直升机机架信息增强
        if (frameClass != null) {
          final heliClassMap = {
            4: 'Helicopter',
            5: 'Coaxial dual-rotor',
          };
          frameClassName =
              heliClassMap[frameClass] ?? 'Helicopter type $frameClass';
        }

        // 获取直升机特有参数
        final heliType = parameters['H_HELI_TYPE']?.toInt();
        final tailType = parameters['H_TAIL_TYPE']?.toInt();
        final rscSetpoint = parameters['H_RSC_SETPOINT']?.toDouble();
        final colMin = parameters['H_COL_MIN']?.toDouble();
        final colMax = parameters['H_COL_MAX']?.toDouble();

        // H_HELI_TYPE 映射
        if (heliType != null) {
          final heliTypeMap = {
            0: 'Traditional single rotor',
            1: 'Coaxial dual-rotor',
          };
          frameTypeName = heliTypeMap[heliType] ?? 'Rotor type $heliType';
          frameModel = heliType == 0 ? 'Traditional Helicopter' : 'Coaxial';
        }

        // 构建直升机特有信息字符串
        final List<String> heliInfo = [];
        if (tailType != null) {
          final tailTypeMap = {
            0: 'No tail rotor',
            1: 'Servo tail rotor',
            2: 'External gyro',
            3: 'Direct drive variable pitch',
            4: 'Direct drive fixed pitch',
          };
          heliInfo.add('Tail: ${tailTypeMap[tailType] ?? 'Type $tailType'}');
        }
        if (rscSetpoint != null) {
          heliInfo.add('Target RPM: ${rscSetpoint.toStringAsFixed(0)} RPM');
        }
        if (colMin != null && colMax != null) {
          heliInfo.add(
              'Collective PWM: ${colMin.toStringAsFixed(0)}–${colMax.toStringAsFixed(0)} µs');
        }

        if (heliInfo.isNotEmpty) {
          frameTypeName =
              '${frameTypeName ?? 'Helicopter'} (${heliInfo.join(', ')})';
        }

      case VehicleType.plane:
      case VehicleType.vtol:
      case VehicleType.unknown:
        // 固定翼、VTOL显示简化信息
        if (frameClass != null) {
          final classMap = {
            1: 'Plane',
            2: 'Plane',
            3: 'VTOL',
            4: 'Helicopter',
          };
          frameClassName = classMap[frameClass] ?? 'Type $frameClass';
        }
        if (frameType != null) {
          frameTypeName = frameTypeName ?? 'Type $frameType';
          frameModel = frameModel ?? 'Type $frameType';
        }
    }

    // 固件版本（来自STATUSTEXT解析，若暂无则显示未知）
    final String firmwareVersion = (telemetry?.firmwareDisplay as String?) ??
        _t(zh: '未知', en: 'Unknown');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildOverviewItem(_t(zh: '机架类别', en: 'Frame Class'), frameClassName),
        if (vehicleType == VehicleType.rover || vehicleType == VehicleType.boat)
          _buildOverviewItem(_t(zh: '转向类型', en: 'Steering Type'), frameTypeName)
        else
          _buildOverviewItem(_t(zh: '机架类型', en: 'Frame Type'), frameModel),
        _buildOverviewItem(_t(zh: '固件版本', en: 'Firmware Version'),
            firmwareVersion),
      ],
    );
  }

  Widget _buildFlightControllerOverview(dynamic telemetry) {
    final fcName = (telemetry?.flightControllerName as String?)?.trim();
    final fcId = (telemetry?.flightControllerId as String?)?.trim();
    var firmware = (telemetry?.firmwareDisplay as String?)?.trim();
    if ((firmware == null || firmware.isEmpty) && _isPx4Autopilot(telemetry)) {
      final n = (telemetry?.firmwareName as String?)?.trim();
      final v = (telemetry?.firmwareVersion as String?)?.trim();
      if (n != null && n.isNotEmpty) {
        firmware = v != null && v.isNotEmpty ? '$n $v' : n;
      } else {
        firmware = 'PX4';
      }
    }

    final nameValue = (fcName != null && fcName.isNotEmpty)
        ? fcName
        : _t(zh: '未知', en: 'Unknown');
    final firmwareValue = (firmware != null && firmware.isNotEmpty)
        ? firmware
        : _t(zh: '未知', en: 'Unknown');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildOverviewItem(
          _t(zh: '飞控名称', en: 'Flight Controller Name'),
          nameValue,
        ),
        if (fcId != null && fcId.isNotEmpty)
          _buildOverviewItem(
            _t(zh: '飞控ID', en: 'Flight Controller ID'),
            fcId,
            maxLines: 3,
          ),
        _buildOverviewItem(
          _t(zh: '固件版本', en: 'Firmware Version'),
          firmwareValue,
        ),
      ],
    );
  }

  Widget _buildFlightModeOverview(Map<String, dynamic> parameters,
      dynamic telemetry, TelemetryProvider provider) {
    // 检测车辆类型，用于区分Rover的MODE1-MODE6和其他固件的FLTMODE1-FLTMODE6
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      parameters,
      telemetry.mavType,
      firmwareVersion: telemetry.firmwareVersion,
      firmwareName: telemetry.firmwareName,
    );

    final modes = FlightModeItem.getModesForAutopilot(
      telemetry.autopilotType,
      mavType: telemetry.mavType,
      firmwareName: telemetry.firmwareName,
      firmwareVersion: telemetry.firmwareVersion,
      parameters: parameters,
    );
    final isRover =
        vehicleType == VehicleType.rover || vehicleType == VehicleType.boat;
    final isPx4 = _isPx4Autopilot(telemetry);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 1; i <= 6; i++)
          _buildFlightModeOverviewItem(
            i,
            parameters,
            modes,
            isRover,
            isPx4: isPx4,
          ),
      ],
    );
  }

  Widget _buildFlightModeOverviewItem(
      int position,
      Map<String, dynamic> parameters,
      List<FlightModeItem> modes,
      bool isRover, {
      bool isPx4 = false,
    }) {
    final paramName = isPx4
        ? 'COM_FLTMODE$position'
        : (isRover ? 'MODE$position' : 'FLTMODE$position');
    var paramValue = _readIntParam(parameters, paramName);
    if (paramValue == null && !isRover && !isPx4) {
      paramValue = _readIntParam(parameters, 'FLIGHT_MODE_$position');
    }

    final localizations = AppLocalizations.of(context)!;
    String modeLabel = localizations.flightModeNotSet;
    if (paramValue != null) {
      if (isPx4) {
        final custom = Px4FlightModeCodec.customModeFromComFltmodeParam(paramValue);
        if (custom != null) {
          modeLabel = Px4FlightModeCodec.labelForCustomMode(custom) ??
              _unknownWithValue(paramValue);
        } else {
          modeLabel = _unknownWithValue(paramValue);
        }
      } else {
        final mode = modes.firstWhere(
          (m) => m.value == paramValue,
          orElse: () => FlightModeItem(
            label: _unknownWithValue(paramValue!),
            value: paramValue!,
            icon: Icons.help_outline,
            category: FlightModeCategory.manual,
          ),
        );
        modeLabel = mode.getDisplayLabel(context);
      }
    }

    return _buildOverviewItem(
        '${localizations.flightMode}$position', modeLabel);
  }

  Widget _buildPowerOverview() {
    return Selector<TelemetryProvider, int>(
      selector: (_, p) => _powerOverviewSignature(p),
      builder: (context, _, __) {
        final provider =
            Provider.of<TelemetryProvider>(context, listen: false);
        // 关键修复：电源/安全区块不应依赖外层“参数子集缓存”，否则会误显示为 Disabled/未设置
        final parameters = provider.parameters;
        final isPx4 = _isPx4Autopilot(provider.telemetryData);
        final List<Widget> powerItems = [];
        final localizations = AppLocalizations.of(context)!;

        if (isPx4) {
          final batt1Source = _readIntParam(parameters, 'BAT1_SOURCE') ?? 0;
          final batt1Cells = _readIntParam(parameters, 'BAT1_N_CELLS') ?? 0;
          final batt2Source = _readIntParam(parameters, 'BAT2_SOURCE') ?? 0;
          powerItems.add(_buildOverviewItem(
            localizations.battery1Monitor,
            batt1Source > 0
                ? _t(zh: '已启用 (来源 $batt1Source)', en: 'Enabled (source $batt1Source)')
                : localizations.disabled,
          ));
          if (batt1Cells > 0) {
            powerItems.add(_buildOverviewItem(
              localizations.battery1Capacity,
              '${batt1Cells}S',
            ));
          }
          powerItems.add(_buildOverviewItem(
            localizations.battery2Monitor,
            batt2Source > 0
                ? _t(zh: '已启用 (来源 $batt2Source)', en: 'Enabled (source $batt2Source)')
                : localizations.disabled,
          ));
        } else {
          final batt1Monitor = parameters['BATT_MONITOR']?.toInt() ?? 0;
          final batt1Capacity = parameters['BATT_CAPACITY']?.toInt() ?? 0;
          final batt2Monitor = parameters['BATT2_MONITOR']?.toInt() ?? 0;
          final batt2Capacity = parameters['BATT2_CAPACITY']?.toInt() ?? 0;

          if (batt1Monitor > 0) {
            powerItems.add(_buildOverviewItem(localizations.battery1Monitor,
                _getBatteryMonitorName(batt1Monitor)));
            if (batt1Capacity > 0) {
              powerItems.add(_buildOverviewItem(
                  localizations.battery1Capacity, '$batt1Capacity mAh'));
            }
          } else {
            powerItems.add(_buildOverviewItem(
                localizations.battery1Monitor, localizations.disabled));
          }

          if (batt2Monitor > 0) {
            powerItems.add(_buildOverviewItem(localizations.battery2Monitor,
                _getBatteryMonitorName(batt2Monitor)));
            if (batt2Capacity > 0) {
              powerItems.add(_buildOverviewItem(
                  localizations.battery2Capacity, '$batt2Capacity mAh'));
            }
          } else {
            powerItems.add(_buildOverviewItem(
                localizations.battery2Monitor, localizations.disabled));
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: powerItems,
        );
      },
    );
  }

  int _powerOverviewSignature(TelemetryProvider provider) {
    final params = provider.parameters;
    return Object.hash(
      provider.telemetryData.autopilotType,
      params['BATT_MONITOR'],
      params['BATT_CAPACITY'],
      params['BATT2_MONITOR'],
      params['BATT2_CAPACITY'],
      params['BAT1_SOURCE'],
      params['BAT1_N_CELLS'],
      params['BAT2_SOURCE'],
    );
  }

  String _getBatteryMonitorName(int monitor) {
    // 从翻译服务获取选项值翻译
    final translationService = ParameterTranslationService.instance;
    final locale = Localizations.localeOf(context);

    // 尝试获取翻译
    final translated = translationService.getOptionValueTranslation(
      'BATT_MONITOR',
      monitor.toString(),
      locale,
    );

    if (translated != null) {
      return translated;
    }

    // 如果找不到翻译，使用默认值（英文）
    switch (monitor) {
      case 0:
        return _t(zh: '未启用', en: 'Disabled');
      case 3:
        return 'Analog Voltage';
      case 4:
        return 'Analog Voltage and Current';
      case 5:
        return 'Solo';
      case 6:
        return 'Bebop';
      case 7:
        return 'PowerModule';
      case 8:
        return 'I2C';
      case 9:
        return 'ESC';
      case 10:
        return 'Sumo';
      case 11:
        return 'Fake';
      case 12:
        return 'Generator';
      case 13:
        return 'UAVCAN_BatteryInfo';
      case 14:
        return 'BLHeli ESC';
      case 15:
        return 'Betaflight ESC';
      case 16:
        return 'SMBus-Generic';
      case 17:
        return 'Generator-Elec';
      case 18:
        return 'Generator-Fuel';
      case 19:
        return 'Rotoye';
      default:
        return _t(zh: '未知（$monitor）', en: 'Unknown ($monitor)');
    }
  }

  Widget _buildSafetyOverview() {
    return Selector<TelemetryProvider, int>(
      selector: (_, p) => _safetyOverviewSignature(p),
      builder: (context, _, __) {
        final provider =
            Provider.of<TelemetryProvider>(context, listen: false);
        final parameters = provider.parameters;
        int readIntParam(String name, {int fallback = 0}) {
          try {
            final key = parameters.keys.firstWhere(
              (k) => k.toString().toUpperCase() == name.toUpperCase(),
              orElse: () => name,
            );
            return parameters[key]?.toInt() ?? fallback;
          } catch (_) {
            return fallback;
          }
        }

        final isPx4 = _isPx4Autopilot(provider.telemetryData);
        final List<Widget> safetyItems = [];

        if (isPx4) {
          final loc = AppLocalizations.of(context)!;
          final armWoGps = readIntParam('COM_ARM_WO_GPS');
          final armAuth = readIntParam('COM_ARM_AUTH_REQ');
          final rcLoss = readIntParam('NAV_RCL_ACT');
          final dllAct = readIntParam('NAV_DLL_ACT');
          final lowBat = readIntParam('COM_LOW_BAT_ACT');
          final rtlAlt = _readIntParam(parameters, 'RTL_RETURN_ALT');

          safetyItems.add(_buildOverviewItem(
            loc.armingCheck,
            armWoGps > 0
                ? _t(zh: '允许无 GPS 解锁', en: 'Arm without GPS allowed')
                : _t(zh: '需 GPS 解锁', en: 'GPS required to arm'),
          ));
          if (armAuth > 0) {
            safetyItems.add(_buildOverviewItem(
              _t(zh: '解锁授权', en: 'Arm authorization'),
              loc.enabled,
            ));
          }
          safetyItems.add(_buildOverviewItem(
            loc.throttleFailsafe,
            rcLoss > 0 ? loc.enabled : loc.disabled,
          ));
          if (dllAct > 0) {
            safetyItems.add(_buildOverviewItem(
              _t(zh: '数据链丢失', en: 'Data link loss'),
              _t(zh: '动作 $dllAct', en: 'Action $dllAct'),
            ));
          }
          if (lowBat > 0) {
            safetyItems.add(_buildOverviewItem(
              loc.battery1LowFailsafe,
              _t(zh: '动作 $lowBat', en: 'Action $lowBat'),
            ));
          }
          if (rtlAlt != null && rtlAlt > 0) {
            safetyItems.add(_buildOverviewItem(
              loc.rtlMinAltitude,
              '$rtlAlt m',
            ));
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: safetyItems,
          );
        }

        final armCheck = ApArmingCheckMask.enableViewFromParameters(parameters);

        // 油门故障保护参数名在不同固件/机型上不同：
        // - 固定翼(ArduPlane): THR_FAILSAFE / THR_FS_VALUE
        // - 多旋翼(ArduCopter): FS_THR_ENABLE / FS_THR_VALUE
        // 概况页必须跟“失控设置”一致，否则会出现“已开启但概况显示Disabled”。
        final hasThrFailsafe = parameters.keys
            .any((k) => k.toString().toUpperCase() == 'THR_FAILSAFE');
        final hasFsThrEnable = parameters.keys
            .any((k) => k.toString().toUpperCase() == 'FS_THR_ENABLE');
        final thrFailsafeVal =
            hasThrFailsafe ? readIntParam('THR_FAILSAFE') : 0;
        final fsThrEnableVal =
            hasFsThrEnable ? readIntParam('FS_THR_ENABLE') : 0;
        final throttleFailsafeEnabled =
            hasThrFailsafe ? (thrFailsafeVal > 0) : (fsThrEnableVal > 0);
        final battLowAct = parameters['BATT_FS_LOW_ACT']?.toInt() ??
            parameters['FS_BATT_ENABLE']?.toInt() ??
            0;
        final battCrtAct = parameters['BATT_FS_CRT_ACT']?.toInt() ?? 0;
        final batt2LowAct = parameters['BATT2_FS_LOW_ACT']?.toInt() ?? 0;
        final batt2CrtAct = parameters['BATT2_FS_CRT_ACT']?.toInt() ?? 0;

        // 机型/固件差异：很多 failsafe/RTL 参数名在 Plane vs Copter 不同
        final frameClass = readIntParam('FRAME_CLASS'); // 2=固定翼（ArduPilot）
        final isFixedWing =
            frameClass == 2 || provider.telemetryData.mavType == 1;

        final fsEKFAction = readIntParam('FS_EKF_ACTION');

        // GCS failsafe 参数名：
        // - 固定翼：FS_GCS_ENABL（标准，有下划线）或 FS_GCSENABL（旧，无下划线）
        // - 多旋翼：FS_GCS_ENABLE
        int fsGCSEnable = 0;
        if (isFixedWing) {
          final hasEnabl = parameters.keys.any((k) {
            final u = k.toString().toUpperCase();
            return u == 'FS_GCS_ENABL' || u == 'FS_GCSENABL';
          });
          if (hasEnabl) {
            // 优先有下划线版本
            fsGCSEnable = readIntParam('FS_GCS_ENABL',
                fallback: readIntParam('FS_GCSENABL'));
          } else {
            fsGCSEnable = readIntParam('FS_GCS_ENABL');
          }
        } else {
          fsGCSEnable = readIntParam('FS_GCS_ENABLE');
        }

        // RTL 高度参数名与单位差异：
        // - 固定翼：RTL_ALTITUDE（单位：米，参考 failsafe_settings.dart）
        // - 多旋翼/直升机：RTL_ALT（单位：厘米）
        // - 其他：可能只有 RTL_ALT
        double? rtlMinAltMeters;
        if (isFixedWing) {
          // 优先使用固定翼的 RTL_ALTITUDE（m）
          final altM = parameters.keys
                  .any((k) => k.toString().toUpperCase() == 'RTL_ALTITUDE')
              ? (parameters[parameters.keys.firstWhere(
                          (k) => k.toString().toUpperCase() == 'RTL_ALTITUDE')]
                      ?.toDouble() ??
                  0.0)
              : null;
          if (altM != null && altM > 0) rtlMinAltMeters = altM;
        } else {
          // 多旋翼：RTL_ALT（cm）优先
          final altCm = readIntParam('RTL_ALT');
          if (altCm > 0) rtlMinAltMeters = altCm / 100.0;
        }

        final localizations = AppLocalizations.of(context)!;

        // 解锁检查（ARMING_CHECK / ARMING_SKIPCHK 统一为 4.6 启用语义）
        if (armCheck != null && armCheck == 0) {
          safetyItems.add(_buildOverviewItem(
              localizations.armingCheck, localizations.allDisabled));
        } else if (armCheck != null && armCheck == 1) {
          safetyItems.add(_buildOverviewItem(
              localizations.armingCheck, localizations.allEnabled));
        } else if (armCheck != null) {
          int enabledCount = 0;
          if (ApArmingCheckMask.isCheckEnabled(armCheck, ApArmingCheckMask.baro)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(
              armCheck, ApArmingCheckMask.compass)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(armCheck, ApArmingCheckMask.gps)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(armCheck, ApArmingCheckMask.ins)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(
              armCheck, ApArmingCheckMask.parameters)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(armCheck, ApArmingCheckMask.rc)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(
              armCheck, ApArmingCheckMask.voltage)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(
              armCheck, ApArmingCheckMask.battery)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(
              armCheck, ApArmingCheckMask.airspeed)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(
              armCheck, ApArmingCheckMask.logging)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(
              armCheck, ApArmingCheckMask.hardwareSwitch)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(
              armCheck, ApArmingCheckMask.gpsConfig)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(
              armCheck, ApArmingCheckMask.system)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(
              armCheck, ApArmingCheckMask.mission)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(
              armCheck, ApArmingCheckMask.rangefinder)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(
              armCheck, ApArmingCheckMask.camera)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(
              armCheck, ApArmingCheckMask.auxAuth)) {
            enabledCount++;
          }
          if (ApArmingCheckMask.isCheckEnabled(armCheck, ApArmingCheckMask.fft)) {
            enabledCount++;
          }

          if (enabledCount == 0) {
            safetyItems.add(_buildOverviewItem(
                localizations.armingCheck, localizations.allDisabled));
          } else {
            safetyItems.add(_buildOverviewItem(localizations.armingCheck,
                localizations.itemsEnabled(enabledCount)));
          }
        }

        // 故障保护
        safetyItems.add(_buildOverviewItem(
          localizations.throttleFailsafe,
          throttleFailsafeEnabled
              ? localizations.enabled
              : localizations.disabled,
        ));
        if (fsGCSEnable > 0) {
          safetyItems.add(_buildOverviewItem(
              localizations.gcsFailsafe, localizations.enabled));
        }
        if (fsEKFAction > 0) {
          safetyItems.add(_buildOverviewItem(localizations.ekfFailsafe,
              _getEkfFailsafeAction(fsEKFAction, localizations)));
        }

        // 电池故障保护
        if (battLowAct > 0) {
          safetyItems.add(_buildOverviewItem(localizations.battery1LowFailsafe,
              _getBatteryFailsafeAction(battLowAct, localizations)));
        }
        if (battCrtAct > 0) {
          safetyItems.add(_buildOverviewItem(
              localizations.battery1CriticalFailsafe,
              _getBatteryFailsafeAction(battCrtAct, localizations)));
        }
        if (batt2LowAct > 0) {
          safetyItems.add(_buildOverviewItem(localizations.battery2LowFailsafe,
              _getBatteryFailsafeAction(batt2LowAct, localizations)));
        }
        if (batt2CrtAct > 0) {
          safetyItems.add(_buildOverviewItem(
              localizations.battery2CriticalFailsafe,
              _getBatteryFailsafeAction(batt2CrtAct, localizations)));
        }

        // 返航设置
        if (rtlMinAltMeters != null && rtlMinAltMeters! > 0) {
          safetyItems.add(_buildOverviewItem(localizations.rtlMinAltitude,
              '${rtlMinAltMeters!.toStringAsFixed(1)} m'));
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: safetyItems,
        );
      },
    );
  }

  int _safetyOverviewSignature(TelemetryProvider provider) {
    final params = provider.parameters;
    return Object.hash(
      provider.telemetryData.mavType,
      params['ARMING_CHECK'],
      params['ARMING_SKIPCHK'],
      params['THR_FAILSAFE'],
      params['FS_THR_ENABLE'],
      params['BATT_FS_LOW_ACT'],
      params['BATT_FS_CRT_ACT'],
      params['BATT2_FS_LOW_ACT'],
      params['BATT2_FS_CRT_ACT'],
      params['FS_EKF_ACTION'],
      params['FS_GCS_ENABLE'],
      params['FS_GCS_ENABL'],
      params['RTL_ALT'],
      params['RTL_ALTITUDE'],
      params['COM_ARM_WO_GPS'],
      params['NAV_RCL_ACT'],
    );
  }

  String _getEkfFailsafeAction(int action, AppLocalizations localizations) {
    switch (action) {
      case 0:
        return localizations.none;
      case 1:
        return localizations.land;
      case 2:
        return _t(zh: '返航（RTL）', en: 'RTL');
      default:
        return '${localizations.unknown} ($action)';
    }
  }

  String _getBatteryFailsafeAction(int action, AppLocalizations localizations) {
    switch (action) {
      case 0:
        return localizations.none;
      case 1:
        return _t(zh: '警告', en: 'Warning');
      case 2:
        return _t(zh: '返航（RTL）', en: 'RTL');
      case 3:
        return localizations.land;
      default:
        return '${localizations.unknown} ($action)';
    }
  }

  Widget _buildOverviewItem(
    String label,
    String value, {
    bool? isReady,
    int maxLines = 2,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final displayValue = _normalizeOverviewValue(value);
    Color valueColor;
    if (isReady == null) {
      valueColor = scheme.onSurface;
    } else if (isReady) {
      valueColor = AgcStatus.success;
    } else {
      valueColor = AgcStatus.warning;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AgcSpacing.xs + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: AgcType.caption,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            displayValue,
            style: TextStyle(
              color: valueColor,
              fontSize: AgcType.label,
              fontWeight: isReady == false
                  ? AgcType.semibold
                  : AgcType.medium,
              height: 1.35,
            ),
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// 概况子区块：浅色底 + 细分割线，避免与外层 sectionCard 双层描边。
class _OverviewSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  final Color accent;
  final bool? status;

  const _OverviewSection({
    required this.title,
    required this.icon,
    required this.child,
    required this.accent,
    this.status,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AgcSpacing.md),
      decoration: BoxDecoration(
        color: isLight
            ? AgcSurface.carbon(context)
            : AgcSurface.panelElevated(context),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(
          color: AgcSurface.line(context).withValues(alpha: isLight ? 0.85 : 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                ),
                child: Icon(icon, color: accent, size: 15),
              ),
              const SizedBox(width: AgcSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: AgcType.label,
                    fontWeight: AgcType.semibold,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              if (status != null)
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: status! ? AgcStatus.success : AgcStatus.danger,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AgcSpacing.sm),
            child: Divider(
              height: 1,
              color: AgcSurface.line(context).withValues(alpha: 0.7),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
