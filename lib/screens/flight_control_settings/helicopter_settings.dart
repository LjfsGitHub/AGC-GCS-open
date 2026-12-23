import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/parameter_metadata_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../config/app_theme.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../utils/custom_alert.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../utils/app_text.dart';

/// 直升机设置：参数与 ArduPilot Helicopter 4.6.x 对齐；刷新/保存逻辑对齐快速设置中的车船设置。
/// 用于快速设置中的直升机设置Tab。
class HelicopterSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const HelicopterSettings({
    super.key,
    required this.setParameterSync,
  });

  @override
  State<HelicopterSettings> createState() => _HelicopterSettingsState();
}

class _HelicopterSettingsState extends State<HelicopterSettings> {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  final Map<String, TextEditingController> _heliInputControllers = {};
  final Map<String, FocusNode> _heliInputFocusNodes = {};
  final Map<String, DateTime> _savingParameters = {};

  /// 编辑后待批量写入
  final Map<String, double> _pendingHeliParameters = {};

  bool _heliNamedRefreshBusy = false;
  bool _isSavingHeliParameters = false;

  /// 按名刷新时请求的参数全集
  static const List<String> _heliParamNamesForRefresh = [
    // 旋翼转速控制
    'H_RSC_MODE',
    'H_RSC_SETPOINT',
    'H_RSC_RUNUP_TIME',
    'H_RSC_IDLE',
    'H_RSC_CRITICAL',
    'H_RSC_RAMP_TIME',
    // 总距控制
    'H_COL_MIN',
    'H_COL_MAX',
    'H_COL_MID',
    'H_COL_ANG_MIN',
    'H_COL_ANG_MAX',
    // PID 增益（与多旋翼共用 ATC_* 参数）
    'ATC_RAT_PIT_P',
    'ATC_RAT_PIT_I',
    'ATC_RAT_PIT_D',
    'ATC_RAT_RLL_P',
    'ATC_RAT_RLL_I',
    'ATC_RAT_RLL_D',
    'ATC_RAT_YAW_P',
    'ATC_RAT_YAW_I',
    'ATC_RAT_YAW_D',
    // Governor 调速器设置
    'H_RSC_GOV_RPM',
    'H_RSC_GOV_RANGE',
    'H_RSC_GOV_TORQUE',
    'H_RSC_GOV_COMP',
    'H_RSC_GOV_DROOP',
    'H_RSC_GOV_FF',
    // 机型标识
    'H_HELI_TYPE',
    // 尾桨 / 共轴（界面有编辑项，需一并刷新）
    'H_TAIL_TYPE',
    'H_TAIL_SPEED',
    'H_GYR_GAIN',
    'H_DUET_RPM',
    // 斜盘设置
    'H_CYC_MAX',
    'H_SW_TYPE',
    'H_SW_COL_DIR',
    'H_SW_LIN_SVO',
    'H_PHANG',
    // RSC Throttle Output Range
    'H_RSC_MAX',
    'H_RSC_MIN',
    'H_RSC_POWER_HIGH',
    'H_RSC_POWER_LOW',
    // 稳定模式总距曲线
    'IM_STAB_COL_1',
    'IM_STAB_COL_2',
    'IM_STAB_COL_3',
    'IM_STAB_COL_4',
    'IM_ACRO_COL_EXP',
    // 姿态控制参数
    'ATC_PIRO_COMP',
    'ATC_HOVR_ROL_TRM',
    // Servo Travel and Trim
    'SERVO1_MIN',
    'SERVO1_MAX',
    'SERVO1_TRIM',
    'SERVO2_MIN',
    'SERVO2_MAX',
    'SERVO2_TRIM',
    'SERVO3_MIN',
    'SERVO3_MAX',
    'SERVO3_TRIM',
    'SERVO4_MIN',
    'SERVO4_MAX',
    'SERVO4_TRIM',
    // Vibration Suppression（使用多旋翼共用的INS_HNTCH参数）
    'INS_HNTCH_ENABLE',
    'INS_HNTCH_FREQ',
    'INS_HNTCH_BW',
    'INS_HNTCH_ATT',
  ];

