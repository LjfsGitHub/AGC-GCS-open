import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../config/app_theme.dart';
import '../providers/telemetry_provider.dart';
import '../services/connection_service.dart';
import '../protocol/mavlink_command_builder.dart';
import '../utils/custom_alert.dart';
import '../utils/param_import_arming_helper.dart';
import '../utils/app_text.dart';

/// 下载网络配置：根参数 + 重启 + 第二批 + 二次重启 的整段Apply流程。
/// 与机架预设一致：单 StatefulWidget 对话框，全程用 setState 驱动阶段，避免界面卡在 2/2。
enum _Phase {
  settingRootParams,
  rebooting,
  importingSecondBatch,
  secondReboot,
  done,
}

class DownloadNetworkConfigApplyDialog extends StatefulWidget {
  final TelemetryProvider provider;
  final Map<String, double> rootParamsToSet;
  final Map<String, double> otherParams;
  final Future<void> Function()? saveParametersToEeprom;
  final Future<void> Function(
      BuildContext?, TelemetryProvider, Map<String, double>,
      {void Function(int c, int t)? onProgress}) importParams;
  final String? successMessage;

  const DownloadNetworkConfigApplyDialog({
    super.key,
    required this.provider,
    required this.rootParamsToSet,
    required this.otherParams,
    this.saveParametersToEeprom,
    required this.importParams,
    this.successMessage,
  });

  @override
  State<DownloadNetworkConfigApplyDialog> createState() =>
      _DownloadNetworkConfigApplyDialogState();
}

