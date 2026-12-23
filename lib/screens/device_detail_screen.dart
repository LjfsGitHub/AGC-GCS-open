import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:agc_flutter/l10n/app_localizations.dart';
import '../config/app_breakpoints.dart';
import '../providers/telemetry_provider.dart';
import '../services/connection_service.dart';
import '../services/ble_session_phase.dart';
import '../theme/agc_tokens.dart';
import '../widgets/device_attitude_card.dart';
import '../widgets/parameter_load_circular_indicator.dart';
import '../utils/app_text.dart';
import '../utils/param_sync_stage.dart';

String _localText(BuildContext context,
    {required String zh, required String en}) {
  final code = Localizations.localeOf(context).languageCode;
  return code.startsWith('zh') ? zh : en;
}

/// 设备详情页：以实时 3D 姿态为主视觉 — 条件进度条 + 姿态卡片 + 任务入口 + 元信息。
///
/// 由连接设置的设备卡片进入。未连接时显示缓存信息 + 连接按钮；地图/遥测入口无需连接。
/// 高频遥测完全收敛在 [DeviceAttitudeCard] 内部按固定频率采样，本页只在连接态等
/// 低频信息变化时重建。页面内布局一律使用 LayoutBuilder.maxWidth（内容宽度），
/// 因为本页会被嵌入设备中心的窄栏，MediaQuery 全屏宽会导致断点误判。
class DeviceDetailScreen extends StatelessWidget {
  const DeviceDetailScreen({
    super.key,
    required this.deviceName,
    this.connectionDesc,
    this.onConnect,
    this.onDisconnect,
    this.onRename,
    this.onBack,
    this.onOpenTelemetry,
    this.showAppBar = true,
  });

  final String deviceName;
  final String? connectionDesc;
  final VoidCallback? onConnect;
  final VoidCallback? onDisconnect;
  final VoidCallback? onRename;
  final VoidCallback? onBack;
  /// 已嵌入地面站时：回到当前地图主界面，避免再 push 一层 /telemetry。
  final VoidCallback? onOpenTelemetry;
  /// 嵌入连接设置页时由外层顶栏承担导航，不再重复 AppBar。
  final bool showAppBar;

  static bool _isInavMspLink(TelemetryProvider provider) {
    // 用 isInavFirmware 而不是 isMspProtocol：INAV 把遥测跑在 MAVLink 上时
    // 协议是 mavlink2，只看协议会跳进 AP 参数页，而 INAV 上 AP 页读不到任何参数。
    return provider.isInavFirmware;
  }

