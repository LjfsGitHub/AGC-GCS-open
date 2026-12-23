import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/parameter_metadata_service.dart';
import '../../services/connection_service.dart';
import '../../l10n/app_localizations.dart';
import '../../config/app_theme.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../utils/custom_alert.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../widgets/rover_parameter_config_dialog.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../utils/app_text.dart';
import '../../theme/agc_tokens.dart';

/// ROVER/船艇设置：参数与 ArduPilot Rover 4.6.x 及旧版 STEER2SRV_* 命名对齐；刷新/保存逻辑对齐快速设置中的固定翼区块。
class RoverSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const RoverSettings({
    super.key,
    required this.setParameterSync,
  });

  @override
  State<RoverSettings> createState() => _RoverSettingsState();
}

class _RoverSettingsState extends State<RoverSettings> {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  final Map<String, TextEditingController> _roverInputControllers = {};
  final Map<String, FocusNode> _roverInputFocusNodes = {};
  final Map<String, DateTime> _savingParameters = {};

  /// 编辑后待批量写入（与固定翼「保存」一致）
  final Map<String, double> _pendingRoverParameters = {};

  bool _roverNamedRefreshBusy = false;
  int _roverNamedRefreshTotal = 0;
  int _roverNamedRefreshReceived = 0;
  int _roverRefreshTick = 0;
  bool _isSavingRoverParameters = false;

  static const int _paramRequestStaggerMs = 25;
  static const int _paramRefreshExtraMarginMs = 500;
  static const int _paramRefreshPollReserveMs = 400;