class _DownloadNetworkConfigApplyDialogState
    extends State<DownloadNetworkConfigApplyDialog> {
  _Phase _phase = _Phase.settingRootParams;
  int _rootProgressCurrent = 0;
  int _rootProgressTotal = 0;
  double? _secondProgress;
  String? _secondProgressLabel;
  ({double? original, double? intended})? _armingRudderToRestore;
  static const _saveTimeoutSeconds = 15;

  /// 方案 A：保存到 EEPROM 后等待再继续（确保飞控写完再重启/写参）
  static const _saveToEepromWaitAfter = Duration(milliseconds: 2500);

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  String _successMessageText() {
    final custom = widget.successMessage?.trim();
    if (custom != null && custom.isNotEmpty) {
      return custom;
    }
    return _t(zh: '配置下载成功，已导入参数', en: 'Configuration download succeeded and parameters were imported');
  }

  @override
  void initState() {
    super.initState();
    widget.provider.setSuppressLockStateUpdate(true); // 对话框显示期间屏蔽 armed 显示
    _rootProgressTotal = widget.rootParamsToSet.length;
    WidgetsBinding.instance.addPostFrameCallback((_) => _runFlow());
  }

  @override
  void dispose() {
    widget.provider.setSuppressLockStateUpdate(false); // 对话框关闭时恢复
    super.dispose();
  }

  Future<void> _runFlow() async {
    if (!mounted) return;
    try {
      final connectionService = ConnectionService();
      final fcT = widget.provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      _armingRudderToRestore =
          await ParamImportArmingHelper.suppressArmingRudderBeforeImport(
        connectionService,
        targetSystem,
        targetComponent,
        widget.provider.parameters,
        [widget.rootParamsToSet, widget.otherParams],
      );
      await ParamImportArmingHelper.suppressArmingRequireBeforeImport(
        connectionService,
        targetSystem,
        targetComponent,
        widget.provider.parameters,
        [widget.rootParamsToSet, widget.otherParams],
      );
      // 立即保存，使 ARMING_RUDDER=0 写入 EEPROM，避免后续写参触发飞控重启时从 EEPROM 读出旧值导致真解锁
      if (connectionService.isConnected) {
        try {
          await (widget.saveParametersToEeprom?.call() ?? Future.value())
              .timeout(
            const Duration(seconds: _saveTimeoutSeconds),
            onTimeout: () =>
                debugPrint('⚠️ [下载网络配置] ARMING_RUDDER=0 保存 EEPROM 超时，继续'),
          );
          await Future.delayed(_saveToEepromWaitAfter); // 方案 A：保存后等待再继续
        } catch (e) {
          debugPrint('⚠️ [下载网络配置] ARMING_RUDDER=0 保存 EEPROM 异常: $e');
        }
      }
      if (!mounted) return;

      // 1. 设置根参数
      setState(() {
        _phase = _Phase.settingRootParams;
        _rootProgressCurrent = 0;
      });
      await widget.importParams(
        context,
        widget.provider,
        widget.rootParamsToSet,
        onProgress: (c, t) {
          if (mounted)
            setState(() {
              _rootProgressCurrent = c;
            });
        },
      );
      if (!mounted) return;

      // 2. 保存 EEPROM（与机架预设一致：先保存再重启）
      try {
        await (widget.saveParametersToEeprom?.call() ?? Future.value()).timeout(
          const Duration(seconds: _saveTimeoutSeconds),
          onTimeout: () {
            debugPrint(
                '⚠️ [下载网络配置] 保存 EEPROM 超时 ${_saveTimeoutSeconds}s，继续发重启');
          },
        );
        await Future.delayed(_saveToEepromWaitAfter); // 方案 A：保存后等待再重启
      } catch (e) {
        debugPrint('⚠️ [下载网络配置] 保存参数到 EEPROM 异常: $e');
      }
      if (!mounted) return;

      // 3. 切换到「飞控正在重启」界面
      setState(() {
        _phase = _Phase.rebooting;
      });

      final rebootResult = await MavlinkCommandBuilder.sendRebootCommand(
        connectionService,
        targetSystem,
        targetComponent,
      );
      if (!rebootResult) {
        if (mounted) {
          Navigator.of(context).pop(false);
          CustomAlert.showError(
            context,
            connectionService.isConnected
                ? _t(zh: '重启命令发送失败', en: 'Failed to send reboot command')
                : _t(zh: '未连接，无法重启飞控', en: 'Not connected, unable to reboot FC'),
            duration: const Duration(seconds: 3),
          );
        }
        return;
      }
      if (!mounted) return;

      // 4. 等待飞控真正重启完成：统一重连任务（Windows USB 主动关闭旧句柄）
      //    + 重启后新到达的 HEARTBEAT。不能只看 isConnected：USB 转串口 / 数传 /
      //    BLE 在飞控重启期间链路句柄仍“已连接”，会提前放行把第二批写到重启中的飞控。
      final ready = await widget.provider.waitForFcRebootAndReady(
        reconnectTimeout: const Duration(seconds: 45),
        heartbeatTimeout: const Duration(seconds: 15),
        postHeartbeatDelay: const Duration(seconds: 5),
        keepAutoParamSuppressed: true,
        keepLockStateSuppressed: true,
        onFirstHeartbeat: () {
          if (connectionService.isConnected) {
            final h = widget.provider.resolveMavlinkAutopilotCommandTarget();
            MavlinkCommandBuilder.sendForceDisarmCommand(
                connectionService, h.$1, h.$2);
          }
        },
      );
      if (!mounted) return;
      if (!ready) {
        widget.provider.setSuppressAutoParamRequest(false);
        widget.provider.setSuppressLockStateUpdate(false);
        setState(() {
          _phase = _Phase.done;
        });
        Navigator.of(context).pop(false);
        CustomAlert.showWarning(
          context,
          _t(
              zh: AppText.ui('自动重连未成功，请手动重新连接飞控（在连接设置中操作），连接成功后刷新参数。'),
              en:
                  'Auto reconnection failed. Please reconnect FC manually in connection settings, then refresh parameters after connection succeeds.'),
          duration: const Duration(seconds: 5),
        );
        return;
      }
      await _onFirstReconnect(connectionService);
    } catch (e, st) {
      debugPrint('❌ [下载网络配置] 流程异常: $e\n$st');
      if (mounted) {
        Navigator.of(context).pop(false);
        CustomAlert.showError(context, _t(zh: '配置应用失败：$e', en: 'Configuration apply failed: $e'),
            duration: const Duration(seconds: 3));
      }
    }
  }

  Future<void> _onFirstReconnect(ConnectionService connectionService) async {
    final provider = widget.provider;
    if (!mounted) return;
    provider.clearArmedStateForParamImport();
    // 飞控重启断开时 provider 会复位 suppress，重连后重新置位，避免自动全量拉参覆盖第二批
    provider.setSuppressAutoParamRequest(true);
    provider.setSuppressLockStateUpdate(true);
    final pending = Map<String, double>.from(widget.otherParams);
    if (pending.isEmpty) {
      final restoreVal =
          _armingRudderToRestore?.intended ?? _armingRudderToRestore?.original;
      if (restoreVal != null && connectionService.isConnected) {
        final mav = provider.resolveMavlinkAutopilotCommandTarget();
        await ParamImportArmingHelper.restoreArmingRudderAfterImport(
          connectionService,
          mav.$1,
          mav.$2,
          restoreVal,
        );
      }
      if (mounted) {
        Navigator.of(context).pop(true);
        CustomAlert.showSuccess(context, _successMessageText(),
            duration: const Duration(seconds: 2));
      }
      return;
    }
    // 必须先写第二批再拉参数：若先 requestParameterList()，FC 回包会用“飞控原先参数”
    // 覆盖刚写入的第二批，导致通道功能等显示与实际文件不一致。
    if (!connectionService.isConnected || !provider.isConnected) {
      if (!mounted) return;
      provider.setSuppressAutoParamRequest(false);
      provider.setSuppressLockStateUpdate(false);
      setState(() {
        _phase = _Phase.done;
      });
      Navigator.of(context).pop(false);
      CustomAlert.showWarning(
        context,
        _t(
            zh: AppText.ui('自动重连未成功，请手动重新连接飞控（在连接设置中操作），连接成功后刷新参数。'),
            en:
                'Auto reconnection failed. Please reconnect FC manually in connection settings, then refresh parameters after connection succeeds.'),
        duration: const Duration(seconds: 5),
      );
      return;
    }
    provider.clearArmedStateForParamImport(); // 方案 B：开始写第二批前再次清除 armed
    setState(() {
      _phase = _Phase.importingSecondBatch;
      _secondProgress = 0.0;
      _secondProgressLabel = '0 / ${pending.length}';
    });
    await widget.importParams(
      context,
      provider,
      pending,
      onProgress: (c, t) {
        if (mounted) {
          setState(() {
            _secondProgress = t > 0 ? c / t : 1.0;
            _secondProgressLabel = '$c / $t';
          });
        }
      },
    );
    if (!mounted) return;
    try {
      await (widget.saveParametersToEeprom?.call() ?? Future.value()).timeout(
        const Duration(seconds: _saveTimeoutSeconds),
        onTimeout: () {
          debugPrint(
              '⚠️ [下载网络配置] 第二批保存 EEPROM 超时 ${_saveTimeoutSeconds}s，继续二次重启');
        },
      );
      await Future.delayed(_saveToEepromWaitAfter); // 方案 A：保存后等待再二次重启
    } catch (e) {
      debugPrint('⚠️ [下载网络配置] 第二批保存 EEPROM 异常: $e');
    }
    if (!mounted) return;
    provider.setSuppressAutoParamRequest(false); // 第二批已写完，允许后续自动拉参
    setState(() {
      _phase = _Phase.secondReboot;
      _secondProgress = null;
      _secondProgressLabel = null;
    });
    final mav2 = provider.resolveMavlinkAutopilotCommandTarget();
    final secondRebootOk = await MavlinkCommandBuilder.sendRebootCommand(
        connectionService, mav2.$1, mav2.$2);
    if (!secondRebootOk && mounted) {
      Navigator.of(context).pop(true);
      CustomAlert.showWarning(
          context,
          _t(
              zh: AppText.tr('${_successMessageText()}（重启命令未确认，请检查飞控是否已重启；若未重启请手动重启）', '${_successMessageText()} (reboot not confirmed, please check whether the FC has rebooted; reboot manually if not)'),
              en:
                  '${_successMessageText()} (Reboot not confirmed, please check whether the FC has rebooted; reboot manually if not)'),
          duration: const Duration(seconds: 4));
      return;
    }
    if (!mounted) return;
    // 二次重启：同样等到重启后的新 HEARTBEAT 再刷新参数，避免在飞控重启期间误判“已重连”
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
      Navigator.of(context).pop(true);
      CustomAlert.showWarning(
        context,
        _t(
            zh: AppText.ui('自动重连未成功，请手动重新连接飞控（在连接设置中操作），连接成功后刷新参数。'),
            en:
                'Auto reconnection failed. Please reconnect FC manually in connection settings, then refresh parameters after connection succeeds.'),
        duration: const Duration(seconds: 5),
      );
      return;
    }
    debugPrint('✅ [下载网络配置] 二次重启后已重连，完成');
    final restoreVal =
        _armingRudderToRestore?.intended ?? _armingRudderToRestore?.original;
    if (restoreVal != null) {
      final mav3 = provider.resolveMavlinkAutopilotCommandTarget();
      await ParamImportArmingHelper.restoreArmingRudderAfterImport(
        connectionService,
        mav3.$1,
        mav3.$2,
        restoreVal,
      );
    }
    provider.clearArmedStateForParamImport();
    await Future.delayed(const Duration(seconds: 1));
    if (!mounted) return;
    provider.requestParameterList();
    Navigator.of(context).pop(true);
    CustomAlert.showSuccess(context, _successMessageText(),
        duration: const Duration(seconds: 3));
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    return AlertDialog(
      content: _buildContent(glass),
    );
  }

  Widget _buildContent(FrostedGlassTheme glass) {
    switch (_phase) {
      case _Phase.settingRootParams:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_t(zh: '正在设置根参数...', en: 'Setting root parameters...')),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: _rootProgressTotal > 0
                  ? _rootProgressCurrent / _rootProgressTotal
                  : null,
            ),
            const SizedBox(height: 8),
            Text('$_rootProgressCurrent / $_rootProgressTotal'),
          ],
        );
      case _Phase.rebooting:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 24),
            Text(
              _t(zh: '飞控正在重启，请稍候…', en: 'FC is rebooting, please wait...'),
              style: TextStyle(color: glass.textPrimary, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _t(
                  zh: '${AppText.ui('重启后将自动继续设置剩余参数\n将自动导入剩余 ')}${widget.otherParams.length}${AppText.ui(' 个参数')}',
                  en:
                      'After reboot, remaining parameters will continue automatically.\n${widget.otherParams.length} parameters will be imported automatically.'),
              style: TextStyle(color: glass.textSecondary, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        );
      case _Phase.importingSecondBatch:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_secondProgress != null &&
                _secondProgress! >= 0 &&
                _secondProgress! <= 1) ...[
              LinearProgressIndicator(value: _secondProgress),
              if (_secondProgressLabel != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_secondProgressLabel!,
                      style:
                          TextStyle(color: glass.textSecondary, fontSize: 13)),
                ),
              const SizedBox(height: 16),
            ] else
              const Column(
                mainAxisSize: MainAxisSize.min,
                children: [CircularProgressIndicator(), SizedBox(height: 24)],
              ),
            Text(
              _t(zh: '正在自动导入剩余参数…', en: 'Importing remaining parameters...'),
              style: TextStyle(color: glass.textPrimary, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _t(
                  zh: '${AppText.ui('将自动导入剩余 ')}${widget.otherParams.length}${AppText.ui(' 个参数')}',
                  en:
                      '${widget.otherParams.length} remaining parameters will be imported automatically'),
              style: TextStyle(color: glass.textSecondary, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        );
      case _Phase.secondReboot:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 24),
            Text(
              _t(zh: '参数已保存，正在二次重启…', en: 'Parameters saved, performing second reboot...'),
              style: TextStyle(color: glass.textPrimary, fontSize: 16),
              textAlign: TextAlign.center,
            ),
          ],
        );
      case _Phase.done:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_successMessageText(),
                style: TextStyle(color: glass.textPrimary, fontSize: 16),
                textAlign: TextAlign.center),
          ],
        );
    }
  }
}