  void _requireConnection(
    BuildContext context,
    bool connected,
    VoidCallback ifConnected,
  ) {
    if (connected) {
      ifConnected();
    } else {
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.connectDeviceFirst)),
      );
    }
  }

  Future<void> _pushRoute(BuildContext context, String route) async {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      await context.push(route);
      return;
    }
    debugPrint('⚠️ [DeviceDetail] 无 GoRouter，无法跳转: $route');
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          _localText(
            context,
            zh: AppText.ui('请从主界面进入该功能'),
            en: 'Open this feature from the main screen',
          ),
        ),
      ),
    );
  }

  void _openTelemetryHome(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    final open = onOpenTelemetry ?? () => _pushRoute(context, '/telemetry');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) open();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isPhone = AppBreakpoints.isPhone(context);

    return Selector<TelemetryProvider, _DeviceDetailUiState>(
      selector: (_, p) => _DeviceDetailUiState.from(p),
      shouldRebuild: (prev, next) => prev != next,
      builder: (context, ui, _) {
        final connected = ui.status == ConnectionStatus.connected;
        final connecting = ui.status == ConnectionStatus.connecting;
        final openFlightControl = () => _requireConnection(
              context,
              connected,
              () async {
                await _pushRoute(
                  context,
                  ui.isInavMsp
                      ? '/settings/flight-control?prefer=msp'
                      : '/settings/flight-control',
                );
                // 从飞控设置返回：收掉「按页拉参中」的 UI 状态。
                // 有些参数名飞控根本不会回包（固件没实现/拼写不一致），
                // 不清掉的话设备页会一直顶着"正在加载参数"。
                if (context.mounted) {
                  context.read<TelemetryProvider>().dismissFcScreenParamLoad();
                }
              },
            );
        final openTelemetry = () => _openTelemetryHome(context);

        final body = SafeArea(
          top: showAppBar,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final pad = w >= 720 ? AgcSpacing.md : AgcSpacing.sm;
              final actionsSideBySide = w >= 480;
              // 手机和桌面都按 20Hz 采样，和姿态流对齐。
              // 3D 内部还有 INAV 的逐帧插值，采样再慢只会多一层滞后。
              final sampleInterval = w < AppBreakpoints.phone
                  ? kAttitudeSampleIntervalPhone
                  : kAttitudeSampleIntervalDesktop;

              return SingleChildScrollView(
                padding: EdgeInsets.all(pad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 参数同步只在加载中 / MSP / DTU 提示时出现；加载完成后
                    // 连同底部间距一起消失，不留空卡片。
                    if (connected)
                      _CompactParamSyncBar(
                        onOpenFlightControl: openFlightControl,
                        bottomGap: pad,
                      ),
                    // 两个主入口上移到姿态卡之前，窄屏一进页面即可点。
                    actionsSideBySide
                        ? IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: _CompactMissionTile(
                                    title: l10n.navTelemetry,
                                    subtitle: ui.isInavMsp
                                        ? _localText(
                                            context,
                                            zh: AppText.ui('INAV/MSP 不支持主界面遥测'),
                                            en: 'Telemetry N/A for INAV/MSP',
                                          )
                                        : _localText(
                                            context,
                                            zh: AppText.ui('地图 · HUD · 任务'),
                                            en: 'Map · HUD · mission',
                                          ),
                                    icon: Icons.radar,
                                    accent: AgcPalette.mission,
                                    enabled: !ui.isInavMsp,
                                    emphasized: !ui.isInavMsp,
                                    onTap: openTelemetry,
                                  ),
                                ),
                                SizedBox(width: pad),
                                Expanded(
                                  child: _CompactMissionTile(
                                    title: l10n.flightControlSettings,
                                    subtitle: ui.isInavMsp
                                        ? _localText(
                                            context,
                                            zh: AppText.ui('INAV 配置器 · 参数与校准'),
                                            en: 'INAV configurator',
                                          )
                                        : (connected && ui.paramsLoading
                                            ? _localText(
                                                context,
                                                zh: AppText.ui('参数同步中…'),
                                                en: 'Syncing parameters…',
                                              )
                                            : _localText(
                                                context,
                                                zh: AppText.ui('参数与校准'),
                                                en: 'Params & calibration',
                                              )),
                                    icon: Icons.tune,
                                    accent: AgcPalette.flightControl,
                                    enabled: connected,
                                    emphasized: ui.isInavMsp,
                                    onTap: openFlightControl,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Column(
                            children: [
                              _CompactMissionTile(
                                title: l10n.navTelemetry,
                                subtitle: ui.isInavMsp
                                    ? _localText(
                                        context,
                                        zh: AppText.ui('INAV/MSP 不支持主界面遥测'),
                                        en: 'Telemetry N/A for INAV/MSP',
                                      )
                                    : _localText(
                                        context,
                                        zh: AppText.ui('实时地图 · HUD · 任务规划'),
                                        en: 'Live map · HUD · mission planning',
                                      ),
                                icon: Icons.radar,
                                accent: AgcPalette.mission,
                                enabled: !ui.isInavMsp,
                                emphasized: !ui.isInavMsp,
                                onTap: openTelemetry,
                              ),
                              SizedBox(height: pad),
                              _CompactMissionTile(
                                title: l10n.flightControlSettings,
                                subtitle: ui.isInavMsp
                                    ? _localText(
                                        context,
                                        zh: AppText.ui('INAV 配置器 · 参数与校准'),
                                        en: 'INAV configurator',
                                      )
                                    : (connected && ui.paramsLoading
                                        ? _localText(
                                            context,
                                            zh: AppText.ui('参数同步中…'),
                                            en: 'Syncing parameters…',
                                          )
                                        : _localText(
                                            context,
                                            zh: AppText.ui('参数调试与飞控设置'),
                                            en: 'Parameter tuning & FC settings',
                                          )),
                                icon: Icons.tune,
                                accent: AgcPalette.flightControl,
                                enabled: connected,
                                emphasized: ui.isInavMsp,
                                onTap: openFlightControl,
                              ),
                            ],
                          ),
                    SizedBox(height: pad),
                    // 主视觉：高频遥测只在卡片内部按固定频率采样，整页不订阅。
                    DeviceAttitudeCard(
                      connected: connected,
                      connecting: connecting,
                      isMsp: ui.isInavMsp,
                      isRemoteGuest: ui.isRemoteGuest,
                      sampleInterval: sampleInterval,
                      onConnect: onConnect,
                      onOpenFlightControl: openFlightControl,
                    ),
                    SizedBox(height: pad),
                    _CompactMetaLine(
                      connectionDesc: connectionDesc,
                      autopilotLabel: ui.autopilotLabel,
                      protocol: ui.protocol,
                      firmware: ui.firmwareDisplay,
                      systemId: ui.systemId,
                    ),
                  ],
                ),
              );
            },
          ),
        );

        if (!showAppBar) {
          return ColoredBox(
            color: AgcSurface.scaffold(context),
            child: body,
          );
        }

        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: AgcSurface.deepSpace(context),
            surfaceTintColor: Colors.transparent,
            toolbarHeight: isPhone ? kToolbarHeight : 52,
            leading: onBack != null
                ? IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: onBack,
                  )
                : null,
            automaticallyImplyLeading: onBack == null,
            title: Row(
              children: [
                // 状态点：绿=已连接 / 橙=连接中 / 灰=未连接，扫一眼就能读
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AgcStatus.connection(
                      connected: connected,
                      connecting: connecting,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        deviceName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isPhone ? 20 : 17,
                          fontWeight: AgcType.medium,
                          letterSpacing: -0.2,
                        ),
                      ),
                      _PhaseAwareSubtitle(
                        fallback: connectionDesc ?? '',
                        isPhone: isPhone,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              if (onRename != null)
                IconButton(
                  tooltip: l10n.rename,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: onRename,
                ),
              if (connected && onDisconnect != null)
                Padding(
                  padding: const EdgeInsets.only(right: AgcSpacing.xs),
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: onDisconnect,
                    icon: const Icon(Icons.link_off, size: 16),
                    label: Text(l10n.disconnect),
                  ),
                ),
            ],
          ),
          body: body,
        );
      },
    );
  }
}

