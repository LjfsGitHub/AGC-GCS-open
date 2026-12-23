import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../config/app_theme.dart';
import '../models/ardupilot_motor_layout.dart';
import '../models/frame_parameter_config.dart';
import '../providers/telemetry_provider.dart';
import '../utils/custom_alert.dart';
import '../services/connection_service.dart';
import '../protocol/mavlink_command_builder.dart';
import '../providers/telemetry_provider.dart';
import '../utils/param_import_arming_helper.dart';
import 'package:provider/provider.dart';
import '../firmware/firmware_plugin_registry.dart';
import '../protocol/mavlink_command_builder.dart';
import '../utils/app_text.dart';
import '../utils/config_data_i18n.dart';
import '../theme/agc_tokens.dart';

enum _CopterLeftPanelVariant {
  /// 宽屏 Row：右侧竖线分隔
  desktopSide,

  /// 窄屏 Row：固定左栏宽度，右侧竖线分隔
  mobileSide,

  /// 窄屏 Column：底部分隔线（图示在上）
  stackedTop,
}

/// 多旋翼机架Parameter configuration对话框
///
/// 与固定翼 FrameParameterConfigDialog 流程对齐：左侧机架图+描述，右侧尺寸选择+预设参数展示+Apply；
/// Apply时先写 FRAME_CLASS/FRAME_TYPE → 保存 EEPROM → 重启 → 重连后写剩余参数，带等待 UI。
class CopterFrameParameterConfigDialog extends StatefulWidget {
  final FlightControllerModel fcModel;
  final CopterFrameType frameType;
  final String frameTypeName;
  final String imagePath;
  final String description;
  final CopterSizeCategory initialSize;
  final TelemetryProvider provider;
  final Future<bool> Function(String, double) setParameterSync;
  final Future<void> Function()? saveParametersToEeprom;

  const CopterFrameParameterConfigDialog({
    super.key,
    required this.fcModel,
    required this.frameType,
    required this.frameTypeName,
    required this.imagePath,
    required this.description,
    this.initialSize = CopterSizeCategory.medium,
    required this.provider,
    required this.setParameterSync,
    this.saveParametersToEeprom,
  });

  @override
  State<CopterFrameParameterConfigDialog> createState() =>
      _CopterFrameParameterConfigDialogState();
}

