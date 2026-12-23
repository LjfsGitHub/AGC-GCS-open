import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../config/app_theme.dart';
import '../firmware/firmware_plugin_registry.dart';
import '../firmware/apm/ap_param_unit_spec.dart';
import '../firmware/apm/ap_plane_47_parameter_profile.dart';
import '../utils/ap_firmware_version.dart';
import '../models/frame_parameter_config.dart';
import '../providers/telemetry_provider.dart';
import '../utils/custom_alert.dart';
import '../services/connection_service.dart';
import 'package:provider/provider.dart';
import '../protocol/mavlink_command_builder.dart';
import '../utils/param_import_arming_helper.dart';
import 'frosted_glass.dart';
import '../utils/app_text.dart';
import '../utils/config_data_i18n.dart';
import '../theme/agc_tokens.dart';

/// 固定翼机架Parameter configuration对话框
///
/// 左侧显示飞机图片，右侧显示可编辑的Parameter configuration
class FrameParameterConfigDialog extends StatefulWidget {
  final FlightControllerModel fcModel;
  final FrameType frameType;
  final String frameTypeName;
  final String imagePath;
  final String description;
  final TelemetryProvider provider;
  final Future<bool> Function(String, double) setParameterSync;

  /// 可选：Apply参数时若传入，则自动保存到飞控 EEPROM（重启后不丢失）
  final Future<void> Function()? saveParametersToEeprom;

  const FrameParameterConfigDialog({
    super.key,
    required this.fcModel,
    required this.frameType,
    required this.frameTypeName,
    required this.imagePath,
    required this.description,
    required this.provider,
    required this.setParameterSync,
    this.saveParametersToEeprom,
  });

  @override
  State<FrameParameterConfigDialog> createState() =>
      _FrameParameterConfigDialogState();
}

