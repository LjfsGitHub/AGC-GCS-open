import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'dart:collection';
import '../../providers/telemetry_provider.dart';
import '../../services/connection_service.dart';
import '../../services/parameter_metadata_service.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../utils/px4_param_detect.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../utils/settings_input_focus_scope.dart';
import '../../widgets/parameter_load_circular_indicator.dart';
import '../../widgets/flight_control/fc_settings_scroll_page.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';

import '../../models/ardupilot_motor_layout.dart';
import 'esc_calibration_panel.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/app_text.dart';

/// 为 false 时隐藏输出页中的「电机测试」子页（暂时关闭功能，恢复时改为 true）。
const bool kOutputMotorTestUiEnabled = true;

@visibleForTesting
bool shouldRebuildServoOutputPwm(int previousPwm, int nextPwm) {
  return previousPwm != nextPwm;
}

/// 由 [FlightControlSettingsScreen] 持有；离开「输出」分类或关闭飞控设置时调用 [shutdownIfActive]。
class MotorTestLifecycle {
  Future<void> Function()? _shutdown;

  void bind(Future<void> Function() shutdown) {
    _shutdown = shutdown;
  }

  void unbind(Future<void> Function() shutdown) {
    if (identical(_shutdown, shutdown)) {
      _shutdown = null;
    }
  }

  Future<void> shutdownIfActive() async {
    await _shutdown?.call();
  }
}

/// 舵机设置状态数据（用于Selector优化性能）
class _ServoSettingsState {
  final Set<String> servoSettingsParamNames; // 只保存舵机设置参数名集合，而不是所有参数值
  final bool isLoading;
  final bool isConnected;

  _ServoSettingsState({
    required this.servoSettingsParamNames,
    required this.isLoading,
    required this.isConnected,
  });
}

/// 单行舵机参数（用于合并每行 5 个 Selector 为 1 个，减少 notify 时 selector 调用次数）
class _ServoRowData {
  final int? reversed;
  final int? function;
  final int? min;
  final int? trim;
  final int? max;
  _ServoRowData({this.reversed, this.function, this.min, this.trim, this.max});
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _ServoRowData &&
          reversed == other.reversed &&
          function == other.function &&
          min == other.min &&
          trim == other.trim &&
          max == other.max;
  @override
  int get hashCode => Object.hash(reversed, function, min, trim, max);
}

/// 输出设置Widget（包含通道输出设置、电机测试与电调校准）
class OutputSettings extends StatefulWidget {
  final int outputTabIndex;
  final ValueChanged<int> onTabChanged;
  final Future<bool> Function(String, double) setParameterSync;
  final Map<String, TextEditingController> servoInputControllers;
  final Map<String, FocusNode> servoInputFocusNodes;
  final List<int> servoFunctions;
  final bool isMotorTestEnabled;
  final List<double> motorValues;
  final double allMotorValue;
  final ValueChanged<bool> onMotorTestEnabledChanged;
  final Function(int index, double value) onMotorValuesChanged;
  final ValueChanged<double> onAllMotorValueChanged;
  final MotorTestLifecycle? motorTestLifecycle;

  /// 飞控设置左侧分类是否为「输出」；为 false 时应停止电机测试。
  final bool isSettingsCategoryActive;

  const OutputSettings({
    super.key,
    required this.outputTabIndex,
    required this.onTabChanged,
    required this.setParameterSync,
    required this.servoInputControllers,
    required this.servoInputFocusNodes,
    required this.servoFunctions,
    required this.isMotorTestEnabled,
    required this.motorValues,
    required this.allMotorValue,
    required this.onMotorTestEnabledChanged,
    required this.onMotorValuesChanged,
    required this.onAllMotorValueChanged,
    this.motorTestLifecycle,
    this.isSettingsCategoryActive = true,
  });

  @override
  State<OutputSettings> createState() => _OutputSettingsState();
}