class _CopterFrameParameterConfigDialogState
    extends State<CopterFrameParameterConfigDialog> {
  static const _saveToEepromWaitAfter = Duration(milliseconds: 2500);

  CopterSizeCategory _selectedSize = CopterSizeCategory.medium;
  bool _isApplying = false;
  bool _isWaitingForReboot = false;
  double? _secondBatchProgress;
  String? _secondBatchLabel;
  ({double? original, double? intended})? _armingRudderToRestore;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    _selectedSize = widget.initialSize;
  }

  @override
  void dispose() {
    widget.provider.setSuppressAutoParamRequest(false);
    widget.provider.setSuppressLockStateUpdate(false);
    super.dispose();
  }

  bool get _isCoaxialFrame =>
      widget.frameType == CopterFrameType.octaQuad ||
      widget.frameType == CopterFrameType.octaQuadX ||
      widget.frameType == CopterFrameType.y6 ||
      widget.frameType == CopterFrameType.y6B ||
      widget.frameType == CopterFrameType.y6F;

  /// 等待飞控重启后重连，再写剩余参数
  void _waitForRebootThenApplyRemaining(
    CopterFrameParameterConfig config,
    int phase1SuccessCount,
    int phase1FailCount,
  ) {
    unawaited(_runWaitForRebootThenApplyRemaining(
      config,
      phase1SuccessCount,
      phase1FailCount,
    ));
  }

  Future<void> _runWaitForRebootThenApplyRemaining(
    CopterFrameParameterConfig config,
    int phase1SuccessCount,
    int phase1FailCount,
  ) async {
    final connectionService = ConnectionService();
    final provider = widget.provider;
    provider.setSuppressAutoParamRequest(true);
    provider.setSuppressLockStateUpdate(true);

    void abortReconnectFailed() {
      provider.setSuppressAutoParamRequest(false);
      provider.setSuppressLockStateUpdate(false);
      if (!mounted) return;
      setState(() {
        _isWaitingForReboot = false;
      });
      CustomAlert.showWarning(
        context,
        _t(
            zh: AppText.ui('自动重连未成功，请手动重新连接飞控（在连接设置中操作），连接成功后重新应用机架参数。'),
            en: 'Auto reconnection failed. Please reconnect FC manually in connection settings, then apply the frame parameters again.'),
        duration: const Duration(seconds: 5),
      );
      Navigator.of(context).pop(false);
    }

    // 等待飞控真正重启完成：统一重连任务（Windows USB 主动关旧串口）+ 重启后的新 HEARTBEAT。
    // 不能只看 isConnected：FRAME_CLASS/FRAME_TYPE 改动后飞控可能自行重启，
    // 重启期间链路句柄仍“已连接”，提前写第二批会全部落到重启中的飞控上。
    final ready = await provider.waitForFcRebootAndReady(
      reconnectTimeout: const Duration(seconds: 45),
      heartbeatTimeout: const Duration(seconds: 15),
      postHeartbeatDelay: const Duration(seconds: 5),
      keepAutoParamSuppressed: true,
      keepLockStateSuppressed: true,
      onFirstHeartbeat: () {
        if (connectionService.isConnected) {
          final h = provider.resolveMavlinkAutopilotCommandTarget();
          MavlinkCommandBuilder.sendForceDisarmCommand(
              connectionService, h.$1, h.$2);
        }
      },
    );
    if (!mounted) return;
    if (!ready) {
      abortReconnectFailed();
      return;
    }
    provider.clearArmedStateForParamImport();
    setState(() {
      _secondBatchProgress = 0.0;
      _secondBatchLabel = AppText.ui('正在导入剩余参数…');
    });
    final (phase2Success, phase2Fail) = await _applyRemainingParameters(
      config,
      onProgress: (current, total) {
        if (mounted) {
          setState(() {
            _secondBatchProgress = total > 0 ? current / total : 1.0;
            _secondBatchLabel = '$current / $total';
          });
        }
      },
    );
    final totalSuccess = phase1SuccessCount + phase2Success;
    final totalFail = phase1FailCount + phase2Fail;
    if (mounted) {
      setState(() {
        _secondBatchProgress = null;
        _secondBatchLabel = null;
      });
      await widget.saveParametersToEeprom?.call();
      await Future.delayed(_saveToEepromWaitAfter);
    }
    provider.setSuppressAutoParamRequest(false);
    if (!mounted) return;
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;
    final rebootResult = await MavlinkCommandBuilder.sendRebootCommand(
      connectionService,
      targetSystem,
      targetComponent,
    );
    if (!rebootResult) {
      final restoreVal = _armingRudderToRestore?.intended ??
          _armingRudderToRestore?.original;
      if (restoreVal != null && connectionService.isConnected) {
        await ParamImportArmingHelper.restoreArmingRudderAfterImport(
          connectionService,
          targetSystem,
          targetComponent,
          restoreVal,
        );
      }
      provider.setSuppressLockStateUpdate(false);
      if (mounted) {
        setState(() => _isWaitingForReboot = false);
        CustomAlert.showWarning(
          context,
          _t(
              zh: '${AppText.ui('参数设置完成！成功: ')}${totalSuccess}${AppText.ui('，失败: ')}${totalFail}${AppText.ui('（重启命令未确认，请检查飞控是否已重启；若未重启请手动重启）')}',
              en: 'Parameter setup completed! Success: $totalSuccess, Failed: $totalFail (Reboot not confirmed, please check whether the FC has rebooted; reboot manually if not)'),
          duration: const Duration(seconds: 4),
        );
        Navigator.of(context).pop(true);
      }
      return;
    }
    if (!mounted) return;
    // 二次重启：等到重启后的新 HEARTBEAT 再刷新参数
    final ready2 = await provider.waitForFcRebootAndReady(
      reconnectTimeout: const Duration(seconds: 45),
      heartbeatTimeout: const Duration(seconds: 15),
      postHeartbeatDelay: const Duration(seconds: 1),
      keepAutoParamSuppressed: false,
      keepLockStateSuppressed: true,
      onFirstHeartbeat: () {
        if (connectionService.isConnected) {
          final h = provider.resolveMavlinkAutopilotCommandTarget();
          MavlinkCommandBuilder.sendForceDisarmCommand(
              connectionService, h.$1, h.$2);
        }
      },
    );
    if (!mounted) return;
    if (!ready2) {
      provider.setSuppressLockStateUpdate(false);
      setState(() => _isWaitingForReboot = false);
      CustomAlert.showWarning(
        context,
        _t(
            zh: AppText.ui('自动重连未成功，请手动重新连接飞控（在连接设置中操作），连接成功后刷新参数。'),
            en: 'Auto reconnection failed. Please reconnect FC manually in connection settings, then refresh parameters after connection succeeds.'),
        duration: const Duration(seconds: 5),
      );
      Navigator.of(context).pop(true);
      return;
    }
    final restoreVal =
        _armingRudderToRestore?.intended ?? _armingRudderToRestore?.original;
    if (restoreVal != null) {
      final fcR = provider.resolveMavlinkAutopilotCommandTarget();
      await ParamImportArmingHelper.restoreArmingRudderAfterImport(
        connectionService,
        fcR.$1,
        fcR.$2,
        restoreVal,
      );
    }
    await Future.delayed(const Duration(seconds: 1));
    if (!mounted) return;
    provider.setSuppressLockStateUpdate(false);
    provider.requestParameterList();
    setState(() => _isWaitingForReboot = false);
    CustomAlert.showSuccess(
      context,
      _t(
          zh: '${AppText.ui('参数设置完成！成功: ')}${totalSuccess}${AppText.ui('，失败: ')}${totalFail}',
          en: 'Parameter setup completed! Success: $totalSuccess, Failed: $totalFail'),
      duration: const Duration(seconds: 3),
    );
    Navigator.of(context).pop(true);
  }

  Future<(int, int)> _applyRemainingParameters(
    CopterFrameParameterConfig config, {
    void Function(int current, int total)? onProgress,
  }) async {
    int successCount = 0;
    int failCount = 0;
    final allParams = config.getAllParameters(
      _selectedSize,
      firmwareVersion: widget.provider.telemetryData.firmwareVersion,
      fcParameters: widget.provider.parameters,
    );
    final baseKeys = {'FRAME_CLASS', 'FRAME_TYPE'};
    final remaining =
        allParams.entries.where((e) => !baseKeys.contains(e.key)).toList();
    int step = 0;
    final total = remaining.length;
    for (final entry in remaining) {
      try {
        final ok = await widget.setParameterSync(entry.key, entry.value);
        if (ok) successCount++;
        await Future.delayed(const Duration(milliseconds: 100));
      } catch (_) {
        failCount++;
      }
      step++;
      onProgress?.call(step, total);
    }
    return (successCount, failCount);
  }

  Future<void> _applyParameters() async {
    if (!widget.provider.isConnected) {
      CustomAlert.showError(
        context,
        _t(
            zh: AppText.ui('未连接到飞控，无法设置参数'),
            en: 'Not connected to FC, unable to set parameters'),
        duration: const Duration(seconds: 2),
      );
      return;
    }

    final config = CopterFrameParameterPreset.getConfig(
      fcModel: widget.fcModel,
      frameType: widget.frameType,
    );
    if (config == null) {
      CustomAlert.showError(context,
          _t(zh: '无法获取参数配置', en: 'Unable to get parameter configuration'),
          duration: const Duration(seconds: 2));
      return;
    }

    setState(() => _isApplying = true);

    try {
      final connectionService = ConnectionService();
      final fcT = widget.provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;
      final allParams = config.getAllParameters(
        _selectedSize,
        firmwareVersion: widget.provider.telemetryData.firmwareVersion,
        fcParameters: widget.provider.parameters,
      );
      _armingRudderToRestore =
          await ParamImportArmingHelper.suppressArmingRudderBeforeImport(
        connectionService,
        targetSystem,
        targetComponent,
        widget.provider.parameters,
        [allParams],
      );
      await ParamImportArmingHelper.suppressArmingRequireBeforeImport(
        connectionService,
        targetSystem,
        targetComponent,
        widget.provider.parameters,
        [allParams],
      );
      if (connectionService.isConnected &&
          widget.saveParametersToEeprom != null) {
        await widget.saveParametersToEeprom!();
        await Future.delayed(_saveToEepromWaitAfter);
      }

      int successCount = 0;
      int failCount = 0;

      // Phase1: 只写 FRAME_CLASS、FRAME_TYPE（会触发飞控重启）
      for (final key in ['FRAME_CLASS', 'FRAME_TYPE']) {
        final v = config.baseParameters[key];
        if (v is num) {
          try {
            final ok = await widget.setParameterSync(key, v.toDouble());
            if (ok) successCount++;
            await Future.delayed(const Duration(milliseconds: 150));
          } catch (_) {
            failCount++;
          }
        }
      }

      await widget.saveParametersToEeprom?.call();
      await Future.delayed(_saveToEepromWaitAfter);

      if (!connectionService.isConnected) {
        if (mounted) {
          if (!mounted) return;
          setState(() => _isApplying = false);
          CustomAlert.showError(
              context,
              _t(
                  zh: AppText.ui('未连接，无法发送重启命令'),
                  en: 'Not connected, cannot send reboot command'),
              duration: const Duration(seconds: 2));
        }
        return;
      }

      final rebootResult = await MavlinkCommandBuilder.sendRebootCommand(
        connectionService,
        targetSystem,
        targetComponent,
      );
      if (!rebootResult || !mounted) {
        if (mounted) {
          final restoreVal = _armingRudderToRestore?.intended ??
              _armingRudderToRestore?.original;
          if (restoreVal != null && connectionService.isConnected) {
            await ParamImportArmingHelper.restoreArmingRudderAfterImport(
              connectionService,
              targetSystem,
              targetComponent,
              restoreVal,
            );
          }
          if (!mounted) return;
          setState(() => _isApplying = false);
          CustomAlert.showSuccess(
            context,
            _t(
                zh: '${AppText.ui('参数设置成功！成功: ')}${successCount}${AppText.ui('，失败: ')}${failCount}${!rebootResult ? '（重启命令发送失败，请手动重启）' : ''}',
                en: 'Parameter setup succeeded! Success: $successCount, Failed: $failCount${!rebootResult ? ' (Reboot command failed, please reboot manually)' : ''}'),
            duration: const Duration(seconds: 2),
          );
          Navigator.of(context).pop(true);
        }
        return;
      }

      setState(() {
        _isApplying = false;
        _isWaitingForReboot = true;
      });
      _waitForRebootThenApplyRemaining(config, successCount, failCount);
    } catch (e) {
      if (mounted) {
        setState(() => _isApplying = false);
        CustomAlert.showError(
          context,
          _t(zh: '参数设置失败: $e', en: 'Parameter setting failed: $e'),
          duration: const Duration(seconds: 3),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final telemetry =
        Provider.of<TelemetryProvider>(context, listen: false).telemetryData;
    if (telemetry.autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      final glass = FrostedGlassTheme.of(context);
      return AlertDialog(
        backgroundColor: glass.controlBackground,
        title: Text(AppText.tr('PX4 不支持此入口', 'Not supported on PX4')),
        content: Text(AppText.tr('PX4 机架配置请使用 SYS_AUTOSTART 选择，或在“全部参数”中编辑相关参数。', 'On PX4, select the frame with SYS_AUTOSTART or edit the related parameters under All Parameters.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(AppText.tr('确定', 'OK'))),
        ],
      );
    }

    final config = CopterFrameParameterPreset.getConfig(
      fcModel: widget.fcModel,
      frameType: widget.frameType,
    );

    if (config == null) {
      final glass = FrostedGlassTheme.of(context);
      final isDark = Theme.of(context).brightness == Brightness.dark;
      return AlertDialog(
        backgroundColor: isDark ? glass.controlBackground : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(_t(zh: '错误', en: 'Error'),
            style: const TextStyle(color: Colors.red)),
        content: Text(
          _t(zh: '无法获取参数配置', en: 'Unable to get parameter configuration'),
          style: TextStyle(color: glass.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(_t(zh: '关闭', en: 'Close'),
                style: TextStyle(color: glass.textPrimary)),
          ),
        ],
      );
    }

    final glass = FrostedGlassTheme.of(context);

    return Scaffold(
      backgroundColor: glass.panelBackground,
      appBar: AppBar(
        backgroundColor: glass.panelBackground,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: glass.iconColor),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.frameTypeName,
              style: TextStyle(
                color: glass.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              _t(zh: '多旋翼机架参数配置', en: 'Copter frame parameter configuration'),
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: AgcType.bodySmall,
              ),
            ),
          ],
        ),
      ),
      body: _isWaitingForReboot
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_secondBatchProgress != null &&
                      _secondBatchProgress! >= 0 &&
                      _secondBatchProgress! <= 1) ...[
                    LinearProgressIndicator(value: _secondBatchProgress),
                    if (_secondBatchLabel != null &&
                        _secondBatchLabel!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _secondBatchLabel!,
                          style: TextStyle(
                            color: glass.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                  ] else
                    const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 24),
                      ],
                    ),
                  Text(
                    _secondBatchProgress != null
                        ? _t(
                            zh: '正在自动导入剩余参数…',
                            en: 'Importing remaining parameters...')
                        : _t(
                            zh: '飞控正在重启，请稍候…',
                            en: 'FC is rebooting, please wait...'),
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _secondBatchProgress != null
                        ? _t(
                            zh: '导入完成后将自动保存并二次重启',
                            en:
                                'After import, parameters will be saved and FC will reboot again automatically')
                        : _t(
                            zh: '重启后将自动继续设置剩余参数',
                            en: 'After reboot, remaining parameters will continue automatically'),
                    style: TextStyle(
                      color: glass.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final h = constraints.maxHeight;

                // 桌面宽屏：左栏比例宽度
                if (w >= 980) {
                  final leftPanelWidth = (w * 0.28).clamp(250.0, 340.0);
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildLeftPanel(
                        width: leftPanelWidth,
                        variant: _CopterLeftPanelVariant.desktopSide,
                      ),
                      Expanded(child: _buildRightPanel(config)),
                    ],
                  );
                }

                // 手机/窄屏：在足够高度且右侧参数区够宽时仍用左图右文
                final leftNarrow = (w * 0.33).clamp(110.0, 152.0);
                const minParamColumnWidth = 232.0;
                final sideBySideEligible = w >= 600 || (w >= 360 && h >= 560);
                final useMobileSideBySide = sideBySideEligible &&
                    (w - leftNarrow) >= minParamColumnWidth;

                if (useMobileSideBySide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: leftNarrow,
                        child: _buildLeftPanel(
                          width: leftNarrow,
                          variant: _CopterLeftPanelVariant.mobileSide,
                        ),
                      ),
                      Expanded(child: _buildRightPanel(config)),
                    ],
                  );
                }

                // 极窄或高度不足：上图下文
                final leftPanelHeight = math.min(
                  380.0,
                  math.max(260.0, h * 0.42),
                );
                return Column(
                  children: [
                    SizedBox(
                      height: leftPanelHeight,
                      child: _buildLeftPanel(
                        variant: _CopterLeftPanelVariant.stackedTop,
                      ),
                    ),
                    Expanded(child: _buildRightPanel(config)),
                  ],
                );
              },
            ),
    );
  }

  Widget _buildLeftPanel({
    double? width,
    _CopterLeftPanelVariant variant = _CopterLeftPanelVariant.desktopSide,
  }) {
    final glass = FrostedGlassTheme.of(context);
    final stackedTop = variant == _CopterLeftPanelVariant.stackedTop;
    final mobileSide = variant == _CopterLeftPanelVariant.mobileSide;
    final edge = mobileSide ? 8.0 : 16.0;
    final captionFontSize = mobileSide ? 10.0 : 11.0;
    final descFontSize = mobileSide ? 11.0 : 12.0;

    final legendBlock = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.sync,
                size: mobileSide ? 12 : 14, color: glass.textSecondary),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                _isCoaxialFrame
                    ? _t(
                        zh: '左图箭头表示同轴电机旋向（U=上层，L=下层）',
                        en:
                            'Arrows in the left diagram indicate coaxial motor rotation (U = upper, L = lower)')
                    : _t(
                        zh: AppText.ui('左图箭头表示电机旋向'),
                        en: 'Arrows in the left diagram indicate motor rotation'),
                maxLines: stackedTop ? 2 : 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: glass.textSecondary,
                  fontSize: captionFontSize,
                ),
              ),
            ),
          ],
        ),
        if (_isCoaxialFrame) ...[
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildCoaxLegendBadge('U', const Color(0xFFFFB74D)),
              const SizedBox(width: 4),
              _buildCoaxLegendBadge('L', const Color(0xFFBA68C8)),
            ],
          ),
        ],
      ],
    );

    final descriptionBox = Container(
      padding: EdgeInsets.all(mobileSide ? 8 : 12),
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
      ),
      child: Text(
        widget.description,
        style: TextStyle(
          color: glass.textSecondary,
          fontSize: descFontSize,
          height: 1.45,
        ),
      ),
    );

    final diagram = Container(
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
      ),
      child: _buildMotorRotationDiagram(),
    );

    Widget body;
    if (mobileSide) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 52,
            child: diagram,
          ),
          legendBlock,
          const SizedBox(height: 8),
          Expanded(
            flex: 48,
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: descriptionBox,
            ),
          ),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: diagram),
          legendBlock,
          SizedBox(height: stackedTop ? 12 : 16),
          descriptionBox,
        ],
      );
    }

    return Container(
      width: stackedTop ? null : (width ?? 300),
      padding: EdgeInsets.all(edge),
      decoration: BoxDecoration(
        border: Border(
          right: stackedTop
              ? BorderSide.none
              : BorderSide(
                  color: glass.panelBorder.withValues(alpha: 0.4),
                  width: 1,
                ),
          bottom: stackedTop
              ? BorderSide(
                  color: glass.panelBorder.withValues(alpha: 0.35),
                  width: 1,
                )
              : BorderSide.none,
        ),
      ),
      child: body,
    );
  }

  /// 电机通道分配：横向紧凑展示 Mx→Sx（旋向由左图箭头标注）
  Widget _buildMotorPwmAllocationSection(CopterFrameParameterConfig config) {
    final glass = FrostedGlassTheme.of(context);
    final channels = config.servoChannels;
    if (channels.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: glass.controlBackground,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: glass.panelBorder.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _t(zh: '电机通道分配', en: 'Motor channel mapping'),
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              LayoutBuilder(
                builder: (context, constraints) {
                  final mappingText = channels.map((ch) {
                    final motorNum = ch.function - 32; // 33→Motor1
                    return 'M$motorNum \u2192 S${ch.servoNumber}';
                  }).join('    ');
                  return Container(
                    width: constraints.maxWidth,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: glass.panelBackground.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: glass.panelBorder.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      mappingText,
                      softWrap: true,
                      style: TextStyle(
                        color: glass.textPrimary,
                        fontSize: AgcType.bodySmall,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 电机布局：角度(0=前/上)、电机编号、是否顺时针、半径系数（用于同轴上下层分离显示）。
  /// 数据来自 [ArduPilotMotorLayout]（与 AP_MotorsMatrix.cpp 一致）。
  static List<({double angleDeg, int motorNum, bool isCw, double radiusScale})>?
      _motorLayoutFor(
    CopterFrameType type,
  ) {
    return ArduPilotMotorLayout.diagramSlotsForCopterFrame(type);
  }

  Widget _buildMotorRotationDiagram() {
    final layout = _motorLayoutFor(widget.frameType);
    if (layout == null || layout.isEmpty) {
      return _buildFrameImage();
    }
    return LayoutBuilder(builder: (context, constraints) {
      return Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            size: Size(constraints.maxWidth, constraints.maxHeight),
            painter: _CopterMotorDiagramPainter(
              layout: layout,
              frameType: widget.frameType,
              contentAspectRatio: _frameAspectRatioFor(widget.frameType),
              isDark: Theme.of(context).brightness == Brightness.dark,
            ),
          ),
        ],
      );
    });
  }

  Widget _buildFrameImage() {
    final glass = FrostedGlassTheme.of(context);
    final imagePath = widget.imagePath;
    final fallback = Center(
      child: Icon(
        Icons.flight,
        size: 100,
        color: glass.iconColor.withValues(alpha: 0.5),
      ),
    );
    if (imagePath.isEmpty) return fallback;
    if (imagePath.toLowerCase().endsWith('.svg')) {
      return SvgPicture.asset(
        imagePath,
        fit: BoxFit.contain,
        placeholderBuilder: (_) => fallback,
      );
    }
    return Image.asset(
      imagePath,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => fallback,
    );
  }

  /// 与左图 SVG 资源的 viewBox 宽高比保持一致，使覆盖层使用与 BoxFit.contain 相同的内容矩形。
  static double _frameAspectRatioFor(CopterFrameType type) {
    switch (type) {
      case CopterFrameType.quadPlus:
        return 369.161 / 369.857;
      case CopterFrameType.quadX:
        return 291.424 / 291.77;
      case CopterFrameType.quadWide:
        return 343.449 / 265.633;
      case CopterFrameType.quadHTail:
        return 369.157 / 369.144;
      case CopterFrameType.quadVTail:
        return 343.449 / 290.162;
      case CopterFrameType.quadATail:
        return 343.449 / 290.159;
      case CopterFrameType.hexPlus:
        return 334.357 / 369.857;
      case CopterFrameType.hexX:
        return 369.157 / 333.567;
      case CopterFrameType.y6:
      case CopterFrameType.y6B:
        return 343.449 / 335.834;
      case CopterFrameType.y6F:
        return 334.357 / 369.857;
      case CopterFrameType.octa:
        return 409.161 / 409.857;
      case CopterFrameType.octaX:
        return 386.761 / 385.608;
      case CopterFrameType.octaQuad:
        return 369.161 / 399.857;
      case CopterFrameType.octaQuadX:
        return 292.891 / 321.77;
      case CopterFrameType.tri:
        return 343.449 / 305.834;
    }
  }

  Widget _buildRightPanel(CopterFrameParameterConfig config) {
    final glass = FrostedGlassTheme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildMotorPwmAllocationSection(config),
          const SizedBox(height: 16),
          _buildSizeSelector(),
          const SizedBox(height: 16),
          Text(
            _t(
                zh: AppText.ui('将应用以下预设参数'),
                en: 'The following preset parameters will be applied'),
            style: TextStyle(
              color: glass.textSecondary,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 12),
          ..._buildPresetParamList(config),
          const SizedBox(height: 24),
          Wrap(
            alignment: WrapAlignment.end,
            runAlignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed:
                    _isApplying ? null : () => Navigator.of(context).pop(false),
                child: Text(
                  _t(zh: '取消', en: 'Cancel'),
                  style: TextStyle(color: glass.textSecondary),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: _isApplying ? null : () => _applyParameters(),
                icon: _isApplying
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check, size: 20),
                label: Text(_isApplying
                    ? _t(zh: '应用中...', en: 'Applying...')
                    : _t(zh: '应用', en: 'Apply')),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSizeSelector() {
    final glass = FrostedGlassTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.panelBorder.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _t(zh: '机型尺寸', en: 'Frame size'),
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: CopterSizeCategory.values.map((size) {
              final isSelected = _selectedSize == size;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: InkWell(
                    onTap: () => setState(() => _selectedSize = size),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          vertical: 12, horizontal: 8),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.blue.withValues(alpha: 0.3)
                            : glass.controlBackground,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isSelected
                              ? Colors.blue
                              : glass.panelBorder.withValues(alpha: 0.3),
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            cfgText(size.label),
                            style: TextStyle(
                              color:
                                  isSelected ? Colors.blue : glass.textPrimary,
                              fontSize: 14,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            cfgText(size.range),
                            style: TextStyle(
                              color: isSelected
                                  ? Colors.blue.withValues(alpha: 0.8)
                                  : glass.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  String _formatPresetParamValue(String paramName, double value) {
    if (paramName == 'ANGLE_MAX' || paramName == 'ATC_ANGLE_MAX') {
      final deg =
          paramName == 'ANGLE_MAX' && value >= 100.0 ? value / 100.0 : value;
      return '${deg.toStringAsFixed(deg == deg.roundToDouble() ? 0 : 1)}°';
    }
    return value.toString();
  }

  List<Widget> _buildPresetParamList(CopterFrameParameterConfig config) {
    final glass = FrostedGlassTheme.of(context);
    final categories = <String, Map<String, double>>{};
    final base = config.baseParameters;
    final baseNum = <String, double>{};
    for (final e in base.entries) {
      if (e.value is num) baseNum[e.key] = (e.value as num).toDouble();
    }
    if (baseNum.isNotEmpty) categories[AppText.ui('基本参数')] = baseNum;
    final motor = config.motorParameters?[_selectedSize];
    if (motor != null && motor.isNotEmpty) categories[AppText.ui('电机参数')] = motor;
    final pid = config.pidParameters?[_selectedSize];
    if (pid != null && pid.isNotEmpty) categories[AppText.ui('PID参数')] = pid;
    final filter = config.filterParameters?[_selectedSize];
    if (filter != null && filter.isNotEmpty) categories[AppText.ui('滤波器参数')] = filter;
    final safety = config.safetyParameters?[_selectedSize];
    if (safety != null && safety.isNotEmpty) categories[AppText.ui('安全参数')] = safety;
    final nav = config.navigationParameters?[_selectedSize];
    if (nav != null && nav.isNotEmpty) categories[AppText.ui('导航参数')] = nav;
    final arming = config.armingParameters?[_selectedSize];
    if (arming != null && arming.isNotEmpty) categories[AppText.ui('解锁参数')] = arming;

    final widgets = <Widget>[];
    for (final entry in categories.entries) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.key,
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              ...entry.value.entries.map((e) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            e.key,
                            style: TextStyle(
                              color: glass.textSecondary,
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                        ),
                        Text(
                          _formatPresetParamValue(e.key, e.value),
                          style: const TextStyle(
                            color: Colors.blue,
                            fontSize: AgcType.bodySmall,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  )),
            ],
          ),
        ),
      );
    }
    return widgets;
  }

  Widget _buildCoaxLegendBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(AgcRadius.xs),
        border: Border.all(color: color.withValues(alpha: 0.75), width: 1),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: AgcType.micro,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
    );
  }
}

/// 绘制机架轮廓与电机圆圈：编号、CW/CCW 颜色（绿/蓝）、带箭头旋向弧线
class _CopterMotorDiagramPainter extends CustomPainter {
  final List<({double angleDeg, int motorNum, bool isCw, double radiusScale})>
      layout;
  final CopterFrameType frameType;
  final double contentAspectRatio;
  final bool isDark;

  _CopterMotorDiagramPainter({
    required this.layout,
    required this.frameType,
    required this.contentAspectRatio,
    required this.isDark,
  });

  // 全机架统一调参入口：后续逐机微调时只改这里，不动绘制主逻辑。
  ({double radiusScale, double markerScaleX, double markerScaleY})
      _frameOverlayTuning() {
    switch (frameType) {
      case CopterFrameType.quadPlus:
        return (radiusScale: 1.00, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.quadX:
        return (radiusScale: 1.00, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.quadWide:
        return (radiusScale: 1.01, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.quadHTail:
        return (radiusScale: 1.01, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.quadVTail:
        return (radiusScale: 1.01, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.quadATail:
        return (radiusScale: 1.01, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.hexPlus:
        return (radiusScale: 1.00, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.hexX:
        return (radiusScale: 1.00, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.y6:
        return (radiusScale: 1.01, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.y6B:
        return (radiusScale: 1.01, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.y6F:
        return (radiusScale: 1.01, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.octa:
        return (radiusScale: 1.00, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.octaX:
        return (radiusScale: 1.00, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.octaQuad:
        return (radiusScale: 1.01, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.octaQuadX:
        return (radiusScale: 1.01, markerScaleX: 1.00, markerScaleY: 1.00);
      case CopterFrameType.tri:
        return (radiusScale: 1.01, markerScaleX: 1.00, markerScaleY: 1.00);
    }
  }

  // 返回电机标记的形状参数：
  // scaleX/scaleY: 相对基础半径缩放；rotationDeg: 椭圆旋转角度
  ({double scaleX, double scaleY, double rotationDeg}) _markerShapeFor(
    ({double angleDeg, int motorNum, bool isCw, double radiusScale}) m,
  ) {
    final t = _frameOverlayTuning();
    return (scaleX: t.markerScaleX, scaleY: t.markerScaleY, rotationDeg: 0.0);
  }

  Offset? _pointForMotor(double cx, double cy, double r, int motorNum) {
    for (final m in layout) {
      if (m.motorNum != motorNum) continue;
      final rad = m.angleDeg * math.pi / 180;
      final mr = r * m.radiusScale;
      return Offset(cx + mr * math.sin(rad), cy - mr * math.cos(rad));
    }
    return null;
  }

  void _drawGenericSkeleton(
    Canvas canvas, {
    required double cx,
    required double cy,
    required double r,
    required Map<int, double> maxRadiusByAngle,
    required Paint armPaint,
  }) {
    for (final entry in maxRadiusByAngle.entries) {
      final angleDeg = entry.key / 10.0;
      final armScale = entry.value;
      final rad = angleDeg * math.pi / 180;
      final armEnd = Offset(
        cx + (r * armScale) * math.sin(rad),
        cy - (r * armScale) * math.cos(rad),
      );
      canvas.drawLine(Offset(cx, cy), armEnd, armPaint);
    }
  }

  void _drawHSkeleton(
    Canvas canvas, {
    required double cx,
    required double cy,
    required double r,
    required Paint armPaint,
  }) {
    final m1 = _pointForMotor(cx, cy, r, 1); // front-right
    final m2 = _pointForMotor(cx, cy, r, 2); // rear-left
    final m3 = _pointForMotor(cx, cy, r, 3); // front-left（AP Motor3）
    final m4 = _pointForMotor(cx, cy, r, 4); // rear-right（AP Motor4）
    if (m1 == null || m2 == null || m3 == null || m4 == null) {
      return;
    }
    final topMid = Offset((m4.dx + m1.dx) / 2, (m4.dy + m1.dy) / 2);
    final bottomMid = Offset((m2.dx + m3.dx) / 2, (m2.dy + m3.dy) / 2);
    canvas.drawLine(m4, m1, armPaint); // top bar
    canvas.drawLine(m2, m3, armPaint); // bottom bar
    canvas.drawLine(topMid, bottomMid, armPaint); // center spine
  }

  void _drawVSkeleton(
    Canvas canvas, {
    required double cx,
    required double cy,
    required double r,
    required Paint armPaint,
  }) {
    final p1 = _pointForMotor(cx, cy, r, 1);
    final p2 = _pointForMotor(cx, cy, r, 2);
    final p3 = _pointForMotor(cx, cy, r, 3);
    final p4 = _pointForMotor(cx, cy, r, 4);
    if (p1 == null || p2 == null || p3 == null || p4 == null) {
      return;
    }
    final pts = <Offset>[p1, p2, p3, p4]..sort((a, b) => a.dy.compareTo(b.dy));
    final topA = pts[0];
    final topB = pts[1];
    final bottomA = pts[2];
    final bottomB = pts[3];
    final bottomMid =
        Offset((bottomA.dx + bottomB.dx) / 2, (bottomA.dy + bottomB.dy) / 2);
    final center = Offset(cx, cy);

    // 与机型卡片一致：上横梁 + 下横梁 + 中心到上两点斜梁 + 中心竖梁
    canvas.drawLine(topA, topB, armPaint);
    canvas.drawLine(bottomA, bottomB, armPaint);
    canvas.drawLine(center, topA, armPaint);
    canvas.drawLine(center, topB, armPaint);
    canvas.drawLine(center, bottomMid, armPaint);
  }

  bool get _useTangentialCoaxSplit =>
      frameType == CopterFrameType.y6 ||
      frameType == CopterFrameType.y6B ||
      frameType == CopterFrameType.y6F;

  @override
  void paint(Canvas canvas, Size size) {
    final widgetAspect = size.height > 0 ? size.width / size.height : 1.0;
    late final Rect contentRect;
    if (widgetAspect > contentAspectRatio) {
      final h = size.height;
      final w = h * contentAspectRatio;
      contentRect = Rect.fromLTWH((size.width - w) / 2, 0, w, h);
    } else {
      final w = size.width;
      final h = w / contentAspectRatio;
      contentRect = Rect.fromLTWH(0, (size.height - h) / 2, w, h);
    }

    final cx = contentRect.center.dx;
    final cy = contentRect.center.dy;
    final tuning = _frameOverlayTuning();
    final r = math.min(contentRect.width, contentRect.height) *
        0.35 *
        tuning.radiusScale;
    final motorRadius = math.min(contentRect.width, contentRect.height) *
        (layout.length >= 8 ? 0.072 : 0.08);

    final maxRadiusByAngle = <int, double>{};
    for (final m in layout) {
      final key = (m.angleDeg * 10).round();
      final current = maxRadiusByAngle[key];
      if (current == null || m.radiusScale > current) {
        maxRadiusByAngle[key] = m.radiusScale;
      }
    }
    const centerW = 28.0;
    const centerH = 28.0;
    final centerRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, cy),
        width: centerW,
        height: centerH,
      ),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      centerRect,
      Paint()..color = isDark ? Colors.grey.shade800 : Colors.grey.shade600,
    );
    canvas.drawRRect(
      centerRect,
      Paint()
        ..color = isDark ? Colors.grey.shade700 : Colors.grey.shade500
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    final armPaint = Paint()
      ..color = isDark ? Colors.grey.shade600 : Colors.grey.shade500
      ..strokeWidth = 2;
    switch (frameType) {
      case CopterFrameType.quadHTail:
        _drawHSkeleton(
          canvas,
          cx: cx,
          cy: cy,
          r: r,
          armPaint: armPaint,
        );
        break;
      case CopterFrameType.quadVTail:
        _drawVSkeleton(
          canvas,
          cx: cx,
          cy: cy,
          r: r,
          armPaint: armPaint,
        );
        break;
      case CopterFrameType.tri:
      case CopterFrameType.y6:
      case CopterFrameType.y6B:
      case CopterFrameType.y6F:
        _drawGenericSkeleton(
          canvas,
          cx: cx,
          cy: cy,
          r: r,
          maxRadiusByAngle: maxRadiusByAngle,
          armPaint: armPaint,
        );
        break;
      default:
        _drawGenericSkeleton(
          canvas,
          cx: cx,
          cy: cy,
          r: r,
          maxRadiusByAngle: maxRadiusByAngle,
          armPaint: armPaint,
        );
    }

    final hasCoaxialLayout =
        layout.any((e) => (e.radiusScale - 1.0).abs() > 0.05);

    for (final m in layout) {
      final rad = m.angleDeg * math.pi / 180;
      final baseRadiusScale = _useTangentialCoaxSplit ? 1.0 : m.radiusScale;
      final mr = r * baseRadiusScale;
      var x = cx + mr * math.sin(rad);
      var y = cy - mr * math.cos(rad);
      if (_useTangentialCoaxSplit) {
        // Y6 同轴上下层用切线方向分开，保持同一机臂中心，不再做“内外圈”错位。
        final radial = Offset(math.sin(rad), -math.cos(rad));
        final tangent = Offset(-radial.dy, radial.dx);
        final side = m.radiusScale > 1.0 ? -1.0 : 1.0; // U/L 两层左右分开
        final split = motorRadius * 0.85;
        x += tangent.dx * split * side;
        y += tangent.dy * split * side;
      }

      final isCw = m.isCw;
      final fillColor = isCw ? Colors.green : Colors.blue;
      final borderColor = isCw ? Colors.green.shade700 : Colors.blue.shade700;

      final markerShape = _markerShapeFor(m);
      final markerRx = motorRadius * markerShape.scaleX;
      final markerRy = motorRadius * markerShape.scaleY;
      final baseMarkerRadius = math.min(markerRx, markerRy);
      final markerRotRad = markerShape.rotationDeg * math.pi / 180.0;
      canvas.save();
      canvas.translate(x, y);
      if (markerRotRad != 0) {
        canvas.rotate(markerRotRad);
      }
      final markerRect = Rect.fromCenter(
        center: Offset.zero,
        width: markerRx * 2,
        height: markerRy * 2,
      );
      canvas.drawOval(
        markerRect,
        Paint()..color = fillColor.withValues(alpha: 0.42),
      );
      canvas.drawOval(
        markerRect,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.restore();

      final textPainter = TextPainter(
        text: TextSpan(
          text: '${m.motorNum}',
          style: TextStyle(
            color: Colors.white,
            fontSize: motorRadius * 1.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();
      // 编号描边，提升亮底图上的可读性
      final strokePainter = TextPainter(
        text: TextSpan(
          text: '${m.motorNum}',
          style: TextStyle(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.8
              ..color = isDark ? Colors.black : Colors.black87,
            fontSize: motorRadius * 1.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      strokePainter.paint(
        canvas,
        Offset(x - strokePainter.width / 2, y - strokePainter.height / 2),
      );
      textPainter.paint(
        canvas,
        Offset(x - textPainter.width / 2, y - textPainter.height / 2),
      );

      // 旋向箭头：共轴上下层都标注；下层使用更细、更小的箭头以降低视觉噪声。
      {
        final isInnerCoaxLayer = hasCoaxialLayout && m.radiusScale < 1.0;
        final arrowRadius = baseMarkerRadius * (isInnerCoaxLayer ? 0.58 : 0.75);
        const sweep = math.pi * 0.7;
        final startAngle = isCw ? -math.pi * 0.2 : math.pi * 0.2;
        final sweepAngle = isCw ? sweep : -sweep;
        final arcRect =
            Rect.fromCircle(center: Offset(x, y), radius: arrowRadius);
        canvas.drawArc(
          arcRect,
          startAngle,
          sweepAngle,
          false,
          Paint()
            ..color = isDark ? Colors.white : Colors.black87
            ..style = PaintingStyle.stroke
            ..strokeWidth = isInnerCoaxLayer ? 1.7 : 2.5
            ..strokeCap = StrokeCap.round,
        );

        final endAngle = startAngle + sweepAngle;
        final arrowTip = Offset(
          x + arrowRadius * math.cos(endAngle),
          y + arrowRadius * math.sin(endAngle),
        );
        final tangent = Offset(-math.sin(endAngle), math.cos(endAngle));
        final dir = isCw ? tangent : Offset(-tangent.dx, -tangent.dy);
        final dirLen = math.sqrt(dir.dx * dir.dx + dir.dy * dir.dy);
        final unitDir = dirLen > 0
            ? Offset(dir.dx / dirLen, dir.dy / dirLen)
            : const Offset(1, 0);

        final headLen = math.max(
          isInnerCoaxLayer ? 4.5 : 6.0,
          baseMarkerRadius * (isInnerCoaxLayer ? 0.26 : 0.35),
        );
        const cosA = 0.7960837985490559; // cos(0.65)
        const sinA = 0.6051864057360395; // sin(0.65)
        Offset rotate(Offset v, double c, double s) =>
            Offset(v.dx * c - v.dy * s, v.dx * s + v.dy * c);
        final back = Offset(-unitDir.dx, -unitDir.dy);
        final wing1 = rotate(back, cosA, sinA);
        final wing2 = rotate(back, cosA, -sinA);
        final p1 = Offset(
          arrowTip.dx + wing1.dx * headLen,
          arrowTip.dy + wing1.dy * headLen,
        );
        final p2 = Offset(
          arrowTip.dx + wing2.dx * headLen,
          arrowTip.dy + wing2.dy * headLen,
        );

        final headPaint = Paint()
          ..color = isDark ? Colors.white : Colors.black87
          ..strokeWidth = isInnerCoaxLayer ? 1.6 : 2.2
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(arrowTip, p1, headPaint);
        canvas.drawLine(arrowTip, p2, headPaint);
      }

      // 共轴机型视觉增强：标注 U(上层)/L(下层)
      final shouldShowCoaxLayer =
          layout.any((e) => (e.radiusScale - 1.0).abs() > 0.05) &&
              (m.radiusScale - 1.0).abs() > 0.05;
      if (shouldShowCoaxLayer) {
        final layerText = m.radiusScale > 1.0 ? 'U' : 'L';
        final layerColor = m.radiusScale > 1.0
            ? const Color(0xFFFFB74D) // 上层：橙色
            : const Color(0xFFBA68C8); // 下层：紫色
        final layerFontSize = (baseMarkerRadius * 0.85).clamp(8.0, 12.0);
        final layerPainter = TextPainter(
          text: TextSpan(
            text: layerText,
            style: TextStyle(
              color: isDark ? Colors.black : Colors.white,
              fontSize: layerFontSize,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        final radial = Offset(x - cx, y - cy);
        final radialLen =
            math.sqrt(radial.dx * radial.dx + radial.dy * radial.dy);
        final unitRadial = radialLen > 0
            ? Offset(radial.dx / radialLen, radial.dy / radialLen)
            : const Offset(1, 0);
        final unitTangent = Offset(-unitRadial.dy, unitRadial.dx);
        final side = m.radiusScale > 1.0 ? 1.0 : -1.0;
        final rawBadgeCenter = Offset(
          x +
              unitRadial.dx *
                  (m.radiusScale > 1.0
                      ? baseMarkerRadius * 1.05
                      : baseMarkerRadius * 0.2) +
              unitTangent.dx * baseMarkerRadius * 0.9 * side,
          y +
              unitRadial.dy *
                  (m.radiusScale > 1.0
                      ? baseMarkerRadius * 1.05
                      : baseMarkerRadius * 0.2) +
              unitTangent.dy * baseMarkerRadius * 0.9 * side,
        );
        final badgeLeft = (rawBadgeCenter.dx - (layerPainter.width + 6.0) / 2)
            .clamp(2.0, size.width - (layerPainter.width + 8.0) - 2.0);
        final badgeTop = (rawBadgeCenter.dy - (layerPainter.height + 4.0) / 2)
            .clamp(2.0, size.height - (layerPainter.height + 6.0) - 2.0);
        final badgeOffset = Offset(badgeLeft, badgeTop);
        final badgeRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            badgeOffset.dx,
            badgeOffset.dy,
            layerPainter.width + 6,
            layerPainter.height + 4,
          ),
          const Radius.circular(4),
        );
        canvas.drawRRect(
          badgeRect,
          Paint()..color = layerColor.withValues(alpha: isDark ? 0.95 : 0.85),
        );
        layerPainter.paint(canvas, badgeOffset + const Offset(3, 2));
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
