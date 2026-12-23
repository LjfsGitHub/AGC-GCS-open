import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/fc_settings_param_manifest.dart';
import '../../services/connection_service.dart';
import '../../services/storage_service.dart';
import '../../services/virtual_joystick_rc_preview.dart';
import '../../services/alert_service.dart';
import '../../models/alert_info.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../utils/custom_alert.dart';
import '../../utils/compass_calibration_utils.dart';
import '../../utils/accel_cal_instruction_localizer.dart';
import '../../utils/vehicle_type_detector.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'px4/px4_calibration_panel.dart';
import '../../config/app_theme.dart';
import '../../widgets/synced_numeric_text_field.dart';
import '../../widgets/stepper_input.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../utils/flight_control_settings_scope.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../widgets/flight_control/compass_calibration_demo_dialog.dart';
import '../../widgets/reboot_waiting_overlay_dialog.dart';
import '../../utils/app_text.dart';

/// 飞控校准Widget（包含加速度计、罗盘、空速计、遥控校准）
class CalibrationSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;
  final bool isPanelActive;

  const CalibrationSettings({
    super.key,
    required this.setParameterSync,
    this.isPanelActive = true,
  });

  @override
  State<CalibrationSettings> createState() => _CalibrationSettingsState();
}

class _CalibrationSettingsState extends State<CalibrationSettings>
    with SingleTickerProviderStateMixin {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  bool _isRcLayoutNarrow(BuildContext context) =>
      FcSettingsUi.isLayoutNarrow(context);

  bool _isSixPointCalibrationMode([AppLocalizations? localizations]) {
    final l10n = localizations ?? AppLocalizations.of(context)!;
    return _accelCalibrationMode == l10n.sixPointCalibration ||
        _accelCalibrationMode == '6-Point Calibration';
  }

  bool _isLevelCalibrationMode([AppLocalizations? localizations]) {
    final l10n = localizations ?? AppLocalizations.of(context)!;
    return _accelCalibrationMode == l10n.levelCalibration ||
        _accelCalibrationMode == 'Level Calibration';
  }

  String _currentCalibrationModeLabel([AppLocalizations? localizations]) {
    final l10n = localizations ?? AppLocalizations.of(context)!;
    if (_isSixPointCalibrationMode(l10n)) {
      return l10n.sixPointCalibration;
    }
    if (_isLevelCalibrationMode(l10n)) {
      return l10n.levelCalibration;
    }
    return _accelCalibrationMode;
  }

  bool _accelCalStatusIndicatesSuccess(AppLocalizations loc) {
    final s = _accelCalibrationStatus;
    return s.contains('succeeded') ||
        s.contains(loc.accelCalStatusSucceededSuffix);
  }

  bool _accelCalStatusIndicatesFailed(AppLocalizations loc) {
    final s = _accelCalibrationStatus;
    return s.contains('failed') || s.contains(loc.accelCalStatusFailedSuffix);
  }

  String _localizedAccelStepMessage(AppLocalizations loc, String raw) {
    return AccelCalInstructionLocalizer.localize(raw, loc);
  }

  String? _selectedCalibrationType;

  TabController? _calTabController;
  int _calTabLength = 0;

  // 加速度计校准相关状态
  bool _isAccelCalibrating = false;
  String _accelCalibrationStatus = ''; // 将在build中初始化
  int _accelCalibrationStep = 0;
  String _accelCalibrationStepMessage = '';
  Timer? _calibrationTimeoutTimer;
  String _accelCalibrationMode = ''; // 将在build中初始化
  bool _canConfirmCurrentStep = false;
  bool _accelCalStepConfirmPending = false;
  String? _lastProcessedAccelAlertKey;

  /// 飞控 COMMAND_LONG(42429) 下发的当前姿态（Mission Planner `pos`）
  int? _accelCalVehiclePos;
  StreamSubscription<int>? _accelCalVehiclePosSubscription;
  List<bool> _accelCalibrationStepCompleted = List.filled(7, false);
  int _accelCalibrationRetryCount = 0;
  static const int _maxCalibrationRetries = 2;

  // 罗盘校准相关状态
  bool _isCompassCalibrating = false;
  String _compassCalibrationStatus = ''; // 将在build中初始化
  int _compassCalibrationStep = 0;
  double _compassCalibrationProgress = 0.0; // 进度百分比（0.0-100.0）
  String _compassCalibrationStepMessage = '';
  final String _compassCalibrationMethod =
      'auto'; // 'auto', '241', '424', '42424'
  String? _detectedCalibrationMethod;
  String? _actualCalibrationMethod; // 实际使用的校准方法（用于取消时选择正确的命令ID）
  bool _compassCalibrationFallbackTried = false;
  String? _compassCalibrationFallbackFrom;
  double? _previousCompassCalFitness;
  bool _restoreCompassCalFitness = false;

  /// 本次罗盘校准会话中已成功发出的启动命令（用于失败提示与 COMPASS_CAL_DIAG）。
  final List<int> _compassCalibrationIssuedCommandIds = [];
  int? _lastCompassCalibrationAckCommandId;
  int? _lastCompassCalibrationAckResult;
  final bool _waitingFor425CommandAck = false;
  String? _lastProcessedCommandAck;
  String? _lastProcessedCompassMessageKey;
  DateTime? _compassCalibrationStartTime; // 校准开始时间，用于过滤旧的AlertService消息
  /// 罗盘校准进度 UI 刷新（替代假 Alert 触发 ListenableBuilder 重建）
  final ValueNotifier<int> _compassUiEpoch = ValueNotifier<int>(0);
  String _compassDeviceId = ''; // 将在build中初始化
  final bool _compassFastCalibration = false;

  // 罗盘选择状态（用户选择的要校准的罗盘，bit位：0=罗盘1, 1=罗盘2, 2=罗盘3）
  int _selectedCompassBits = 0; // 默认不选择任何罗盘，将在UI中根据参数初始化
  /// 本次校准实际发给飞控的罗盘掩码与期望/已保存槽位（用于判定全部完成）。
  int _calibrationCompassBits = 0;
  final Set<int> _compassExpectedSlots = <int>{};
  final Set<int> _compassSavedSlots = <int>{};
  bool _compassAcceptCommandSent = false;
  int _compassCalibrationSession = 0;
  Timer? _compassVerifyTimer;
  // 空速计校准相关状态
  bool _isAirspeedCalibrating = false;
  String _airspeedCalibrationStatus = ''; // 将在build中初始化
  bool _airspeedCalibrationFallbackTried = false; // 是否已尝试回退方式（param3=1.0）
  String? _lastProcessedAirspeedCommandAck;

  // 遥控校准相关状态（参考 Mission Planner 实现）
  bool _isRcCalibrating = false;
  // 校准阶段：'idle' | 'recording_minmax' | 'recording_trim' | 'completed'
  String _rcCalibrationPhase = 'idle';
  bool _isSaving = false; // 是否正在保存校准（保存过程中禁用UI）
  List<int> _rcCalibrationMin =
      List.filled(16, 3000); // 初始化为 3000（最大值，确保任何实际值都能更新）
  List<int> _rcCalibrationMax = List.filled(16, 0); // 初始化为 0（最小值，确保任何实际值都能更新）
  List<int> _rcCalibrationTrim = List.filled(16, 1500);
  Timer? _rcCalibrationTimer;
  List<bool> _rcChannelReversed =
      List.filled(16, false); // Channel反向状态（RCX_REVERSED参数）
  bool _rcReverseInitialized = false; // 是否已从飞控读取反向参数
  Map<String, double>? _lastRcReverseParameters; // 上次读取的反向参数值，用于检测参数变化
  bool _rcPanelSetupScheduled = false;
  DateTime? _lastRcCalibrationStreamRequestAt;
  // 数据流频率管理（参考 Mission Planner 第209-212行，第388-399行）
  int? _oldRcDataStreamRate; // 保存旧的 RC_CHANNELS 数据流频率
  static const Duration _rcStreamRequestMinInterval = Duration(seconds: 8);
  static const Duration _rcParamWriteDelay = Duration(milliseconds: 180);

  // 罗盘校准进度Stream订阅（参考Mission Planner的方式）
  StreamSubscription<Map<String, dynamic>>? _compassProgressSubscription;
  // 按compassId存储最新的进度数据（参考Mission Planner的Dictionary去重策略）
  final Map<int, Map<String, dynamic>> _compassProgressMap = {};

  int _activeCompassCalibrationCount() {
    var calMask = 0;
    for (final progress in _compassProgressMap.values) {
      calMask |= (progress['calMask'] as int? ?? 0);
    }

    var count = 0;
    for (var i = 0; i < 3; i++) {
      if ((calMask & (1 << i)) != 0) {
        count++;
      }
    }

    if (count > 0) {
      return count;
    }
    return _compassProgressMap.isEmpty ? 1 : _compassProgressMap.length;
  }

  double _aggregateCompassCalibrationProgress() {
    if (_compassProgressMap.isEmpty) {
      return 0.0;
    }

    final compassCount = _activeCompassCalibrationCount();
    var total = 0.0;
    _compassProgressMap.forEach((compassId, progress) {
      if (compassId >= 0 && compassId < 3) {
        final completionPct =
            (progress['completionPct'] as int? ?? 0).clamp(0, 100).toDouble();
        total += completionPct / compassCount;
      }
    });

    return total.clamp(0.0, 100.0).toDouble();
  }

  String _formatCompassCalibrationProgressMessage(
      AppLocalizations localizations, double aggregateProgress) {
    final entries = _compassProgressMap.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final details = entries.map((entry) {
      final completionPct =
          (entry.value['completionPct'] as int? ?? 0).clamp(0, 100).toInt();
      return '${AppText.ui('罗盘')}${entry.key + 1}${': '}${completionPct}${'%'}';
    }).join(', ');

    final aggregatePct = aggregateProgress.round().clamp(0, 100).toInt();
    if (details.isEmpty) {
      return '${localizations.calibrationProgress}: $aggregatePct%';
    }
    return '${localizations.calibrationProgress}: $aggregatePct% ($details)';
  }

  /// 罗盘页「重启飞控」后等待重连并 [TelemetryProvider.requestParameterList]（与全部参数页一致）
  Timer? _rebootAfterCompassMonitorTimer;
  bool _isWaitingForRebootAfterCompass = false;

  // 保存TelemetryProvider和AlertService的引用（避免在dispose中访问已销毁的context）
  TelemetryProvider? _telemetryProvider;
  AlertService? _alertService;

  @override
  void initState() {
    super.initState();
    // 该页在部分宿主（如固件页单独复用）里没有注册表，取不到就跳过——
    // 与之前 dispose 里的 try/catch 行为一致，但不影响正常宿主里的注销。
    try {
      _aiContextRegistry = context.read<AiContextRegistryProvider>();
    } catch (_) {}
    _selectedCalibrationType = 'accel';

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [飞控校准] 注册 AiContextRegistryProvider 失败: $e');
      }
    });

    // 保存provider和alertService的引用
    _telemetryProvider = Provider.of<TelemetryProvider>(context, listen: false);
    _alertService = _telemetryProvider!.alertService;

    // 监听AlertService的变化（用于其他校准类型的消息）
    _alertService!.addListener(_listenToCalibrationStatus);

    // ArduPilot 六面校准：监听飞控 ACCELCAL_VEHICLE_POS(42429)
    _accelCalVehiclePosSubscription =
        _telemetryProvider!.accelCalVehiclePosStream.listen((vehiclePos) {
      if (mounted && _isAccelCalibrating && _isSixPointCalibrationMode()) {
        _handleAccelCalVehiclePos(vehiclePos);
      }
    });

    // 订阅罗盘校准进度Stream（参考Mission Planner的SubscribeToPacketType方式）
    _compassProgressSubscription =
        _telemetryProvider!.compassCalProgressStream.listen((data) {
      // 参考Mission Planner ConfigHWCompass.cs timer1_Tick方法
      // 使用compassId作为key，保留每个罗盘的最新消息
      final compassId = data['compassId'] as int;
      final calMask = data['calMask'] as int;
      final calStatus = data['calStatus'] as int;
      final attempt = data['attempt'] as int;
      final completionPct = data['completionPct'] as int;

      debugPrint('📊 [COMPASS_CAL] ========== 收到罗盘校准进度Stream数据 ==========');
      debugPrint(
          '📊 [COMPASS_CAL] compassId=$compassId, calMask=$calMask, calStatus=$calStatus, attempt=$attempt, completionPct=$completionPct%');
      debugPrint(
          '📊 [COMPASS_CAL] _isCompassCalibrating=$_isCompassCalibrating, mounted=$mounted');

      _compassProgressMap[compassId] = data;

      // 如果正在校准，直接更新进度（参考MP直接从结构体读取completion_pct）
      if (mounted && _isCompassCalibrating) {
        debugPrint(
            '📊 [COMPASS_CAL] 正在校准中，准备更新UI: completionPct=$completionPct%');
        debugPrint(
            '📊 [COMPASS_CAL] 当前进度: $_compassCalibrationProgress%, 当前消息: $_compassCalibrationStepMessage');

        // 直接调用setState更新UI（修复进度条不刷新问题）
        // 同时触发alertService的notifyListeners，确保ListenableBuilder重新构建
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _isCompassCalibrating) {
            debugPrint(
                '📊 [COMPASS_CAL] 执行setState更新: completionPct=$completionPct%');
            final aggregateProgress = _aggregateCompassCalibrationProgress();
            setState(() {
              _compassCalibrationProgress = aggregateProgress;
              final localizations = AppLocalizations.of(context)!;
              _compassCalibrationStepMessage =
                  _formatCompassCalibrationProgressMessage(
                      localizations, aggregateProgress);
            });

            // 注意：MAG_CAL_PROGRESS中的calStatus不能用来判断校准是否成功
            // calStatus的值：0=未开始, 1=等待开始, 2=运行第一步, 3=运行第二步, 4=成功, 5=失败
            // 但是ArduPilot通常不使用calStatus=4/5，而是通过MAG_CAL_REPORT来报告结果
            // 因此这里只更新进度，不根据calStatus判断成功/失败
            // 校准成功/失败应该通过MAG_CAL_REPORT消息来判断（在_buildCompassCalibration中处理）

            // 当进度达到99%或100%时，检查AlertService中是否有MAG_CAL_REPORT消息
            // 因为飞控可能在进度到99%时就发送了MAG_CAL_REPORT，但进度消息可能延迟
            if (_aggregateCompassCalibrationProgress() >= 99) {
              debugPrint(
                  '📊 [COMPASS_CAL] 进度达到$completionPct%，检查是否有MAG_CAL_REPORT消息');
              if (_alertService != null) {
                final now = DateTime.now();
                final recentReports =
                    _alertService!.alertHistory.where((alert) {
                  final timeDiff = now.difference(alert.timestamp);
                  return alert.source == 'MAG_CAL_REPORT' &&
                      timeDiff.inSeconds <= 10; // 检查最近10秒内的MAG_CAL_REPORT
                }).toList();

                if (recentReports.isNotEmpty) {
                  final latestReport = recentReports.last;
                  final reportText = latestReport.text.toLowerCase();
                  if (reportText.contains('成功') ||
                      reportText.contains('success')) {
                    debugPrint(
                        '✅ [COMPASS_CAL] 在AlertService中找到MAG_CAL_REPORT成功消息，立即完成校准');
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && _isCompassCalibrating) {
                        setState(() {
                          _isCompassCalibrating = false;
                          final localizations = AppLocalizations.of(context)!;
                          _compassCalibrationStatus =
                              localizations.compassCalibrationSuccess;
                          _compassCalibrationStep = 0;
                          _compassCalibrationProgress = 100.0;
                          _compassCalibrationStepMessage = '';
                          _calibrationTimeoutTimer?.cancel();
                        });
                        // 校准成功后刷新参数，确保“校准: 已校准/概况页”立刻更新
                        Future.delayed(const Duration(milliseconds: 500), () {
                          if (!mounted) return;
                          final provider = Provider.of<TelemetryProvider>(
                              context,
                              listen: false);
                          provider.requestParamsForFcUi(
                              FcSettingsScreenId.calibration);
                        });
                      }
                    });
                  }
                }
              }
            }

            // 进度由 setState + _compassUiEpoch 驱动，不再注入假 Alert（避免 notify 风暴）
            _compassUiEpoch.value++;
            debugPrint(
                '📊 [COMPASS_CAL] setState完成: _compassCalibrationProgress=$_compassCalibrationProgress%, _compassCalibrationStepMessage=$_compassCalibrationStepMessage');
          } else {
            debugPrint(
                '⚠️ [COMPASS_CAL] setState被跳过: mounted=$mounted, _isCompassCalibrating=$_isCompassCalibrating');
          }
        });
      } else {
        debugPrint(
            '⚠️ [COMPASS_CAL] 收到进度数据但未更新UI: _isCompassCalibrating=$_isCompassCalibrating, mounted=$mounted');
      }
    }, onError: (error) {
      debugPrint('❌ [COMPASS_CAL] Stream错误: $error');
    }, onDone: () {
      debugPrint('⚠️ [COMPASS_CAL] Stream已关闭');
    });
  }

  @override
  void didUpdateWidget(covariant CalibrationSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncCalibrationScope();
  }

  void _syncCalibrationScope() {
    if (!widget.isPanelActive) {
      if (FlightControlSettingsScope.calibrationActive.value) {
        FlightControlSettingsScope.calibrationActive.value = false;
      }
      return;
    }
    final active = _isAccelCalibrating ||
        _isCompassCalibrating ||
        _selectedCalibrationType == 'rc';
    if (FlightControlSettingsScope.calibrationActive.value != active) {
      FlightControlSettingsScope.calibrationActive.value = active;
    }
  }

  @override
  void dispose() {
    FlightControlSettingsScope.calibrationActive.value = false;
    _aiContextRegistry?.unregister(this);
    _calibrationTimeoutTimer?.cancel();
    _compassVerifyTimer?.cancel();
    _rebootAfterCompassMonitorTimer?.cancel();
    _rcCalibrationTimer?.cancel();
    // 取消Stream订阅（参考Mission Planner的UnSubscribeToPacketType）
    _compassProgressSubscription?.cancel();
    _compassProgressMap.clear();
    _compassUiEpoch.dispose();
    _accelCalVehiclePosSubscription?.cancel();
    // 移除AlertService的监听器（使用保存的引用，而不是Provider.of）
    _alertService?.removeListener(_listenToCalibrationStatus);
    // 清空引用
    _telemetryProvider = null;
    _alertService = null;
    _calTabController?.removeListener(_onCalTabControllerChanged);
    _calTabController?.dispose();
    _calTabController = null;
    super.dispose();
  }

  bool _computeShowAirspeed(TelemetryProvider provider) {
    final parameters = provider.parameters;
    final mavType = provider.telemetryData.mavType;
    final td = provider.telemetryData;
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      parameters,
      mavType,
      firmwareVersion: td.firmwareVersion,
      firmwareName: td.firmwareName,
    );
    return vehicleType == VehicleType.plane || vehicleType == VehicleType.vtol;
  }

  /// 校准 Tab 内容：在 [TabBarView] 有限高度内滚动，避免子 Column 撑破布局。
  Widget _calibrationTabScroll({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(12),
  }) {
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: child,
            ),
          ),
        ],
      ),
    );
  }

  /// Tab 顺序：加速度计 → 遥控 → 罗盘 →（条件）空速计
  String _calibrationTypeFromIndex(int index, bool showAirspeed) {
    switch (index) {
      case 0:
        return 'accel';
      case 1:
        return 'rc';
      case 2:
        return 'compass';
      case 3:
        if (showAirspeed) return 'airspeed';
        return 'accel';
      default:
        return 'accel';
    }
  }

  void _attachCalTabController(int length, {required int initialIndex}) {
    _calTabController?.removeListener(_onCalTabControllerChanged);
    _calTabController?.dispose();
    _calTabLength = length;
    final idx = initialIndex.clamp(0, length - 1);
    _calTabController = TabController(
      length: length,
      vsync: this,
      initialIndex: idx,
    );
    _calTabController!.addListener(_onCalTabControllerChanged);
    _selectedCalibrationType = _calibrationTypeFromIndex(idx, length == 4);
  }

  void _onCalTabControllerChanged() {
    if (!mounted || _calTabController == null) return;
    if (_calTabController!.indexIsChanging) return;
    final showAirspeed = _calTabLength == 4;
    final type =
        _calibrationTypeFromIndex(_calTabController!.index, showAirspeed);
    if (_selectedCalibrationType != type) {
      setState(() {
        _selectedCalibrationType = type;
      });
    }
  }

  /// 本页为校准流程，无可供 AI 校验的参数列表，返回“不支持验证”的上下文。
  ScreenContext _buildAiScreenContext() {
    return ScreenContext(
      type: ScreenType.flightControlCalibration,
      name: AppText.ui('飞控设置 - 飞控校准'),
      description: AppText.ui('校准流程页，不支持 AI parameter validation'),
      relatedParameters: null,
    );
  }

  double _readFirstDouble(
    Map<String, dynamic> parameters,
    List<String> keys, {
    double fallback = 0.0,
  }) {
    for (final key in keys) {
      final v = parameters[key];
      if (v != null) return v.toDouble();
    }
    return fallback;
  }

  String _getAccelCalibrationSummary(
      AppLocalizations localizations, Map<String, dynamic> parameters) {
    final insAccId = parameters['INS_ACC_ID']?.toInt() ?? 0;
    // 若无 INS_* 体系参数，尝试 PX4 的 CAL_ACC* 体系
    if (insAccId <= 0) {
      final prime = parameters['CAL_ACC_PRIME']?.toInt() ?? 0;
      final calIndex = (prime >= 0 && prime <= 2) ? prime : 0;
      final calId = parameters['CAL_ACC${calIndex}_ID']?.toInt() ?? 0;
      if (calId <= 0) return localizations.notDetected;

      final xOff = parameters['CAL_ACC${calIndex}_XOFF']?.toDouble() ?? 0.0;
      final yOff = parameters['CAL_ACC${calIndex}_YOFF']?.toDouble() ?? 0.0;
      final zOff = parameters['CAL_ACC${calIndex}_ZOFF']?.toDouble() ?? 0.0;
      const double eps2 = 1e-12;
      final hasOffsetData = (xOff * xOff + yOff * yOff + zOff * zOff) > eps2;

      final xScale = parameters['CAL_ACC${calIndex}_XSCALE']?.toDouble() ?? 1.0;
      final yScale = parameters['CAL_ACC${calIndex}_YSCALE']?.toDouble() ?? 1.0;
      final zScale = parameters['CAL_ACC${calIndex}_ZSCALE']?.toDouble() ?? 1.0;
      const double scaleEps = 1e-6;
      final hasScaleData = (xScale - 1.0).abs() > scaleEps ||
          (yScale - 1.0).abs() > scaleEps ||
          (zScale - 1.0).abs() > scaleEps;

      return (hasOffsetData || hasScaleData)
          ? localizations.calibrated
          : localizations.notCalibrated;
    }

    // 注意：部分固件不提供 INS_USE，此时不应直接判定为“未启用”
    final insUseValue = parameters['INS_USE'];
    if (insUseValue != null) {
      final insUse = insUseValue.toInt();
      if ((insUse & 0x01) == 0) return localizations.notEnabled;
    }

    final offsX =
        _readFirstDouble(parameters, const ['INS_ACCOFFS_X', 'INS_ACC_OFFS_X']);
    final offsY =
        _readFirstDouble(parameters, const ['INS_ACCOFFS_Y', 'INS_ACC_OFFS_Y']);
    final offsZ =
        _readFirstDouble(parameters, const ['INS_ACCOFFS_Z', 'INS_ACC_OFFS_Z']);
    const double eps2 = 1e-12;
    final hasCalibrationData =
        (offsX * offsX + offsY * offsY + offsZ * offsZ) > eps2;

    final scalX = _readFirstDouble(
        parameters, const ['INS_ACCSCAL_X', 'INS_ACC_SCAL_X'],
        fallback: 1.0);
    final scalY = _readFirstDouble(
        parameters, const ['INS_ACCSCAL_Y', 'INS_ACC_SCAL_Y'],
        fallback: 1.0);
    final scalZ = _readFirstDouble(
        parameters, const ['INS_ACCSCAL_Z', 'INS_ACC_SCAL_Z'],
        fallback: 1.0);
    const double scaleEps = 1e-6;
    final hasScaleData = (scalX - 1.0).abs() > scaleEps ||
        (scalY - 1.0).abs() > scaleEps ||
        (scalZ - 1.0).abs() > scaleEps;

    return (hasCalibrationData || hasScaleData)
        ? localizations.calibrated
        : localizations.notCalibrated;
  }

  String _getCompassCalibrationSummary(
      AppLocalizations localizations, Map<String, dynamic> parameters) {
    final compassList = _getCompassList(parameters);
    if (compassList.isEmpty) return localizations.notDetected;

    final enabledList =
        compassList.where((compass) => compass['enabled'] == true).toList();
    if (enabledList.isEmpty) return localizations.notEnabled;

    final calibratedCount = enabledList.where((compass) {
      final index = compass['index'] as int;
      return isCompassSlotCalibrated(parameters, index);
    }).length;

    if (calibratedCount == enabledList.length) return localizations.calibrated;
    if (calibratedCount == 0) return localizations.notCalibrated;
    return _t(
      zh: '部分已校准（$calibratedCount/${enabledList.length}）',
      en: 'Partially calibrated ($calibratedCount/${enabledList.length})',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isPanelActive) {
      return const SizedBox.shrink();
    }
    _syncCalibrationScope();
    final localizations = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;
    // 初始化状态文本（如果还未初始化）
    if (_accelCalibrationStatus.isEmpty) {
      _accelCalibrationStatus = localizations.notStarted;
    }
    if (_accelCalibrationMode.isEmpty) {
      _accelCalibrationMode = localizations.sixPointCalibration;
    }
    if (_compassCalibrationStatus.isEmpty) {
      _compassCalibrationStatus = localizations.notStarted;
    }
    if (_airspeedCalibrationStatus.isEmpty) {
      _airspeedCalibrationStatus = localizations.notStarted;
    }
    if (_compassDeviceId == 'Unknown') {
      _compassDeviceId = localizations.unknown;
    }

    return SizedBox.expand(
      child: IconTheme.merge(
        data: IconThemeData(color: glass.onSurface),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: glass.onSurface),
          child: Selector<TelemetryProvider, (int, int, bool)>(
            selector: (_, provider) => (
              provider.telemetryData.autopilotType,
              provider.telemetryData.mavType,
              provider.isConnected,
            ),
            builder: (context, _, __) {
              final provider = context.read<TelemetryProvider>();
              if (provider.telemetryData.autopilotType ==
                  MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: const Px4CalibrationPanel(),
                );
              }

              final showAirspeed = _computeShowAirspeed(provider);
              final needLen = showAirspeed ? 4 : 3;

              if (_calTabController == null) {
                _attachCalTabController(needLen, initialIndex: 0);
              } else if (_calTabLength != needLen) {
                final oldIdx = _calTabController!.index;
                var newIdx = oldIdx.clamp(0, needLen - 1);
                if (needLen == 3 && oldIdx >= 3) {
                  newIdx = 0;
                }
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted || _calTabLength == needLen) return;
                  setState(() {
                    _attachCalTabController(needLen, initialIndex: newIdx);
                  });
                });
              }

              final controller = _calTabController;
              if (controller == null) {
                return const SizedBox.shrink();
              }

              // 与 controller.length 一致；机型切换后可能尚未 post-frame 重建，此时仍以 _calTabLength 为准避免 tabs/children 与 TabController 不一致
              final tabsHaveAirspeed = _calTabLength == 4;

              final tabs = <Widget>[
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.sensors, size: 16),
                      const SizedBox(width: 6),
                      Text(localizations.accelerometerCalibration),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.radio_button_checked, size: 16),
                      const SizedBox(width: 6),
                      Text(localizations.rcSettings),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.explore, size: 16),
                      const SizedBox(width: 6),
                      Text(localizations.compassCalibration),
                    ],
                  ),
                ),
                if (tabsHaveAirspeed)
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.air, size: 16),
                        const SizedBox(width: 6),
                        Text(localizations.airspeedCalibration),
                      ],
                    ),
                  ),
              ];

              final tabChildren = <Widget>[
                _buildAccelerometerCalibration(),
                _buildRemoteControlCalibration(),
                _buildCompassCalibration(),
                if (tabsHaveAirspeed) _buildAirspeedCalibration(),
              ];

              return Column(
                mainAxisSize: MainAxisSize.max,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: glass.surfaceContainerHighest,
                      border: Border(
                        bottom: BorderSide(
                          color: glass.outlineVariant.withValues(alpha: 0.3),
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
                        controller: controller,
                        indicatorColor: AgcStatus.info,
                        labelColor: glass.onSurface,
                        unselectedLabelColor: glass.onSurfaceVariant,
                        labelStyle: const TextStyle(
                          fontSize: AgcType.bodySmall,
                          fontWeight: FontWeight.w500,
                        ),
                        unselectedLabelStyle: const TextStyle(
                          fontSize: AgcType.bodySmall,
                        ),
                        labelPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        onTap: (_) {
                          FocusScope.of(context).unfocus();
                        },
                        tabs: tabs,
                      ),
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      controller: controller,
                      children: tabChildren,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildAccelerometerCalibration() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final connectionService = ConnectionService();
    final isConnected = connectionService.isConnected;
    final alertService = provider.alertService;

    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: alertService,
        builder: (context, child) {
          final localizations = AppLocalizations.of(context)!;

          return _calibrationTabScroll(
            child: FcSettingsSectionCard(
              title: localizations.accelerometerCalibration,
              icon: Icons.sensors,
              accentColor: AgcStatus.info,
              margin: EdgeInsets.zero,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 校准模式选择（仅在未校准时显示）
                    if (!_isAccelCalibrating)
                      Row(
                        children: [
                          _buildCalibrationModeButton(
                              localizations.sixPointCalibration,
                              _accelCalibrationMode ==
                                  localizations.sixPointCalibration),
                          const SizedBox(width: 8),
                          _buildCalibrationModeButton(
                              localizations.levelCalibration,
                              _accelCalibrationMode ==
                                  localizations.levelCalibration),
                        ],
                      ),
                    if (!_isAccelCalibrating) const SizedBox(height: 8),
                    if (!_isAccelCalibrating) ...[
                      Text(
                        '${localizations.calibration}: ${_getAccelCalibrationSummary(localizations, provider.parameters)}',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: AgcType.bodySmall,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    // 状态显示（仅显示本次校准流程状态；空闲且未开始时隐藏）
                    if (_isAccelCalibrating ||
                        _accelCalibrationStatus != localizations.notStarted)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _isAccelCalibrating
                              ? AgcStatus.info.withOpacity(0.2)
                              : _accelCalStatusIndicatesSuccess(localizations)
                                  ? AgcStatus.success.withOpacity(0.2)
                                  : _accelCalStatusIndicatesFailed(
                                          localizations)
                                      ? AgcStatus.danger.withOpacity(0.2)
                                      : AgcSpaceColors.textTertiary
                                          .withOpacity(0.2),
                          borderRadius: BorderRadius.circular(AgcRadius.sm),
                          border: Border.all(
                            color: _isAccelCalibrating
                                ? AgcStatus.info.withOpacity(0.5)
                                : _accelCalStatusIndicatesSuccess(localizations)
                                    ? AgcStatus.success.withOpacity(0.5)
                                    : _accelCalStatusIndicatesFailed(
                                            localizations)
                                        ? AgcStatus.danger.withOpacity(0.5)
                                        : AgcSpaceColors.textTertiary
                                            .withOpacity(0.5),
                            width: 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _isAccelCalibrating
                                      ? Icons.sync
                                      : _accelCalStatusIndicatesSuccess(
                                              localizations)
                                          ? Icons.check_circle
                                          : _accelCalStatusIndicatesFailed(
                                                  localizations)
                                              ? Icons.error
                                              : Icons.info,
                                  color: _isAccelCalibrating
                                      ? AgcStatus.info
                                      : _accelCalStatusIndicatesSuccess(
                                              localizations)
                                          ? AgcStatus.success
                                          : _accelCalStatusIndicatesFailed(
                                                  localizations)
                                              ? AgcStatus.danger
                                              : AgcSpaceColors.textTertiary,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${localizations.calibrationStatus}: $_accelCalibrationStatus',
                                  style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.onSurface,
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            if (_isAccelCalibrating &&
                                _accelCalibrationStep > 0) ...[
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: AgcStatus.info.withOpacity(0.3),
                                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                                    ),
                                    child: Text(
                                      _accelCalibrationMode ==
                                              localizations.sixPointCalibration
                                          ? '${localizations.sixPointCalibration}${localizations.calibrationInProgress}'
                                          : '${localizations.levelCalibration}${localizations.calibrationInProgress}',
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onPrimary,
                                        fontSize: AgcType.bodySmall,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: LinearProgressIndicator(
                                      value: _accelCalibrationMode ==
                                              localizations.sixPointCalibration
                                          ? (_accelCalibrationStep / 6.0)
                                              .clamp(0.0, 1.0)
                                          : 0.8,
                                      backgroundColor: Theme.of(context)
                                          .colorScheme
                                          .outlineVariant
                                          .withValues(alpha: 0.3),
                                      valueColor:
                                          const AlwaysStoppedAnimation<Color>(
                                              AgcStatus.info),
                                      minHeight: 6,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    // 6面校准图形化界面
                    if (_isAccelCalibrating &&
                        _isSixPointCalibrationMode(localizations)) ...[
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 左侧：操作按钮
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: AgcStatus.info.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: AgcStatus.info.withOpacity(0.5),
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  _accelCalStepConfirmPending
                                      ? _t(zh: '采集中...', en: 'Collecting...')
                                      : _accelCalVehiclePos == null
                                          ? _t(
                                              zh: AppText.ui('等待飞控...'),
                                              en: 'Waiting for FC...')
                                          : _t(
                                              zh: AppText.ui('请摆放后点下一步'),
                                              en: 'Place, then Next'),
                                  style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.onSurface,
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: 100,
                                child: ElevatedButton(
                                  onPressed: _canConfirmCurrentStep
                                      ? () => _confirmCalibrationStep()
                                      : null,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _canConfirmCurrentStep
                                        ? AgcStatus.info
                                        : AgcSpaceColors.textTertiary,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  child: Text(
                                    localizations.nextStep,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onPrimary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: 100,
                                child: ElevatedButton(
                                  onPressed: () =>
                                      _cancelAccelerometerCalibration(),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AgcStatus.danger,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  child: Text(
                                    _t(zh: '取消', en: 'Cancel'),
                                    style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 16),
                          // 右侧：缩小的网格
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _build6FaceCalibrationGrid(),
                                const SizedBox(height: 8),
                                // 当前步骤提示
                                if (_accelCalibrationStepMessage.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color:
                                          AgcStatus.warning.withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                                      border: Border.all(
                                        color:
                                            AgcStatus.warning.withOpacity(0.5),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.info_outline,
                                          color: AgcStatus.warning,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                _accelCalibrationStepMessage
                                                            .contains(
                                                                'press') ||
                                                        _accelCalibrationStepMessage
                                                            .contains(
                                                                'any key') ||
                                                        _accelCalibrationStepMessage
                                                            .contains('任意键')
                                                    ? localizations
                                                        .fcPromptClickNext
                                                    : localizations
                                                        .pleasePlaceAircraft,
                                                style: TextStyle(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurface,
                                                  fontSize: AgcType.bodySmall,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                _localizedAccelStepMessage(
                                                    localizations,
                                                    _accelCalibrationStepMessage),
                                                style: TextStyle(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (_isAccelCalibrating &&
                        _accelCalibrationStepMessage.isNotEmpty &&
                        !_isSixPointCalibrationMode(localizations)) ...[
                      // 非6面校准模式的步骤说明
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AgcStatus.warning.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(AgcRadius.sm),
                          border: Border.all(
                            color: AgcStatus.warning.withOpacity(0.5),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.info_outline,
                              color: AgcStatus.warning,
                              size: 24,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    localizations.currentStep,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      fontSize: AgcType.bodySmall,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _localizedAccelStepMessage(localizations,
                                        _accelCalibrationStepMessage),
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    // 校准说明和开始校准按钮（仅在未校准时显示）
                    if (!_isAccelCalibrating) ...[
                      Text(
                        localizations.calibrationInstructions,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(AgcRadius.sm),
                              ),
                              child: _isSixPointCalibrationMode(localizations)
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          localizations
                                              .calibrationInstructions6Point,
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                            fontSize: AgcType.bodySmall,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          localizations
                                              .calibrationInstructions6PointContent,
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                            fontSize: AgcType.bodySmall,
                                          ),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          _t(
                                              zh: AppText.ui('5. 等待校准完成'),
                                              en: '5. Wait for calibration to complete'),
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                            fontSize: AgcType.bodySmall,
                                          ),
                                        ),
                                      ],
                                    )
                                  : Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _t(
                                              zh: AppText.ui('水平校准说明：'),
                                              en: 'Level calibration instructions:'),
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                            fontSize: AgcType.bodySmall,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          _t(
                                              zh: AppText.ui('1. 确保飞行器水平放置'),
                                              en: '1. Ensure the vehicle is placed level'),
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                            fontSize: AgcType.bodySmall,
                                          ),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          _t(
                                              zh: AppText.ui('2. 点击右侧“开始校准”'),
                                              en: '2. Click "Start Calibration" on the right'),
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                            fontSize: AgcType.bodySmall,
                                          ),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          _t(
                                              zh: AppText.ui('3. 保持飞行器完全静止'),
                                              en: '3. Keep the vehicle completely still'),
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                            fontSize: AgcType.bodySmall,
                                          ),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          _t(
                                              zh: AppText.ui('4. 等待校准完成（通常 5-10 秒）'),
                                              en: '4. Wait for calibration to finish (typically 5-10s)'),
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                            fontSize: AgcType.bodySmall,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          SizedBox(
                            width: 120,
                            child: ElevatedButton(
                              onPressed: isConnected && !_isAccelCalibrating
                                  ? () {
                                      _startAccelerometerCalibration(
                                          provider, connectionService);
                                    }
                                  : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _isAccelCalibrating
                                    ? AgcSpaceColors.textTertiary
                                    : AgcStatus.warning,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              child: Text(
                                _isAccelCalibrating
                                    ? localizations.calibrating
                                    : localizations.startCalibration,
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.onPrimary,
                                    fontSize: 14),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    // Cancel calibration按钮（仅在非6面校准模式下显示，6面校准的取消按钮在左侧）
                    if (_isAccelCalibrating &&
                        !_isSixPointCalibrationMode(localizations)) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => _cancelAccelerometerCalibration(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AgcStatus.danger,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          child: Text(
                            localizations.cancelCalibration,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onPrimary,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildCompassCalibration() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final connectionService = ConnectionService();
    final isConnected = connectionService.isConnected;
    final alertService = provider.alertService;

    // 检测固件类型并设置推荐的校准方式（如果选择自动）
    if (_compassCalibrationMethod == 'auto' &&
        _detectedCalibrationMethod == null) {
      final autopilotType = provider.telemetryData.autopilotType;
      if (autopilotType > 0) {
        _detectedCalibrationMethod =
            MavlinkCommandBuilder.getRecommendedCompassCalibrationMethod(
                autopilotType);
      }
    }

    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge([alertService, _compassUiEpoch]),
        builder: (context, child) {
          // 在 ListenableBuilder 的 builder 中也需要 localizations
          final localizations = AppLocalizations.of(context)!;
          // 处理校准状态更新（STATUSTEXT和COMMAND_ACK消息）
          if (_isCompassCalibrating && alertService.alertHistory.isNotEmpty) {
            final now = DateTime.now();
            final calibrationAlerts = alertService.alertHistory.where((alert) {
              // 只处理校准开始之后的消息，避免处理之前的失败消息
              if (_compassCalibrationStartTime != null &&
                  alert.timestamp.isBefore(_compassCalibrationStartTime!)) {
                return false; // 忽略校准开始之前的消息
              }
              final timeDiff = now.difference(alert.timestamp);
              if (timeDiff.inSeconds > 30) {
                return false;
              }
              final alertText = alert.text.toLowerCase();
              if (alert.source == 'COMMAND_ACK') {
                return alertText.contains('424') ||
                    alertText.contains('42424') ||
                    alertText.contains('241') ||
                    alertText.contains('425') ||
                    alertText.contains('calibrat') ||
                    alertText.contains('校准');
              } else if (alert.source == 'STATUSTEXT') {
                return (alertText.contains('compass') ||
                        alertText.contains('罗盘') ||
                        alertText.contains('mag') ||
                        alertText.contains('magnetometer')) &&
                    (alertText.contains('calibrat') ||
                        alertText.contains('校准') ||
                        alertText.contains('rotate') ||
                        alertText.contains('旋转'));
              } else if (alert.source == 'MAG_CAL_REPORT') {
                // 处理MAG_CAL_REPORT消息（校准完成报告）
                // calStatus: 0=未校准, 1=校准中, 2=校准成功, 3=校准失败
                return true; // 所有MAG_CAL_REPORT消息都需要处理
              }
              // 不再处理MAG_CAL_PROGRESS，因为已经通过Stream处理
              return false;
            }).toList();

            if (calibrationAlerts.isNotEmpty) {
              final latestAlert = calibrationAlerts.last;
              final alertText = latestAlert.text.toLowerCase();
              final originalText = latestAlert.text;

              // 处理STATUSTEXT、COMMAND_ACK和MAG_CAL_REPORT消息，MAG_CAL_PROGRESS已通过Stream处理
              if (latestAlert.source == 'STATUSTEXT' ||
                  latestAlert.source == 'COMMAND_ACK' ||
                  latestAlert.source == 'MAG_CAL_REPORT') {
                // 对于其他消息类型，使用防重复处理机制
                final messageKey =
                    '${latestAlert.timestamp.millisecondsSinceEpoch}_$originalText';
                if (_lastProcessedCompassMessageKey != messageKey) {
                  _lastProcessedCompassMessageKey = messageKey;

                  if (latestAlert.source == 'STATUSTEXT') {
                    // 校准结果只认 MAG_CAL_REPORT 的结构化 cal_status/autosaved；
                    // STATUSTEXT 仅用于失败提示与旋转步骤指引，绝不作为成功依据。
                    final hasCalibrationKeyword =
                        alertText.contains('compass') ||
                            alertText.contains('罗盘') ||
                            alertText.contains('calibrat') ||
                            alertText.contains('校准') ||
                            alertText.contains('mag');
                    final hasFailureKeyword = alertText.contains('失败') ||
                        alertText.contains('fail') ||
                        alertText.contains('unsupported') ||
                        alertText.contains('error');

                    if (hasCalibrationKeyword && hasFailureKeyword) {
                      // 恢复COMPASS_CAL_FIT参数
                      if (_restoreCompassCalFitness &&
                          _previousCompassCalFitness != null) {
                        final fcT =
                            provider.resolveMavlinkAutopilotCommandTarget();
                        final targetSystem = fcT.$1;
                        final targetComponent = fcT.$2;
                        MavlinkCommandBuilder.restoreCompassCalFitness(
                          connectionService,
                          targetSystem,
                          targetComponent,
                          _previousCompassCalFitness,
                        ).then((_) {}).catchError((error) {});
                        _restoreCompassCalFitness = false;
                        _previousCompassCalFitness = null;
                      }

                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) {
                          setState(() {
                            _isCompassCalibrating = false;
                            _compassCalibrationStatus =
                                _t(zh: '校准失败', en: 'Calibration failed');
                            _compassCalibrationStep = 0;
                            _compassCalibrationProgress = 0.0;
                            _compassCalibrationStepMessage = '';
                            _calibrationTimeoutTimer?.cancel();
                          });
                        }
                      });
                    } else if (alertText.contains('rotate') ||
                        alertText.contains('旋转') ||
                        alertText.contains('hold') ||
                        alertText.contains('保持')) {
                      _parseCompassCalibrationStep(originalText, alertText);
                    }
                  } else if (latestAlert.source == 'COMMAND_ACK') {
                    // 处理COMMAND_ACK消息（命令确认）
                    // 关键修复：当收到COMMAND_ACK result=4（FAILED）时，尝试回退策略
                    // 从日志中提取命令ID和结果
                    int? commandId;
                    int? result;

                    // 尝试从消息文本中提取命令ID和结果
                    // 格式：命令执行失败: MAV_CMD_DO_START_MAG_CAL_EXTENDED (42424) - FAILED (result=4)
                    // 或者：命令执行失败: UNKNOWN (42424) - FAILED (result=4)
                    // 首先尝试匹配命令ID（在命令名称后的括号中，通常是3-5位数字）
                    final commandMatch =
                        RegExp(r'\((\d{3,5})\)').firstMatch(originalText);
                    final resultMatch =
                        RegExp(r'result=(\d+)').firstMatch(originalText);

                    if (commandMatch != null) {
                      final matchedId =
                          int.tryParse(commandMatch.group(1) ?? '');
                      // 验证是否是我们期望的命令ID（241, 424, 42424）
                      if (matchedId == 241 ||
                          matchedId == 424 ||
                          matchedId == 42424) {
                        commandId = matchedId;
                      }
                    }
                    if (resultMatch != null) {
                      result = int.tryParse(resultMatch.group(1) ?? '');
                    }

                    // 如果无法从文本提取，使用实际使用的校准方法作为后备
                    if (commandId == null && _actualCalibrationMethod != null) {
                      if (_actualCalibrationMethod == '42424') {
                        commandId = 42424;
                      } else if (_actualCalibrationMethod == '424') {
                        commandId = 424;
                      } else if (_actualCalibrationMethod == '241') {
                        commandId = 241;
                      }
                      debugPrint(
                          '📨 [COMPASS_CAL] 无法从消息文本提取命令ID，使用_actualCalibrationMethod: commandId=$commandId');
                    }

                    // 如果result为null，检查文本中是否包含失败关键词
                    if (result == null) {
                      if (alertText.contains('failed') ||
                          alertText.contains('失败') ||
                          alertText.contains('result=4')) {
                        result = 4;
                      } else if (alertText.contains('unsupported') ||
                          alertText.contains('不支持') ||
                          alertText.contains('result=3')) {
                        result = 3;
                      } else if (alertText.contains('denied') ||
                          alertText.contains('拒绝') ||
                          alertText.contains('result=2')) {
                        result = 2;
                      }
                    }

                    debugPrint(
                        '📨 [COMPASS_CAL] 收到COMMAND_ACK: commandId=$commandId, result=$result, text="$originalText"');

                    // 处理result=4（FAILED）或其他失败情况（result=2,3等），但排除result=1（TEMPORARILY_REJECTED）和result=5（IN_PROGRESS）
                    if (result != null &&
                        result != 0 &&
                        result != 1 &&
                        result != 5 &&
                        commandId != null) {
                      // 检查是否是罗盘校准命令（42424、424或241）
                      if (commandId == 42424 ||
                          commandId == 424 ||
                          commandId == 241) {
                        _recordCompassCalCommandAck(commandId, result);
                        // 执行回退策略：42424 -> 424 -> 241
                        if (commandId == 42424 &&
                            _actualCalibrationMethod == '42424') {
                          // 42424失败，回退到424
                          debugPrint(
                              '🔄 [COMPASS_CAL] 42424命令失败 (result=$result)，自动回退到424命令');
                          _compassCalibrationFallbackTried = true;
                          _actualCalibrationMethod = '424';

                          // 发送424命令
                          final fcT =
                              provider.resolveMavlinkAutopilotCommandTarget();
                          final targetSystem = fcT.$1;
                          final targetComponent = fcT.$2;
                          final parameters = provider.parameters;

                          // 先设置COMPASS_CAL_FIT=100.0
                          MavlinkCommandBuilder.setCompassCalFitness(
                            connectionService,
                            targetSystem,
                            targetComponent,
                            parameters,
                          ).then((previousFitness) {
                            if (previousFitness != null) {
                              _previousCompassCalFitness = previousFitness;
                              _restoreCompassCalFitness = true;
                            }

                            // 发送424命令
                            // 使用用户选择的罗盘
                            final compassList = _getCompassList(parameters);
                            final compassBits =
                                _effectiveCompassCalibrationMask(
                              compassList,
                              _selectedCompassBits,
                            );
                            provider.markCommandSent(424);
                            return MavlinkCommandBuilder
                                .sendCompassCalibrationCommand424(
                              connectionService,
                              targetSystem,
                              targetComponent,
                              compassBits,
                              autoSave: true,
                            );
                          }).then((success) {
                            if (!success) {
                              debugPrint('❌ [COMPASS_CAL] 424命令发送失败（回退方式）');
                              if (mounted) {
                                setState(() {
                                  _isCompassCalibrating = false;
                                  _compassCalibrationStatus = _t(
                                      zh: AppText.ui('校准失败：命令发送失败'),
                                      en: 'Calibration failed: command send failed');
                                  _compassCalibrationStep = 0;
                                  _compassCalibrationProgress = 0.0;
                                  _compassCalibrationStepMessage = '';
                                  _calibrationTimeoutTimer?.cancel();
                                });
                              }
                            } else {
                              debugPrint('✅ [COMPASS_CAL] 424命令已发送（回退方式）');
                              _recordCompassCalCommandIssued(424);
                              // 更新状态消息
                              if (mounted) {
                                setState(() {
                                  _compassCalibrationStepMessage =
                                      AppText.ui('已回退到标准校准方式（424）...');
                                });
                              }
                            }
                          }).catchError((error) {
                            debugPrint('❌ [COMPASS_CAL] 回退到424命令时出错: $error');
                            if (mounted) {
                              setState(() {
                                _isCompassCalibrating = false;
                                _compassCalibrationStatus = AppText.ui('校准failed: 回退命令失败');
                                _compassCalibrationStep = 0;
                                _compassCalibrationProgress = 0.0;
                                _compassCalibrationStepMessage = '';
                                _calibrationTimeoutTimer?.cancel();
                              });
                            }
                          });
                        } else if (commandId == 424 &&
                            (_actualCalibrationMethod == '424' ||
                                _actualCalibrationMethod == '42424')) {
                          // 424失败，回退到241
                          // 无论是否从42424回退，424失败都应该回退到241
                          debugPrint(
                              '🔄 [COMPASS_CAL] 424命令失败 (result=$result)，自动回退到241命令');
                          _compassCalibrationFallbackTried = true;
                          _actualCalibrationMethod = '241';

                          // 恢复COMPASS_CAL_FIT参数（如果之前设置过）
                          final fcT =
                              provider.resolveMavlinkAutopilotCommandTarget();
                          final targetSystem = fcT.$1;
                          final targetComponent = fcT.$2;

                          if (_restoreCompassCalFitness &&
                              _previousCompassCalFitness != null) {
                            MavlinkCommandBuilder.restoreCompassCalFitness(
                              connectionService,
                              targetSystem,
                              targetComponent,
                              _previousCompassCalFitness,
                            ).then((_) {
                              debugPrint(
                                  '✅ [COMPASS_CAL] COMPASS_CAL_FIT参数已恢复（回退到241前）');
                            }).catchError((error) {
                              debugPrint(
                                  '❌ [COMPASS_CAL] COMPASS_CAL_FIT参数恢复失败: $error');
                            });
                            _restoreCompassCalFitness = false;
                            _previousCompassCalFitness = null;
                          }

                          // 发送241命令
                          debugPrint(
                              '🔄 [COMPASS_CAL] 发送回退命令: MAV_CMD_PREFLIGHT_CALIBRATION (241) param2=1.0');
                          provider.markCommandSent(241);
                          final loc241Fallback = AppLocalizations.of(context)!;
                          MavlinkCommandBuilder.sendCompassCalibrationCommand(
                            connectionService,
                            targetSystem,
                            targetComponent,
                          ).then((success) {
                            if (!success) {
                              debugPrint('❌ [COMPASS_CAL] 241命令发送失败（回退方式）');
                              if (mounted) {
                                setState(() {
                                  _isCompassCalibrating = false;
                                  _compassCalibrationStatus =
                                      '${loc241Fallback.compassCalibrationAllFailed}\n\n${_compassCalFailureDiagnosticFooter(loc241Fallback)}';
                                  _compassCalibrationStep = 0;
                                  _compassCalibrationProgress = 0.0;
                                  _compassCalibrationStepMessage = '';
                                  _calibrationTimeoutTimer?.cancel();
                                });
                              }
                            } else {
                              debugPrint('✅ [COMPASS_CAL] 241命令已发送（回退方式）');
                              _recordCompassCalCommandIssued(241);
                              // 更新状态消息
                              if (mounted) {
                                setState(() {
                                  _compassCalibrationStepMessage =
                                      AppText.ui('已回退到基础校准方式（241）...');
                                });
                              }
                            }
                          }).catchError((error) {
                            debugPrint('❌ [COMPASS_CAL] 回退到241命令时出错: $error');
                            if (mounted) {
                              setState(() {
                                _isCompassCalibrating = false;
                                _compassCalibrationStatus = AppText.ui('校准failed: 回退命令失败');
                                _compassCalibrationStep = 0;
                                _compassCalibrationProgress = 0.0;
                                _compassCalibrationStepMessage = '';
                                _calibrationTimeoutTimer?.cancel();
                              });
                            }
                          });
                        } else if (commandId == 241) {
                          // 241失败，显示失败（已经尝试了所有回退方式）
                          debugPrint(
                              '❌ [COMPASS_CAL] 241命令失败 (result=$result)，所有回退方式都已尝试');
                          if (mounted) {
                            final loc = AppLocalizations.of(context)!;
                            setState(() {
                              _isCompassCalibrating = false;
                              _compassCalibrationStatus =
                                  _buildCompassTerminalFailureStatus(loc);
                              _compassCalibrationStep = 0;
                              _compassCalibrationProgress = 0.0;
                              _compassCalibrationStepMessage = '';
                              _calibrationTimeoutTimer?.cancel();
                            });
                          }
                        } else if (_compassCalibrationFallbackTried) {
                          // 如果已经尝试过回退，但命令ID不在预期范围内，显示失败
                          debugPrint(
                              '❌ [COMPASS_CAL] 已尝试回退，但命令仍失败: commandId=$commandId, result=$result');
                          if (mounted) {
                            final loc = AppLocalizations.of(context)!;
                            setState(() {
                              _isCompassCalibrating = false;
                              _compassCalibrationStatus =
                                  '${loc.compassCalibrationAllCommandsFailed}\n\n${_compassCalFailureDiagnosticFooter(loc)}';
                              _compassCalibrationStep = 0;
                              _compassCalibrationProgress = 0.0;
                              _compassCalibrationStepMessage = '';
                              _calibrationTimeoutTimer?.cancel();
                            });
                          }
                        }
                      }
                    } else if (result == 5) {
                      // result=5 (IN_PROGRESS) 表示命令正在执行，继续等待
                      debugPrint(
                          'ℹ️ [COMPASS_CAL] 命令正在执行中 (result=5)，继续等待: commandId=$commandId');
                      // 不处理，继续等待MAG_CAL_PROGRESS消息
                    } else if (result == 1) {
                      // result=1 (TEMPORARILY_REJECTED) 表示暂时被拒绝，继续等待
                      debugPrint(
                          '⚠️ [COMPASS_CAL] 命令暂时被拒绝 (result=1)，等待STATUSTEXT消息: commandId=$commandId');
                      // 不处理，等待STATUSTEXT消息
                    }
                  } else if (latestAlert.source == 'MAG_CAL_REPORT') {
                    // 校准结果只认 MAG_CAL_REPORT 的结构化字段：
                    // cal_status==4 且 autosaved==1 才算真正成功（全部选中槽位都保存）。
                    final report = latestAlert.compassCalReport;
                    if (report != null) {
                      final reportSlot = report.compassId;
                      final belongsToSession = reportSlot >= 0 &&
                          reportSlot < kCompassSlotCount &&
                          (_calibrationCompassBits == 0 ||
                              (_calibrationCompassBits & (1 << reportSlot)) != 0);

                      if (belongsToSession) {
                        if (report.isSuccess) {
                          if (report.autosaved == 1) {
                            _compassSavedSlots.add(reportSlot);
                            final expected = _compassExpectedSlots;
                            final allSaved = expected.isNotEmpty &&
                                expected.every(_compassSavedSlots.contains);
                            if (allSaved) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted && _isCompassCalibrating) {
                                  debugPrint(
                                      '✅ [COMPASS_CAL] 全部选中罗盘已保存: slots=${_compassSavedSlots.toList()}');
                                  _completeCompassCalibrationSuccess(
                                      provider, connectionService);
                                }
                              });
                            } else {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted && _isCompassCalibrating) {
                                  setState(() {
                                    _compassCalibrationStepMessage = _t(
                                      zh: '罗盘${reportSlot + 1}校准结果已保存，等待其余罗盘...',
                                      en: 'Compass ${reportSlot + 1} saved, waiting for others...',
                                    );
                                  });
                                }
                              });
                            }
                          } else if (!_compassAcceptCommandSent) {
                            // autosaved==0：飞控尚未写入参数，必须发 42425 确认保存；
                            // 确认前绝不显示“校准成功”。
                            _compassAcceptCommandSent = true;
                            debugPrint(
                                '⚠️ [COMPASS_CAL] MAG_CAL_REPORT autosaved=0，发送 DO_ACCEPT_MAG_CAL(42425) 确认保存');
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted && _isCompassCalibrating) {
                                setState(() {
                                  _compassCalibrationStatus = _t(
                                    zh: '校准完成，正在确认保存...',
                                    en: 'Calibration complete, confirming save...',
                                  );
                                  _compassCalibrationStepMessage = '';
                                });
                              }
                            });
                            final fcT = provider
                                .resolveMavlinkAutopilotCommandTarget();
                            MavlinkCommandBuilder
                                .sendAcceptCompassCalibrationCommand(
                              connectionService,
                              fcT.$1,
                              fcT.$2,
                              _calibrationCompassBits,
                              useExtendedId: true,
                            ).then((accepted) {
                              if (accepted) return;
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!mounted || !_isCompassCalibrating) return;
                                _failCompassCalibration(
                                  zh: '校准结果确认保存失败',
                                  en:
                                      'Failed to confirm compass calibration save',
                                );
                              });
                            }).catchError((error) {
                              debugPrint('❌ [COMPASS_CAL] 发送 ACCEPT 失败: $error');
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!mounted || !_isCompassCalibrating) return;
                                _failCompassCalibration(
                                  zh: '校准结果确认保存失败',
                                  en:
                                      'Failed to confirm compass calibration save',
                                );
                              });
                            });
                          }
                        } else if (report.isFailure) {
                          debugPrint(
                              '❌ [COMPASS_CAL] MAG_CAL_REPORT 失败: cal_status=${report.calStatus}, autosaved=${report.autosaved}');
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (!mounted || !_isCompassCalibrating) return;
                            _failCompassCalibration(
                              zh: '校准失败',
                              en: 'Calibration failed',
                              detail: 'cal_status=${report.calStatus}',
                            );
                          });
                        }
                      }
                    } else if (alertText.contains('失败') ||
                        alertText.contains('fail')) {
                      // 旧缓存/无结构化数据时只允许判失败，绝不按文本判成功
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted || !_isCompassCalibrating) return;
                        _failCompassCalibration(
                          zh: '校准失败',
                          en: 'Calibration failed',
                        );
                      });
                    }
                  } // 关闭 if (latestAlert.source == 'MAG_CAL_REPORT')
                } // 关闭 if (_lastProcessedCompassMessageKey != messageKey)
              } // 关闭 else (对于其他消息类型)
            } // 关闭 if (calibrationAlerts.isNotEmpty)
          } // 关闭 if (_isCompassCalibrating && alertService.alertHistory.isNotEmpty)

          // 更新罗盘设备信息（任意槽位，优先使用实际检测列表）
          final parameters = provider.parameters;
          if (parameters.isNotEmpty) {
            final detectedCompasses = _getCompassList(parameters);
            if (detectedCompasses.isNotEmpty) {
              final compassName = detectedCompasses.first['name'] as String;
              if (compassName != _compassDeviceId) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    setState(() {
                      _compassDeviceId = compassName;
                    });
                  }
                });
              }
            }
          }

          return _calibrationTabScroll(
            child: FcSettingsSectionCard(
              title: localizations.compassCalibration,
              icon: Icons.explore,
              accentColor: AgcStatus.info,
              margin: EdgeInsets.zero,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!_isCompassCalibrating) ...[
                      Text(
                        '${localizations.calibration}: ${_getCompassCalibrationSummary(localizations, provider.parameters)}',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: AgcType.bodySmall,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    // 状态显示（仅显示本次校准流程状态；空闲且未开始时隐藏）
                    if (_isCompassCalibrating ||
                        _compassCalibrationStatus != localizations.notStarted)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _isCompassCalibrating
                              ? AgcStatus.info.withOpacity(0.2)
                              : _compassCalibrationStatus.contains('成功')
                                  ? AgcStatus.success.withOpacity(0.2)
                                  : _compassCalibrationStatus.contains('失败')
                                      ? AgcStatus.danger.withOpacity(0.2)
                                      : AgcSpaceColors.textTertiary
                                          .withOpacity(0.2),
                          borderRadius: BorderRadius.circular(AgcRadius.sm),
                          border: Border.all(
                            color: _isCompassCalibrating
                                ? AgcStatus.info.withOpacity(0.5)
                                : _compassCalibrationStatus.contains('成功')
                                    ? AgcStatus.success.withOpacity(0.5)
                                    : _compassCalibrationStatus.contains('失败')
                                        ? AgcStatus.danger.withOpacity(0.5)
                                        : AgcSpaceColors.textTertiary
                                            .withOpacity(0.5),
                            width: 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _isCompassCalibrating
                                      ? Icons.sync
                                      : _compassCalibrationStatus.contains('成功')
                                          ? Icons.check_circle
                                          : _compassCalibrationStatus
                                                  .contains('失败')
                                              ? Icons.error
                                              : Icons.info,
                                  color: _isCompassCalibrating
                                      ? AgcStatus.info
                                      : _compassCalibrationStatus.contains('成功')
                                          ? AgcStatus.success
                                          : _compassCalibrationStatus
                                                  .contains('失败')
                                              ? AgcStatus.danger
                                              : AgcSpaceColors.textTertiary,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${localizations.statusColon}$_compassCalibrationStatus',
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            if (_isCompassCalibrating) ...[
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: AgcStatus.info.withOpacity(0.3),
                                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                                    ),
                                    child: Text(
                                      _compassCalibrationProgress > 0
                                          ? '${_compassCalibrationProgress.toInt()}%'
                                          : (_compassCalibrationStep > 0
                                              ? '${localizations.compassCalibrationStep} $_compassCalibrationStep / 2'
                                              : localizations
                                                  .compassCalibrationPreparing),
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface,
                                        fontSize: AgcType.bodySmall,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: LinearProgressIndicator(
                                      value: _compassCalibrationProgress > 0
                                          ? _compassCalibrationProgress / 100.0
                                          : (_compassCalibrationStep > 0
                                              ? _compassCalibrationStep / 2.0
                                              : 0.0),
                                      backgroundColor: Theme.of(context)
                                          .colorScheme
                                          .outlineVariant
                                          .withValues(alpha: 0.3),
                                      valueColor:
                                          const AlwaysStoppedAnimation<Color>(
                                              AgcStatus.info),
                                      minHeight: 6,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    // 步骤说明
                    if (_isCompassCalibrating &&
                        _compassCalibrationStepMessage.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AgcStatus.warning.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(AgcRadius.sm),
                          border: Border.all(
                            color: AgcStatus.warning.withOpacity(0.5),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.info_outline,
                              color: AgcStatus.warning,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    localizations.currentStep,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      fontSize: AgcType.bodySmall,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _compassCalibrationStepMessage,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      fontSize: AgcType.bodySmall,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    _buildCompassMasterEnableCard(provider, connectionService),
                    const SizedBox(height: 12),
                    // 罗盘列表 + 磁偏角/指南针配置（宽屏两列，窄屏单列）
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth > 700;
                        final leftWidth = isWide
                            ? (constraints.maxWidth - 16) / 2
                            : constraints.maxWidth;
                        final rightWidth = isWide
                            ? (constraints.maxWidth - 16) / 2
                            : constraints.maxWidth;

                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: leftWidth,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildCompassListCard(
                                      provider, connectionService),
                                  if (!isWide) ...[
                                    const SizedBox(height: 12),
                                    _buildMagneticDeclinationCard(
                                        provider, connectionService),
                                    const SizedBox(height: 12),
                                    _buildCompassConfigurationCard(
                                        provider, connectionService),
                                  ],
                                ],
                              ),
                            ),
                            if (isWide) ...[
                              const SizedBox(width: 16),
                              SizedBox(
                                width: rightWidth,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildMagneticDeclinationCard(
                                        provider, connectionService),
                                    const SizedBox(height: 12),
                                    _buildCompassConfigurationCard(
                                        provider, connectionService),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    // 校准说明和开始按钮
                    if (!_isCompassCalibrating) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(AgcRadius.sm),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          localizations
                                              .compassCalibrationInstructions,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                            fontSize: AgcType.bodySmall,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      // 六面旋转 3D 示意，纯教学演示，不要求已连接设备。
                                      TextButton.icon(
                                        onPressed: () =>
                                            showCompassCalibrationDemoDialog(
                                          context,
                                          mavType: provider
                                              .telemetryData.mavType,
                                        ),
                                        icon: const Icon(
                                            Icons.view_in_ar_outlined,
                                            size: 16),
                                        label: Text(
                                          _t(
                                              zh: '校准示意',
                                              en: '3D guide'),
                                          style: const TextStyle(fontSize: AgcType.bodySmall),
                                        ),
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 4),
                                          minimumSize: Size.zero,
                                          tapTargetSize: MaterialTapTargetSize
                                              .shrinkWrap,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    localizations
                                        .compassCalibrationInstructionsContent,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                      fontSize: AgcType.bodySmall,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  CompassCalibrationPoseStrip(
                                    mavType:
                                        provider.telemetryData.mavType,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 120,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ElevatedButton.icon(
                                  onPressed:
                                      isConnected && !_isCompassCalibrating
                                          ? () {
                                              _startCompassCalibration(
                                                  provider, connectionService);
                                            }
                                          : null,
                                  icon: const Icon(Icons.explore),
                                  label: Text(localizations.startCalibration),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _isCompassCalibrating
                                        ? AgcSpaceColors.textTertiary
                                        : AgcStatus.success,
                                    foregroundColor:
                                        Theme.of(context).colorScheme.onPrimary,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 12),
                                    elevation: 2,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ElevatedButton.icon(
                                  onPressed: isConnected &&
                                          !_isCompassCalibrating
                                      ? () =>
                                          _confirmAndRebootFlightControllerFromCompassTab(
                                            provider,
                                            connectionService,
                                          )
                                      : null,
                                  icon: const Icon(Icons.restart_alt),
                                  label: Text(
                                      localizations.rebootFlightController),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor:
                                        isConnected && !_isCompassCalibrating
                                            ? Colors.deepOrange.shade700
                                            : AgcSpaceColors.textTertiary,
                                    foregroundColor:
                                        Theme.of(context).colorScheme.onPrimary,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 12),
                                    elevation: 2,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                    // 取消按钮（校准中仍可查看 3D 六面示意）
                    if (_isCompassCalibrating) ...[
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () =>
                              showCompassCalibrationDemoDialog(
                            context,
                            mavType: provider.telemetryData.mavType,
                          ),
                          icon: const Icon(Icons.view_in_ar_outlined,
                              size: 16),
                          label: Text(
                            _t(
                                zh: '查看 3D 校准示意',
                                en: 'View 3D calibration guide'),
                            style: const TextStyle(fontSize: AgcType.bodySmall),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => _cancelCompassCalibration(
                              provider, connectionService),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AgcStatus.danger,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          child: Text(
                            localizations.cancelCalibration,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onPrimary,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildAirspeedCalibration() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final connectionService = ConnectionService();
    final isConnected = connectionService.isConnected;
    final alertService = provider.alertService;

    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: alertService,
        builder: (context, child) {
          // 在 ListenableBuilder 的 builder 中也需要 localizations
          final localizations = AppLocalizations.of(context)!;
          final ColorScheme glass = Theme.of(context).colorScheme;
          final parameters = provider.parameters;
          final arspdType = parameters['ARSPD_TYPE']?.toInt() ?? 0;
          final arspdPin = parameters['ARSPD_PIN']?.toInt() ?? -1;
          final arspdBus = parameters['ARSPD_BUS']?.toInt() ?? 1;
          final arspdRatio = parameters['ARSPD_RATIO']?.toDouble() ?? 2.0;
          final arspdOffset = parameters['ARSPD_OFFSET']?.toDouble() ?? 0.0;
          final arspdSkipCal =
              (parameters['ARSPD_SKIP_CAL']?.toInt() ?? 0) == 1;
          final arspdAutoCal = (parameters['ARSPD_AUTOCAL']?.toInt() ?? 0) == 1;
          final arspdWindMax = parameters['ARSPD_WIND_MAX']?.toDouble() ?? 0.0;
          final arspdWindWarn =
              parameters['ARSPD_WIND_WARN']?.toDouble() ?? 0.0;
          final arspdUse = parameters['ARSPD_USE']?.toInt() ?? 0;
          final arspdEnable = (parameters['ARSPD_ENABLE']?.toInt() ?? 0) == 1;
          final isEnabled = arspdEnable || arspdUse > 0;
          final contentWidth = MediaQuery.sizeOf(context).width;
          final narrow = FcSettingsUi.isLayoutNarrow(context);
          final isDesktop = !narrow && contentWidth >= 900;
          final isTablet = !narrow && contentWidth >= 600 && contentWidth < 900;
          // 检查最新的警报消息，判断校准状态
          if (_isAirspeedCalibrating && alertService.alertHistory.isNotEmpty) {
            final now = DateTime.now();
            final calibrationAlerts = alertService.alertHistory.where((alert) {
              final timeDiff = now.difference(alert.timestamp);
              if (timeDiff.inSeconds > 30) {
                return false;
              }
              final alertText = alert.text.toLowerCase();
              return alert.source == 'COMMAND_ACK' ||
                  alert.source == 'STATUSTEXT' ||
                  alertText.contains('calibrat') ||
                  alertText.contains('校准') ||
                  alertText.contains('airspeed') ||
                  alertText.contains('空速') ||
                  alertText.contains('arspd');
            }).toList();

            if (calibrationAlerts.isNotEmpty) {
              final latestAlert = calibrationAlerts.last;
              final alertText = latestAlert.text.toLowerCase();
              final originalText = latestAlert.text;

              // 处理COMMAND_ACK响应
              if (latestAlert.source == 'COMMAND_ACK') {
                if (alertText.contains('accepted') ||
                    alertText.contains('成功') ||
                    alertText.contains('accept')) {
                  // 命令被接受，继续等待校准完成
                } else if (alertText.contains('temporarily_rejected') ||
                    alertText.contains('暂时拒绝')) {
                  // 暂时拒绝，不判定为失败
                } else if (alertText.contains('in_progress') ||
                    alertText.contains('进行中') ||
                    (originalText.contains('result=5') ||
                        originalText.contains('IN_PROGRESS'))) {
                  // IN_PROGRESS，继续等待
                } else if (alertText.contains('denied') ||
                    alertText.contains('拒绝') ||
                    alertText.contains('unsupported') ||
                    alertText.contains('不支持') ||
                    (alertText.contains('failed') &&
                        !alertText.contains('temporarily')) ||
                    (alertText.contains('失败') && !alertText.contains('暂时'))) {
                  // 防重复处理
                  if (_lastProcessedAirspeedCommandAck == originalText) {
                    // 跳过重复处理
                  } else {
                    _lastProcessedAirspeedCommandAck = originalText;

                    // 如果是UNSUPPORTED且命令是241，尝试回退策略
                    // 注意：初始命令已经使用了param6=2.0，如果失败，应该尝试param3=1.0
                    if ((alertText.contains('unsupported') ||
                            alertText.contains('不支持')) &&
                        originalText.contains('241')) {
                      // 回退策略：param6=2.0（已失败）-> param3=1.0
                      if (!_airspeedCalibrationFallbackTried) {
                        // 尝试回退方式：param3=1.0（会同时校准气压计和空速计）
                        _airspeedCalibrationFallbackTried = true;

                        WidgetsBinding.instance.addPostFrameCallback((_) async {
                          if (mounted && _isAirspeedCalibrating) {
                            await Future.delayed(
                                const Duration(milliseconds: 500));

                            if (mounted && _isAirspeedCalibrating) {
                              final fcT = provider
                                  .resolveMavlinkAutopilotCommandTarget();
                              final targetSystem = fcT.$1;
                              final targetComponent = fcT.$2;

                              debugPrint(
                                  '🔄 [AIRSPEED_CAL] param6=2.0失败，尝试回退方式：param3=1.0（气压计和空速计校准）');
                              final success = await MavlinkCommandBuilder
                                  .sendAirspeedCalibrationCommandFallback2(
                                connectionService,
                                targetSystem,
                                targetComponent,
                              );

                              if (!success) {
                                setState(() {
                                  _isAirspeedCalibrating = false;
                                  _airspeedCalibrationStatus = _t(
                                      zh: AppText.ui('校准失败：命令发送失败（回退方式）'),
                                      en: 'Calibration failed: command send failed (fallback)');
                                  _calibrationTimeoutTimer?.cancel();
                                });
                              }
                            }
                          }
                        });
                      } else {
                        // 所有回退方式都尝试过了，最终失败
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) {
                            setState(() {
                              _isAirspeedCalibrating = false;
                              _airspeedCalibrationStatus = _t(
                                  zh: '校准失败：飞控不支持空速计校准命令\n\n已尝试：\n1. param6=2.0（空速计校准）\n2. param3=1.0（气压计和空速计校准）\n\n建议：\n1. 检查飞控固件版本\n2. 确认空速计已正确连接\n3. 检查 ARSPD_ENABLE 参数是否已启用',
                                  en: 'Calibration failed: FC does not support airspeed calibration command.\n\nTried:\n1. param6=2.0 (airspeed calibration)\n2. param3=1.0 (barometer + airspeed calibration)\n\nSuggestions:\n1. Check FC firmware version\n2. Ensure airspeed sensor is connected\n3. Verify ARSPD_ENABLE is enabled');
                              _calibrationTimeoutTimer?.cancel();
                            });
                          }
                        });
                      }
                    } else {
                      // 其他失败情况
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) {
                          setState(() {
                            _isAirspeedCalibrating = false;
                            _airspeedCalibrationStatus = _t(
                                zh: AppText.ui('校准失败：飞控拒绝了空速计校准命令'),
                                en: 'Calibration failed: FC rejected airspeed calibration command');
                            _calibrationTimeoutTimer?.cancel();
                          });
                        }
                      });
                    }
                  }
                }
              }

              // 处理STATUSTEXT消息
              if (latestAlert.source == 'STATUSTEXT') {
                // 辅助函数：检查是否包含校准完成关键词
                bool isCalibrationComplete(String text) {
                  final lowerText = text.toLowerCase();
                  return (lowerText.contains('complete') &&
                          !lowerText.contains('not complete') &&
                          !lowerText.contains('incomplete')) ||
                      (lowerText.contains('完成') &&
                          !lowerText.contains('未完成') &&
                          !lowerText.contains('不完成')) ||
                      (lowerText.contains('success') &&
                          !lowerText.contains('not success') &&
                          !lowerText.contains('unsuccessful')) ||
                      (lowerText.contains('成功') &&
                          !lowerText.contains('不成功')) ||
                      lowerText.contains('calibrated');
                }

                // 辅助函数：检查历史消息中是否有气压计校准完成
                bool hasBarometerCalibrationComplete() {
                  return alertService.alertHistory.any((alert) {
                    final text = alert.text.toLowerCase();
                    return text.contains('barometer') &&
                        isCalibrationComplete(text);
                  });
                }

                // 辅助函数：检查历史消息中是否有空速计校准完成
                bool hasAirspeedCalibrationComplete() {
                  return alertService.alertHistory.any((alert) {
                    final text = alert.text.toLowerCase();
                    return text.contains('airspeed') &&
                        !text.contains('barometer') &&
                        !text.contains('compass') &&
                        !text.contains('mag') &&
                        isCalibrationComplete(text);
                  });
                }

                // 检查气压计校准完成消息（param3=1会同时触发气压计校准）
                if (alertText.contains('barometer') &&
                    isCalibrationComplete(alertText)) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _isAirspeedCalibrating) {
                      final airspeedComplete = hasAirspeedCalibrationComplete();
                      if (airspeedComplete) {
                        setState(() {
                          _isAirspeedCalibrating = false;
                          _airspeedCalibrationStatus = _t(
                              zh: AppText.ui('校准成功（空速计和气压计）'),
                              en: 'Calibration succeeded (airspeed and barometer)');
                          _calibrationTimeoutTimer?.cancel();
                          // 延迟刷新参数，给用户一些时间来处理
                          Future.delayed(const Duration(milliseconds: 500), () {
                            if (mounted) {
                              provider.requestParamsForFcUi(
                                  FcSettingsScreenId.calibration);
                            }
                          });
                        });
                      }
                    }
                  });
                }

                // 检查空速计校准成功消息
                final bool isAirspeedCalibration =
                    alertText.contains('airspeed') &&
                        !alertText.contains('barometer') &&
                        !alertText.contains('compass') &&
                        !alertText.contains('mag');

                if (isAirspeedCalibration && isCalibrationComplete(alertText)) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _isAirspeedCalibrating) {
                      final barometerComplete =
                          hasBarometerCalibrationComplete();
                      setState(() {
                        _isAirspeedCalibrating = false;
                        _airspeedCalibrationStatus = barometerComplete
                            ? _t(
                                zh: AppText.ui('校准成功（空速计和气压计）'),
                                en: 'Calibration succeeded (airspeed and barometer)')
                            : _t(zh: '校准成功', en: 'Calibration succeeded');
                        _calibrationTimeoutTimer?.cancel();
                        // 延迟刷新参数，给用户一些时间来处理
                        Future.delayed(const Duration(milliseconds: 500), () {
                          if (mounted) {
                            provider.requestParamsForFcUi(
                                FcSettingsScreenId.calibration);
                          }
                        });
                      });
                    }
                  });
                } else if (alertText.contains('failed') ||
                    alertText.contains('失败') ||
                    alertText.contains('error') ||
                    alertText.contains('Error')) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      setState(() {
                        _isAirspeedCalibrating = false;
                        _airspeedCalibrationStatus =
                            _t(zh: '校准失败', en: 'Calibration failed');
                        _calibrationTimeoutTimer?.cancel();
                      });
                    }
                  });
                }
              }
            }
          }

          return _calibrationTabScroll(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                border: Border.all(
                  color: Theme.of(context)
                      .colorScheme
                      .outlineVariant
                      .withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 校准流程状态（进行中/成功/失败时显示；启用与否见下方「Use airspeed sensor」）
                  if (_isAirspeedCalibrating ||
                      _airspeedCalibrationStatus !=
                          localizations.notStarted) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: _isAirspeedCalibrating
                            ? AgcStatus.info.withOpacity(0.2)
                            : _airspeedCalibrationStatus.contains('成功')
                                ? AgcStatus.success.withOpacity(0.2)
                                : _airspeedCalibrationStatus.contains('失败')
                                    ? AgcStatus.danger.withOpacity(0.2)
                                    : AgcSpaceColors.textTertiary
                                        .withOpacity(0.2),
                        borderRadius: BorderRadius.circular(AgcRadius.sm),
                        border: Border.all(
                          color: _isAirspeedCalibrating
                              ? AgcStatus.info.withOpacity(0.5)
                              : _airspeedCalibrationStatus.contains('成功')
                                  ? AgcStatus.success.withOpacity(0.5)
                                  : _airspeedCalibrationStatus.contains('失败')
                                      ? AgcStatus.danger.withOpacity(0.5)
                                      : AgcSpaceColors.textTertiary
                                          .withOpacity(0.5),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _isAirspeedCalibrating
                                ? Icons.sync
                                : _airspeedCalibrationStatus.contains('成功')
                                    ? Icons.check_circle
                                    : _airspeedCalibrationStatus.contains('失败')
                                        ? Icons.error
                                        : Icons.info,
                            color: _isAirspeedCalibrating
                                ? AgcStatus.info
                                : _airspeedCalibrationStatus.contains('成功')
                                    ? AgcStatus.success
                                    : _airspeedCalibrationStatus.contains('失败')
                                        ? AgcStatus.danger
                                        : AgcSpaceColors.textTertiary,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${localizations.statusColon}$_airspeedCalibrationStatus',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  _buildAirspeedHardwareStatusStrip(
                      parameters, glass, localizations),
                  const SizedBox(height: 12),
                  !FcSettingsUi.isLayoutNarrow(context, breakpoint: 600)
                      ? _buildAirspeedTwoColumnLayout(
                          parameters,
                          provider,
                          connectionService,
                          glass,
                          isDesktop,
                          isEnabled,
                          arspdType,
                          arspdPin,
                          arspdBus,
                          arspdRatio,
                          arspdOffset,
                          arspdSkipCal,
                          arspdAutoCal,
                          arspdWindMax,
                          arspdWindWarn,
                          isConnected,
                          localizations,
                        )
                      : _buildAirspeedSingleColumnLayout(
                          parameters,
                          provider,
                          connectionService,
                          glass,
                          isEnabled,
                          arspdType,
                          arspdPin,
                          arspdBus,
                          arspdRatio,
                          arspdOffset,
                          arspdSkipCal,
                          arspdAutoCal,
                          arspdWindMax,
                          arspdWindWarn,
                          isConnected,
                          localizations,
                        ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRemoteControlCalibration() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final localizations = AppLocalizations.of(context)!;

    _scheduleRcPanelSetup(provider);

    return AbsorbPointer(
      absorbing: _isSaving,
      child: Opacity(
        opacity: _isSaving ? 0.6 : 1.0,
        child: _calibrationTabScroll(
          child: FcSettingsSectionCard(
            title: localizations.rcSettings,
            icon: Icons.radio_button_checked,
            accentColor: AgcStatus.warning,
            margin: EdgeInsets.zero,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _RcChannelBarsPanel(
                    isPanelActive: widget.isPanelActive,
                    builder: (p, rcChannels) {
                      final narrow = _isRcLayoutNarrow(context);
                      if (narrow) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildChannels1To4Left(p, rcChannels),
                            const SizedBox(height: 12),
                            _buildChannels5To16Layout(
                              p,
                              rcChannels,
                              singleColumn: true,
                            ),
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 1,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildChannels1To4Left(p, rcChannels),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 1,
                            child: _buildChannels5To16Layout(p, rcChannels),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  if (!_isRcCalibrating) ...[
                    ElevatedButton(
                      onPressed: () => _startRcCalibration(provider),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AgcStatus.warning,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      child: Text(
                        _t(zh: '开始校准', en: 'Start Calibration'),
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AgcStatus.info.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: AgcStatus.info.withOpacity(0.3),
                          width: 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.info_outline,
                                  color: AgcStatus.info, size: 16),
                              SizedBox(width: 6),
                            ],
                          ),
                          Text(
                            localizations.rcCalibrationInstructions,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: AgcType.bodySmall,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${localizations.rcCalibrationInstruction1}\n'
                            '${localizations.rcCalibrationInstruction2}\n'
                            '${localizations.rcCalibrationInstruction3}',
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: 11,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    Builder(
                      builder: (context) {
                        final narrow = _isRcLayoutNarrow(context);
                        final showSave =
                            _rcCalibrationPhase == 'recording_minmax' ||
                                _rcCalibrationPhase == 'completed';
                        final saveButton = showSave
                            ? ElevatedButton(
                                onPressed: _isSaving
                                    ? null
                                    : () =>
                                        _saveRcCalibrationDirectly(provider),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _isSaving
                                      ? AgcSpaceColors.textTertiary
                                      : AgcStatus.success,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (_isSaving) ...[
                                      SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                            Theme.of(context)
                                                .colorScheme
                                                .onPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    Text(
                                      _isSaving
                                          ? localizations.saving
                                          : localizations.saveCalibration,
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onPrimary,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : null;
                        final cancelButton = ElevatedButton(
                          onPressed:
                              _isSaving ? null : () => _cancelRcCalibration(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _isSaving
                                ? AgcSpaceColors.textTertiary
                                : AgcStatus.danger,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          child: Text(
                            _t(zh: '取消', en: 'Cancel'),
                            style: const TextStyle(fontSize: 14),
                          ),
                        );
                        if (narrow) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (saveButton != null) ...[
                                saveButton,
                                const SizedBox(height: 8),
                              ],
                              cancelButton,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            if (saveButton != null) ...[
                              Expanded(child: saveButton),
                              const SizedBox(width: 12),
                            ],
                            Expanded(child: cancelButton),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    if (_rcCalibrationPhase == 'recording_minmax')
                      Container(
                        padding: const EdgeInsets.all(12),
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
                            const Icon(Icons.warning_amber_rounded,
                                color: AgcStatus.warning, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _t(
                                    zh: AppText.ui('记录中：请将所有摇杆和开关拨到极限位置，直到红色边界到达两端'),
                                    en: 'Recording: move all sticks and switches to their limits until red boundary reaches the edges'),
                                style: TextStyle(
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================
  // 加速度计校准辅助方法
  // ============================================

  /// 开始加速度计校准
  Future<void> _startAccelerometerCalibration(
    TelemetryProvider provider,
    ConnectionService connectionService,
  ) async {
    final telemetryData = provider.telemetryData;

    // 检查飞控是否已解锁
    if (telemetryData.isArmed) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(AppLocalizations.of(context)!.cannotCalibrate),
            content: Text(AppLocalizations.of(context)!
                .flightControlArmedCannotCalibrate),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.ok),
              ),
            ],
          ),
        );
      }
      return;
    }

    // 检查连接状态
    if (!connectionService.isConnected) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(AppLocalizations.of(context)!.cannotCalibrate),
            content:
                Text(AppLocalizations.of(context)!.notConnectedCannotCalibrate),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.ok),
              ),
            ],
          ),
        );
      }
      return;
    }

    // 确认对话框
    final calibrationModeText =
        _isSixPointCalibrationMode() ? '6面校准（精度最高，需要6个位置）' : AppText.ui('水平校准（只需1个位置）');
    final modeLabel = _currentCalibrationModeLabel();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!
            .confirmAccelerometerCalibration(modeLabel)),
        content: Text(AppLocalizations.of(context)!
            .startAccelerometerCalibration(modeLabel, calibrationModeText)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context)!.confirm),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    if (!mounted) return;
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    setState(() {
      _isAccelCalibrating = true;
      _accelCalStepConfirmPending = false;
      _lastProcessedAccelAlertKey = null;
      _accelCalVehiclePos = null;
      _accelCalibrationStatus = _t(
          zh: '${_currentCalibrationModeLabel()}${AppText.ui(' 进行中...')}',
          en: '${_currentCalibrationModeLabel()} in progress...');
      _accelCalibrationStep = 0;
      _accelCalibrationStepMessage = _isSixPointCalibrationMode()
          ? _t(
              zh: AppText.ui('等待飞控指示摆放姿态…'),
              en: 'Waiting for flight controller placement prompt…')
          : _t(
              zh: AppText.ui('请将飞行器前面朝上水平放置并保持静止'),
              en: 'Place the vehicle level (front side up) and keep still');
      _canConfirmCurrentStep = false;
      _accelCalibrationStepCompleted = List.filled(7, false);
    });

    provider.markCommandSent(241);

    bool success;
    if (_isSixPointCalibrationMode()) {
      success =
          await MavlinkCommandBuilder.sendAccelerometer6FaceCalibrationCommand(
        connectionService,
        targetSystem,
        targetComponent,
      );
    } else {
      success =
          await MavlinkCommandBuilder.sendAccelerometerLevelCalibrationCommand(
        connectionService,
        targetSystem,
        targetComponent,
      );
    }

    if (!success) {
      if (_accelCalibrationRetryCount < _maxCalibrationRetries) {
        _accelCalibrationRetryCount++;
        await Future.delayed(const Duration(milliseconds: 500));
        final retrySuccess = _isSixPointCalibrationMode()
            ? await MavlinkCommandBuilder
                .sendAccelerometer6FaceCalibrationCommand(
                connectionService,
                targetSystem,
                targetComponent,
              )
            : await MavlinkCommandBuilder
                .sendAccelerometerLevelCalibrationCommand(
                connectionService,
                targetSystem,
                targetComponent,
              );

        if (!mounted) return;
        if (!retrySuccess) {
          setState(() {
            _isAccelCalibrating = false;
            _accelCalibrationStatus = _t(
                zh: '${_accelCalibrationMode}${AppText.ui('失败：命令发送失败（已重试 ')}${_accelCalibrationRetryCount}${AppText.ui(' 次）')}',
                en: '${_accelCalibrationMode} failed: command send failed (retried $_accelCalibrationRetryCount times)');
            _accelCalibrationStep = 0;
            _accelCalibrationStepMessage = '';
            _accelCalibrationRetryCount = 0;
          });
          return;
        }
      } else {
        setState(() {
          _isAccelCalibrating = false;
          _accelCalibrationStatus = _t(
              zh: '${_accelCalibrationMode}${AppText.ui('失败：命令发送失败（已重试 ')}${_maxCalibrationRetries}${AppText.ui(' 次）')}',
              en: '${_accelCalibrationMode} failed: command send failed (retried $_maxCalibrationRetries times)');
          _accelCalibrationStep = 0;
          _accelCalibrationStepMessage = '';
          _accelCalibrationRetryCount = 0;
        });
        return;
      }
    } else {
      _accelCalibrationRetryCount = 0;
    }

    // 设置超时定时器
    final timeoutSeconds = _isSixPointCalibrationMode() ? 180 : 30;
    _calibrationTimeoutTimer?.cancel();
    _calibrationTimeoutTimer = Timer(Duration(seconds: timeoutSeconds), () {
      if (mounted && _isAccelCalibrating) {
        // 关键修复：超时后发送重置命令，退出飞控的校准流程
        if (connectionService.isConnected) {
          final fcT = provider.resolveMavlinkAutopilotCommandTarget();
          final targetSystem = fcT.$1;
          final targetComponent = fcT.$2;

          debugPrint('🛑 [ACCEL_CAL] Calibration timeout，发送重置命令退出飞控校准流程');

          // 发送param5=0的PREFLIGHT_CALIBRATION命令来重置校准状态
          final resetCommand = MavlinkCommandBuilder.buildCommandLong(
            targetSystem,
            targetComponent,
            MavlinkCommandBuilder.MAV_CMD_PREFLIGHT_CALIBRATION,
            0.0, // param1
            0.0, // param2
            0.0, // param3
            0.0, // param4
            0.0, // param5=0 重置校准状态
            0.0, // param6
            0.0, // param7
          );

          connectionService.sendData(resetCommand).then((result) {
            debugPrint('🛑 [ACCEL_CAL] 重置命令发送${result ? "成功" : "失败"}');
          }).catchError((error) {
            debugPrint('❌ [ACCEL_CAL] 重置命令发送异常: $error');
          });
        }

        setState(() {
          _isAccelCalibrating = false;
          _accelCalibrationStatus = _t(
              zh: '${_accelCalibrationMode}${AppText.ui(' 超时')}',
              en: '$_accelCalibrationMode timeout');
          _accelCalibrationStep = 0;
          _accelCalibrationStepMessage = '';
        });
      }
    });
  }

  /// 确认校准步骤（Mission Planner：回传 MAV_CMD_ACCELCAL_VEHICLE_POS）
  Future<void> _confirmCalibrationStep() async {
    if (!_canConfirmCurrentStep ||
        !_isAccelCalibrating ||
        _accelCalStepConfirmPending) {
      return;
    }

    // 必须与飞控下发的 42429 param1 一致，禁止用 UI 步骤号猜测（易确认错姿态导致失败）
    final vehiclePos = _accelCalVehiclePos;
    if (vehiclePos == null) {
      debugPrint('⚠️ [ACCEL_CAL] 未收到飞控 ACCELCAL_VEHICLE_POS，忽略「下一步」');
      return;
    }

    final connectionService = ConnectionService();
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    setState(() {
      _canConfirmCurrentStep = false;
      _accelCalStepConfirmPending = true;
      _accelCalibrationStepMessage = _t(
        zh: AppText.ui('正在采集数据，请保持当前姿态静止…'),
        en: 'Collecting samples, keep the vehicle still…',
      );
    });

    final success = await MavlinkCommandBuilder.sendAccelCalVehiclePosAck(
      connectionService,
      targetSystem,
      targetComponent,
      vehiclePos,
    );

    if (!success && mounted) {
      setState(() {
        _accelCalStepConfirmPending = false;
        _canConfirmCurrentStep = true;
        _accelCalibrationStepMessage =
            _mpVehiclePosPlaceText(vehiclePos).isNotEmpty
                ? _mpVehiclePosPlaceText(vehiclePos)
                : _getAccelCalibrationStepMessage(_accelCalibrationStep);
      });
    }
  }

  /// 取消加速度计校准
  void _cancelAccelerometerCalibration() {
    // 关键修复：取消时发送重置命令，退出飞控的校准流程
    final connectionService = ConnectionService();
    final provider = Provider.of<TelemetryProvider>(context, listen: false);

    if (connectionService.isConnected && _isAccelCalibrating) {
      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      debugPrint('🛑 [ACCEL_CAL] Cancel calibration，发送重置命令退出飞控校准流程');

      // 发送param5=0的PREFLIGHT_CALIBRATION命令来重置校准状态
      final resetCommand = MavlinkCommandBuilder.buildCommandLong(
        targetSystem,
        targetComponent,
        MavlinkCommandBuilder.MAV_CMD_PREFLIGHT_CALIBRATION,
        0.0, // param1
        0.0, // param2
        0.0, // param3
        0.0, // param4
        0.0, // param5=0 重置校准状态
        0.0, // param6
        0.0, // param7
      );

      connectionService.sendData(resetCommand).then((result) {
        debugPrint('🛑 [ACCEL_CAL] 重置命令发送${result ? "成功" : "失败"}');
      }).catchError((error) {
        debugPrint('❌ [ACCEL_CAL] 重置命令发送异常: $error');
      });
    }

    _calibrationTimeoutTimer?.cancel();
    setState(() {
      _isAccelCalibrating = false;
      _accelCalibrationStatus = _t(zh: '已取消', en: 'Cancelled');
      _accelCalibrationStep = 0;
      _accelCalibrationStepMessage = '';
      _canConfirmCurrentStep = false;
      _accelCalStepConfirmPending = false;
      _accelCalVehiclePos = null;
      _accelCalibrationStepCompleted = List.filled(7, false);
    });
  }

  int? _vehiclePosToUiStep(int vehiclePos) {
    switch (vehiclePos) {
      case MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_LEVEL:
        return 0;
      case MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_LEFT:
        return 1;
      case MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_RIGHT:
        return 2;
      case MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_NOSEDOWN:
        return 3;
      case MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_NOSEUP:
        return 4;
      case MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_BACK:
        return 5;
      default:
        return null;
    }
  }

  String _mpVehiclePosPlaceText(int vehiclePos) {
    switch (vehiclePos) {
      case MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_LEVEL:
        return 'Place vehicle level and press OK';
      case MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_LEFT:
        return 'Place vehicle on its left side and press OK';
      case MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_RIGHT:
        return 'Place vehicle on its right side and press OK';
      case MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_NOSEDOWN:
        return 'Place vehicle with nose down and press OK';
      case MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_NOSEUP:
        return 'Place vehicle with nose up and press OK';
      case MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_BACK:
        return 'Place vehicle on its back and press OK';
      default:
        return '';
    }
  }

  void _handleAccelCalVehiclePos(int vehiclePos) {
    if (!mounted || !_isAccelCalibrating || !_isSixPointCalibrationMode()) {
      return;
    }

    if (vehiclePos == MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_SUCCESS) {
      setState(() {
        _isAccelCalibrating = false;
        _accelCalStepConfirmPending = false;
        _accelCalVehiclePos = null;
        final loc = AppLocalizations.of(context)!;
        _accelCalibrationStatus =
            '$_accelCalibrationMode ${loc.accelCalStatusSucceededSuffix}';
        _accelCalibrationStep = 0;
        _accelCalibrationStepMessage = '';
        _calibrationTimeoutTimer?.cancel();
        _canConfirmCurrentStep = false;
        _accelCalibrationStepCompleted = List.filled(7, true);
      });
      _refreshCalibrationParamsAfterSuccess();
      return;
    }

    if (vehiclePos == MavlinkCommandBuilder.ACCELCAL_VEHICLE_POS_FAILED) {
      _sendAccelCalibrationResetCommand();
      setState(() {
        _isAccelCalibrating = false;
        _accelCalStepConfirmPending = false;
        _accelCalVehiclePos = null;
        final loc = AppLocalizations.of(context)!;
        _accelCalibrationStatus =
            '$_accelCalibrationMode ${loc.accelCalStatusFailedSuffix}';
        _accelCalibrationStep = 0;
        _accelCalibrationStepMessage = '';
        _calibrationTimeoutTimer?.cancel();
        _canConfirmCurrentStep = false;
        _accelCalibrationStepCompleted = List.filled(7, false);
      });
      return;
    }

    final step = _vehiclePosToUiStep(vehiclePos);
    if (step == null) return;

    setState(() {
      _accelCalVehiclePos = vehiclePos;
      _accelCalStepConfirmPending = false;
      _accelCalibrationStep = step;
      final placeText = _mpVehiclePosPlaceText(vehiclePos);
      _accelCalibrationStepMessage = placeText.isNotEmpty
          ? placeText
          : _getAccelCalibrationStepMessage(step);
      _canConfirmCurrentStep = true;
      // 已完成面 = 飞控已推进到的步骤之前的面（与 MP 一致，不在点击时提前标绿）
      for (var i = 0; i < step; i++) {
        _accelCalibrationStepCompleted[i] = true;
      }
      for (var i = step; i < 6; i++) {
        _accelCalibrationStepCompleted[i] = false;
      }
    });
  }

  /// 获取加速度计校准步骤说明
  String _getAccelCalibrationStepMessage(int step) {
    switch (step) {
      case 0:
        return AppText.ui('请将飞行器水平放置（正面朝上）');
      case 1:
        return AppText.ui('请将飞行器左侧朝下放置');
      case 2:
        return AppText.ui('请将飞行器右侧朝下放置');
      case 3:
        return AppText.ui('请将飞行器机头朝下放置');
      case 4:
        return AppText.ui('请将飞行器机头朝上放置');
      case 5:
        return AppText.ui('请将飞行器背面朝下放置（倒置）');
      case 6:
        return AppText.ui('请将飞行器机尾朝上放置');
      default:
        return AppText.ui('请按照提示放置飞行器');
    }
  }

  /// 获取校准步骤的摆放姿态描述
  String _getAccelCalibrationStepDescription(int step) {
    switch (step) {
      case 0:
        return AppText.ui('正面朝上');
      case 1:
        return AppText.ui('左侧朝下');
      case 2:
        return AppText.ui('右侧朝下');
      case 3:
        return AppText.ui('机头朝下');
      case 4:
        return AppText.ui('机头朝上');
      case 5:
        return AppText.ui('背面朝下');
      default:
        return AppText.ui('未完成');
    }
  }

  /// 构建校准模式选择按钮
  Widget _buildCalibrationModeButton(String mode, bool isSelected) {
    return GestureDetector(
      onTap: () {
        if (!_isAccelCalibrating) {
          setState(() {
            _accelCalibrationMode = mode;
            _accelCalibrationStep = 0;
            _accelCalibrationStepMessage = '';
          });
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AgcStatus.warning.withOpacity(0.3)
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected
                ? AgcStatus.warning
                : Theme.of(context)
                    .colorScheme
                    .outlineVariant
                    .withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Text(
          mode,
          style: TextStyle(
            color: isSelected
                ? AgcStatus.warning
                : Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: AgcType.bodySmall,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  /// 构建6面校准图形化网格
  Widget _build6FaceCalibrationGrid() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 6,
            mainAxisSpacing: 6,
            childAspectRatio: 2.0,
          ),
          itemCount: 6,
          itemBuilder: (context, index) {
            return _buildCalibrationStepCard(index);
          },
        ),
      ],
    );
  }

  /// 构建单个校准步骤卡片
  Widget _buildCalibrationStepCard(int stepIndex) {
    bool isCompleted = stepIndex < _accelCalibrationStepCompleted.length
        ? _accelCalibrationStepCompleted[stepIndex]
        : false;
    bool isCurrent = _isAccelCalibrating && _accelCalibrationStep == stepIndex;

    Color borderColor;
    String statusText;
    Color statusColor;

    String stepDescription = _getAccelCalibrationStepDescription(stepIndex);

    if (isCompleted) {
      borderColor = AgcStatus.success;
      statusText = AppText.ui('已完成');
      statusColor = AgcStatus.success;
    } else if (isCurrent) {
      borderColor = AgcStatus.warning;
      statusText = stepDescription;
      statusColor = AgcStatus.warning;
    } else {
      borderColor = AgcStatus.danger;
      statusText = stepDescription;
      statusColor = AgcStatus.danger;
    }

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: borderColor,
          width: 2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Center(
                child: _buildAirplaneIcon(stepIndex),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              statusText,
              style: TextStyle(
                color: statusColor,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  /// 构建2D飞机图标
  Widget _buildAirplaneIcon(int stepIndex) {
    String imagePath;
    switch (stepIndex) {
      case 0:
        imagePath = 'assets/images/calibration/accel_down.png';
        break;
      case 1:
        imagePath = 'assets/images/calibration/accel_left.png';
        break;
      case 2:
        imagePath = 'assets/images/calibration/accel_right.png';
        break;
      case 3:
        imagePath = 'assets/images/calibration/accel_front.png';
        break;
      case 4:
        imagePath = 'assets/images/calibration/accel_back.png';
        break;
      case 5:
        imagePath = 'assets/images/calibration/accel_up.png';
        break;
      default:
        imagePath = 'assets/images/calibration/accel_down.png';
        break;
    }

    return Image.asset(
      imagePath,
      width: 120,
      height: 120,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        return Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            color: AgcSpaceColors.textTertiary.withOpacity(0.3),
            borderRadius: BorderRadius.circular(AgcRadius.xs),
          ),
          child: Icon(
            Icons.flight,
            color: Theme.of(context).colorScheme.onSurface,
            size: 60,
          ),
        );
      },
    );
  }

  // ============================================
  // 罗盘校准辅助方法
  // ============================================

  /// 开始罗盘校准
  Future<void> _startCompassCalibration(
    TelemetryProvider provider,
    ConnectionService connectionService,
  ) async {
    final telemetry = provider.telemetryData;

    // 检查飞控是否已解锁
    if (telemetry.isArmed) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(AppLocalizations.of(context)!.cannotCalibrate),
            content: Text(AppLocalizations.of(context)!
                .flightControlArmedCannotCalibrate),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.ok),
              ),
            ],
          ),
        );
      }
      return;
    }

    // 检查连接状态
    if (!connectionService.isConnected) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(AppLocalizations.of(context)!.cannotCalibrate),
            content:
                Text(AppLocalizations.of(context)!.notConnectedCannotCalibrate),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.ok),
              ),
            ],
          ),
        );
      }
      return;
    }

    // 检查是否已校准加速度计（建议）
    final checkParams = provider.parameters;
    final insAccId = checkParams['INS_ACC_ID']?.toInt() ?? 0;
    if (insAccId == 0) {
      final shouldContinue = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
              AppLocalizations.of(context)!.suggestCalibrateAccelerometerFirst),
          content: Text(AppLocalizations.of(context)!
              .accelerometerNotCalibratedSuggestion),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(AppLocalizations.of(context)!.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(AppLocalizations.of(context)!.continueCalibration),
            ),
          ],
        ),
      );
      if (shouldContinue != true) {
        return;
      }
    }

    if (!mounted) return;

    // 确认对话框
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.confirmCompassCalibration),
        content: Text(AppLocalizations.of(context)!.startCompassCalibration),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context)!.confirm),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    // 重置状态
    // 参考Mission Planner ConfigHWCompass.cs BUT_OBmagcalstart_Click
    // 清空进度映射（类似MP的mprog.Clear()）
    _compassProgressMap.clear();

    debugPrint('🚀 [COMPASS_CAL] ========== 开始罗盘校准 ==========');
    debugPrint('🚀 [COMPASS_CAL] 校准方法: $_compassCalibrationMethod');
    debugPrint('🚀 [COMPASS_CAL] 清空进度数据，准备接收新的进度消息');

    // 记录校准开始时间，用于过滤旧的AlertService消息
    final calibrationStartTime = DateTime.now();

    if (!mounted) return;
    setState(() {
      _isCompassCalibrating = true;
      _compassCalibrationStatus = _t(zh: '校准中...', en: 'Calibrating...');
      _compassCalibrationStep = 0;
      _compassCalibrationProgress = 0.0;
      _compassCalibrationStepMessage =
          _t(zh: '正在准备开始校准...', en: 'Preparing to start calibration...');
      _compassCalibrationFallbackTried = false;
      _compassCalibrationFallbackFrom = null;
      _lastProcessedCommandAck = null;
      _lastProcessedCompassMessageKey = null;
      _compassCalibrationStartTime = calibrationStartTime; // 记录校准开始时间
      _compassCalibrationIssuedCommandIds.clear();
      _lastCompassCalibrationAckCommandId = null;
      _lastCompassCalibrationAckResult = null;
      _compassVerifyTimer?.cancel();
      _compassCalibrationSession++;
      _calibrationCompassBits = 0;
      _compassExpectedSlots.clear();
      _compassSavedSlots.clear();
      _compassAcceptCommandSent = false;
    });

    debugPrint(
        '🚀 [COMPASS_CAL] 状态已更新: _isCompassCalibrating=$_isCompassCalibrating');
    debugPrint('🚀 [COMPASS_CAL] 等待接收MAG_CAL_PROGRESS消息...');

    // 根据校准方式发送命令
    final parameters = provider.parameters;
    final effectiveMethod = _compassCalibrationMethod == 'auto'
        ? (_detectedCalibrationMethod ?? '424')
        : _compassCalibrationMethod;

    // 保存实际使用的校准方法，用于取消时选择正确的命令ID
    _actualCalibrationMethod = effectiveMethod;
    debugPrint('🚀 [COMPASS_CAL] 保存实际使用的校准方法: $_actualCalibrationMethod');

    // 获取罗盘列表并计算用户选择的compassBits
    final compassList = _getCompassList(parameters);
    final compassBits = _effectiveCompassCalibrationMask(
      compassList,
      _selectedCompassBits,
    );
    debugPrint(
        '📊 [COMPASS_CAL] 用户选择的罗盘位掩码: $_selectedCompassBits, 计算得到的compassBits: $compassBits');
    _calibrationCompassBits = compassBits;
    _compassExpectedSlots
      ..clear()
      ..addAll([
        for (var i = 0; i < kCompassSlotCount; i++)
          if ((compassBits & (1 << i)) != 0) i,
      ]);
    _compassSavedSlots.clear();
    _compassAcceptCommandSent = false;

    // 检查是否选择了要校准的罗盘
    if (compassBits == 0) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(AppLocalizations.of(context)!.cannotCalibrate),
            content: Text(_t(
                zh: AppText.ui('请至少选择一个需要校准的罗盘。\n\n如果全部罗盘都未勾选，将不会执行任何罗盘校准。'),
                en: 'Please select at least one compass to calibrate.\n\nIf all compasses are unchecked, no compass will be calibrated.')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.ok),
              ),
            ],
          ),
        );
      }
      setState(() {
        _isCompassCalibrating = false;
        _compassCalibrationStatus = '';
      });
      return;
    }

    bool success = false;
    if (effectiveMethod == '42424') {
      // 使用42424扩展ID命令
      provider.markCommandSent(42424);
      success = await MavlinkCommandBuilder.sendCompassCalibrationCommand42424(
        connectionService,
        targetSystem,
        targetComponent,
        compassBits,
        autoSave: true,
      );
    } else if (effectiveMethod == '424') {
      // 使用424标准ID命令
      // 先设置COMPASS_CAL_FIT=100.0
      final previousFitness = await MavlinkCommandBuilder.setCompassCalFitness(
        connectionService,
        targetSystem,
        targetComponent,
        parameters,
      );
      if (previousFitness != null) {
        _previousCompassCalFitness = previousFitness;
        _restoreCompassCalFitness = true;
      }

      provider.markCommandSent(424);
      success = await MavlinkCommandBuilder.sendCompassCalibrationCommand424(
        connectionService,
        targetSystem,
        targetComponent,
        compassBits,
        autoSave: true,
      );
    } else {
      // 使用241命令（MAV_CMD_PREFLIGHT_CALIBRATION）
      provider.markCommandSent(241);
      success = await MavlinkCommandBuilder.sendCompassCalibrationCommand(
        connectionService,
        targetSystem,
        targetComponent,
      );
    }

    if (!mounted) return;
    if (!success) {
      setState(() {
        _isCompassCalibrating = false;
        _compassCalibrationStatus = _t(
            zh: AppText.ui('校准失败：命令发送失败'), en: 'Calibration failed: command send failed');
        _compassCalibrationStep = 0;
        _compassCalibrationProgress = 0.0;
        _compassCalibrationStepMessage = '';
      });
      return;
    }

    if (effectiveMethod == '42424') {
      _recordCompassCalCommandIssued(42424);
    } else if (effectiveMethod == '424') {
      _recordCompassCalCommandIssued(424);
    } else {
      _recordCompassCalCommandIssued(241);
    }

    // 设置超时定时器（罗盘校准通常需要30-60秒）
    _calibrationTimeoutTimer?.cancel();
    _calibrationTimeoutTimer = Timer(const Duration(seconds: 120), () {
      if (mounted && _isCompassCalibrating) {
        debugPrint('⏱️ [COMPASS_CAL] 校准超时，发送取消命令并复位界面');
        if (connectionService.isConnected) {
          final fcT = provider.resolveMavlinkAutopilotCommandTarget();
          MavlinkCommandBuilder.sendCancelCompassCalibrationCommand(
            connectionService,
            fcT.$1,
            fcT.$2,
            0,
            useExtendedId: true,
          ).then((result) {
            debugPrint('🛑 [COMPASS_CAL] 超时取消命令发送${result ? "成功" : "失败"}');
          }).catchError((error) {
            debugPrint('❌ [COMPASS_CAL] 超时取消命令发送异常: $error');
          });
        }
        _restoreCompassCalFitnessIfNeeded(provider, connectionService);
        _compassCalibrationSession++;
        _compassVerifyTimer?.cancel();
        setState(() {
          _isCompassCalibrating = false;
          _compassCalibrationStatus = _t(
            zh: '校准超时，已发送取消口令，请重新校准',
            en: 'Calibration timed out and was cancelled. Please retry.',
          );
          _compassCalibrationStep = 0;
          _compassCalibrationProgress = 0.0;
          _compassCalibrationStepMessage = '';
          _compassSavedSlots.clear();
          _compassAcceptCommandSent = false;
        });
      }
    });
  }

  /// 取消罗盘校准
  void _cancelCompassCalibration(
    TelemetryProvider provider,
    ConnectionService connectionService,
  ) {
    debugPrint('🛑 [COMPASS_CAL] ========== 取消罗盘校准 ==========');
    debugPrint('🛑 [COMPASS_CAL] _isCompassCalibrating=$_isCompassCalibrating');

    if (!_isCompassCalibrating) {
      debugPrint('⚠️ [COMPASS_CAL] 当前未在校准中，无需取消');
      return;
    }

    _calibrationTimeoutTimer?.cancel();
    _compassVerifyTimer?.cancel();
    _compassCalibrationSession++;

    // 发送Cancel calibration命令
    if (connectionService.isConnected) {
      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      debugPrint(
          '🛑 [COMPASS_CAL] 发送Cancel calibration命令: targetSystem=$targetSystem, targetComponent=$targetComponent');

      // 根据实际使用的校准方法选择对应的取消命令ID
      // 如果使用的是扩展ID（42424），则使用扩展取消ID（42426）
      // 否则使用标准取消ID（425）
      // 重要：使用_actualCalibrationMethod而不是_compassCalibrationMethod，因为auto模式可能实际使用了42424
      final actualMethod =
          _actualCalibrationMethod ?? _compassCalibrationMethod;
      final useExtendedId = actualMethod == '42424';
      const compassBits = 0; // 0表示取消所有罗盘的校准

      debugPrint(
          '🛑 [COMPASS_CAL] 取消命令ID: 42426 (DO_CANCEL_MAG_CAL)，实际校准方式: $actualMethod');

      MavlinkCommandBuilder.sendCancelCompassCalibrationCommand(
        connectionService,
        targetSystem,
        targetComponent,
        compassBits,
        useExtendedId: useExtendedId,
      ).then((result) {
        debugPrint('🛑 [COMPASS_CAL] 取消命令发送${result ? "成功" : "失败"}');
        if (!result) {
          debugPrint('⚠️ [COMPASS_CAL] 取消命令发送失败，但仍会重置本地状态');
        }
      }).catchError((error) {
        debugPrint('❌ [COMPASS_CAL] 取消命令发送异常: $error');
      });
    } else {
      debugPrint('⚠️ [COMPASS_CAL] 未连接，无法发送取消命令');
    }

    // 恢复COMPASS_CAL_FIT参数（如果之前设置过）
    if (_restoreCompassCalFitness && _previousCompassCalFitness != null) {
      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;
      debugPrint(
          '🛑 [COMPASS_CAL] 恢复COMPASS_CAL_FIT参数: $_previousCompassCalFitness');
      MavlinkCommandBuilder.restoreCompassCalFitness(
        connectionService,
        targetSystem,
        targetComponent,
        _previousCompassCalFitness,
      ).then((_) {
        debugPrint('✅ [COMPASS_CAL] COMPASS_CAL_FIT参数已恢复');
      }).catchError((error) {
        debugPrint('❌ [COMPASS_CAL] 恢复COMPASS_CAL_FIT参数失败: $error');
      });
      _restoreCompassCalFitness = false;
      _previousCompassCalFitness = null;
    }

    // 清空进度数据
    _compassProgressMap.clear();

    setState(() {
      _isCompassCalibrating = false;
      _compassCalibrationStatus = _t(zh: '已取消', en: 'Cancelled');
      _compassCalibrationStep = 0;
      _compassCalibrationProgress = 0.0;
      _compassCalibrationStepMessage = '';
      _actualCalibrationMethod = null; // 清空实际使用的校准方法
      _compassCalibrationStartTime = null; // 清空校准开始时间
      _compassSavedSlots.clear();
      _compassAcceptCommandSent = false;
    });

    debugPrint('🛑 [COMPASS_CAL] 本地状态已重置');
    debugPrint('🛑 [COMPASS_CAL] ========== Cancel calibration完成 ==========');
  }

  void _restoreCompassCalFitnessIfNeeded(
    TelemetryProvider provider,
    ConnectionService connectionService,
  ) {
    if (!_restoreCompassCalFitness || _previousCompassCalFitness == null) {
      return;
    }
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final previous = _previousCompassCalFitness!;
    MavlinkCommandBuilder.restoreCompassCalFitness(
      connectionService,
      fcT.$1,
      fcT.$2,
      previous,
    ).then((_) {}).catchError((error) {
      debugPrint('❌ [COMPASS_CAL] COMPASS_CAL_FIT 恢复失败: $error');
    });
    _restoreCompassCalFitness = false;
    _previousCompassCalFitness = null;
  }

  /// 校准失败/确认保存失败：停止流程、恢复临时参数并提示。
  void _failCompassCalibration({
    required String zh,
    required String en,
    String? detail,
  }) {
    if (!mounted) return;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final connectionService = ConnectionService();
    final wasCalibrating = _isCompassCalibrating;

    _compassCalibrationSession++;
    _compassVerifyTimer?.cancel();
    _compassVerifyTimer = null;

    if (connectionService.isConnected && wasCalibrating) {
      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      MavlinkCommandBuilder.sendCancelCompassCalibrationCommand(
        connectionService,
        fcT.$1,
        fcT.$2,
        0,
        useExtendedId: true,
      ).then((result) {
        debugPrint('🛑 [COMPASS_CAL] 失败后取消命令发送${result ? "成功" : "失败"}');
      }).catchError((error) {
        debugPrint('❌ [COMPASS_CAL] 失败后取消命令异常: $error');
      });
    }
    _restoreCompassCalFitnessIfNeeded(provider, connectionService);

    final base = _t(zh: zh, en: en);
    setState(() {
      _isCompassCalibrating = false;
      _compassCalibrationStatus =
          detail == null || detail.isEmpty ? base : '$base ($detail)';
      _compassCalibrationStep = 0;
      _compassCalibrationProgress = 0.0;
      _compassCalibrationStepMessage = '';
      _calibrationTimeoutTimer?.cancel();
      _compassProgressMap.clear();
      _compassSavedSlots.clear();
      _compassAcceptCommandSent = false;
    });
  }

  /// 所有选中罗盘都收到 cal_status=4 且 autosaved=1：结束流程并做落盘复核。
  void _completeCompassCalibrationSuccess(
    TelemetryProvider provider,
    ConnectionService connectionService,
  ) {
    if (!mounted) return;
    _restoreCompassCalFitnessIfNeeded(provider, connectionService);
    _calibrationTimeoutTimer?.cancel();

    final session = _compassCalibrationSession;
    final expectedSlots = _compassExpectedSlots.toList()..sort();
    setState(() {
      _isCompassCalibrating = false;
      _compassCalibrationStatus =
          AppLocalizations.of(context)!.compassCalibrationSuccess;
      _compassCalibrationStep = 0;
      _compassCalibrationProgress = 100.0;
      _compassCalibrationStepMessage = '';
      _compassAcceptCommandSent = false;
    });

    // 强制刷新罗盘参数，确认新 offsets/矩阵真正落盘后再提示重启。
    Future.delayed(const Duration(milliseconds: 300), () {
      if (!mounted || session != _compassCalibrationSession) return;
      provider.refreshFcScreenParameters(FcSettingsScreenId.calibration);
      _pollCompassCalibrationPersisted(
        provider,
        expectedSlots,
        session,
        0,
      );
    });
  }

  void _pollCompassCalibrationPersisted(
    TelemetryProvider provider,
    List<int> expectedSlots,
    int session,
    int attempt,
  ) {
    _compassVerifyTimer?.cancel();
    _compassVerifyTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted || session != _compassCalibrationSession) return;
      final params = provider.parameters;
      final verified = expectedSlots.isNotEmpty &&
          expectedSlots.every((slot) => isCompassSlotCalibrated(params, slot));
      if (verified) {
        setState(() {
          _compassCalibrationStatus = _t(
            zh: '校准成功，参数已保存，请重启飞控',
            en: 'Calibration succeeded and saved. Reboot the flight controller',
          );
        });
        return;
      }
      final stillLoading = provider.isLoadingParameters ||
          provider.isLoadingFcScreenParameters;
      // 加载中继续等；否则最多约 10 秒（12 次 × 800ms，含两次定向补拉）。
      final maxAttempts = stillLoading ? 24 : 11;
      if (attempt < maxAttempts) {
        if (attempt == 2 || attempt == 5) {
          provider.refreshFcScreenParameters(FcSettingsScreenId.calibration);
        }
        _pollCompassCalibrationPersisted(
          provider,
          expectedSlots,
          session,
          attempt + 1,
        );
        return;
      }
      setState(() {
        _compassCalibrationStatus = _t(
          zh: '校准结果尚未确认写入参数，请重启飞控后复查或重新校准',
          en:
              'Calibration parameters were not confirmed. Reboot and verify or recalibrate.',
        );
      });
    });
  }

  /// 罗盘校准页：确认后发送 MAV_CMD_PREFLIGHT_REBOOT_SHUTDOWN；重连后自动 [requestParameterList]（与 [ParameterSettings._rebootFlightController] 无 pending 分支一致）。
  Future<void> _confirmAndRebootFlightControllerFromCompassTab(
    TelemetryProvider provider,
    ConnectionService connectionService,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    if (_isCompassCalibrating) {
      CustomAlert.showInfo(context, l10n.cannotRebootDuringCalibration);
      return;
    }
    if (_isWaitingForRebootAfterCompass) {
      return;
    }
    if (!connectionService.isConnected) {
      CustomAlert.showError(context, l10n.notConnectedCannotReboot);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        final loc = AppLocalizations.of(ctx)!;
        final ColorScheme glass = Theme.of(ctx).colorScheme;
        return AlertDialog(
          backgroundColor: Theme.of(ctx).brightness == Brightness.dark
              ? glass.surfaceContainerHighest
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(loc.confirmReboot),
          content: Text(
            '${loc.confirmRebootFc}${_t(zh: '重启后连接会断开，需要重新连接。', en: 'Connection will be disconnected after reboot and needs reconnection.')}',
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(loc.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(loc.confirm),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;
    final ok = await MavlinkCommandBuilder.sendRebootCommand(
      connectionService,
      targetSystem,
      targetComponent,
    );
    if (!mounted) return;
    if (!ok) {
      CustomAlert.showError(context, l10n.rebootCommandFailed);
      return;
    }

    connectionService.scheduleReconnectAfterFcReboot();

    // 与 `parameter_settings.dart` 普通重启分支一致：抑制锁定态抖动 → 提示 → 轮询重连 → requestParameterList
    provider.setSuppressLockStateUpdate(true);
    final overlayNav = Navigator.of(context);
    final statusText = ValueNotifier<String>(
      _t(
        zh: AppText.ui('飞控正在重启，等待 USB 重新连接...'),
        en: 'Flight controller is rebooting. Waiting for USB reconnection...',
      ),
    );
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => RebootWaitingOverlayDialog(
        primaryText: statusText,
        secondaryText: _t(
          zh: AppText.ui('连接成功后将自动加载罗盘参数'),
          en: 'Compass parameters will load automatically after reconnection.',
        ),
      ),
    );
    CustomAlert.showSuccess(
      context,
      AppText.ui('重启命令已发送，等待重新连接后自动加载参数...'),
      duration: const Duration(seconds: 3),
    );
    setState(() => _isWaitingForRebootAfterCompass = true);
    _rebootAfterCompassMonitorTimer?.cancel();
    _rebootAfterCompassMonitorTimer = Timer(const Duration(seconds: 75), () {
      if (!mounted) return;
      if (_isWaitingForRebootAfterCompass) {
        setState(() => _isWaitingForRebootAfterCompass = false);
        provider.setSuppressLockStateUpdate(false);
        if (overlayNav.mounted) overlayNav.pop();
        CustomAlert.showWarning(
          context,
          AppText.ui('自动重连未成功，请手动重新连接飞控（在连接设置中操作），连接成功后刷新参数。'),
          duration: const Duration(seconds: 5),
        );
      }
    });
    Timer.periodic(const Duration(milliseconds: 500), (timer) async {
      if (!mounted || !_isWaitingForRebootAfterCompass) {
        timer.cancel();
        return;
      }
      if (connectionService.isConnected &&
          !connectionService.isFcRebootReconnectInProgress) {
        timer.cancel();
        _rebootAfterCompassMonitorTimer?.cancel();
        if (!mounted) return;
        setState(() => _isWaitingForRebootAfterCompass = false);
        provider.setSuppressLockStateUpdate(false);
        provider.clearArmedStateForParamImport();
        provider.requestParamsForFcUi(FcSettingsScreenId.calibration);
        if (overlayNav.mounted) overlayNav.pop();
        CustomAlert.showSuccess(
          context,
          AppText.ui('已重新连接，正在自动加载参数...'),
          duration: const Duration(seconds: 2),
        );
      }
    });
  }

  void _recordCompassCalCommandIssued(int commandId) {
    _compassCalibrationIssuedCommandIds.add(commandId);
    debugPrint(
        '📋 [COMPASS_CAL_DIAG] command_issued=$commandId chain=$_compassCalibrationIssuedCommandIds');
  }

  void _recordCompassCalCommandAck(int commandId, int result) {
    _lastCompassCalibrationAckCommandId = commandId;
    _lastCompassCalibrationAckResult = result;
    debugPrint(
        '📋 [COMPASS_CAL_DIAG] issued=$_compassCalibrationIssuedCommandIds lastAck cmd=$commandId result=$result');
  }

  String _compassCalMavlinkResultMeaning(AppLocalizations l, int r) {
    switch (r) {
      case 0:
        return l.compassCalMavlinkResultAccepted;
      case 1:
        return l.compassCalMavlinkResultTempRejected;
      case 2:
        return l.compassCalMavlinkResultDenied;
      case 3:
        return l.compassCalMavlinkResultUnsupported;
      case 4:
        return l.compassCalMavlinkResultFailed;
      case 5:
        return l.compassCalMavlinkResultInProgress;
      case 6:
        return l.compassCalMavlinkResultCancelled;
      default:
        return l.compassCalMavlinkResultUnknown(r);
    }
  }

  String _compassCalFailureHeadline(AppLocalizations l, int? r) {
    switch (r) {
      case 2:
        return l.compassCalFailureHeadlineDenied;
      case 3:
        return l.compassCalFailureHeadlineUnsupported;
      case 4:
        return l.compassCalFailureHeadlineFailed;
      default:
        return l.compassCalFailureHeadlineGeneric;
    }
  }

  String _compassCalFailureDiagnosticFooter(AppLocalizations l) {
    final parts = <String>[];
    if (_compassCalibrationIssuedCommandIds.isNotEmpty) {
      parts.add(l.compassCalFailureCommandsLine(
          _compassCalibrationIssuedCommandIds.join(' → ')));
    } else {
      parts.add(l.compassCalFailureCommandsUnknown);
    }
    final lastR = _lastCompassCalibrationAckResult;
    final lastC = _lastCompassCalibrationAckCommandId;
    if (lastR != null && lastC != null) {
      parts.add(l.compassCalFailureLastAckLine(
          lastC, lastR, _compassCalMavlinkResultMeaning(l, lastR)));
    }
    return parts.join('\n');
  }

  String _buildCompassTerminalFailureStatus(AppLocalizations l) {
    return '${_compassCalFailureHeadline(l, _lastCompassCalibrationAckResult)}\n\n${_compassCalFailureDiagnosticFooter(l)}';
  }

  /// 解析罗盘校准步骤信息
  void _parseCompassCalibrationStep(String originalText, String alertText) {
    String stepMessage = '';

    // 根据消息内容推断步骤
    if (alertText.contains('rotate') || alertText.contains('旋转')) {
      stepMessage = AppText.ui('请按照提示旋转飞行器');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isCompassCalibrating) {
          setState(() {
            _compassCalibrationStep = 1;
            _compassCalibrationStepMessage =
                stepMessage.isNotEmpty ? stepMessage : originalText;
          });
        }
      });
    } else if (alertText.contains('hold') || alertText.contains('保持')) {
      stepMessage = AppText.ui('请保持飞行器静止');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isCompassCalibrating) {
          setState(() {
            _compassCalibrationStep = 2;
            _compassCalibrationStepMessage =
                stepMessage.isNotEmpty ? stepMessage : originalText;
          });
        }
      });
    } else {
      // 使用原始文本
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isCompassCalibrating) {
          setState(() {
            _compassCalibrationStepMessage = originalText;
          });
        }
      });
    }
  }

  /// 获取罗盘设备名称
  String _getCompassDeviceName(int deviceId) {
    // 设备ID是32位整数，设备类型在第16-23位（8位）
    final deviceType = (deviceId >> 16) & 0xFF;

    // 根据设备类型返回型号名称
    final deviceMap = {
      0x01: 'HMC5883_OLD',
      0x07: 'HMC5883',
      0x02: 'LSM303D',
      0x04: 'AK8963',
      0x05: 'BMM150',
      0x06: 'LSM9DS1',
      0x08: 'LIS3MDL',
      0x09: 'AK09916',
      0x0A: 'IST8310',
      0x0B: 'ICM20948',
      0x0C: 'MMC3416',
      0x0D: 'QMC5883L',
      0x0E: 'MAG3110',
      0x0F: 'SITL',
      0x10: 'IST8308',
      0x11: 'RM3100',
      0x12: 'RM3100_2',
      0x13: 'MMC5883',
      0x14: 'AK09918',
      0x15: 'AK09915',
      0x16: 'QMC5883P',
      0x17: 'BMM350',
      0x18: 'IIS2MDC',
    };

    final deviceName = deviceMap[deviceType];
    if (deviceName != null) {
      return deviceName;
    }

    // 如果不在映射表中，返回十六进制格式的设备类型
    return '${AppText.ui('未知(0x')}${deviceType.toRadixString(16).toUpperCase().padLeft(2, '0')}${')'}';
  }

  /// 获取所有罗盘列表
  List<Map<String, dynamic>> _getCompassList(Map<String, dynamic> parameters) {
    final compassList = <Map<String, dynamic>>[];
    for (var index = 0; index < kCompassSlotCount; index++) {
      final devId = compassSlotDevId(parameters, index);
      if (devId <= 0) continue;
      final suffix = compassSlotSuffix(index);
      compassList.add({
        'index': index,
        'devId': devId,
        'name': _getCompassDeviceName(devId),
        'enabled': compassSlotEnabled(parameters, index),
        'external': compassSlotExternal(parameters, index),
        'orient': compassSlotOrient(parameters, index),
        'orientParam': compassSlotOrientParam(index),
        'useParam': compassSlotUseParam(index),
        'suffix': suffix,
      });
    }
    return compassList;
  }

  /// 根据用户选择的罗盘计算compassBits
  /// 注意：如果用户没有选择任何罗盘（compassBits == 0），返回0表示不校准任何罗盘
  /// 这允许用户完全取消选择，不会强制选择第一个罗盘
  int _calculateSelectedCompassBits(
      List<Map<String, dynamic>> compassList, int selectedBits) {
    int compassBits = 0;

    for (final compass in compassList) {
      final index = compass['index'] as int;
      // 检查用户是否选择了这个罗盘
      if ((selectedBits & (1 << index)) != 0) {
        compassBits |= 1 << index;
      }
    }

    // 如果用户没有选择任何罗盘，返回0（不强制选择，允许用户完全取消选择）
    // 这样如果所有罗盘都不勾选，就不会校准任何罗盘
    return compassBits;
  }

  /// 当前 COMPASS_USE* 为启用状态的罗盘位掩码
  int _enabledCompassBitsMask(List<Map<String, dynamic>> compassList) {
    int bits = 0;
    for (final compass in compassList) {
      if (compass['enabled'] == true) {
        bits |= 1 << (compass['index'] as int);
      }
    }
    return bits;
  }

  /// 显式选择为 0 时回退为Enabled罗盘（与列表/勾选 UI 一致）
  int _effectiveCompassCalibrationMask(
    List<Map<String, dynamic>> compassList,
    int selectedBits,
  ) {
    var bits = _calculateSelectedCompassBits(compassList, selectedBits);
    if (bits == 0) {
      bits = _enabledCompassBitsMask(compassList);
    }
    return bits;
  }

  /// 获取方向选项列表（ArduPilot 4.2+ 完整 COMPASS_ORIENT / AHRS_ORIENTATION 枚举）。
  ///
  /// [currentValue] 不在标准列表中时追加一项，避免 DropdownButton 找不到 value 断言。
  List<Map<String, dynamic>> _getOrientationOptions({int? currentValue}) {
    final localizations = AppLocalizations.of(context)!;
    final options = <Map<String, dynamic>>[
      {'value': 0, 'label': 'None (${localizations.defaultValue})'},
      {'value': 1, 'label': 'Yaw45'},
      {'value': 2, 'label': 'Yaw90'},
      {'value': 3, 'label': 'Yaw135'},
      {'value': 4, 'label': 'Yaw180'},
      {'value': 5, 'label': 'Yaw225'},
      {'value': 6, 'label': 'Yaw270'},
      {'value': 7, 'label': 'Yaw315'},
      {'value': 8, 'label': 'Roll180'},
      {'value': 9, 'label': 'Yaw45Roll180'},
      {'value': 10, 'label': 'Yaw90Roll180'},
      {'value': 11, 'label': 'Yaw135Roll180'},
      {'value': 12, 'label': 'Pitch180'},
      {'value': 13, 'label': 'Yaw225Roll180'},
      {'value': 14, 'label': 'Yaw270Roll180'},
      {'value': 15, 'label': 'Yaw315Roll180'},
      {'value': 16, 'label': 'Roll90'},
      {'value': 17, 'label': 'Yaw45Roll90'},
      {'value': 18, 'label': 'Yaw90Roll90'},
      {'value': 19, 'label': 'Yaw135Roll90'},
      {'value': 20, 'label': 'Roll270'},
      {'value': 21, 'label': 'Yaw45Roll270'},
      {'value': 22, 'label': 'Yaw90Roll270'},
      {'value': 23, 'label': 'Yaw135Roll270'},
      {'value': 24, 'label': 'Pitch90'},
      {'value': 25, 'label': 'Pitch270'},
      {'value': 26, 'label': 'Yaw90Pitch180'},
      {'value': 27, 'label': 'Yaw270Pitch180'},
      {'value': 28, 'label': 'Pitch90Roll90'},
      {'value': 29, 'label': 'Pitch90Roll180'},
      {'value': 30, 'label': 'Pitch90Roll270'},
      {'value': 31, 'label': 'Pitch180Roll90'},
      {'value': 32, 'label': 'Pitch180Roll270'},
      {'value': 33, 'label': 'Pitch270Roll90'},
      {'value': 34, 'label': 'Pitch270Roll180'},
      {'value': 35, 'label': 'Pitch270Roll270'},
      {'value': 36, 'label': 'Yaw90Pitch180Roll90'},
      {'value': 37, 'label': 'Yaw270Roll90'},
      {'value': 38, 'label': 'Yaw293Pitch68Roll180'},
      {'value': 39, 'label': 'Pitch315'},
      {'value': 40, 'label': 'Pitch315Roll90'},
      {'value': 42, 'label': 'Roll45'},
      {'value': 43, 'label': 'Roll315'},
      {'value': 100, 'label': 'Custom 4.1 and older'},
      {'value': 101, 'label': 'Custom 1'},
      {'value': 102, 'label': 'Custom 2'},
    ];
    if (currentValue != null &&
        !options.any((item) => item['value'] == currentValue)) {
      options.add({
        'value': currentValue,
        'label': '${_t(zh: '当前', en: 'Current')} ($currentValue)',
      });
    }
    return options;
  }

  /// 获取空速计类型名称（根据ARSPD_TYPE参数值）
  String _getAirspeedTypeName(int type) {
    switch (type) {
      case 0:
        return 'None';
      case 1:
        return 'MS4525';
      case 2:
        // ArduPilot: 2=Analog
        return 'ANALOG';
      case 3:
        return 'MS5525';
      case 4:
        return 'MS5525 (0x76)';
      case 5:
        return 'MS5525 (0x77)';
      case 6:
        return 'SDP3X';
      case 7:
        return 'DLVR-5in';
      case 8:
        return 'UAVCAN';
      case 9:
        return 'DLVR-10in';
      case 10:
        return 'DLVR-20in';
      case 11:
        return 'DLVR-30in';
      case 12:
        return 'DLVR-60in';
      case 13:
        return 'NMEA water speed';
      case 14:
        return 'MSP';
      case 15:
        return 'ASP5033';
      default:
        return 'Unknown ($type)';
    }
  }

  /// 从设备ID获取空速计型号（参考MP实现，类似罗盘的_getCompassDeviceName）
  /// ARSPD_DEVID是32位整数，设备类型在第16-23位（8位）
  String _getAirspeedDeviceName(int deviceId, {int configuredType = 0}) {
    // ArduPilot 设备ID格式（通常）：bits[0..2]=busType, [3..7]=bus, [8..15]=addr, [16..23]=devtype, [24..31]=instance
    final deviceType = (deviceId >> 16) & 0xFF;
    final address = (deviceId >> 8) & 0xFF;

    // 先用 ARSPD_TYPE 的配置做兜底（用于 DLVR(0x28) 这类地址可能重叠的情况）
    final configuredName =
        configuredType > 0 ? _getAirspeedTypeName(configuredType) : null;

    // 对 MS5525，I2C 地址通常是 0x76 / 0x77，可据此可靠识别
    if (address == 0x76) return 'MS5525 (0x76)';
    if (address == 0x77) return 'MS5525 (0x77)';

    // 0x28 常见于 MS4525 与部分 DLVR 型号，优先信任用户配置的 ARSPD_TYPE
    if (address == 0x28) {
      if (configuredName != null) return configuredName;
      return 'Unknown(0x28)';
    }

    // 作为最后手段：基于 devtype 的有限映射（不同固件/版本可能不同，避免误判）
    // 这里尽量只返回“不确定”的信息，避免把 4525/5525 映射反导致误识别。
    // 如需补全，可依据 ArduPilot 的 DEVTYPE 枚举完善。
    if (configuredName != null) return configuredName;
    return 'Unknown(DEVTYPE=0x${deviceType.toRadixString(16).toUpperCase().padLeft(2, '0')}, ADDR=0x${address.toRadixString(16).toUpperCase().padLeft(2, '0')})';
  }

  // ============================================
  // 罗盘校准 UI（列表卡片 + 磁偏角 + 指南针配置）
  // ============================================

  Widget _buildCompassMasterEnableCard(
    TelemetryProvider provider,
    ConnectionService connectionService,
  ) {
    final localizations = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final parameters = provider.parameters;
    final compassList = _getCompassList(parameters);
    final enabled = compassList.any((c) => c['enabled'] == true);
    final hasHardware = compassList.isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _t(zh: '启用罗盘', en: 'Use compass'),
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hasHardware
                      ? _t(
                          zh: AppText.ui('关闭后飞控将不使用磁力计参与导航'),
                          en: 'When off, the flight controller will not use magnetometers for navigation',
                        )
                      : localizations.compassNotDetected,
                  style: TextStyle(
                    color: glass.onSurfaceVariant,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: enabled,
            onChanged: !hasHardware || _isCompassCalibrating
                ? null
                : (value) {
                    for (final compass in compassList) {
                      widget.setParameterSync(
                        compass['useParam'] as String,
                        value ? 1.0 : 0.0,
                      );
                    }
                    setState(() {
                      if (value) {
                        for (final compass in compassList) {
                          _selectedCompassBits |=
                              1 << (compass['index'] as int);
                        }
                      } else {
                        _selectedCompassBits = 0;
                      }
                    });
                  },
            activeTrackColor:
                AgcSpaceColors.orbitalPurple.withValues(alpha: 0.3),
          ),
        ],
      ),
    );
  }

  Widget _buildCompassListCard(
    TelemetryProvider provider,
    ConnectionService connectionService,
  ) {
    final localizations = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final parameters = provider.parameters;
    final compassList = _getCompassList(parameters);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.outlineVariant.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.explore_outlined, color: glass.onSurface, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  localizations.compassCalibrationTitle,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (compassList.isNotEmpty)
                Text(
                  localizations.compassDetectedCount(compassList.length),
                  style: const TextStyle(
                    color: AgcStatus.info,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            localizations.compassCalibrationDescription,
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 12),
          if (compassList.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: glass.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(AgcRadius.sm),
              ),
              child: Center(
                child: Text(
                  localizations.compassNotDetected,
                  style: TextStyle(
                    color: glass.onSurfaceVariant,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
              ),
            )
          else
            ...compassList.map((compass) {
              final index = compass['index'] as int;
              final name = compass['name'] as String;
              final enabled = compass['enabled'] as bool;
              final isExternal = compass['external'] as bool? ?? false;
              final orient = compass['orient'] as int;
              final orientParam = compass['orientParam'] as String;
              final useParam = compass['useParam'] as String;

              // 内置/外置只认 COMPASS_EXTERNAL/EXTERN2/3（>0=外置），
              // 不用设备 ID 的总线编号推断。
              final compassType = isExternal
                  ? localizations.compassTypeExternal
                  : localizations.compassTypeInternal;

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: enabled
                      ? AgcStatus.success.withValues(alpha: 0.05)
                      : AgcStatus.danger.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  border: Border.all(
                    color: enabled
                        ? AgcStatus.success.withValues(alpha: 0.3)
                        : AgcStatus.danger.withValues(alpha: 0.3),
                    width: 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: enabled
                                ? AgcStatus.success.withValues(alpha: 0.1)
                                : AgcStatus.danger.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.explore,
                            color:
                                enabled ? AgcStatus.success : AgcStatus.danger,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${localizations.compass}${index + 1}',
                                style: TextStyle(
                                  color: enabled
                                      ? glass.onSurface
                                      : glass.onSurfaceVariant,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                enabled
                                    ? '${localizations.compassStatusActive} · $name'
                                    : '${localizations.compassStatusInactive} · $name',
                                style: TextStyle(
                                  color: glass.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.settings_outlined,
                                color: glass.onSurface.withValues(alpha: 0.65),
                                size: 12,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                compassType,
                                style: TextStyle(
                                  color:
                                      glass.onSurface.withValues(alpha: 0.85),
                                  fontSize: AgcType.micro,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Switch(
                          value: enabled,
                          onChanged: _isCompassCalibrating
                              ? null
                              : (value) {
                                  widget.setParameterSync(
                                    useParam,
                                    value ? 1.0 : 0.0,
                                  );
                                  setState(() {
                                    if (value) {
                                      _selectedCompassBits |= 1 << index;
                                    } else {
                                      _selectedCompassBits &= ~(1 << index);
                                    }
                                  });
                                },
                          activeTrackColor:
                              AgcStatus.success.withValues(alpha: 0.3),
                          inactiveThumbColor: AgcSpaceColors.textTertiary,
                          inactiveTrackColor: AgcSpaceColors.textTertiary
                              .withValues(alpha: 0.3),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.rotate_right,
                          color: glass.onSurfaceVariant,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? AppTheme.darkDropdownFieldBackground
                                  : glass.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color:
                                    glass.outlineVariant.withValues(alpha: 0.2),
                                width: 1,
                              ),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<int>(
                                value: orient.clamp(0, 255),
                                isExpanded: true,
                                isDense: true,
                                icon: Icon(
                                  Icons.arrow_drop_down,
                                  color: glass.onSurface.withValues(alpha: 0.8),
                                  size: 16,
                                ),
                                style: TextStyle(
                                  color: glass.onSurface,
                                  fontSize: AgcType.bodySmall,
                                ),
                                dropdownColor:
                                    AppTheme.dropdownMenuBackground(context),
                                items: _getOrientationOptions(
                                  currentValue: orient.clamp(0, 255),
                                ).map((item) {
                                  return DropdownMenuItem<int>(
                                    value: item['value'] as int,
                                    child: Text(
                                      item['label'] as String,
                                      style: const TextStyle(fontSize: AgcType.bodySmall),
                                    ),
                                  );
                                }).toList(),
                                onChanged: _isCompassCalibrating
                                    ? null
                                    : (int? newValue) {
                                        if (newValue != null) {
                                          widget.setParameterSync(
                                            orientParam,
                                            newValue.toDouble(),
                                          );
                                        }
                                      },
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildMagneticDeclinationCard(
    TelemetryProvider provider,
    ConnectionService connectionService,
  ) {
    final localizations = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final parameters = provider.parameters;

    final autoDec = parameters['COMPASS_AUTODEC']?.toInt() ?? 1;
    // ArduPilot COMPASS_DEC 单位为弧度（rad），界面按“度”显示与输入。
    final decRad = parameters['COMPASS_DEC']?.toDouble() ?? 0.0;
    final decValue = decRad * 180.0 / math.pi;
    final isAuto = autoDec == 1;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.outlineVariant.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            localizations.magneticDeclinationSettings,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      localizations.autoMagneticDeclination,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      localizations.autoMagneticDeclinationDescription,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: isAuto,
                onChanged: _isCompassCalibrating
                    ? null
                    : (value) {
                        widget.setParameterSync(
                          'COMPASS_AUTODEC',
                          value ? 1.0 : 0.0,
                        );
                      },
                activeTrackColor: AgcStatus.info.withValues(alpha: 0.3),
              ),
            ],
          ),
          if (!isAuto) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        localizations.manualMagneticDeclination,
                        style: TextStyle(
                          color: glass.onSurface,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        localizations.manualMagneticDeclinationDescription,
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 100,
                  child: SyncedDoubleTextField(
                    value: decValue,
                    fractionDigits: 2,
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 13,
                    ),
                    decoration: InputDecoration(
                      hintText: '0.0',
                      suffixText: '°',
                      filled: true,
                      fillColor:
                          glass.surfaceContainerHighest.withValues(alpha: 0.5),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(
                          color: glass.outlineVariant.withValues(alpha: 0.2),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(
                          color: glass.outlineVariant.withValues(alpha: 0.2),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: const BorderSide(
                          color: AgcStatus.info,
                          width: 1,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      isDense: true,
                    ),
                    onChanged: (newValue) {
                      // 界面输入为度，写入飞控参数前换算为弧度。
                      widget.setParameterSync(
                        'COMPASS_DEC',
                        newValue * math.pi / 180.0,
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCompassConfigurationCard(
    TelemetryProvider provider,
    ConnectionService connectionService,
  ) {
    final localizations = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final parameters = provider.parameters;

    final learnMode = parameters['COMPASS_LEARN']?.toInt() ?? 0;
    final hasPriorityConfig = parameters.containsKey('COMPASS_PRIO1_ID');
    final prio1Id = parameters['COMPASS_PRIO1_ID']?.toInt() ?? 0;
    final primaryCompass = parameters['COMPASS_PRIMARY']?.toInt() ?? 0;
    final calFitness = parameters['COMPASS_CAL_FIT']?.toDouble() ?? 16.0;
    final ahrsOrient = parameters['AHRS_ORIENTATION']?.toInt() ?? 0;
    final orientationOptions =
        _getOrientationOptions(currentValue: ahrsOrient.clamp(0, 255));

    final fitnessOptions = <MapEntry<double, String>>[
      MapEntry(8.0, localizations.fitnessStrict),
      MapEntry(16.0, localizations.fitnessNormal),
      MapEntry(32.0, localizations.fitnessRelaxed),
    ];
    if (!fitnessOptions.any((entry) => (entry.key - calFitness).abs() < 1e-6)) {
      fitnessOptions.add(MapEntry(
        calFitness,
        '${_t(zh: '当前', en: 'Current')} ($calFitness)',
      ));
    }

    final compassList = _getCompassList(parameters);
    final selectedPrimaryValue = hasPriorityConfig
        ? (compassList.any((c) => c['devId'] == prio1Id) ? prio1Id : 0)
        : primaryCompass.clamp(0, compassList.isEmpty ? 0 : compassList.length - 1);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.outlineVariant.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            localizations.compassConfiguration,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      localizations.compassLearningMode,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      localizations.compassLearningModeDescription,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: learnMode != 0,
                onChanged: _isCompassCalibrating
                    ? null
                    : (value) {
                        // 4.x LearnType：0=NONE，2=COPY_FROM_EKF，3=INFLIGHT；1 已废弃
                        widget.setParameterSync(
                          'COMPASS_LEARN',
                          value ? 2.0 : 0.0,
                        );
                      },
                activeTrackColor:
                    AgcSpaceColors.orbitalPurple.withValues(alpha: 0.3),
              ),
            ],
          ),
          const Divider(height: 24),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      localizations.primaryCompass,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                      Text(
                        hasPriorityConfig
                            ? '${localizations.primaryCompassDescription}${_t(zh: '（重启飞控后生效）', en: ' (reboot required)')}'
                            : localizations.primaryCompassDescription,
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppTheme.darkDropdownFieldBackground
                      : glass.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: glass.outlineVariant.withValues(alpha: 0.2),
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: selectedPrimaryValue,
                    isDense: true,
                    icon: Icon(
                      Icons.arrow_drop_down,
                      color: glass.onSurface.withValues(alpha: 0.8),
                      size: 16,
                    ),
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 13,
                    ),
                    dropdownColor: AppTheme.dropdownMenuBackground(context),
                    items: hasPriorityConfig
                        ? [
                            DropdownMenuItem(
                              value: 0,
                              child: Text(
                                  _t(zh: '自动（默认）', en: 'Auto (default)')),
                            ),
                            for (final compass in compassList)
                              DropdownMenuItem(
                                value: compass['devId'] as int,
                                child: Text(
                                    '${localizations.compass}${(compass['index'] as int) + 1}'),
                              ),
                          ]
                        : [
                            for (var i = 0;
                                i < (compassList.isEmpty ? 1 : compassList.length);
                                i++)
                              DropdownMenuItem(
                                value: i,
                                child: Text('${localizations.compass} ${i + 1}'),
                              ),
                          ],
                    onChanged: _isCompassCalibrating
                        ? null
                        : (int? newValue) {
                            if (newValue == null) return;
                            if (!hasPriorityConfig) {
                              // 3.6 旧固件兼容
                              widget.setParameterSync(
                                'COMPASS_PRIMARY',
                                newValue.toDouble(),
                              );
                              return;
                            }
                            if (newValue == 0) {
                              // 自动：清空优先级列表
                              for (var i = 1; i <= kCompassSlotCount; i++) {
                                widget.setParameterSync(
                                  'COMPASS_PRIO${i}_ID',
                                  0.0,
                                );
                              }
                              return;
                            }
                            // 把选中的设备放到 PRIO1，其余按当前列表顺序补 PRIO2/3
                            final ordered = <int>[
                              newValue,
                              for (final compass in compassList)
                                if ((compass['devId'] as int) != newValue)
                                  compass['devId'] as int,
                            ];
                            for (var i = 0; i < kCompassSlotCount; i++) {
                              widget.setParameterSync(
                                'COMPASS_PRIO${i + 1}_ID',
                                i < ordered.length
                                    ? ordered[i].toDouble()
                                    : 0.0,
                              );
                            }
                          },
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      localizations.calibrationFitness,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      localizations.calibrationFitnessDescription,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppTheme.darkDropdownFieldBackground
                      : glass.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: glass.outlineVariant.withValues(alpha: 0.2),
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<double>(
                    value: calFitness,
                    isDense: true,
                    icon: Icon(
                      Icons.arrow_drop_down,
                      color: glass.onSurface.withValues(alpha: 0.8),
                      size: 16,
                    ),
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 13,
                    ),
                    dropdownColor: AppTheme.dropdownMenuBackground(context),
                    items: fitnessOptions.map((entry) {
                      return DropdownMenuItem<double>(
                        value: entry.key,
                        child: Text('${entry.value} (${entry.key})'),
                      );
                    }).toList(),
                    onChanged: _isCompassCalibrating
                        ? null
                        : (double? newValue) {
                            if (newValue != null) {
                              widget.setParameterSync(
                                'COMPASS_CAL_FIT',
                                newValue,
                              );
                            }
                          },
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      localizations.aircraftOrientation,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'AHRS_ORIENTATION',
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppTheme.darkDropdownFieldBackground
                      : glass.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: glass.outlineVariant.withValues(alpha: 0.2),
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: ahrsOrient.clamp(0, 255),
                    isDense: true,
                    icon: Icon(
                      Icons.arrow_drop_down,
                      color: glass.onSurface.withValues(alpha: 0.8),
                      size: 16,
                    ),
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 13,
                    ),
                    dropdownColor: AppTheme.dropdownMenuBackground(context),
                    items: orientationOptions.map((item) {
                      return DropdownMenuItem<int>(
                        value: item['value'] as int,
                        child: Text(
                          item['label'] as String,
                          style: const TextStyle(fontSize: AgcType.bodySmall),
                        ),
                      );
                    }).toList(),
                    onChanged: _isCompassCalibrating
                        ? null
                        : (int? newValue) {
                            if (newValue != null) {
                              widget.setParameterSync(
                                'AHRS_ORIENTATION',
                                newValue.toDouble(),
                              );
                            }
                          },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================
  // 空速计校准UI构建方法
  // ============================================

  Widget _buildAirspeedHardwareStatusStrip(
    Map<String, dynamic> parameters,
    ColorScheme glass,
    AppLocalizations localizations,
  ) {
    final arspdDevId = parameters['ARSPD_DEVID']?.toInt() ?? 0;
    final arspdType = parameters['ARSPD_TYPE']?.toInt() ?? 0;
    final isDetected = arspdDevId > 0;
    final name = isDetected
        ? _getAirspeedDeviceName(arspdDevId, configuredType: arspdType)
        : (arspdType > 0
            ? '${_getAirspeedTypeName(arspdType)} (${localizations.notDetected})'
            : localizations.notDetected);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(Icons.speed, size: 18, color: glass.onSurface),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  localizations.airspeedInformation,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.bold,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${localizations.model}: $name',
                  style: TextStyle(
                    color: isDetected ? glass.onSurface : AgcStatus.warning,
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAirspeedSettingsRow(
      String label, Widget control, ColorScheme glass) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: 13),
          ),
        ),
        Expanded(child: control),
      ],
    );
  }

  Widget _buildAirspeedDropdown({
    required int value,
    required List<MapEntry<int, String>> options,
    required ValueChanged<int?> onChanged,
    required bool enabled,
    required ColorScheme glass,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // DropdownButton 要求：每个 value 唯一，且当前 value 必须在 items 中出现且仅一次。
    final byKey = <int, String>{};
    for (final e in options) {
      byKey.putIfAbsent(e.key, () => e.value);
    }
    if (!byKey.containsKey(value)) {
      byKey[value] = '${value}${AppText.ui('（当前）')}';
    }
    final entries = byKey.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? AppTheme.darkDropdownFieldBackground
            : glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: value,
          isExpanded: true,
          isDense: true,
          icon: Icon(Icons.arrow_drop_down,
              color: glass.onSurface.withValues(alpha: 0.8), size: 16),
          style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall),
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          items: entries
              .map((e) => DropdownMenuItem<int>(
                  value: e.key,
                  child: Text(e.value, style: const TextStyle(fontSize: AgcType.bodySmall))))
              .toList(),
          onChanged: enabled ? onChanged : null,
        ),
      ),
    );
  }

  Widget _buildAirspeedStepperRow({
    required String label,
    required int value,
    required String unit,
    required int step,
    required ValueChanged<int> onChanged,
    required bool enabled,
    required ColorScheme glass,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
            child: Text(label,
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: 13))),
        StepperInput(
          value: value,
          minValue: -9999,
          maxValue: 9999,
          step: step,
          unit: unit,
          onChanged: enabled ? onChanged : null,
          enabled: enabled,
        ),
      ],
    );
  }

  List<MapEntry<int, String>> _getAirspeedSensorTypeOptions() {
    return List.generate(16, (i) => MapEntry(i, _getAirspeedTypeName(i)));
  }

  List<MapEntry<int, String>> _getAirspeedSensorPinOptions() {
    final out = <MapEntry<int, String>>[const MapEntry(-1, 'None')];
    for (var i = 0; i <= 15; i++) {
      out.add(MapEntry(i, 'Pin $i'));
    }
    out.addAll(const [
      MapEntry(51, 'AUXOUT1'),
      MapEntry(52, 'AUXOUT2'),
      MapEntry(53, 'AUXOUT3'),
      MapEntry(54, 'AUXOUT4'),
    ]);
    return out;
  }

  List<MapEntry<int, String>> _getAirspeedI2CBusOptions() {
    return const [
      MapEntry(0, 'Bus 0'),
      MapEntry(1, 'Bus 1'),
      MapEntry(2, 'Bus 2'),
      MapEntry(3, 'Bus 3'),
    ];
  }

  Widget _buildAirspeedBasicConfigCard(
    Map<String, dynamic> parameters,
    ColorScheme glass,
    bool isEnabled,
    int arspdType,
    int arspdPin,
    int arspdBus,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.surface,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.settings, color: glass.onSurface, size: 18),
              const SizedBox(width: 8),
              Text(
                AppText.ui('基本配置'),
                style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _t(
                zh: AppText.ui('配置空速计基础参数与硬件连接'),
                en: 'Configure basic airspeed sensor parameters and hardware connection'),
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_t(zh: '使用空速计', en: 'Use airspeed sensor'),
                  style: TextStyle(color: glass.onSurface, fontSize: 14)),
              Switch(
                value: isEnabled,
                onChanged: _isAirspeedCalibrating
                    ? null
                    : (v) {
                        if (parameters.containsKey('ARSPD_USE')) {
                          widget.setParameterSync('ARSPD_USE', v ? 1.0 : 0.0);
                        } else {
                          widget.setParameterSync(
                              'ARSPD_ENABLE', v ? 1.0 : 0.0);
                        }
                      },
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildAirspeedSettingsRow(
            _t(zh: '传感器类型', en: 'Sensor type'),
            _buildAirspeedDropdown(
              value: arspdType,
              options: _getAirspeedSensorTypeOptions(),
              onChanged: (nv) {
                if (nv != null)
                  widget.setParameterSync('ARSPD_TYPE', nv.toDouble());
              },
              enabled: !_isAirspeedCalibrating,
              glass: glass,
            ),
            glass,
          ),
          const SizedBox(height: 12),
          _buildAirspeedSettingsRow(
            _t(zh: '传感器引脚', en: 'Sensor pin'),
            _buildAirspeedDropdown(
              value: arspdPin,
              options: _getAirspeedSensorPinOptions(),
              onChanged: (nv) {
                if (nv != null)
                  widget.setParameterSync('ARSPD_PIN', nv.toDouble());
              },
              enabled: !_isAirspeedCalibrating,
              glass: glass,
            ),
            glass,
          ),
          const SizedBox(height: 12),
          _buildAirspeedSettingsRow(
            _t(zh: 'I2C总线', en: 'I2C bus'),
            _buildAirspeedDropdown(
              value: arspdBus,
              options: _getAirspeedI2CBusOptions(),
              onChanged: (nv) {
                if (nv != null)
                  widget.setParameterSync('ARSPD_BUS', nv.toDouble());
              },
              enabled: !_isAirspeedCalibrating,
              glass: glass,
            ),
            glass,
          ),
        ],
      ),
    );
  }

  Widget _buildAirspeedCalibrationCard(
    ColorScheme glass,
    double arspdRatio,
    double arspdOffset,
    bool arspdSkipCal,
    bool arspdAutoCal,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.surface,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.tune, color: AgcStatus.info, size: 18),
              const SizedBox(width: 8),
              Text(_t(zh: '校准参数', en: 'Calibration parameters'),
                  style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _t(
                zh: AppText.ui('调整空速计校准系数，默认值通常适用于大多数场景。'),
                en: 'Adjust the calibration coefficient of the airspeed sensor. Default values usually suit most cases.'),
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 16),
          _buildAirspeedStepperRow(
            label: _t(zh: '空速计比例系数', en: 'Airspeed sensor ratio'),
            value: (arspdRatio * 100).round(),
            unit: '',
            step: 1,
            onChanged: (v) => widget.setParameterSync('ARSPD_RATIO', v / 100.0),
            enabled: !_isAirspeedCalibrating,
            glass: glass,
          ),
          const SizedBox(height: 16),
          _buildAirspeedStepperRow(
            label: _t(zh: '空速计偏移量', en: 'Airspeed sensor offset'),
            value: (arspdOffset * 100).round(),
            unit: '',
            step: 1,
            onChanged: (v) =>
                widget.setParameterSync('ARSPD_OFFSET', v / 100.0),
            enabled: !_isAirspeedCalibrating,
            glass: glass,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_t(zh: '跳过启动校准', en: 'Skip startup calibration'),
                  style: TextStyle(color: glass.onSurface, fontSize: 14)),
              Switch(
                value: arspdSkipCal,
                onChanged: _isAirspeedCalibrating
                    ? null
                    : (v) => widget.setParameterSync(
                        'ARSPD_SKIP_CAL', v ? 1.0 : 0.0),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_t(zh: '自动校准', en: 'Auto calibration'),
                  style: TextStyle(color: glass.onSurface, fontSize: 14)),
              Switch(
                value: arspdAutoCal,
                onChanged: _isAirspeedCalibrating
                    ? null
                    : (v) =>
                        widget.setParameterSync('ARSPD_AUTOCAL', v ? 1.0 : 0.0),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAirspeedWindLimitCard(
    ColorScheme glass,
    double arspdWindMax,
    double arspdWindWarn,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.surface,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.wind_power, color: AgcStatus.warning, size: 18),
              const SizedBox(width: 8),
              Text(_t(zh: '风速限制', en: 'Wind speed limits'),
                  style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _t(
                zh: AppText.ui('设置风速监控参数，用于识别和处理空速计异常。'),
                en: 'Set wind-speed monitoring parameters to detect and handle airspeed sensor anomalies'),
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 16),
          _buildAirspeedStepperRow(
            label: _t(zh: '最大风速', en: 'Maximum wind speed'),
            value: (arspdWindMax * 10).round(),
            unit: 'm/s',
            step: 1,
            onChanged: (v) =>
                widget.setParameterSync('ARSPD_WIND_MAX', v / 10.0),
            enabled: !_isAirspeedCalibrating,
            glass: glass,
          ),
          const SizedBox(height: 16),
          _buildAirspeedStepperRow(
            label: _t(zh: '风速告警阈值', en: 'Wind speed warning threshold'),
            value: (arspdWindWarn * 10).round(),
            unit: 'm/s',
            step: 1,
            onChanged: (v) =>
                widget.setParameterSync('ARSPD_WIND_WARN', v / 10.0),
            enabled: !_isAirspeedCalibrating,
            glass: glass,
          ),
        ],
      ),
    );
  }

  Widget _buildAirspeedCalibrationInstructions(
    TelemetryProvider provider,
    ConnectionService connectionService,
    ColorScheme glass,
    bool isConnected,
    AppLocalizations localizations,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.surface,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: AgcStatus.info, size: 18),
              const SizedBox(width: 8),
              Text(
                localizations.calibrationInstructions,
                style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '1. ${localizations.airspeedCalibrationInstruction1}\n'
            '2. ${localizations.airspeedCalibrationInstruction2}\n'
            '3. ${localizations.airspeedCalibrationInstruction3}\n'
            '4. ${localizations.airspeedCalibrationInstruction4}\n'
            '5. ${localizations.airspeedCalibrationInstruction5}\n'
            '6. ${localizations.airspeedCalibrationInstruction6}',
            style: TextStyle(
                color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall, height: 1.6),
          ),
          const SizedBox(height: 16),
          if (!_isAirspeedCalibrating)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: isConnected && !_isAirspeedCalibrating
                    ? () =>
                        _startAirspeedCalibration(provider, connectionService)
                    : null,
                icon: const Icon(Icons.air),
                label: Text(localizations.startCalibration),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AgcStatus.warning,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          if (_isAirspeedCalibrating) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () =>
                    _cancelAirspeedCalibration(provider, connectionService),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AgcStatus.danger,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: Text(
                  localizations.cancelCalibration,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimary,
                      fontSize: 14),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAirspeedTwoColumnLayout(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    ConnectionService connectionService,
    ColorScheme glass,
    bool isDesktop,
    bool isEnabled,
    int arspdType,
    int arspdPin,
    int arspdBus,
    double arspdRatio,
    double arspdOffset,
    bool arspdSkipCal,
    bool arspdAutoCal,
    double arspdWindMax,
    double arspdWindWarn,
    bool isConnected,
    AppLocalizations localizations,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        const spacing = 16.0;
        final leftWidth = isDesktop
            ? (totalWidth - spacing) * 0.6
            : (totalWidth - spacing) * 0.55;
        final rightWidth = isDesktop
            ? (totalWidth - spacing) * 0.4
            : (totalWidth - spacing) * 0.45;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: leftWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildAirspeedBasicConfigCard(parameters, glass, isEnabled,
                      arspdType, arspdPin, arspdBus),
                  const SizedBox(height: 16),
                  _buildAirspeedWindLimitCard(
                      glass, arspdWindMax, arspdWindWarn),
                ],
              ),
            ),
            const SizedBox(width: spacing),
            SizedBox(
              width: rightWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildAirspeedCalibrationCard(glass, arspdRatio, arspdOffset,
                      arspdSkipCal, arspdAutoCal),
                  const SizedBox(height: 16),
                  _buildAirspeedCalibrationInstructions(provider,
                      connectionService, glass, isConnected, localizations),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildAirspeedSingleColumnLayout(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    ConnectionService connectionService,
    ColorScheme glass,
    bool isEnabled,
    int arspdType,
    int arspdPin,
    int arspdBus,
    double arspdRatio,
    double arspdOffset,
    bool arspdSkipCal,
    bool arspdAutoCal,
    double arspdWindMax,
    double arspdWindWarn,
    bool isConnected,
    AppLocalizations localizations,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAirspeedBasicConfigCard(
            parameters, glass, isEnabled, arspdType, arspdPin, arspdBus),
        const SizedBox(height: 16),
        _buildAirspeedCalibrationCard(
            glass, arspdRatio, arspdOffset, arspdSkipCal, arspdAutoCal),
        const SizedBox(height: 16),
        _buildAirspeedWindLimitCard(glass, arspdWindMax, arspdWindWarn),
        const SizedBox(height: 16),
        _buildAirspeedCalibrationInstructions(
            provider, connectionService, glass, isConnected, localizations),
      ],
    );
  }
  // ============================================
  // 空速计校准辅助方法
  // ============================================

  /// 开始空速计校准
  Future<void> _startAirspeedCalibration(
    TelemetryProvider provider,
    ConnectionService connectionService,
  ) async {
    final parameters = provider.parameters;

    // 检查是否实际检测到空速计设备（参考MP实现）
    final arspdDevId = parameters['ARSPD_DEVID']?.toInt() ?? 0;
    if (arspdDevId <= 0) {
      // 未检测到空速计设备
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(AppLocalizations.of(context)!.airspeedSensorNotDetected),
          content: Text(
              AppLocalizations.of(context)!.airspeedSensorNotDetectedMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(AppLocalizations.of(context)!.confirm),
            ),
          ],
        ),
      );
      return;
    }

    // 检查空速计是否启用
    final arspdUse = parameters['ARSPD_USE']?.toInt() ?? 0;
    final arspdEnable = (parameters['ARSPD_ENABLE']?.toInt() ?? 0) == 1;
    if (arspdUse == 0 && !arspdEnable) {
      final shouldContinue = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(AppLocalizations.of(context)!.airspeedSensorNotEnabled),
          content: Text(
              AppLocalizations.of(context)!.airspeedSensorNotEnabledMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(AppLocalizations.of(context)!.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(AppLocalizations.of(context)!.continueCalibration),
            ),
          ],
        ),
      );
      if (shouldContinue != true) {
        return;
      }

      // 用户选择继续校准，自动启用空速计（参考Mission Planner逻辑）
      // 优先使用ARSPD_USE参数（更标准），如果不存在则使用ARSPD_ENABLE
      if (parameters.containsKey('ARSPD_USE')) {
        // ARSPD_USE: 0=不使用, 1=使用, 2=仅在Throttle为零时使用
        await widget.setParameterSync('ARSPD_USE', 1.0);
        debugPrint('✅ [AIRSPEED_CAL] 已自动启用空速计：ARSPD_USE=1');
      } else {
        // 回退到ARSPD_ENABLE（某些固件版本）
        await widget.setParameterSync('ARSPD_ENABLE', 1.0);
        debugPrint('✅ [AIRSPEED_CAL] 已自动启用空速计：ARSPD_ENABLE=1');
      }
    }

    if (!mounted) return;

    // 确认对话框
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.airspeedCalibration),
        content: Text(AppLocalizations.of(context)!.startAirspeedCalibration),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context)!.confirm),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    if (!mounted) return;
    setState(() {
      _isAirspeedCalibrating = true;
      _airspeedCalibrationStatus = _t(zh: '校准中...', en: 'Calibrating...');
      _airspeedCalibrationFallbackTried = false;
      _lastProcessedAirspeedCommandAck = null;
    });

    // 发送校准命令（使用ArduPilot标准参数：param6=2.0）
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final success =
        await MavlinkCommandBuilder.sendAirspeedCalibrationCommandFallback(
      connectionService,
      fcT.$1,
      fcT.$2,
    );

    if (!mounted) return;
    if (!success) {
      setState(() {
        _isAirspeedCalibrating = false;
        _airspeedCalibrationStatus = _t(
            zh: AppText.ui('校准失败：命令发送失败'), en: 'Calibration failed: command send failed');
      });
      return;
    }

    // 设置超时定时器（空速计校准通常需要5-10秒，设置30秒超时）
    _calibrationTimeoutTimer?.cancel();
    _calibrationTimeoutTimer = Timer(const Duration(seconds: 30), () {
      if (mounted && _isAirspeedCalibrating) {
        setState(() {
          _isAirspeedCalibrating = false;
          _airspeedCalibrationStatus =
              _t(zh: '校准超时', en: 'Calibration timeout');
        });
      }
    });
  }

  /// 取消空速计校准
  Future<void> _cancelAirspeedCalibration(
    TelemetryProvider provider,
    ConnectionService connectionService,
  ) async {
    _calibrationTimeoutTimer?.cancel();
    if (connectionService.isConnected) {
      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;
      await MavlinkCommandBuilder.sendPreflightCalibrationCancel(
        connectionService,
        targetSystem,
        targetComponent,
      );
    }
    if (mounted) {
      setState(() {
        _isAirspeedCalibrating = false;
        _airspeedCalibrationStatus = _t(zh: '已取消', en: 'Cancelled');
      });
    }
  }

  // ============================================
  // 遥控校准辅助方法
  // ============================================

  /// 从飞控读取RCX_REVERSED参数（Channel反向设置）
  void _scheduleRcPanelSetup(TelemetryProvider provider) {
    if (_rcPanelSetupScheduled) return;
    _rcPanelSetupScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _rcPanelSetupScheduled = false;
      if (!mounted || _selectedCalibrationType != 'rc') return;
      _loadRcReverseParameters(provider);
      _requestRcCalibrationStreamIfNeeded(provider);
    });
  }

  void _requestRcCalibrationStreamIfNeeded(TelemetryProvider provider,
      {bool force = false}) {
    if (!provider.isConnected) return;
    final now = DateTime.now();
    final last = _lastRcCalibrationStreamRequestAt;
    if (!force &&
        last != null &&
        now.difference(last) < _rcStreamRequestMinInterval) {
      return;
    }
    _lastRcCalibrationStreamRequestAt = now;
    provider.requestRcChannelsStreamForCalibration();
  }

  Future<bool> _setRcCalibrationParameter(String name, double value) async {
    final ok = await widget.setParameterSync(name, value);
    await Future.delayed(_rcParamWriteDelay);
    return ok;
  }

  /// 从飞控读取RCX_REVERSED参数（Channel反向设置）
  void _loadRcReverseParameters(TelemetryProvider provider) {
    final parameters = provider.parameters;

    // 检查参数是否有变化（如果已初始化过）
    bool hasParameterChanges = false;
    if (_lastRcReverseParameters != null) {
      for (int i = 0; i < 16; i++) {
        final channelNum = i + 1;
        final revParamName = 'RC${channelNum}_REVERSED';
        final currentValue = parameters[revParamName]?.toDouble();
        final lastValue = _lastRcReverseParameters![revParamName];
        if (currentValue != lastValue) {
          hasParameterChanges = true;
          break;
        }
      }
    }

    // 如果没有变化且已初始化过，跳过更新
    if (_rcReverseInitialized && !hasParameterChanges) {
      return;
    }

    // 更新反向状态和参数缓存
    bool hasChanges = false;
    _lastRcReverseParameters ??= {};

    for (int i = 0; i < 16; i++) {
      final channelNum = i + 1;
      final revParamName = 'RC${channelNum}_REVERSED';
      final revValue = parameters[revParamName]?.toInt() ?? 0;
      // RCX_REVERSED参数：0=正常，1=反向
      final newReversed = revValue == 1;
      final currentValue = parameters[revParamName]?.toDouble() ?? 0.0;
      _lastRcReverseParameters![revParamName] = currentValue;

      if (_rcChannelReversed[i] != newReversed) {
        _rcChannelReversed[i] = newReversed;
        hasChanges = true;
      }
    }

    _rcReverseInitialized = true;
    if (hasChanges && mounted) {
      setState(() {});
    }
  }

  /// 开始遥控校准（合并确认与准备说明为单一弹窗，黑色风格）
  Future<void> _startRcCalibration(TelemetryProvider provider) async {
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor:
              isDark ? glass.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(
            AppLocalizations.of(context)!.startRcCalibration,
            style:
                TextStyle(color: glass.onSurface, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Text(
              AppLocalizations.of(context)!.startRcCalibrationMessage,
              style: TextStyle(color: glass.onSurfaceVariant, height: 1.5),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(
                AppLocalizations.of(context)!.cancel,
                style: TextStyle(color: glass.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                AppLocalizations.of(context)!.confirm,
                style: TextStyle(color: glass.onSurface),
              ),
            ),
          ],
        );
      },
    );
    if (proceed != true) return;
    _doStartRcCalibration(provider);
  }

  /// 执行开始遥控校准（参考 Mission Planner 第197-232行）
  void _doStartRcCalibration(TelemetryProvider provider) async {
    final connectionService = ConnectionService();
    if (!connectionService.isConnected) {
      CustomAlert.showError(context,
          AppLocalizations.of(context)!.rcCalibrationNotConnectedStart);
      return;
    }

    // 保守请求 RC_CHANNELS 10Hz。不要在校准页反复发请求，也不要恢复到 50Hz，
    // Windows USB/数传链路在 RC 校准和参数写入同时发生时更容易被高频流压垮。
    _oldRcDataStreamRate = 10;
    _requestRcCalibrationStreamIfNeeded(provider, force: true);

    if (!mounted) return;
    setState(() {
      _isRcCalibrating = true;
      _rcCalibrationPhase = 'recording_minmax';
      // 初始化校准值（参考 Mission Planner 第30-35行）
      // rcmin 初始化为 3000，rcmax 初始化为 0，确保任何实际值都能更新
      for (int i = 0; i < 16; i++) {
        _rcCalibrationMin[i] = 3000; // 初始化为最大值
        _rcCalibrationMax[i] = 0; // 初始化为最小值
        _rcCalibrationTrim[i] = 1500;
      }
    });

    // 取消之前的定时器
    _rcCalibrationTimer?.cancel();

    // 启动定时器，实时更新校准值（参考 Mission Planner 第235-320行）
    // 注意：Mission Planner 使用 while 循环（阻塞式），但 Flutter 需要使用定时器（非阻塞）
    // UI 采样 10Hz 足够校准观察，避免通道条刷新触发整页 build 风暴。
    _rcCalibrationTimer =
        Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (!_isRcCalibrating ||
          !mounted ||
          _rcCalibrationPhase != 'recording_minmax') {
        if (!_isRcCalibrating || !mounted) {
          timer.cancel();
        }
        return;
      }

      final rcChannels = provider.telemetryData.rcChannels;
      bool updated = false;

      // 检查Channel1的值是否在 800-2200 范围内（参考 Mission Planner 第244行）
      // 只有在此范围内才记录所有Channel
      if (rcChannels.isNotEmpty &&
          rcChannels[0] > 800 &&
          rcChannels[0] < 2200) {
        // 对所有 16 个Channel，持续使用 Math.Min 和 Math.Max 记录极值（参考 Mission Planner 第246-292行）
        for (int i = 0; i < 16; i++) {
          if (i < rcChannels.length &&
              rcChannels[i] > 800 &&
              rcChannels[i] < 2200) {
            final value = rcChannels[i];
            // 持续记录最小值和最大值
            if (value < _rcCalibrationMin[i]) {
              _rcCalibrationMin[i] = value;
              updated = true;
            }
            if (value > _rcCalibrationMax[i]) {
              _rcCalibrationMax[i] = value;
              updated = true;
            }
          }
        }

        // 实时更新 UI 显示（参考 Mission Planner 第294-318行）
        // 触发 UI 更新以显示 minline/maxline
        if (updated) {
          setState(() {
            // 更新校准状态提示
          });
        }
      }
    });
  }

  /// 完成记录最大最小值（参考 Mission Planner 第197-204行，第322-329行）
  void _finishRecordingMinMax(TelemetryProvider provider) {
    // 验证Channel1（参考 Mission Planner 第322-329行）
    if (_rcCalibrationMin[0] <= 800 || _rcCalibrationMin[0] >= 2200) {
      CustomAlert.showError(
          context,
          AppLocalizations.of(context)!
              .rcCalibrationChannelInputAbnormalCancelled);
      _doCancelRcCalibration();
      return;
    }

    // 进入记录中位值阶段
    _recordTrimValues(provider);
  }

  /// 直接保存校准（合并完成记录和保存功能）
  /// 如果在recording_minmax阶段，先完成记录（验证并记录trim），然后保存
  Future<void> _saveRcCalibrationDirectly(TelemetryProvider provider) async {
    // 如果正在保存，直接返回
    if (_isSaving) return;

    // 如果在recording_minmax阶段，先完成记录
    if (_rcCalibrationPhase == 'recording_minmax') {
      // 验证Channel1（参考 Mission Planner 第322-329行）
      if (_rcCalibrationMin[0] <= 800 || _rcCalibrationMin[0] >= 2200) {
        CustomAlert.showError(
            context,
            AppLocalizations.of(context)!
                .rcCalibrationChannelInputAbnormalCancelled);
        _doCancelRcCalibration();
        return;
      }

      // 直接记录中位值（不显示对话框）
      _doRecordTrimValues(provider);
    }

    // 现在执行保存逻辑
    await _saveRcCalibration(provider);
  }

  /// 记录中位值（TRIM）（参考 Mission Planner 第331-351行）- 黑色风格
  void _recordTrimValues(TelemetryProvider provider) {
    // 显示提示（参考 Mission Planner 第331行）
    showDialog(
      context: context,
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor:
              isDark ? glass.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(
            AppLocalizations.of(context)!.recordTrimValues,
            style:
                TextStyle(color: glass.onSurface, fontWeight: FontWeight.bold),
          ),
          content: Text(
            AppLocalizations.of(context)!.recordTrimValuesMessage,
            style: TextStyle(color: glass.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                AppLocalizations.of(context)!.cancel,
                style: TextStyle(color: glass.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _doRecordTrimValues(provider);
              },
              child: Text(
                AppLocalizations.of(context)!.confirm,
                style: TextStyle(color: glass.onSurface),
              ),
            ),
          ],
        );
      },
    );
  }

  /// 执行记录中位值（参考 Mission Planner 第333-351行）
  void _doRecordTrimValues(TelemetryProvider provider) {
    // 更新一次数据源（参考 Mission Planner 第333行）
    final rcChannels = provider.telemetryData.rcChannels;

    // 获取Channel映射（从 RCMAP_ROLL, RCMAP_PITCH, RCMAP_YAW 参数）
    // 默认值：Roll=1, Pitch=2, Throttle=3, Yaw=4
    final rollChannel = _getRcMapChannel(provider, 'RCMAP_ROLL', 1);
    final pitchChannel = _getRcMapChannel(provider, 'RCMAP_PITCH', 2);
    final yawChannel = _getRcMapChannel(provider, 'RCMAP_YAW', 4);

    // 只对摇杆Channel（Roll、Pitch、Yaw）记录 TRIM 值
    // 注意：Channel索引从 0 开始，参数中的Channel号从 1 开始
    if (rcChannels.isNotEmpty && rollChannel > 0 && rollChannel <= 16) {
      final idx = rollChannel - 1;
      if (idx < rcChannels.length && rcChannels[idx] > 0) {
        _rcCalibrationTrim[idx] = _constrainValue(
            rcChannels[idx], _rcCalibrationMin[idx], _rcCalibrationMax[idx]);
      }
    }

    if (rcChannels.isNotEmpty && pitchChannel > 0 && pitchChannel <= 16) {
      final idx = pitchChannel - 1;
      if (idx < rcChannels.length && rcChannels[idx] > 0) {
        _rcCalibrationTrim[idx] = _constrainValue(
            rcChannels[idx], _rcCalibrationMin[idx], _rcCalibrationMax[idx]);
      }
    }

    if (rcChannels.isNotEmpty && yawChannel > 0 && yawChannel <= 16) {
      final idx = yawChannel - 1;
      if (idx < rcChannels.length && rcChannels[idx] > 0) {
        _rcCalibrationTrim[idx] = _constrainValue(
            rcChannels[idx], _rcCalibrationMin[idx], _rcCalibrationMax[idx]);
      }
    }

    // ThrottleChannel和其他Channel（5-16）不记录 TRIM，保持默认值 1500
    // 这些Channel只保存 MIN 和 MAX

    setState(() {
      _rcCalibrationPhase = 'completed';
    });
  }

  /// 约束值在 min 和 max 之间（参考 Mission Planner 第408-411行）
  int _constrainValue(int value, int min, int max) {
    return (value < min) ? min : ((value > max) ? max : value);
  }

  /// 获取Channel映射参数值
  int _getRcMapChannel(
      TelemetryProvider provider, String paramName, int defaultValue) {
    final params = provider.parameters;
    if (params.containsKey(paramName)) {
      return params[paramName]!.toInt();
    }
    return defaultValue;
  }

  /// 保存遥控校准（参考 Mission Planner 第355-386行）
  Future<void> _saveRcCalibration(TelemetryProvider provider) async {
    // 如果正在保存，直接返回
    if (_isSaving) return;

    final connectionService = ConnectionService();
    if (!connectionService.isConnected) {
      CustomAlert.showError(
          context, AppLocalizations.of(context)!.rcCalibrationNotConnectedSave);
      return;
    }

    // 获取Channel映射（参考 Mission Planner 第60-63行）
    final rollChannel = _getRcMapChannel(provider, 'RCMAP_ROLL', 1);
    final pitchChannel = _getRcMapChannel(provider, 'RCMAP_PITCH', 2);
    final throttleChannel = _getRcMapChannel(provider, 'RCMAP_THROTTLE', 3);
    final yawChannel = _getRcMapChannel(provider, 'RCMAP_YAW', 4);

    // 构建Channel校准值列表（用于显示）
    final List<Widget> channelInfo = [];
    for (int i = 0; i < 16; i++) {
      final min = _rcCalibrationMin[i];
      final max = _rcCalibrationMax[i];
      final trim = _rcCalibrationTrim[i];
      final channelNum = i + 1;

      // 判断是否为摇杆Channel（Roll、Pitch、Yaw）
      final isStickChannel = (channelNum == rollChannel ||
          channelNum == pitchChannel ||
          channelNum == yawChannel);

      // 判断是否为ThrottleChannel
      final isThrottleChannel = (channelNum == throttleChannel);

      // 验证条件（参考 Mission Planner 第363-365行）
      final isValid = min < max &&
          min != 0 &&
          max != 0 &&
          trim <= max &&
          trim >= min &&
          trim != 0 &&
          min != max;

      // 显示所有有效Channel
      if (isValid) {
        if (isStickChannel) {
          channelInfo.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                _t(
                    zh: '通道$channelNum（${_getChannelName(channelNum, rollChannel, pitchChannel, throttleChannel, yawChannel)}）：最小=$min，最大=$max，中位=$trim',
                    en: 'Channel$channelNum (${_getChannelName(channelNum, rollChannel, pitchChannel, throttleChannel, yawChannel)}): min=$min, max=$max, trim=$trim'),
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: AgcType.bodySmall),
              ),
            ),
          );
        } else if (isThrottleChannel) {
          channelInfo.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                _t(
                    zh: '${AppText.ui('通道')}${channelNum}${AppText.ui('（油门）：最小=')}${min}${AppText.ui('，最大=')}${max}',
                    en: 'Channel$channelNum (Throttle): min=$min, max=$max'),
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: AgcType.bodySmall),
              ),
            ),
          );
        } else {
          channelInfo.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                _t(
                    zh: '${AppText.ui('通道')}${channelNum}${AppText.ui('：最小=')}${min}${AppText.ui('，最大=')}${max}',
                    en: 'Channel$channelNum: min=$min, max=$max'),
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: AgcType.bodySmall),
              ),
            ),
          );
        }
      }
    }

    // 确认对话框（参考 Mission Planner 第401-403行）- 黑色风格
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor:
              isDark ? glass.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(
            AppText.ui('确认保存'),
            style:
                TextStyle(color: glass.onSurface, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppText.ui('确定要保存遥控校准结果吗？\n\n校准后的行程范围：'),
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 8),
                ...channelInfo,
                const SizedBox(height: 8),
                Text(
                  AppLocalizations.of(context)!.rcCalibrationNote,
                  style: TextStyle(
                    color: glass.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(
                AppLocalizations.of(context)!.cancel,
                style: TextStyle(color: glass.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                AppLocalizations.of(context)!.confirm,
                style: TextStyle(color: glass.onSurface),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    // 用户确认后，设置保存状态，禁用UI
    if (!mounted) return;
    setState(() {
      _isSaving = true;
    });

    try {
      // 保存每个Channel的校准值（参考 Mission Planner 第355-386行）
      int successCount = 0;
      int failCount = 0;
      String data = '---------------\n';

      for (int i = 0; i < 16; i++) {
        final channelNum = i + 1;
        final min = _rcCalibrationMin[i];
        final max = _rcCalibrationMax[i];
        final trim = _rcCalibrationTrim[i];

        // 判断是否为摇杆Channel（Roll、Pitch、Yaw）
        final isStickChannel = (channelNum == rollChannel ||
            channelNum == pitchChannel ||
            channelNum == yawChannel);

        // 判断是否为ThrottleChannel
        final isThrottleChannel = (channelNum == throttleChannel);

        // 验证条件（参考 Mission Planner 第363-365行）
        // min < max and min/max != 0
        // trim < max && trim >= min && trim != 0 && min != max
        if (min < max &&
            min != 0 &&
            max != 0 &&
            trim <= max &&
            trim >= min &&
            trim != 0 &&
            min != max) {
          // 保存时显示 "Saving" 状态（参考 Mission Planner 第358行）
          if (i == 0) {
            setState(() {
              // 可以在这里更新按钮文本为 "Saving"
            });
          }

          try {
            if (isStickChannel) {
              // 摇杆Channel：保存 MIN、MAX、TRIM
              final minSuccess = await _setRcCalibrationParameter(
                  'RC${channelNum}_MIN', min.toDouble());

              final maxSuccess = await _setRcCalibrationParameter(
                  'RC${channelNum}_MAX', max.toDouble());

              final trimSuccess = await _setRcCalibrationParameter(
                  'RC${channelNum}_TRIM', trim.toDouble());

              if (minSuccess && maxSuccess && trimSuccess) {
                successCount++;
              } else {
                failCount++;
              }
            } else if (isThrottleChannel) {
              // ThrottleChannel：只保存 MIN 和 MAX，不保存 TRIM
              final minSuccess = await _setRcCalibrationParameter(
                  'RC${channelNum}_MIN', min.toDouble());

              final maxSuccess = await _setRcCalibrationParameter(
                  'RC${channelNum}_MAX', max.toDouble());

              if (minSuccess && maxSuccess) {
                successCount++;
              } else {
                failCount++;
              }
            } else {
              // 其他Channel（5-16）：只保存 MIN 和 MAX（如果用户拨动了）
              final minSuccess = await _setRcCalibrationParameter(
                  'RC${channelNum}_MIN', min.toDouble());

              final maxSuccess = await _setRcCalibrationParameter(
                  'RC${channelNum}_MAX', max.toDouble());

              if (minSuccess && maxSuccess) {
                successCount++;
              } else {
                failCount++;
              }
            }

            data =
                '${data}${_t(zh: "通道", en: "Channel")} $channelNum $min | $max\n';
          } catch (e) {
            // 如果保存失败，显示错误信息（参考 Mission Planner 第381-382行）
            if (provider.parameters.containsKey('RC${channelNum}_MIN')) {
              if (!mounted) return;
              CustomAlert.showError(
                  context,
                  AppLocalizations.of(context)!
                      .rcCalibrationSaveChannelFailed('$channelNum'));
            }
            failCount++;
          }
        }
      }

      // 保存所有Channel的反向设置（RCX_REVERSED参数）
      for (int i = 0; i < 16; i++) {
        final channelNum = i + 1;
        final revValue =
            _rcChannelReversed[i] ? 1.0 : 0.0; // RCX_REVERSED: 0=正常, 1=反向
        final revParamName = 'RC${channelNum}_REVERSED';
        final lastValue = _lastRcReverseParameters?[revParamName] ?? 0.0;
        if (lastValue == revValue) continue;
        await _setRcCalibrationParameter(revParamName, revValue);
      }

      // 恢复数据流频率（参考 Mission Planner 第388-399行）
      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      // 恢复 RC_CHANNELS 数据流频率（使用旧频率或默认 50Hz）
      await MavlinkCommandBuilder.requestDataStream(
        connectionService,
        targetSystem,
        targetComponent,
        7, // streamId: 7 = MAV_DATA_STREAM_RC_CHANNELS
        _oldRcDataStreamRate ?? 10, // 保持 RC 校准页保守频率
        1, // startStop: 1 = 开始
      );

      // 等待所有参数设置完成
      await Future.delayed(const Duration(milliseconds: 500));

      if (!mounted) return;
      setState(() {
        _isRcCalibrating = false;
        _rcCalibrationPhase = 'idle';
        _rcCalibrationTimer?.cancel();
        _isSaving = false; // 保存完成，恢复UI
      });

      // 保存成功时不显示任何提示，只有失败时才弹窗提示
      if (failCount > 0) {
        if (!mounted) return;
        CustomAlert.showError(
            context,
            AppLocalizations.of(context)!
                .rcCalibrationPartialSaveFailed(successCount, failCount),
            duration: const Duration(seconds: 3));
      }
    } catch (e) {
      setState(() {
        _isSaving = false; // 保存失败，恢复UI
      });
      if (!mounted) return;
      CustomAlert.showError(
          context, AppLocalizations.of(context)!.rcCalibrationSaveFailed('$e'));
    }
  }

  /// 获取Channel名称（用于显示）
  String _getChannelName(int channelNum, int rollChannel, int pitchChannel,
      int throttleChannel, int yawChannel) {
    if (channelNum == rollChannel) return _t(zh: '横滚', en: 'Roll');
    if (channelNum == pitchChannel) return _t(zh: '俯仰', en: 'Pitch');
    if (channelNum == throttleChannel) return _t(zh: '油门', en: 'Throttle');
    if (channelNum == yawChannel) return _t(zh: '偏航', en: 'Yaw');
    return _t(zh: '通道$channelNum', en: 'Channel$channelNum');
  }

  /// 左侧Channel 1–4 专用布局（按附图：1、4 水平，2、3 垂直并排）
  Widget _buildChannels1To4Left(
      TelemetryProvider provider, List<int> rcChannels) {
    final rollCh = _getRcMapChannel(provider, 'RCMAP_ROLL', 1);
    final pitchCh = _getRcMapChannel(provider, 'RCMAP_PITCH', 2);
    final throttleCh = _getRcMapChannel(provider, 'RCMAP_THROTTLE', 3);
    final yawCh = _getRcMapChannel(provider, 'RCMAP_YAW', 4);
    int v(int i) =>
        (rcChannels.isNotEmpty && i < rcChannels.length && rcChannels[i] > 0)
            ? rcChannels[i]
            : 1500;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildChannelItem(
          0,
          v(0),
          axis: Axis.horizontal,
          showInvert: true,
          labelOverride:
              '${_t(zh: '通道1', en: 'Channel1')} (${_getChannelName(1, rollCh, pitchCh, throttleCh, yawCh)})',
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildChannelItem(
                1,
                v(1),
                axis: Axis.vertical,
                showInvert: true,
                labelOverride:
                    '${_t(zh: '通道2', en: 'Channel2')} (${_getChannelName(2, rollCh, pitchCh, throttleCh, yawCh)})',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildChannelItem(
                2,
                v(2),
                axis: Axis.vertical,
                showInvert: true,
                labelOverride:
                    '${_t(zh: '通道3', en: 'Channel3')} (${_getChannelName(3, rollCh, pitchCh, throttleCh, yawCh)})',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _buildChannelItem(
          3,
          v(3),
          axis: Axis.horizontal,
          showInvert: true,
          labelOverride:
              '${_t(zh: '通道4', en: 'Channel4')} (${_getChannelName(4, rollCh, pitchCh, throttleCh, yawCh)})',
        ),
      ],
    );
  }

  /// 通道 5–16：横屏双列；竖屏或窄屏单列，避免卡片过窄导致文字截断。
  Widget _buildChannels5To16Layout(
    TelemetryProvider provider,
    List<int> rcChannels, {
    bool singleColumn = false,
  }) {
    int v(int i) =>
        (rcChannels.isNotEmpty && i < rcChannels.length && rcChannels[i] > 0)
            ? rcChannels[i]
            : 1500;

    Widget columnForRange(int startInclusive, int endExclusive) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int channelIndex = startInclusive;
              channelIndex < endExclusive;
              channelIndex++)
            _buildChannelItem(
              channelIndex,
              v(channelIndex),
              axis: Axis.horizontal,
              showInvert: true,
            ),
        ],
      );
    }

    if (singleColumn) {
      return columnForRange(4, 16);
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: columnForRange(4, 10)),
        const SizedBox(width: 10),
        Expanded(child: columnForRange(10, 16)),
      ],
    );
  }

  /// 取消遥控校准（参考QGC实现）- 黑色风格
  void _cancelRcCalibration() {
    // 确认对话框
    showDialog(
      context: context,
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor:
              isDark ? glass.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(
            _t(zh: '取消校准', en: 'Cancel calibration'),
            style:
                TextStyle(color: glass.onSurface, fontWeight: FontWeight.bold),
          ),
          content: Text(
            AppLocalizations.of(context)!.confirmCancelCalibration,
            style: TextStyle(color: glass.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                AppLocalizations.of(context)!.continueCalibration,
                style: TextStyle(color: glass.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _doCancelRcCalibration();
              },
              child: Text(
                AppLocalizations.of(context)!.confirmCancel,
                style: TextStyle(color: glass.onSurface),
              ),
            ),
          ],
        );
      },
    );
  }

  /// 执行取消遥控校准
  void _doCancelRcCalibration() async {
    _rcCalibrationTimer?.cancel();

    // 恢复数据流频率（如果已保存）
    if (_oldRcDataStreamRate != null) {
      final connectionService = ConnectionService();
      if (connectionService.isConnected) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final fcT = provider.resolveMavlinkAutopilotCommandTarget();
        final targetSystem = fcT.$1;
        final targetComponent = fcT.$2;

        await MavlinkCommandBuilder.requestDataStream(
          connectionService,
          targetSystem,
          targetComponent,
          7, // streamId: 7 = MAV_DATA_STREAM_RC_CHANNELS
          _oldRcDataStreamRate!,
          1, // startStop: 1 = 开始
        );
      }
    }

    if (!mounted) return;
    setState(() {
      _isRcCalibrating = false;
      _rcCalibrationPhase = 'idle';
      _isSaving = false; // 重置保存状态
      // 重置校准值（参考 Mission Planner 第30-35行）
      _rcCalibrationMin = List.filled(16, 3000);
      _rcCalibrationMax = List.filled(16, 0);
      _rcCalibrationTrim = List.filled(16, 1500);
      _oldRcDataStreamRate = null;
    });
  }

  /// 构建Channel项（参考附图UI风格）
  /// [axis] 水平或垂直进度条；[showInvert] 是否显示反转复选框（Channel5-16为false）；[labelOverride] 可选标签如「Channel1 (Roll)」
  Widget _buildChannelItem(
    int channelIndex,
    int value, {
    Axis axis = Axis.horizontal,
    bool showInvert = true,
    String? labelOverride,
  }) {
    final localizations = AppLocalizations.of(context)!;
    // 扩大Channel显示范围：从800到2200，让用户能清楚看到最大最小和红色边界线
    const int displayRangeMin = 800;
    const int displayRangeMax = 2200;
    const int displayRange = displayRangeMax - displayRangeMin; // 1400

    // 获取实时记录的校准值（参考 Mission Planner：红色边界线根据用户推动Channel实时更新）
    // 注意：初始化时 rcmin=3000, rcmax=0，所以需要处理初始值
    final recordedMin = _isRcCalibrating
        ? (_rcCalibrationMin[channelIndex] < 3000
            ? _rcCalibrationMin[channelIndex]
            : displayRangeMin)
        : displayRangeMin;
    final recordedMax = _isRcCalibrating
        ? (_rcCalibrationMax[channelIndex] > 0
            ? _rcCalibrationMax[channelIndex]
            : displayRangeMax)
        : displayRangeMax;
    final trim = _isRcCalibrating ? _rcCalibrationTrim[channelIndex] : 1500;

    // 如果Channel被反向，Apply反向公式：reversedValue = 2 * trim - originalValue
    // 参考 ArduPilot 和 Mission Planner 的实现
    // 反向时，min 和 max 也需要反向：reversedMin = 2 * trim - originalMax, reversedMax = 2 * trim - originalMin
    final isReversed = _rcChannelReversed[channelIndex];
    final displayValue = isReversed ? (2 * trim - value).round() : value;

    // 计算显示用的 min 和 max（反向时需要转换）
    int displayMin, displayMax;
    if (isReversed) {
      // 反向后的 min = 2 * trim - originalMax
      // 反向后的 max = 2 * trim - originalMin
      displayMin = (2 * trim - recordedMax).round();
      displayMax = (2 * trim - recordedMin).round();
    } else {
      displayMin = recordedMin;
      displayMax = recordedMax;
    }

    // 确保min < max，避免除零错误
    final safeMin = displayMin < displayMax
        ? displayMin
        : (displayMin > 0 ? displayMin : displayRangeMin);
    final safeMax = displayMax > displayMin
        ? displayMax
        : (displayMax > 0 ? displayMax : displayRangeMax);

    // 计算归一化值（基于固定的显示范围800-2200）
    final normalizedValue =
        ((displayValue - displayRangeMin) / displayRange).clamp(0.0, 1.0);

    // 判断值是否在记录的范围内
    final isInRange = displayValue >= safeMin && displayValue <= safeMax;
    final isAtMin = displayValue <= safeMin + 10;
    final isAtMax = displayValue >= safeMax - 10;
    final isAtTrim = (displayValue - trim).abs() <= 10;

    // 判断当前Channel是否正在校准（所有Channel在 recording_minmax 阶段都自动记录）
    bool isRecording =
        _isRcCalibrating && _rcCalibrationPhase == 'recording_minmax';

    // Channel5-16（index >= 4）使用较小的间距
    final bottomMargin = channelIndex >= 4 ? 4.0 : 12.0;
    final itemPadding = channelIndex >= 4
        ? (_isRcCalibrating ? const EdgeInsets.all(4) : EdgeInsets.zero)
        : (_isRcCalibrating ? const EdgeInsets.all(8) : EdgeInsets.zero);

    return Container(
      margin: EdgeInsets.only(bottom: bottomMargin),
      padding: itemPadding,
      decoration: isRecording
          ? BoxDecoration(
              color: AgcStatus.info.withOpacity(0.1), // 记录中：蓝色提示
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: AgcStatus.info.withOpacity(0.3),
                width: 1,
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 水平条：Channel文本行 + 进度条行；垂直条：单行 Row(标签|条|反转)
          if (axis == Axis.horizontal) ...[
            Builder(
              builder: (context) {
                final narrow = _isRcLayoutNarrow(context);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          labelOverride ??
                              _t(
                                  zh: '${AppText.ui('通道')}${channelIndex + 1}',
                                  en: 'Channel${channelIndex + 1}'),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontSize: AgcType.bodySmall,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '$displayValue',
                          style: TextStyle(
                            color: isInRange
                                ? Theme.of(context).colorScheme.onSurface
                                : AgcStatus.danger,
                            fontSize: AgcType.bodySmall,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (_isRcCalibrating && !narrow)
                          Text(
                            '(Min: $displayMin, Max: $displayMax)',
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: AgcType.micro,
                            ),
                          ),
                      ],
                    ),
                    if (_isRcCalibrating && narrow)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          _t(
                            zh: '${AppText.ui('最小: ')}${displayMin}${AppText.ui('，最大: ')}${displayMax}',
                            en: 'Min: $displayMin, Max: $displayMax',
                          ),
                          style: TextStyle(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            fontSize: AgcType.micro,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .outlineVariant
                          .withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final progressBarWidth = constraints.maxWidth;
                        // 计算 minline、maxline 和 trim 位置（基于固定的显示范围800-2200）
                        // 红色边界线根据实时更新的min/max值动态显示（参考 Mission Planner）
                        double minLinePosition = 0.0;
                        double maxLinePosition = 0.0;
                        double trimPosition = 0.0;

                        if (progressBarWidth > 0 && progressBarWidth.isFinite) {
                          // 计算 minline 位置（基于固定范围800-2200）
                          final minRatio =
                              ((safeMin - displayRangeMin) / displayRange)
                                  .clamp(0.0, 1.0);
                          minLinePosition = minRatio * progressBarWidth;
                          minLinePosition =
                              minLinePosition.clamp(0.0, progressBarWidth);

                          // 计算 maxline 位置（基于固定范围800-2200）
                          final maxRatio =
                              ((safeMax - displayRangeMin) / displayRange)
                                  .clamp(0.0, 1.0);
                          maxLinePosition = maxRatio * progressBarWidth;
                          maxLinePosition =
                              maxLinePosition.clamp(0.0, progressBarWidth);

                          // 计算 trim 位置（基于固定范围800-2200）
                          final trimRatio =
                              ((trim - displayRangeMin) / displayRange)
                                  .clamp(0.0, 1.0);
                          trimPosition = trimRatio * progressBarWidth;
                          trimPosition =
                              trimPosition.clamp(0.0, progressBarWidth);
                        }

                        return Stack(
                          children: [
                            // 白色填充部分（从左侧开始，显示当前值位置）
                            FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: normalizedValue.isFinite
                                  ? normalizedValue.clamp(0.0, 1.0)
                                  : 0.0,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: isInRange
                                      ? Theme.of(context).colorScheme.onSurface
                                      : AgcStatus.danger,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                            // minline 标记（红色边界线，根据用户推动Channel实时更新位置）
                            if (_isRcCalibrating &&
                                _rcCalibrationPhase == 'recording_minmax' &&
                                minLinePosition.isFinite &&
                                minLinePosition >= 0)
                              Positioned(
                                left: minLinePosition,
                                child: Container(
                                  width: 2,
                                  height: 6,
                                  color: AgcStatus.danger,
                                ),
                              ),
                            // maxline 标记（红色边界线，根据用户推动Channel实时更新位置）
                            if (_isRcCalibrating &&
                                _rcCalibrationPhase == 'recording_minmax' &&
                                maxLinePosition.isFinite &&
                                maxLinePosition >= 0)
                              Positioned(
                                left: maxLinePosition,
                                child: Container(
                                  width: 2,
                                  height: 6,
                                  color: AgcStatus.danger,
                                ),
                              ),
                            // 中位线标记（trim，蓝色）
                            if (_isRcCalibrating &&
                                trimPosition.isFinite &&
                                trimPosition >= 0)
                              Positioned(
                                left: trimPosition,
                                child: Container(
                                  width: 2,
                                  height: 6,
                                  color: AgcStatus.info,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                // 反向复选框（仅当 showInvert 为 true 时显示，Channel5-16 不显示）
                if (showInvert) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: _isSaving
                        ? null
                        : () async {
                            final newValue = !_rcChannelReversed[channelIndex];
                            setState(() {
                              _rcChannelReversed[channelIndex] = newValue;
                            });
                            final channelNum = channelIndex + 1;
                            final revParamName = 'RC${channelNum}_REVERSED';
                            final revValue = newValue ? 1.0 : 0.0;
                            final success = await widget.setParameterSync(
                                revParamName, revValue);
                            if (!mounted) return;
                            if (!success) {
                              setState(() {
                                _rcChannelReversed[channelIndex] = !newValue;
                              });
                              CustomAlert.showError(
                                  context,
                                  AppLocalizations.of(context)!
                                      .rcCalibrationSaveReverseSettingFailed,
                                  duration: const Duration(seconds: 2));
                            }
                          },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: _rcChannelReversed[channelIndex]
                            ? AgcStatus.warning.withOpacity(0.2)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(AgcRadius.xs),
                        border: Border.all(
                          color: _rcChannelReversed[channelIndex]
                              ? AgcStatus.warning
                              : Theme.of(context)
                                  .colorScheme
                                  .outlineVariant
                                  .withValues(alpha: 0.3),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _rcChannelReversed[channelIndex]
                                ? Icons.check_box
                                : Icons.check_box_outline_blank,
                            size: 16,
                            color: _rcChannelReversed[channelIndex]
                                ? AgcStatus.warning
                                : Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            localizations.reverse,
                            style: TextStyle(
                              color: _rcChannelReversed[channelIndex]
                                  ? AgcStatus.warning
                                  : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ] else ...[
            // 垂直条布局：Row(Column(标签, 数值) | 垂直条 | 反转?) — 使用 Flexible 避免手机端右侧溢出
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        labelOverride ??
                            _t(
                                zh: '${AppText.ui('通道')}${channelIndex + 1}',
                                en: 'Channel${channelIndex + 1}'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: AgcType.bodySmall,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                      Text(
                        '$displayValue',
                        style: TextStyle(
                          color: isInRange
                              ? Theme.of(context).colorScheme.onSurface
                              : AgcStatus.danger,
                          fontSize: AgcType.bodySmall,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (_isRcCalibrating) ...[
                        Text(
                          _t(zh: '最小: $displayMin', en: 'Min: $displayMin'),
                          style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: AgcType.micro),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                        Text(
                          _t(zh: '最大: $displayMax', en: 'Max: $displayMax'),
                          style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: AgcType.micro),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _buildVerticalChannelBar(
                  channelIndex: channelIndex,
                  displayValue: displayValue,
                  normalizedValue: normalizedValue,
                  safeMin: safeMin,
                  safeMax: safeMax,
                  trim: trim,
                  isInRange: isInRange,
                ),
                if (showInvert) ...[
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: _isSaving
                        ? null
                        : () async {
                            final newValue = !_rcChannelReversed[channelIndex];
                            setState(() {
                              _rcChannelReversed[channelIndex] = newValue;
                            });
                            final channelNum = channelIndex + 1;
                            final revParamName = 'RC${channelNum}_REVERSED';
                            final revValue = newValue ? 1.0 : 0.0;
                            final success = await widget.setParameterSync(
                                revParamName, revValue);
                            if (!mounted) return;
                            if (!success) {
                              setState(() {
                                _rcChannelReversed[channelIndex] = !newValue;
                              });
                              CustomAlert.showError(
                                  context,
                                  AppLocalizations.of(context)!
                                      .rcCalibrationSaveReverseSettingFailed,
                                  duration: const Duration(seconds: 2));
                            }
                          },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 2),
                      decoration: BoxDecoration(
                        color: _rcChannelReversed[channelIndex]
                            ? AgcStatus.warning.withValues(alpha: 0.2)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(AgcRadius.xs),
                        border: Border.all(
                          color: _rcChannelReversed[channelIndex]
                              ? AgcStatus.warning
                              : Theme.of(context)
                                  .colorScheme
                                  .outlineVariant
                                  .withValues(alpha: 0.3),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _rcChannelReversed[channelIndex]
                                ? Icons.check_box
                                : Icons.check_box_outline_blank,
                            size: 14,
                            color: _rcChannelReversed[channelIndex]
                                ? AgcStatus.warning
                                : Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            localizations.reverse,
                            style: TextStyle(
                              color: _rcChannelReversed[channelIndex]
                                  ? AgcStatus.warning
                                  : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                              fontSize: AgcType.micro,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// 构建垂直Channel条（用于Channel2、3：Pitch、Throttle）
  /// 标签与数值在左侧，进度条自下而上填充，红色/蓝色线为水平短线
  Widget _buildVerticalChannelBar({
    required int channelIndex,
    required int displayValue,
    required double normalizedValue,
    required int safeMin,
    required int safeMax,
    required int trim,
    required bool isInRange,
  }) {
    const int displayRangeMin = 800;
    const int displayRangeMax = 2200;
    const int displayRange = displayRangeMax - displayRangeMin;
    const double barWidth = 8.0;
    const double barHeight = 90.0;

    double minLinePosition = 0.0;
    double maxLinePosition = 0.0;
    double trimPosition = 0.0;
    if (barHeight > 0) {
      final minRatio =
          ((safeMin - displayRangeMin) / displayRange).clamp(0.0, 1.0);
      minLinePosition = minRatio * barHeight;
      final maxRatio =
          ((safeMax - displayRangeMin) / displayRange).clamp(0.0, 1.0);
      maxLinePosition = maxRatio * barHeight;
      final trimRatio =
          ((trim - displayRangeMin) / displayRange).clamp(0.0, 1.0);
      trimPosition = trimRatio * barHeight;
    }

    return SizedBox(
      width: barWidth,
      height: barHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final h = constraints.maxHeight;
          return Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .outlineVariant
                      .withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              FractionallySizedBox(
                alignment: Alignment.bottomCenter,
                heightFactor: normalizedValue.isFinite
                    ? normalizedValue.clamp(0.0, 1.0)
                    : 0.0,
                child: Container(
                  decoration: BoxDecoration(
                    color: isInRange
                        ? Theme.of(context).colorScheme.onSurface
                        : AgcStatus.danger,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              if (_isRcCalibrating &&
                  _rcCalibrationPhase == 'recording_minmax' &&
                  minLinePosition.isFinite &&
                  minLinePosition >= 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: minLinePosition.clamp(0.0, h - 2),
                  child: Container(height: 2, color: AgcStatus.danger),
                ),
              if (_isRcCalibrating &&
                  _rcCalibrationPhase == 'recording_minmax' &&
                  maxLinePosition.isFinite &&
                  maxLinePosition >= 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: maxLinePosition.clamp(0.0, h - 2),
                  child: Container(height: 2, color: AgcStatus.danger),
                ),
              if (_isRcCalibrating &&
                  trimPosition.isFinite &&
                  trimPosition >= 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: trimPosition.clamp(0.0, h - 2),
                  child: Container(height: 2, color: AgcStatus.info),
                ),
            ],
          );
        },
      ),
    );
  }

  /// 监听校准状态（从AlertService获取COMMAND_ACK和STATUSTEXT消息）
  void _listenToCalibrationStatus() {
    if (!mounted || !_isAccelCalibrating || _alertService == null) return;
    _processAccelCalibrationAlerts(_alertService!);
  }

  String _accelAlertDedupeKey(AlertInfo alert) =>
      '${alert.source}|${alert.text}|${alert.timestamp.millisecondsSinceEpoch}';

  void _processAccelCalibrationAlerts(AlertService alertService) {
    if (!_isAccelCalibrating || alertService.alertHistory.isEmpty) return;

    final now = DateTime.now();
    final calibrationAlerts = alertService.alertHistory.where((alert) {
      if (now.difference(alert.timestamp).inSeconds > 30) return false;
      final alertText = alert.text.toLowerCase();
      return alert.source == 'COMMAND_ACK' ||
          alert.source == 'STATUSTEXT' ||
          alertText.contains('calibrat') ||
          alertText.contains('校准') ||
          alertText.contains('accel') ||
          alertText.contains('level') ||
          alertText.contains('水平');
    }).toList();

    if (calibrationAlerts.isEmpty) return;

    final latestAlert = calibrationAlerts.last;
    final dedupeKey = _accelAlertDedupeKey(latestAlert);
    if (dedupeKey == _lastProcessedAccelAlertKey) return;
    _lastProcessedAccelAlertKey = dedupeKey;

    final alertText = latestAlert.text.toLowerCase();
    final originalText = latestAlert.text;

    if (latestAlert.source == 'COMMAND_ACK') {
      _handleAccelCalibrationCommandAck(alertText, originalText);
    } else if (latestAlert.source == 'STATUSTEXT') {
      _handleAccelCalibrationStatusText(alertText, originalText);
    }
  }

  void _handleAccelCalibrationCommandAck(
      String alertText, String originalText) {
    if (alertText.contains('denied') ||
        alertText.contains('unsupported') ||
        alertText.contains('failed') ||
        alertText.contains('拒绝') ||
        alertText.contains('不支持') ||
        alertText.contains('失败')) {
      if (!alertText.contains('preflight') &&
          !alertText.contains('calibration') &&
          !alertText.contains('校准') &&
          !originalText.contains('241')) {
        return;
      }
      if (!mounted) return;
      setState(() {
        _isAccelCalibrating = false;
        _accelCalStepConfirmPending = false;
        String errorDetail = '';
        final localizations = AppLocalizations.of(context)!;
        if (alertText.contains('denied') || alertText.contains('拒绝')) {
          errorDetail = localizations.commandDenied;
        } else if (alertText.contains('unsupported') ||
            alertText.contains('不支持')) {
          if (_accelCalibrationMode == localizations.levelCalibration) {
            errorDetail = localizations.levelCalibrationNotSupported;
          } else if (_accelCalibrationMode ==
              localizations.sixPointCalibration) {
            errorDetail = localizations.sixPointCalibrationNotSupported;
          } else {
            errorDetail = localizations.commandNotSupported;
          }
        } else if (alertText.contains('failed') || alertText.contains('失败')) {
          errorDetail = localizations.commandExecutionFailed;
        } else {
          errorDetail = localizations.commandExecutionFailedGeneral;
        }
        _accelCalibrationStatus =
            '$_accelCalibrationMode ${localizations.accelCalStatusFailedSuffix}: $errorDetail';
        _accelCalibrationStep = 0;
        _accelCalibrationStepMessage = '';
        _calibrationTimeoutTimer?.cancel();
        _canConfirmCurrentStep = false;
        _accelCalibrationStepCompleted = List.filled(7, false);
      });
      return;
    }

    // 六面校准步骤仅由 ACCELCAL_VEHICLE_POS(42429) 驱动，不用 COMMAND_ACK 提前放开「下一步」
  }

  void _handleAccelCalibrationStatusText(
      String alertText, String originalText) {
    final bool isTrimOk = alertText.contains('trim ok') ||
        alertText.contains('trim:') ||
        originalText.contains('Trim OK') ||
        originalText.contains('Trim:');
    final bool isTrimOkExtended = isTrimOk ||
        alertText.contains('trimok') ||
        alertText.contains('trim_ok') ||
        alertText.contains('trim-ok') ||
        originalText.contains('TRIM OK') ||
        originalText.contains('TrimOk');

    if (isTrimOkExtended &&
        _isLevelCalibrationMode() &&
        _isAccelCalibrating &&
        mounted) {
      setState(() {
        _isAccelCalibrating = false;
        _accelCalStepConfirmPending = false;
        _accelCalibrationStatus =
            AppLocalizations.of(context)!.levelCalibrationSuccess;
        _accelCalibrationStep = 0;
        _accelCalibrationStepMessage = '';
        _calibrationTimeoutTimer?.cancel();
      });
      _refreshCalibrationParamsAfterSuccess();
      return;
    }

    if ((alertText.contains('成功') ||
            alertText.contains('success') ||
            alertText.contains('complete') ||
            alertText.contains('完成') ||
            alertText.contains('calibration complete') ||
            alertText.contains('calibration successful')) &&
        mounted) {
      setState(() {
        _isAccelCalibrating = false;
        _accelCalStepConfirmPending = false;
        final loc = AppLocalizations.of(context)!;
        _accelCalibrationStatus =
            '$_accelCalibrationMode ${loc.accelCalStatusSucceededSuffix}';
        _accelCalibrationStep = 0;
        _accelCalibrationStepMessage = '';
        _calibrationTimeoutTimer?.cancel();
        _canConfirmCurrentStep = false;
        if (_isSixPointCalibrationMode()) {
          _accelCalibrationStepCompleted = List.filled(7, true);
        }
      });
      _refreshCalibrationParamsAfterSuccess();
      return;
    }

    if (alertText.contains('失败') ||
        alertText.contains('fail') ||
        alertText.contains('error') ||
        alertText.contains('calibration failed') ||
        alertText.contains('calibration error')) {
      if (_isAccelCalibrating) {
        _sendAccelCalibrationResetCommand();
      }
      if (!mounted) return;
      setState(() {
        _isAccelCalibrating = false;
        _accelCalStepConfirmPending = false;
        final loc = AppLocalizations.of(context)!;
        _accelCalibrationStatus =
            '$_accelCalibrationMode ${loc.accelCalStatusFailedSuffix}';
        _accelCalibrationStep = 0;
        _accelCalibrationStepMessage = '';
        _calibrationTimeoutTimer?.cancel();
        _canConfirmCurrentStep = false;
        _accelCalibrationStepCompleted = List.filled(7, false);
      });
      return;
    }

    if (_isSixPointCalibrationMode()) {
      // 步骤由 COMMAND_LONG(42429) 驱动；STATUSTEXT 仅作辅助文案展示
      if (mounted &&
          (alertText.contains('place') ||
              alertText.contains('vehicle') ||
              alertText.contains('press') ||
              alertText.contains('放置') ||
              alertText.contains('calibrat'))) {
        setState(() {
          if (originalText.isNotEmpty) {
            _accelCalibrationStepMessage = originalText;
          }
        });
      }
      return;
    }

    if (_isLevelCalibrationMode()) {
      final bool isTrimOkLevel = alertText.contains('trim ok') ||
          alertText.contains('trim:') ||
          alertText.contains('trimok') ||
          alertText.contains('trim_ok') ||
          alertText.contains('trim-ok') ||
          originalText.contains('Trim OK') ||
          originalText.contains('Trim:') ||
          originalText.contains('TRIM OK') ||
          originalText.contains('TRIM:') ||
          originalText.contains('TrimOk') ||
          alertText.contains('calibration complete') ||
          alertText.contains('calibration successful') ||
          alertText.contains('校准完成') ||
          alertText.contains('校准成功');

      if (isTrimOkLevel && mounted) {
        setState(() {
          _isAccelCalibrating = false;
          _accelCalStepConfirmPending = false;
          _accelCalibrationStatus =
              AppLocalizations.of(context)!.levelCalibrationSuccess;
          _accelCalibrationStep = 0;
          _accelCalibrationStepMessage = '';
          _calibrationTimeoutTimer?.cancel();
        });
        _refreshCalibrationParamsAfterSuccess();
      } else if (mounted) {
        setState(() {
          _accelCalibrationStepMessage = originalText;
        });
      }
    }
  }

  void _refreshCalibrationParamsAfterSuccess() {
    Future.delayed(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      _telemetryProvider?.requestParamsForFcUi(FcSettingsScreenId.calibration);
    });
  }

  void _sendAccelCalibrationResetCommand() {
    final connectionService = ConnectionService();
    final provider = _telemetryProvider;
    if (provider == null || !connectionService.isConnected) return;

    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final resetCommand = MavlinkCommandBuilder.buildCommandLong(
      fcT.$1,
      fcT.$2,
      MavlinkCommandBuilder.MAV_CMD_PREFLIGHT_CALIBRATION,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
    );
    connectionService.sendData(resetCommand);
  }
}

/// RC 通道条局部刷新：200ms 定时器仅重建通道条，避免整页 [setState]。
class _RcChannelBarsPanel extends StatefulWidget {
  final bool isPanelActive;
  final Widget Function(TelemetryProvider provider, List<int> rcChannels)
      builder;

  const _RcChannelBarsPanel({
    required this.isPanelActive,
    required this.builder,
  });

  @override
  State<_RcChannelBarsPanel> createState() => _RcChannelBarsPanelState();
}

class _RcChannelBarsPanelState extends State<_RcChannelBarsPanel> {
  Timer? _timer;
  final StorageService _storage = StorageService();

  @override
  void initState() {
    super.initState();
    VirtualJoystickRcPreview.instance.lastUpdate.addListener(_onPreviewChanged);
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant _RcChannelBarsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPanelActive != widget.isPanelActive) {
      _syncTimer();
    }
  }

  void _onPreviewChanged() {
    if (!mounted || !widget.isPanelActive) return;
    setState(() {});
  }

  void _syncTimer() {
    _timer?.cancel();
    if (!widget.isPanelActive) return;
    final fast = _storage.getVirtualJoystickEnabled();
    final interval = fast
        ? const Duration(milliseconds: 50)
        : const Duration(milliseconds: 200);
    _timer = Timer.periodic(interval, (timer) {
      if (!mounted || !widget.isPanelActive) {
        timer.cancel();
        return;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    VirtualJoystickRcPreview.instance.lastUpdate
        .removeListener(_onPreviewChanged);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final rc = VirtualJoystickRcPreview.instance
        .mergeWithTelemetry(provider.telemetryData.rcChannels);
    return widget.builder(provider, rc);
  }
}