class _OutputSettingsState extends State<OutputSettings>
    with AutomaticKeepAliveClientMixin, SingleTickerProviderStateMixin {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  TabController? _tabController;
  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  String _motorSliderLabel(Map<String, dynamic> motorInfo, int index0) {
    final testOrders = motorInfo['testOrders'] as List<int>? ?? [];
    final motorNumbers = motorInfo['motorNumbers'] as List<int>? ?? [];
    final channels = motorInfo['channels'] as List<int>? ?? [];
    final isPx4 = motorInfo['isPx4'] == true;
    if (index0 < 0 ||
        index0 >= testOrders.length ||
        index0 >= channels.length) {
      return _t(zh: '电机?', en: 'M?');
    }
    final motorNum =
        index0 < motorNumbers.length ? motorNumbers[index0] : index0 + 1;
    final ch = channels[index0];
    if (isPx4) {
      // PX4: param1 = motor number，不使用 AP testOrder letter 与 SERVO channel 展示
      return _t(zh: 'M$motorNum', en: 'M$motorNum');
    }
    final letter = ArduPilotMotorLayout.testOrderLetter(testOrders[index0]);
    return _t(
      zh: '$letter\nM$motorNum\nS$ch',
      en: '$letter\nM$motorNum\nS$ch',
    );
  }

  void _showMotorTestSnack(String message, {Color? backgroundColor}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 4),
        backgroundColor: backgroundColor ?? AgcStatus.warning,
      ),
    );
  }

  /// ArduPilot land_complete 的近似判断：高度/地速表明可能仍在空中。
  bool _isLikelyAirborne(TelemetryProvider provider) {
    final t = provider.telemetryData;
    if (t.relativeAltitudeM > 2.5) return true;
    if (t.relativeAltitudeM > 0.8 && t.groundSpeed > 2.0) return true;
    return false;
  }

  /// 按固件/机型解析 DO_MOTOR_TEST 的 param1 与 param6。
  ({int param1, int testOrderMode}) _motorTestCommandTarget(
    TelemetryProvider provider,
    Map<String, dynamic> motorInfo,
    int motorIndex,
  ) {
    final channels = motorInfo['channels'] as List<int>;
    final testOrders = motorInfo['testOrders'] as List<int>;
    final motorNumbers = motorInfo['motorNumbers'] as List<int>;
    final telemetry = provider.telemetryData;
    final autopilot = telemetry.autopilotType;
    final mavType = telemetry.mavType;

    if (ArduPilotMotorLayout.usesBoardMotorTestMode(
      autopilotType: autopilot,
      mavType: mavType,
    )) {
      return (
        param1: channels[motorIndex],
        testOrderMode: MavlinkCommandBuilder.MOTOR_TEST_ORDER_BOARD,
      );
    }
    if (autopilot == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      return (
        param1: motorNumbers[motorIndex],
        testOrderMode: MavlinkCommandBuilder.MOTOR_TEST_ORDER_BOARD,
      );
    }
    return (
      param1: testOrders[motorIndex],
      testOrderMode: MavlinkCommandBuilder.MOTOR_TEST_ORDER_DEFAULT,
    );
  }

  void Function(int result)? _previousMotorTestAckHandler;

  /// 与 DO_MOTOR_TEST 发送顺序对齐，避免停止命令(0%) 的 FAILED ACK 误报。
  final Queue<int> _motorTestAckPercentQueue = Queue<int>();

  /// 滑块拖动中抑制 ACK 失败弹窗（释放后再根据最终 ACK 提示）。
  bool _motorSliderDragging = false;

  bool _seqTestRunning = false;
  int? _seqTestActiveMotorIndex;
  Timer? _seqTestProgressTimer;

  /// 顺序测试期间飞控可能返回延迟/重叠 ACK（result=4），不计入 UI 失败提示。
  int _seqTestSuppressedAckFailures = 0;

  void _enqueueMotorTestAckExpectation(int percent) {
    _motorTestAckPercentQueue.add(percent);
    while (_motorTestAckPercentQueue.length > 32) {
      _motorTestAckPercentQueue.removeFirst();
    }
  }

  void _handleMotorTestCommandAck(int result) {
    if (!mounted || result == 0 || result == 5) {
      if (_motorTestAckPercentQueue.isNotEmpty) {
        _motorTestAckPercentQueue.removeFirst();
      }
      return;
    }

    final sentPercent = _motorTestAckPercentQueue.isNotEmpty
        ? _motorTestAckPercentQueue.removeFirst()
        : -1;

    // 拖动时先发 0% 停止再发目标值：停止命令 FAILED 很常见，通道仍可能有输出。
    if (sentPercent <= 0) return;
    if (_motorSliderDragging) return;
    if (result == 1) return;

    // 顺序测试：飞控各路 timeout 叠加时，下一路上发前可能仍收到上一路 FAILED ACK，
    // 电机实际在转但 UI 会误报；仅记录日志，结束后再根据发送结果汇总。
    if (_seqTestRunning) {
      _seqTestSuppressedAckFailures++;
      debugPrint(
        'ℹ️ [MOTOR_TEST_SEQ] 顺序测试中忽略 ACK result=$result '
        '(percent=$sentPercent, 累计忽略=$_seqTestSuppressedAckFailures)',
      );
      return;
    }

    final msg = switch (result) {
      1 => _t(
          zh: AppText.ui('电机测试命令暂时被拒绝，请稍后重试或查看飞控消息'),
          en: 'Motor test temporarily rejected; retry or check FC messages'),
      2 => _t(
          zh: AppText.ui('电机测试被拒绝：请确认已上锁、已着陆且安全开关已解除'),
          en: 'Motor test denied: disarm, land, and check safety switch'),
      3 => _t(
          zh: AppText.ui('飞控不支持电机测试命令'),
          en: 'Motor test command not supported by autopilot'),
      4 => _t(
          zh: AppText.ui('电机测试失败：请查看 STATUSTEXT 中的具体原因'),
          en: 'Motor test failed; check STATUSTEXT for details'),
      _ => _t(
          zh: '${AppText.ui('电机测试命令异常 (result=')}${result}${')'}',
          en: 'Motor test command error (result=$result)'),
    };
    _showMotorTestSnack(msg, backgroundColor: AgcStatus.danger);
  }

  void _clearSeqTestProgress() {
    _seqTestProgressTimer?.cancel();
    _seqTestProgressTimer = null;
    _seqTestRunning = false;
    _seqTestActiveMotorIndex = null;
    _seqTestSuppressedAckFailures = 0;
  }

  /// 离开电机测试子页、输出分类或飞控设置时：停转、关开关、清滑块。
  Future<void> _shutdownMotorTestSession() =>
      _shutdownMotorTestSessionInternal(notifyUi: true);

  Future<void> _shutdownMotorTestSessionInternal({
    required bool notifyUi,
  }) async {
    _clearSeqTestProgress();
    for (final timer in _debounceTimers.values) {
      timer?.cancel();
    }
    _debounceTimers.clear();
    _motorTestAckPercentQueue.clear();

    final wasActive = _safetySwitchEnabled || _seqTestRunning;
    if (wasActive) {
      final tp = _telemetryProviderForDispose;
      if (tp != null && ConnectionService().isConnected) {
        try {
          final motorInfo = _getMotorCountAndMapping(tp);
          final motorCount = motorInfo['count'] as int;
          for (int i = 0; i < motorCount; i++) {
            await _sendMotorTestRaw(tp, motorInfo, i, 0, 0);
            _motorTargetValues[i] = 0.0;
            _lastCommandTime.remove(i);
          }
          debugPrint('✅ [MOTOR_TEST] 已因离开界面停止所有电机');
        } catch (e) {
          debugPrint('⚠️ [MOTOR_TEST] 离开界面停止电机失败: $e');
        }
      }
    }

    final motorCount = _motorValues.length;
    if (notifyUi && mounted) {
      setState(() {
        _safetySwitchEnabled = false;
        _isMotorTestEnabled = false;
        _allMotorValue = 0.0;
        for (int i = 0; i < motorCount; i++) {
          if (i < _motorValues.length) _motorValues[i] = 0.0;
          _motorTargetValues[i] = 0.0;
        }
      });
    } else {
      _safetySwitchEnabled = false;
      _isMotorTestEnabled = false;
      _allMotorValue = 0.0;
      for (int i = 0; i < motorCount; i++) {
        if (i < _motorValues.length) _motorValues[i] = 0.0;
        _motorTargetValues[i] = 0.0;
      }
    }
    if (!notifyUi) return;
    widget.onMotorTestEnabledChanged(false);
    widget.onAllMotorValueChanged(0.0);
    for (int i = 0; i < motorCount; i++) {
      widget.onMotorValuesChanged(i, 0.0);
    }
  }

  String _seqTestProgressText(Map<String, dynamic> motorInfo) {
    final i = _seqTestActiveMotorIndex;
    if (i == null) return '';
    final motorCount = motorInfo['count'] as int? ?? 0;
    final channels = motorInfo['channels'] as List<int>? ?? [];
    final label = _motorSliderLabel(motorInfo, i).replaceAll('\n', ' / ');
    final ch = i >= 0 && i < channels.length ? channels[i] : (i + 1);
    final step = i + 1;
    return _t(
      zh: '${AppText.ui('顺序测试中 (')}${step}${'/'}${motorCount}${')：'}${label}${' · SERVO'}${ch}',
      en: 'Sequence test ($step/$motorCount): $label · SERVO$ch',
    );
  }

  Widget _buildSeqTestProgressBanner(Map<String, dynamic> motorInfo) {
    if (!_seqTestRunning || _seqTestActiveMotorIndex == null) {
      return const SizedBox.shrink();
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AgcStatus.success.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AgcStatus.success.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AgcStatus.success,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _seqTestProgressText(motorInfo),
              style: const TextStyle(
                color: AgcStatus.success,
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  late int _outputTabIndex;
  late bool _isMotorTestEnabled;
  late List<double> _motorValues;
  late double _allMotorValue;

  // 安全开关状态（参考QGC实现，必须启用才能使用电机测试）
  bool _safetySwitchEnabled = false;

  TelemetryProvider? _telemetryProviderForDispose;

  // 测试时长（秒）
  late TextEditingController _testDurationController;
  int _testDurationSeconds = 2; // 默认2秒

  // 记录每个电机的目标百分比值
  final Map<int, double> _motorTargetValues = {};
  // 记录最后一次发送命令的时间（用于防抖）
  final Map<int, DateTime> _lastCommandTime = {};
  // 防抖定时器（用于实时拖动时的命令发送）
  final Map<int, Timer?> _debounceTimers = {};
  // 缓存电机配置信息，避免频繁重新计算和日志输出
  Map<String, dynamic>? _cachedMotorInfo;
  int? _lastMotorInfoHash;

  // Position 指示器由每行 Selector 独立刷新；SERVO_OUTPUT_RAW 已在消息侧限制刷新频率。

  /// 已为舵机输入添加 FocusNode 监听的参数名（避免重复添加，移动端失去焦点时保存）
  final Set<String> _servoFocusListenersAdded = {};

  /// 各 SERVO MIN/TRIM/MAX 最近一次与飞控同步的值，用于非聚焦时安全刷新显示
  final Map<String, int> _lastKnownServoPwmValues = {};

  /// 舵机设置区有焦点时缓存的整棵内容，避免主线程被 servoOutputs 高频重建占满导致 Android ANR
  Widget? _cachedServoSettingsContent;

  /// 无焦点时也节流：上次真实构建时间，用于 300ms 内返回缓存
  DateTime? _lastServoSettingsBuildTime;

  /// 无焦点节流：定时在 300ms 后触发重建，以便下一帧可刷新
  Timer? _servoSettingsThrottleTimer;

  bool _hasAnyServoInputFocus() =>
      widget.servoInputFocusNodes.values.any((n) => n.hasFocus);

  @override
  bool get wantKeepAlive => true; // 保持Tab状态，避免切换时重建

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    try {
      _telemetryProviderForDispose = context.read<TelemetryProvider>();
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    // 该页在部分宿主（如固件页单独复用）里没有注册表，取不到就跳过——
    // 与之前 dispose 里的 try/catch 行为一致，但不影响正常宿主里的注销。
    try {
      _aiContextRegistry = context.read<AiContextRegistryProvider>();
    } catch (_) {}
    widget.motorTestLifecycle?.bind(_shutdownMotorTestSession);
    final initStartTime = DateTime.now();
    debugPrint(
        '⏱️ [输出设置] initState开始: ${initStartTime.millisecondsSinceEpoch}');

    _outputTabIndex = widget.outputTabIndex;
    _isMotorTestEnabled = widget.isMotorTestEnabled;
    _motorValues = List.from(widget.motorValues);
    _allMotorValue = widget.allMotorValue;

    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: _outputTabIndex.clamp(0, 2),
    );
    _tabController!.addListener(_onTabControllerChanged);

    // 初始化测试时长控制器
    _testDurationController =
        TextEditingController(text: _testDurationSeconds.toString());

    // 预加载参数元数据（异步，不阻塞UI）
    // 使用triggerMetadataLoad避免阻塞，因为主入口已经触发加载
    ParameterMetadataService.instance.triggerMetadataLoad();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _ensureServoOutputStream();
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [输出设置] 注册 AiContextRegistryProvider 失败: $e');
      }
      try {
        final tp = context.read<TelemetryProvider>();
        _previousMotorTestAckHandler = tp.onMotorTestCommandAck;
        tp.onMotorTestCommandAck = (result) {
          _handleMotorTestCommandAck(result);
          _previousMotorTestAckHandler?.call(result);
        };
      } catch (e) {
        debugPrint('⚠️ [输出设置] 注册电机测试 ACK 回调失败: $e');
      }
    });

    final initEndTime = DateTime.now();
    final initDuration = initEndTime.difference(initStartTime);
    debugPrint('⏱️ [输出设置] initState完成，耗时: ${initDuration.inMilliseconds}ms');
  }

  @override
  void dispose() {
    widget.motorTestLifecycle?.unbind(_shutdownMotorTestSession);
    unawaited(_shutdownMotorTestSessionInternal(notifyUi: false));
    _aiContextRegistry?.unregister(this);
    try {
      final tp = _telemetryProviderForDispose;
      if (tp != null) {
        tp.onMotorTestCommandAck = _previousMotorTestAckHandler;
      }
    } catch (_) {}
    // 清理防抖定时器
    for (var timer in _debounceTimers.values) {
      timer?.cancel();
    }
    _debounceTimers.clear();
    // Position指示器不再需要定时器清理（已移除）
    // 清理测试时长控制器
    _testDurationController.dispose();
    // 清除缓存
    _cachedMotorInfo = null;
    _lastMotorInfoHash = null;
    _servoFocusListenersAdded.clear();
    _lastKnownServoPwmValues.clear();
    _servoSettingsThrottleTimer?.cancel();
    _servoSettingsThrottleTimer = null;
    _clearSeqTestProgress();
    _cachedServoSettingsContent = null;
    _tabController?.removeListener(_onTabControllerChanged);
    _tabController?.dispose();
    _tabController = null;
    super.dispose();
  }

  ScreenContext? _buildAiScreenContext() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final related = <String, double>{};
    for (final entry in parameters.entries) {
      final key = entry.key.toString();
      if ((Px4ParamDetect.matchesOutputKey(key) ||
              (key.startsWith('SERVO') &&
                  (key.contains('_FUNCTION') ||
                      key.contains('_MIN') ||
                      key.contains('_MAX') ||
                      key.contains('_TRIM') ||
                      key.contains('_REVERSED')))) &&
          entry.value != null &&
          entry.value is num) {
        related[key] = (entry.value as num).toDouble();
      }
    }
    for (final e in widget.servoInputControllers.entries) {
      final text = e.value.text.trim();
      if (text.isEmpty) continue;
      final value = double.tryParse(text);
      if (value != null) related[e.key] = value;
    }
    if (related.isEmpty) return null;
    return ScreenContext(
      type: ScreenType.flightControlOutput,
      name: AppText.ui('飞控设置 - 输出设置'),
      description: AppText.ui('舵机输出、通道映射与电机测试相关参数'),
      relatedParameters: related,
    );
  }

  void _updateServoInputFocusScope() {
    final anyFocus = widget.servoInputFocusNodes.values.any((n) => n.hasFocus);
    SettingsInputFocusScope.hasFocus.value = anyFocus;
  }

  void _onTabControllerChanged() {
    if (!mounted || _tabController == null || _tabController!.indexIsChanging) {
      return;
    }
    final index = _tabController!.index;
    if (_outputTabIndex == 1 && index != 1) {
      unawaited(_shutdownMotorTestSession());
    }
    if (_outputTabIndex == 2 && index != 2) {
      _onLeaveEscCalibrationTab();
    }
    if (_outputTabIndex != index) {
      setState(() => _outputTabIndex = index);
      widget.onTabChanged(index);
    }
  }

  void _onLeaveEscCalibrationTab() {
    try {
      final tp = context.read<TelemetryProvider>();
      final qEscCal = (tp.parameters['Q_ESC_CAL'] as num?)?.toInt() ?? 0;
      if (qEscCal != 0 && mounted) {
        final l = AppLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l?.escCalQEscCalStillActive(qEscCal) ??
                'Q_ESC_CAL is still $qEscCal'),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } catch (_) {}
  }

  void _switchToOutputTab(int index) {
    if (!mounted || _tabController == null) return;
    final target = index.clamp(0, 2);
    if (_tabController!.index != target) {
      _tabController!.animateTo(target);
    }
    setState(() => _outputTabIndex = target);
    widget.onTabChanged(target);
  }

  @override
  void didUpdateWidget(covariant OutputSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.outputTabIndex != oldWidget.outputTabIndex) {
      if (oldWidget.outputTabIndex == 1 && widget.outputTabIndex != 1) {
        unawaited(_shutdownMotorTestSession());
      }
      if (oldWidget.outputTabIndex == 2 && widget.outputTabIndex != 2) {
        _onLeaveEscCalibrationTab();
      }
      _outputTabIndex = widget.outputTabIndex;
      final target = _outputTabIndex.clamp(0, 2);
      if (_tabController != null && _tabController!.index != target) {
        _tabController!.animateTo(target);
      }
    }
    if (widget.isMotorTestEnabled != oldWidget.isMotorTestEnabled) {
      _isMotorTestEnabled = widget.isMotorTestEnabled;
    }
    if (oldWidget.isSettingsCategoryActive &&
        !widget.isSettingsCategoryActive) {
      unawaited(_shutdownMotorTestSession());
    }
    if (!oldWidget.isSettingsCategoryActive &&
        widget.isSettingsCategoryActive) {
      _ensureServoOutputStream();
    }
    if (widget.motorValues != oldWidget.motorValues) {
      _motorValues = List.from(widget.motorValues);
    }
    if (widget.allMotorValue != oldWidget.allMotorValue) {
      _allMotorValue = widget.allMotorValue;
    }
  }

  void _ensureServoOutputStream() {
    try {
      context.read<TelemetryProvider>().requestServoOutputStreamForOutputPage();
    } catch (_) {}
  }

  Future<bool> _setParameterSync(String paramName, double paramValue) {
    return widget.setParameterSync(paramName, paramValue);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // 必须调用，用于AutomaticKeepAliveClientMixin
    if (!widget.isSettingsCategoryActive) {
      return const SizedBox.shrink();
    }
    if (!kOutputMotorTestUiEnabled) {
      return SizedBox.expand(
        child: _buildServoSettings(),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return SizedBox.expand(
      child: Column(
        mainAxisSize: MainAxisSize.max,
        children: [
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              border: Border(
                bottom: BorderSide(
                  color: scheme.outlineVariant,
                  width: 1,
                ),
              ),
            ),
            child: SizedBox(
              height: 40,
              child: TabBar(
                isScrollable: false,
                tabAlignment: TabAlignment.fill,
                dividerColor: Colors.transparent,
                controller: _tabController,
                indicatorColor: AgcStatus.info,
                labelColor: scheme.onSurface,
                unselectedLabelColor: scheme.onSurfaceVariant,
                labelStyle: const TextStyle(
                  fontSize: AgcType.bodySmall,
                  fontWeight: FontWeight.w500,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: AgcType.bodySmall,
                ),
                labelPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                onTap: (_) {
                  // 切换 Tab 前令当前获得焦点的输入框失焦，触发保存（与快速设置一致）
                  FocusScope.of(context).unfocus();
                },
                tabs: [
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.settings, size: 16),
                        const SizedBox(width: 6),
                        Text(AppLocalizations.of(context)!
                            .channelOutputSettings),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.settings_input_component, size: 16),
                        const SizedBox(width: 6),
                        Text(AppLocalizations.of(context)!.motorTest),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.tune, size: 16),
                        const SizedBox(width: 6),
                        Text(AppLocalizations.of(context)!.escCalibration),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildServoSettings(),
                _buildMotorSettings(),
                _buildEscCalibration(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 电调校准（Tab 2）
  Widget _buildEscCalibration() {
    return EscCalibrationPanel(
      setParameterSync: _setParameterSync,
      onGoToMotorTest: () => _switchToOutputTab(1),
    );
  }

  /// 构建舵机设置内容
  Widget _buildServoSettings() {
    // 优化：使用Selector只监听参数变化（慢速更新），位置进度条使用独立的Selector（快速更新）
    // 这样参数部分（输入框、下拉框等）不会频繁刷新，只有位置进度条会高刷新
    return Selector<TelemetryProvider, _ServoSettingsState>(
      selector: (context, provider) {
        // 第一层优化：只选择舵机相关参数（SERVO 开头），用 keys.where 避免遍历 entries
        final isPx4 = provider.telemetryData.autopilotType ==
            MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;
        final servoSettingsParamNames = provider.parameters.keys
            .where((k) => isPx4
                ? Px4ParamDetect.matchesOutputKey(k)
                : k.startsWith('SERVO'))
            .toSet();
        return _ServoSettingsState(
          servoSettingsParamNames: servoSettingsParamNames, // 只保存参数名集合
          isLoading: provider.isLoadingParameters,
          isConnected: provider.isConnected,
        );
      },
      shouldRebuild: (prev, next) {
        // 参数变化时重建（使用阈值避免微小变化）
        if (prev.isLoading != next.isLoading) return true;
        if (prev.isConnected != next.isConnected) return true;
        // 第一层优化：只检查舵机参数名集合是否变化（参数名集合变化时重建，用于显示/隐藏输入框）
        if (prev.servoSettingsParamNames.length !=
            next.servoSettingsParamNames.length) return true;
        // 检查参数名集合是否变化（用于显示/隐藏参数输入框）
        if (!prev.servoSettingsParamNames
                .containsAll(next.servoSettingsParamNames) ||
            !next.servoSettingsParamNames
                .containsAll(prev.servoSettingsParamNames)) {
          return true;
        }
        // 参数值的变化由内层Selector处理（第二层优化），这里不需要检查
        return false;
      },
      builder: (context, state, child) {
        final scheme = Theme.of(context).colorScheme;
        final hasFocus = _hasAnyServoInputFocus();
        if (hasFocus && _cachedServoSettingsContent != null) {
          return _cachedServoSettingsContent!;
        }
        // 无焦点时也节流：300ms 内返回缓存，减少纯浏览时的整表重建
        if (!hasFocus &&
            _cachedServoSettingsContent != null &&
            _lastServoSettingsBuildTime != null) {
          final elapsed = DateTime.now()
              .difference(_lastServoSettingsBuildTime!)
              .inMilliseconds;
          if (elapsed < 300) {
            _servoSettingsThrottleTimer?.cancel();
            _servoSettingsThrottleTimer =
                Timer(Duration(milliseconds: 300 - elapsed), () {
              if (mounted) setState(() {});
            });
            return _cachedServoSettingsContent!;
          }
        }

        final provider = Provider.of<TelemetryProvider>(context, listen: false);

        // 从provider获取舵机参数值（用于构建UI）
        final servoSettingsParameters = <String, dynamic>{};
        for (final paramName in state.servoSettingsParamNames) {
          final paramValue = provider.parameters[paramName];
          if (paramValue != null) {
            servoSettingsParameters[paramName] = paramValue;
          }
        }

        // 检查参数是否已加载
        if (state.isLoading ||
            (provider.isDtuCloudLink &&
                state.isConnected &&
                servoSettingsParameters.isEmpty)) {
          return Center(
            child: FlightControlParameterLoadingColumn(
              loadingMessage:
                  AppLocalizations.of(context)!.refreshingParameters,
              message: AppLocalizations.of(context)!.noParametersData,
              messageColor: scheme.onSurfaceVariant,
            ),
          );
        }

        // 不再使用内层 servoOutputs Selector：每行 Position 条已有独立 Selector，仅进度条会随 servoOutputs 更新，整表不再因 servoOutputs 重建
        final content = RepaintBoundary(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: SingleChildScrollView(
              scrollDirection: Axis.vertical,
              child: _buildServoSettingsSingleColumn(
                  provider, servoSettingsParameters),
            ),
          ),
        );
        _lastServoSettingsBuildTime = DateTime.now();
        _cachedServoSettingsContent = content;
        return content;
      },
    );
  }

  /// 构建单列舵机设置
  Widget _buildServoSettingsSingleColumn(
      TelemetryProvider provider, Map<String, dynamic> parameters) {
    return Container(
      decoration: AgcSurface.inputCard(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _buildServoTableHeader(),
          Divider(
            height: 1,
            thickness: 1,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          for (int i = 0; i < 16; i++) ...[
            _buildServoTableRow(i + 1, provider, i, parameters),
            if (i < 15)
              Divider(
                height: 1,
                thickness: 1,
                color: Theme.of(context)
                    .colorScheme
                    .outlineVariant
                    .withValues(alpha: 0.6),
                indent: 6,
                endIndent: 6,
              ),
          ],
        ],
      ),
    );
  }

  /// 构建电机设置内容
  Widget _buildMotorSettings() {
    // 使用Selector优化性能，只监听需要的参数
    return Selector<TelemetryProvider, Map<String, dynamic>>(
      selector: (context, provider) {
        // 选择电机配置相关参数：AP 用 SERVO*_FUNCTION，PX4 用 COM_MOT_TEST_EN / PWM 相关
        final parameters = provider.parameters;
        final autopilot = provider.telemetryData.autopilotType;
        final relevant = <String, dynamic>{};
        if (autopilot == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
          // PX4 关键：COM_MOT_TEST_EN 及部分 PWM_* 用于检测配置变化（不全拉避免过多）
          for (final k in parameters.keys) {
            final ku = k.toString().toUpperCase();
            if (ku == 'COM_MOT_TEST_EN' ||
                ku.startsWith('PWM_MAIN') ||
                ku.startsWith('PWM_AUX') ||
                ku.startsWith('MOT_')) {
              relevant[k] = parameters[k];
            }
          }
        } else {
          for (int i = 1; i <= 16; i++) {
            final key = 'SERVO${i}_FUNCTION';
            if (parameters.containsKey(key)) {
              relevant[key] = parameters[key];
            }
          }
        }
        return relevant;
      },
      shouldRebuild: (prev, next) {
        // 检查相关参数是否变化，变化则清缓存
        if (prev.length != next.length) {
          _cachedMotorInfo = null; // 清除缓存
          return true;
        }
        for (final key in prev.keys) {
          if (prev[key] != next[key]) {
            _cachedMotorInfo = null; // 清除缓存
            return true;
          }
        }
        return false;
      },
      builder: (context, servoFunctions, child) {
        // 重新获取provider（因为selector只返回参数）
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        return fcSettingsLazyScroll(
          padding: const EdgeInsets.all(AgcSpacing.lg),
          sections: [
            FcSettingsSectionCard(
              title: AppLocalizations.of(context)!.motorTest,
              icon: Icons.settings_input_component,
              showTitle: true,
              accentColor: AgcStatus.warning,
              margin: EdgeInsets.zero,
              children: [
                FcSettingsInfoBanner(
                  message: AppLocalizations.of(context)!.motorTestScopeNote,
                  icon: Icons.info_outline,
                  accent: AgcStatus.info,
                ),
                const SizedBox(height: AgcSpacing.sm),
                if (!_safetySwitchEnabled)
                  FcSettingsInfoBanner(
                    message: AppLocalizations.of(context)!.enableMotorTest,
                    accent: AgcStatus.info,
                  ),
                if (!_safetySwitchEnabled)
                  const SizedBox(height: AgcSpacing.sm),
                Builder(
                  builder: (context) {
                    final motorInfo = _getMotorCountAndMapping(provider);
                    final motorCount = motorInfo['count'] as int;
                    final motorChannels = motorInfo['channels'] as List<int>;

                    if (motorCount == 0) {
                      return FcSettingsInfoBanner(
                        message: AppLocalizations.of(context)!
                            .noMotorConfigurationDetected,
                        icon: Icons.info_outline,
                        accent: AgcStatus.warning,
                      );
                    }
                    return FcSettingsInfoBanner(
                      message: AppLocalizations.of(context)!.motorsDetected(
                          motorCount,
                          motorChannels.map((ch) => 'SERVO$ch').join(', ')),
                      icon: Icons.check_circle_outline,
                      accent: AgcStatus.success,
                    );
                  },
                ),
                if (_buildMotorTestParameterHints(provider) != null) ...[
                  const SizedBox(height: AgcSpacing.sm),
                  _buildMotorTestParameterHints(provider)!,
                ],
                const SizedBox(height: AgcSpacing.md),
                FcSettingsSubSection(
                  accent: AgcStatus.danger,
                  title: _t(zh: '危险操作区', en: 'Danger zone'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildMotorSliders(provider),
                      const SizedBox(height: AgcSpacing.sm),
                      FcSettingsInfoBanner(
                        message:
                            AppLocalizations.of(context)!.motorTestInstructions,
                        icon: Icons.warning_amber_outlined,
                        accent: AgcStatus.danger,
                      ),
                      const SizedBox(height: AgcSpacing.sm),
                      _buildMotorControls(provider),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  /// 构建电机滑块区域
  Widget _buildMotorSliders(TelemetryProvider provider) {
    final scheme = Theme.of(context).colorScheme;
    final motorInfo = _getMotorCountAndMapping(provider);
    final motorCount = motorInfo['count'] as int;
    final motorChannels = motorInfo['channels'] as List<int>;

    // 如果没有配置电机，显示提示
    if (motorCount == 0) {
      return Opacity(
        opacity: 0.5,
        child: Container(
          padding: const EdgeInsets.all(AgcSpacing.lg),
          decoration: AgcSurface.inputCard(context),
          child: Center(
            child: Text(
              AppLocalizations.of(context)!.noMotorConfigurationDetected,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: AgcType.label,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.md,
        vertical: AgcSpacing.sm + 2,
      ),
      decoration: AgcSurface.inputCard(context),
      child: Column(
        children: [
          _buildSeqTestProgressBanner(motorInfo),
          // 优化布局：横向滚动滑块，降低高度
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // 显示配置的电机滑块
                for (int i = 0; i < motorCount; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: _buildMotorSlider(
                      label: _motorSliderLabel(motorInfo, i),
                      motorIndex: i,
                      provider: provider,
                      servoChannel: motorChannels[i],
                    ),
                  ),
                // "全部"滑块
                if (motorCount > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: _buildMotorSlider(
                      label: AppLocalizations.of(context)!.all,
                      motorIndex: -1,
                      provider: provider,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 构建单个电机滑块
  Widget _buildMotorSlider({
    required String label,
    required int motorIndex,
    required TelemetryProvider provider,
    int? servoChannel,
  }) {
    // 确保motorValues数组足够大
    while (_motorValues.length <= (motorIndex >= 0 ? motorIndex : 0)) {
      _motorValues.add(0.0);
    }

    final motorValue =
        motorIndex == -1 ? _allMotorValue : _motorValues[motorIndex];
    final scheme = Theme.of(context).colorScheme;
    final isSeqActive = _seqTestRunning &&
        motorIndex >= 0 &&
        _seqTestActiveMotorIndex == motorIndex;

    return Column(
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: isSeqActive ? AgcStatus.success : scheme.onSurface,
            fontSize: 11,
            fontWeight: isSeqActive ? FontWeight.w800 : FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: isSeqActive ? AgcStatus.success : Colors.transparent,
              width: isSeqActive ? 2 : 0,
            ),
            color: isSeqActive
                ? AgcStatus.success.withValues(alpha: 0.08)
                : Colors.transparent,
          ),
          child: SizedBox(
            height: 200,
            width: 40,
            child: RotatedBox(
              quarterTurns: 3,
              child: Slider(
                value: motorValue,
                min: 0,
                max: 100,
                divisions: 100,
                activeColor: isSeqActive ? AgcStatus.success : AgcStatus.info,
                inactiveColor: scheme.outlineVariant,
                onChanged: _safetySwitchEnabled && !_seqTestRunning
                    ? (value) {
                        // 滑块仅调整目标百分比；命令在点击「测试/按顺序测试」时发送（见下方说明文案）。
                        final motorInfo = _getMotorCountAndMapping(provider);
                        final motorCount = motorInfo['count'] as int;

                        setState(() {
                          if (motorIndex == -1) {
                            _allMotorValue = value;
                            for (int i = 0; i < motorCount; i++) {
                              while (_motorValues.length <= i) {
                                _motorValues.add(0.0);
                              }
                              _motorValues[i] = value;
                            }
                          } else {
                            while (_motorValues.length <= motorIndex) {
                              _motorValues.add(0.0);
                            }
                            _motorValues[motorIndex] = value;
                          }
                        });
                        widget.onMotorValuesChanged(motorIndex, value);
                        if (motorIndex == -1) {
                          widget.onAllMotorValueChanged(value);
                        }
                      }
                    : null,
                onChangeEnd: _safetySwitchEnabled && !_seqTestRunning
                    ? (_) {
                        _motorSliderDragging = false;
                      }
                    : null,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${motorValue.toInt()}%',
          style: TextStyle(
            color: isSeqActive
                ? AgcStatus.success
                : Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: AgcType.micro,
            fontWeight: isSeqActive ? FontWeight.w700 : FontWeight.normal,
          ),
        ),
      ],
    );
  }

  /// 构建测试控制区域（测试时长输入和测试按钮）
  Widget _buildTestControls(TelemetryProvider provider) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        // 测试时长标签
        Text(
          '${AppLocalizations.of(context)!.testDuration}（${AppLocalizations.of(context)!.seconds}）：',
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
        const SizedBox(width: 6),
        // 测试时长输入框
        SizedBox(
          width: 60,
          child: TextField(
            controller: _testDurationController,
            keyboardType: TextInputType.number,
            style: TextStyle(color: scheme.onSurface, fontSize: 11),
            decoration: InputDecoration(
              filled: true,
              fillColor: scheme.surfaceContainerHighest,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.3),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.3),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(
                  color: AgcStatus.info,
                  width: 2,
                ),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            ),
            onChanged: (value) {
              final duration = int.tryParse(value.trim());
              if (duration != null && duration > 0 && duration <= 300) {
                _testDurationSeconds = duration;
              }
            },
            onSubmitted: (value) {
              final duration = int.tryParse(value.trim());
              if (duration != null && duration > 0 && duration <= 300) {
                setState(() {
                  _testDurationSeconds = duration;
                });
              } else {
                // 恢复为默认值
                _testDurationController.text = _testDurationSeconds.toString();
                debugPrint('⚠️ [MOTOR_TEST] 测试时长必须在1-300秒之间');
                // ScaffoldMessenger.of(context).showSnackBar(...); // 已禁用弹窗
              }
            },
            onEditingComplete: () {
              // 失去焦点时也更新测试时长
              final duration =
                  int.tryParse(_testDurationController.text.trim());
              if (duration != null && duration > 0 && duration <= 300) {
                setState(() {
                  _testDurationSeconds = duration;
                });
              } else {
                // 恢复为默认值
                _testDurationController.text = _testDurationSeconds.toString();
                debugPrint('⚠️ [MOTOR_TEST] 测试时长必须在1-300秒之间');
              }
            },
          ),
        ),
        const SizedBox(width: 8),
        // 测试按钮（测试所有非零滑块的电机）
        Expanded(
          flex: 2,
          child: ElevatedButton(
            onPressed: _safetySwitchEnabled
                ? () {
                    _startMotorTest(provider);
                  }
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: _safetySwitchEnabled
                  ? AgcStatus.info
                  : AgcSpaceColors.textTertiary,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: Text(
              AppLocalizations.of(context)!.test,
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimary, fontSize: AgcType.bodySmall),
            ),
          ),
        ),
        const SizedBox(width: 8),
        // 按顺序测试按钮（参考Mission Planner的"Test all in Sequence"）
        Expanded(
          flex: 3,
          child: ElevatedButton(
            onPressed: _safetySwitchEnabled && !_seqTestRunning
                ? () {
                    unawaited(_startMotorTestInSequence(provider));
                  }
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: _safetySwitchEnabled && !_seqTestRunning
                  ? AgcStatus.success
                  : AgcSpaceColors.textTertiary,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: Text(
              AppLocalizations.of(context)!.testInSequence,
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimary, fontSize: AgcType.bodySmall),
            ),
          ),
        ),
      ],
    );
  }

  /// 构建安全开关（参考QGC实现）
  /// 现在直接控制电机测试的启用状态，不再依赖重复的启用/关闭按钮
  Widget _buildSafetySwitch() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Switch(
          value: _safetySwitchEnabled, // 安全开关直接控制启用状态
          onChanged: (value) {
            setState(() {
              // 安全开关直接控制电机测试的启用状态
              _isMotorTestEnabled = value;
              _safetySwitchEnabled = value;
              widget.onMotorTestEnabledChanged(value);

              if (!value) {
                // 关闭安全开关时，立即停止所有电机（确保立即响应）
                final provider =
                    Provider.of<TelemetryProvider>(context, listen: false);
                final motorInfo = _getMotorCountAndMapping(provider);
                final motorCount = motorInfo['count'] as int;

                // 立即停止所有电机
                _stopAllMotorsImmediate(provider);

                // 重置所有电机值
                setState(() {
                  _allMotorValue = 0.0;
                  // 确保数组足够大
                  while (_motorValues.length < motorCount) {
                    _motorValues.add(0.0);
                  }
                  for (int i = 0; i < motorCount; i++) {
                    _motorValues[i] = 0.0;
                    _motorTargetValues[i] = 0.0;
                  }
                });
                widget.onAllMotorValueChanged(0.0);
                for (int i = 0; i < motorCount; i++) {
                  widget.onMotorValuesChanged(i, 0.0);
                }
              }
            });
          },
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            _safetySwitchEnabled
                ? AppLocalizations.of(context)!.motorTestEnabled
                : AppLocalizations.of(context)!.enableMotorTest,
            style: TextStyle(
              color: _safetySwitchEnabled
                  ? AgcStatus.warning
                  : AgcSpaceColors.textTertiary,
              fontSize: 11,
            ),
          ),
        ),
      ],
    );
  }

  /// 构建电机控制按钮和状态
  Widget _buildMotorControls(TelemetryProvider provider) {
    return FcSettingsResponsiveRow(
      spacing: 12,
      children: [
        _buildSafetySwitch(),
        _buildTestControls(provider),
      ],
    );
  }

  /// 根据 SERVO*_FUNCTION 与机架类型构建电机测试槽位（按 TestOrder 排序）。
  /// 返回 count、channels、motorNumbers、testOrders、mapping、excluded 等。
  Map<String, dynamic> _getMotorCountAndMapping(TelemetryProvider provider) {
    final parameters = provider.parameters;
    final autopilot = provider.telemetryData.autopilotType;

    // PX4 路径：使用 PWM_MAIN / PWM_AUX 风格或默认 8 电机；param1 用 motor number (非 servo function)
    if (autopilot == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      // 简单启发：若存在 COM_MOT_TEST_EN 则启用；默认暴露 8 个电机槽位 (1..8)
      // 实际可用取决于 airframe / PWM_MAIN 数量；用户可尝试，命令失败则飞控拒绝。
      final hasMotTestEn = parameters.containsKey('COM_MOT_TEST_EN');
      final count = 8; // 常见 multicopter/fixedwing 主输出数
      final displayChannels = List<int>.generate(count, (i) => i + 1);
      final motorNumbers = List<int>.generate(count, (i) => i + 1);
      final testOrders = List<int>.generate(count, (i) => i + 1);
      final motorMapping = <int, int>{for (int i = 0; i < count; i++) i: i + 1};

      debugPrint(
          'ℹ️ [MOTOR_TEST] PX4 模式：提供 $count 个电机槽位 (motor 1..$count)，param1=电机号');
      _cachedMotorInfo = {
        'count': count,
        'channels': displayChannels,
        'motorNumbers': motorNumbers,
        'testOrders': testOrders,
        'mapping': motorMapping,
        'excluded': <dynamic>[],
        'expectedMotorCount': count,
        'frameClass': null,
        'frameType': null,
        'isPx4': true,
      };
      _lastMotorInfoHash = 0xC0DE + (hasMotTestEn ? 1 : 0);
      return _cachedMotorInfo!;
    }

    // 以下为 ArduPilot 原路径
    int currentHash = 0;
    for (int i = 1; i <= 16; i++) {
      final functionValue = (parameters['SERVO${i}_FUNCTION'] as num?)?.toInt();
      currentHash = (currentHash * 31 + (functionValue ?? 0)) & 0x7FFFFFFF;
    }
    final frameParams = ArduPilotMotorLayout.resolveFrameParams(parameters);
    currentHash =
        (currentHash * 31 + (frameParams.frameClass ?? 0)) & 0x7FFFFFFF;
    currentHash =
        (currentHash * 31 + (frameParams.frameType ?? 0)) & 0x7FFFFFFF;
    currentHash =
        (currentHash * 31 + (frameParams.isQuadPlane ? 1 : 0)) & 0x7FFFFFFF;

    if (_cachedMotorInfo != null && _lastMotorInfoHash == currentHash) {
      return _cachedMotorInfo!;
    }

    final built = ArduPilotMotorLayout.buildMotorTestSlots(parameters);
    final slots = built.slots;
    final excluded = built.excluded;

    final displayChannels = slots.map((s) => s.servoChannel).toList();
    final motorNumbers = slots.map((s) => s.motorNumber).toList();
    final testOrders = slots.map((s) => s.testOrder).toList();
    final motorMapping = <int, int>{};
    for (int i = 0; i < slots.length; i++) {
      motorMapping[i] = slots[i].servoChannel;
    }

    final motorCount = slots.length;

    if (excluded.isNotEmpty) {
      debugPrint(
          'ℹ️ [MOTOR_TEST] 机架 motormax=${built.expectedCount}，以下输出超出布局已排除: '
          '${excluded.map((e) => 'SERVO${e.servoChannel}=Motor${e.motorNumber}').join(', ')}');
    }
    debugPrint('ℹ️ [MOTOR_TEST] $motorCount 个可测电机 (TestOrder): '
        '${slots.map((s) => '${ArduPilotMotorLayout.testOrderLetter(s.testOrder)}→M${s.motorNumber}@S${s.servoChannel}').join(', ')}');

    _cachedMotorInfo = {
      'count': motorCount,
      'channels': displayChannels,
      'motorNumbers': motorNumbers,
      'testOrders': testOrders,
      'mapping': motorMapping,
      'excluded': excluded
          .map((e) => {'servo': e.servoChannel, 'motor': e.motorNumber})
          .toList(),
      'expectedMotorCount': built.expectedCount,
      'frameClass': frameParams.frameClass,
      'frameType': frameParams.frameType,
    };
    _lastMotorInfoHash = currentHash;

    return _cachedMotorInfo!;
  }

  /// 构建电机测试参数检查提示
  Widget? _buildMotorTestParameterHints(TelemetryProvider provider) {
    final parameters = provider.parameters;
    final telemetry = provider.telemetryData;
    final autopilotType = telemetry.autopilotType;
    final List<Widget> hints = [];

    // ArduPilot: 检查BRD_SAFETY_DEFLT参数
    if (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA) {
      final brdSafetyDflt = parameters['BRD_SAFETY_DEFLT']?.toInt();
      if (brdSafetyDflt != null && brdSafetyDflt == 1) {
        hints.add(
          Container(
            padding: const EdgeInsets.all(8),
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: AgcStatus.warning.withOpacity(0.1),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: AgcStatus.warning.withOpacity(0.3),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.warning, color: AgcStatus.warning, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppText.ui('BRD_SAFETY_DEFLT=1：安全开关默认处于安全状态。请确保物理按下安全开关，或将BRD_SAFETY_DEFLT设置为0（需重启）。'),
                    style: TextStyle(
                      color: AgcStatus.warning,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }
    // PX4: 检查COM_MOT_TEST_EN参数
    else if (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      final comMotTestEn = parameters['COM_MOT_TEST_EN']?.toInt();
      if (comMotTestEn != null && comMotTestEn == 0) {
        hints.add(
          Container(
            padding: const EdgeInsets.all(8),
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: AgcStatus.danger.withOpacity(0.1),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: AgcStatus.danger.withOpacity(0.3),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.error, color: AgcStatus.danger, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppText.ui('COM_MOT_TEST_EN=0：电机测试已被禁用。请将COM_MOT_TEST_EN设置为1以启用电机测试。'),
                    style: TextStyle(
                      color: AgcStatus.danger,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }

    final motorInfo = _getMotorCountAndMapping(provider);
    final excluded = motorInfo['excluded'] as List<dynamic>? ?? [];
    final expected = motorInfo['expectedMotorCount'] as int?;
    if (excluded.isNotEmpty && expected != null) {
      final list = excluded
          .map((e) => 'SERVO${(e as Map)['servo']}=Motor${e['motor']}')
          .join(', ');
      final frameClass = motorInfo['frameClass'] as int?;
      final isQpTri = frameClass == 7;
      final hasMotor7Excluded = excluded.any((e) => (e as Map)['motor'] == 7);
      hints.add(
        Container(
          padding: const EdgeInsets.all(8),
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: AgcStatus.warning.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: AgcStatus.warning.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.warning, color: AgcStatus.warning, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isQpTri && hasMotor7Excluded
                      ? _t(
                          zh: '${AppText.ui('垂起 Y3 仅测试三桨（Motor1/2/4）。')}${list}${AppText.ui(' 已排除；若无尾舵请将对应 SERVO 功能改为禁用或倾转等功能。')}',
                          en: 'VTOL Y3 tests 3 thrust motors (Motor1/2/4) only. Excluded: $list. Clear Motor7 on unused outputs.',
                        )
                      : _t(
                          zh: '${AppText.ui('当前机架仅支持 ')}${expected}${AppText.ui(' 个电机，以下输出无法测试：')}${list}',
                          en: 'Frame supports $expected motors only; excluded: $list',
                        ),
                  style:
                      const TextStyle(color: AgcStatus.warning, fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (hints.isEmpty) {
      return null;
    }

    return Column(
      children: hints,
    );
  }

  /// 验证电机测试参数（参考MP和QGC实现）
  /// 返回验证结果和错误信息（如果有）
  Map<String, dynamic> _validateMotorTestParameters(
      TelemetryProvider provider) {
    final parameters = provider.parameters;
    final telemetry = provider.telemetryData;
    final autopilotType = telemetry.autopilotType;

    // 检查FRAME_TYPE参数（用于确定电机数量）
    if (autopilotType != MavlinkCommandBuilder.MAV_AUTOPILOT_PX4 &&
        !parameters.containsKey('FRAME_TYPE') &&
        !parameters.containsKey('Q_FRAME_TYPE') &&
        !parameters.containsKey('FRAME')) {
      debugPrint('⚠️ [MOTOR_TEST] 缺少FRAME_TYPE参数，将根据SERVO*_FUNCTION参数确定电机数量');
      // 不阻止测试，只是警告
    }

    // 检查MOT_PWM_TYPE参数（ESC协议设置）
    final motPwmType = parameters['MOT_PWM_TYPE']?.toInt();
    if (motPwmType != null) {
      debugPrint(
          'ℹ️ [MOTOR_TEST] MOT_PWM_TYPE=$motPwmType (0=PWM, 5=DShot300, 6=DShot600等)');
    }

    // 根据固件类型检查相应的参数
    // ArduPilot (autopilotType = 3)
    if (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA) {
      // 检查BRD_SAFETY_DEFLT参数（ArduPilot安全开关默认状态）
      final brdSafetyDflt = parameters['BRD_SAFETY_DEFLT']?.toInt();
      if (brdSafetyDflt != null) {
        if (brdSafetyDflt == 1) {
          // BRD_SAFETY_DEFLT=1表示启动时处于安全状态，需要物理按下安全开关或设置为0
          debugPrint('⚠️ [MOTOR_TEST] BRD_SAFETY_DEFLT=1，安全开关默认处于安全状态。请确保：');
          debugPrint('   1. 物理按下安全开关（如果存在）');
          debugPrint('   2. 或者将BRD_SAFETY_DEFLT设置为0（需要重启）');
          // 不阻止测试，但会显示警告（因为可能已经物理按下安全开关）
        } else {
          // debugPrint('ℹ️ [MOTOR_TEST] BRD_SAFETY_DEFLT=$brdSafetyDflt，安全开关默认处于非安全状态'); // 已关闭：频繁日志
        }
      } else {
        debugPrint(
            '⚠️ [MOTOR_TEST] 未找到BRD_SAFETY_DEFLT参数，可能不是ArduPilot固件或参数未加载');
      }
    }
    // PX4 (autopilotType = 12)
    else if (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      // 检查COM_MOT_TEST_EN参数（PX4电机测试使能）
      final comMotTestEn = parameters['COM_MOT_TEST_EN']?.toInt();
      if (comMotTestEn != null) {
        if (comMotTestEn == 0) {
          // COM_MOT_TEST_EN=0表示电机测试被禁用
          debugPrint(
              '❌ [MOTOR_TEST] COM_MOT_TEST_EN=0，电机测试已被禁用。请将COM_MOT_TEST_EN设置为1以启用电机测试');
          return {
            'valid': false,
            'error': AppText.ui('电机测试已被禁用'),
            'message':
                AppText.ui('COM_MOT_TEST_EN参数为0，电机测试功能已被禁用。\n请将COM_MOT_TEST_EN设置为1以启用电机测试。'),
          };
        } else {
          debugPrint(
              'ℹ️ [MOTOR_TEST] COM_MOT_TEST_EN=$comMotTestEn，电机测试Enabled');
        }
      } else {
        debugPrint('⚠️ [MOTOR_TEST] 未找到COM_MOT_TEST_EN参数，可能不是PX4固件或参数未加载');
      }
    }
    // 其他固件类型
    else if (autopilotType != 0) {
      debugPrint(
          'ℹ️ [MOTOR_TEST] 检测到固件类型: autopilotType=$autopilotType（非ArduPilot/PX4）');
    }

    if (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA &&
        _isLikelyAirborne(provider)) {
      debugPrint('❌ [MOTOR_TEST] 飞控可能仍在空中（land_complete 未满足）');
      return {
        'valid': false,
        'error': AppText.ui('未着陆'),
        'message': _t(
          zh: AppText.ui('电机测试要求飞行器已着陆。请先降落并确认相对高度接近地面后再试。'),
          en: 'Motor test requires the vehicle to be landed. Land and confirm low altitude first.',
        ),
      };
    }

    final motorInfo = _getMotorCountAndMapping(provider);
    if ((motorInfo['count'] as int) == 0) {
      final isPx4 = provider.telemetryData.autopilotType ==
          MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;
      return {
        'valid': false,
        'error': AppText.ui('无电机'),
        'message': _t(
          zh: isPx4
              ? AppText.ui('未检测到可测试的电机输出，请确认 COM_MOT_TEST_EN=1 且机架已启动（SYS_AUTOSTART），或检查 PWM_MAIN_* 输出。')
              : AppText.ui('未检测到可测试的电机输出，请检查 SERVO*_FUNCTION 与机架类型。'),
          en: isPx4
              ? 'No testable motor outputs. Ensure COM_MOT_TEST_EN=1 and airframe started (SYS_AUTOSTART), or check PWM_MAIN_* outputs.'
              : 'No testable motor outputs; check SERVO*_FUNCTION and frame type.',
        ),
      };
    }

    return {'valid': true};
  }

  /// 检查武装状态并显示提示（可选）
  Widget? _buildArmedStatusHint(TelemetryProvider provider) {
    // 已取消显示飞控未解锁提示
    return null;
  }

  /// 发送单个电机测试命令
  /// [motorIndex] 电机索引（0开始，对应Motor1-Motor8）
  /// [percent] 电机百分比值（0-100）
  /// [servoChannel] SERVO通道号（1-16），如果为null则从mapping中查找
  /// [immediate] 是否立即发送（不检查防抖）
  /// [shortTimeout] 是否使用短timeout（0.1秒）实现丝滑效果
  Future<void> _sendMotorCommand(
      TelemetryProvider provider, int motorIndex, double percent,
      {int? servoChannel,
      bool immediate = false,
      bool shortTimeout = false}) async {
    if (!_safetySwitchEnabled) {
      debugPrint('❌ [MOTOR_TEST] 安全开关未启用');
      return;
    }

    final validation = _validateMotorTestParameters(provider);
    if (!validation['valid']) {
      final msg = validation['message'] ?? validation['error'] ?? AppText.ui('参数验证失败');
      debugPrint('❌ [MOTOR_TEST] 参数验证失败: $msg');
      if (immediate && mounted) {
        _showMotorTestSnack(msg, backgroundColor: AgcStatus.danger);
      }
      return;
    }

    final connectionService = ConnectionService();
    if (!connectionService.isConnected) {
      debugPrint('❌ [MOTOR_TEST] 未连接，无法发送命令');
      return;
    }

    // 检查飞控状态（ArduPilot要求电机测试时飞控必须处于DISARMED状态）
    // ARMED = 解锁（电机可以转动，准备飞行）
    // DISARMED = 上锁（电机被禁用，安全状态）
    // 注意：停止电机（percent=0）可以在任何状态下执行
    final telemetry = provider.telemetryData;
    final isArmed = telemetry.isArmed;
    final autopilotType = telemetry.autopilotType;
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    debugPrint(
        '🔍 [MOTOR_TEST] 飞控状态检查: isArmed=$isArmed (true=已解锁/ARMED, false=已上锁/DISARMED), autopilotType=$autopilotType, percent=$percent');

    // 对于ArduPilot，电机测试要求飞控必须处于DISARMED状态（上锁状态，电机被禁用）
    // 参考：ArduPilot源码 motor_test.cpp: "Must be disarmed for motor test"
    // 注意：只有启动电机（percent > 0）时才需要检查，停止电机（percent=0）可以在任何状态下执行
    // 如果飞控处于ARMED状态（已解锁），需要先DISARM（上锁）才能进行电机测试
    if (isArmed &&
        (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA ||
            autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) &&
        percent > 0) {
      debugPrint(
          '⚠️ [MOTOR_TEST] 飞控已解锁（ARMED），电机测试需要已上锁状态（DISARMED），尝试自动上锁...');

      // 尝试解锁（disarm）
      final disarmResult = await MavlinkCommandBuilder.sendDisarmCommand(
        connectionService,
        targetSystem,
        targetComponent,
      );

      if (disarmResult) {
        debugPrint('✅ [MOTOR_TEST] DISARM命令已发送，等待飞控响应...');
        // 等待上锁完成（最多等待3秒，每100ms检查一次）
        bool disarmed = false;
        for (int i = 0; i < 30; i++) {
          await Future.delayed(const Duration(milliseconds: 100));
          final currentTelemetry = provider.telemetryData;
          if (!currentTelemetry.isArmed) {
            debugPrint(
                '✅ [MOTOR_TEST] 飞控已上锁（DISARMED），等待时间=${i * 100}ms，可以继续发送电机测试命令');
            disarmed = true;
            break;
          }
          // 每500ms打印一次状态
          if (i % 5 == 4) {
            debugPrint(
                '⏳ [MOTOR_TEST] 等待飞控上锁中... 已等待${(i + 1) * 100}ms，当前状态: isArmed=${currentTelemetry.isArmed}');
          }
        }

        // 再次检查上锁状态
        final finalTelemetry = provider.telemetryData;
        if (!disarmed && finalTelemetry.isArmed) {
          debugPrint('⚠️ [MOTOR_TEST] DISARM命令已发送并接受，但飞控仍处于解锁状态（ARMED）');
          _showMotorTestSnack(_t(
            zh: AppText.ui('飞控仍处于解锁状态，无法电机测试。请手动上锁后再试。'),
            en: 'Vehicle still armed; disarm before motor test.',
          ));
          return;
        }
      } else {
        debugPrint('❌ [MOTOR_TEST] DISARM命令发送失败，无法进行电机测试');
        _showMotorTestSnack(_t(
          zh: AppText.ui('发送上锁命令失败，无法进行电机测试'),
          en: 'Failed to send disarm command; motor test aborted',
        ));
        return;
      }
    }

    // 最终状态检查：确保在发送电机测试命令前，飞控处于DISARMED状态（已上锁，电机被禁用）
    // 这是安全措施，确保电机测试不会在ARMED状态下意外启动
    if (percent > 0) {
      final finalCheckTelemetry = provider.telemetryData;
      final finalIsArmed = finalCheckTelemetry.isArmed;
      final finalAutopilotType = finalCheckTelemetry.autopilotType;

      // 对于ArduPilot，如果仍然是ARMED状态，拒绝发送电机测试命令
      if (finalIsArmed &&
          finalAutopilotType ==
              MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA) {
        debugPrint('❌ [MOTOR_TEST] 最终检查failed: 飞控仍处于解锁状态（ARMED），电机测试被拒绝');
        _showMotorTestSnack(_t(
          zh: AppText.ui('飞控仍处于解锁状态，电机测试被拒绝'),
          en: 'Motor test rejected: vehicle is still armed',
        ));
        return;
      } else {
        debugPrint('✅ [MOTOR_TEST] 最终状态检查通过：飞控处于已上锁状态（DISARMED），可以发送电机测试命令');
      }
    }

    // 获取电机配置信息
    final motorInfo = _getMotorCountAndMapping(provider);
    final motorCount = motorInfo['count'] as int;
    final motorMapping = motorInfo['mapping'] as Map<int, int>;

    // 验证电机索引
    if (motorIndex < 0 || motorIndex >= motorCount) {
      debugPrint('❌ [MOTOR_TEST] 电机索引无效: $motorIndex (必须是0-${motorCount - 1})');
      return;
    }

    // 获取SERVO通道号（如果未提供，则从mapping中查找）
    final actualServoChannel = servoChannel ?? motorMapping[motorIndex];
    if (actualServoChannel == null) {
      debugPrint('❌ [MOTOR_TEST] 无法确定电机$motorIndex对应的SERVO通道号');
      return;
    }

    // 防抖机制：如果值没有变化且距离上次发送时间小于200ms，跳过
    if (!immediate) {
      final lastTime = _lastCommandTime[motorIndex];
      final lastValue = _motorTargetValues[motorIndex];
      if (lastTime != null && lastValue == percent) {
        final timeSinceLast = DateTime.now().difference(lastTime);
        if (timeSinceLast < const Duration(milliseconds: 200)) {
          return; // 跳过重复发送
        }
      }
    }

    // 获取参数（需要在计算motorNumber之前获取）
    final parameters = provider.parameters;

    // 检查是否是Throttle通道（FUNCTION=70）
    // Throttle不是电机，需要使用MAV_CMD_DO_SET_SERVO命令而不是MAV_CMD_DO_MOTOR_TEST
    final servoChannelNumber = actualServoChannel;
    final functionValue =
        parameters['SERVO${servoChannelNumber}_FUNCTION']?.toInt();
    bool isThrottle = functionValue == 70;
    if (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      isThrottle = false;
    }

    if (isThrottle) {
      // Throttle通道：使用MAV_CMD_DO_SET_SERVO命令
      // 将百分比转换为PWM值：PWM = 1000 + (percent * 10)
      // 例如：0% = 1000, 50% = 1500, 100% = 2000
      final pwmValue = 1000 + (percent.toInt() * 10);
      final result = await MavlinkCommandBuilder.sendSetServoCommand(
        connectionService,
        targetSystem,
        targetComponent,
        servoChannelNumber,
        pwmValue,
      );

      if (result) {
        debugPrint(
            '✅ [THROTTLE_TEST] Throttle测试命令已发送: SERVO$servoChannelNumber, ${percent.toInt()}% (PWM=$pwmValue)');
      } else {
        debugPrint('❌ [THROTTLE_TEST] Throttle测试命令发送失败');
      }

      // 记录发送时间和目标值
      _lastCommandTime[motorIndex] = DateTime.now();
      _motorTargetValues[motorIndex] = percent;
      return;
    }

    // ArduPilot Copter/Plane：param1=TestOrder（Mission Planner）；ArduSub/PX4：BOARD + 通道或电机号。
    final percentInt = percent.toInt();
    final cmdTarget = _motorTestCommandTarget(provider, motorInfo, motorIndex);
    final modeLabel =
        cmdTarget.testOrderMode == MavlinkCommandBuilder.MOTOR_TEST_ORDER_BOARD
            ? 'BOARD'
            : 'DEFAULT/TestOrder';
    debugPrint('📤 [MOTOR_TEST] 索引=$motorIndex SERVO$actualServoChannel '
        '→ param1=${cmdTarget.param1} ($modeLabel)');
    final timeoutSecs = shortTimeout
        ? 1
        : (immediate ? _testDurationSeconds : _testDurationSeconds);

    // 检查参数设置（如果百分比太低，可能无法启动电机）
    final motSpinArm = parameters['MOT_SPIN_ARM']?.toDouble();
    if (motSpinArm != null) {
      final motSpinArmPercent = (motSpinArm * 100).toInt();
      if (percentInt > 0 && percentInt < motSpinArmPercent) {
        debugPrint(
            '⚠️ [MOTOR_TEST] 百分比($percentInt%)低于MOT_SPIN_ARM($motSpinArmPercent%)，电机可能无法启动');
        debugPrint('💡 [MOTOR_TEST] 建议：将百分比提高到至少${motSpinArmPercent}%才能启动电机');
        // 显示用户提示（只在用户直接操作时显示，避免持续发送定时器使用旧值触发警告）
        if (mounted && immediate) {
          final l10n = AppLocalizations.of(context)!;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.motorTestPercentBelowSpinArmWarning(
                  percentInt, motSpinArmPercent)),
              duration: const Duration(seconds: 3),
              backgroundColor: AgcStatus.warning,
            ),
          );
        }
      } else {
        debugPrint(
            '✅ [MOTOR_TEST] 百分比($percentInt%)高于MOT_SPIN_ARM($motSpinArmPercent%)，应该可以启动电机');
      }
    } else {
      debugPrint('ℹ️ [MOTOR_TEST] 未找到MOT_SPIN_ARM参数，无法验证百分比是否足够');
      // 即使没有MOT_SPIN_ARM参数，如果百分比太低，也应该警告用户
      // 大多数电机需要至少15-20%才能可靠启动，12%可能太低
      // 但只在用户直接操作时（immediate=true）显示警告，避免持续发送定时器使用旧值触发警告
      if (percentInt > 0 && percentInt < 15 && immediate) {
        debugPrint(
            '⚠️ [MOTOR_TEST] 百分比($percentInt%)可能太低，大多数电机需要至少15-20%才能可靠启动');
        debugPrint('💡 [MOTOR_TEST] 建议：尝试将百分比提高到至少15-20%');
        debugPrint('💡 [MOTOR_TEST] 如果电机仍然不转，请检查：');
        debugPrint('   1. 安全开关状态（BRD_SAFETY_DEFLT参数或物理开关）');
        debugPrint('   2. STATUSTEXT消息中是否有错误提示');
        debugPrint('   3. 电机和ESC连接是否正常');
        // 已取消显示百分比太低的警告弹窗
      } else if (percentInt >= 15 && percentInt < 20 && immediate) {
        debugPrint(
            'ℹ️ [MOTOR_TEST] 百分比($percentInt%)在可接受范围内，但如果电机不转，建议提高到20-30%');
      }
    }

    provider.markCommandSent(209);
    _enqueueMotorTestAckExpectation(percentInt);

    final result = await MavlinkCommandBuilder.sendMotorTestCommand(
      connectionService,
      targetSystem,
      targetComponent,
      cmdTarget.param1,
      percentInt,
      timeoutSecs,
      testOrderMode: cmdTarget.testOrderMode,
    );

    _lastCommandTime[motorIndex] = DateTime.now();
    _motorTargetValues[motorIndex] = percent;

    if (!result) {
      debugPrint('❌ [MOTOR_TEST] 电机测试命令发送失败 (param1=${cmdTarget.param1})');
    } else {
      debugPrint(
          '✅ [MOTOR_TEST] 已发送: param1=${cmdTarget.param1}, ${percentInt}%, timeout=${timeoutSecs}s');
    }
  }

  Future<bool> _sendMotorTestRaw(
    TelemetryProvider provider,
    Map<String, dynamic> motorInfo,
    int motorIndex,
    int percent,
    int timeoutSecs, {
    int motorCount = 0,
  }) async {
    final connectionService = ConnectionService();
    if (!connectionService.isConnected) return false;
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final cmdTarget = _motorTestCommandTarget(provider, motorInfo, motorIndex);
    provider.markCommandSent(209);
    _enqueueMotorTestAckExpectation(percent);
    return MavlinkCommandBuilder.sendMotorTestCommand(
      connectionService,
      fcT.$1,
      fcT.$2,
      cmdTarget.param1,
      percent,
      timeoutSecs,
      testOrderMode: cmdTarget.testOrderMode,
      motorCount: motorCount,
    );
  }

  /// 开始电机测试（根据滑块值>0的电机发送命令）
  /// 这是点击"测试"按钮时调用的方法
  Future<void> _startMotorTest(TelemetryProvider provider) async {
    if (!_safetySwitchEnabled) {
      debugPrint('❌ [MOTOR_TEST] 安全开关未启用');
      // ScaffoldMessenger.of(context).showSnackBar(...); // 已禁用弹窗
      return;
    }

    // 参数验证
    final validation = _validateMotorTestParameters(provider);
    if (!validation['valid']) {
      final errorMsg =
          validation['message'] ?? validation['error'] ?? AppText.ui('电机测试参数验证失败');
      debugPrint('❌ [MOTOR_TEST] 参数验证失败: $errorMsg');
      // ScaffoldMessenger.of(context).showSnackBar(...); // 已禁用弹窗
      return;
    }

    // 获取电机配置信息
    final motorInfo = _getMotorCountAndMapping(provider);
    final motorCount = motorInfo['count'] as int;
    final motorChannels = motorInfo['channels'] as List<int>;

    // 找出所有滑块值>0的电机，并发送命令
    int testCount = 0;
    for (int i = 0; i < motorCount; i++) {
      // 确保数组足够大
      while (_motorValues.length <= i) {
        _motorValues.add(0.0);
      }
      final percent = _motorValues[i];
      if (percent > 0) {
        // 更新目标值
        _motorTargetValues[i] = percent;
        // 发送电机测试命令
        await _sendMotorCommand(provider, i, percent,
            servoChannel: motorChannels[i], immediate: true);
        testCount++;
      }
    }

    if (testCount == 0) {
      _showMotorTestSnack(_t(
        zh: AppText.ui('请至少将一个电机滑块拖到大于 0'),
        en: 'Move at least one motor slider above 0',
      ));
    }
  }

  /// 按顺序测试所有电机（Mission Planner: testMotor(1, speed, time, motormax)）
  Future<void> _startMotorTestInSequence(TelemetryProvider provider) async {
    if (!_safetySwitchEnabled || _seqTestRunning) {
      debugPrint('❌ [MOTOR_TEST_SEQ] 安全开关未启用或顺序测试进行中');
      return;
    }

    final validation = _validateMotorTestParameters(provider);
    if (!validation['valid']) {
      final errorMsg =
          validation['message'] ?? validation['error'] ?? AppText.ui('电机测试参数验证失败');
      debugPrint('❌ [MOTOR_TEST_SEQ] 参数验证失败: $errorMsg');
      _showMotorTestSnack(errorMsg, backgroundColor: Colors.red.shade700);
      return;
    }

    final motorInfo = _getMotorCountAndMapping(provider);
    final motorCount = motorInfo['count'] as int;
    if (motorCount == 0) return;

    final percentInt =
        (_allMotorValue > 0 ? _allMotorValue : 10.0).toInt().clamp(0, 100);

    if (!ConnectionService().isConnected) return;

    _seqTestProgressTimer?.cancel();
    if (mounted) {
      setState(() {
        _seqTestRunning = true;
        _seqTestActiveMotorIndex = 0;
        _seqTestSuppressedAckFailures = 0;
        _motorTestAckPercentQueue.clear();
      });
    }

    void finishSeq({required bool ok}) {
      if (!mounted) return;
      final suppressed = _seqTestSuppressedAckFailures;
      setState(() {
        _clearSeqTestProgress();
        _motorTestAckPercentQueue.clear();
      });
      debugPrint(
        ok
            ? '✅ [MOTOR_TEST_SEQ] 顺序测试完成: $motorCount 路, 每路 ${_testDurationSeconds}s, $percentInt%'
            : '❌ [MOTOR_TEST_SEQ] 顺序测试未全部成功',
      );
      if (suppressed > 0) {
        debugPrint(
          'ℹ️ [MOTOR_TEST_SEQ] 顺序测试期间忽略 $suppressed 条延迟/重叠 ACK（电机可能仍正常转动）',
        );
      }
      if (ok) {
        _showMotorTestSnack(
          _t(
            zh: '${AppText.ui('顺序测试已完成（')}${motorCount}${AppText.ui(' 路，每路 ')}${_testDurationSeconds}${'s）'}',
            en: 'Sequential motor test finished ($motorCount motors, ${_testDurationSeconds}s each)',
          ),
          backgroundColor: AgcStatus.success,
        );
      } else {
        _showMotorTestSnack(
          _t(
            zh: AppText.ui('顺序测试未全部成功，请查看 STATUSTEXT 或重试'),
            en: 'Sequential motor test did not complete; check STATUSTEXT or retry',
          ),
          backgroundColor: Colors.red.shade700,
        );
      }
    }

    // 逐路发送 DO_MOTOR_TEST（motorCount=0），param4=测试时长为「每路」秒数。
    // ArduPilot 每路实际约为 timeout + 0.5×timeout 间隔，需留足间隔再发下一路。
    try {
      final durationSec = _testDurationSeconds.clamp(1, 300);
      final interMotorDelayMs = (durationSec * 1500 + 500).clamp(1500, 120000);
      var allOk = true;
      for (int i = 0; i < motorCount; i++) {
        if (!mounted || !_seqTestRunning) break;
        setState(() => _seqTestActiveMotorIndex = i);

        // 清掉上一路延迟 ACK，避免与当前路 percent 错位触发误报。
        _motorTestAckPercentQueue.clear();

        final ok = await _sendMotorTestRaw(
          provider,
          motorInfo,
          i,
          percentInt,
          durationSec,
        );
        allOk = allOk && ok;

        await Future.delayed(Duration(milliseconds: interMotorDelayMs));
      }
      finishSeq(ok: allOk);
    } catch (e, st) {
      debugPrint('❌ [MOTOR_TEST_SEQ] 异常: $e\n$st');
      if (mounted) {
        setState(() {
          _clearSeqTestProgress();
        });
      }
    }
  }

  /// 向所有电机发送测试命令
  /// [percent] 电机百分比值（0-100）
  Future<void> _sendAllMotorCommands(
      TelemetryProvider provider, double percent) async {
    if (!_safetySwitchEnabled) {
      debugPrint('❌ [MOTOR_TEST] 安全开关未启用');
      return;
    }

    // 参数验证
    final validation = _validateMotorTestParameters(provider);
    if (!validation['valid']) {
      debugPrint('❌ [MOTOR_TEST] 参数验证失败: ${validation['error']}');
      return;
    }

    // 获取电机配置信息
    final motorInfo = _getMotorCountAndMapping(provider);
    final motorCount = motorInfo['count'] as int;
    final motorChannels = motorInfo['channels'] as List<int>;
    final parameters = provider.parameters;

    // 向所有配置的电机发送相同的百分比值
    // 注意：排除Throttle通道（FUNCTION=70），因为Throttle不是电机，不应该包含在"全部"电机测试中
    int sentCount = 0;
    for (int i = 0; i < motorCount; i++) {
      final servoChannel = motorChannels[i];
      final functionValue =
          parameters['SERVO${servoChannel}_FUNCTION']?.toInt();
      bool isThrottle = functionValue == 70;
      final autoTp = provider.telemetryData.autopilotType;
      if (autoTp == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
        isThrottle = false;
      }

      // 跳过Throttle通道（FUNCTION=70），因为Throttle不是电机
      if (!isThrottle) {
        await _sendMotorCommand(provider, i, percent,
            servoChannel: servoChannel, immediate: true);
        sentCount++;
      }
    }
    debugPrint('✅ [MOTOR_TEST] 已发送全部电机命令（$sentCount个电机，排除Throttle）');
  }

  /// 停止所有电机（发送percent=0的命令）
  Future<void> _stopAllMotors(TelemetryProvider provider) async {
    if (!ConnectionService().isConnected) return;

    final motorInfo = _getMotorCountAndMapping(provider);
    final motorCount = motorInfo['count'] as int;

    for (int i = 0; i < motorCount; i++) {
      await _sendMotorTestRaw(provider, motorInfo, i, 0, 0);
      _motorTargetValues[i] = 0.0;
      _lastCommandTime.remove(i);
    }
    debugPrint('✅ [MOTOR_TEST] 已停止所有电机');
  }

  /// 立即停止所有电机（用于关闭测试时，确保立即响应）
  Future<void> _stopAllMotorsImmediate(TelemetryProvider provider) async {
    for (var timer in _debounceTimers.values) {
      timer?.cancel();
    }
    _debounceTimers.clear();

    if (!ConnectionService().isConnected) return;

    final motorInfo = _getMotorCountAndMapping(provider);
    final motorCount = motorInfo['count'] as int;

    final futures = <Future>[];
    for (int i = 0; i < motorCount; i++) {
      futures.add(_sendMotorTestRaw(provider, motorInfo, i, 0, 0));
      _motorTargetValues[i] = 0.0;
      _lastCommandTime.remove(i);
    }

    if (futures.isNotEmpty) {
      await Future.wait(futures);
      debugPrint('✅ [MOTOR_TEST] 已立即停止 ${futures.length} 个电机');
    }
  }

  /// 使用短timeout发送单个电机命令（实现丝滑效果）
  Future<void> _sendMotorCommandWithShortTimeout(
    TelemetryProvider provider,
    int motorIndex,
    double percent, {
    int? servoChannel,
  }) async {
    // 使用很短的timeout（0.1秒），这样可以快速响应新的拖动操作
    await _sendMotorCommand(provider, motorIndex, percent,
        servoChannel: servoChannel, immediate: true, shortTimeout: true);
  }

  /// 使用短timeout发送所有电机命令（实现丝滑效果）
  /// 参考Mission Planner的"Test all motors"实现：循环从TestOrder=1到motormax，对每个TestOrder发送独立命令
  Future<void> _sendAllMotorCommandsWithShortTimeout(
    TelemetryProvider provider,
    double percent,
  ) async {
    if (!_safetySwitchEnabled) return;

    final motorInfo = _getMotorCountAndMapping(provider);
    final motorCount = motorInfo['count'] as int;
    if (motorCount == 0) return;

    final futures = <Future>[];
    for (int i = 0; i < motorCount; i++) {
      futures.add(_sendMotorCommand(provider, i, percent,
          servoChannel: (motorInfo['channels'] as List<int>)[i],
          immediate: true,
          shortTimeout: true));
    }
    await Future.wait(futures);
  }

  /// 构建舵机表格表头
  Widget _buildServoTableHeader() {
    return Builder(
      builder: (context) {
        final localizations = AppLocalizations.of(context)!;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          decoration: BoxDecoration(
            color: AgcStatus.info.withValues(alpha: 0.10),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(AgcRadius.md),
              topRight: Radius.circular(AgcRadius.md),
            ),
          ),
          child: Row(
            children: [
              Flexible(flex: 1, child: _buildHeaderText('#', Icons.numbers)),
              Flexible(
                  flex: 2,
                  child: _buildHeaderText(
                      localizations.position('', ''), Icons.speed)),
              Flexible(
                  flex: 1,
                  child: _buildHeaderText(
                      localizations.reverse, Icons.swap_horiz)),
              Flexible(
                  flex: 3,
                  child: _buildHeaderText(
                      localizations.function, Icons.functions)),
              Flexible(
                  flex: 2,
                  child: _buildHeaderText(
                      localizations.min, Icons.arrow_downward)),
              Flexible(
                  flex: 2,
                  child: _buildHeaderText(
                      localizations.center, Icons.center_focus_strong)),
              Flexible(
                  flex: 2,
                  child:
                      _buildHeaderText(localizations.max, Icons.arrow_upward)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeaderText(String text, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 10, color: AgcStatus.info.withOpacity(0.8)),
        const SizedBox(width: 2),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 9,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  /// 构建舵机表格行
  Widget _buildServoTableRow(
      int servoNum, TelemetryProvider provider, int index,
      [Map<String, dynamic>? cachedParameters]) {
    // 使用传入的参数或从provider读取（兼容性，慢速更新）
    final parameters = cachedParameters ?? provider.parameters;

    // 获取MIN、MAX、TRIM值（从参数读取，慢速更新）
    final minValue =
        (parameters['SERVO${servoNum}_MIN'] as num?)?.toInt() ?? 1000;
    final maxValue =
        (parameters['SERVO${servoNum}_MAX'] as num?)?.toInt() ?? 2000;
    final trimValue =
        (parameters['SERVO${servoNum}_TRIM'] as num?)?.toInt() ?? 1500;

    // 获取REVERSED参数
    final revValue =
        (parameters['SERVO${servoNum}_REVERSED'] as num?)?.toInt() ?? 0;
    final isReversed = revValue == 1;

    // 获取功能
    final functionValue =
        (parameters['SERVO${servoNum}_FUNCTION'] as num?)?.toInt() ?? 0;
    final functionLabel = _getRcChannelFunctionLabel(functionValue, provider);

    // 交替行背景色
    final isEven = index % 2 == 0;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: isEven
            ? scheme.surfaceContainerHighest
                .withValues(alpha: isDark ? 0.2 : 0.08)
            : Colors.transparent,
      ),
      child: Row(
        children: [
          // #列
          Flexible(
            flex: 1,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: AgcStatus.info.withOpacity(0.2),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AgcStatus.info.withOpacity(0.4),
                  width: 1,
                ),
              ),
              child: Center(
                child: Text(
                  '$servoNum',
                  style: TextStyle(
                    color: AgcStatus.info.withOpacity(0.9),
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
          // Position列 - 使用快速更新的Selector只刷新进度条
          Flexible(
            flex: 2,
            child: _buildPositionIndicatorWithFastUpdate(
                servoNum, minValue, maxValue),
          ),
          // 合并为单行 Selector：只监听本行 5 个参数，减少 82→18 个 Selector 的调用次数
          Flexible(
            flex: 10,
            child: Selector<TelemetryProvider, _ServoRowData>(
              key: ValueKey('servo_row_$servoNum'),
              selector: (context, provider) {
                final p = provider.parameters;
                return _ServoRowData(
                  reversed: p['SERVO${servoNum}_REVERSED']?.toInt(),
                  function: p['SERVO${servoNum}_FUNCTION']?.toInt(),
                  min: p['SERVO${servoNum}_MIN']?.toInt(),
                  trim: p['SERVO${servoNum}_TRIM']?.toInt(),
                  max: p['SERVO${servoNum}_MAX']?.toInt(),
                );
              },
              shouldRebuild: (prev, next) {
                if (prev.reversed != next.reversed ||
                    prev.function != next.function) return true;
                if (widget.servoInputFocusNodes['SERVO${servoNum}_MIN']
                            ?.hasFocus !=
                        true &&
                    prev.min != next.min) return true;
                if (widget.servoInputFocusNodes['SERVO${servoNum}_TRIM']
                            ?.hasFocus !=
                        true &&
                    prev.trim != next.trim) return true;
                if (widget.servoInputFocusNodes['SERVO${servoNum}_MAX']
                            ?.hasFocus !=
                        true &&
                    prev.max != next.max) return true;
                return false;
              },
              builder: (context, data, child) {
                final effectiveReversed = (data.reversed ?? revValue) == 1;
                final effectiveFunction = data.function ?? functionValue;
                final effectiveMin = data.min ?? minValue;
                final effectiveTrim = data.trim ?? trimValue;
                final effectiveMax = data.max ?? maxValue;
                final provider =
                    Provider.of<TelemetryProvider>(context, listen: false);
                return Row(
                  children: [
                    Flexible(
                      flex: 1,
                      child: Center(
                        child: Container(
                          decoration: BoxDecoration(
                            color: effectiveReversed
                                ? AgcStatus.warning.withOpacity(0.2)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(AgcRadius.xs),
                            border: Border.all(
                              color: effectiveReversed
                                  ? AgcStatus.warning.withOpacity(0.5)
                                  : scheme.outlineVariant
                                      .withValues(alpha: 0.3),
                              width: 1,
                            ),
                          ),
                          child: Checkbox(
                            value: effectiveReversed,
                            onChanged: (value) async {
                              final newRevValue = value == true ? 1.0 : 0.0;
                              await _setParameterSync(
                                  'SERVO${servoNum}_REVERSED', newRevValue);
                            },
                            activeColor: AgcStatus.warning,
                            checkColor: Theme.of(context).colorScheme.onPrimary,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                    ),
                    Flexible(
                      flex: 3,
                      child: _buildServoFunctionDropdown(
                          servoNum,
                          _getRcChannelFunctionLabel(
                              effectiveFunction, provider),
                          provider),
                    ),
                    Flexible(
                        flex: 2,
                        child: _buildServoPwmInput(
                            servoNum, 'MIN', effectiveMin, provider)),
                    Flexible(
                        flex: 2,
                        child: _buildServoPwmInput(
                            servoNum, 'TRIM', effectiveTrim, provider)),
                    Flexible(
                        flex: 2,
                        child: _buildServoPwmInput(
                            servoNum, 'MAX', effectiveMax, provider)),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// 构建Position指示器（带快速更新，只刷新进度条）
  /// 性能优化：每行一个 Selector 只监听 servoOutputs[servoNum-1]，变化时仅重建该进度条，不触发整表重建
  Widget _buildPositionIndicatorWithFastUpdate(
      int servoNum, int minValue, int maxValue) {
    return RepaintBoundary(
      child: Selector<TelemetryProvider, int>(
        key: ValueKey('servo_pos_$servoNum'),
        selector: (context, p) {
          final outputs = p.telemetryData.servoOutputs;
          return servoNum <= outputs.length ? outputs[servoNum - 1] : 0;
        },
        // 油门输出常受 slew rate 限制，每帧可能只变化 1-5 PWM；不能按单帧差值过滤，
        // 否则 Selector 会更新已选值却不重绘，界面可能永久停在解锁前的最小值。
        shouldRebuild: shouldRebuildServoOutputPwm,
        builder: (context, currentPwm, child) =>
            _buildPositionIndicator(currentPwm, minValue, maxValue),
      ),
    );
  }

  /// 构建Position指示器
  /// 优化：移除LayoutBuilder，使用FractionallySizedBox；简化装饰效果，减少渲染负担
  Widget _buildPositionIndicator(int currentPwm, int minValue, int maxValue) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final range = maxValue - minValue;
    final position =
        range > 0 ? ((currentPwm - minValue) / range).clamp(0.0, 1.0) : 0.0;

    // 缓存颜色计算，避免重复计算
    final Color barColor = position < 0.3
        ? AgcStatus.success
        : (position < 0.7 ? AgcStatus.warning : AgcStatus.danger);

    // 静态装饰常量（与下拉框/输入框高度一致，便于阅读）
    const double indicatorHeight = 30.0;
    const double borderRadius = 4.0;

    return Container(
      height: indicatorHeight,
      decoration: AgcSurface.inputCard(context),
      child: Stack(
        children: [
          // 渐变指示条（使用FractionallySizedBox替代LayoutBuilder + Positioned）
          if (position > 0)
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: position,
              child: Container(
                decoration: BoxDecoration(
                  // 简化渐变，使用单一颜色提高性能
                  color: barColor.withOpacity(0.7),
                  borderRadius: BorderRadius.circular(borderRadius),
                  // 移除阴影，减少渲染负担
                ),
              ),
            ),
          // PWM值文本（与下拉框/输入框字体一致，便于阅读）
          Center(
            child: Text(
              '$currentPwm',
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.bold,
                shadows: isDark
                    ? const [
                        Shadow(
                          color: Color(
                              0x80000000), // Colors.black.withOpacity(0.5) 的常量值
                          blurRadius: 2,
                          offset: Offset(0, 1),
                        ),
                      ]
                    : const [],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建功能下拉框（高度与字体放大约 1.5 倍便于阅读）
  Widget _buildServoFunctionDropdown(
      int servoNum, String currentLabel, TelemetryProvider provider) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showRcChannelFunctionSelector(servoNum, provider),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: AgcSurface.inputCard(context),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  currentLabel,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.arrow_drop_down,
                color: AgcStatus.info.withOpacity(0.8),
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const int _servoPwmMin = 800;
  static const int _servoPwmMax = 2200;

  int? _parseServoPwmInput(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final asInt = int.tryParse(trimmed);
    if (asInt != null) return asInt;
    return double.tryParse(trimmed)?.round();
  }

  bool _isValidServoPwm(int value) =>
      value >= _servoPwmMin && value <= _servoPwmMax;

  Future<void> _commitServoPwmInput(
    String paramName,
    TextEditingController controller,
  ) async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final fallbackValue = provider.parameters[paramName]?.toInt();
    final intValue = _parseServoPwmInput(controller.text);

    if (intValue == null || !_isValidServoPwm(intValue)) {
      final currentValue =
          fallbackValue ?? _lastKnownServoPwmValues[paramName] ?? _servoPwmMin;
      final text = currentValue.toString();
      if (controller.text != text) {
        controller.text = text;
      }
      return;
    }

    final ok = await _setParameterSync(paramName, intValue.toDouble());
    if (ok) {
      _lastKnownServoPwmValues[paramName] = intValue;
      return;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_t(
          zh: '${AppText.ui('参数 ')}${paramName}${AppText.ui(' 写入失败，请检查连接后重试')}',
          en: 'Failed to write $paramName; check connection and retry',
        )),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// 构建PWM输入框
  Widget _buildServoPwmInput(
      int servoNum, String type, int value, TelemetryProvider provider) {
    final paramName = 'SERVO${servoNum}_$type';

    // 获取或创建控制器
    if (!widget.servoInputControllers.containsKey(paramName)) {
      widget.servoInputControllers[paramName] = TextEditingController(
        text: value.toString(),
      );
      _lastKnownServoPwmValues[paramName] = value;
    }

    // 获取或创建焦点节点
    if (!widget.servoInputFocusNodes.containsKey(paramName)) {
      widget.servoInputFocusNodes[paramName] = FocusNode();
    }

    final controller = widget.servoInputControllers[paramName]!;
    final focusNode = widget.servoInputFocusNodes[paramName]!;

    // 非聚焦且飞控侧数值变化时同步显示；聚焦中不覆盖，避免编辑被冲掉
    if (!focusNode.hasFocus && _lastKnownServoPwmValues[paramName] != value) {
      _lastKnownServoPwmValues[paramName] = value;
      final text = value.toString();
      if (controller.text != text) {
        controller.text = text;
      }
    }

    // 在 build 之后添加监听器，避免 Android 上在 build 阶段添加 FocusNode 监听导致点击输入框崩溃/键盘不弹出
    if (!_servoFocusListenersAdded.contains(paramName)) {
      _servoFocusListenersAdded.add(paramName);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        focusNode.addListener(() {
          if (focusNode.hasFocus) {
            SettingsInputFocusScope.hasFocus.value = true;
          } else if (mounted) {
            unawaited(
              _commitServoPwmInput(paramName, controller)
                  .whenComplete(_updateServoInputFocusScope),
            );
          }
        });
      });
    }

    // 仅首次创建控制器时用 value 初始化；重建时不再用 provider 覆盖，避免用户切到其它输入框时未保存内容被还原
    // 根据类型设置不同的颜色主题
    Color borderColor;
    Color bgColor;
    if (type == 'MIN') {
      borderColor = AgcStatus.danger.withOpacity(0.4);
      bgColor = AgcStatus.danger.withOpacity(0.1);
    } else if (type == 'MAX') {
      borderColor = AgcStatus.success.withOpacity(0.4);
      bgColor = AgcStatus.success.withOpacity(0.1);
    } else {
      borderColor = AgcStatus.info.withOpacity(0.4);
      bgColor = AgcStatus.info.withOpacity(0.1);
    }

    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AgcRadius.xs),
        border: Border.all(
          color: borderColor,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface,
          fontSize: AgcType.bodySmall,
          fontWeight: FontWeight.w600,
        ),
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        decoration: const InputDecoration(
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.symmetric(vertical: 4),
          filled: false,
        ),
        onSubmitted: (_) =>
            unawaited(_commitServoPwmInput(paramName, controller)),
      ),
    );
  }

  /// 获取功能标签
  /// 如果XML元数据中找不到对应的枚举值，直接显示原始数值（与MP行为一致）
  String _getRcChannelFunctionLabel(
      int functionValue, TelemetryProvider provider) {
    final mavType = provider.telemetryData.mavType;
    final locale = Localizations.localeOf(context);
    final options =
        _getRcChannelFunctionOptions(mavType: mavType, locale: locale);

    // 尝试从元数据中查找对应的枚举值
    final entry = options.firstWhere(
      (e) => e.key == functionValue,
      orElse: () => MapEntry(
          functionValue, functionValue.toString()), // 如果找不到，直接显示数值（与MP行为一致）
    );

    return entry.value;
  }

  /// 获取RC通道功能选项列表
  /// 优先从XML元数据中读取，确保与MP地面站一致
  /// 如果元数据不可用，则使用硬编码列表作为后备
  List<MapEntry<int, String>> _getRcChannelFunctionOptions(
      {int? mavType, Locale? locale}) {
    // 尝试从参数元数据服务获取SERVO1_FUNCTION的枚举值
    final metadataService = ParameterMetadataService.instance;

    // 如果元数据未加载，触发异步加载（不等待，使用后备列表）
    metadataService.triggerMetadataLoad();

    final metadata = metadataService.getParameterMetadata(
      'SERVO1_FUNCTION',
      mavType: mavType,
      locale: locale,
    );

    // 如果元数据中有枚举值，使用元数据（确保与MP一致，动态更新）
    if (metadata?.enumValues != null && metadata!.enumValues!.isNotEmpty) {
      final enumValues = metadata.enumValues!;
      print(
          '✅ [通道输出设置] 使用XML元数据枚举值（固件类型: ${mavType ?? "未知"}，数量: ${enumValues.length}）');
      // 转换为MapEntry列表并按key排序
      final isChineseLocale = (locale ?? Localizations.localeOf(context))
          .languageCode
          .toLowerCase()
          .startsWith('zh');
      final bilingualLabels = isChineseLocale
          ? Map<int, String>.fromEntries(
              _getHardcodedRcChannelFunctionOptions(),
            )
          : const <int, String>{};
      final entries = enumValues.entries
          .map(
            (e) => MapEntry(
              e.key,
              bilingualLabels[e.key] ?? e.value,
            ),
          )
          .toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      return entries;
    }

    // 后备：仅当元数据完全不可用时，才使用硬编码列表（不应发生，如果XML文件正确加载）
    if (metadata == null) {
      print('⚠️ [通道输出设置] XML元数据不可用，使用硬编码列表作为后备（应检查XML文件是否正确加载）');
    } else {
      print(
          '⚠️ [通道输出设置] XML元数据中枚举值为空，使用硬编码列表作为后备（应检查XML文件是否包含SERVO1_FUNCTION的枚举值）');
    }
    return _getHardcodedRcChannelFunctionOptions();
  }

  /// 硬编码的RC通道功能选项列表（作为后备）
  /// 注意：此列表可能不完整，应优先使用XML元数据
  List<MapEntry<int, String>> _getHardcodedRcChannelFunctionOptions() {
    return [
      // 基础功能（参考MP ParameterMetaDataBackup.xml）
      const MapEntry(-1, 'GPIO'),
      MapEntry(0, AppText.ui('禁用 (Disabled)')),
      MapEntry(1, AppText.ui('RC直通 (RCPassThru)')),
      // Plane固件专用功能
      MapEntry(2, AppText.ui('襟翼 (Flap)')),
      MapEntry(3, AppText.ui('襟翼自动 (Flap_auto)')),
      MapEntry(4, AppText.ui('副翼 (Aileron)')),
      // 云台功能
      MapEntry(6, AppText.ui('云台偏航 (MountPan)')),
      MapEntry(7, AppText.ui('云台俯仰 (MountTilt)')),
      MapEntry(8, AppText.ui('云台横滚 (MountRoll)')),
      MapEntry(9, AppText.ui('云台打开 (MountOpen)')),
      // 相机功能
      MapEntry(10, AppText.ui('相机快门 (CameraTrigger)')),
      // 云台2功能
      MapEntry(12, AppText.ui('云台2偏航 (Mount2Pan)')),
      MapEntry(13, AppText.ui('云台2俯仰 (Mount2Tilt)')),
      MapEntry(14, AppText.ui('云台2横滚 (Mount2Roll)')),
      MapEntry(15, AppText.ui('云台2打开 (Mount2Open)')),
      // Plane固件专用功能
      MapEntry(16, AppText.ui('差动扰流板左1 (DifferentialSpoilerLeft1)')),
      MapEntry(17, AppText.ui('差动扰流板右1 (DifferentialSpoilerRight1)')),
      MapEntry(19, AppText.ui('升降舵 (Elevator)')),
      MapEntry(21, AppText.ui('方向舵 (Rudder)')),
      // 喷洒器功能
      MapEntry(22, AppText.ui('喷洒泵 (SprayerPump)')),
      MapEntry(23, AppText.ui('喷洒旋转器 (SprayerSpinner)')),
      // Plane固件专用功能
      MapEntry(24, AppText.ui('襟副翼左 (FlaperonLeft)')),
      MapEntry(25, AppText.ui('襟副翼右 (FlaperonRight)')),
      MapEntry(26, AppText.ui('地面转向 (GroundSteering)')),
      // 其他功能
      MapEntry(27, AppText.ui('降落伞 (Parachute)')),
      MapEntry(28, AppText.ui('抓取器 (Gripper)')),
      MapEntry(29, AppText.ui('起落架 (LandingGear)')),
      MapEntry(30, AppText.ui('引擎运行使能 (EngineRunEnable)')),
      MapEntry(31, AppText.ui('直升机主旋翼 (HeliRSC)')),
      MapEntry(32, AppText.ui('直升机尾旋翼 (HeliTailRSC)')),
      // 电机功能（33-40对应Motor1-Motor8）
      for (int i = 33; i <= 40; i++)
        MapEntry(i, '${AppText.ui('电机')}${i - 32}${' (Motor'}${i - 32}${')'}'),
      // Plane固件专用功能
      MapEntry(41, AppText.ui('倾斜电机 (MotorTilt)')),
      // RC输入功能（51-66对应RCIN1-RCIN16）
      for (int i = 51; i <= 66; i++)
        MapEntry(i, '${AppText.ui('RC输入')}${i - 50}${' (RCIN'}${i - 50}${')'}'),
      // Plane固件专用功能
      MapEntry(67, AppText.ui('点火 (Ignition)')),
      MapEntry(68, AppText.ui('阻风门 (Choke)')),
      MapEntry(69, AppText.ui('启动器 (Starter)')),
      MapEntry(70, AppText.ui('油门 (Throttle)')),
      MapEntry(71, AppText.ui('跟踪器偏航 (TrackerYaw)')),
      MapEntry(72, AppText.ui('跟踪器俯仰 (TrackerPitch)')),
      MapEntry(73, AppText.ui('左油门 (ThrottleLeft)')),
      MapEntry(74, AppText.ui('右油门 (ThrottleRight)')),
      MapEntry(75, AppText.ui('倾斜电机前左 (TiltMotorFrontLeft)')),
      MapEntry(76, AppText.ui('倾斜电机前右 (TiltMotorFrontRight)')),
      MapEntry(77, AppText.ui('升降副翼左 (ElevonLeft)')),
      MapEntry(78, AppText.ui('升降副翼右 (ElevonRight)')),
      MapEntry(79, AppText.ui('V尾左 (VTailLeft)')),
      MapEntry(80, AppText.ui('V尾右 (VTailRight)')),
      MapEntry(81, AppText.ui('增强油门 (BoostThrottle)')),
      // 电机功能（82-85对应Motor9-Motor12）
      for (int i = 82; i <= 85; i++)
        MapEntry(i, '${AppText.ui('电机')}${i - 32}${' (Motor'}${i - 32}${')'}'),
      // Plane固件专用功能
      MapEntry(86, AppText.ui('差动扰流板左2 (DifferentialSpoilerLeft2)')),
      MapEntry(87, AppText.ui('差动扰流板右2 (DifferentialSpoilerRight2)')),
      MapEntry(88, AppText.ui('绞盘 (Winch)')),
      MapEntry(89, AppText.ui('主帆 (Main Sail)')),
      // 相机高级功能
      MapEntry(90, AppText.ui('相机ISO (CameraISO)')),
      MapEntry(91, AppText.ui('相机光圈 (CameraAperture)')),
      MapEntry(92, AppText.ui('相机聚焦 (CameraFocus)')),
      MapEntry(93, AppText.ui('相机快门速度 (CameraShutterSpeed)')),
      // 脚本功能（94-109对应Script1-Script16）
      for (int i = 94; i <= 109; i++)
        MapEntry(i, '${AppText.ui('脚本')}${i - 93}${' (Script'}${i - 93}${')'}'),
      // NeoPixel功能（120-123对应NeoPixel1-NeoPixel4）
      for (int i = 120; i <= 123; i++) MapEntry(i, 'NeoPixel${i - 119}'),
      // 速率控制功能
      MapEntry(124, AppText.ui('横滚速率 (RateRoll)')),
      MapEntry(125, AppText.ui('俯仰速率 (RatePitch)')),
      MapEntry(126, AppText.ui('推力速率 (RateThrust)')),
      MapEntry(127, AppText.ui('偏航速率 (RateYaw)')),
      MapEntry(128, AppText.ui('翼帆升降舵 (Wing Sail Elevator)')),
      // ProfiLED功能
      const MapEntry(129, 'ProfiLED 1'),
      const MapEntry(130, 'ProfiLED 2'),
      const MapEntry(131, 'ProfiLED 3'),
      MapEntry(132, AppText.ui('ProfiLED时钟 (ProfiLED Clock)')),
      MapEntry(133, AppText.ui('绞盘离合器 (Winch Clutch)')),
      // 特殊功能
      MapEntry(134, AppText.ui('SERVOn最小值 (SERVOn_MIN)')),
      MapEntry(135, AppText.ui('SERVOn中位值 (SERVOn_TRIM)')),
      MapEntry(136, AppText.ui('SERVOn最大值 (SERVOn_MAX)')),
      MapEntry(138, AppText.ui('报警 (Alarm)')),
      MapEntry(139, AppText.ui('报警反转 (Alarm Inverted)')),
    ];
  }

  /// 显示RC通道功能选择器
  Future<void> _showRcChannelFunctionSelector(
      int channelNum, TelemetryProvider provider) async {
    final mavType = provider.telemetryData.mavType;
    final locale = Localizations.localeOf(context);
    final functions =
        _getRcChannelFunctionOptions(mavType: mavType, locale: locale);
    final currentValue = widget.servoFunctions[channelNum - 1];

    final selectedFunction = await showDialog<MapEntry<int, String>>(
      context: context,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          // 白色主题下菜单背景使用纯白不透明（避免“白底透明发灰”）
          backgroundColor:
              isDark ? scheme.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(
            '${AppText.ui('选择通道')}${channelNum}${AppText.ui('的功能')}',
            style: TextStyle(color: scheme.onSurface),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: functions.length,
              itemBuilder: (context, index) {
                final function = functions[index];
                final isSelected = function.key == currentValue;
                return ListTile(
                  title: Text(
                    function.value,
                    style: TextStyle(
                      color: isSelected ? AgcStatus.info : scheme.onSurface,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  trailing: isSelected
                      ? const Icon(Icons.check, color: AgcStatus.info)
                      : null,
                  onTap: () {
                    Navigator.pop(context, function);
                  },
                );
              },
            ),
          ),
        );
      },
    );

    if (selectedFunction != null) {
      widget.servoFunctions[channelNum - 1] = selectedFunction.key;
      await _setParameterSync(
          'SERVO${channelNum}_FUNCTION', selectedFunction.key.toDouble());

      // 根据新的功能类型，自动设置正确的MIN、MAX、TRIM值
      // 参考ArduPilot规范和Mission Planner最佳实践：
      // 1. 油门（Throttle，function=70）：MIN=1100, MAX=1900, TRIM=MIN（1100）
      // 2. 电机（Motor，function 33-36）：MIN=1100, MAX=1900, TRIM=1500
      // 3. 普通舵机（Aileron/Elevator/Rudder等，function 4/19/21等）：MIN=1100, MAX=1900, TRIM=1500
      // 4. 倾转电机（TiltMotor，function 75-76）：MIN=1000, MAX=2000, TRIM=1500
      // 5. 禁用（function=0）：不设置MIN/MAX，但设置TRIM=1500（避免旧参数残留）

      final function = selectedFunction.key;
      double minValue;
      double maxValue;
      double trimValue;

      if (function == 70) {
        // 油门（Throttle）
        minValue = 1100.0;
        maxValue = 1900.0;
        trimValue = minValue; // TRIM等于MIN（1100）
      } else if (function >= 33 && function <= 36) {
        // 电机（Motor1-4，function 33-36）
        minValue = 1100.0;
        maxValue = 1900.0;
        trimValue = 1500.0; // 电机TRIM使用标准中位值1500
      } else if (function == 75 || function == 76) {
        // 倾转电机（TiltMotor，function 75-76）
        minValue = 1000.0;
        maxValue = 2000.0;
        trimValue = 1500.0; // 倾转电机使用标准中位值1500，范围更广
      } else if (function == 0) {
        // 禁用（function=0）：只设置TRIM为1500，不设置MIN/MAX
        minValue = 0.0; // 不设置
        maxValue = 0.0; // 不设置
        trimValue = 1500.0; // 确保TRIM为1500，避免旧参数残留
      } else {
        // 普通舵机（Aileron/Elevator/Rudder等，function 4/19/21等）
        minValue = 1100.0;
        maxValue = 1900.0;
        trimValue = 1500.0; // 舵机TRIM使用标准中位值1500
      }

      // 设置MIN、MAX、TRIM值（禁用功能除外）
      if (function != 0) {
        // 对于启用的功能，设置MIN、MAX、TRIM值
        try {
          await _setParameterSync('SERVO${channelNum}_MIN', minValue);
          await Future.delayed(const Duration(milliseconds: 100));
          await _setParameterSync('SERVO${channelNum}_MAX', maxValue);
          await Future.delayed(const Duration(milliseconds: 100));
          await _setParameterSync('SERVO${channelNum}_TRIM', trimValue);
          debugPrint(
              '✅ [通道输出设置] 通道$channelNum功能设置为${selectedFunction.value}，已自动更新MIN=$minValue, MAX=$maxValue, TRIM=$trimValue');
        } catch (e) {
          debugPrint('⚠️ [通道输出设置] 自动更新通道$channelNum的MIN/MAX/TRIM失败: $e');
        }
      } else {
        // 对于禁用的功能，只设置TRIM为1500
        try {
          await _setParameterSync('SERVO${channelNum}_TRIM', trimValue);
          debugPrint('✅ [通道输出设置] 通道$channelNum功能设置为禁用，已自动更新TRIM=$trimValue');
        } catch (e) {
          debugPrint('⚠️ [通道输出设置] 自动更新通道$channelNum的TRIM失败: $e');
        }
      }
    }
  }
}