class _DeviceDetailUiState {
  const _DeviceDetailUiState({
    required this.status,
    required this.isRemoteGuest,
    required this.paramsLoading,
    required this.isInavMsp,
    required this.autopilotLabel,
    required this.protocol,
    required this.firmwareDisplay,
    required this.systemId,
  });

  final ConnectionStatus status;
  final bool isRemoteGuest;
  final bool paramsLoading;
  final bool isInavMsp;
  final String autopilotLabel;
  final ProtocolType protocol;
  final String firmwareDisplay;
  final String systemId;

  factory _DeviceDetailUiState.from(TelemetryProvider p) {
    final t = p.telemetryData;
    return _DeviceDetailUiState(
      status: p.connectionService.status,
      isRemoteGuest: p.connectionService.isRemoteAssistGuestConnected,
      paramsLoading: p.isFcParamsLoadingForUi,
      isInavMsp: DeviceDetailScreen._isInavMspLink(p),
      autopilotLabel: p.autopilotDisplayLabel,
      protocol: p.currentProtocol,
      firmwareDisplay: t.firmwareDisplay ?? '--',
      systemId: '${t.systemId}',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _DeviceDetailUiState &&
          runtimeType == other.runtimeType &&
          status == other.status &&
          isRemoteGuest == other.isRemoteGuest &&
          paramsLoading == other.paramsLoading &&
          isInavMsp == other.isInavMsp &&
          autopilotLabel == other.autopilotLabel &&
          protocol == other.protocol &&
          firmwareDisplay == other.firmwareDisplay &&
          systemId == other.systemId;

  @override
  int get hashCode => Object.hash(
        status,
        isRemoteGuest,
        paramsLoading,
        isInavMsp,
        autopilotLabel,
        protocol,
        firmwareDisplay,
        systemId,
      );
}

/// 参数同步：紧凑横条（MAVLink 环形进度 / 4G 按需说明）。
/// 由本组件统一决定「是否占位」并自带底部间距，加载完成时整条（含间距）
/// 返回 SizedBox.shrink()，避免在页面顶部留下空白卡片框。
class _CompactParamSyncBar extends StatelessWidget {
  const _CompactParamSyncBar({
    required this.onOpenFlightControl,
    required this.bottomGap,
  });

  final VoidCallback onOpenFlightControl;
  final double bottomGap;

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, (bool, bool, bool, ProtocolType, bool)>(
      selector: (_, p) => (
        p.connectionService.isDtuLink,
        p.isFcParamsLoadingForUi,
        p.isCrsfProtocol,
        p.currentProtocol,
        p.parameters.isNotEmpty,
      ),
      builder: (context, linkState, _) {
        final isDtuLink = linkState.$1;
        final paramsLoading = linkState.$2;
        final isCrsf = linkState.$3;
        final protocol = linkState.$4;
        final hasParams = linkState.$5;

        Widget? bar;
        if (isCrsf) {
          bar = null;
        } else if (protocol == ProtocolType.msp) {
          bar = _InavMspHintBar(onOpenFlightControl: onOpenFlightControl);
        } else if (isDtuLink && !paramsLoading) {
          bar = _DtuParamHintBar(onOpenFlightControl: onOpenFlightControl);
        } else if (!paramsLoading && hasParams) {
          // MAVLink 参数已加载完成：进度条不占位，数量在底部元信息行展示。
          bar = null;
        } else {
          bar = const _MavlinkParamSyncBar();
        }
        if (bar == null) return const SizedBox.shrink();
        return Padding(
          padding: EdgeInsets.only(bottom: bottomGap),
          child: bar,
        );
      },
    );
  }
}

class _MavlinkParamSyncBar extends StatelessWidget {
  const _MavlinkParamSyncBar();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    const ringSize = 40.0;
    const accent = AgcPalette.system;