  /// 按名刷新时请求的参数全集（含新旧两套转向名，飞控只返回存在项）
  static const List<String> _roverParamNamesForRefresh = [
    'WP_SPEED',
    'CRUISE_SPEED',
    'WP_RADIUS',
    'WP_OVERSHOOT',
    'NAVL1_PERIOD',
    'NAVL1_DAMPING',
    'NAVL1_XTRACK_I',
    'NAVL1_LIM_BANK',
    'STEER2SRV_P',
    'STEER2SRV_I',
    'STEER2SRV_D',
    'STEER2SRV_IMAX',
    'STEER2SRV_FF',
    'ATC_STR_RAT_P',
    'ATC_STR_RAT_I',
    'ATC_STR_RAT_D',
    'ATC_STR_RAT_IMAX',
    'ATC_STR_RAT_FF',
    'TURN_RADIUS',
    'ATC_TURN_MAX_G',
    'TRIM_THROTTLE',
    'CRUISE_THROTTLE',
    'THR_MIN',
    'THR_MAX',
    'MOT_THR_MIN',
    'MOT_THR_MAX',
    'ATC_SPEED_P',
    'ATC_SPEED_I',
    'ATC_SPEED_D',
    'ATC_SPEED_IMAX',
    'ATC_ACCEL_MAX',
    'ATC_DECEL_MAX',
    'ATC_BRAKE',
    'BRAKE_RATE',
    'FS_THR_VALUE',
    'MOT_PWM_TYPE',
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
        debugPrint('⚠️ [ROVER设置] 注册 AiContextRegistryProvider 失败: $e');
      }
    });
  }

  ScreenContext? _buildAiScreenContext() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final related = <String, double>{};
    for (final name in _roverParamNamesForRefresh) {
      final v = parameters[name];
      if (v is num) related[name] = (v as num).toDouble();
    }
    for (final e in _roverInputControllers.entries) {
      final text = e.value.text.trim();
      if (text.isEmpty) continue;
      final value = double.tryParse(text);
      if (value != null) related[e.key] = value;
    }
    if (related.isEmpty) return null;
    return ScreenContext(
      type: ScreenType.flightControlRover,
      name: AppText.ui('飞控设置 - ROVER设置'),
      description: AppText.ui('ROVER/船艇转向、速度环、导航、刹车、油门、失控油门阈值等（与 MP Rover Tuning 参数对齐）'),
      relatedParameters: related,
    );
  }

  @override
  void dispose() {
    _aiContextRegistry?.unregister(this);
    for (final c in _roverInputControllers.values) {
      c.dispose();
    }
    _roverInputControllers.clear();
    for (final f in _roverInputFocusNodes.values) {
      f.dispose();
    }
    _roverInputFocusNodes.clear();
    super.dispose();
  }

  TextEditingController _getController(String paramName) {
    if (!_roverInputControllers.containsKey(paramName)) {
      _roverInputControllers[paramName] = TextEditingController();
    }
    return _roverInputControllers[paramName]!;
  }

  FocusNode _getFocusNode(String paramName) {
    if (!_roverInputFocusNodes.containsKey(paramName)) {
      _roverInputFocusNodes[paramName] = FocusNode();
    }
    return _roverInputFocusNodes[paramName]!;
  }

  /// 新固件优先 ATC_STR_RAT_*，旧固件 STEER2SRV_*
  static String _steerKey(Map<String, dynamic> p, String which) {
    if (p.containsKey('ATC_STR_RAT_P')) {
      if (which == 'IMAX') return 'ATC_STR_RAT_IMAX';
      if (which == 'FF') return 'ATC_STR_RAT_FF';
      return 'ATC_STR_RAT_$which';
    }
    return 'STEER2SRV_$which';
  }

  static String _thrMinKey(Map<String, dynamic> p) =>
      p.containsKey('MOT_THR_MIN') ? 'MOT_THR_MIN' : 'THR_MIN';

  static String _thrMaxKey(Map<String, dynamic> p) =>
      p.containsKey('MOT_THR_MAX') ? 'MOT_THR_MAX' : 'THR_MAX';

  double? _merged(Map<String, dynamic> parameters, String key) {
    if (_pendingRoverParameters.containsKey(key)) {
      return _pendingRoverParameters[key];
    }
    final v = parameters[key];
    if (v is num) return v.toDouble();
    return null;
  }

  double _mergedOr(
    Map<String, dynamic> parameters,
    String key,
    double fallback,
  ) {
    return _merged(parameters, key) ?? fallback;
  }

  Future<void> _waitForParamsOrTimeout(
    TelemetryProvider provider,
    List<String> paramNames, {
    int maxWaitMs = 20000,
    void Function()? onProgress,
  }) async {
    if (paramNames.isEmpty) return;
    final start = DateTime.now();
    final deadline = start.add(Duration(milliseconds: maxWaitMs));
    final idealMin =
        paramNames.length * _paramRequestStaggerMs + _paramRefreshExtraMarginMs;
    final cap = maxWaitMs - _paramRefreshPollReserveMs;
    final minWaitMs = idealMin <= cap ? idealMin : (cap > 0 ? cap : 0);
    await Future.delayed(Duration(milliseconds: minWaitMs));
    if (!mounted) return;
    onProgress?.call();
    const stepMs = 100;
    while (DateTime.now().isBefore(deadline)) {
      final params = provider.parameters;
      final missing = paramNames.where((n) => !params.containsKey(n)).toList();
      if (missing.isEmpty) {
        onProgress?.call();
        return;
      }
      onProgress?.call();
      await Future.delayed(const Duration(milliseconds: stepMs));
      if (!mounted) return;
    }
  }

  void _disposeAllFieldControllers() {
    for (final c in _roverInputControllers.values) {
      c.dispose();
    }
    _roverInputControllers.clear();
    for (final f in _roverInputFocusNodes.values) {
      f.dispose();
    }
    _roverInputFocusNodes.clear();
  }

  void _syncControllersFromParameters(Map<String, dynamic> parameters) {
    String fmt(double v, int decimals) => v == v.roundToDouble()
        ? v.round().toString()
        : v.toStringAsFixed(decimals);

    final sk = (String w) => _steerKey(parameters, w);
    final tMin = _thrMinKey(parameters);
    final tMax = _thrMaxKey(parameters);

    _getController('WP_SPEED').text =
        fmt(_mergedOr(parameters, 'WP_SPEED', 2.0), 1);
    _getController('CRUISE_SPEED').text =
        fmt(_mergedOr(parameters, 'CRUISE_SPEED', 0.0), 1);
    _getController('WP_RADIUS').text =
        fmt(_mergedOr(parameters, 'WP_RADIUS', 2.0), 1);
    _getController('WP_OVERSHOOT').text =
        fmt(_mergedOr(parameters, 'WP_OVERSHOOT', 0.0), 1);
    _getController('NAVL1_PERIOD').text =
        fmt(_mergedOr(parameters, 'NAVL1_PERIOD', 20.0), 0);
    _getController('NAVL1_DAMPING').text =
        fmt(_mergedOr(parameters, 'NAVL1_DAMPING', 0.75), 2);
    _getController('NAVL1_XTRACK_I').text =
        fmt(_mergedOr(parameters, 'NAVL1_XTRACK_I', 0.02), 3);
    _getController('NAVL1_LIM_BANK').text =
        fmt(_mergedOr(parameters, 'NAVL1_LIM_BANK', 0.0), 1);

    _getController(sk('P')).text = fmt(_mergedOr(parameters, sk('P'), 1.0), 2);
    _getController(sk('I')).text = fmt(_mergedOr(parameters, sk('I'), 0.0), 2);
    _getController(sk('D')).text = fmt(_mergedOr(parameters, sk('D'), 0.0), 2);
    _getController(sk('IMAX')).text =
        fmt(_mergedOr(parameters, sk('IMAX'), 1.0), 2);
    _getController(sk('FF')).text =
        fmt(_mergedOr(parameters, sk('FF'), 0.0), 2);

    _getController('TURN_RADIUS').text =
        fmt(_mergedOr(parameters, 'TURN_RADIUS', 0.6), 1);
    _getController('ATC_TURN_MAX_G').text =
        fmt(_mergedOr(parameters, 'ATC_TURN_MAX_G', 0.0), 2);

    _getController('ATC_SPEED_P').text =
        fmt(_mergedOr(parameters, 'ATC_SPEED_P', 0.2), 2);
    _getController('ATC_SPEED_I').text =
        fmt(_mergedOr(parameters, 'ATC_SPEED_I', 0.2), 2);
    _getController('ATC_SPEED_D').text =
        fmt(_mergedOr(parameters, 'ATC_SPEED_D', 0.0), 2);
    _getController('ATC_SPEED_IMAX').text =
        fmt(_mergedOr(parameters, 'ATC_SPEED_IMAX', 1.0), 2);
    _getController('ATC_ACCEL_MAX').text =
        fmt(_mergedOr(parameters, 'ATC_ACCEL_MAX', 1.0), 1);
    _getController('ATC_DECEL_MAX').text =
        fmt(_mergedOr(parameters, 'ATC_DECEL_MAX', 0.0), 1);

    _getController('TRIM_THROTTLE').text =
        fmt(_mergedOr(parameters, 'TRIM_THROTTLE', 15.0), 1);
    _getController('CRUISE_THROTTLE').text =
        fmt(_mergedOr(parameters, 'CRUISE_THROTTLE', 50.0), 0);
    _getController(tMin).text = fmt(_mergedOr(parameters, tMin, 5.0), 0);
    _getController(tMax).text = fmt(_mergedOr(parameters, tMax, 100.0), 0);

    _getController('FS_THR_VALUE').text =
        fmt(_mergedOr(parameters, 'FS_THR_VALUE', 950.0), 0);
    _getController('MOT_PWM_TYPE').text =
        fmt(_mergedOr(parameters, 'MOT_PWM_TYPE', 0.0), 0);
    _getController('ATC_BRAKE').text =
        fmt(_mergedOr(parameters, 'ATC_BRAKE', 1.0), 0);
    _getController('BRAKE_RATE').text =
        fmt(_mergedOr(parameters, 'BRAKE_RATE', 50.0), 0);
  }

  Future<void> _refreshRoverFromFc() async {
    if (!mounted) return;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final loc = AppLocalizations.of(context)!;
    if (!provider.isConnected) {
      CustomAlert.showError(
        context,
        loc.notConnectedCannotRefresh,
        duration: const Duration(seconds: 2),
      );
      return;
    }
    if (provider.isCrsfProtocol) {
      CustomAlert.showError(
        context,
        AppText.ui('当前协议不支持按名刷新参数'),
        duration: const Duration(seconds: 2),
      );
      return;
    }
    final paramNames = _roverParamNamesForRefresh;
    setState(() {
      _roverNamedRefreshBusy = true;
      _roverNamedRefreshTotal = paramNames.length;
      _roverNamedRefreshReceived = 0;
    });
    void tickProgress() {
      if (!mounted || !_roverNamedRefreshBusy) return;
      final received =
          paramNames.where((k) => provider.parameters.containsKey(k)).length;
      if (received != _roverNamedRefreshReceived) {
        setState(() => _roverNamedRefreshReceived = received);
      }
    }

    try {
      _pendingRoverParameters.clear();
      provider.invalidateParametersByNames(paramNames);
      provider.requestParametersByNames(paramNames);
      final computedMax = paramNames.length * _paramRequestStaggerMs +
          _paramRefreshExtraMarginMs +
          _paramRefreshPollReserveMs +
          3000;
      final maxWaitMs = computedMax.clamp(8000, 60000);
      tickProgress();
      await _waitForParamsOrTimeout(
        provider,
        paramNames,
        maxWaitMs: maxWaitMs,
        onProgress: tickProgress,
      );
      if (!mounted) return;
      _disposeAllFieldControllers();
      _syncControllersFromParameters(provider.parameters);
      await Future.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;
      _syncControllersFromParameters(provider.parameters);
      setState(() => _roverRefreshTick++);
    } finally {
      if (mounted) {
        setState(() {
          _roverNamedRefreshBusy = false;
          _roverNamedRefreshTotal = 0;
          _roverNamedRefreshReceived = 0;
        });
      }
    }
  }

  Future<void> _savePendingRoverParameters() async {
    if (_pendingRoverParameters.isEmpty ||
        _isSavingRoverParameters ||
        !mounted) {
      return;
    }
    setState(() => _isSavingRoverParameters = true);
    final toSave = Map<String, double>.from(_pendingRoverParameters);
    int successCount = 0;
    int failCount = 0;
    for (final entry in toSave.entries) {
      final paramName = entry.key;
      final value = _clampParameter(paramName, entry.value);
      try {
        final success = await widget.setParameterSync(paramName, value);
        if (!mounted) break;
        if (success) {
          _savingParameters[paramName] = DateTime.now();
          successCount++;
          await Future.delayed(const Duration(milliseconds: 120));
        } else {
          failCount++;
        }
      } catch (_) {
        if (mounted) failCount++;
      }
    }
    if (mounted) {
      for (final key in toSave.keys) {
        _pendingRoverParameters.remove(key);
      }
      setState(() => _isSavingRoverParameters = false);
      final loc = AppLocalizations.of(context)!;
      if (failCount > 0 && successCount == 0) {
        CustomAlert.showError(
          context,
          loc.parameterSetFailed(toSave.keys.first),
          duration: const Duration(seconds: 2),
        );
      } else if (failCount > 0) {
        CustomAlert.showError(
          context,
          '${loc.parameterSetFailed(toSave.keys.first)} ($failCount)',
          duration: const Duration(seconds: 2),
        );
      } else if (successCount > 0) {
        CustomAlert.showSuccess(
          context,
          loc.batchParametersSaveSuccess(successCount),
          duration: const Duration(seconds: 2),
        );
      }
    }
  }

  void _onFieldChanged(String paramName, double value) {
    setState(() => _pendingRoverParameters[paramName] = value);
  }

  double _clampParameter(String paramName, double value) {
    switch (paramName) {
      case 'WP_SPEED':
      case 'CRUISE_SPEED':
        return value.clamp(0.0, 100.0);
      case 'WP_RADIUS':
        return value.clamp(0.1, 1000.0);
      case 'WP_OVERSHOOT':
        return value.clamp(0.0, 1000.0);
      case 'NAVL1_PERIOD':
        return value.clamp(1.0, 60.0);
      case 'NAVL1_DAMPING':
        return value.clamp(0.5, 2.0);
      case 'NAVL1_XTRACK_I':
        return value.clamp(0.0, 1.0);
      case 'NAVL1_LIM_BANK':
        return value.clamp(0.0, 90.0);
      case 'STEER2SRV_P':
      case 'STEER2SRV_I':
      case 'STEER2SRV_D':
      case 'ATC_STR_RAT_P':
      case 'ATC_STR_RAT_I':
      case 'ATC_STR_RAT_D':
        return value.clamp(0.0, 10.0);
      case 'STEER2SRV_IMAX':
      case 'ATC_STR_RAT_IMAX':
      case 'ATC_SPEED_IMAX':
        return value.clamp(0.0, 10.0);
      case 'STEER2SRV_FF':
      case 'ATC_STR_RAT_FF':
        return value.clamp(0.0, 10.0);
      case 'ATC_SPEED_P':
      case 'ATC_SPEED_I':
      case 'ATC_SPEED_D':
        return value.clamp(0.0, 10.0);
      case 'ATC_ACCEL_MAX':
      case 'ATC_DECEL_MAX':
        return value.clamp(0.0, 20.0);
      case 'TURN_RADIUS':
        return value.clamp(0.0, 100.0);
      case 'ATC_TURN_MAX_G':
        return value.clamp(0.1, 10.0);
      case 'TRIM_THROTTLE':
      case 'CRUISE_THROTTLE':
      case 'THR_MIN':
      case 'THR_MAX':
      case 'MOT_THR_MIN':
      case 'MOT_THR_MAX':
        return value.clamp(0.0, 100.0);
      case 'FS_THR_VALUE':
        return value.clamp(0.0, 2000.0);
      case 'MOT_PWM_TYPE':
        return value.clamp(0.0, 8.0).roundToDouble();
      case 'ATC_BRAKE':
        return value.clamp(0.0, 1.0).roundToDouble();
      case 'BRAKE_RATE':
        return value.clamp(0.0, 250.0);
      default:
        return value;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<TelemetryProvider>(
      builder: (context, provider, _) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final loc = AppLocalizations.of(context)!;
        final parameters = provider.parameters;

        if (provider.telemetryData.autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(AppText.tr('PX4 无车船专用设置入口，请使用 SYS_AUTOSTART 或全部参数。', 'PX4 has no dedicated rover/boat setup entry; use SYS_AUTOSTART or All Parameters.'), style: TextStyle(color: glass.onSurfaceVariant)),
            ),
          );
        }

        if (!provider.isConnected) {
          return Center(
            child: Text(
              loc.pleaseConnectFlightController,
              style: TextStyle(color: glass.onSurfaceVariant),
            ),
          );
        }

        if (!_roverInputControllers.containsKey('WP_SPEED')) {
          _syncControllersFromParameters(parameters);
        }

        return Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: FcSettingsSectionCard(
                title: loc.roverSettings,
                icon: Icons.directions_car,
                titleTrailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed:
                          provider.isConnected && !_roverNamedRefreshBusy
                              ? () async => _refreshRoverFromFc()
                              : null,
                      child: Text(loc.refresh),
                    ),
                    TextButton(
                      onPressed: (_pendingRoverParameters.isEmpty ||
                              _isSavingRoverParameters ||
                              _roverNamedRefreshBusy)
                          ? null
                          : () async => _savePendingRoverParameters(),
                      child: Text(loc.save),
                    ),
                  ],
                ),
                children: [
                  _buildSection(
                    title: _t(zh: '转向 PID（舵机）', en: 'Steering PID (servo)'),
                    icon: Icons.tune,
                    children: [
                      _buildField(
                        context,
                        parameters,
                        _steerKey(parameters, 'P'),
                        'P',
                        '',
                        'ATC_STR_RAT_P / STEER2SRV_P',
                      ),
                      _buildField(
                        context,
                        parameters,
                        _steerKey(parameters, 'I'),
                        'I',
                        '',
                        'ATC_STR_RAT_I / STEER2SRV_I',
                      ),
                      _buildField(
                        context,
                        parameters,
                        _steerKey(parameters, 'D'),
                        'D',
                        '',
                        'ATC_STR_RAT_D / STEER2SRV_D',
                      ),
                      _buildField(
                        context,
                        parameters,
                        _steerKey(parameters, 'IMAX'),
                        AppText.ui('积分上限 INT_MAX'),
                        '',
                        'ATC_STR_RAT_IMAX / STEER2SRV_IMAX',
                      ),
                      _buildField(
                        context,
                        parameters,
                        _steerKey(parameters, 'FF'),
                        AppText.ui('前馈 FF'),
                        '',
                        'ATC_STR_RAT_FF / STEER2SRV_FF',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildSection(
                    title: _t(
                        zh: AppText.ui('速度环 -> 油门 (ATC_SPEED)'),
                        en: 'Speed loop -> Throttle (ATC_SPEED)'),
                    icon: Icons.speed,
                    children: [
                      _buildField(
                          context, parameters, 'ATC_SPEED_P', 'P', '', ''),
                      _buildField(
                          context, parameters, 'ATC_SPEED_I', 'I', '', ''),
                      _buildField(
                          context, parameters, 'ATC_SPEED_D', 'D', '', ''),
                      _buildField(
                        context,
                        parameters,
                        'ATC_SPEED_IMAX',
                        AppText.ui('积分上限 IMAX'),
                        '',
                        '',
                      ),
                      _buildField(
                        context,
                        parameters,
                        'ATC_ACCEL_MAX',
                        AppText.ui('加速度上限'),
                        'm/s²',
                        'ATC_ACCEL_MAX',
                      ),
                      _buildField(
                        context,
                        parameters,
                        'ATC_DECEL_MAX',
                        AppText.ui('减速度上限'),
                        'm/s²',
                        AppText.ui('0=使用 ATC_ACCEL_MAX'),
                      ),
                      _buildDropdownIntField(
                        context,
                        parameters,
                        'ATC_BRAKE',
                        AppText.ui('刹车 Brake'),
                        [AppText.ui('0 禁用'), AppText.ui('1 启用')],
                        const [0, 1],
                        fieldKey: ValueKey(
                            'ATC_BRAKE_${_roverRefreshTick}_${parameters['ATC_BRAKE']}_${_pendingRoverParameters['ATC_BRAKE']}'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildSection(
                    title: loc.speedNavigationSettings,
                    icon: Icons.navigation,
                    children: [
                      _buildField(
                        context,
                        parameters,
                        'WP_SPEED',
                        loc.waypointSpeed,
                        'm/s',
                        'WP_SPEED',
                      ),
                      _buildField(
                        context,
                        parameters,
                        'CRUISE_SPEED',
                        loc.cruiseSpeed,
                        'm/s',
                        'CRUISE_SPEED',
                      ),
                      _buildField(
                        context,
                        parameters,
                        'WP_RADIUS',
                        loc.waypointRadius,
                        'm',
                        'WP_RADIUS',
                      ),
                      _buildField(
                        context,
                        parameters,
                        'WP_OVERSHOOT',
                        loc.waypointOvershoot,
                        'm',
                        AppText.ui('部分版本可能无此参数'),
                      ),
                      _buildField(
                        context,
                        parameters,
                        'TURN_RADIUS',
                        loc.turnRadius,
                        'm',
                        'TURN_RADIUS',
                      ),
                      _buildField(
                        context,
                        parameters,
                        'ATC_TURN_MAX_G',
                        loc.turnMaxG,
                        'g',
                        'ATC_TURN_MAX_G',
                      ),
                      _buildField(
                        context,
                        parameters,
                        'FS_THR_VALUE',
                        AppText.ui('失控油门阈值 FS_THR_VALUE'),
                        'PWM',
                        AppText.ui('低于此值且满足 FS 条件时触发失控保护'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildSection(
                    title: _t(zh: 'L1 导航', en: 'L1 Navigation'),
                    icon: Icons.route,
                    children: [
                      _buildField(
                        context,
                        parameters,
                        'NAVL1_PERIOD',
                        loc.navl1Period,
                        's',
                        'NAVL1_PERIOD',
                      ),
                      _buildField(
                        context,
                        parameters,
                        'NAVL1_DAMPING',
                        loc.navl1Damping,
                        '',
                        'NAVL1_DAMPING',
                      ),
                      _buildField(
                        context,
                        parameters,
                        'NAVL1_XTRACK_I',
                        AppText.ui('横向跟踪积分（转向响应）'),
                        '',
                        AppText.ui('NAVL1_XTRACK_I，对应 MP L1 单旋钮类调节'),
                      ),
                      _buildField(
                        context,
                        parameters,
                        'NAVL1_LIM_BANK',
                        AppText.ui('L1 横滚限制'),
                        '°',
                        AppText.ui('可选，部分固件'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildSection(
                    title: loc.throttleSettings,
                    icon: Icons.local_gas_station,
                    children: [
                      _buildDropdownIntField(
                        context,
                        parameters,
                        'MOT_PWM_TYPE',
                        AppText.ui('电机输出类型 MOT_PWM_TYPE'),
                        const [
                          '0 Normal',
                          '1 OneShot',
                          '2 OneShot125',
                          '3 Brushed',
                          '4 DShot150',
                          '5 DShot300',
                          '6 DShot600',
                          '7 DShot1200',
                          '8 PWMRange',
                        ],
                        const [0, 1, 2, 3, 4, 5, 6, 7, 8],
                        fieldKey: ValueKey(
                            'MOT_PWM_${_roverRefreshTick}_${parameters['MOT_PWM_TYPE']}_${_pendingRoverParameters['MOT_PWM_TYPE']}'),
                      ),
                      _buildField(
                        context,
                        parameters,
                        'TRIM_THROTTLE',
                        loc.throttleTrim,
                        '%',
                        'TRIM_THROTTLE',
                      ),
                      _buildField(
                        context,
                        parameters,
                        'CRUISE_THROTTLE',
                        loc.cruiseThrottle,
                        '%',
                        'CRUISE_THROTTLE',
                      ),
                      _buildField(
                        context,
                        parameters,
                        _thrMinKey(parameters),
                        loc.throttleMin,
                        '%',
                        _thrMinKey(parameters),
                      ),
                      _buildField(
                        context,
                        parameters,
                        _thrMaxKey(parameters),
                        loc.throttleMax,
                        '%',
                        _thrMaxKey(parameters),
                      ),
                      _buildField(
                        context,
                        parameters,
                        'BRAKE_RATE',
                        loc.brakeRate,
                        AppText.ui('（旧/兼容）'),
                        AppText.ui('若无此参数可忽略'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_roverNamedRefreshBusy) _buildRefreshOverlay(context),
          ],
        );
      },
    );
  }

  Widget _buildRefreshOverlay(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final total = _roverNamedRefreshTotal;
    final received = _roverNamedRefreshReceived;
    final progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
    return Positioned.fill(
      child: Material(
        color: Colors.transparent,
        child: Container(
          color: isLight
              ? Colors.black.withValues(alpha: 0.18)
              : Colors.black.withValues(alpha: 0.38),
          alignment: Alignment.center,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 40),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: glass.surface,
              borderRadius: BorderRadius.circular(AgcRadius.md),
              border: Border.all(
                color: isLight
                    ? scheme.outlineVariant.withValues(alpha: 0.65)
                    : glass.outlineVariant.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 40,
                  height: 40,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  loc.refreshingParameters,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  loc.pidNamedRefreshSubtitle,
                  style: TextStyle(
                    color: glass.onSurfaceVariant,
                    fontSize: AgcType.bodySmall,
                    height: 1.35,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AgcRadius.xs),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: glass.outlineVariant, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: glass.onSurface, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }

  Widget _buildField(
    BuildContext context,
    Map<String, dynamic> parameters,
    String paramName,
    String label,
    String unit,
    String description,
  ) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final controller = _getController(paramName);
    final focusNode = _getFocusNode(paramName);
    final hasPending = _pendingRoverParameters.containsKey(paramName);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: glass.onSurface, fontSize: 14),
                ),
              ),
              if (hasPending)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    '●',
                    style: TextStyle(
                      color: Colors.orangeAccent,
                      fontSize: AgcType.micro,
                    ),
                  ),
                ),
              SizedBox(
                width: 128,
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  style: TextStyle(color: glass.onSurface),
                  decoration: InputDecoration(
                    suffixText: unit.isEmpty ? null : unit,
                    suffixStyle:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    filled: true,
                    fillColor: glass.surfaceContainerHighest,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (s) {
                    final v = double.tryParse(s.trim());
                    if (v != null) _onFieldChanged(paramName, v);
                  },
                ),
              ),
            ],
          ),
          if (description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                description,
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDropdownIntField(
    BuildContext context,
    Map<String, dynamic> parameters,
    String paramName,
    String label,
    List<String> optionLabels,
    List<int> optionValues, {
    Key? fieldKey,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    int current = optionValues.first;
    final pend = _merged(parameters, paramName);
    if (pend != null) {
      current = pend.round();
    } else {
      final p = parameters[paramName];
      if (p is num) current = p.round();
    }
    int nearest = optionValues.first;
    var bestDist = 1 << 30;
    for (final v in optionValues) {
      final d = (v - current).abs();
      if (d < bestDist) {
        bestDist = d;
        nearest = v;
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: glass.onSurface, fontSize: 14),
                ),
              ),
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<int>(
                  key: fieldKey,
                  value: nearest,
                  dropdownColor: AppTheme.dropdownMenuBackground(context),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: glass.surfaceContainerHighest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  items: List.generate(optionValues.length, (i) {
                    return DropdownMenuItem(
                      value: optionValues[i],
                      child: Text(
                        optionLabels[i],
                        style: TextStyle(
                          color: glass.onSurface,
                          fontSize: 13,
                        ),
                      ),
                    );
                  }),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _pendingRoverParameters[paramName] = v.toDouble();
                        _getController(paramName).text = v.toString();
                      });
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 显示ROVER预设Parameter configuration对话框
  Future<void> _showPresetConfigDialog(
      BuildContext context, TelemetryProvider provider) async {
    final result = await showRoverParameterConfigDialog(
      context: context,
      provider: provider,
      setParameterSync: widget.setParameterSync,
    );

    if (result == true && mounted) {
      // Apply成功后刷新参数显示
      await _refreshRoverFromFc();
    }
  }
}