  @override
  void initState() {
    super.initState();
    // 该页在部分宿主（如固件页单独复用）里没有注册表，取不到就跳过——
    // 与之前 dispose 里的 try/catch 行为一致，但不影响正常宿主里的注销。
    try {
      _aiContextRegistry = context.read<AiContextRegistryProvider>();
    } catch (_) {}
    ParameterMetadataService.instance.triggerMetadataLoad();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [直升机设置] 注册 AiContextRegistryProvider 失败: $e');
      }
    });
  }

  ScreenContext? _buildAiScreenContext() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final related = <String, double>{};
    for (final name in _heliParamNamesForRefresh) {
      final v = parameters[name];
      if (v is num) related[name] = (v as num).toDouble();
    }
    for (final e in _heliInputControllers.entries) {
      final text = e.value.text.trim();
      if (text.isEmpty) continue;
      final value = double.tryParse(text);
      if (value != null) related[e.key] = value;
    }
    if (related.isEmpty) return null;
    return ScreenContext(
      type: ScreenType.flightControlHelicopter,
      name: AppText.ui('飞控设置 - 直升机设置'),
      description: AppText.ui('直升机旋翼转速、总距、比例积分微分控制、尾桨、斜盘、振动抑制等设置'),
      relatedParameters: related,
    );
  }

  @override
  void dispose() {
    _aiContextRegistry?.unregister(this);
    for (final c in _heliInputControllers.values) {
      c.dispose();
    }
    _heliInputControllers.clear();
    for (final f in _heliInputFocusNodes.values) {
      f.dispose();
    }
    _heliInputFocusNodes.clear();
    super.dispose();
  }

  TextEditingController _getController(String paramName) {
    if (!_heliInputControllers.containsKey(paramName)) {
      _heliInputControllers[paramName] = TextEditingController();
    }
    return _heliInputControllers[paramName]!;
  }

  FocusNode _getFocusNode(String paramName) {
    if (!_heliInputFocusNodes.containsKey(paramName)) {
      _heliInputFocusNodes[paramName] = FocusNode();
    }
    return _heliInputFocusNodes[paramName]!;
  }

  /// 刷新所有直升机参数
  Future<void> _refreshHeliParameters() async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (!provider.isConnected) {
      CustomAlert.showError(
          context, _t(zh: '飞控未连接', en: 'Flight controller not connected'));
      return;
    }

    setState(() => _heliNamedRefreshBusy = true);

    // 失效并重新请求参数
    provider.invalidateParametersByNames(_heliParamNamesForRefresh);
    provider.requestParametersByNames(_heliParamNamesForRefresh);

    // 等待参数刷新，轮询检查
    var receivedCount = 0;
    var lastReceivedCount = -1;
    var stableCount = 0;
    const maxWaitMs = 8000; // 最多等待8秒
    const checkIntervalMs = 200; // 每200ms检查一次
    const stableThreshold = 3; // 连续3次没有新参数到达认为完成

    for (var waitedMs = 0; waitedMs < maxWaitMs; waitedMs += checkIntervalMs) {
      await Future.delayed(const Duration(milliseconds: checkIntervalMs));

      // 统计已接收的参数数量
      receivedCount = 0;
      for (final name in _heliParamNamesForRefresh) {
        if (provider.parameters.containsKey(name)) {
          receivedCount++;
        }
      }

      // 检查是否稳定（没有新参数到达）
      if (receivedCount == lastReceivedCount) {
        stableCount++;
        if (stableCount >= stableThreshold && receivedCount > 0) {
          break; // 参数已稳定，退出等待
        }
      } else {
        stableCount = 0;
        lastReceivedCount = receivedCount;
      }
    }

    // 更新 UI 上的控制器值
    if (mounted) {
      setState(() {
        _updateControllersFromParams(provider.parameters);
        // 清除待保存列表（因为从飞控获取了最新值）
        _pendingHeliParameters.clear();
        _heliNamedRefreshBusy = false;
      });

      // 显示刷新结果
      final totalParams = _heliParamNamesForRefresh.length;
      if (receivedCount > 0) {
        CustomAlert.showSuccess(
          context,
          'Parameters refreshed ($receivedCount/$totalParams)',
          duration: const Duration(seconds: 2),
        );
      } else {
        CustomAlert.showError(
          context,
          'Unable to get parameters, please check connection',
          duration: const Duration(seconds: 2),
        );
      }
    }
  }

  /// 从参数更新控制器值（刷新后调用）
  void _updateControllersFromParams(Map<String, dynamic> parameters) {
    for (final name in _heliParamNamesForRefresh) {
      if (_pendingHeliParameters.containsKey(name)) continue;
      final focusNode = _heliInputFocusNodes[name];
      if (focusNode != null && focusNode.hasFocus) continue;
      if (parameters.containsKey(name)) {
        final value = parameters[name];
        if (value != null && value is num) {
          final controller = _heliInputControllers[name];
          if (controller != null) {
            // 根据参数类型确定小数位数
            int fractionDigits = 0;
            if (name.startsWith('ATC_RAT_')) {
              fractionDigits = 3;
            } else if (name.contains('_TIME') ||
                name.contains('_FREQ') ||
                name.contains('_BW') ||
                name == 'H_COL_ANG_MIN' ||
                name == 'H_COL_ANG_MAX') {
              fractionDigits = 1;
            }
            final text = value.toDouble().toStringAsFixed(fractionDigits);
            if (controller.text != text) controller.text = text;
          }
        }
      }
    }
  }

  /// 批量保存待写入参数
  Future<void> _savePendingHeliParameters() async {
    if (_pendingHeliParameters.isEmpty || _isSavingHeliParameters) return;

    setState(() => _isSavingHeliParameters = true);
    int success = 0;
    int fail = 0;

    final toSave = Map<String, double>.from(_pendingHeliParameters);
    for (final entry in toSave.entries) {
      try {
        final result = await widget.setParameterSync(entry.key, entry.value);
        if (result) {
          success++;
          _savingParameters[entry.key] = DateTime.now();
        } else {
          fail++;
        }
      } catch (_) {
        fail++;
      }
      await Future.delayed(const Duration(milliseconds: 100));
    }

    if (mounted) {
      _pendingHeliParameters.clear();
      setState(() => _isSavingHeliParameters = false);

      if (fail == 0) {
        CustomAlert.showSuccess(context,
            _t(zh: '已保存 $success 个参数', en: '$success parameters saved'));
      } else {
        CustomAlert.showError(context,
            _t(zh: '保存完成：成功 $success，失败 $fail', en: 'Save finished: success $success, failed $fail'));
      }
    }
  }

  void _onParamChanged(String paramName, double value) {
    setState(() => _pendingHeliParameters[paramName] = value);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<TelemetryProvider>(
      builder: (context, provider, _) {
        final scheme = Theme.of(context).colorScheme;
        final loc = AppLocalizations.of(context)!;
        final parameters = provider.parameters;

        if (provider.telemetryData.autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(AppText.tr('PX4 无直升机专用设置入口，请使用 SYS_AUTOSTART 或全部参数。', 'PX4 has no dedicated helicopter setup entry; use SYS_AUTOSTART or All Parameters.'), style: TextStyle(color: scheme.onSurfaceVariant)),
            ),
          );
        }

        if (!provider.isConnected) {
          return Center(
            child: Text(
              loc.pleaseConnectFlightController,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          );
        }

        // 初始化控制器
        _initControllersFromParams(parameters);

        return Column(
          children: [
            // 设置内容（标题和按钮在内容区第一行，参考车船设置风格）
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: FcSettingsSectionCard(
                  title: loc.helicopterSettings,
                  icon: Icons.flight,
                  subtitle:
                      AppText.ui('Helicopter / 直升机专用设置：旋翼转速、总距、PID、机型专用参数等'),
                  titleTrailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton.icon(
                        onPressed: _heliNamedRefreshBusy
                            ? null
                            : _refreshHeliParameters,
                        icon: _heliNamedRefreshBusy
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: scheme.onSurface))
                            : Icon(Icons.refresh,
                                size: 18, color: scheme.onSurface),
                        label: Text(
                            _heliNamedRefreshBusy ? '刷新中...' : loc.refresh,
                            style: TextStyle(color: scheme.onSurface)),
                      ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: (_pendingHeliParameters.isNotEmpty &&
                                !_isSavingHeliParameters &&
                                !_heliNamedRefreshBusy)
                            ? _savePendingHeliParameters
                            : null,
                        icon: _isSavingHeliParameters
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: AgcStatus.success))
                            : Icon(Icons.save,
                                size: 18,
                                color: _pendingHeliParameters.isNotEmpty
                                    ? AgcStatus.success
                                    : scheme.onSurfaceVariant),
                        label: Text(
                          loc.save,
                          style: TextStyle(
                              color: _pendingHeliParameters.isNotEmpty
                                  ? AgcStatus.success
                                  : scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                  children: [
                    if (_pendingHeliParameters.isNotEmpty &&
                        !_heliNamedRefreshBusy)
                      Text(
                        _t(
                            zh: '${_pendingHeliParameters.length}${AppText.ui(' 个待保存参数')}',
                            en: '${_pendingHeliParameters.length} pending parameters to save'),
                        style: TextStyle(color: AgcStatus.warning, fontSize: AgcType.bodySmall),
                      ),
                    if (_pendingHeliParameters.isNotEmpty &&
                        !_heliNamedRefreshBusy)
                      const SizedBox(height: 16),
                    // 旋翼转速控制
                    _buildSection(
                      title: loc.rotorSpeedControl,
                      icon: Icons.speed,
                      children: [
                        _buildDropdown(
                          paramName: 'H_RSC_MODE',
                          label: _t(
                              zh: AppText.ui('旋翼转速控制模式 (H_RSC_MODE)'),
                              en: 'Rotor speed control mode (H_RSC_MODE)'),
                          options: [
                            // ArduPilot：仅 1–4，无 0/5（与 apm.pdef 一致）
                            DropdownOption(
                                value: 1,
                                label: _t(zh: '遥控直通', en: 'RC passthrough (Passthrough)')),
                            DropdownOption(
                                value: 2, label: _t(zh: '外部调速器设定值', en: 'External governor setpoint')),
                            DropdownOption(value: 3, label: _t(zh: '油门曲线', en: 'Throttle curve')),
                            DropdownOption(
                                value: 4,
                                label: _t(
                                    zh: AppText.ui('自动油门/调速器'),
                                    en: 'Auto throttle/governor (AutoThrottle)')),
                          ],
                          description:
                              AppText.ui('HeliRSC 通道油门输出方式；自动油门前请先调好Throttle curve'),
                          valueIfInvalid: 3,
                        ),
                        _buildInput(
                          paramName: 'H_RSC_SETPOINT',
                          label: _t(
                              zh: AppText.ui('RSC 油门设定值 (H_RSC_SETPOINT)'),
                              en: 'RSC throttle setpoint (H_RSC_SETPOINT)'),
                          unit: '%',
                          description:
                              'HeliRSC throttle percentage (0-100) in external governor mode, not rotor RPM',
                        ),
                        _buildInput(
                          paramName: 'H_RSC_RUNUP_TIME',
                          label: loc.rotorStartTime,
                          unit: loc.seconds,
                          description: loc.rotorStartTimeDescription,
                        ),
                        _buildInput(
                          paramName: 'H_RSC_RAMP_TIME',
                          label: _t(zh: '油门爬升时间', en: 'Throttle ramp time'),
                          unit: 's',
                          description: _t(
                              zh: AppText.ui('从怠速上升到飞行怠速所需时间'),
                              en: 'Time from idle to flight idle'),
                        ),
                        _buildInput(
                          paramName: 'H_RSC_IDLE',
                          label: _t(zh: '怠速油门 (H_RSC_IDLE)', en: 'Idle throttle (H_RSC_IDLE)'),
                          unit: '%',
                          description:
                              'HeliRSC idle throttle percentage while throttle hold is enabled; typically 0 for electric heli',
                        ),
                        _buildInput(
                          paramName: 'H_RSC_CRITICAL',
                          label: _t(
                              zh: AppText.ui('临界旋翼转速比例 (H_RSC_CRITICAL)'),
                              en: 'Critical rotor speed ratio (H_RSC_CRITICAL)'),
                          unit: '%',
                          description:
                              'Critical percentage relative to normal rotor speed, used for failsafe estimations (see firmware docs)',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // 总距控制
                    _buildSection(
                      title: loc.collectiveSettings,
                      icon: Icons.swap_vert,
                      children: [
                        _buildInput(
                          paramName: 'H_COL_MIN',
                          label: loc.minCollective,
                          unit: 'µs',
                          description: loc.minCollectiveDescription,
                        ),
                        _buildInput(
                          paramName: 'H_COL_MAX',
                          label: loc.maxCollective,
                          unit: 'µs',
                          description: loc.maxCollectiveDescription,
                        ),
                        _buildInput(
                          paramName: 'H_COL_MID',
                          label: loc.midCollective,
                          unit: 'µs',
                          description: loc.midCollectiveDescription,
                        ),
                        _buildInput(
                          paramName: 'H_COL_ANG_MIN',
                          label:
                              'Minimum collective pitch angle (H_COL_ANG_MIN)',
                          unit: '°',
                          description:
                              'Pitch angle (deg) corresponding to H_COL_MIN, usually negative or zero',
                        ),
                        _buildInput(
                          paramName: 'H_COL_ANG_MAX',
                          label:
                              'Maximum collective pitch angle (H_COL_ANG_MAX)',
                          unit: '°',
                          description:
                              'Pitch angle (deg) corresponding to H_COL_MAX',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Swashplate Settings
                    _buildSection(
                      title: _t(zh: '斜盘设置', en: 'Swashplate Settings'),
                      icon: Icons.build,
                      children: [
                        _buildDropdown(
                          paramName: 'H_SW_TYPE',
                          label: _t(zh: '斜盘类型 (H_SW_TYPE)', en: 'Swash type (H_SW_TYPE)'),
                          options: [
                            DropdownOption(
                                value: 0, label: _t(zh: 'H3 通用（3舵机）', en: 'H3 Generic (3 servos)')),
                            DropdownOption(value: 1, label: _t(zh: 'H1 非 CCPM', en: 'H1 non-CCPM')),
                            DropdownOption(value: 2, label: _t(zh: 'H3_140（140°）', en: 'H3_140')),
                            DropdownOption(value: 3, label: _t(zh: 'H3_120（120°）', en: 'H3_120')),
                            DropdownOption(value: 4, label: _t(zh: 'H4_90（90°）', en: 'H4_90')),
                            DropdownOption(value: 5, label: _t(zh: 'H4_45（45°）', en: 'H4_45')),
                          ],
                          description:
                              'Aligned with official ArduPilot enum; for H3_90 with missing servo use H4_90 and leave one output unused',
                        ),
                        _buildDropdown(
                          paramName: 'H_SW_COL_DIR',
                          label: _t(zh: '总距方向', en: 'Collective direction'),
                          options: [
                            DropdownOption(value: 0, label: _t(zh: '正常', en: 'Normal')),
                            DropdownOption(value: 1, label: _t(zh: '反向', en: 'Reverse')),
                          ],
                          description:
                              'Positive collective movement corresponds to positive pitch',
                        ),
                        _buildDropdown(
                          paramName: 'H_SW_LIN_SVO',
                          label: _t(zh: '斜盘舵机线性化', en: 'Linearize swash servos'),
                          options: [
                            DropdownOption(value: 0, label: _t(zh: '禁用', en: 'Disabled')),
                            DropdownOption(value: 1, label: _t(zh: '启用', en: 'Enabled')),
                          ],
                          description:
                              'Compensate nonlinear output caused by servo horn rotation',
                        ),
                        _buildInput(
                          paramName: 'H_CYC_MAX',
                          label: _t(
                              zh: AppText.ui('最大周期距角 (H_CYC_MAX)'),
                              en: 'Maximum cyclic pitch (H_CYC_MAX)'),
                          unit: 'cdeg',
                          description:
                              'Internal unitless value, roughly centi-degrees (typically 600-700 when total pitch is 6-7deg)',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // PID 设置（直升机与多旋翼共用 ATC_* 参数）
                    _buildSection(
                      title: loc.pidGain,
                      icon: Icons.tune,
                      children: [
                        _buildInput(
                          paramName: 'ATC_RAT_PIT_P',
                          label: loc.pitchPGain,
                          unit: '',
                          description: loc.pitchPGainDescription,
                        ),
                        _buildInput(
                          paramName: 'ATC_RAT_RLL_P',
                          label: loc.rollPGain,
                          unit: '',
                          description: loc.rollPGainDescription,
                        ),
                        _buildInput(
                          paramName: 'ATC_RAT_YAW_P',
                          label: loc.yawPGain,
                          unit: '',
                          description: loc.yawPGainDescription,
                        ),
                        _buildInput(
                          paramName: 'ATC_RAT_PIT_I',
                          label: _t(
                              zh: '${loc.pitchPGain}${AppText.ui(' 积分 (I)')}',
                              en: '${loc.pitchPGain} I'),
                          unit: '',
                          description:
                              _t(zh: '俯仰速率积分项 (I)', en: 'Pitch rate I'),
                        ),
                        _buildInput(
                          paramName: 'ATC_RAT_PIT_D',
                          label: _t(
                              zh: '${loc.pitchPGain}${AppText.ui(' 微分 (D)')}',
                              en: '${loc.pitchPGain} D'),
                          unit: '',
                          description:
                              _t(zh: '俯仰速率微分项 (D)', en: 'Pitch rate D'),
                        ),
                        _buildInput(
                          paramName: 'ATC_RAT_RLL_I',
                          label: _t(
                              zh: '${loc.rollPGain}${AppText.ui(' 积分 (I)')}',
                              en: '${loc.rollPGain} I'),
                          unit: '',
                          description:
                              _t(zh: '横滚速率积分项 (I)', en: 'Roll rate I'),
                        ),
                        _buildInput(
                          paramName: 'ATC_RAT_RLL_D',
                          label: _t(
                              zh: '${loc.rollPGain}${AppText.ui(' 微分 (D)')}',
                              en: '${loc.rollPGain} D'),
                          unit: '',
                          description:
                              _t(zh: '横滚速率微分项 (D)', en: 'Roll rate D'),
                        ),
                        _buildInput(
                          paramName: 'ATC_RAT_YAW_I',
                          label: _t(
                              zh: '${loc.yawPGain}${AppText.ui(' 积分 (I)')}',
                              en: '${loc.yawPGain} I'),
                          unit: '',
                          description:
                              _t(zh: '偏航速率积分项 (I)', en: 'Yaw rate I'),
                        ),
                        _buildInput(
                          paramName: 'ATC_RAT_YAW_D',
                          label: _t(
                              zh: '${loc.yawPGain}${AppText.ui(' 微分 (D)')}',
                              en: '${loc.yawPGain} D'),
                          unit: '',
                          description:
                              _t(zh: '偏航速率微分项 (D)', en: 'Yaw rate D'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Attitude Control Extensions参数
                    _buildSection(
                      title: _t(zh: '姿态控制扩展', en: 'Attitude Control Extensions'),
                      icon: Icons.rotate_90_degrees_cw,
                      children: [
                        _buildDropdown(
                          paramName: 'ATC_PIRO_COMP',
                          label: _t(
                              zh: AppText.ui('自旋补偿 (ATC_PIRO_COMP)'),
                              en: 'Piro compensation (ATC_PIRO_COMP)'),
                          options: [
                            DropdownOption(value: 0, label: _t(zh: '禁用', en: 'Disabled')),
                            DropdownOption(value: 1, label: _t(zh: '启用', en: 'Enabled')),
                          ],
                          description:
                              _t(
                                  zh: AppText.ui('自旋机动时用于保持高度的尾部补偿'),
                                  en: 'Tail compensation to maintain altitude during pirouette maneuvers'),
                        ),
                        _buildInput(
                          paramName: 'ATC_HOVR_ROL_TRM',
                          label: _t(zh: '悬停横滚微调', en: 'Hover roll trim'),
                          unit: '',
                          description:
                              _t(zh: '悬停时横滚微调（-0.5 到 0.5）', en: 'Roll trim while hovering (-0.5 to 0.5)'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // 稳定模式总距曲线
                    _buildSection(
                      title: _t(
                          zh: AppText.ui('自稳模式总距曲线 (IM_STAB_COL)'),
                          en: 'Stabilize Mode Collective Curve (IM_STAB_COL)'),
                      icon: Icons.show_chart,
                      children: [
                        _buildInput(
                          paramName: 'IM_STAB_COL_1',
                          label: _t(zh: '总距点 1（输入 0%）', en: 'Collective point 1 (0% input)'),
                          unit: '',
                          description:
                              'Output at 0% collective input in stabilize mode (0-1000)',
                        ),
                        _buildInput(
                          paramName: 'IM_STAB_COL_2',
                          label: _t(zh: '总距点 2（输入 40%）', en: 'Collective point 2 (40% input)'),
                          unit: '',
                          description:
                              'Output at 40% collective input in stabilize mode (0-1000)',
                        ),
                        _buildInput(
                          paramName: 'IM_STAB_COL_3',
                          label: _t(zh: '总距点 3（输入 60%）', en: 'Collective point 3 (60% input)'),
                          unit: '',
                          description:
                              'Output at 60% collective input in stabilize mode (0-1000)',
                        ),
                        _buildInput(
                          paramName: 'IM_STAB_COL_4',
                          label: _t(zh: '总距点 4（输入 100%）', en: 'Collective point 4 (100% input)'),
                          unit: '',
                          description:
                              'Output at 100% collective input in stabilize mode (0-1000)',
                        ),
                        _buildInput(
                          paramName: 'IM_ACRO_COL_EXP',
                          label: _t(zh: '特技总距指数', en: 'Acro collective expo'),
                          unit: '',
                          description:
                              'Acro collective curve expo (0-1, 0 = linear)',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // RSC Throttle Output Range
                    _buildSection(
                      title: _t(zh: 'RSC 油门输出范围', en: 'RSC Throttle Output Range'),
                      icon: Icons.settings_ethernet,
                      children: [
                        _buildInput(
                          paramName: 'H_RSC_MAX',
                          label: _t(zh: 'RSC 最大 PWM', en: 'RSC maximum PWM'),
                          unit: 'µs',
                          description:
                              'RSC throttle max output PWM (typically 2000)',
                        ),
                        _buildInput(
                          paramName: 'H_RSC_MIN',
                          label: _t(zh: 'RSC 最小 PWM', en: 'RSC minimum PWM'),
                          unit: 'µs',
                          description:
                              'RSC throttle min output PWM (typically 1000)',
                        ),
                        _buildInput(
                          paramName: 'H_RSC_POWER_HIGH',
                          label: _t(zh: '油门高功率点', en: 'Throttle high power point'),
                          unit: '%',
                          description:
                              'High-power percentage point for external governor',
                        ),
                        _buildInput(
                          paramName: 'H_RSC_POWER_LOW',
                          label: _t(zh: '油门低功率点', en: 'Throttle low power point'),
                          unit: '%',
                          description:
                              'Low-power percentage point for external governor',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Swashplate Phase Angle
                    _buildSection(
                      title: _t(zh: '斜盘相位角', en: 'Swashplate Phase Angle'),
                      icon: Icons.adjust,
                      children: [
                        _buildInput(
                          paramName: 'H_PHANG',
                          label: _t(zh: '相位角', en: 'Phase angle'),
                          unit: '°',
                          description:
                              'Swashplate phase angle adjustment (0-360deg)',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Servo Travel and Trim
                    _buildSection(
                      title: _t(zh: '舵机行程与中位', en: 'Servo Travel and Trim'),
                      icon: Icons.tune,
                      children: [
                        _buildInput(
                          paramName: 'SERVO1_MIN',
                          label: _t(zh: '舵机1最小值', en: 'Servo 1 minimum'),
                          unit: 'µs',
                          description: _t(zh: '斜盘舵机1最小 PWM', en: 'Swash servo 1 minimum PWM'),
                        ),
                        _buildInput(
                          paramName: 'SERVO1_MAX',
                          label: _t(zh: '舵机1最大值', en: 'Servo 1 maximum'),
                          unit: 'µs',
                          description: _t(zh: '斜盘舵机1最大 PWM', en: 'Swash servo 1 maximum PWM'),
                        ),
                        _buildInput(
                          paramName: 'SERVO1_TRIM',
                          label: _t(zh: '舵机1中位', en: 'Servo 1 trim'),
                          unit: 'µs',
                          description: _t(zh: '斜盘舵机1中位 PWM', en: 'Swash servo 1 center trim'),
                        ),
                        _buildInput(
                          paramName: 'SERVO2_MIN',
                          label: _t(zh: '舵机2最小值', en: 'Servo 2 minimum'),
                          unit: 'µs',
                          description: _t(zh: '斜盘舵机2最小 PWM', en: 'Swash servo 2 minimum PWM'),
                        ),
                        _buildInput(
                          paramName: 'SERVO2_MAX',
                          label: _t(zh: '舵机2最大值', en: 'Servo 2 maximum'),
                          unit: 'µs',
                          description: _t(zh: '斜盘舵机2最大 PWM', en: 'Swash servo 2 maximum PWM'),
                        ),
                        _buildInput(
                          paramName: 'SERVO2_TRIM',
                          label: _t(zh: '舵机2中位', en: 'Servo 2 trim'),
                          unit: 'µs',
                          description: _t(zh: '斜盘舵机2中位 PWM', en: 'Swash servo 2 center trim'),
                        ),
                        _buildInput(
                          paramName: 'SERVO3_MIN',
                          label: _t(zh: '舵机3最小值', en: 'Servo 3 minimum'),
                          unit: 'µs',
                          description: _t(zh: '斜盘舵机3最小 PWM', en: 'Swash servo 3 minimum PWM'),
                        ),
                        _buildInput(
                          paramName: 'SERVO3_MAX',
                          label: _t(zh: '舵机3最大值', en: 'Servo 3 maximum'),
                          unit: 'µs',
                          description: _t(zh: '斜盘舵机3最大 PWM', en: 'Swash servo 3 maximum PWM'),
                        ),
                        _buildInput(
                          paramName: 'SERVO3_TRIM',
                          label: _t(zh: '舵机3中位', en: 'Servo 3 trim'),
                          unit: 'µs',
                          description: _t(zh: '斜盘舵机3中位 PWM', en: 'Swash servo 3 center trim'),
                        ),
                        _buildInput(
                          paramName: 'SERVO4_MIN',
                          label: _t(zh: '尾舵机最小值', en: 'Tail servo minimum'),
                          unit: 'µs',
                          description: _t(zh: '尾舵机最小 PWM', en: 'Tail servo minimum PWM'),
                        ),
                        _buildInput(
                          paramName: 'SERVO4_MAX',
                          label: _t(zh: '尾舵机最大值', en: 'Tail servo maximum'),
                          unit: 'µs',
                          description: _t(zh: '尾舵机最大 PWM', en: 'Tail servo maximum PWM'),
                        ),
                        _buildInput(
                          paramName: 'SERVO4_TRIM',
                          label: _t(zh: '尾舵机中位', en: 'Tail servo trim'),
                          unit: 'µs',
                          description: _t(zh: '尾舵机中位 PWM', en: 'Tail servo center trim'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Governor 调速器设置
                    _buildSection(
                      title: _t(zh: '调速器设置', en: 'Governor Settings'),
                      icon: Icons.speed,
                      children: [
                        _buildInput(
                          paramName: 'H_RSC_GOV_RPM',
                          label: _t(zh: '旋翼转速设定值', en: 'Rotor speed setpoint'),
                          unit: 'RPM',
                          description:
                              _t(zh: '调速器保持的主旋翼 RPM', en: 'Main rotor RPM maintained by governor'),
                        ),
                        _buildInput(
                          paramName: 'H_RSC_GOV_RANGE',
                          label: _t(zh: '调速器工作范围', en: 'Governor operating range'),
                          unit: 'RPM',
                          description:
                              _t(zh: '调速器介入的 RPM 范围', en: 'RPM range where governor engages'),
                        ),
                        _buildInput(
                          paramName: 'H_RSC_GOV_TORQUE',
                          label: _t(zh: '扭矩限制器', en: 'Torque limiter'),
                          unit: '%',
                          description:
                              _t(zh: '自动油门扭矩爬升百分比', en: 'Auto-throttle torque rise percentage'),
                        ),
                        _buildInput(
                          paramName: 'H_RSC_GOV_COMP',
                          label: _t(zh: '扭矩补偿器', en: 'Torque compensator'),
                          unit: '%',
                          description:
                              'Compensate for density altitude changes',
                        ),
                        _buildInput(
                          paramName: 'H_RSC_GOV_DROOP',
                          label: _t(zh: '转速下垂补偿', en: 'Droop compensator'),
                          unit: '%',
                          description:
                              _t(zh: '负载下 RPM 下垂时的响应强度', en: 'Response to RPM droop under load'),
                        ),
                        _buildInput(
                          paramName: 'H_RSC_GOV_FF',
                          label: _t(zh: '前馈', en: 'Feedforward'),
                          unit: '%',
                          description:
                              _t(zh: '应对突发负载的油门响应', en: 'Throttle response for sudden load'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // 机型专用设置（根据H_HELI_TYPE动态显示）
                    _buildHeliTypeSpecificSection(provider.parameters),
                    const SizedBox(height: 16),
                    // Vibration Suppression（Harmonic notch filter）
                    _buildSection(
                      title: _t(zh: '振动抑制', en: 'Vibration Suppression'),
                      icon: Icons.waves,
                      children: [
                        _buildDropdown(
                          paramName: 'INS_HNTCH_ENABLE',
                          label: _t(zh: '谐波陷波滤波器', en: 'Harmonic notch filter'),
                          options: [
                            DropdownOption(value: 0, label: _t(zh: '禁用', en: 'Disabled')),
                            DropdownOption(value: 1, label: _t(zh: '启用', en: 'Enabled')),
                          ],
                          description:
                              _t(zh: '启用谐波陷波滤波器', en: 'Enable harmonic notch filter'),
                        ),
                        _buildInput(
                          paramName: 'INS_HNTCH_FREQ',
                          label: _t(zh: '中心频率', en: 'Center frequency'),
                          unit: 'Hz',
                          description: _t(zh: '陷波滤波器中心频率', en: 'Notch filter center frequency'),
                        ),
                        _buildInput(
                          paramName: 'INS_HNTCH_BW',
                          label: _t(zh: '带宽', en: 'Bandwidth'),
                          unit: 'Hz',
                          description: _t(zh: '陷波滤波器带宽', en: 'Notch filter bandwidth'),
                        ),
                        _buildInput(
                          paramName: 'INS_HNTCH_ATT',
                          label: _t(zh: '衰减', en: 'Attenuation'),
                          unit: 'dB',
                          description: _t(zh: '陷波滤波器衰减幅度', en: 'Notch filter attenuation'),
                        ),
                      ],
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

  void _initControllersFromParams(Map<String, dynamic> parameters) {
    final paramList = [
      ('H_RSC_MODE', 3.0),
      ('H_RSC_SETPOINT', 25.0),
      ('H_RSC_RUNUP_TIME', 10.0),
      ('H_RSC_IDLE', 0.0),
      ('H_RSC_CRITICAL', 70.0),
      ('H_RSC_RAMP_TIME', 1.0),
      // H_COL_* 为斜盘总距舵机 PWM（微秒），典型范围 1000–2000
      ('H_COL_MIN', 1250.0),
      ('H_COL_MAX', 1750.0),
      ('H_COL_MID', 1500.0),
      ('H_COL_ANG_MIN', -5.0),
      ('H_COL_ANG_MAX', 12.0),
      ('ATC_RAT_PIT_P', 0.135),
      ('ATC_RAT_PIT_I', 0.135),
      ('ATC_RAT_PIT_D', 0.003),
      ('ATC_RAT_RLL_P', 0.135),
      ('ATC_RAT_RLL_I', 0.135),
      ('ATC_RAT_RLL_D', 0.003),
      ('ATC_RAT_YAW_P', 0.18),
      ('ATC_RAT_YAW_I', 0.02),
      ('ATC_RAT_YAW_D', 0.003),
      // Governor 调速器默认值
      ('H_RSC_GOV_RPM', 1500.0),
      ('H_RSC_GOV_RANGE', 100.0),
      ('H_RSC_GOV_TORQUE', 30.0),
      ('H_RSC_GOV_COMP', 20.0),
      ('H_RSC_GOV_DROOP', 50.0),
      ('H_RSC_GOV_FF', 30.0),
      // 机型标识
      ('H_HELI_TYPE', 0.0),
      // 共轴特有参数
      ('H_DUET_RPM', 120.0),
      // 单旋翼尾桨参数
      ('H_TAIL_TYPE', 1.0),
      ('H_TAIL_SPEED', 50.0),
      ('H_GYR_GAIN', 500.0),
      // 斜盘设置（H_CYC_MAX：固件内为“最大循环角”内部量，典型 6–7° 对应约 600–700）
      ('H_CYC_MAX', 600.0),
      ('H_SW_TYPE', 0.0),
      ('H_SW_COL_DIR', 0.0),
      ('H_SW_LIN_SVO', 0.0),
      // Vibration Suppression（INS_HNTCH_*) - 由陀螺仪校准流程自动设置
      ('INS_HNTCH_ENABLE', 0.0),
      ('INS_HNTCH_FREQ', 80.0),
      ('INS_HNTCH_BW', 40.0),
      ('INS_HNTCH_ATT', 40.0),
      // Attitude Control Extensions参数
      ('ATC_PIRO_COMP', 0.0),
      ('ATC_HOVR_ROL_TRM', 0.0),
      // 稳定模式总距曲线（0-1000范围）
      ('IM_STAB_COL_1', 0.0),
      ('IM_STAB_COL_2', 400.0),
      ('IM_STAB_COL_3', 600.0),
      ('IM_STAB_COL_4', 1000.0),
      ('IM_ACRO_COL_EXP', 0.0),
      // RSC Throttle Output Range
      ('H_RSC_MAX', 2000.0),
      ('H_RSC_MIN', 1000.0),
      ('H_RSC_POWER_HIGH', 70.0),
      ('H_RSC_POWER_LOW', 30.0),
      // Swashplate Phase Angle
      ('H_PHANG', 0.0),
      // Servo Travel and Trim（默认典型值）
      ('SERVO1_MIN', 1000.0),
      ('SERVO1_MAX', 2000.0),
      ('SERVO1_TRIM', 1500.0),
      ('SERVO2_MIN', 1000.0),
      ('SERVO2_MAX', 2000.0),
      ('SERVO2_TRIM', 1500.0),
      ('SERVO3_MIN', 1000.0),
      ('SERVO3_MAX', 2000.0),
      ('SERVO3_TRIM', 1500.0),
      ('SERVO4_MIN', 1000.0),
      ('SERVO4_MAX', 2000.0),
      ('SERVO4_TRIM', 1500.0),
    ];

    for (final (name, defaultVal) in paramList) {
      if (!_heliInputControllers.containsKey(name)) {
        final value = parameters[name]?.toDouble() ?? defaultVal;
        final fd = name.startsWith('ATC_RAT_')
            ? 3
            : (name.contains('_TIME') ||
                    name.contains('_FREQ') ||
                    name.contains('_BW') ||
                    name == 'H_COL_ANG_MIN' ||
                    name == 'H_COL_ANG_MAX')
                ? 1
                : 0;
        _getController(name).text = value.toStringAsFixed(fd);
      }
    }
  }

  Widget _buildSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final narrow = FcSettingsUi.isLayoutNarrow(context);
    final isMobile = narrow;
    final isTablet = !narrow && MediaQuery.sizeOf(context).width < 1024;
    final isDesktop = !narrow && MediaQuery.sizeOf(context).width >= 1024;

    // 根据内容区宽度计算每行显示的列数（竖屏最多 2 列）
    final contentWidth = MediaQuery.sizeOf(context).width;
    final crossAxisCount = FcSettingsUi.itemsPerRowForWidth(
      contentWidth,
      context,
      maxItems: 3,
    );
    final spacing = isDesktop ? 24.0 : (isTablet ? 20.0 : 16.0);
    var itemWidth = crossAxisCount <= 1
        ? contentWidth - 32
        : (contentWidth - 48 - spacing * (crossAxisCount - 1)) / crossAxisCount;

    // 限制最小和最大宽度
    itemWidth = itemWidth.clamp(300.0, 480.0);

    return Container(
      padding: EdgeInsets.all(isMobile ? 16 : 20), // 增加内边距
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: scheme.onSurface, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: isMobile ? 14 : 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16), // 增加标题和内容的间距
          // 响应式布局：使用Wrap实现自适应列数
          Wrap(
            spacing: spacing,
            runSpacing: 20, // 增加行间距
            children: children.map((child) {
              return SizedBox(
                width: isMobile ? double.infinity : itemWidth,
                child: Padding(
                  // 添加内边距让每个参数项有呼吸空间
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: child,
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  /// 根据机型类型显示不同的设置区域
  Widget _buildHeliTypeSpecificSection(Map<String, dynamic> parameters) {
    final heliType = (parameters['H_HELI_TYPE'] as num?)?.toInt() ?? 0;

    if (heliType == 1) {
      // 共轴双旋翼（H_SW_TYPE / H_CYC_MAX 与上文「斜盘设置」共用，避免重复绑定同一参数）
      return _buildSection(
        title: _t(zh: '共轴双旋翼设置', en: 'Coaxial Dual Rotor Settings'),
        icon: Icons.flip,
        children: [
          _buildInput(
            paramName: 'H_DUET_RPM',
            label: _t(
                zh: AppText.ui('上下旋翼差速 (H_DUET_RPM)'),
                en: 'Upper/lower rotor differential speed (H_DUET_RPM)'),
            unit: 'RPM',
            description:
                'RPM differential related to yaw via differential speed (refer to firmware docs)',
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AgcStatus.info.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AgcRadius.sm),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: AgcStatus.info, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Coaxial dual-rotor controls yaw through differential upper/lower rotor speed, without a tail rotor. Keep rotor speed delta moderate (typically 50-150 RPM).',
                    style: TextStyle(color: AgcStatus.info, fontSize: AgcType.bodySmall),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    } else {
      // 传统单旋翼（默认）
      return _buildSection(
        title: _t(zh: '单旋翼尾桨设置', en: 'Single Rotor Tail Settings'),
        icon: Icons.rotate_right,
        children: [
          _buildDropdown(
            paramName: 'H_TAIL_TYPE',
            label: _t(zh: '尾桨类型 (H_TAIL_TYPE)', en: 'Tail type (H_TAIL_TYPE)'),
            options: [
              DropdownOption(
                  value: 0, label: _t(zh: '仅舵机尾桨（Servo）', en: 'Servo-only tail (Servo)')),
              DropdownOption(
                  value: 1, label: _t(zh: '舵机 + 外置陀螺仪', en: 'Servo + external gyro')),
              DropdownOption(
                  value: 2,
                  label: _t(
                      zh: AppText.ui('直驱可变桨距尾桨 (DDVP)'),
                      en: 'Direct drive variable pitch tail (DDVP)')),
              DropdownOption(
                  value: 3,
                  label: _t(
                      zh: AppText.ui('直驱固定桨距尾桨 顺时针'),
                      en: 'Direct drive fixed pitch tail CW')),
              DropdownOption(
                  value: 4,
                  label: _t(
                      zh: AppText.ui('直驱固定桨距尾桨 逆时针'),
                      en: 'Direct drive fixed pitch tail CCW')),
            ],
            description: _t(zh: '与 ArduPilot 官方枚举一致', en: 'Aligned with official ArduPilot enum'),
          ),
          _buildInput(
            paramName: 'H_TAIL_SPEED',
            label: _t(zh: '尾桨电调油门 (H_TAIL_SPEED)', en: 'Tail ESC throttle (H_TAIL_SPEED)'),
            unit: '%',
            description:
                'HeliTailRSC throttle percentage for DDVP tail (not RPM)',
          ),
          _buildInput(
            paramName: 'H_GYR_GAIN',
            label: _t(
                zh: AppText.ui('外置陀螺仪 PWM (H_GYR_GAIN)'),
                en: 'External gyro PWM (H_GYR_GAIN)'),
            unit: 'µs',
            description:
                'Pulse width output to Motor7 when tail type is servo + external gyro; range depends on firmware',
          ),
        ],
      );
    }
  }

  Widget _buildInput({
    required String paramName,
    required String label,
    required String unit,
    required String description,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final controller = _getController(paramName);
    final focusNode = _getFocusNode(paramName);
    final hasPending = _pendingHeliParameters.containsKey(paramName);
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = FcSettingsUi.isLayoutNarrow(context, breakpoint: 600);

    // 根据屏幕宽度调整输入框宽度
    final inputWidth = isMobile ? 100.0 : 120.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: hasPending ? AgcStatus.warning : scheme.onSurface,
                  fontSize: isMobile ? 13 : 14,
                  fontWeight: hasPending ? FontWeight.w600 : FontWeight.normal,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
            SizedBox(
              width: inputWidth,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                style: TextStyle(
                    color: scheme.onSurface, fontSize: isMobile ? 13 : 14),
                decoration: InputDecoration(
                  suffixText: unit,
                  suffixStyle: TextStyle(
                      color: scheme.onSurfaceVariant, fontSize: isMobile ? 11 : 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(
                        color: hasPending
                            ? AgcStatus.warning
                            : scheme.outlineVariant.withValues(alpha: 0.3)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(
                        color: hasPending
                            ? AgcStatus.warning
                            : scheme.outlineVariant.withValues(alpha: 0.3)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: const BorderSide(color: AgcStatus.info),
                  ),
                  filled: true,
                  fillColor: scheme.surfaceContainerHighest,
                  contentPadding: EdgeInsets.symmetric(
                      horizontal: isMobile ? 8 : 12,
                      vertical: isMobile ? 6 : 8),
                  isDense: isMobile,
                ),
                keyboardType: TextInputType.number,
                onChanged: (text) {
                  final value = double.tryParse(text);
                  if (value != null) {
                    _onParamChanged(paramName, value);
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          description,
          style: TextStyle(
              color: scheme.onSurfaceVariant, fontSize: isMobile ? 11 : 12),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _buildDropdown({
    required String paramName,
    required String label,
    required List<DropdownOption> options,
    required String description,
    int? valueIfInvalid,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final value = _getDropdownValue(paramName, options, valueIfInvalid);
    final hasPending = _pendingHeliParameters.containsKey(paramName);
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = FcSettingsUi.isLayoutNarrow(context, breakpoint: 600);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 标签
        Text(
          label,
          style: TextStyle(
            color: hasPending ? AgcStatus.warning : scheme.onSurface,
            fontSize: isMobile ? 13 : 14,
            fontWeight: hasPending ? FontWeight.w600 : FontWeight.normal,
          ),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        const SizedBox(height: 6),
        // 下拉框 - 占满宽度
        DropdownButtonFormField<int>(
          value: value,
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(
                  color: hasPending
                      ? AgcStatus.warning
                      : scheme.outlineVariant.withValues(alpha: 0.3)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(
                  color: hasPending
                      ? AgcStatus.warning
                      : scheme.outlineVariant.withValues(alpha: 0.3)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: AgcStatus.info),
            ),
            filled: true,
            fillColor: scheme.surfaceContainerHighest,
            contentPadding: EdgeInsets.symmetric(
                horizontal: isMobile ? 10 : 14, vertical: isMobile ? 8 : 10),
            isDense: isMobile,
          ),
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          style:
              TextStyle(color: scheme.onSurface, fontSize: isMobile ? 13 : 14),
          icon: Icon(Icons.arrow_drop_down,
              color: scheme.onSurface, size: isMobile ? 20 : 24),
          items: options.map((option) {
            return DropdownMenuItem<int>(
              value: option.value,
              child: Text(
                option.label,
                style: TextStyle(
                    color: scheme.onSurface, fontSize: isMobile ? 12 : 13),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            );
          }).toList(),
          onChanged: (newValue) {
            if (newValue != null) {
              _getController(paramName).text = newValue.toString();
              _onParamChanged(paramName, newValue.toDouble());
            }
          },
        ),
        const SizedBox(height: 4),
        // 描述
        Text(
          description,
          style: TextStyle(
              color: scheme.onSurfaceVariant, fontSize: isMobile ? 11 : 12),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  int? _getDropdownValue(String paramName, List<DropdownOption> options,
      [int? valueIfInvalid]) {
    final text = _getController(paramName).text;
    final value = int.tryParse(text);
    if (value == null) return options.isNotEmpty ? options.first.value : null;
    final validValues = options.map((o) => o.value).toList();
    if (validValues.contains(value)) return value;
    if (valueIfInvalid != null && validValues.contains(valueIfInvalid)) {
      return valueIfInvalid;
    }
    return options.first.value;
  }
}

class DropdownOption {
  final int value;
  final String label;
  const DropdownOption({required this.value, required this.label});
}