    // 卡片外壳放进 builder：加载完成时不构建 Container，避免留下空白边框。
    return Selector<
        TelemetryProvider,
        (bool, double, int, int?, int, ParamSyncStage, String?, String?)>(
      selector: (_, p) {
        final loading = p.isFcParamsLoadingForUi;
        final progress = p.isLoadingParameters
            ? p.parameterLoadProgress
            : (p.isDtuCloudLink ? p.fcScreenParamLoadProgress : 0.0);
        return (
          loading,
          progress,
          p.parameterSyncLoadedCount,
          p.parameterSyncTotalCount,
          p.parameters.length,
          p.paramSyncStage,
          p.paramPckFallbackReason,
          p.ftpRetryNote,
        );
      },
      shouldRebuild: (a, b) {
        if (a.$1 != b.$1) return true;
        // 阶段切换（进入/退出 param.pck 下载）必须立刻换文案。
        if (a.$6 != b.$6) return true;
        // 快速路径失败原因出现/清除时也要立即重建，别让进度条静默倒退。
        if (a.$7 != b.$7) return true;
        // 进入/退出重试时立刻换文案：数字会停在原地，只有这句话能说明还活着。
        if (a.$8 != b.$8) return true;
        if (a.$1 || b.$1) {
          if ((a.$2 * 100).floor() != (b.$2 * 100).floor()) return true;
          return a.$3 != b.$3 || a.$4 != b.$4;
        }
        return a.$5 != b.$5;
      },
      builder: (context, state, _) {
        final loading = state.$1;
        final progress = state.$2;
        final loaded = state.$3;
        final total = state.$4;
        final paramCount = state.$5;
        final stage = state.$6;
        final fallbackReason = state.$7;
        final retryNote = state.$8;
        final ready = !loading && paramCount > 0;

        if (ready) {
          // 参数已加载完成：数量并入底部元信息行，这里零占位。
          return const SizedBox.shrink();
        }

        // 还没开始拉、参数也是 0：不要挂一个空转圈。
        // 蓝牙连上后会自动拉参数文件，开始后 loading 会变成 true。
        final cs = ConnectionService();
        final bleIdleNoParams = !loading &&
            paramCount == 0 &&
            cs.currentType == ConnectionType.bluetooth &&
            !cs.isClassicBluetooth;
        if (bleIdleNoParams) {
          return const SizedBox.shrink();
        }

        String message;
        Widget ring;
        String? ftpBase;
        var ftpTarget = 0.0;
        if (loading) {
          final pct = (progress * 100).round().clamp(0, 100);
          // 快速路径失败后明确标注已切换逐条读取，避免用户以为进度倒退是卡死。
          final fallbackPrefix =
              (stage == ParamSyncStage.paramList && fallbackReason != null)
                  ? '${AppText.tr('参数文件失败，逐条读取', 'File failed, per-parameter read')}'
                      '${_shortFallback(fallbackReason!)} · '
                  : '';
          if (stage == ParamSyncStage.ftpDownload) {
            // param.pck 快速路径：进度来自 MAVFTP 下载回调。
            // 数字由下面的 TweenAnimationBuilder 平滑推进，这里只放文案骨架。
            message = _localText(
              context,
              zh: AppText.tr('正在读取飞控参数文件', 'Reading parameter file'),
              en: 'Reading parameter file',
            );
            ftpBase = message;
            ftpTarget = progress.clamp(0.0, 1.0);
          } else if (total != null && total > 0) {
            message = '$fallbackPrefix${l10n.parameterLoadingProgress('$pct')} '
                '($loaded/$total)';
          } else if (loaded > 0) {
            message = '$fallbackPrefix${l10n.parameterLoadingProgress('$pct')} '
                '($loaded)';
          } else {
            message = '$fallbackPrefix${l10n.loadingParameters}';
          }
          ring = ParameterLoadCircularIndicator(
            size: ringSize,
            strokeWidth: 4,
            color: accent,
          );
        } else {
          // 链路已建立时不能说"等待飞控响应"——那会让用户以为飞控不回包。
          // 真正在等的是心跳/参数请求排队，文案要如实描述。
          final linkUp = ConnectionService().isConnected;
          message = linkUp
              ? _localText(
                  context,
                  zh: AppText.ui('正在同步飞控信息…'),
                  en: 'Syncing flight controller…',
                )
              : _localText(
                  context,
                  zh: AppText.ui('等待飞控响应…'),
                  en: 'Waiting for flight controller…',
                );
          ring = SizedBox(
            width: ringSize,
            height: ringSize,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: accent,
              backgroundColor: AgcSurface.line(context),
            ),
          );
        }

        if (ftpBase != null) {
          // burst 是按轮推进的：真实进度常常「停 3 秒 → 跳 20%」，
          // 直接把原始值写进文案就是一卡一卡。这里每帧向前逼近目标值，
          // 让 11% → 36% 变成一段连续爬升。
          return ApproachingProgress(
            target: ftpTarget,
            builder: (context, anim) {
              final pct = (anim * 100).round().clamp(0, 100);
              return _buildParamLoadBar(
                context,
                ring: ring,
                message: retryNote == null
                    ? '$ftpBase… $pct%'
                    : '$ftpBase · $retryNote… $pct%',
                loading: loading,
              );
            },
          );
        }

        return _buildParamLoadBar(
          context,
          ring: ring,
          message: message,
          loading: loading,
        );
      },
    );
  }

  Widget _buildParamLoadBar(
    BuildContext context, {
    required Widget ring,
    required String message,
    required bool loading,
  }) {
        return Container(
          decoration: AgcSurface.sectionCard(context, radius: AgcRadius.md),
          padding: const EdgeInsets.symmetric(
            horizontal: AgcSpacing.sm,
            vertical: AgcSpacing.xs + 2,
          ),
          child: Row(
            children: [
              ring,
              const SizedBox(width: AgcSpacing.sm),
              Expanded(
                child: Text(
                  message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AgcSurface.textSecondary(context),
                    fontSize: AgcType.caption,
                  ),
                ),
              ),
              if (loading)
                TextButton.icon(
                  onPressed: () =>
                      context.read<TelemetryProvider>().cancelParameterLoad(),
                  icon: const Icon(Icons.close, size: 16),
                  label: Text(
                    _localText(context,
                        zh: AppText.tr('取消加载', 'Cancel loading'),
                        en: 'Cancel'),
                  ),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AgcSpacing.sm,
                    ),
                  ),
                ),
            ],
          ),
        );
  }
}