class _FrameParameterConfigDialogState
    extends State<FrameParameterConfigDialog> {
  /// 方案 A：保存到 EEPROM 后等待再继续（确保飞控写完再重启/写参）
  static const _saveToEepromWaitAfter = Duration(milliseconds: 2500);

  WingspanCategory _selectedWingspan = WingspanCategory.medium;
  late Map<String, TextEditingController> _parameterControllers;
  late Map<String, FocusNode> _parameterFocusNodes;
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
    _initializeControllers();
  }

  @override
  void dispose() {
    widget.provider.setSuppressAutoParamRequest(false); // 对话框关闭时恢复自动拉参
    widget.provider.setSuppressLockStateUpdate(false);
    for (final controller in _parameterControllers.values) {
      controller.dispose();
    }
    for (final focusNode in _parameterFocusNodes.values) {
      focusNode.dispose();
    }
    super.dispose();
  }

  /// 等待飞控重启完成，重连后自动设置剩余参数，设置完成后二次重启
  void _waitForRebootThenApplyRemaining(
    FrameParameterConfig config,
    Map<String, double> parametersToApply,
    int phase1SuccessCount,
    int phase1FailCount,
    int expectedQEnable,
  ) {
    unawaited(_runWaitForRebootThenApplyRemaining(
      config,
      parametersToApply,
      phase1SuccessCount,
      phase1FailCount,
      expectedQEnable,
    ));
  }

  Future<void> _runWaitForRebootThenApplyRemaining(
    FrameParameterConfig config,
    Map<String, double> parametersToApply,
    int phase1SuccessCount,
    int phase1FailCount,
    int expectedQEnable,
  ) async {
    final connectionService = ConnectionService();
    final provider = widget.provider;
    provider.setSuppressAutoParamRequest(true); // 写第二批期间抑制重连后自动拉参
    provider.setSuppressLockStateUpdate(true); // 写参数期间不更新界面锁定状态，避免误显示「已解锁」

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
    // 不能只看 isConnected：USB 转串口 / 数传 / BLE 重启期间句柄仍“已连接”，
    // 会在飞控尚未回来时误判已重连，把第二批参数写到重启中的飞控上。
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
      parametersToApply,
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
      await Future.delayed(_saveToEepromWaitAfter); // 方案 A：保存后等待再重启
    }
    provider.setSuppressAutoParamRequest(false); // 第二批已写完
    if (!mounted) return;
    debugPrint('✅ [Parameter configuration] 剩余参数已设置并保存，发送二次重启...');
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
        setState(() {
          _isWaitingForReboot = false;
        });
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
    // 二次重启：等到重启后的新 HEARTBEAT 再刷新参数，避免在飞控重启期间误判“已重连”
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
      setState(() {
        _isWaitingForReboot = false;
      });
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
    debugPrint('✅ [Parameter configuration] 二次重启后已重连，完成');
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
    setState(() {
      _isWaitingForReboot = false;
    });
    CustomAlert.showSuccess(
      context,
      _t(
          zh: '${AppText.ui('参数设置完成！成功: ')}${totalSuccess}${AppText.ui('，失败: ')}${totalFail}',
          en: 'Parameter setup completed! Success: $totalSuccess, Failed: $totalFail'),
      duration: const Duration(seconds: 3),
    );
    Navigator.of(context).pop(true);
  }

  /// Apply剩余参数（base、舵机、翼展、VTOL等，步骤2-7）
  /// [onProgress] 可选，汇报进度 (current, total)
  Future<(int, int)> _applyRemainingParameters(
    FrameParameterConfig config,
    Map<String, double> parametersToApply, {
    void Function(int current, int total)? onProgress,
  }) async {
    int successCount = 0;
    int failCount = 0;
    int step = 0;
    // 估算总步数（用于进度条）
    int totalSteps = 0;
    final baseParams = config.baseParameters;
    for (final e in baseParams.entries) {
      if (e.key != 'Q_ENABLE' && e.value is num) totalSteps++;
    }
    final servoChannels = config.getServoChannelsForFC(widget.fcModel);
    totalSteps += servoChannels.length * 4 + 12;
    totalSteps += config.getParametersForWingspan(_selectedWingspan).length;
    if (config.baseParameters['Q_ENABLE'] != 1) {
      totalSteps += 20;
    } else {
      totalSteps += 30;
    }
    if (config.flightModeParameters != null ||
        config.failsafeParameters != null ||
        config.pidParameters != null) {
      totalSteps += 40;
    }
    totalSteps = totalSteps > 0 ? totalSteps : 100;
    // 2. 基本参数
    for (final entry in baseParams.entries) {
      if (entry.key == 'Q_ENABLE') continue;
      if (entry.key == 'ARMING_RUDDER') continue; // 写参前已屏蔽，结束后恢复
      if (entry.key == 'ARMING_REQUIRE') continue; // 写参前已强制为 1，结束后恢复
      if (entry.value is num) {
        final paramValue = (entry.value as num).toDouble();
        try {
          final success = await widget.setParameterSync(entry.key, paramValue);
          if (success) {
            successCount++;
            await Future.delayed(const Duration(milliseconds: 150));
          } else {
            failCount++;
          }
        } catch (e) {
          failCount++;
        }
        step++;
        onProgress?.call(step, totalSteps);
      }
    }
    // 3. 舵机通道
    for (final servo in servoChannels) {
      try {
        final ok = await widget.setParameterSync(
            'SERVO${servo.servoNumber}_FUNCTION', servo.function.toDouble());
        if (ok) successCount++;
        if (servo.function != 0) {
          double minV = 1100, maxV = 1900, trimV = 1500;
          if (servo.function == 70)
            trimV = minV;
          else if (servo.function >= 33 && servo.function <= 36) {
          } else if (servo.function == 75 || servo.function == 76) {
            minV = 1000;
            maxV = 2000;
          }
          await widget.setParameterSync('SERVO${servo.servoNumber}_MIN', minV);
          await widget.setParameterSync('SERVO${servo.servoNumber}_MAX', maxV);
          await widget.setParameterSync(
              'SERVO${servo.servoNumber}_TRIM', trimV);
        } else {
          await widget.setParameterSync(
              'SERVO${servo.servoNumber}_TRIM', 1500.0);
        }
        await Future.delayed(const Duration(milliseconds: 100));
        step++;
        onProgress?.call(step, totalSteps);
      } catch (_) {}
    }
    for (int i = 1; i <= 12; i++) {
      if (!servoChannels.any((s) => s.servoNumber == i)) {
        try {
          await widget.setParameterSync('SERVO${i}_TRIM', 1500.0);
          await Future.delayed(const Duration(milliseconds: 50));
          step++;
          onProgress?.call(step, totalSteps);
        } catch (_) {}
      }
    }
    onProgress?.call(step, totalSteps);
    // 4. 翼展参数
    final wingspanParams = config.getParametersForWingspan(_selectedWingspan);
    for (final entry in wingspanParams.entries) {
      try {
        final v = parametersToApply[entry.key] ?? entry.value;
        final ok = await widget.setParameterSync(entry.key, v);
        if (ok) successCount++;
        await Future.delayed(const Duration(milliseconds: 150));
      } catch (_) {}
      step++;
      onProgress?.call(step, totalSteps);
    }
    // 5. 固定翼返航/降落（Q_ENABLE!=1）
    if (config.baseParameters['Q_ENABLE'] != 1) {
      const names = [
        'RTL_ALTITUDE',
        'RTL_RADIUS',
        'RTL_AUTOLAND',
        'WP_LOITER_RAD',
        'TECS_LAND_ARSPD',
        'TECS_LAND_THR',
        'LAND_PF_ARSPD'
      ];
      for (final n in names) {
        if (!parametersToApply.containsKey(n)) continue;
        try {
          final ok = await widget.setParameterSync(n, parametersToApply[n]!);
          if (ok) successCount++;
          await Future.delayed(const Duration(milliseconds: 150));
          step++;
          onProgress?.call(step, totalSteps);
        } catch (_) {}
      }
      for (final e in parametersToApply.entries) {
        if (e.key.startsWith('LAUNCH_') ||
            e.key.startsWith('TKOFF_') ||
            e.key == 'NAVL1_PERIOD') {
          try {
            final ok = await widget.setParameterSync(e.key, e.value);
            if (ok) successCount++;
            await Future.delayed(const Duration(milliseconds: 150));
            step++;
            onProgress?.call(step, totalSteps);
          } catch (_) {}
        }
      }
    }
    onProgress?.call(step, totalSteps);
    // 6. VTOL parameters（Q_ENABLE==1）
    if (config.baseParameters['Q_ENABLE'] == 1) {
      final preArm = {
        'Q_ASSIST_SPEED': 10.0,
        'Q_M_SPIN_ARM': 0.10,
        'Q_M_SPIN_MIN': 0.15
      };
      for (final e in preArm.entries) {
        try {
          final v = parametersToApply[e.key] ?? e.value;
          final ok = await widget.setParameterSync(e.key, v);
          if (ok) successCount++;
          await Future.delayed(const Duration(milliseconds: 150));
          step++;
          onProgress?.call(step, totalSteps);
        } catch (_) {}
      }
      final vtol = {
        'Q_M_THST_HOVER': 0.5,
        'Q_M_SPIN_MAX': 0.95,
        'Q_A_RAT_PIT_P': 0.25,
        'Q_A_RAT_RLL_P': 0.25,
        'Q_A_RAT_YAW_P': 0.25
      };
      for (final e in vtol.entries) {
        try {
          final v = parametersToApply[e.key] ?? e.value;
          final ok = await widget.setParameterSync(e.key, v);
          if (ok) successCount++;
          await Future.delayed(const Duration(milliseconds: 150));
          step++;
          onProgress?.call(step, totalSteps);
        } catch (_) {}
      }
      for (final k in ['Q_M_PWM_MIN', 'Q_M_PWM_MAX']) {
        try {
          final v =
              parametersToApply[k] ?? (k == 'Q_M_PWM_MIN' ? 1100.0 : 1900.0);
          final ok = await widget.setParameterSync(k, v);
          if (ok) successCount++;
          await Future.delayed(const Duration(milliseconds: 150));
          step++;
          onProgress?.call(step, totalSteps);
        } catch (_) {}
      }
      for (final n in [
        'Q_LAND_FINAL_ALT',
        'Q_LAND_SPEED',
        'Q_WP_SPEED_UP',
        'Q_WP_SPEED_DN'
      ]) {
        try {
          final legacyDefault = switch (n) {
            'Q_LAND_SPEED' => ApParamUnitSpec.qLandSpeedDefaultLegacyCmS,
            'Q_WP_SPEED_UP' => ApParamUnitSpec.qWpSpeedUpDefaultLegacyCmS,
            'Q_WP_SPEED_DN' => ApParamUnitSpec.qWpSpeedDnDefaultLegacyCmS,
            _ => ApParamUnitSpec.qLandSpeedDefaultLegacyCmS,
          };
          final legacy = parametersToApply[n] ?? legacyDefault;
          final adapted = n == 'Q_LAND_SPEED'
              ? _adaptPlaneVtolWrite(n, legacy)
              : MapEntry(n, legacy);
          final ok = await widget.setParameterSync(adapted.key, adapted.value);
          if (ok) successCount++;
          await Future.delayed(const Duration(milliseconds: 150));
          step++;
          onProgress?.call(step, totalSteps);
        } catch (_) {}
      }
    }
    onProgress?.call(step, totalSteps);
    // 7. 预设参数
    final preset = <String, double>{};
    if (config.flightModeParameters != null)
      preset.addAll(config.flightModeParameters![_selectedWingspan] ?? {});
    if (config.failsafeParameters != null)
      preset.addAll(config.failsafeParameters![_selectedWingspan] ?? {});
    if (config.pidParameters != null)
      preset.addAll(config.pidParameters![_selectedWingspan] ?? {});
    for (final e in preset.entries) {
      if (parametersToApply.containsKey(e.key)) continue;
      try {
        final ok = await widget.setParameterSync(e.key, e.value);
        if (ok) successCount++;
        await Future.delayed(const Duration(milliseconds: 100));
        step++;
        onProgress?.call(step, totalSteps);
      } catch (_) {}
    }
    onProgress?.call(totalSteps, totalSteps);
    return (successCount, failCount);
  }

  /// 在飞控重启后请求最新参数
  /// 注意：此方法现在仅作为备用，主要的重启后参数请求逻辑在快速设置界面中处理
  /// 延迟一段时间等待飞控重启完成，然后检查连接状态并请求参数
  void _requestParamsAfterReboot() {
    // 延迟10秒等待飞控重启（ArduPilot通常需要5-10秒重启）
    Future.delayed(const Duration(seconds: 10), () {
      // 不依赖 widget 的 mounted 状态，直接使用 provider 和 connectionService
      // 这样可以确保即使对话框关闭后，参数请求仍然可以执行
      final connectionService = ConnectionService();
      final provider = widget.provider;

      // 如果已连接，直接请求参数列表
      if (connectionService.isConnected && provider.isConnected) {
        debugPrint('✅ [Parameter configuration] 飞控已重新连接，请求最新参数列表...（对话框内部）');
        provider.requestParameterList();
        return;
      }

      // 如果未连接，启动定期检查机制（每2秒检查一次，最多检查10次，总共20秒）
      debugPrint('⏳ [Parameter configuration] 飞控尚未重新连接，启动定期检查...（对话框内部）');
      int checkCount = 0;
      const maxChecks = 10;
      const checkInterval = Duration(seconds: 2);

      Timer.periodic(checkInterval, (timer) {
        checkCount++;

        // 检查连接状态（不依赖 widget mounted 状态）
        if (connectionService.isConnected && provider.isConnected) {
          debugPrint(
              '✅ [Parameter configuration] 飞控已重新连接（检查$checkCount次后），请求最新参数列表...（对话框内部）');
          provider.requestParameterList();
          timer.cancel();
          return;
        }

        // 达到最大检查次数，取消定时器
        if (checkCount >= maxChecks) {
          debugPrint(
              '⚠️ [Parameter configuration] 达到最大检查次数（$maxChecks次），停止检查。请手动重新连接后刷新参数。（对话框内部）');
          timer.cancel();
          return;
        }

        debugPrint(
            '⏳ [Parameter configuration] 等待飞控重新连接...（$checkCount/$maxChecks）（对话框内部）');
      });
    });
  }

  static double _frameSpeedUiFromLegacy(String paramName, double legacyFirmware) {
    if (ApParamUnitSpec.legacyCentiSpeedParams.contains(paramName)) {
      return legacyFirmware / 100.0;
    }
    return legacyFirmware;
  }

  static double _frameSpeedLegacyFromUi(String paramName, double uiValue) {
    if (ApParamUnitSpec.legacyCentiSpeedParams.contains(paramName)) {
      return uiValue * 100.0;
    }
    return uiValue;
  }

  MapEntry<String, double> _adaptPlaneVtolWrite(
    String legacyName,
    double legacyFirmwareValue,
  ) {
    final version =
        ApFirmwareVersion.parse(widget.provider.telemetryData.firmwareVersion);
    if (ApPlane47ParameterProfile.uses47(
      version: version,
      parameters: widget.provider.parameters,
    )) {
      final mapped = ApPlane47ParameterProfile.writeFromLegacy(
        legacyName,
        legacyFirmwareValue,
      );
      if (mapped != null) return mapped;
    }
    return MapEntry(legacyName, legacyFirmwareValue);
  }

  /// 参数显示格式化：整型显示为整数，浮点按需小数位（与 quick_settings 一致）
  static String _formatParamDisplayValue(String paramName, double value) {
    value = _frameSpeedUiFromLegacy(paramName, value);
    final isIntParam = paramName.contains('_MS') ||
        paramName.contains('_ALT') ||
        paramName.startsWith('RTL_') ||
        paramName.startsWith('TKOFF_') ||
        paramName == 'Q_ASSIST_SPEED' ||
        paramName == 'WP_LOITER_RAD' ||
        paramName.contains('NAVL1_') ||
        paramName.contains('_PWM_') ||
        paramName.startsWith('Q_TILT_') ||
        paramName == 'Q_LAND_FINAL_ALT';
    if (isIntParam) {
      return value.round().toString();
    }
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(value.abs() < 1 ? 2 : 1);
  }

  /// 初始化参数控制器
  void _initializeControllers() {
    _parameterControllers = {};
    _parameterFocusNodes = {};

    final config = FrameParameterPreset.getConfig(
      fcModel: widget.fcModel,
      frameType: widget.frameType,
    );

    if (config == null) return;

    // 获取当前翼展的参数值
    final params = config.getAllParameters(_selectedWingspan);

    // 为每个参数创建控制器（显示格式与 quick_settings 一致）
    for (final entry in params.entries) {
      final v = entry.value;
      final text = _formatParamDisplayValue(entry.key, v.toDouble());
      _parameterControllers[entry.key] = TextEditingController(text: text);
      _parameterFocusNodes[entry.key] = FocusNode();
    }
  }

  /// 更新翼展类别
  void _updateWingspan(WingspanCategory wingspan) {
    setState(() {
      _selectedWingspan = wingspan;
    });
    // 更新参数值但不重新创建控制器
    _updateParameterValues();
  }

  /// 更新参数值（根据新的翼展类别）
  void _updateParameterValues() {
    final config = FrameParameterPreset.getConfig(
      fcModel: widget.fcModel,
      frameType: widget.frameType,
    );

    if (config == null) return;

    // 更新翼展相关参数的值（使用统一显示格式）
    final wingspanParams = config.getParametersForWingspan(_selectedWingspan);
    for (final entry in wingspanParams.entries) {
      if (_parameterControllers.containsKey(entry.key)) {
        _parameterControllers[entry.key]!.text =
            _formatParamDisplayValue(entry.key, entry.value);
      }
    }

    // 更新返航/降落与抛飞参数（非垂起固定翼）
    if (config.baseParameters['Q_ENABLE'] != 1) {
      final preset = config.launchParameters?[_selectedWingspan] ??
          const <String, double>{};
      for (final entry in preset.entries) {
        if (_parameterControllers.containsKey(entry.key)) {
          _parameterControllers[entry.key]!.text =
              _formatParamDisplayValue(entry.key, entry.value);
        }
      }
    }

    // 更新 VTOL 必须/推荐首飞参数（悬停油门统一 0.5）
    if (config.baseParameters['Q_ENABLE'] == 1) {
      const qMThstHover = 0.5;
      if (_parameterControllers.containsKey('Q_M_THST_HOVER')) {
        _parameterControllers['Q_M_THST_HOVER']!.text =
            _formatParamDisplayValue('Q_M_THST_HOVER', qMThstHover);
      }
    }
  }

  /// Apply参数
  Future<void> _applyParameters() async {
    final screenContext = context;
    if (!widget.provider.isConnected) {
      CustomAlert.showError(
        screenContext,
        _t(
            zh: AppText.ui('未连接到飞控，无法设置参数'),
            en: 'Not connected to FC, unable to set parameters'),
        duration: const Duration(seconds: 2),
      );
      return;
    }

    setState(() {
      _isApplying = true;
    });

    try {
      final config = FrameParameterPreset.getConfig(
        fcModel: widget.fcModel,
        frameType: widget.frameType,
      );

      if (config == null) {
        CustomAlert.showError(context,
            _t(zh: '无法获取参数配置', en: 'Unable to get parameter configuration'),
            duration: const Duration(seconds: 2));
        return;
      }

      // 收集用户修改的参数值
      final parametersToApply = <String, double>{};
      for (final entry in _parameterControllers.entries) {
        final value = double.tryParse(entry.value.text);
        if (value != null) {
          final legacy = _frameSpeedLegacyFromUi(entry.key, value);
          parametersToApply[entry.key] = legacy;
        }
      }
      if (config.baseParameters['ARMING_RUDDER'] != null &&
          !parametersToApply.containsKey('ARMING_RUDDER')) {
        parametersToApply['ARMING_RUDDER'] =
            (config.baseParameters['ARMING_RUDDER'] as num).toDouble();
      }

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
        [parametersToApply],
      );
      await ParamImportArmingHelper.suppressArmingRequireBeforeImport(
        connectionService,
        targetSystem,
        targetComponent,
        widget.provider.parameters,
        [parametersToApply],
      );
      // 立即保存，使 ARMING_RUDDER=0 写入 EEPROM，避免后续写参触发飞控重启时从 EEPROM 读出旧值导致真解锁
      if (connectionService.isConnected &&
          widget.saveParametersToEeprom != null) {
        await widget.saveParametersToEeprom!();
        await Future.delayed(_saveToEepromWaitAfter); // 方案 A：保存后等待再继续
      }

      // 检查Q_ENABLE参数（从配置中获取，不是从用户输入）
      final currentQEnable =
          widget.provider.parameters['Q_ENABLE']?.toInt() ?? 0;
      final expectedQEnable = config.baseParameters['Q_ENABLE'] as int? ?? 0;
      final needsReboot = currentQEnable != expectedQEnable;

      // 如果Q_ENABLE需要修改，先提醒用户
      if (needsReboot) {
        if (!screenContext.mounted) return;
        final shouldContinue = await showDialog<bool>(
          context: screenContext,
          builder: (context) => AlertDialog(
            backgroundColor: Theme.of(context).brightness == Brightness.dark
                ? FrostedGlassTheme.of(context).controlBackground
                : Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Text(
              expectedQEnable == 1
                  ? _t(zh: '需要启用垂起模式', en: 'VTOL mode needs to be enabled')
                  : _t(zh: '需要禁用垂起模式', en: 'VTOL mode needs to be disabled'),
              style: const TextStyle(color: Colors.orange),
            ),
            content: Text(
              _t(
                  zh: '检测到Q_ENABLE将从 $currentQEnable 修改为 $expectedQEnable。\n\n修改Q_ENABLE参数需要重启飞控才能生效。\n\n点击“确认并重启”后将：\n1. 仅设置 Q_ENABLE = $expectedQEnable\n2. 保存并重启飞控\n3. 重启后将自动继续设置其余参数（基本参数、舵机、VTOL等）\n\n是否继续？',
                  en: 'Q_ENABLE will be changed from $currentQEnable to $expectedQEnable.\n\nA reboot is required for Q_ENABLE to take effect.\n\nAfter tapping "Confirm and reboot", the app will:\n1. Set only Q_ENABLE = $expectedQEnable\n2. Save and reboot FC\n3. Continue applying remaining parameters after reboot (base/servo/VTOL, etc.)\n\nContinue?'),
              style:
                  TextStyle(color: FrostedGlassTheme.of(context).textSecondary),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(_t(zh: '取消', en: 'Cancel')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(_t(zh: '确认并重启', en: 'Confirm and reboot')),
              ),
            ],
          ),
        );

        if (shouldContinue != true) {
          if (!mounted) return;
          setState(() {
            _isApplying = false;
          });
          return;
        }
      }

      int successCount = 0;
      int failCount = 0;

      // 1. 最先设置Q_ENABLE（如果需要修改）
      if (needsReboot) {
        try {
          final success = await widget.setParameterSync(
              'Q_ENABLE', expectedQEnable.toDouble());
          if (success) {
            successCount++;
            debugPrint(
                '✅ [Parameter configuration] Q_ENABLE = $expectedQEnable 已设置（需重启生效）');
            await Future.delayed(const Duration(milliseconds: 300));
          } else {
            failCount++;
            debugPrint('❌ [Parameter configuration] 设置Q_ENABLE失败');
          }
        } catch (e) {
          debugPrint('❌ [Parameter configuration] 设置Q_ENABLE失败: $e');
          failCount++;
        }
        await widget.saveParametersToEeprom?.call();
        await Future.delayed(_saveToEepromWaitAfter); // 方案 A：保存后等待再重启
        if (connectionService.isConnected) {
          final fcT2 = widget.provider.resolveMavlinkAutopilotCommandTarget();
          final targetSystem = fcT2.$1;
          final targetComponent = fcT2.$2;
          final rebootResult = await MavlinkCommandBuilder.sendRebootCommand(
            connectionService,
            targetSystem,
            targetComponent,
          );
          if (rebootResult) {
            if (!mounted) return;
            setState(() {
              _isApplying = false;
              _isWaitingForReboot = true;
            });
            _waitForRebootThenApplyRemaining(
              config,
              parametersToApply,
              successCount,
              failCount,
              expectedQEnable,
            );
          } else {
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
              if (!screenContext.mounted) return;
              CustomAlert.showError(
                  screenContext,
                  _t(
                      zh: AppText.ui('重启命令发送失败，请手动重启飞控'),
                      en: 'Failed to send reboot command, please reboot the flight controller manually'),
                  duration: const Duration(seconds: 3));
            }
          }
        } else {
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
            if (!screenContext.mounted) return;
            CustomAlert.showError(
                screenContext,
                _t(
                    zh: AppText.ui('未连接，无法发送重启命令'),
                    en: 'Not connected, cannot send reboot command'),
                duration: const Duration(seconds: 2));
          }
        }
        return;
      }

      // 2. 设置基本参数（FRAME_TYPE, FRAME_CLASS等，排除Q_ENABLE，这些参数用户不可修改，自动Apply）
      final baseParams = config.baseParameters;
      for (final entry in baseParams.entries) {
        if (entry.key == 'Q_ENABLE') continue; // Q_ENABLE已经在上面处理了
        if (entry.key == 'ARMING_RUDDER') continue; // 写参前已屏蔽，结束后恢复
        if (entry.key == 'ARMING_REQUIRE') continue; // 写参前已强制为 1，结束后恢复
        if (entry.value is num) {
          final paramValue = (entry.value as num).toDouble();
          try {
            final success =
                await widget.setParameterSync(entry.key, paramValue);
            if (success) {
              successCount++;
              debugPrint(
                  '✅ [Parameter configuration] ${entry.key} = $paramValue 已设置');
              await Future.delayed(const Duration(milliseconds: 150));
            } else {
              failCount++;
              debugPrint('❌ [Parameter configuration] 设置${entry.key}失败');
            }
          } catch (e) {
            debugPrint('❌ [Parameter configuration] 设置${entry.key}失败: $e');
            failCount++;
          }
        }
      }

      // 3. 设置舵机通道配置（根据飞控型号调整，AET-H743-Basic的S1、S2不能接舵机）
      // 注意：不仅要设置FUNCTION，还要设置MIN、MAX、TRIM值，确保舵机响应正常
      final servoChannels = config.getServoChannelsForFC(widget.fcModel);
      for (final servo in servoChannels) {
        final functionParamName = 'SERVO${servo.servoNumber}_FUNCTION';

        // 先设置FUNCTION
        bool functionSuccess = false;
        try {
          functionSuccess = await widget.setParameterSync(
              functionParamName, servo.function.toDouble());
          if (functionSuccess) {
            successCount++;
            debugPrint(
                '✅ [Parameter configuration] $functionParamName = ${servo.function} (${servo.description}) 已设置');
            await Future.delayed(const Duration(milliseconds: 150));
          } else {
            failCount++;
            debugPrint(
                '⚠️ [Parameter configuration] 设置$functionParamName返回false（可能已存在相同值）');
          }
        } catch (e) {
          debugPrint('❌ [Parameter configuration] 设置$functionParamName失败: $e');
          failCount++;
        }

        // 无论FUNCTION设置是否成功，都尝试设置MIN、MAX、TRIM值
        // 根据不同的舵机功能类型，设置不同的MIN、MAX、TRIM值
        if (servo.function != 0) {
          double minValue;
          double maxValue;
          double trimValue;

          if (servo.function == 70) {
            // 油门（Throttle）
            minValue = 1100.0;
            maxValue = 1900.0;
            trimValue = minValue; // TRIM等于MIN（1100）
          } else if (servo.function >= 33 && servo.function <= 36) {
            // 电机（Motor1-4，function 33-36）
            minValue = 1100.0;
            maxValue = 1900.0;
            trimValue = 1500.0; // 电机TRIM使用标准中位值1500
          } else if (servo.function == 75 || servo.function == 76) {
            // 倾转电机（TiltMotor，function 75-76）
            minValue = 1000.0;
            maxValue = 2000.0;
            trimValue = 1500.0; // 倾转电机使用标准中位值1500，范围更广
          } else {
            // 普通舵机（Aileron/Elevator/Rudder等，function 4/19/21等）
            minValue = 1100.0;
            maxValue = 1900.0;
            trimValue = 1500.0; // 舵机TRIM使用标准中位值1500
          }

          // 设置MIN值
          try {
            final minParamName = 'SERVO${servo.servoNumber}_MIN';
            final minSuccess =
                await widget.setParameterSync(minParamName, minValue);
            if (minSuccess) {
              successCount++;
              debugPrint(
                  '✅ [Parameter configuration] $minParamName = $minValue 已设置');
            } else {
              debugPrint(
                  '⚠️ [Parameter configuration] 设置$minParamName返回false（可能已存在相同值）');
            }
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint(
                '❌ [Parameter configuration] 设置SERVO${servo.servoNumber}_MIN失败: $e');
            failCount++;
          }

          // 设置MAX值
          try {
            final maxParamName = 'SERVO${servo.servoNumber}_MAX';
            final maxSuccess =
                await widget.setParameterSync(maxParamName, maxValue);
            if (maxSuccess) {
              successCount++;
              debugPrint(
                  '✅ [Parameter configuration] $maxParamName = $maxValue 已设置');
            } else {
              debugPrint(
                  '⚠️ [Parameter configuration] 设置$maxParamName返回false（可能已存在相同值）');
            }
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint(
                '❌ [Parameter configuration] 设置SERVO${servo.servoNumber}_MAX失败: $e');
            failCount++;
          }

          // 设置TRIM值（中位值）- 这是最关键的值
          try {
            final trimParamName = 'SERVO${servo.servoNumber}_TRIM';
            final trimSuccess =
                await widget.setParameterSync(trimParamName, trimValue);
            if (trimSuccess) {
              successCount++;
              debugPrint(
                  '✅ [Parameter configuration] $trimParamName = $trimValue 已设置');
            } else {
              debugPrint(
                  '⚠️ [Parameter configuration] 设置$trimParamName返回false（可能已存在相同值，需要验证）');
            }
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint(
                '❌ [Parameter configuration] 设置SERVO${servo.servoNumber}_TRIM失败: $e');
            failCount++;
          }
        } else {
          // function=0（禁用）的通道：只设置TRIM值为1500，避免旧参数残留
          try {
            final trimParamName = 'SERVO${servo.servoNumber}_TRIM';
            final trimSuccess =
                await widget.setParameterSync(trimParamName, 1500.0);
            if (trimSuccess) {
              successCount++;
              debugPrint(
                  '✅ [Parameter configuration] $trimParamName = 1500 已设置 (功能: None/禁用，避免旧参数残留)');
            } else {
              debugPrint(
                  '⚠️ [Parameter configuration] 设置$trimParamName返回false（可能已存在相同值）');
            }
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint(
                '❌ [Parameter configuration] 设置SERVO${servo.servoNumber}_TRIM失败: $e');
            failCount++;
          }
        }
      }

      // 确保所有12个舵机通道的TRIM值都被正确设置（防止遗漏）
      final configuredServoNumbers =
          servoChannels.map((s) => s.servoNumber).toSet();
      for (int i = 1; i <= 12; i++) {
        if (!configuredServoNumbers.contains(i)) {
          try {
            final trimParamName = 'SERVO${i}_TRIM';
            final trimSuccess =
                await widget.setParameterSync(trimParamName, 1500.0);
            if (trimSuccess) {
              successCount++;
              debugPrint(
                  '✅ [Parameter configuration] $trimParamName = 1500 已设置 (未配置通道，确保中位值正确)');
            }
            await Future.delayed(const Duration(milliseconds: 50));
          } catch (e) {
            debugPrint(
                '⚠️ [Parameter configuration] 设置SERVO${i}_TRIM失败（可能不需要设置）: $e');
          }
        }
      }

      // 4. 设置翼展相关参数
      final wingspanParams = config.getParametersForWingspan(_selectedWingspan);
      for (final entry in wingspanParams.entries) {
        final paramValue = parametersToApply[entry.key] ?? entry.value;
        try {
          final success = await widget.setParameterSync(entry.key, paramValue);
          if (success) {
            successCount++;
            debugPrint(
                '✅ [Parameter configuration] ${entry.key} = $paramValue 已设置');
            await Future.delayed(const Duration(milliseconds: 150));
          } else {
            failCount++;
            debugPrint('❌ [Parameter configuration] 设置${entry.key}失败');
          }
        } catch (e) {
          debugPrint('❌ [Parameter configuration] 设置${entry.key}失败: $e');
          failCount++;
        }
      }

      // 5. 设置返航和降落参数（非垂起固定翼）
      if (config.baseParameters['Q_ENABLE'] != 1) {
        // ArduPlane/Plane 固定翼返航/降落相关参数
        const fixedWingRtlLandParams = [
          'RTL_ALTITUDE',
          'RTL_RADIUS',
          'RTL_AUTOLAND',
          'WP_LOITER_RAD',
          'TECS_LAND_ARSPD',
          'TECS_LAND_THR',
          'LAND_PF_ARSPD',
        ];

        for (final paramName in fixedWingRtlLandParams) {
          if (!parametersToApply.containsKey(paramName)) continue;
          try {
            final success = await widget.setParameterSync(
                paramName, parametersToApply[paramName]!);
            if (success) {
              successCount++;
              await Future.delayed(const Duration(milliseconds: 150));
            } else {
              failCount++;
            }
          } catch (e) {
            debugPrint('❌ [Parameter configuration] 设置$paramName失败: $e');
            failCount++;
          }
        }
        // 抛飞/起飞参数（LAUNCH_*, TKOFF_*, NAVL1_PERIOD）
        for (final entry in parametersToApply.entries) {
          final name = entry.key;
          if (name.startsWith('LAUNCH_') ||
              name.startsWith('TKOFF_') ||
              name == 'NAVL1_PERIOD') {
            try {
              final success = await widget.setParameterSync(name, entry.value);
              if (success) {
                successCount++;
                await Future.delayed(const Duration(milliseconds: 150));
              } else {
                failCount++;
              }
            } catch (e) {
              debugPrint('❌ [Parameter configuration] 设置$name失败: $e');
              failCount++;
            }
          }
        }
      }

      // 6. 设置VTOL电机和PID参数（仅在Q_ENABLE=1时设置）
      if (config.baseParameters['Q_ENABLE'] == 1) {
        // PreArm必需参数列表（必须设置）
        final requiredPreArmParams = [
          'Q_ASSIST_SPEED',
          'Q_M_SPIN_ARM',
          'Q_M_SPIN_MIN'
        ];
        // 其他VTOL parameters
        final vtolParams = [
          'Q_M_THST_HOVER',
          'Q_M_SPIN_MAX',
          'Q_A_RAT_PIT_P',
          'Q_A_RAT_RLL_P',
          'Q_A_RAT_YAW_P'
        ];

        // 先设置PreArm必需参数
        for (final paramName in requiredPreArmParams) {
          double paramValue;
          if (parametersToApply.containsKey(paramName)) {
            paramValue = parametersToApply[paramName]!;
          } else {
            // 如果没有用户输入，使用默认值
            switch (paramName) {
              case 'Q_ASSIST_SPEED':
                paramValue = 10.0; // 单位 m/s，默认 10
                break;
              case 'Q_M_SPIN_ARM':
                paramValue = 0.10; // 10% - 解锁后电机怠速转速，必须小于Q_M_SPIN_MIN
                break;
              case 'Q_M_SPIN_MIN':
                paramValue = 0.15; // 15% - 飞行中电机最小转速，必须大于Q_M_SPIN_ARM
                break;
              default:
                continue;
            }
          }

          // 验证参数值：确保Q_M_SPIN_ARM < Q_M_SPIN_MIN（官方要求）
          if (paramName == 'Q_M_SPIN_ARM' &&
              parametersToApply.containsKey('Q_M_SPIN_MIN')) {
            final spinMin = parametersToApply['Q_M_SPIN_MIN']!;
            if (paramValue >= spinMin) {
              debugPrint(
                  '⚠️ [Parameter configuration] Q_M_SPIN_ARM ($paramValue) 必须小于 Q_M_SPIN_MIN ($spinMin)，自动调整...');
              paramValue = spinMin - 0.03; // 确保至少相差0.03（官方建议最小值）
              if (paramValue < 0) paramValue = 0.0; // 确保不小于0
              if (_parameterControllers.containsKey('Q_M_SPIN_ARM')) {
                _parameterControllers['Q_M_SPIN_ARM']!.text =
                    paramValue.toStringAsFixed(2);
              }
            }
          }
          // 验证参数值：确保Q_M_SPIN_MIN > Q_M_SPIN_ARM（反向验证）
          if (paramName == 'Q_M_SPIN_MIN' &&
              parametersToApply.containsKey('Q_M_SPIN_ARM')) {
            final spinArm = parametersToApply['Q_M_SPIN_ARM']!;
            if (paramValue <= spinArm) {
              debugPrint(
                  '⚠️ [Parameter configuration] Q_M_SPIN_MIN ($paramValue) 必须大于 Q_M_SPIN_ARM ($spinArm)，自动调整...');
              paramValue = spinArm + 0.03; // 确保至少相差0.03（官方建议最小值）
              if (_parameterControllers.containsKey('Q_M_SPIN_MIN')) {
                _parameterControllers['Q_M_SPIN_MIN']!.text =
                    paramValue.toStringAsFixed(2);
              }
            }
          }

          try {
            final success =
                await widget.setParameterSync(paramName, paramValue);
            if (success) {
              successCount++;
              debugPrint(
                  '✅ [Parameter configuration] $paramName = $paramValue 已设置（PreArm必需参数）');
              await Future.delayed(const Duration(milliseconds: 150));
            } else {
              failCount++;
              debugPrint('❌ [Parameter configuration] 设置$paramName失败');
            }
          } catch (e) {
            debugPrint('❌ [Parameter configuration] 设置$paramName失败: $e');
            failCount++;
          }
        }

        // 再设置其他VTOL parameters（即使用户没有输入，也要设置默认值）
        for (final paramName in vtolParams) {
          double paramValue;
          if (parametersToApply.containsKey(paramName)) {
            paramValue = parametersToApply[paramName]!;
          } else {
            // 如果没有用户输入，使用默认值
            switch (paramName) {
              case 'Q_M_THST_HOVER':
                paramValue = 0.5; // 悬停油门不论翼展统一 0.5
                break;
              case 'Q_M_SPIN_MAX':
                paramValue = 0.95; // 95%
                break;
              case 'Q_A_RAT_PIT_P':
                paramValue = 0.25; // 默认值
                break;
              case 'Q_A_RAT_RLL_P':
                paramValue = 0.25; // 默认值
                break;
              case 'Q_A_RAT_YAW_P':
                paramValue = 0.25; // 默认值
                break;
              default:
                continue; // 跳过未知参数
            }
          }

          try {
            final success =
                await widget.setParameterSync(paramName, paramValue);
            if (success) {
              successCount++;
              debugPrint(
                  '✅ [Parameter configuration] $paramName = $paramValue 已设置（${parametersToApply.containsKey(paramName) ? "用户输入" : "默认值"}）');
              await Future.delayed(const Duration(milliseconds: 150));
            } else {
              failCount++;
              debugPrint('❌ [Parameter configuration] 设置$paramName失败');
            }
          } catch (e) {
            debugPrint('❌ [Parameter configuration] 设置$paramName失败: $e');
            failCount++;
          }
        }

        // 设置电机PWM参数（必需参数，使用默认值）
        final motorPwmParams = {
          'Q_M_PWM_MIN': 1100.0, // 默认1100微秒（根据大多数电调）
          'Q_M_PWM_MAX': 1900.0, // 默认1900微秒（根据大多数电调）
        };

        for (final entry in motorPwmParams.entries) {
          // 如果用户已经输入了值，使用用户输入的值，否则使用默认值
          final paramValue = parametersToApply[entry.key] ?? entry.value;
          try {
            final success =
                await widget.setParameterSync(entry.key, paramValue);
            if (success) {
              successCount++;
              debugPrint(
                  '✅ [Parameter configuration] ${entry.key} = $paramValue 已设置（${parametersToApply.containsKey(entry.key) ? "用户输入" : "默认值"}）');
              await Future.delayed(const Duration(milliseconds: 150));
            } else {
              failCount++;
              debugPrint('❌ [Parameter configuration] 设置${entry.key}失败');
            }
          } catch (e) {
            debugPrint('❌ [Parameter configuration] 设置${entry.key}失败: $e');
            failCount++;
          }
        }

        // VTOL 降落与爬升参数（界面展示项，从 parametersToApply 或默认值写入）
        final vtolLandParams = <String>[
          'Q_LAND_FINAL_ALT',
          'Q_LAND_SPEED',
          'Q_WP_SPEED_UP',
          'Q_WP_SPEED_DN'
        ];
        if (config.baseParameters['Q_TILT_ENABLE'] == 1) {
          vtolLandParams.insert(0, 'Q_TILT_MAX');
        }
        for (final paramName in vtolLandParams) {
          double paramValue;
          if (parametersToApply.containsKey(paramName)) {
            paramValue = parametersToApply[paramName]!;
          } else {
            switch (paramName) {
              case 'Q_TILT_MAX':
                paramValue = 60.0;
                break;
              case 'Q_LAND_FINAL_ALT':
                paramValue = 5.0;
                break;
              case 'Q_LAND_SPEED':
                paramValue = ApParamUnitSpec.qLandSpeedDefaultLegacyCmS;
                break;
              case 'Q_WP_SPEED_UP':
                paramValue = ApParamUnitSpec.qWpSpeedUpDefaultLegacyCmS;
                break;
              case 'Q_WP_SPEED_DN':
                paramValue = ApParamUnitSpec.qWpSpeedDnDefaultLegacyCmS;
                break;
              default:
                continue;
            }
          }
          try {
            final writeEntry = paramName == 'Q_LAND_SPEED'
                ? _adaptPlaneVtolWrite(paramName, paramValue)
                : MapEntry(paramName, paramValue);
            final success = await widget.setParameterSync(
                writeEntry.key, writeEntry.value);
            if (success) {
              successCount++;
              debugPrint(
                  '✅ [Parameter configuration] ${writeEntry.key} = ${writeEntry.value} 已设置');
              await Future.delayed(const Duration(milliseconds: 150));
            } else {
              failCount++;
            }
          } catch (e) {
            debugPrint('❌ [Parameter configuration] 设置$paramName失败: $e');
            failCount++;
          }
        }
      }

      // 7. Apply预设参数（飞行模式、失控保护、PID；不含电源/电池）
      if (config.flightModeParameters != null ||
          config.failsafeParameters != null ||
          config.pidParameters != null) {
        final presetParams = <String, double>{};

        // 收集预设参数
        if (config.flightModeParameters != null) {
          final flightModeParams =
              config.flightModeParameters![_selectedWingspan] ?? {};
          presetParams.addAll(flightModeParams);
        }
        if (config.failsafeParameters != null) {
          final failsafeParams =
              config.failsafeParameters![_selectedWingspan] ?? {};
          presetParams.addAll(failsafeParams);
        }
        if (config.pidParameters != null) {
          final pidParams = config.pidParameters![_selectedWingspan] ?? {};
          presetParams.addAll(pidParams);
        }

        // Apply预设参数（如果用户没有手动修改这些参数）
        for (final entry in presetParams.entries) {
          // 如果用户已经在UI中修改了这个参数，使用用户的值，否则使用预设值
          final userValue = parametersToApply[entry.key];
          final paramValue = userValue ?? entry.value;

          // 如果用户没有修改，使用预设值
          if (userValue == null) {
            try {
              final success =
                  await widget.setParameterSync(entry.key, paramValue);
              if (success) {
                successCount++;
                debugPrint(
                    '✅ [Parameter configuration] ${entry.key} = $paramValue 已设置（预设值）');
                await Future.delayed(const Duration(milliseconds: 100));
              } else {
                failCount++;
                debugPrint('❌ [Parameter configuration] 设置${entry.key}失败');
              }
            } catch (e) {
              debugPrint('❌ [Parameter configuration] 设置${entry.key}失败: $e');
              failCount++;
            }
          }
        }
      }

      // 7.5 保存到飞控存储
      if (widget.saveParametersToEeprom != null) {
        try {
          await widget.saveParametersToEeprom!();
          await Future.delayed(_saveToEepromWaitAfter); // 方案 A：保存后等待再重启
          debugPrint('✅ [Parameter configuration] 已发送保存到飞控存储命令');
        } catch (e) {
          debugPrint('⚠️ [Parameter configuration] 保存到飞控存储失败: $e');
        }
      }

      // 8. 无根参数变更时，导入完成后自动重启以确保参数生效
      if (mounted) {
        setState(() {
          _isWaitingForReboot = true;
        });
        final connectionService = ConnectionService();
        final provider = widget.provider;
        final fcT3 = provider.resolveMavlinkAutopilotCommandTarget();
        final targetSystem = fcT3.$1;
        final targetComponent = fcT3.$2;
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
            if (!screenContext.mounted) return;
            setState(() => _isWaitingForReboot = false);
            CustomAlert.showSuccess(
              screenContext,
              _t(
                  zh: '${AppText.ui('参数设置成功！成功: ')}${successCount}${AppText.ui('，失败: ')}${failCount}${!rebootResult ? '（重启命令发送失败，请手动重启）' : ''}',
                  en: 'Parameter setup succeeded! Success: $successCount, Failed: $failCount${!rebootResult ? ' (Reboot command failed, please reboot manually)' : ''}'),
              duration: const Duration(seconds: 2),
            );
            Navigator.of(screenContext).pop(true);
          }
          return;
        }
        // 等飞控真正重启就绪（重连任务 + 重启后新 HEARTBEAT），避免在重启期间误判已完成
        final ready = await provider.waitForFcRebootAndReady(
          reconnectTimeout: const Duration(seconds: 45),
          heartbeatTimeout: const Duration(seconds: 15),
          postHeartbeatDelay: const Duration(seconds: 1),
          keepAutoParamSuppressed: false,
          keepLockStateSuppressed: false,
        );
        if (!mounted) return;
        if (!ready) {
          setState(() => _isWaitingForReboot = false);
          CustomAlert.showWarning(
              context,
              _t(
                  zh: AppText.ui('自动重连未成功，请手动重新连接飞控（在连接设置中操作），连接成功后刷新参数。'),
                  en: 'Auto reconnection failed. Please reconnect the FC manually in connection settings, then refresh parameters after connection succeeds.'),
              duration: const Duration(seconds: 5));
          Navigator.of(context).pop(true);
          return;
        }
        final restoreVal =
            _armingRudderToRestore?.intended ?? _armingRudderToRestore?.original;
        if (restoreVal != null) {
          await ParamImportArmingHelper.restoreArmingRudderAfterImport(
            connectionService,
            targetSystem,
            targetComponent,
            restoreVal,
          );
        }
        if (!mounted) return;
        setState(() => _isWaitingForReboot = false);
        provider.requestParameterList();
        CustomAlert.showSuccess(
          screenContext,
          _t(
              zh: '${AppText.ui('参数设置成功！成功: ')}${successCount}${AppText.ui('，失败: ')}${failCount}',
              en: 'Parameter setup succeeded! Success: $successCount, Failed: $failCount'),
          duration: const Duration(seconds: 3),
        );
        Navigator.of(screenContext).pop(true);
      }
    } catch (e) {
      debugPrint('❌ [Parameter configuration] Apply参数失败: $e');
      if (mounted) {
        CustomAlert.showError(
          context,
          _t(zh: '参数设置失败: $e', en: 'Parameter setting failed: $e'),
          duration: const Duration(seconds: 3),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isApplying = false;
        });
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

    final config = FrameParameterPreset.getConfig(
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
              _t(
                  zh: '固定翼机架参数配置',
                  en: 'Fixed-wing frame parameter configuration'),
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
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildLeftPanel(),
                Expanded(
                  child: _buildRightPanel(config),
                ),
              ],
            ),
    );
  }

  /// 构建左侧面板（飞机图片）
  Widget _buildLeftPanel() {
    final glass = FrostedGlassTheme.of(context);
    return Container(
      width: 300,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(
          right: BorderSide(
            color: glass.panelBorder.withOpacity(0.4),
            width: 1,
          ),
        ),
      ),
      child: Column(
        children: [
          // 飞机图片（大图）
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: glass.controlBackground,
                borderRadius: BorderRadius.circular(AgcRadius.sm),
              ),
              child: Builder(
                builder: (context) {
                  final imagePath = widget.imagePath;
                  final fallback = Center(
                    child: Icon(
                      Icons.airplanemode_active,
                      size: 100,
                      color: glass.iconColor.withOpacity(0.5),
                    ),
                  );

                  if (imagePath.toLowerCase().endsWith('.svg')) {
                    return SvgPicture.asset(
                      imagePath,
                      fit: BoxFit.contain,
                      placeholderBuilder: (_) => fallback,
                      colorFilter: ColorFilter.mode(
                        glass.iconColor.withOpacity(0.7),
                        BlendMode.srcIn,
                      ),
                    );
                  }

                  return Image.asset(
                    imagePath,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => fallback,
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          // 机架类型描述
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: glass.controlBackground,
              borderRadius: BorderRadius.circular(AgcRadius.sm),
            ),
            child: Text(
              widget.description,
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: AgcType.bodySmall,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建右侧面板（Parameter configuration）
  Widget _buildRightPanel(FrameParameterConfig config) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 翼展选择
          _buildWingspanSelector(),
          const SizedBox(height: 16),
          // 舵机通道配置（信息显示，不可编辑）
          _buildServoInfoSection(config),
          // 非垂起固定翼：显示Throw launch and return parameters
          if (config.baseParameters['Q_ENABLE'] != 1) ...[
            const SizedBox(height: 16),
            _buildParameterSection(
              title:
                  _t(zh: '抛投起飞与返航参数', en: 'Throw launch and return parameters'),
              parameters: _getLaunchAndReturnParameters(config),
            ),
            // 注意：PID参数不在此处显示，会在后台自动写入，如需调整请进入PID界面设置
          ],
          // VTOL parameters（如果是VTOL机架）
          if (config.baseParameters['Q_ENABLE'] == 1) ...[
            const SizedBox(height: 16),
            _buildParameterSection(
              title: _t(zh: '垂起参数', en: 'VTOL parameters'),
              parameters: _getVTOLParameters(config),
            ),
            // 注意：VTOL PID参数不在此处显示，会在后台自动写入，如需调整请进入PID界面设置
          ],
          const SizedBox(height: 16),
          // 操作按钮
          _buildActionButtons(),
        ],
      ),
    );
  }

  /// 构建翼展选择器
  Widget _buildWingspanSelector() {
    final glass = FrostedGlassTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.panelBorder.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _t(zh: '翼展选择', en: 'Wingspan'),
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: WingspanCategory.values.map((wingspan) {
              final isSelected = _selectedWingspan == wingspan;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: InkWell(
                    onTap: () => _updateWingspan(wingspan),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          vertical: 12, horizontal: 8),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.blue.withOpacity(0.3)
                            : glass.controlBackground,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isSelected
                              ? Colors.blue
                              : glass.panelBorder.withOpacity(0.3),
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            cfgText(wingspan.label),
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
                            cfgText(wingspan.range),
                            style: TextStyle(
                              color: isSelected
                                  ? Colors.blue.withOpacity(0.8)
                                  : Colors.white.withOpacity(0.7),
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

  /// 构建参数分组
  Widget _buildParameterSection({
    required String title,
    required Map<String, ParameterInfo> parameters,
  }) {
    if (parameters.isEmpty) {
      return const SizedBox.shrink();
    }

    final glass = FrostedGlassTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.panelBorder.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ...parameters.entries.map((entry) => _buildParameterField(
                paramName: entry.key,
                paramInfo: entry.value,
              )),
        ],
      ),
    );
  }

  /// 构建舵机通道信息显示（只读）
  Widget _buildServoInfoSection(FrameParameterConfig config) {
    final glass = FrostedGlassTheme.of(context);
    final servoChannels = config.getServoChannelsForFC(widget.fcModel);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.panelBorder.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _t(zh: '舵机通道配置', en: 'Servo channel configuration'),
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ...servoChannels.map((servo) {
            final rotationLabel =
                _getMotorRotationLabel(config: config, servo: servo);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 60,
                    child: Text(
                      'S${servo.servoNumber}:',
                      style: TextStyle(
                        color: glass.textPrimary,
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 60,
                    child: Text(
                      '${servo.function}',
                      style: TextStyle(
                        color: Colors.blue.withOpacity(0.9),
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            '${cfgText(servo.description)} '
                            '(${cfgText(servo.physicalConnection)})',
                            style: TextStyle(
                              color: glass.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        if (rotationLabel != null) ...[
                          const SizedBox(width: 8),
                          Tooltip(
                            message: AppText.tr('旋向为俯视（从上往下看）', 'Rotation shown from above (top view)'),
                            child: _buildRotationChip(rotationLabel),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  /// 获取电机旋向标签（仅 Motor1~Motor4 / function=33~36）
  ///
  /// 旋向定义：俯视（从上往下看），顺时针=CW，逆时针=CCW
  String? _getMotorRotationLabel({
    required FrameParameterConfig config,
    required ServoChannelConfig servo,
  }) {
    int? motorNumber;
    switch (servo.function) {
      case 33:
        motorNumber = 1;
        break;
      case 34:
        motorNumber = 2;
        break;
      case 35:
        motorNumber = 3;
        break;
      case 36:
        motorNumber = 4;
        break;
      default:
        return null;
    }

    final qFrameClass =
        (config.baseParameters['Q_FRAME_CLASS'] as num?)?.toInt();
    final qFrameType = (config.baseParameters['Q_FRAME_TYPE'] as num?)?.toInt();

    // QuadPlane/ArduCopter：电机序号与旋向按 ArduPilot 官方 “VTOL Motor Ordering / Copter motor layout”
    // - Quad X/Plus/V：Motor1,2=CCW；Motor3,4=CW
    // - Quad H：方向相反（Motor1,2=CW；Motor3,4=CCW）
    if (qFrameClass == 1) {
      final isH = qFrameType == 3;
      final isCcw = isH
          ? (motorNumber == 3 || motorNumber == 4)
          : (motorNumber == 1 || motorNumber == 2);
      return isCcw ? '逆时针' : AppText.ui('顺时针');
    }

    // Tri/Y3（Q_FRAME_CLASS=7）：ArduPilot 官方指出“旋向对基础工作不敏感”，但建议前两电机反向以减少不良偏航。
    // 这里给出默认建议：Motor1=CCW，Motor2=CW，Motor4=CW（可按实际硬件需要调整/以 Motor Test 核对）。
    if (qFrameClass == 7) {
      switch (motorNumber) {
        case 1:
          return AppText.ui('逆时针');
        case 2:
          return AppText.ui('顺时针');
        case 4:
          return AppText.ui('顺时针');
      }
    }

    return null;
  }

  Widget _buildRotationChip(String label) {
    final glass = FrostedGlassTheme.of(context);
    final isCw = label == '顺时针';
    final color = isCw ? Colors.green : Colors.orange;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(AgcRadius.pill),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color.withOpacity(0.9),
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  /// 垂起机架：电机序号与旋向说明（给客户对照装桨/接线）
  ///
  /// 依据ArduPilot官方文档：
  /// - Plane: QuadPlane Frame setup（VTOL Motor Ordering）
  /// - Copter: Connect ESCs and Motors（Motor order diagrams / Motor Test）
  Widget _buildMotorRotationNotes(FrameParameterConfig config) {
    final glass = FrostedGlassTheme.of(context);
    final qFrameClass =
        (config.baseParameters['Q_FRAME_CLASS'] as num?)?.toInt();
    final qFrameType = (config.baseParameters['Q_FRAME_TYPE'] as num?)?.toInt();

    final lines = <String>[];
    lines.add(AppText.ui('电机序号按 ArduPilot Motor1~Motor4（对应 SERVOx_FUNCTION=33~36）。'));

    // Quad-X（QuadPlane常用），与 APMotorLayout.json / Mission Planner 一致
    if (qFrameClass == 1 && qFrameType == 1) {
      lines.add(AppText.ui('Quad-X 旋向（俯视，机头向上）：'));
      lines.add(AppText.ui('Motor1（33）前左：CCW'));
      lines.add(AppText.ui('Motor2（34）后右：CCW'));
      lines.add(AppText.ui('Motor3（35）前右：CW'));
      lines.add(AppText.ui('Motor4（36）后左：CW'));
      lines.add(AppText.ui('记忆法：电机“朝机身内侧旋转”。'));
    } else if (qFrameClass == 7) {
      // Tricopter/Y3
      lines.add(AppText.ui('Tricopter/Y3（Q_FRAME_CLASS=7）说明：'));
      lines.add(AppText.ui('电机旋向对基础工作不敏感，但建议前两电机一正一反以减少不良偏航。'));
      lines.add(AppText.ui('建议用 Mission Planner 的 Motor Test 核对电机编号/方向。'));
    } else {
      lines.add(AppText.ui('请用 Mission Planner 的 Motor Test 核对电机编号/方向（不同机架类型可能不同）。'));
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: glass.panelBackground.withOpacity(0.6),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.panelBorder.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _t(
                zh: AppText.ui('电机旋向/编号说明（重要）'),
                en: 'Motor direction/number notes (important)'),
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: AgcType.bodySmall,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          ...lines.map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  t,
                  style: TextStyle(
                    color: glass.textSecondary,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              )),
        ],
      ),
    );
  }

  /// 构建单个参数输入框
  Widget _buildParameterField({
    required String paramName,
    required ParameterInfo paramInfo,
  }) {
    final glass = FrostedGlassTheme.of(context);
    final controller = _parameterControllers[paramName];
    final focusNode = _parameterFocusNodes[paramName];

    if (controller == null || focusNode == null) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 参数名称
          SizedBox(
            width: 140,
            child: Text(
              paramName,
              style: TextStyle(
                color: glass.textPrimary,
                fontSize: AgcType.bodySmall,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // 参数值输入框
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                hintText: paramInfo.unit ?? '',
                hintStyle: TextStyle(color: glass.textSecondary, fontSize: 11),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide:
                      BorderSide(color: glass.panelBorder.withOpacity(0.3)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide:
                      BorderSide(color: glass.panelBorder.withOpacity(0.3)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Colors.blue, width: 2),
                ),
                filled: true,
                fillColor: glass.controlBackground,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // 单位/说明
          SizedBox(
            width: 100,
            child: Text(
              cfgText(paramInfo.description ?? paramInfo.unit ?? ''),
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: AgcType.micro,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  /// 抛飞/起飞参数说明（用于附图界面，不论机型均按 launchParameters 预设）
  static final Map<String, ParameterInfo> _launchParamInfo = {
    'LAUNCH_SPEED': ParameterInfo(unit: 'm/s', description: AppText.ui('抛飞速度')),
    'LAUNCH_ALT': ParameterInfo(unit: AppText.ui('米'), description: AppText.ui('抛飞高度')),
    'TKOFF_THR_MAX': ParameterInfo(unit: '%', description: AppText.ui('起飞最大油门百分比')),
    'TKOFF_THR_MINACC': ParameterInfo(unit: 'm/s²', description: AppText.ui('起飞最小触发加速度')),
    'TKOFF_ALT': ParameterInfo(unit: AppText.ui('米'), description: AppText.ui('起飞目标高度')),
    'TKOFF_DIST': ParameterInfo(unit: AppText.ui('米'), description: AppText.ui('起飞距离')),
    'TKOFF_LVL_ALT': ParameterInfo(unit: AppText.ui('米'), description: AppText.ui('起飞改平高度')),
    'TKOFF_LVL_PITCH': ParameterInfo(unit: AppText.ui('度'), description: AppText.ui('起飞改平俯仰角')),
    'NAVL1_PERIOD': ParameterInfo(unit: '', description: AppText.ui('L1 导航周期')),
  };

  /// 获取Throw launch and return parameters（非垂起固定翼，不论机型均按附图 launchParameters 预设）
  Map<String, ParameterInfo> _getLaunchAndReturnParameters(
      FrameParameterConfig config) {
    final params = <String, ParameterInfo>{};
    final launchPreset =
        config.launchParameters?[_selectedWingspan] ?? const <String, double>{};

    // 1. 返航/降落参数（优先展示）
    final rtlAlt = launchPreset['RTL_ALTITUDE'] ?? 50.0;
    params['RTL_ALTITUDE'] =
        ParameterInfo(unit: AppText.ui('米'), description: AppText.ui('返航高度（RTL_ALTITUDE）'));
    if (!_parameterControllers.containsKey('RTL_ALTITUDE')) {
      _parameterControllers['RTL_ALTITUDE'] = TextEditingController(
          text: _formatParamDisplayValue('RTL_ALTITUDE', rtlAlt));
      _parameterFocusNodes['RTL_ALTITUDE'] = FocusNode();
    }

    final rtlRadius = launchPreset['RTL_RADIUS'] ?? 0.0;
    params['RTL_RADIUS'] = ParameterInfo(
        unit: AppText.ui('米'), description: AppText.ui('RTL盘旋半径（可为负，0=使用WP_LOITER_RAD）'));
    if (!_parameterControllers.containsKey('RTL_RADIUS')) {
      _parameterControllers['RTL_RADIUS'] = TextEditingController(
          text: _formatParamDisplayValue('RTL_RADIUS', rtlRadius));
      _parameterFocusNodes['RTL_RADIUS'] = FocusNode();
    }

    final rtlAutoland = launchPreset['RTL_AUTOLAND'] ?? 1.0;
    params['RTL_AUTOLAND'] =
        ParameterInfo(unit: '', description: AppText.ui('RTL自动降落（0/1/3）'));
    if (!_parameterControllers.containsKey('RTL_AUTOLAND')) {
      _parameterControllers['RTL_AUTOLAND'] = TextEditingController(
          text: _formatParamDisplayValue('RTL_AUTOLAND', rtlAutoland));
      _parameterFocusNodes['RTL_AUTOLAND'] = FocusNode();
    }

    final wpLoiterRad = launchPreset['WP_LOITER_RAD'] ?? 80.0;
    params['WP_LOITER_RAD'] =
        ParameterInfo(unit: AppText.ui('米'), description: AppText.ui('盘旋半径（WP_LOITER_RAD，可为负）'));
    if (!_parameterControllers.containsKey('WP_LOITER_RAD')) {
      _parameterControllers['WP_LOITER_RAD'] = TextEditingController(
          text: _formatParamDisplayValue('WP_LOITER_RAD', wpLoiterRad));
      _parameterFocusNodes['WP_LOITER_RAD'] = FocusNode();
    }

    final tecsLandArspd = launchPreset['TECS_LAND_ARSPD'] ?? 10.0;
    params['TECS_LAND_ARSPD'] = ParameterInfo(
        unit: 'm/s', description: AppText.ui('降落进近目标空速（TECS_LAND_ARSPD）'));
    if (!_parameterControllers.containsKey('TECS_LAND_ARSPD')) {
      _parameterControllers['TECS_LAND_ARSPD'] = TextEditingController(
          text: _formatParamDisplayValue('TECS_LAND_ARSPD', tecsLandArspd));
      _parameterFocusNodes['TECS_LAND_ARSPD'] = FocusNode();
    }

    final tecsLandThr = launchPreset['TECS_LAND_THR'] ?? -1.0;
    params['TECS_LAND_THR'] =
        ParameterInfo(unit: '%', description: AppText.ui('无空速计降落进近油门（-1=禁用）'));
    if (!_parameterControllers.containsKey('TECS_LAND_THR')) {
      _parameterControllers['TECS_LAND_THR'] = TextEditingController(
          text: _formatParamDisplayValue('TECS_LAND_THR', tecsLandThr));
      _parameterFocusNodes['TECS_LAND_THR'] = FocusNode();
    }

    final landPfArspd = launchPreset['LAND_PF_ARSPD'] ?? 0.0;
    params['LAND_PF_ARSPD'] =
        ParameterInfo(unit: 'm/s', description: AppText.ui('预拉平阶段目标空速（0=禁用）'));
    if (!_parameterControllers.containsKey('LAND_PF_ARSPD')) {
      _parameterControllers['LAND_PF_ARSPD'] = TextEditingController(
          text: _formatParamDisplayValue('LAND_PF_ARSPD', landPfArspd));
      _parameterFocusNodes['LAND_PF_ARSPD'] = FocusNode();
    }

    // 2. 抛飞预设（不论机型均显示，按附图 launchParameters 预设）
    const launchParamOrder = [
      'LAUNCH_SPEED',
      'LAUNCH_ALT',
      'TKOFF_THR_MAX',
      'TKOFF_THR_MINACC',
      'TKOFF_ALT',
      'TKOFF_DIST',
      'TKOFF_LVL_ALT',
      'TKOFF_LVL_PITCH',
      'NAVL1_PERIOD',
    ];
    for (final key in launchParamOrder) {
      if (params.containsKey(key)) continue;
      final value = launchPreset[key];
      if (value == null) continue;
      params[key] =
          _launchParamInfo[key] ?? ParameterInfo(unit: '', description: key);
      if (!_parameterControllers.containsKey(key)) {
        _parameterControllers[key] =
            TextEditingController(text: _formatParamDisplayValue(key, value));
        _parameterFocusNodes[key] = FocusNode();
      }
    }
    for (final entry in launchPreset.entries) {
      if (params.containsKey(entry.key)) continue;
      if (entry.key.startsWith('LAUNCH_') ||
          entry.key.startsWith('TKOFF_') ||
          entry.key.startsWith('NAVL1_')) {
        params[entry.key] = _launchParamInfo[entry.key] ??
            ParameterInfo(unit: '', description: entry.key);
        if (!_parameterControllers.containsKey(entry.key)) {
          _parameterControllers[entry.key] = TextEditingController(
              text: _formatParamDisplayValue(entry.key, entry.value));
          _parameterFocusNodes[entry.key] = FocusNode();
        }
      }
    }

    return params;
  }

  /// 获取VTOL parameters（必须/PreArm + 推荐首飞 + 降落/爬升等，不显示 PID）
  Map<String, ParameterInfo> _getVTOLParameters(FrameParameterConfig config) {
    final params = <String, ParameterInfo>{};
    final wingspanParams = config.getParametersForWingspan(_selectedWingspan);
    const qMThstHover = 0.5; // 悬停油门不论翼展统一 0.5

    // 必须/PreArm + 推荐首飞 + 降落与爬升
    final double transitionMs = wingspanParams['Q_TRANSITION_MS'] ?? 5000.0;
    params['Q_TRANSITION_MS'] =
        ParameterInfo(unit: 'ms', description: AppText.ui('转换时间'));
    if (!_parameterControllers.containsKey('Q_TRANSITION_MS')) {
      _parameterControllers['Q_TRANSITION_MS'] = TextEditingController(
          text: _formatParamDisplayValue('Q_TRANSITION_MS', transitionMs));
      _parameterFocusNodes['Q_TRANSITION_MS'] = FocusNode();
    }

    params['Q_M_THST_HOVER'] =
        ParameterInfo(unit: '', description: AppText.ui('悬停油门值 (0-1)'));
    if (!_parameterControllers.containsKey('Q_M_THST_HOVER')) {
      _parameterControllers['Q_M_THST_HOVER'] = TextEditingController(
          text: _formatParamDisplayValue('Q_M_THST_HOVER', qMThstHover));
      _parameterFocusNodes['Q_M_THST_HOVER'] = FocusNode();
    }

    final spinArm = wingspanParams['Q_M_SPIN_ARM'] ?? 0.10;
    params['Q_M_SPIN_ARM'] = ParameterInfo(
        unit: '', description: AppText.ui('解锁后电机怠速转速 (0-1)，必须小于Q_M_SPIN_MIN'));
    if (!_parameterControllers.containsKey('Q_M_SPIN_ARM')) {
      _parameterControllers['Q_M_SPIN_ARM'] = TextEditingController(
          text: _formatParamDisplayValue('Q_M_SPIN_ARM', spinArm));
      _parameterFocusNodes['Q_M_SPIN_ARM'] = FocusNode();
    }

    final spinMin = wingspanParams['Q_M_SPIN_MIN'] ?? 0.15;
    params['Q_M_SPIN_MIN'] = ParameterInfo(
        unit: '', description: AppText.ui('飞行中电机最小转速 (0-1)，必须大于Q_M_SPIN_ARM'));
    if (!_parameterControllers.containsKey('Q_M_SPIN_MIN')) {
      _parameterControllers['Q_M_SPIN_MIN'] = TextEditingController(
          text: _formatParamDisplayValue('Q_M_SPIN_MIN', spinMin));
      _parameterFocusNodes['Q_M_SPIN_MIN'] = FocusNode();
    }

    final spinMax = wingspanParams['Q_M_SPIN_MAX'] ?? 0.95;
    params['Q_M_SPIN_MAX'] =
        ParameterInfo(unit: '', description: AppText.ui('电机最大转速 (0-1)'));
    if (!_parameterControllers.containsKey('Q_M_SPIN_MAX')) {
      _parameterControllers['Q_M_SPIN_MAX'] = TextEditingController(
          text: _formatParamDisplayValue('Q_M_SPIN_MAX', spinMax));
      _parameterFocusNodes['Q_M_SPIN_MAX'] = FocusNode();
    }

    final assistSpeed = wingspanParams['Q_ASSIST_SPEED'] ?? 10.0;
    params['Q_ASSIST_SPEED'] =
        ParameterInfo(unit: 'm/s', description: AppText.ui('辅助速度（PreArm必需，不能为0）'));
    if (!_parameterControllers.containsKey('Q_ASSIST_SPEED')) {
      _parameterControllers['Q_ASSIST_SPEED'] = TextEditingController(
          text: _formatParamDisplayValue('Q_ASSIST_SPEED', assistSpeed));
      _parameterFocusNodes['Q_ASSIST_SPEED'] = FocusNode();
    }

    // 倾转机型：最大倾转角度
    if (config.baseParameters['Q_TILT_ENABLE'] == 1) {
      final tiltMax = wingspanParams['Q_TILT_MAX'] ?? 60.0;
      params['Q_TILT_MAX'] =
          ParameterInfo(unit: '°', description: AppText.ui('最大倾转角度'));
      if (!_parameterControllers.containsKey('Q_TILT_MAX')) {
        _parameterControllers['Q_TILT_MAX'] = TextEditingController(
            text: _formatParamDisplayValue('Q_TILT_MAX', tiltMax));
        _parameterFocusNodes['Q_TILT_MAX'] = FocusNode();
      }
    }

    // 降落与爬升速度
    final landFinalAlt = wingspanParams['Q_LAND_FINAL_ALT'] ?? 5.0;
    params['Q_LAND_FINAL_ALT'] =
        ParameterInfo(unit: 'm', description: AppText.ui('最终进近高度'));
    if (!_parameterControllers.containsKey('Q_LAND_FINAL_ALT')) {
      _parameterControllers['Q_LAND_FINAL_ALT'] = TextEditingController(
          text: _formatParamDisplayValue('Q_LAND_FINAL_ALT', landFinalAlt));
      _parameterFocusNodes['Q_LAND_FINAL_ALT'] = FocusNode();
    }

    final landSpeed = wingspanParams['Q_LAND_SPEED'] ??
        ApParamUnitSpec.qLandSpeedDefaultLegacyCmS;
    params['Q_LAND_SPEED'] =
        ParameterInfo(unit: 'm/s', description: AppText.ui('降落速度'));
    if (!_parameterControllers.containsKey('Q_LAND_SPEED')) {
      _parameterControllers['Q_LAND_SPEED'] = TextEditingController(
          text: _formatParamDisplayValue('Q_LAND_SPEED', landSpeed));
      _parameterFocusNodes['Q_LAND_SPEED'] = FocusNode();
    }

    final wpSpeedUp = wingspanParams['Q_WP_SPEED_UP'] ??
        ApParamUnitSpec.qWpSpeedUpDefaultLegacyCmS;
    params['Q_WP_SPEED_UP'] =
        ParameterInfo(unit: 'm/s', description: AppText.ui('爬升速度'));
    if (!_parameterControllers.containsKey('Q_WP_SPEED_UP')) {
      _parameterControllers['Q_WP_SPEED_UP'] = TextEditingController(
          text: _formatParamDisplayValue('Q_WP_SPEED_UP', wpSpeedUp));
      _parameterFocusNodes['Q_WP_SPEED_UP'] = FocusNode();
    }

    final wpSpeedDn = wingspanParams['Q_WP_SPEED_DN'] ??
        ApParamUnitSpec.qWpSpeedDnDefaultLegacyCmS;
    params['Q_WP_SPEED_DN'] =
        ParameterInfo(unit: 'm/s', description: AppText.ui('下降速度'));
    if (!_parameterControllers.containsKey('Q_WP_SPEED_DN')) {
      _parameterControllers['Q_WP_SPEED_DN'] = TextEditingController(
          text: _formatParamDisplayValue('Q_WP_SPEED_DN', wpSpeedDn));
      _parameterFocusNodes['Q_WP_SPEED_DN'] = FocusNode();
    }

    return params;
  }

  /// 构建操作按钮
  Widget _buildActionButtons() {
    final glass = FrostedGlassTheme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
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
        ElevatedButton(
          onPressed: _isApplying ? null : _applyParameters,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue,
            foregroundColor: Colors.white,
            disabledBackgroundColor: Colors.blue.withOpacity(0.5),
          ),
          child: _isApplying
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : Text(_t(zh: '应用参数', en: 'Apply Parameters')),
        ),
      ],
    );
  }
}

/// 参数信息
class ParameterInfo {
  final String? unit;
  final String? description;

  const ParameterInfo({
    this.unit,
    this.description,
  });
}