class _InavMspHintBar extends StatelessWidget {
  const _InavMspHintBar({required this.onOpenFlightControl});

  final VoidCallback onOpenFlightControl;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final accent = AgcPalette.flightControl;
    return Selector<TelemetryProvider, ProtocolType>(
      selector: (_, p) => p.connectionService.detectedProtocol,
      builder: (context, cs, _) {
        final recognized = cs == ProtocolType.msp;
        final message = recognized
            ? _localText(
                context,
                zh: AppText.ui('已识别 INAV/MSP，请进入飞控设置'),
                en: 'INAV/MSP detected — open flight control settings',
              )
            : _localText(
                context,
                zh: AppText.ui('INAV 使用 MSP 协议，无需等待 MAVLink 参数'),
                en: 'INAV uses MSP — no MAVLink param sync needed',
              );

        return Container(
          decoration: AgcSurface.sectionCard(context, radius: AgcRadius.md),
          padding: const EdgeInsets.symmetric(
            horizontal: AgcSpacing.sm,
            vertical: AgcSpacing.xs + 2,
          ),
          child: Row(
            children: [
              Icon(
                recognized
                    ? Icons.check_circle_outline
                    : Icons.memory_outlined,
                size: 18,
                color: recognized ? AgcPalette.mission : accent,
              ),
              const SizedBox(width: AgcSpacing.sm),
              Expanded(
                child: Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AgcSurface.textSecondary(context),
                    fontSize: AgcType.caption,
                    height: 1.25,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: onOpenFlightControl,
                child: Text(l10n.flightControlSettings),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DtuParamHintBar extends StatelessWidget {
  const _DtuParamHintBar({required this.onOpenFlightControl});

  final VoidCallback onOpenFlightControl;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final accent = AgcSurface.accent(context);

    return Container(
      decoration: AgcSurface.sectionCard(context, radius: AgcRadius.md),
      padding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.sm,
        vertical: AgcSpacing.xs + 2,
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_outlined, size: 18, color: accent),
          const SizedBox(width: AgcSpacing.sm),
          Expanded(
            child: Text(
              l10n.dtuFcAllParamsHint,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AgcSurface.textSecondary(context),
                fontSize: AgcType.caption,
                height: 1.25,
              ),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: onOpenFlightControl,
            child: Text(l10n.flightControlSettings),
          ),
        ],
      ),
    );
  }
}

/// 任务入口：等高紧凑卡片，宽屏并排。
class _CompactMissionTile extends StatelessWidget {
  const _CompactMissionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.enabled,
    required this.onTap,
    this.emphasized = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final bool enabled;
  final VoidCallback onTap;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AgcRadius.md),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AgcRadius.md),
            border: Border.all(
              color: accent.withValues(alpha: enabled ? 0.4 : 0.15),
            ),
            color: emphasized && enabled
                ? accent.withValues(alpha: 0.08)
                : AgcSurface.panel(context).withValues(alpha: 0.96),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AgcSpacing.sm,
              vertical: AgcSpacing.sm,
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AgcRadius.sm),
                    color: accent.withValues(alpha: enabled ? 0.12 : 0.06),
                    border: Border.all(
                      color: accent.withValues(alpha: enabled ? 0.35 : 0.12),
                    ),
                  ),
                  child: Icon(icon, color: accent, size: 20),
                ),
                const SizedBox(width: AgcSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AgcSurface.textPrimary(context),
                          fontSize: AgcType.body,
                          fontWeight: AgcType.semibold,
                        ),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AgcSurface.textSecondary(context),
                          fontSize: AgcType.caption,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: enabled
                      ? AgcSurface.textSecondary(context)
                      : AgcSurface.textTertiary(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 底部元信息：连接描述 · 协议 · 飞控 · 固件 · System ID · 参数数。
/// 独立 Selector 且加载中恒返回 0，避免每收到一个参数就重建整行。
class _CompactMetaLine extends StatelessWidget {
  const _CompactMetaLine({
    required this.connectionDesc,
    required this.autopilotLabel,
    required this.protocol,
    required this.firmware,
    required this.systemId,
  });

  final String? connectionDesc;
  final String autopilotLabel;
  final ProtocolType protocol;
  final String firmware;
  final String systemId;

  static String _protocolText(ProtocolType p) {
    switch (p) {
      case ProtocolType.msp:
        return 'MSP';
      case ProtocolType.mavlink2:
        return 'MAVLink2';
      case ProtocolType.mavlink:
        return 'MAVLink1';
      case ProtocolType.crsf:
        return 'CRSF';
      case ProtocolType.unknown:
        return '--';
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Selector<TelemetryProvider, int>(
      selector: (_, p) =>
          p.isFcParamsLoadingForUi ? 0 : p.parameters.length,
      shouldRebuild: (a, b) => a != b,
      builder: (context, paramCount, _) {
        final paramValue = paramCount > 0 ? '$paramCount' : '--';
        final items = <String>[
          '${l10n.connectionSettings}: ${connectionDesc ?? '--'}',
          '${AppText.tr('协议', 'Protocol')}: ${_protocolText(protocol)}',
          '${AppText.tr('飞控', 'Autopilot')}: $autopilotLabel',
          '${l10n.firmwareVersion}: $firmware',
          'System ID: $systemId',
          '${AppText.tr('参数', 'Params')}: $paramValue',
        ];
        final style = TextStyle(
          color: AgcSurface.textTertiary(context),
          fontSize: AgcType.caption,
          height: 1.35,
        );
        return Wrap(
          spacing: AgcSpacing.xs + 2,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Text('·', style: style),
              Text(
                items[i],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ],
          ],
        );
      },
    );
  }
}

/// 副标题：BLE 会话处于「建链/发现服务/等待重连」时显示细分阶段，
/// 其余时候退回原来的「蓝牙 · MAC」描述。竞品就是靠这一步降低等待焦虑。
class _PhaseAwareSubtitle extends StatelessWidget {
  const _PhaseAwareSubtitle({
    required this.fallback,
    required this.isPhone,
  });

  final String fallback;
  final bool isPhone;

  @override
  Widget build(BuildContext context) {
    final cs = ConnectionService();
    if (cs.currentType != ConnectionType.bluetooth ||
        cs.isClassicBluetooth) {
      return _buildText(context, fallback, null);
    }
    return ValueListenableBuilder<BleSessionPhase>(
      valueListenable: cs.bleStatus.phase,
      builder: (context, phase, _) {
        return ValueListenableBuilder<int>(
          valueListenable: cs.bleStatus.reconnectAttempt,
          builder: (context, attempt, __) {
            final busy = phase.isBusy ||
                phase == BleSessionPhase.reconnectWait;
            if (!busy) return _buildText(context, fallback, null);
            final zh = Localizations.localeOf(context)
                .languageCode
                .startsWith('zh');
            return _buildText(
              context,
              phase.label(zh: zh, reconnectAttempt: attempt),
              phase == BleSessionPhase.reconnectWait
                  ? AgcStatus.warning
                  : AgcStatus.info,
            );
          },
        );
      },
    );
  }

  Widget _buildText(BuildContext context, String text, Color? color) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: isPhone ? AgcType.caption : 11,
        color: color ?? AgcSurface.textTertiary(context),
      ),
    );
  }
}

String _shortFallback(String reason) {
  final compact = reason.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (compact.isEmpty) return '';
  final cut = compact.length > 42 ? compact.substring(0, 42) : compact;
  return '（$cut）';
}
