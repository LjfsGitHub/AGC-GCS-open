import 'dart:async';
import 'dart:ui' show FontFeature;
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/fc_settings_param_manifest.dart';
import '../../services/storage_service.dart';
import '../../services/connection_service.dart';
import '../../services/api_service.dart';
import '../../services/param_config_upload_service.dart';
import '../../services/param_snapshot_service.dart';
import '../../constants/param_import_policy.dart';
import '../../widgets/param_import_filter_preview_dialog.dart';
import '../../services/image_cache_service.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../utils/custom_alert.dart';
import '../../models/fc_quick_settings_ports.dart';
import '../../models/frame_parameter_config.dart';
import '../../screens/wiring_diagram_screen.dart';
import '../../widgets/frame_parameter_config_dialog.dart';
import '../../widgets/copter_frame_parameter_config_dialog.dart';
import 'heli_parameter_config_screen.dart';
import '../../models/heli_parameter_config.dart' hide ServoChannelConfig;
import '../../widgets/reboot_waiting_overlay_dialog.dart';
import '../../widgets/download_network_config_apply_dialog.dart';
import '../../services/parameter_metadata_service.dart';
import '../../utils/vehicle_type_detector.dart';
import '../../firmware/apm/ap_copter_47_parameter_profile.dart';
import '../../firmware/apm/ap_param_unit_spec.dart';
import '../../firmware/apm/ap_plane_47_parameter_profile.dart';
import '../../utils/ap_firmware_version.dart';
import '../../widgets/parameter_input_widget.dart';
import 'helicopter_settings.dart';
import '../../providers/auth_provider.dart';
import '../../providers/language_provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../utils/param_config_category_label.dart';
import '../../utils/settings_input_focus_scope.dart';
import '../../config/app_theme.dart';
import '../../config/app_breakpoints.dart';
import '../../widgets/agc/agc.dart';
import '../../widgets/parameter_load_circular_indicator.dart';
import '../../widgets/flight_control/fc_settings_scroll_page.dart';
import '../../widgets/rover_steering_diagram.dart';
import '../../widgets/rover_parameter_config_dialog.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../constants/ardupilot_root_params.dart';
import '../../utils/param_import_arming_helper.dart';
import 'rover_settings.dart';
import 'gps_settings.dart';
import '../../models/receiver_parameter_preset.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import 'analog_vtx_settings.dart';
import '../../utils/app_text.dart';

/// 参数应用前硬件/接线核对提示（快速设置机架套用、网络配置导入共用）
Widget _buildParamApplyHardwareWiringHint(
  BuildContext context, {
  Color? textColor,
}) {
  final localizations = AppLocalizations.of(context)!;
  return Text(
    localizations.paramApplyHardwareWiringHint,
    style: TextStyle(
      color: textColor ?? Theme.of(context).colorScheme.onSurfaceVariant,
      fontSize: 14,
      fontWeight: FontWeight.w600,
    ),
  );
}

/// 快速设置机架套用确认弹窗内容：舵机功能预览 + 硬件接线提示
Widget _buildFrameApplyConfirmContent(
  BuildContext context,
  String servoMapText,
  ColorScheme glass,
) {
  final localizations = AppLocalizations.of(context)!;
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        localizations.willSetServoFunctions(servoMapText),
        style: TextStyle(color: glass.onSurfaceVariant),
      ),
      const SizedBox(height: 16),
      _buildParamApplyHardwareWiringHint(context, textColor: glass.onSurfaceVariant),
    ],
  );
}

/// 快速设置状态数据（用于Selector优化性能）
class _QuickSettingsSelectorState {
  final Set<String> quickSettingsParamNames; // 只保存快速设置参数名集合，而不是所有参数值
  final bool isLoading;
  final bool isConnected;
  final bool isDtuCloudLink;
  final int mavType;
  final double parameterLoadProgress;

  /// 固件名/版本变化时需重建（ArduRover 等在 [TelemetryData.firmwareName]，不在 version 字段）
  final String? firmwareVersion;
  final String? firmwareName;

  _QuickSettingsSelectorState({
    required this.quickSettingsParamNames,
    required this.isLoading,
    required this.isConnected,
    required this.isDtuCloudLink,
    required this.mavType,
    required this.parameterLoadProgress,
    required this.firmwareVersion,
    required this.firmwareName,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! _QuickSettingsSelectorState) return false;
    return isLoading == other.isLoading &&
        isConnected == other.isConnected &&
        isDtuCloudLink == other.isDtuCloudLink &&
        mavType == other.mavType &&
        parameterLoadProgress == other.parameterLoadProgress &&
        firmwareVersion == other.firmwareVersion &&
        firmwareName == other.firmwareName &&
        setEquals(quickSettingsParamNames, other.quickSettingsParamNames);
  }

  @override
  int get hashCode => Object.hash(
        isLoading,
        isConnected,
        isDtuCloudLink,
        mavType,
        parameterLoadProgress,
        firmwareVersion,
        firmwareName,
        Object.hashAllUnordered(quickSettingsParamNames),
      );
}

/// 快速设置 Tab：0=机架，1=图传，2=接收机，3=GPS，其后为机型相关页。
const int kQuickSettingsVideoTransmissionTabIndex = 1;

/// ????Widget?????????????????????
class QuickSettings extends StatefulWidget {
  const QuickSettings({
    super.key,
    required this.setParameterSync,
    this.saveParametersToEeprom,
    this.isPanelActive = true,
    this.initialTabIndex = 0,
    this.initialAction,
  });

  final Future<bool> Function(String, double) setParameterSync;

  /// 可选：立即保存参数到飞控持久存储（供“保存到飞控存储”按钮调用，重启后不丢失）
  final Future<void> Function()? saveParametersToEeprom;

  /// IndexedStack 非当前 Tab 时为 false，跳过 build 与 Provider 订阅。
  final bool isPanelActive;

  /// 打开时选中的子 Tab（如从 OSD 页跳转图传设置）。
  final int initialTabIndex;

  /// 打开快速设置后需要触发的一次性动作。
  final String? initialAction;

  @override
  State<QuickSettings> createState() => _QuickSettingsState();
}

class _QuickSettingsState extends State<QuickSettings> {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  /// 方案 A：保存到 EEPROM 后等待再继续（确保飞控写完再写参/重启）
  static const _saveToEepromWaitAfter = Duration(milliseconds: 2500);

  int _cachedQuickSettingsParamCount = -1;
  Set<String> _cachedQuickSettingsParamNames = {};
  int _cachedSerialParamCount = -1;
  Set<String> _cachedSerialParamNames = {};
  ThemeData? _cachedFormTheme;
  Brightness? _cachedFormThemeBrightness;

  // Tab??
  late int _quickSettingsTabIndex;
  bool _initialActionHandled = false;

  @override
  void didUpdateWidget(covariant QuickSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTabIndex != oldWidget.initialTabIndex &&
        widget.initialTabIndex != _quickSettingsTabIndex) {
      setState(() {
        _quickSettingsTabIndex = widget.initialTabIndex;
      });
    }
    if (widget.initialAction != oldWidget.initialAction) {
      _initialActionHandled = false;
    }
  }

  // ?????????
  final Map<String, TextEditingController> _launchSettingsControllers = {};
  final Map<String, FocusNode> _launchSettingsFocusNodes = {};
  final Set<String> _launchSettingsFocusListenersAdded = {}; // 跟踪已添加监听器的参数
  // 待保存的固定翼参数（与垂起一致：编辑后仅入待保存，点“保存”才写飞控）
  final Map<String, double> _pendingLaunchParameters = {};
  bool _isSavingLaunchParameters = false;

  // ?????????
  final Map<String, TextEditingController> _vtolSettingsControllers = {};
  final Map<String, FocusNode> _vtolSettingsFocusNodes = {};
  final Set<String> _vtolSettingsFocusListenersAdded = {}; // 跟踪已添加监听器的参数
  bool _vtolSettingsUpdateScheduled = false; // 防止频繁更新
  // 待保存的垂起参数（与 PID 一致：编辑后仅入待保存，点“保存”才写飞控）
  final Map<String, double> _pendingVtolParameters = {};
  bool _isSavingVtolParameters = false;

  /// 刷新完成后递增，用于强制重建表单区块，使界面与飞控参数一致
  int _launchRefreshTick = 0;
  int _vtolRefreshTick = 0;

  /// 固定翼设置：按名刷新时的遮罩与进度（与 PID 设置一致）
  bool _launchNamedRefreshBusy = false;
  int _launchNamedRefreshTotal = 0;
  int _launchNamedRefreshReceived = 0;

  /// 垂起设置：按名刷新时的遮罩与进度
  bool _vtolNamedRefreshBusy = false;
  int _vtolNamedRefreshTotal = 0;
  int _vtolNamedRefreshReceived = 0;

  // 多轴设置
  final Map<String, TextEditingController> _copterSettingsControllers = {};
  final Map<String, FocusNode> _copterSettingsFocusNodes = {};
  final Set<String> _copterSettingsFocusListenersAdded = {};
  bool _copterSettingsUpdateScheduled = false;
  final Map<String, double> _pendingCopterParameters = {};
  bool _isSavingCopterParameters = false;

  // ??????????????????????????
  final Map<String, DateTime> _savingParameters = {}; // ??? -> ????
  static const Duration _parameterSaveIgnoreDuration =
      Duration(seconds: 2); // ???2??????????

  // ??????
  int? _selectedVideoPort;
  int? _selectedVtxControlPort;
  String? _selectedVideoType;
  bool _vtxParamsRequested = false;

  static const List<String> _vtxParamNames = [
    'VTX_ENABLE',
    'VTX_BAND',
    'VTX_CHANNEL',
    'VTX_FREQ',
    'VTX_POWER',
    'VTX_MAX_POWER',
  ];

  // ???????
  int? _selectedReceiverPort;
  String? _selectedReceiverType;
  int? _selectedTelemetryPort;

  final StorageService _storageService = StorageService();
  final ParamConfigUploadService _paramConfigUploadService =
      ParamConfigUploadService();

  // ????????????????
  Timer? _parameterUpdateTimer;
  Map<String, double>? _pendingParameterUpdates;
  static const Duration _parameterUpdateThrottle =
      Duration(milliseconds: 1000); // 快速设置1000ms更新一次（1秒1次）

  // ???????????????????UI???
  final Map<String, double> _localParameters = {};
  int? _localMavType;
  bool _wasLoadingParameters = false; // ????????

  // ????
  FlightControllerModel? _selectedFcModel;

  @override
  void initState() {
    super.initState();
    // 该页在部分宿主（如固件页单独复用）里没有注册表，取不到就跳过——
    // 与之前 dispose 里的 try/catch 行为一致，但不影响正常宿主里的注销。
    try {
      _aiContextRegistry = context.read<AiContextRegistryProvider>();
    } catch (_) {}
    _quickSettingsTabIndex = widget.initialTabIndex;
    final initStartTime = DateTime.now();
    debugPrint(
        '⏱️ [快速设置] initState开始: ${initStartTime.millisecondsSinceEpoch}');

    // 注册 AI 上下文 builder：AI 窗口内点击“参数验证”时按需获取本页（子页）的参数
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [快速设置] 注册 AiContextRegistryProvider 失败: $e');
      }
    });

    // 方案 C：进入快速设置时恢复参数接收回调，避免导入/清空后刷新无效
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<TelemetryProvider>().resumeParameterRefresh();
      } catch (_) {}
    });

    _loadVideoSettings();
    _loadReceiverSettings();
    _loadFlightControllerModel();

    // 预加载参数元数据（异步，不阻塞UI）
    // 使用triggerMetadataLoad避免阻塞，因为主入口已经触发加载
    ParameterMetadataService.instance.triggerMetadataLoad();

    final initEndTime = DateTime.now();
    final initDuration = initEndTime.difference(initStartTime);
    debugPrint('⏱️ [快速设置] initState完成，耗时: ${initDuration.inMilliseconds}ms');
  }

  /// ????????????????
  Future<void> _loadFlightControllerModel() async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (provider.isConnected) {
      _detectFlightControllerModel(provider);
    } else {
      // ???????????????????
      final savedModel = _storageService.getString('flight_controller_model');
      if (savedModel != null) {
        final model = FlightControllerModel.fromString(savedModel);
        if (model != null) {
          // ???????????????
          if (!mounted) return;
          setState(() {
            _selectedFcModel = model;
          });
          await _syncPortsForFcModel(model);
        } else {
          // ???????????????????????
          if (!mounted) return;
          setState(() {
            _selectedFcModel = FlightControllerModel.aetH743Basic;
          });
          await _syncPortsForFcModel(FlightControllerModel.aetH743Basic);
        }
      }
    }
  }

  /// ??????
  Future<void> _detectFlightControllerModel(TelemetryProvider provider) async {
    if (!provider.isConnected) return;

    FlightControllerModel? detectedModel;

    // ???????????????????
    final defaultModel = FlightControllerModel.aetH743Basic;

    // ???TelemetryData?????????????STATUSTEXT??????
    final detectedFcName = provider.telemetryData.flightControllerName;

    if (detectedFcName != null) {
      // ??????????FlightControllerModel
      detectedModel = FlightControllerModel.fromString(detectedFcName);
      if (detectedModel != null) {
        // ?????????????????????
        debugPrint(
            '✅ [快速设置] 从 STATUSTEXT 识别飞控型号: $detectedFcName -> ${detectedModel.name}');
        if (!mounted) return;
        setState(() {
          _selectedFcModel = detectedModel;
        });
        await _storageService.setString(
            'flight_controller_model', detectedModel.name);
        await _syncPortsForFcModel(detectedModel);
        return;
      } else {
        // ????????????????????????
        debugPrint(
            '⚠️ [快速设置] 无法映射型号「$detectedFcName」，使用默认: ${defaultModel.name}');
        if (!mounted) return;
        setState(() {
          _selectedFcModel = defaultModel;
        });
        await _storageService.setString(
            'flight_controller_model', defaultModel.name);
        await _syncPortsForFcModel(defaultModel);
        return;
      }
    }

    // ??STATUSTEXT?????????????????????
    final savedModel =
        _storageService.getString('detected_flight_controller_name');
    if (savedModel != null) {
      detectedModel = FlightControllerModel.fromString(savedModel);
      if (detectedModel != null) {
        debugPrint('✅ [快速设置] 使用已保存的检测名: $savedModel -> ${detectedModel.name}');
        if (!mounted) return;
        setState(() {
          _selectedFcModel = detectedModel;
        });
        await _storageService.setString(
            'flight_controller_model', detectedModel.name);
        await _syncPortsForFcModel(detectedModel);
        return;
      }
    }

    // ???????????????????
    detectedModel = defaultModel;
    debugPrint('ℹ️ [快速设置] 未收到飞控名称，使用默认型号: ${detectedModel.name}');

    if (!mounted) return;
    setState(() {
      _selectedFcModel = detectedModel;
    });

    // ??????
    await _storageService.setString(
        'flight_controller_model', detectedModel.name);
    await _syncPortsForFcModel(detectedModel);
  }

  // ??????
  bool _isWaitingForReboot = false;
  Timer? _rebootMonitorTimer;

  /// 根参数重启后待自动导入的剩余参数（下载网络配置/参数导入场景）
  Map<String, double>? _pendingParamsAfterReboot;

  @override
  void dispose() {
    // 注销 AI 上下文（避免离开页面后仍使用旧上下文）
    try {
      _aiContextRegistry?.unregister(this);
    } catch (_) {
      // ignore: provider可能不在树上（极端场景），不影响销毁
    }

    // ?????
    for (final controller in _launchSettingsControllers.values) {
      controller.dispose();
    }
    _launchSettingsControllers.clear();
    for (final focusNode in _launchSettingsFocusNodes.values) {
      focusNode.dispose();
    }
    _launchSettingsFocusNodes.clear();
    _launchSettingsFocusListenersAdded.clear();
    for (final controller in _vtolSettingsControllers.values) {
      controller.dispose();
    }
    _vtolSettingsControllers.clear();
    for (final focusNode in _vtolSettingsFocusNodes.values) {
      focusNode.dispose();
    }
    _vtolSettingsFocusNodes.clear();
    _vtolSettingsFocusListenersAdded.clear();
    for (final controller in _copterSettingsControllers.values) {
      controller.dispose();
    }
    _copterSettingsControllers.clear();
    for (final focusNode in _copterSettingsFocusNodes.values) {
      focusNode.dispose();
    }
    _copterSettingsFocusNodes.clear();
    _copterSettingsFocusListenersAdded.clear();
    _rebootMonitorTimer?.cancel();
    _parameterUpdateTimer?.cancel();
    super.dispose();
  }

  ScreenContext? _buildAiScreenContext() {
    // 仅对“快速设置-固定翼设置/垂起设置”提供参数上下文（其余子页暂不支持）
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final telemetry = provider.telemetryData;

    // 合并 provider 参数和本地参数（与 build() 逻辑保持一致）
    final merged = <String, dynamic>{};
    merged.addAll(parameters.map((k, v) => MapEntry(k.toString(), v)));
    merged.addAll(_localParameters);

    final vehicleType = VehicleTypeDetector.detectVehicleType(
      merged,
      telemetry.mavType,
      firmwareVersion: telemetry.firmwareVersion,
      firmwareName: telemetry.firmwareName,
    );
    const int mavTypeFixedWing = 1;
    final bool isFixedWing = vehicleType == VehicleType.plane ||
        telemetry.mavType == mavTypeFixedWing;
    final qEnable = (merged['Q_ENABLE'] as num?)?.toInt() ?? 0;
    final bool hasVtol =
        vehicleType == VehicleType.vtol || (isFixedWing && qEnable == 1);

    // tab 索引映射：固定 0/1/2/3(GPS)；后续按条件追加
    final int launchTabIndex = isFixedWing ? 4 : -1;
    final int vtolTabIndex = hasVtol ? (isFixedWing ? 5 : 4) : -1;

    final extraInfo = <String, dynamic>{
      'firmwareDisplay': telemetry.firmwareDisplay,
      'firmwareName': telemetry.firmwareName,
      'firmwareVersion': telemetry.firmwareVersion,
      'autopilotType': telemetry.autopilotType,
      'mavType': telemetry.mavType,
      'vehicleType': VehicleTypeDetector.getVehicleTypeNameEn(vehicleType),
      'vehicleTypeZh': VehicleTypeDetector.getVehicleTypeName(vehicleType),
      'FRAME_CLASS': merged['FRAME_CLASS'],
      'FRAME_TYPE': merged['FRAME_TYPE'],
      'Q_ENABLE': merged['Q_ENABLE'],
      'Q_FRAME_CLASS': merged['Q_FRAME_CLASS'],
      'Q_FRAME_TYPE': merged['Q_FRAME_TYPE'],
      'selectedFcModel': _selectedFcModel?.name,
    };

    // 预设机架类型/翼展（如果可推断）
    try {
      final (frameType, wingspan) = _inferFrameTypeAndWingspan(merged);
      if (frameType != null) {
        extraInfo['presetFrameType'] = frameType.name;
      }
      extraInfo['presetWingspanCategory'] = wingspan.name;
    } catch (_) {
      // ignore
    }

    if (_quickSettingsTabIndex == launchTabIndex) {
      // 只发送“固定翼设置”界面实际展示的参数，避免把内部预设/兼容参数（如 LAUNCH_*、多旋翼兼容项）一并发出去导致“对不上界面”
      final relatedAll =
          _collectParamsFromControllers(_launchSettingsControllers);
      const fixedWingShownParamNames = <String>{
        // 抛飞
        'TKOFF_ALT',
        'TKOFF_DIST',
        'TKOFF_LVL_ALT',
        'TKOFF_LVL_PITCH',
        'TKOFF_THR_MAX',
        'TKOFF_THR_MINACC',
        // RTL
        'RTL_ALTITUDE',
        'RTL_RADIUS',
        'RTL_AUTOLAND',
        // 降落/进近（固定翼）
        'TECS_LAND_ARSPD',
        'TECS_LAND_THR',
        'LAND_PF_ARSPD',
        // 导航
        'WP_LOITER_RAD',
        'NAVL1_PERIOD',
        // 角度限制
        'PTCH_LIM_MAX_DEG',
        'PTCH_LIM_MIN_DEG',
        'ROLL_LIMIT_DEG',
        'STALL_PREVENTION',
        'AIRSPEED_STALL',
      };
      final related = <String, double>{};
      for (final e in relatedAll.entries) {
        if (fixedWingShownParamNames.contains(e.key)) {
          related[e.key] = e.value;
        }
      }
      if (related.isEmpty) return null;
      return ScreenContext(
        type: ScreenType.flightControlQuickSettings,
        name: AppText.ui('快速设置-固定翼设置'),
        description: AppText.ui('固定翼抛飞/返航/降落/导航等参数的快速设置页（来源于当前输入框值）'),
        relatedParameters: related,
        extraInfo: extraInfo,
      );
    }

    if (_quickSettingsTabIndex == vtolTabIndex) {
      final related = _collectParamsFromControllers(_vtolSettingsControllers);
      if (related.isEmpty) return null;

      // Q_ANGLE_MAX：UI显示为度数；真实参数通常为“度数×100”
      // 这里在 extraInfo 里同时提供两种表示，避免 AI 误判。
      final qAngleDisplay = related['Q_ANGLE_MAX'];
      if (qAngleDisplay != null) {
        extraInfo['Q_ANGLE_MAX_display_deg'] = qAngleDisplay;
        extraInfo['Q_ANGLE_MAX_raw'] = qAngleDisplay * 100.0;
        extraInfo['Q_ANGLE_MAX_raw_unit'] = '0.01deg';
      }

      return ScreenContext(
        type: ScreenType.flightControlQuickSettings,
        name: AppText.ui('快速设置-垂起设置'),
        description: AppText.ui('垂起（VTOL/QuadPlane）相关参数的快速设置页（来源于当前输入框值）'),
        relatedParameters: related,
        extraInfo: extraInfo,
      );
    }

    return null;
  }

  Map<String, double> _collectParamsFromControllers(
      Map<String, TextEditingController> controllers) {
    final result = <String, double>{};
    for (final entry in controllers.entries) {
      final key = entry.key;
      final text = entry.value.text.trim();
      if (text.isEmpty) continue;
      final value = double.tryParse(text);
      if (value == null) continue;
      result[key] = value;
    }
    return result;
  }

  /// 更新设置输入焦点全局标志（供 TelemetryProvider 在输入有焦点时节流，避免 Android ANR）
  void _updateSettingsInputFocusScope() {
    final anyFocus = _launchSettingsFocusNodes.values.any((n) => n.hasFocus) ||
        _vtolSettingsFocusNodes.values.any((n) => n.hasFocus) ||
        _copterSettingsFocusNodes.values.any((n) => n.hasFocus);
    SettingsInputFocusScope.hasFocus.value = anyFocus;
  }

  /// ????????????????
  bool _isQuickSettingsRelatedParameter(String paramName) {
    // ??????????
    final quickSettingsPrefixes = [
      'SERIAL', 'FRAME_', 'Q_', 'TKOFF_', 'VTOL_', 'VTX_',
      'RC_PROTOCOLS',
      'RC_PROTOCOL',
      'OSD',
      'GPS', 'CAN_', 'COMPASS_',
      // ?????????
      'RTL_', 'LAND_', 'NAV_', 'NAVL1_', 'LAUNCH_',
    ];
    return quickSettingsPrefixes.any((prefix) => paramName.startsWith(prefix));
  }

  void _ensureQuickSettingsParamNames(Map<String, dynamic> parameters) {
    if (parameters.length == _cachedQuickSettingsParamCount &&
        _cachedQuickSettingsParamNames.isNotEmpty) {
      return;
    }
    _cachedQuickSettingsParamCount = parameters.length;
    final names = <String>{};
    for (final paramName in parameters.keys) {
      if (_isQuickSettingsRelatedParameter(paramName)) {
        names.add(paramName);
      }
    }
    _cachedQuickSettingsParamNames = names;
  }

  Set<String> _ensureSerialParamNames(Map<String, dynamic> parameters) {
    if (parameters.length == _cachedSerialParamCount &&
        _cachedSerialParamNames.isNotEmpty) {
      return _cachedSerialParamNames;
    }
    _cachedSerialParamCount = parameters.length;
    final names = <String>{};
    for (final paramName in parameters.keys) {
      if (paramName.startsWith('SERIAL') ||
          paramName.startsWith('RC_PROTOCOL')) {
        names.add(paramName);
      }
    }
    _cachedSerialParamNames = names;
    return names;
  }

  _QuickSettingsSelectorState _buildQuickSettingsSelectorState(
    TelemetryProvider provider,
  ) {
    _ensureQuickSettingsParamNames(provider.parameters);
    return _QuickSettingsSelectorState(
      quickSettingsParamNames: _cachedQuickSettingsParamNames,
      isLoading: provider.isFcParamsLoadingForUi,
      isDtuCloudLink: provider.isDtuCloudLink,
      isConnected: provider.isConnected,
      mavType: provider.telemetryData.mavType,
      parameterLoadProgress: provider.isLoadingParameters
          ? provider.parameterLoadProgress
          : provider.fcScreenParamLoadProgress,
      firmwareVersion: provider.telemetryData.firmwareVersion,
      firmwareName: provider.telemetryData.firmwareName,
    );
  }

  ThemeData _formTheme(BuildContext context) {
    final baseTheme = Theme.of(context);
    final brightness = baseTheme.brightness;
    if (_cachedFormTheme != null && _cachedFormThemeBrightness == brightness) {
      return _cachedFormTheme!;
    }
    final glass = baseTheme.colorScheme;
    final isDark = brightness == Brightness.dark;
    _cachedFormThemeBrightness = brightness;
    _cachedFormTheme = baseTheme.copyWith(
      iconTheme: baseTheme.iconTheme.copyWith(color: glass.onSurface),
      textTheme: baseTheme.textTheme.apply(
        bodyColor: glass.onSurface,
        displayColor: glass.onSurface,
      ),
      dialogTheme: baseTheme.dialogTheme.copyWith(
        backgroundColor: isDark ? glass.surfaceContainerHighest : Colors.white,
        titleTextStyle: TextStyle(
          color: glass.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        contentTextStyle: TextStyle(color: glass.onSurfaceVariant),
      ),
      inputDecorationTheme: baseTheme.inputDecorationTheme.copyWith(
        labelStyle: TextStyle(color: glass.onSurfaceVariant),
        hintStyle: TextStyle(color: glass.onSurfaceVariant),
        filled: true,
        fillColor: glass.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide:
              BorderSide(color: glass.outlineVariant.withValues(alpha: 0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide:
              BorderSide(color: glass.outlineVariant.withValues(alpha: 0.3)),
        ),
      ),
    );
    return _cachedFormTheme!;
  }

  /// ??????????????
  void _throttledUpdateParameters(Map<String, double> newParameters) {
    _pendingParameterUpdates = newParameters;

    // ????????
    _parameterUpdateTimer?.cancel();

    // ????????????
    _parameterUpdateTimer = Timer(_parameterUpdateThrottle, () {
      if (mounted && _pendingParameterUpdates != null) {
        final updates = _pendingParameterUpdates!;
        _pendingParameterUpdates = null;

        // ?????????????
        bool hasQuickSettingsChanges = false;
        final now = DateTime.now();

        // ?????????
        _savingParameters.removeWhere((paramName, saveTime) {
          return now.difference(saveTime) > _parameterSaveIgnoreDuration;
        });

        for (final entry in updates.entries) {
          final paramName = entry.key;
          final paramValue = entry.value;

          // ???????????
          if (!_isQuickSettingsRelatedParameter(paramName)) {
            continue;
          }

          // ????????????2??????provider???
          if (_savingParameters.containsKey(paramName)) {
            final saveTime = _savingParameters[paramName]!;
            if (now.difference(saveTime) <= _parameterSaveIgnoreDuration) {
              continue;
            } else {
              _savingParameters.remove(paramName);
            }
          }

          // ????????
          if (!_localParameters.containsKey(paramName) ||
              (_localParameters[paramName]! - paramValue).abs() > 0.0001) {
            hasQuickSettingsChanges = true;
            _localParameters[paramName] = paramValue;
          }
        }

        // ??????????????UI
        if (hasQuickSettingsChanges) {
          setState(() {
            // ????????????????
          });
        }
      }
    });
  }

  FlightControllerModel _resolvedFcModelForPorts() {
    return _selectedFcModel ??
        FlightControllerModel.fromString(
            _storageService.getString('flight_controller_model')) ??
        FlightControllerModel.aetH743Basic;
  }

  int _defaultVideoPortForFc(FlightControllerModel model) =>
      FcQuickSettingsPorts.forModel(model).videoPort;

  int _defaultReceiverPortForFc(FlightControllerModel model) =>
      FcQuickSettingsPorts.forModel(model).receiverPort;

  int _loadPortForFc(String perModelKey, String legacyKey, int defaultPort) {
    final perModel = _storageService.getInt(perModelKey, -1);
    if (perModel > 0) return perModel;
    final legacy = _storageService.getInt(legacyKey, -1);
    if (legacy > 0) return legacy;
    return defaultPort;
  }

  Future<void> _syncPortsForFcModel(FlightControllerModel model) async {
    final ports = FcQuickSettingsPorts.forModel(model);
    _selectedVideoPort = _loadPortForFc(
      FcQuickSettingsPorts.videoPortKey(model),
      'video_transmitter_port',
      ports.videoPort,
    );
    _selectedVtxControlPort = _loadPortForFc(
      FcQuickSettingsPorts.vtxControlPortKey(model),
      'vtx_control_port',
      ports.videoPort,
    );
    _selectedReceiverPort = _loadPortForFc(
      FcQuickSettingsPorts.receiverPortKey(model),
      'receiver_port',
      ports.receiverPort,
    );
    if (context.mounted) setState(() {});
  }

  /// ??????
  Future<void> _loadVideoSettings() async {
    final screenContext = context;
    await _storageService.init();
    if (!screenContext.mounted) return;
    final fcModel = _resolvedFcModelForPorts();
    _selectedVideoPort = _loadPortForFc(
      FcQuickSettingsPorts.videoPortKey(fcModel),
      'video_transmitter_port',
      _defaultVideoPortForFc(fcModel),
    );
    _selectedVtxControlPort = _loadPortForFc(
      FcQuickSettingsPorts.vtxControlPortKey(fcModel),
      'vtx_control_port',
      _defaultVideoPortForFc(fcModel),
    );
    final localizations = AppLocalizations.of(screenContext)!;
    _selectedVideoType = _storageService.getString('video_transmitter_type') ??
        localizations.djiO3O4;

    // 如果已连接飞控，尝试根据参数自动判断图传类型（含“模拟图传”OSD_TYPE=1）
    final provider =
        Provider.of<TelemetryProvider>(screenContext, listen: false);
    if (provider.isConnected && provider.parameters.isNotEmpty) {
      final detectedType = _detectVideoTypeFromParameters(provider.parameters);
      if (detectedType != null) {
        _selectedVideoType = detectedType;
      }
    }

    if (screenContext.mounted) {
      setState(() {});
    }
  }

  /// ??????????????
  String? _detectVideoTypeFromParameters(Map<String, dynamic> parameters) {
    // 模拟图传（MAX7456/AT7456）：不依赖 SERIALx_PROTOCOL=42，优先通过 OSD_TYPE 判断
    final osdTypeGlobal = parameters['OSD_TYPE']?.toDouble();
    if (osdTypeGlobal == 1.0) {
      return AppLocalizations.of(context)!.analogVideoTransmitter;
    }

    // ??????????1-8?
    for (int port = 1; port <= 8; port++) {
      final baudRate = parameters['SERIAL${port}_BAUDRTE']?.toDouble() ??
          parameters['SERIAL${port}_BAUD']?.toDouble();
      final protocol = parameters['SERIAL${port}_PROTOCOL']?.toDouble();
      final options = parameters['SERIAL${port}_OPTIONS']?.toDouble();

      // ??????????????PROTOCOL=42, BAUDRTE/BAUD=115, OPTIONS=0?
      if (protocol == 42.0 && baudRate == 115.0 && options == 0.0) {
        // ??OSD???????????
        final osdType = parameters['OSD_TYPE']?.toDouble();
        final mspOption = _mspOptionFromParameters(parameters);
        final osd1TxtRes = parameters['OSD1_TXT_RES']?.toDouble();
        final osdOption = parameters['OSD_OPTION']?.toDouble();

        // ??O3\O4??????OSD_TYPE=5, MSP_OPTION=4, OSD1_TXT_RES=1, OSD_OPTION=32
        if (osdType == 5.0 &&
            mspOption == 4.0 &&
            osd1TxtRes == 1.0 &&
            osdOption == 32.0) {
          _selectedVideoPort = port;
          try {
            final savedType =
                _storageService.getString('video_transmitter_type');
            final localizations = AppLocalizations.of(context)!;
            if (savedType == localizations.snailVideoTransmitter) {
              return localizations.snailVideoTransmitter;
            }
          } catch (e) {
            debugPrint('?? [????] ?????????: $e');
          }
          final localizations = AppLocalizations.of(context)!;
          return localizations.djiO3O4;
        }

        // OpenIpc?OSD_TYPE=5, MSP_OPTION=4, OSD1_TXT_RES=1???OSD_OPTION?OSD_OPTION!=32?
        if (osdType == 5.0 &&
            mspOption == 4.0 &&
            osd1TxtRes == 1.0 &&
            (osdOption == null || osdOption != 32.0)) {
          _selectedVideoPort = port;
          return 'OpenIpc';
        }

        // Vista????OSD_TYPE=3, MSP_OPTION=4, OSD1_TXT_RES=1???OSD_OPTION?OSD_OPTION!=32?
        if (osdType == 3.0 && mspOption == 4.0 && osd1TxtRes == 1.0) {
          _selectedVideoPort = port;
          final localizations = AppLocalizations.of(context)!;
          return localizations.vistaSkyEnd;
        }
      }
    }

    return null;
  }

  /// ????????????????????????
  Future<void> _saveVideoPort(int port) async {
    final model = _resolvedFcModelForPorts();
    await _storageService.setInt(
        FcQuickSettingsPorts.videoPortKey(model), port);
    await _storageService.setInt('video_transmitter_port', port);
  }

  Future<void> _saveVtxControlPort(int port) async {
    final model = _resolvedFcModelForPorts();
    await _storageService.setInt(
        FcQuickSettingsPorts.vtxControlPortKey(model), port);
    await _storageService.setInt('vtx_control_port', port);
  }

  void _requestVtxParametersIfNeeded() {
    if (_vtxParamsRequested) return;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (!provider.isConnected) return;
    _vtxParamsRequested = true;
    provider.requestParametersByNames(_vtxParamNames);
  }

  Future<void> _applySmartAudioSerialPort(int port) async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (!provider.isConnected) return;

    final parameters = provider.parameters;
    final hasBaud = parameters.containsKey('SERIAL${port}_BAUD');
    final hasBaudrte = parameters.containsKey('SERIAL${port}_BAUDRTE');
    if (hasBaud) {
      await widget.setParameterSync('SERIAL${port}_BAUD', 115.0);
    }
    if (hasBaudrte) {
      await widget.setParameterSync('SERIAL${port}_BAUDRTE', 115.0);
    }
    if (!hasBaud && !hasBaudrte) {
      await widget.setParameterSync('SERIAL${port}_BAUDRTE', 115.0);
    }
    await widget.setParameterSync('SERIAL${port}_OPTIONS', 0.0);
    await widget.setParameterSync('SERIAL${port}_PROTOCOL', 37.0);
    await _saveVtxControlPort(port);
  }

  /// ????????????????????????
  Future<void> _saveVideoType(String type) async {
    await _storageService.setString('video_transmitter_type', type);
  }

  String _videoTypeDisplayName(String type) {
    if (type == 'OpenIpc') {
      return AppLocalizations.of(context)!.quickSettingsOpenIpcVideoTransmitter;
    }
    return type;
  }

  String _receiverTypeDisplayName(String type) {
    if (type == 'SBUS')
      return AppLocalizations.of(context)!.quickSettingsSbusReceiver;
    if (type == 'ELRS')
      return AppLocalizations.of(context)!.quickSettingsElrsReceiver;
    if (type == 'MLRS')
      return AppLocalizations.of(context)!.quickSettingsMlrsReceiver;
    return type;
  }

  /// ??????????
  Future<void> _showVideoTransmitterConfirmDialog(
      BuildContext context, String type) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF2C2C2C)
            : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Row(
          children: [
            Icon(Icons.info_outline,
                color: Theme.of(context).colorScheme.onSurface, size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!
                    .confirmSetVideoTransmissionParameters,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 18),
              ),
            ),
          ],
        ),
        content: Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            final isAnalog = type == localizations.analogVideoTransmitter;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  localizations
                      .videoTransmissionType(_videoTypeDisplayName(type)),
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 14),
                ),
                if (!isAnalog) ...[
                  const SizedBox(height: 8),
                  Text(
                    localizations.portNumber(_selectedVideoPort ?? 1),
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 14),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  localizations.confirmApplySettings,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(
                  localizations.cancel,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                );
              },
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.confirm,
                    style: const TextStyle(color: AgcStatus.info));
              },
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      if (!mounted) return;
      setState(() {
        _selectedVideoType = type;
      });
      await _saveVideoType(type);
      final localizations = AppLocalizations.of(context)!;
      final isAnalog = type == localizations.analogVideoTransmitter;
      if (isAnalog) {
        final vtxPort = _selectedVtxControlPort ??
            _defaultVideoPortForFc(_resolvedFcModelForPorts());
        await _applyVideoTransmitterSettings(type, vtxPort);
      } else if (_selectedVideoPort != null && _selectedVideoPort! > 0) {
        await _saveVideoPort(_selectedVideoPort!);
        await _applyVideoTransmitterSettings(type, _selectedVideoPort!);
      }
    }
  }

  /// ???????????
  Future<void> _showReceiverConfirmDialog(
      BuildContext context, String type) async {
    final loc = AppLocalizations.of(context)!;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final receiverPort = _selectedReceiverPort ?? 1;
    final otherRcinPorts = ReceiverParameterPreset.findOtherRcinPorts(
      provider.parameters.map((k, v) => MapEntry(k.toString(), v)),
      receiverPort,
    );
    String? clearRcinHint;
    if (otherRcinPorts.isNotEmpty) {
      clearRcinHint =
          '${AppText.ui('检测到其他 RCIN 端口已激活：')}${otherRcinPorts.map((p) => "RCIN$p").join("、")}${AppText.ui('，建议清理以避免冲突')}';
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF2C2C2C)
            : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Row(
          children: [
            Icon(Icons.info_outline,
                color: Theme.of(context).colorScheme.onSurface, size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.confirmSetReceiverParameters,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 18),
              ),
            ),
          ],
        ),
        content: Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  localizations
                      .receiverTypeLabel(_receiverTypeDisplayName(type)),
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 14),
                ),
                const SizedBox(height: 8),
                Text(
                  localizations.receiverPortLabel(_selectedReceiverPort ?? 1),
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 14),
                ),
                if (_selectedTelemetryPort != null &&
                    _selectedTelemetryPort! > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    localizations.telemetryPortLabel(_selectedTelemetryPort!),
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 14),
                  ),
                ],
                if (clearRcinHint != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    clearRcinHint,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  localizations.confirmApplySettings,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(
                  localizations.cancel,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                );
              },
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.confirm,
                    style: const TextStyle(color: AgcStatus.info));
              },
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      if (!mounted) return;
      setState(() {
        _selectedReceiverType = type;
      });
      // ????????????????????
      await _saveReceiverType(type);
      if (_selectedReceiverPort != null && _selectedReceiverPort! > 0) {
        await _saveReceiverPort(_selectedReceiverPort!);
      }
      if (_selectedTelemetryPort != null && _selectedTelemetryPort! > 0) {
        await _saveTelemetryPort(_selectedTelemetryPort);
      }
      // ??????????????????????????
      if (_selectedReceiverPort != null && _selectedReceiverPort! > 0) {
        await _applyReceiverSettings(
            type, _selectedReceiverPort!, _selectedTelemetryPort);
      }
    }
  }

  double? _mspOptionFromParameters(Map<String, dynamic> parameters) {
    return parameters['MSP_OPTION']?.toDouble() ??
        parameters['MSP_OPTIONS']?.toDouble();
  }

  Future<void> _setMspOptionParameter(
    Map<String, double> parameters,
    double value,
  ) async {
    if (parameters.containsKey('MSP_OPTION')) {
      await widget.setParameterSync('MSP_OPTION', value);
    } else if (parameters.containsKey('MSP_OPTIONS')) {
      await widget.setParameterSync('MSP_OPTIONS', value);
    } else {
      await widget.setParameterSync('MSP_OPTION', value);
    }
  }

  /// ??????
  Future<void> _applyVideoTransmitterSettings(
      String videoType, int port) async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);

    if (!provider.isConnected) {
      debugPrint('?? [????] ?????????????');
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showWarning(
            context, localizations.notConnectedCannotSetVideoTransmission,
            duration: const Duration(seconds: 2));
      }
      return;
    }

    debugPrint('?? [????] ????????: ??=$videoType, ??=$port');

    // 模拟图传（MAX7456/AT7456）：只需要设置 OSD 后端，不需要/不应该改 SERIALx_* (MSP DisplayPort)
    final screenContext = context;
    final localizations = AppLocalizations.of(screenContext)!;
    if (videoType == localizations.analogVideoTransmitter) {
      await widget.setParameterSync('OSD_TYPE', 1.0); // MAX7456
      await widget.setParameterSync('OSD1_ENABLE', 1.0); // 确保开启 OSD1
      await widget.setParameterSync('OSD1_TXT_RES', 0.0); // SD/非HD布局

      final vtxEnable = provider.parameters['VTX_ENABLE']?.toDouble() ?? 0.0;
      if (vtxEnable >= 1 && port > 0) {
        await _applySmartAudioSerialPort(port);
      }

      if (screenContext.mounted) {
        final displayVideoType = _videoTypeDisplayName(videoType);
        CustomAlert.showSuccess(
            screenContext,
            localizations
                .quickSettingsVideoTransmissionParamsSet(displayVideoType),
            duration: const Duration(seconds: 2));
        setState(() {});
      }
      return;
    }

    // ???????????BAUD?BAUDRTE???????
    // ????????BAUD????????BAUDRTE???????
    final parameters = provider.parameters;
    final hasBaud = parameters.containsKey('SERIAL${port}_BAUD');
    final hasBaudrte = parameters.containsKey('SERIAL${port}_BAUDRTE');

    if (hasBaud) {
      await widget.setParameterSync('SERIAL${port}_BAUD', 115.0);
      debugPrint('? [????] SERIAL${port}_BAUD = 115');
    }
    if (hasBaudrte) {
      await widget.setParameterSync('SERIAL${port}_BAUDRTE', 115.0);
      debugPrint('? [????] SERIAL${port}_BAUDRTE = 115');
    }
    // ???????????????BAUDRTE???????
    if (!hasBaud && !hasBaudrte) {
      await widget.setParameterSync('SERIAL${port}_BAUDRTE', 115.0);
      debugPrint('? [????] SERIAL${port}_BAUDRTE = 115 (????BAUDRTE)');
    }

    await widget.setParameterSync('SERIAL${port}_OPTIONS', 0.0);
    await widget.setParameterSync('SERIAL${port}_PROTOCOL', 42.0);

    if (videoType == localizations.djiO3O4 ||
        videoType == localizations.snailVideoTransmitter) {
      await widget.setParameterSync('OSD_TYPE', 5.0);
      await _setMspOptionParameter(provider.parameters, 4.0);
      await widget.setParameterSync('OSD1_TXT_RES', 1.0);
      await widget.setParameterSync('OSD_OPTION', 32.0);
    } else if (videoType == 'OpenIpc') {
      await widget.setParameterSync('OSD_TYPE', 5.0);
      await _setMspOptionParameter(provider.parameters, 4.0);
      await widget.setParameterSync('OSD1_TXT_RES', 1.0);
    } else if (videoType == localizations.vistaSkyEnd) {
      await widget.setParameterSync('OSD_TYPE', 3.0);
      await _setMspOptionParameter(provider.parameters, 4.0);
      await widget.setParameterSync('OSD1_TXT_RES', 1.0);
    }

    if (screenContext.mounted) {
      final displayVideoType = _videoTypeDisplayName(videoType);
      CustomAlert.showSuccess(screenContext,
          localizations.videoTransmissionParametersSet(displayVideoType, port),
          duration: const Duration(seconds: 2));
      setState(() {});
    }
  }

  /// ???????
  Future<void> _loadReceiverSettings() async {
    await _storageService.init();
    final fcModel = _resolvedFcModelForPorts();
    _selectedReceiverPort = _loadPortForFc(
      FcQuickSettingsPorts.receiverPortKey(fcModel),
      'receiver_port',
      _defaultReceiverPortForFc(fcModel),
    );
    _selectedReceiverType =
        _storageService.getString('receiver_type') ?? 'SBUS';
    final savedTelemetryPort = _storageService.getInt('telemetry_port', 0);
    _selectedTelemetryPort = savedTelemetryPort > 0 ? savedTelemetryPort : null;

    if (context.mounted) {
      setState(() {});
    }
  }

  /// ???????????????
  String? _detectReceiverTypeFromParameters(Map<String, dynamic> parameters) {
    final rcProtocol = parameters['RC_PROTOCOLS']?.toDouble() ??
        parameters['RC_PROTOCOL']?.toDouble();

    if (rcProtocol != 9.0) {
      return null;
    }

    for (int port = 1; port <= 8; port++) {
      final baudRate = parameters['SERIAL${port}_BAUDRTE']?.toDouble() ??
          parameters['SERIAL${port}_BAUD']?.toDouble();
      final protocol = parameters['SERIAL${port}_PROTOCOL']?.toDouble();
      final options = parameters['SERIAL${port}_OPTIONS']?.toDouble();

      if (protocol == 23.0 && options == 0.0) {
        if (baudRate == 57.0) {
          _selectedReceiverPort = port;
          return 'SBUS';
        } else if (baudRate == 115.0) {
          _selectedReceiverPort = port;
          return 'ELRS';
        }
      }
    }

    return null;
  }

  /// ?????????????????????????
  Future<void> _saveReceiverPort(int port) async {
    final model = _resolvedFcModelForPorts();
    await _storageService.setInt(
        FcQuickSettingsPorts.receiverPortKey(model), port);
    await _storageService.setInt('receiver_port', port);
  }

  /// ????????????????????????
  Future<void> _saveTelemetryPort(int? port) async {
    if (port == null || port <= 0) {
      await _storageService.setInt('telemetry_port', 0);
    } else {
      await _storageService.setInt('telemetry_port', port);
    }
  }

  /// Apply数传Port设置（MLRS 时默认 57600，否则 115200；SERIALx_PROTOCOL=2）
  Future<void> _applyTelemetryPortSettings(int port) async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);

    if (!provider.isConnected) {
      debugPrint('⚠️ [数传Port设置] 未连接到飞控，无法设置参数');
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showWarning(
            context, localizations.notConnectedCannotSetTelemetryPort,
            duration: const Duration(seconds: 2));
      }
      return;
    }

    // MLRS 数传默认 57600(57)，其他 115200(115)
    final telemetryBaud = (_selectedReceiverType == 'MLRS') ? 57.0 : 115.0;
    // 设置串口参数：优先 BAUDRTE，旧版用 BAUD
    final parameters = provider.parameters;
    final hasBaud = parameters.containsKey('SERIAL${port}_BAUD');
    final hasBaudrte = parameters.containsKey('SERIAL${port}_BAUDRTE');

    if (hasBaud) {
      await widget.setParameterSync('SERIAL${port}_BAUD', telemetryBaud);
      debugPrint('✅ [数传Port设置] SERIAL${port}_BAUD = $telemetryBaud');
    }
    if (hasBaudrte) {
      await widget.setParameterSync('SERIAL${port}_BAUDRTE', telemetryBaud);
      debugPrint('✅ [数传Port设置] SERIAL${port}_BAUDRTE = $telemetryBaud');
    }
    // 如果两个参数都不存在，默认设置 BAUDRTE（新版本标准）
    if (!hasBaud && !hasBaudrte) {
      await widget.setParameterSync('SERIAL${port}_BAUDRTE', telemetryBaud);
      debugPrint(
          '✅ [数传Port设置] SERIAL${port}_BAUDRTE = $telemetryBaud (默认使用BAUDRTE)');
    }

    await widget.setParameterSync('SERIAL${port}_PROTOCOL', 2.0);

    final screenContext = context;
    if (screenContext.mounted) {
      final localizations = AppLocalizations.of(screenContext)!;
      CustomAlert.showSuccess(
          screenContext, localizations.telemetryPortParametersSet(port),
          duration: const Duration(seconds: 2));
      setState(() {});
    }
  }

  /// ?????????????????????????
  Future<void> _saveReceiverType(String type) async {
    await _storageService.setString('receiver_type', type);
  }

  /// ??RSSI??
  Future<void> _applyRssiSettings(String receiverType) async {
    final screenContext = context;
    try {
      debugPrint('?? [RSSI??] ????RSSI??: ?????=$receiverType');

      if (receiverType == 'ELRS') {
        // ELRS????RSSI_TYPE=3, RSSI_CHANNEL=15, RC15_MIN=1000, RC15_MAX=2000
        await widget.setParameterSync('RSSI_TYPE', 3.0);
        debugPrint('? [RSSI??] RSSI_TYPE = 3 (ELRS??PWM??)');

        await widget.setParameterSync('RSSI_CHANNEL', 15.0);
        debugPrint('? [RSSI??] RSSI_CHANNEL = 15 (ELRS??CH15??)');

        await widget.setParameterSync('RC15_MIN', 1000.0);
        debugPrint('? [RSSI??] RC15_MIN = 1000');

        await widget.setParameterSync('RC15_MAX', 2000.0);
        debugPrint('? [RSSI??] RC15_MAX = 2000');
      } else if (receiverType == AppLocalizations.of(context)!.siyiReceiver) {
        // ??????RSSI_TYPE=2, RSSI_CHANNEL=16, RC16_MIN=1000, RC16_MAX=2000
        await widget.setParameterSync('RSSI_TYPE', 2.0);
        debugPrint('? [RSSI??] RSSI_TYPE = 2 (????RC??)');

        await widget.setParameterSync('RSSI_CHANNEL', 16.0);
        debugPrint('? [RSSI??] RSSI_CHANNEL = 16 (????CH16??)');

        await widget.setParameterSync('RC16_MIN', 1000.0);
        debugPrint('? [RSSI??] RC16_MIN = 1000');

        await widget.setParameterSync('RC16_MAX', 2000.0);
        debugPrint('? [RSSI??] RC16_MAX = 2000');
      } else if (receiverType == 'MLRS') {
        // MLRS????RSSI_TYPE=2, RSSI_CHANNEL=16, RC16_MIN=1000, RC16_MAX=2000
        await widget.setParameterSync('RSSI_TYPE', 2.0);
        debugPrint('? [RSSI??] RSSI_TYPE = 2 (MLRS??RC??)');

        await widget.setParameterSync('RSSI_CHANNEL', 16.0);
        debugPrint('? [RSSI??] RSSI_CHANNEL = 16 (MLRS??CH16??)');

        await widget.setParameterSync('RC16_MIN', 1000.0);
        debugPrint('? [RSSI??] RC16_MIN = 1000');

        await widget.setParameterSync('RC16_MAX', 2000.0);
        debugPrint('? [RSSI??] RC16_MAX = 2000');
      } else if (receiverType == 'SBUS') {
        // SBUS?????RSSI????RSSI????
        debugPrint('?? [RSSI??] SBUS?????RSSI???RSSI????');
      } else {
        // ????????RSSI
        debugPrint('?? [RSSI??] ????? $receiverType ???RSSI???????');
      }
    } catch (e) {
      debugPrint('? [RSSI??] ??RSSI????: $e');
      if (screenContext.mounted) {
        final localizations = AppLocalizations.of(screenContext)!;
        CustomAlert.showWarning(
            screenContext, localizations.setRssiParametersFailed(e.toString()),
            duration: const Duration(seconds: 2));
      }
    }
  }

  /// ???????
  Future<void> _applyReceiverSettings(
      String receiverType, int port, int? telemetryPort) async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);

    if (!provider.isConnected) {
      debugPrint('?? [?????] ?????????????');
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showWarning(
            context, localizations.notConnectedCannotSetReceiverParameters,
            duration: const Duration(seconds: 2));
      }
      return;
    }

    int baudRate;
    int actualBaudRate; // ????????????
    if (receiverType == 'SBUS') {
      baudRate = 57; // 57??57600???
      actualBaudRate = 57600;
    } else if (receiverType == 'ELRS') {
      baudRate = 115; // 115??115200???
      actualBaudRate = 115200;
    } else if (receiverType == 'MLRS') {
      baudRate = 57; // 57??57600???
      actualBaudRate = 57600;
    } else if (receiverType == AppLocalizations.of(context)!.siyiReceiver) {
      baudRate = 57; // 57??57600???
      actualBaudRate = 57600;
    } else {
      debugPrint('?? [?????] ????????: $receiverType');
      return;
    }

    debugPrint(
        '?? [?????] ?????????: ??=$receiverType, ??=$port${telemetryPort != null ? ', ????=$telemetryPort' : ''}');

    // 清除其他串口的 RCIN 配置，避免多路接收机冲突
    final parameters = provider.parameters;
    final clearRcin = ReceiverParameterPreset.clearOtherRcinPorts(
      parameters,
      port,
    );
    for (final entry in clearRcin.entries) {
      await widget.setParameterSync(entry.key, entry.value);
      debugPrint('✅ [接收机设置] 清除 RCIN: ${entry.key} = ${entry.value}');
    }

    // ???????????BAUD?BAUDRTE???????
    final hasBaud = parameters.containsKey('SERIAL${port}_BAUD');
    final hasBaudrte = parameters.containsKey('SERIAL${port}_BAUDRTE');

    if (hasBaud) {
      await widget.setParameterSync('SERIAL${port}_BAUD', baudRate.toDouble());
      debugPrint('? [?????] SERIAL${port}_BAUD = $baudRate');
    }
    if (hasBaudrte) {
      await widget.setParameterSync(
          'SERIAL${port}_BAUDRTE', baudRate.toDouble());
      debugPrint('? [?????] SERIAL${port}_BAUDRTE = $baudRate');
    }
    // ???????????????BAUDRTE???????
    if (!hasBaud && !hasBaudrte) {
      await widget.setParameterSync(
          'SERIAL${port}_BAUDRTE', baudRate.toDouble());
      debugPrint('? [?????] SERIAL${port}_BAUDRTE = $baudRate (????BAUDRTE)');
    }

    await widget.setParameterSync('SERIAL${port}_OPTIONS', 0.0);
    await widget.setParameterSync('SERIAL${port}_PROTOCOL', 23.0);
    await widget.setParameterSync('RC_PROTOCOLS', 9.0);
    debugPrint(
        '? [?????] ???????: ??=$port, ???=${actualBaudRate}($baudRate), ??=23');

    // 数传Port：MLRS 用 57600(57)，其他用 115200(115)
    if (telemetryPort != null && telemetryPort > 0) {
      final telemetryBaud = (receiverType == 'MLRS') ? 57.0 : 115.0;
      final hasBaud = parameters.containsKey('SERIAL${telemetryPort}_BAUD');
      final hasBaudrte =
          parameters.containsKey('SERIAL${telemetryPort}_BAUDRTE');

      if (hasBaud) {
        await widget.setParameterSync(
            'SERIAL${telemetryPort}_BAUD', telemetryBaud);
        debugPrint('✅ [接收机设置] SERIAL${telemetryPort}_BAUD = $telemetryBaud');
      }
      if (hasBaudrte) {
        await widget.setParameterSync(
            'SERIAL${telemetryPort}_BAUDRTE', telemetryBaud);
        debugPrint('✅ [接收机设置] SERIAL${telemetryPort}_BAUDRTE = $telemetryBaud');
      }
      if (!hasBaud && !hasBaudrte) {
        await widget.setParameterSync(
            'SERIAL${telemetryPort}_BAUDRTE', telemetryBaud);
        debugPrint(
            '✅ [接收机设置] SERIAL${telemetryPort}_BAUDRTE = $telemetryBaud (默认使用BAUDRTE)');
      }

      await widget.setParameterSync('SERIAL${telemetryPort}_PROTOCOL', 2.0);
      debugPrint('✅ [接收机设置] 数传Port: port=$telemetryPort');
    }

    // ??RSSI??
    await _applyRssiSettings(receiverType);

    final screenContext = context;
    if (screenContext.mounted) {
      final displayReceiverType = _receiverTypeDisplayName(receiverType);
      final localizations = AppLocalizations.of(screenContext)!;
      CustomAlert.showSuccess(
          screenContext,
          localizations.receiverParametersSet(
            displayReceiverType,
            port,
            telemetryPort != null
                ? ', ${localizations.telemetryPort}${telemetryPort}'
                : '',
          ),
          duration: const Duration(seconds: 4));
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isPanelActive) {
      return const SizedBox.shrink();
    }
    return Selector<TelemetryProvider, _QuickSettingsSelectorState>(
      selector: (_, provider) => _buildQuickSettingsSelectorState(provider),
      shouldRebuild: (prev, next) {
        // 检查基本状态变化
        if (prev.isLoading != next.isLoading) return true;
        if (prev.isConnected != next.isConnected) return true;
        if (prev.mavType != next.mavType) return true;
        if (prev.firmwareVersion != next.firmwareVersion) return true;
        if (prev.firmwareName != next.firmwareName) return true;
        if (prev.parameterLoadProgress != next.parameterLoadProgress)
          return true;

        // 检查参数名集合是否变化（只比较集合，不比较值）
        if (prev.quickSettingsParamNames.length !=
            next.quickSettingsParamNames.length) return true;
        if (prev.quickSettingsParamNames
            .difference(next.quickSettingsParamNames)
            .isNotEmpty) return true;
        if (next.quickSettingsParamNames
            .difference(prev.quickSettingsParamNames)
            .isNotEmpty) return true;

        return false;
      },
      builder: (context, state, child) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final parameters = provider.parameters;
        final theme = _formTheme(context);
        final glass = theme.colorScheme;
        if (_wasLoadingParameters &&
            !state.isLoading &&
            state.quickSettingsParamNames.isNotEmpty) {
          // ??????????????????????
          _localParameters.clear();
          // ???????????????
          _launchSettingsControllers.clear();
          _vtolSettingsControllers.clear();
          debugPrint('?? [????] ???????????????????');
        }
        _wasLoadingParameters = state.isLoading;

        // ????????????????
        if (state.quickSettingsParamNames.isNotEmpty) {
          // 从provider获取快速设置相关的参数值
          final quickSettingsParameters = <String, double>{};
          for (final paramName in state.quickSettingsParamNames) {
            if (parameters.containsKey(paramName)) {
              quickSettingsParameters[paramName] =
                  parameters[paramName]!.toDouble();
            }
          }
          if (quickSettingsParameters.isNotEmpty) {
            _throttledUpdateParameters(quickSettingsParameters);
          }
        }

        // ??mavType??????
        if (state.mavType != _localMavType) {
          _localMavType = state.mavType;
        }

        // 4G 按需拉参：manifest 参数尚未进缓存且仍在拉参时才全屏等待；USB/蓝牙走全量列表。
        final quickParamsLoaded = state.quickSettingsParamNames
            .where((n) => parameters.containsKey(n))
            .length;
        final waitingQuickParams = state.isDtuCloudLink &&
            state.isConnected &&
            quickParamsLoaded == 0 &&
            state.isLoading &&
            !provider.dtuFullParameterCacheReady;
        if (state.isLoading || waitingQuickParams) {
          return Theme(
            data: theme,
            child: Center(
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return FlightControlParameterLoadingColumn(
                    loadingMessage: localizations.loadingParameters,
                    message: localizations.noParameterData,
                    messageColor: glass.onSurfaceVariant,
                  );
                },
              ),
            ),
          );
        }

        // ???????provider???????????????
        // ???????????????????????provider????????????????
        // 合并provider参数和本地参数
        final mergedParameters = <String, dynamic>{};
        mergedParameters.addAll(parameters);
        // ?????????????????????
        mergedParameters.addAll(_localParameters);

        // ??VehicleTypeDetector??????
        final vehicleType = VehicleTypeDetector.detectVehicleType(
          mergedParameters,
          _localMavType ?? 0,
          firmwareVersion: provider.telemetryData.firmwareVersion,
          firmwareName: provider.telemetryData.firmwareName,
        );
        const int mavTypeFixedWing = 1;
        final bool isFixedWing = vehicleType == VehicleType.plane ||
            _localMavType == mavTypeFixedWing;
        final qEnable = mergedParameters['Q_ENABLE']?.toInt() ?? 0;
        final bool hasVtol =
            vehicleType == VehicleType.vtol || (isFixedWing && qEnable == 1);
        final bool isCopter = vehicleType == VehicleType.copter;
        final bool isRover =
            vehicleType == VehicleType.rover || vehicleType == VehicleType.boat;
        final bool isHelicopter = vehicleType == VehicleType.helicopter;

        if (isFixedWing && _launchSettingsControllers.isEmpty) {
          _initLaunchSettingsControllers(context, mergedParameters);
        }

        if (hasVtol && _vtolSettingsControllers.isEmpty) {
          _initVtolSettingsControllers(mergedParameters);
        }

        if (isCopter && _copterSettingsControllers.isEmpty) {
          _initCopterSettingsControllers(mergedParameters);
        }

        // ??Tab?????????
        final tabs = <Widget>[
          Tab(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isFixedWing
                      ? Icons.airplanemode_active
                      : isCopter
                          ? Icons.gps_fixed
                          : Icons.directions_car,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(AppLocalizations.of(context)!.frameSettings),
              ],
            ),
          ),
          Tab(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.videocam, size: 16),
                const SizedBox(width: 6),
                Text(AppLocalizations.of(context)!.videoTransmissionSettings),
              ],
            ),
          ),
          Tab(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.settings_input_antenna, size: 16),
                const SizedBox(width: 6),
                Text(AppLocalizations.of(context)!.receiverSettings),
              ],
            ),
          ),
          Tab(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.satellite_alt, size: 16),
                const SizedBox(width: 6),
                Text('GPS'),
              ],
            ),
          ),
          if (isFixedWing)
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.flight_takeoff, size: 16),
                  const SizedBox(width: 6),
                  Text(AppLocalizations.of(context)!.launchSettings),
                ],
              ),
            ),
          if (hasVtol)
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.flight, size: 16),
                  const SizedBox(width: 6),
                  Text(AppLocalizations.of(context)!.quadplaneSettings),
                ],
              ),
            ),
          if (isRover)
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.directions_car, size: 16),
                  const SizedBox(width: 6),
                  Text(AppLocalizations.of(context)!.roverSettings),
                ],
              ),
            ),
          if (isHelicopter)
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.flight_takeoff, size: 16),
                  const SizedBox(width: 6),
                  Text(AppLocalizations.of(context)!.helicopterSettings),
                ],
              ),
            ),
          if (isCopter)
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.gps_fixed, size: 16),
                  const SizedBox(width: 6),
                  Text(AppLocalizations.of(context)!.copterSettings),
                ],
              ),
            ),
        ];

        // ????Tab?????
        final tabCount = tabs.length;

        return Theme(
          data: theme,
          child: DefaultTabController(
            key: ValueKey(_quickSettingsTabIndex),
            length: tabCount,
            initialIndex: _quickSettingsTabIndex.clamp(0, tabCount - 1),
            child: SizedBox.expand(
              child: Column(
                mainAxisSize: MainAxisSize.max,
                children: [
                  // ????????????????
                  if (state.isLoading)
                    Container(
                      width: double.infinity,
                      color: AgcStatus.info.withValues(alpha: 0.1),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            child: Row(
                              children: [
                                const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                        AgcStatus.info),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        AppLocalizations.of(context)!
                                            .loadingParameters,
                                        style: TextStyle(
                                          color: glass.onSurface,
                                          fontSize: AgcType.bodySmall,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      LinearProgressIndicator(
                                        value: state.parameterLoadProgress,
                                        backgroundColor: glass.outlineVariant
                                            .withValues(alpha: 0.3),
                                        valueColor:
                                            const AlwaysStoppedAnimation<Color>(
                                                AgcStatus.info),
                                        minHeight: 4,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${(state.parameterLoadProgress * 100).toStringAsFixed(0)}%',
                                  style: TextStyle(
                                    color: glass.onSurfaceVariant,
                                    fontSize: AgcType.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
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
                        onTap: (index) {
                          // 切换 Tab 前先令当前获得焦点的输入框失焦，触发 FocusNode 监听器保存参数（避免用户未失焦直接切 Tab 导致未保存）
                          FocusScope.of(context).unfocus();
                          setState(() {
                            _quickSettingsTabIndex = index;
                          });
                          if (index ==
                              kQuickSettingsVideoTransmissionTabIndex) {
                            _vtxParamsRequested = false;
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) _requestVtxParametersIfNeeded();
                            });
                          }
                          // 切到目标 tab 后刷新该 tab 的参数显示
                          final provider = Provider.of<TelemetryProvider>(
                              context,
                              listen: false);
                          final parameters = provider.parameters;
                          if (parameters.isNotEmpty) {
                            // ?????????????
                            final vehicleType =
                                VehicleTypeDetector.detectVehicleType(
                              parameters,
                              _localMavType ?? 0,
                              firmwareVersion:
                                  provider.telemetryData.firmwareVersion,
                              firmwareName: provider.telemetryData.firmwareName,
                            );
                            const int mavTypeFixedWing = 1;
                            final isFixedWing =
                                vehicleType == VehicleType.plane ||
                                    _localMavType == mavTypeFixedWing;
                            final qEnable =
                                parameters['Q_ENABLE']?.toInt() ?? 0;
                            final hasVtol = vehicleType == VehicleType.vtol ||
                                (isFixedWing && qEnable == 1);

                            // GPS tab 固定 index=3；固定翼 tab index=4；垂起 tab index=4/5
                            int launchTabIndex = 4;
                            int vtolTabIndex = isFixedWing ? 5 : 4;

                            if (isFixedWing && index == launchTabIndex) {
                              // ???????tab
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted &&
                                    _launchSettingsControllers.isNotEmpty) {
                                  _updateLaunchSettingsFromParameters(
                                      context, parameters);
                                }
                              });
                            } else if (hasVtol && index == vtolTabIndex) {
                              // ???????tab
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted &&
                                    _vtolSettingsControllers.isNotEmpty) {
                                  _updateVtolSettingsFromParameters(parameters);
                                }
                              });
                            } else if (isCopter && index == (tabs.length - 1)) {
                              // 切换到多轴设置 tab
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted &&
                                    _copterSettingsControllers.isNotEmpty) {
                                  _updateCopterSettingsFromParameters(
                                      parameters);
                                }
                              });
                            }
                          }
                        },
                        tabs: tabs,
                      ),
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _LazyQuickSettingsTab(
                          key: const ValueKey('quick_frame'),
                          builder: (_) => _buildFrameSettings(),
                        ),
                        _LazyQuickSettingsTab(
                          key: const ValueKey('quick_video'),
                          builder: (_) => _buildVideoTransmitterSettings(),
                        ),
                        _LazyQuickSettingsTab(
                          key: const ValueKey('quick_receiver'),
                          builder: (_) => _buildReceiverSettings(),
                        ),
                        _LazyQuickSettingsTab(
                          key: const ValueKey('quick_gps'),
                          builder: (_) => GpsSettings(
                            setParameterSync: widget.setParameterSync,
                          ),
                        ),
                        // 第5个Tab起为条件Tab（固定翼/垂起/车船/直升机/多轴）
                        if (isFixedWing)
                          _LazyQuickSettingsTab(
                            key: const ValueKey('quick_launch'),
                            builder: (_) => _buildLaunchSettings(
                              mergedParameters,
                              isFixedWing: isFixedWing,
                            ),
                          ),
                        if (hasVtol)
                          _LazyQuickSettingsTab(
                            key: const ValueKey('quick_vtol'),
                            builder: (_) =>
                                _buildVtolSettings(mergedParameters),
                          ),
                        if (isRover)
                          _LazyQuickSettingsTab(
                            key: const ValueKey('quick_rover'),
                            builder: (_) => RoverSettings(
                              setParameterSync: widget.setParameterSync,
                            ),
                          ),
                        if (isHelicopter)
                          _LazyQuickSettingsTab(
                            key: const ValueKey('quick_helicopter'),
                            builder: (_) => HelicopterSettings(
                              setParameterSync: widget.setParameterSync,
                            ),
                          ),
                        if (isCopter)
                          _LazyQuickSettingsTab(
                            key: const ValueKey('quick_copter'),
                            builder: (_) =>
                                _buildCopterSettings(mergedParameters),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// ????????
  Widget _buildVideoTransmitterSettings() {
    final provider = Provider.of<TelemetryProvider>(context);
    final ColorScheme glass = Theme.of(context).colorScheme;
    final parameters = provider.parameters;
    final displayParameters =
        parameters.map((key, value) => MapEntry(key.toString(), value));
    final localizations = AppLocalizations.of(context)!;
    final isAnalog = _selectedVideoType == localizations.analogVideoTransmitter;

    if (isAnalog) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _requestVtxParametersIfNeeded();
      });
    }

    int maxSerialPort = 8;
    if (parameters.isNotEmpty) {
      int detectedMax = 0;
      for (final paramKey in parameters.keys) {
        final match = RegExp(r'^SERIAL(\d+)_BAUD$').firstMatch(paramKey);
        if (match != null) {
          final portNum = int.tryParse(match.group(1) ?? '');
          if (portNum != null && portNum > detectedMax) {
            detectedMax = portNum;
          }
        }
      }
      if (detectedMax > 0) maxSerialPort = detectedMax;
    }

    final vtxPort = _selectedVtxControlPort ??
        _defaultVideoPortForFc(_resolvedFcModelForPorts());

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          sliver: SliverList(
            delegate: SliverChildListDelegate.fixed([
              if (!isAnalog)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: AgcSurface.inputCard(context),
                  child: _buildVideoPortSelector(displayParameters),
                ),
              if (!isAnalog) const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: AgcSurface.inputCard(context),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocalizations.of(context)!.hdVideoTransmissionType,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildVideoTypeSelector(),
                  ],
                ),
              ),
              if (isAnalog) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: AgcSurface.inputCard(context),
                  child: AnalogVtxSettings(
                    parameters: displayParameters,
                    isConnected: provider.isConnected,
                    selectedPort: vtxPort,
                    maxSerialPort: maxSerialPort,
                    onPortChanged: (port) {
                      setState(() {
                        _selectedVtxControlPort = port;
                      });
                    },
                    setParameterSync: widget.setParameterSync,
                    onApplySmartAudioPort: _applySmartAudioSerialPort,
                  ),
                ),
              ],
            ]),
          ),
        ),
      ],
    );
  }

  /// ?????????
  Widget _buildVideoPortSelector(Map<String, dynamic> parameters) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final localizations = AppLocalizations.of(context)!;
    int maxSerialPort = 8;
    if (parameters.isNotEmpty) {
      int detectedMax = 0;
      for (final paramKey in parameters.keys) {
        final match = RegExp(r'^SERIAL(\d+)_BAUD$').firstMatch(paramKey);
        if (match != null) {
          final portNum = int.tryParse(match.group(1) ?? '');
          if (portNum != null && portNum > detectedMax) {
            detectedMax = portNum;
          }
        }
      }
      if (detectedMax > 0) {
        maxSerialPort = detectedMax;
      }
    }

    final portOptions = List.generate(maxSerialPort, (index) => index + 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<int>(
          value: _selectedVideoPort ?? 1,
          isDense: true,
          decoration: InputDecoration(
            labelText: localizations.videoTransmissionPortSettings,
            labelStyle: TextStyle(color: glass.onSurfaceVariant),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(
                  color: glass.outlineVariant.withValues(alpha: 0.3)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(
                  color: glass.outlineVariant.withValues(alpha: 0.3)),
            ),
            filled: true,
            // 黑色UI下下拉框本体背景不要透明
            fillColor: isDark
                ? AppTheme.darkDropdownFieldBackground
                : glass.surfaceContainerHighest,
          ),
          // 下拉菜单弹出层背景：暗色模式下必须不透明
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          style: TextStyle(color: glass.onSurface),
          items: portOptions.map((port) {
            return DropdownMenuItem<int>(
              value: port,
              child: Text(localizations.portNumber(port)),
            );
          }).toList(),
          onChanged: (value) {
            if (value != null) {
              setState(() {
                _selectedVideoPort = value;
              });
            }
          },
        ),
      ],
    );
  }

  /// ???????????
  Widget _buildVideoTypeSelector() {
    return Builder(
      builder: (context) {
        final localizations = AppLocalizations.of(context)!;
        final ColorScheme glass = Theme.of(context).colorScheme;
        final videoTypes = [
          {
            'value': localizations.djiO3O4,
            'name': localizations.djiO3O4,
            'imagePath': 'assets/images/video_transmitters/dji_o3_o4.png',
            'fallbackIcon': Icons.dvr,
            'iconColor': AgcStatus.info,
          },
          {
            'value': localizations.snailVideoTransmitter,
            'name': localizations.snailVideoTransmitter,
            'imagePath': 'assets/images/video_transmitters/snail.png',
            'fallbackIcon': Icons.videocam,
            'iconColor': AgcStatus.warning,
          },
          {
            'value': localizations.analogVideoTransmitter,
            'name': localizations.analogVideoTransmitter,
            'imagePath': '',
            'fallbackIcon': Icons.tv,
            'iconColor': Colors.teal,
          },
          {
            'value': 'OpenIpc',
            'name': localizations.quickSettingsOpenIpcVideoTransmitter,
            'imagePath': 'assets/images/video_transmitters/openipc.png',
            'fallbackIcon': Icons.camera_alt,
            'iconColor': AgcStatus.success,
          },
          {
            'value': localizations.vistaSkyEnd,
            'name': localizations.vistaSkyEnd,
            'imagePath': 'assets/images/video_transmitters/dji_vista.png',
            'fallbackIcon': Icons.flight,
            'iconColor': AgcSpaceColors.orbitalPurple,
          },
        ];

        return LayoutBuilder(
          builder: (context, constraints) {
            final portrait =
                MediaQuery.orientationOf(context) == Orientation.portrait;
            final w = constraints.maxWidth;
            final itemsPerRow = portrait || w < AppBreakpoints.phone
                ? (w < 400 ? 1 : 2)
                : w >= 720
                    ? videoTypes.length
                    : w >= 480
                        ? 3
                        : 2;
            const spacing = 12.0;
            const cardAspectRatio = 1.45;
            final availableWidth =
                constraints.maxWidth - spacing * (itemsPerRow - 1);
            final itemWidth = availableWidth / itemsPerRow;
            final itemHeight = itemWidth / cardAspectRatio;
            // 卡片尺寸保持不变，图片区仅为底部名称预留固定空间。
            // 避免桌面宽屏下被 88px 上限压缩，导致设备图片在卡片中占比过小。
            final imageHeight = (itemHeight - 32.0).clamp(52.0, itemHeight);

            Widget buildTypeCard(int index) {
              final type = videoTypes[index];
              final typeValue = type['value'] as String;
              final typeName = type['name'] as String;
              final imagePath = type['imagePath'] as String;
              final fallbackIcon = type['fallbackIcon'] as IconData;
              final iconColor = type['iconColor'] as Color;
              final isSelected = _selectedVideoType == typeValue;

              return GestureDetector(
                onTap: () {
                  _showVideoTransmitterConfirmDialog(context, typeValue);
                },
                child: Container(
                  width: itemWidth,
                  height: itemHeight,
                  decoration: _selectableInputCardDecoration(
                    context,
                    isSelected: isSelected,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        height: imageHeight,
                        width: double.infinity,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(AgcRadius.xs),
                            child: imagePath.isEmpty
                                ? Icon(
                                    fallbackIcon,
                                    size: imageHeight * 0.72,
                                    color: iconColor.withValues(alpha: 0.8),
                                  )
                                : Transform.scale(
                                    scale: 1.12,
                                    child: Image.asset(
                                      imagePath,
                                      fit: BoxFit.contain,
                                      errorBuilder:
                                          (context, error, stackTrace) {
                                        return Icon(
                                          fallbackIcon,
                                          size: imageHeight * 0.72,
                                          color:
                                              iconColor.withValues(alpha: 0.8),
                                        );
                                      },
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        child: Text(
                          typeName,
                          style: TextStyle(
                            color:
                                isSelected ? AgcStatus.info : glass.onSurface,
                            fontSize: 11,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            final rows = <Widget>[];
            for (var i = 0; i < videoTypes.length; i += itemsPerRow) {
              final end = (i + itemsPerRow < videoTypes.length)
                  ? i + itemsPerRow
                  : videoTypes.length;
              rows.add(
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var j = i; j < end; j++) ...[
                      if (j > i) const SizedBox(width: spacing),
                      buildTypeCard(j),
                    ],
                  ],
                ),
              );
              if (end < videoTypes.length) {
                rows.add(const SizedBox(height: spacing));
              }
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            );
          },
        );
      },
    );
  }

  /// 接收机设置状态数据（用于Selector优化性能）
  static Set<String> _getReceiverParamNames() {
    // 接收机设置主要使用SERIAL相关参数
    return {
      // SERIAL参数用于检测可用Port
      // 这里只保存参数名集合，实际值从provider获取
    };
  }

  /// ?????????
  Widget _buildReceiverSettings() {
    return Selector<TelemetryProvider, Set<String>>(
      selector: (_, provider) => _ensureSerialParamNames(provider.parameters),
      shouldRebuild: (prev, next) {
        // 检查参数名集合是否变化
        if (prev.length != next.length) return true;
        if (prev.difference(next).isNotEmpty) return true;
        if (next.difference(prev).isNotEmpty) return true;
        return false;
      },
      builder: (context, receiverParamNames, child) {
        // 从provider获取参数值
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final parameters = provider.parameters;
        final ColorScheme glass = Theme.of(context).colorScheme;
        // ??????? Map<String, dynamic>
        final displayParameters =
            parameters.map((key, value) => MapEntry(key.toString(), value));

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              sliver: SliverList(
                delegate: SliverChildListDelegate.fixed([
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: AgcSurface.inputCard(context),
                    child: FcSettingsResponsiveRow(
                      spacing: 12,
                      children: [
                        _buildReceiverPortSelector(displayParameters),
                        _buildTelemetryPortSelector(displayParameters),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: AgcSurface.inputCard(context),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLocalizations.of(context)!.receiverType,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _buildReceiverTypeSelector(),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ],
        );
      },
    );
  }

  /// ??????????
  Widget _buildReceiverPortSelector(Map<String, dynamic> parameters) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    int maxSerialPort = 8;
    if (parameters.isNotEmpty) {
      int detectedMax = 0;
      for (final paramKey in parameters.keys) {
        final match = RegExp(r'^SERIAL(\d+)_BAUD$').firstMatch(paramKey);
        if (match != null) {
          final portNum = int.tryParse(match.group(1) ?? '');
          if (portNum != null && portNum > detectedMax) {
            detectedMax = portNum;
          }
        }
      }
      if (detectedMax > 0) {
        maxSerialPort = detectedMax;
      }
    }

    // ??maxSerialPort????_selectedReceiverPort???value??items????
    if (_selectedReceiverPort != null &&
        _selectedReceiverPort! > maxSerialPort) {
      maxSerialPort = _selectedReceiverPort!;
    }

    final portOptions = List.generate(maxSerialPort, (index) => index + 1);

    // ??value?portOptions???????????????1
    final selectedValue = _selectedReceiverPort ?? 1;
    final validValue = portOptions.contains(selectedValue) ? selectedValue : 1;

    // ??value????????_selectedReceiverPort????
    if (validValue != selectedValue && _selectedReceiverPort != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          setState(() {
            _selectedReceiverPort = validValue;
          });
        }
      });
    }

    return DropdownButtonFormField<int>(
      value: validValue,
      isDense: true,
      decoration: InputDecoration(
        labelText: AppLocalizations.of(context)!.receiverPort,
        labelStyle: TextStyle(color: glass.onSurfaceVariant),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide:
              BorderSide(color: glass.outlineVariant.withValues(alpha: 0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide:
              BorderSide(color: glass.outlineVariant.withValues(alpha: 0.3)),
        ),
        filled: true,
        // 黑色UI下下拉框本体背景不要透明
        fillColor: isDark
            ? AppTheme.darkDropdownFieldBackground
            : glass.surfaceContainerHighest,
      ),
      // 下拉菜单弹出层背景：暗色模式下必须不透明
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      style: TextStyle(color: glass.onSurface),
      items: portOptions.map((port) {
        return DropdownMenuItem<int>(
          value: port,
          child: Text(AppLocalizations.of(context)!.portNumber(port)),
        );
      }).toList(),
      onChanged: (value) {
        if (value != null) {
          setState(() {
            _selectedReceiverPort = value;
          });
          // ?????????????????????????????
        }
      },
    );
  }

  /// ?????????
  Widget _buildTelemetryPortSelector(Map<String, dynamic> parameters) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    int maxSerialPort = 8;
    if (parameters.isNotEmpty) {
      int detectedMax = 0;
      for (final paramKey in parameters.keys) {
        final match = RegExp(r'^SERIAL(\d+)_BAUD$').firstMatch(paramKey);
        if (match != null) {
          final portNum = int.tryParse(match.group(1) ?? '');
          if (portNum != null && portNum > detectedMax) {
            detectedMax = portNum;
          }
        }
      }
      if (detectedMax > 0) {
        maxSerialPort = detectedMax;
      }
    }

    // ??maxSerialPort????_selectedTelemetryPort???value??items????
    if (_selectedTelemetryPort != null &&
        _selectedTelemetryPort! > maxSerialPort) {
      maxSerialPort = _selectedTelemetryPort!;
    }

    final portOptions = List.generate(maxSerialPort, (index) => index + 1);

    // ??value?items????null????????????"?"???
    final selectedValue = _selectedTelemetryPort;
    int? validValue = selectedValue;
    if (selectedValue != null && !portOptions.contains(selectedValue)) {
      // ??value?????????null
      validValue = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          setState(() {
            _selectedTelemetryPort = null;
          });
        }
      });
    }

    return DropdownButtonFormField<int?>(
      value: validValue,
      isDense: true,
      decoration: InputDecoration(
        labelText: AppLocalizations.of(context)!.telemetryPort,
        labelStyle: TextStyle(color: glass.onSurfaceVariant),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide:
              BorderSide(color: glass.outlineVariant.withValues(alpha: 0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide:
              BorderSide(color: glass.outlineVariant.withValues(alpha: 0.3)),
        ),
        filled: true,
        // 黑色UI下下拉框本体背景不要透明
        fillColor: isDark
            ? AppTheme.darkDropdownFieldBackground
            : glass.surfaceContainerHighest,
      ),
      // 下拉菜单弹出层背景：暗色模式下必须不透明
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      style: TextStyle(color: glass.onSurface),
      items: [
        DropdownMenuItem<int?>(
          value: null,
          child: Text(AppLocalizations.of(context)!.noneOption),
        ),
        ...portOptions.map((port) {
          return DropdownMenuItem<int?>(
            value: port,
            child: Text(AppLocalizations.of(context)!.portNumber(port)),
          );
        }),
      ],
      onChanged: (value) {
        setState(() {
          _selectedTelemetryPort = value;
        });
        // ?????????????????????????????
      },
    );
  }

  /// ??????????
  Widget _buildReceiverTypeSelector() {
    return Builder(
      builder: (context) {
        final localizations = AppLocalizations.of(context)!;
        final ColorScheme glass = Theme.of(context).colorScheme;
        final receiverTypes = [
          {
            'value': 'SBUS',
            'name': localizations.quickSettingsSbusReceiver,
            'imagePath': 'assets/images/receivers/sbus.png',
            'fallbackIcon': Icons.signal_wifi_4_bar,
            'iconColor': AgcStatus.info,
          },
          {
            'value': 'ELRS',
            'name': localizations.quickSettingsElrsReceiver,
            'imagePath': 'assets/images/receivers/elrs.png',
            'fallbackIcon': Icons.radio,
            'iconColor': AgcStatus.warning,
          },
          {
            'value': 'MLRS',
            'name': localizations.quickSettingsMlrsReceiver,
            'imagePath': 'assets/images/receivers/MLRS.png',
            'fallbackIcon': Icons.satellite,
            'iconColor': AgcStatus.success,
          },
          {
            'value': localizations.siyiReceiver,
            'name': localizations.siyiReceiver,
            'imagePath': 'assets/images/receivers/siyi.png',
            'fallbackIcon': Icons.airplanemode_active,
            'iconColor': AgcSpaceColors.orbitalPurple,
          },
        ];

        return LayoutBuilder(
          builder: (context, constraints) {
            const containerPadding = 12.0 * 2;
            const spacing = 12.0;
            final itemsPerRow = FcSettingsUi.itemsPerRowForWidth(
              constraints.maxWidth,
              context,
              maxItems: 4,
            );
            final availableWidth = constraints.maxWidth -
                containerPadding -
                spacing * (itemsPerRow - 1);
            final itemWidth = availableWidth / itemsPerRow;
            final itemHeight = itemWidth / 0.75;

            Widget buildReceiverTypeItem(Map<String, dynamic> type, int index) {
              final typeValue = type['value'] as String;
              final typeName = type['name'] as String;
              final imagePath = type['imagePath'] as String;
              final fallbackIcon = type['fallbackIcon'] as IconData;
              final iconColor = type['iconColor'] as Color;
              final isSelected = _selectedReceiverType == typeValue;

              return SizedBox(
                width: itemWidth,
                child: Padding(
                  padding: EdgeInsets.only(
                    right: (index + 1) % itemsPerRow == 0 ? 0 : spacing,
                  ),
                  child: GestureDetector(
                    onTap: () {
                      _showReceiverConfirmDialog(context, typeValue);
                    },
                    child: Container(
                      height: itemHeight,
                      decoration: _selectableInputCardDecoration(
                        context,
                        isSelected: isSelected,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(AgcRadius.xs),
                                child: Image.asset(
                                  imagePath,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) {
                                    return Icon(
                                      fallbackIcon,
                                      size: itemWidth * 0.4,
                                      color: iconColor.withValues(alpha: 0.8),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 4, vertical: 4),
                            child: Text(
                              typeName,
                              style: TextStyle(
                                color: isSelected
                                    ? AgcStatus.info
                                    : glass.onSurface,
                                fontSize: AgcType.bodySmall,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }

            final rows = <Widget>[];
            for (var i = 0; i < receiverTypes.length; i += itemsPerRow) {
              final end = (i + itemsPerRow < receiverTypes.length)
                  ? i + itemsPerRow
                  : receiverTypes.length;
              rows.add(
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var j = i; j < end; j++)
                      buildReceiverTypeItem(receiverTypes[j], j),
                  ],
                ),
              );
              if (end < receiverTypes.length) {
                rows.add(const SizedBox(height: 12));
              }
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            );
          },
        );
      },
    );
  }

  /// Parameter configuration上传/下载操作栏
  Widget _buildParamConfigUploadDownloadBar(
    BuildContext context,
    TelemetryProvider provider,
    Map<String, dynamic> displayParameters,
    int displayMavType,
  ) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final localizations = AppLocalizations.of(context)!;
    final auth = context.read<AuthProvider>();
    final canUseNetworkConfig = auth.isLoggedIn;
    void showLoginRequired() {
      CustomAlert.showWarning(
          context, localizations.quickSettingsSignInRequiredNetworkConfig);
    }

    return FcSettingsResponsiveRow(
      spacing: 12,
      children: [
        SizedBox(
          height: 40,
          child: OutlinedButton.icon(
            onPressed: canUseNetworkConfig
                ? () => _showUploadConfigDialog(
                    context, provider, displayParameters, displayMavType)
                : showLoginRequired,
            icon: const Icon(Icons.upload, size: 18),
            label: Text(localizations.uploadParamConfig),
            style: OutlinedButton.styleFrom(
              foregroundColor: glass.onSurface,
              side: BorderSide(color: glass.outlineVariant),
            ),
          ),
        ),
        SizedBox(
          height: 40,
          child: OutlinedButton.icon(
            onPressed: canUseNetworkConfig
                ? () => _showDownloadConfigDialog(
                    context, provider, displayParameters, displayMavType)
                : showLoginRequired,
            icon: const Icon(Icons.download, size: 18),
            label: Text(localizations.downloadParamConfig),
            style: OutlinedButton.styleFrom(
              foregroundColor: glass.onSurface,
              side: BorderSide(color: glass.outlineVariant),
            ),
          ),
        ),
        SizedBox(
          height: 40,
          child: OutlinedButton.icon(
            onPressed: () => _showRestoreSnapshotDialog(context, provider),
            icon: const Icon(Icons.restore, size: 18),
            label: Text(AppText.pick(context,
                zh: '恢复导入前参数', en: 'Restore pre-import params')),
            style: OutlinedButton.styleFrom(
              foregroundColor: glass.onSurface,
              side: BorderSide(color: glass.outlineVariant),
            ),
          ),
        ),
      ],
    );
  }

  /// 恢复「下载网络配置」前的本机参数快照。
  ///
  /// 导入前会自动备份校准值、器件 ID、遥控器/舵机行程、电池系数等
  /// 无法自动重建的参数；导入后若出现罗盘异常、电压读数错误，可在此回退。
  Future<void> _showRestoreSnapshotDialog(
      BuildContext context, TelemetryProvider provider) async {
    final snapshot = ParamSnapshotService.latest();
    if (snapshot == null) {
      CustomAlert.showWarning(
        context,
        AppText.pick(context,
            zh: '暂无可恢复的备份。每次执行「下载网络配置」前会自动备份本机关键参数。',
            en: 'No backup yet. A backup is created automatically before each '
                'configuration import.'),
        duration: const Duration(seconds: 4),
      );
      return;
    }

    final dt = snapshot.createdAt;
    String two(int v) => v.toString().padLeft(2, '0');
    final timeStr =
        '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final glass = FrostedGlassTheme.of(ctx);
        return AlertDialog(
          content: Text(
            AppText.pick(ctx,
                zh: '将把本机 ${snapshot.params.length} 项关键参数恢复为 $timeStr 的备份值。\n\n'
                    '包含：罗盘 / IMU 校准、遥控器与舵机行程、电池系数、GPS 与串口配置。\n'
                    '备份来源：${snapshot.sourceName}\n\n'
                    '恢复后飞控会重启，请重新检查传感器状态。',
                en: 'Restore ${snapshot.params.length} critical parameters from the '
                    'backup taken at $timeStr.\n\n'
                    'Includes compass/IMU calibration, RC and servo travel, battery '
                    'scaling, GPS and serial configuration.\n'
                    'Source: ${snapshot.sourceName}\n\n'
                    'The flight controller will reboot after restoring.'),
            style: TextStyle(color: glass.textPrimary, fontSize: 14, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(AppText.pick(ctx, zh: '取消', en: 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(AppText.pick(ctx, zh: '恢复', en: 'Restore')),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) return;

    if (!provider.isConnected) {
      CustomAlert.showError(
        context,
        AppText.pick(context,
            zh: '未连接飞控，无法恢复参数', en: 'Not connected to flight controller'),
      );
      return;
    }

    await _importParamsFromMap(
        context, provider, Map<String, double>.of(snapshot.params));
    if (!context.mounted) return;
    try {
      await widget.saveParametersToEeprom?.call();
      await Future.delayed(_saveToEepromWaitAfter);
    } catch (e) {
      debugPrint('⚠️ [恢复导入前参数] 保存 EEPROM 异常: $e');
    }
    if (!context.mounted) return;
    await _rebootAndRefreshParams(
      provider,
      frameTypeName: AppText.pick(context,
          zh: '恢复导入前参数', en: 'Restore pre-import params'),
    );
  }

  void _maybeHandleInitialAction(
    BuildContext context,
    TelemetryProvider provider,
    Map<String, dynamic> displayParameters,
    int displayMavType,
  ) {
    if (_initialActionHandled ||
        !widget.isPanelActive ||
        widget.initialAction != FcSettingsEntryAction.downloadConfig) {
      return;
    }
    _initialActionHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !context.mounted) return;
      _showDownloadConfigDialog(
        context,
        provider,
        displayParameters,
        displayMavType,
      );
    });
  }

  /// 显示上传配置对话框
  Future<void> _showUploadConfigDialog(
    BuildContext context,
    TelemetryProvider provider,
    Map<String, dynamic> parameters,
    int mavType,
  ) async {
    final localizations = AppLocalizations.of(context)!;
    if (!provider.isConnected) {
      CustomAlert.showWarning(
          context, localizations.paramConfigRequireConnection);
      return;
    }
    if (provider.currentProtocol != ProtocolType.mavlink &&
        provider.currentProtocol != ProtocolType.mavlink2) {
      CustomAlert.showWarning(context, localizations.paramConfigRequireMavlink);
      return;
    }
    if (provider.parameters.isEmpty) {
      CustomAlert.showWarning(context, localizations.paramConfigNoParams);
      return;
    }
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      parameters,
      mavType,
      firmwareVersion: provider.telemetryData.firmwareVersion,
      firmwareName: provider.telemetryData.firmwareName,
    );
    if (vehicleType == VehicleType.unknown) {
      CustomAlert.showWarning(context, localizations.paramConfigUnknownVehicle);
      return;
    }
    final typeList =
        _paramConfigUploadService.getSubDirsForCategory(vehicleType);
    final String? initialSubDir;
    if (vehicleType == VehicleType.copter) {
      final frameClassRaw = parameters['FRAME_CLASS']?.toInt();
      final frameTypeRaw = parameters['FRAME_TYPE']?.toInt() ?? 0;
      final inferred =
          CopterFrameType.fromFrameParams(frameClassRaw, frameTypeRaw)?.name;
      initialSubDir = (inferred != null && typeList.contains(inferred))
          ? inferred
          : (typeList.isNotEmpty ? typeList.first : null);
    } else {
      final (frameType, _) = _inferFrameTypeAndWingspan(parameters);
      initialSubDir = _frameTypeToServerSubDir(frameType, vehicleType) ??
          (typeList.isNotEmpty ? typeList.first : null);
    }

    // 车船固件使用不同的标签
    final isRoverOrBoat =
        vehicleType == VehicleType.rover || vehicleType == VehicleType.boat;

    final uploaderNickname = context.read<AuthProvider>().nickname ?? '';
    final wingspanController = TextEditingController();
    final descController = TextEditingController();
    List<int>? imageBytes;
    String? imageExt;
    final selectedSubDir = <String?>[initialSubDir];
    // 快照当前参数，避免弹窗填写期间后台参数刷新导致上传内容与用户预期不符（plan: param文件被修改原因分析）
    final paramSnapshot = Map<String, dynamic>.from(provider.parameters);

    final mqUpload = MediaQuery.of(context);
    final availableHeightUpload = mqUpload.size.height -
        mqUpload.padding.top -
        mqUpload.padding.bottom -
        48;
    final maxContentHeight = (availableHeightUpload - 16).clamp(280.0, 520.0);
    const uploadTitleBarHeight = 32.0;
    const uploadActionBarHeight = 40.0;

    final picked = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return AlertDialog(
              contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              titlePadding: EdgeInsets.zero,
              title: null,
              actions: const [],
              content: SizedBox(
                width: MediaQuery.of(ctx).size.width * 0.9,
                height: maxContentHeight,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: uploadTitleBarHeight,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          localizations.uploadParamConfig,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DropdownButtonFormField<String>(
                              value: selectedSubDir[0] ??
                                  (typeList.isNotEmpty ? typeList.first : null),
                              decoration: InputDecoration(
                                labelText: isRoverOrBoat
                                    ? localizations.paramConfigCategory
                                    : localizations.paramConfigAircraftModel,
                                border: const OutlineInputBorder(),
                              ),
                              items: typeList.map((String value) {
                                // value 是服务器目录名（中文内部键），只在这里翻译展示。
                                return DropdownMenuItem<String>(
                                    value: value,
                                    child: Text(AppText.ui(value)));
                              }).toList(),
                              onChanged: (String? value) {
                                setState(() {
                                  selectedSubDir[0] = value;
                                });
                              },
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: wingspanController,
                              decoration: InputDecoration(
                                labelText: isRoverOrBoat
                                    ? localizations.paramConfigSize
                                    : localizations.paramConfigWingspan,
                                border: const OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: descController,
                              decoration: InputDecoration(
                                labelText: localizations.paramConfigDescription,
                                border: const OutlineInputBorder(),
                                alignLabelWithHint: true,
                              ),
                              minLines: 3,
                              maxLines: 8,
                              textInputAction: TextInputAction.newline,
                              keyboardType: TextInputType.multiline,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Text(localizations.paramConfigSelectImage,
                                    style: const TextStyle(fontSize: 14)),
                                const SizedBox(width: 8),
                                TextButton.icon(
                                  onPressed: () async {
                                    final picker = ImagePicker();
                                    final xFile = await picker.pickImage(
                                        source: ImageSource.gallery,
                                        imageQuality: 80);
                                    if (xFile != null && ctx.mounted) {
                                      final bytes = await xFile.readAsBytes();
                                      setState(() {
                                        imageBytes = bytes;
                                        imageExt = xFile.path
                                                .toLowerCase()
                                                .endsWith('.png')
                                            ? 'png'
                                            : 'jpg';
                                      });
                                    }
                                  },
                                  icon:
                                      const Icon(Icons.photo_library, size: 18),
                                  label: Text(
                                      localizations.paramConfigFromGallery),
                                ),
                                TextButton.icon(
                                  onPressed: () async {
                                    final picker = ImagePicker();
                                    final xFile = await picker.pickImage(
                                        source: ImageSource.camera,
                                        imageQuality: 80);
                                    if (xFile != null && ctx.mounted) {
                                      final bytes = await xFile.readAsBytes();
                                      setState(() {
                                        imageBytes = bytes;
                                        imageExt = 'jpg';
                                      });
                                    }
                                  },
                                  icon: const Icon(Icons.camera_alt, size: 18),
                                  label:
                                      Text(localizations.paramConfigTakePhoto),
                                ),
                              ],
                            ),
                            if (imageBytes != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                    '${localizations.paramConfigSelectImage}: ${imageBytes!.length ~/ 1024} KB',
                                    style: TextStyle(
                                        color: Colors.green.shade700,
                                        fontSize: AgcType.bodySmall)),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(
                      height: uploadActionBarHeight,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => Navigator.pop(ctx, false),
                            child: Text(localizations.cancel),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () {
                              final wingspan = wingspanController.text.trim();
                              final desc = descController.text.trim();
                              if (wingspan.isEmpty || desc.isEmpty) {
                                CustomAlert.showWarning(
                                    ctx,
                                    isRoverOrBoat
                                        ? localizations
                                            .paramConfigValidationFillAllRover
                                        : localizations
                                            .paramConfigValidationFillAll);
                                return;
                              }
                              if (desc.length < 20) {
                                CustomAlert.showWarning(ctx,
                                    localizations.paramConfigValidationDescMin);
                                return;
                              }
                              if (imageBytes == null || imageBytes!.isEmpty) {
                                CustomAlert.showWarning(
                                    ctx,
                                    localizations
                                        .paramConfigValidationImageRequired);
                                return;
                              }
                              Navigator.pop(ctx, true);
                            },
                            child: Text(localizations.confirm),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (picked != true || !context.mounted) return;

    final subDir =
        selectedSubDir[0] ?? (typeList.isNotEmpty ? typeList.first : 'config');
    final uploadPath =
        _paramConfigUploadService.getUploadPathWithSubDir(vehicleType, subDir);
    final baseName =
        '${DateTime.now().millisecondsSinceEpoch}_${subDir.replaceAll(RegExp(r'[^\w\u4e00-\u9fa5]'), '_').substring(0, subDir.length > 20 ? 20 : subDir.length)}';
    final paramContent = _buildParamFileContent(paramSnapshot);
    // 飞控型号：优先从 STATUSTEXT 解析；无则用用户选择的型号（与 MP 对齐：用户选择可作为 fallback）
    final fcModel = provider.telemetryData.flightControllerName?.trim() ??
        _selectedFcModel?.name;
    final fwDisplay = provider.telemetryData.firmwareDisplay?.trim();
    final parsed =
        ParamConfigUploadService.parseParamContentForMeta(paramContent);
    final auth = context.read<AuthProvider>();
    final uploaderId = auth.userInfo?['id'];
    final meta = {
      'uploader': uploaderNickname,
      if (uploaderId != null)
        'uploader_id': uploaderId is int
            ? uploaderId
            : int.tryParse(uploaderId.toString()) ?? uploaderId,
      'aircraftModel': subDir,
      'frameType': subDir,
      'vehicleType': VehicleTypeDetector.getVehicleTypeName(vehicleType),
      'wingspan': wingspanController.text,
      'description': descController.text,
      'uploadTime': DateTime.now().toIso8601String(),
      'flightControllerModel': (fcModel != null && fcModel.isNotEmpty)
          ? fcModel
          : localizations.paramConfigUnknownFcModel,
      'firmwareVersion':
          (fwDisplay != null && fwDisplay.isNotEmpty) ? fwDisplay : '',
      'paramCount': parsed.total,
      'paramCategoryCounts': parsed.categoryCounts,
    };

    try {
      final success = await _paramConfigUploadService.uploadConfig(
        baseName: baseName,
        paramContent: paramContent,
        metaJson: meta,
        uploadPath: uploadPath,
        imageBytes: imageBytes,
        imageExt: imageExt,
      );
      if (context.mounted) {
        if (success) {
          CustomAlert.showSuccess(
              context, localizations.paramConfigUploadSuccess);
        } else {
          CustomAlert.showError(context, localizations.paramConfigUploadFailed);
        }
      }
    } on ParamConfigUploadRateLimitedException {
      if (context.mounted) {
        CustomAlert.showError(
            context, localizations.paramConfigUploadRateLimited);
      }
    } catch (e) {
      if (context.mounted) {
        CustomAlert.showError(
            context, '${localizations.paramConfigUploadFailed}: $e');
      }
    }
  }

  String _buildParamFileContent(Map<String, dynamic> parameters) {
    final buffer = StringBuffer();
    buffer.writeln('# Parameter file for ArduPilot');
    buffer.writeln('# Generated by AGC GCS');
    buffer.writeln('# Format: PARAM_NAME,value');
    buffer.writeln('');
    final sorted = parameters.entries.toList()
      ..sort((a, b) => a.key.toString().compareTo(b.key.toString()));
    for (final e in sorted) {
      buffer.writeln('${e.key},${e.value}');
    }
    return buffer.toString();
  }

  /// 所选配置是否为垂起（根据 frameType / subDir 是否含「垂起」或「倾转」）
  static bool _isConfigVtol(ParamConfigInfo info) {
    final s = '${info.frameType}${info.subDir}';
    return s.contains('垂起') || s.contains('倾转');
  }

  /// 当前机架是否为垂起（仅对固定翼/VTOL 有意义；Plane 看 Q_ENABLE，VTOL 视为垂起）
  static bool _isCurrentVtol(
      VehicleType vehicleType, Map<String, dynamic> parameters) {
    if (vehicleType == VehicleType.vtol) return true;
    if (vehicleType == VehicleType.plane) {
      final q = parameters['Q_ENABLE'];
      if (q == null) return false;
      final v = q is num ? q.toInt() : (int.tryParse(q.toString()) ?? 0);
      return v == 1;
    }
    return false;
  }

  /// 是否需要在导入前显示垂起/非垂起不一致的二次确认（仅固定翼与 VTOL 且不一致时）
  static bool _shouldShowVtolMismatchConfirmation(
    VehicleType vehicleType,
    Map<String, dynamic> parameters,
    ParamConfigInfo configInfo,
  ) {
    if (vehicleType != VehicleType.plane && vehicleType != VehicleType.vtol)
      return false;
    final currentVtol = _isCurrentVtol(vehicleType, parameters);
    final configVtol = _isConfigVtol(configInfo);
    return currentVtol != configVtol;
  }

  Future<T?> _withParamConfigLoadingDialog<T>(
    BuildContext context,
    String message,
    Future<T> Function() action,
  ) async {
    if (!context.mounted) return null;
    final navigator = Navigator.of(context, rootNavigator: true);
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        useRootNavigator: true,
        builder: (ctx) => PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                const SizedBox(width: 16),
                Expanded(child: Text(message)),
              ],
            ),
          ),
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    try {
      return await action();
    } finally {
      if (context.mounted && navigator.canPop()) {
        navigator.pop();
      }
    }
  }

  void _showParamConfigListError(
      BuildContext context, AppLocalizations l10n, Object e) {
    if (e is ParamConfigListException && e.statusCode == 401) {
      CustomAlert.showError(
          context, l10n.quickSettingsSignInRequiredNetworkConfig);
      return;
    }
    if (e is ParamConfigListException && e.statusCode == 404) {
      CustomAlert.showWarning(
          context, l10n.quickSettingsNoSubcategoriesInCategory);
      return;
    }
    final detail =
        e is ParamConfigListException ? e.message : e.toString();
    CustomAlert.showError(context, '${l10n.paramConfigLoginFailed}: $detail');
  }

  /// 显示下载配置对话框：先选分类，再显示该分类下配置卡片网格
  Future<void> _showDownloadConfigDialog(
    BuildContext context,
    TelemetryProvider provider,
    Map<String, dynamic> parameters,
    int mavType,
  ) async {
    final localizations = AppLocalizations.of(context)!;
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      CustomAlert.showWarning(
          context, localizations.quickSettingsSignInRequiredNetworkConfig);
      return;
    }
    if (!provider.isConnected) {
      CustomAlert.showWarning(
          context, localizations.paramConfigRequireConnection);
      return;
    }
    if (provider.currentProtocol != ProtocolType.mavlink &&
        provider.currentProtocol != ProtocolType.mavlink2) {
      CustomAlert.showWarning(context, localizations.paramConfigRequireMavlink);
      return;
    }
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      parameters,
      mavType,
      firmwareVersion: provider.telemetryData.firmwareVersion,
      firmwareName: provider.telemetryData.firmwareName,
    );
    if (vehicleType == VehicleType.unknown) {
      CustomAlert.showWarning(context, localizations.paramConfigUnknownVehicle);
      return;
    }

    final bool isRoverOrBoat =
        vehicleType == VehicleType.rover || vehicleType == VehicleType.boat;
    late final String categoryPath;
    late final List<String> subDirNames;

    if (isRoverOrBoat) {
      // 车/船固件：不依赖当前是车还是船，第一屏固定显示「车」「船」，路径与上传子目录一致（地面车辆/车|船）
      categoryPath =
          _paramConfigUploadService.getRoverBoatDownloadCategoryPath();
      subDirNames = List<String>.from(
          _paramConfigUploadService.getSubDirsForCategory(VehicleType.rover));
    } else if (vehicleType == VehicleType.copter) {
      // 多旋翼下载：仅展示云端实际有机架子目录，避免枚举全部 FRAME 类型却多数为空
      categoryPath = _paramConfigUploadService.getCategoryPath(vehicleType);
      final predefined =
          _paramConfigUploadService.getSubDirsForCategory(VehicleType.copter);
      try {
        final serverDirs = await _withParamConfigLoadingDialog(
          context,
          localizations.quickSettingsLoadingCategories,
          () => _paramConfigUploadService.listSubDirNames(categoryPath),
        );
        if (serverDirs == null || !context.mounted) return;
        subDirNames = serverDirs.isNotEmpty
            ? serverDirs
            : List<String>.from(predefined);
      } catch (e) {
        if (context.mounted) {
          _showParamConfigListError(context, localizations, e);
        }
        return;
      }
      if (!context.mounted) return;
      if (subDirNames.isEmpty) {
        CustomAlert.showWarning(
            context, localizations.quickSettingsNoSubcategoriesInCategory);
        return;
      }
    } else {
      categoryPath = _paramConfigUploadService.getCategoryPath(vehicleType);
      try {
        final dirs = await _withParamConfigLoadingDialog(
          context,
          localizations.quickSettingsLoadingCategories,
          () => _paramConfigUploadService.listSubDirNames(categoryPath),
        );
        if (dirs == null || !context.mounted) return;
        subDirNames = dirs;
      } catch (e) {
        if (context.mounted) {
          _showParamConfigListError(context, localizations, e);
        }
        return;
      }

      if (!context.mounted) return;
      if (subDirNames.isEmpty) {
        CustomAlert.showWarning(
            context, localizations.quickSettingsNoSubcategoriesInCategory);
        return;
      }
    }

    if (!context.mounted) return;

    (ParamConfigInfo, Uint8List?)? listResult;
    while (true) {
      final selectedCategoryName = await showDialog<String>(
        context: context,
        useSafeArea: false,
        builder: (ctx) => _ParamConfigCategoryPickerDialog(
          categoryNames: subDirNames,
          title: localizations.downloadParamConfig,
        ),
      );
      if (selectedCategoryName == null || !context.mounted) return;

      final subCategoryPath = '$categoryPath/$selectedCategoryName';
      List<ParamConfigInfo> configs;
      try {
        final loaded = await _withParamConfigLoadingDialog(
          context,
          localizations.quickSettingsLoadingConfigurations,
          () => _paramConfigUploadService.listConfigsInPath(subCategoryPath),
        );
        if (loaded == null || !context.mounted) return;
        configs = loaded;
      } catch (e) {
        if (context.mounted) {
          _showParamConfigListError(context, localizations, e);
        }
        continue;
      }

      if (!context.mounted) return;
      if (configs.isEmpty) {
        if (context.mounted)
          CustomAlert.showWarning(context, localizations.paramConfigNoConfigs);
        continue;
      }

      final listDialogResult = await showDialog<
          ({bool back, (ParamConfigInfo, Uint8List?)? selection})>(
        context: context,
        useSafeArea: false,
        builder: (ctx) => _ParamConfigListDialog(
          configs: configs,
          service: _paramConfigUploadService,
          categoryName: selectedCategoryName,
        ),
      );
      if (listDialogResult == null || !context.mounted) return;
      if (listDialogResult.back) continue;
      if (listDialogResult.selection != null) {
        listResult = listDialogResult.selection;
        break;
      }
      return;
    }

    final selected = listResult!.$1;
    final selectedImageBytes = listResult.$2;

    final screenContext = context;
    if (!screenContext.mounted) return;
    // 同一人同一配置每天最多 3 次、次日清零：先预检查，不允许则不打开详情、不下载
    try {
      final canResult = await ApiService()
          .canDownloadConfig(selected.fullPath, selected.baseName);
      if (canResult['allowed'] != true && context.mounted) {
        CustomAlert.showWarning(
          context,
          canResult['message']?.toString() ??
              localizations.quickSettingsDailyDownloadLimitReached,
          duration: const Duration(seconds: 3),
        );
        return;
      }
    } catch (_) {
      if (context.mounted) {
        CustomAlert.showWarning(
            context, localizations.quickSettingsDownloadPermissionCheckFailed,
            duration: const Duration(seconds: 2));
        return;
      }
    }
    if (!context.mounted) return;
    final detailResult = await showDialog<(ParamConfigInfo, String?)>(
      context: context,
      useSafeArea: false,
      builder: (ctx) => _ParamConfigDetailDialog(
        info: selected,
        imageBytes: selectedImageBytes,
        service: _paramConfigUploadService,
      ),
    );
    if (detailResult == null || !context.mounted) return;
    final configInfo = detailResult.$1;
    final content = detailResult.$2;
    if (content == null || content.isEmpty) {
      if (context.mounted)
        CustomAlert.showError(context, localizations.paramConfigDownloadFailed);
      return;
    }
    // 方案 D：尽早设置 suppress，确保在 VTOL 确认、参数解析、写入等任何异步操作前生效
    provider.setSuppressLockStateUpdate(true);
    try {
      // 下载success: 记录下载（上传者积分+1，服务器 JSON 的 downloadCount+1；自己下自己不加分）；成功后刷新当前用户积分
      unawaited(ApiService()
          .recordConfigDownload(configInfo.fullPath, configInfo.baseName)
          .then((_) {
        if (screenContext.mounted)
          screenContext.read<AuthProvider>().fetchUser();
      }).catchError((e, st) {
        debugPrint('❌ [recordConfigDownload] failed: $e');
        if (kDebugMode && st != null) debugPrint('$st');
        if (!screenContext.mounted) return;
        final dio = e is DioException ? e : null;
        final statusCode = dio?.response?.statusCode;
        final body = dio?.response?.data;
        final message = (body is Map && body['message'] != null)
            ? body['message'].toString()
            : null;
        if (statusCode == 400 && message != null && message.isNotEmpty) {
          CustomAlert.showWarning(screenContext, message,
              duration: const Duration(seconds: 3));
        } else if (statusCode != 401) {
          CustomAlert.showWarning(screenContext,
              localizations.quickSettingsDownloadCountRecordFailed,
              duration: const Duration(seconds: 2));
        }
      }));

      if (!screenContext.mounted) return;
      if (_shouldShowVtolMismatchConfirmation(
          vehicleType, parameters, configInfo)) {
        final confirmed = await showDialog<bool>(
          context: screenContext,
          builder: (ctx) => AlertDialog(
            contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            titlePadding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            title: Text(localizations.paramConfigDetail),
            content: Text(localizations.paramConfigVtolMismatchMessage),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(localizations.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(localizations.paramConfigImportAnyway),
              ),
            ],
          ),
        );
        if (confirmed != true || !screenContext.mounted) return;
      }

      final parsedParams = _parseParamContent(content);
      if (parsedParams.isEmpty) {
        if (screenContext.mounted)
          CustomAlert.showError(
              screenContext, localizations.paramConfigDownloadFailed);
        return;
      }

      // 导入前过滤：只导入功能/调参配置，拦截个体校准与硬件绑定参数
      // （罗盘/IMU 校准、遥控器与舵机行程、电池分压比、器件 ID、串口/CAN 接线等）
      final filterResult = ParamImportPolicy.filter(
        incoming: parsedParams,
        currentParams: Map<String, double>.from(provider.parameters),
        mode: ParamImportMode.functional,
      );
      debugPrint(
          '🧹 [下载网络配置] 过滤：原始 ${parsedParams.length} → 导入 ${filterResult.acceptedCount}，'
          '跳过 ${filterResult.skippedCount}，分类 ${filterResult.skippedByCategory}');
      if (filterResult.accepted.isEmpty) {
        if (screenContext.mounted) {
          CustomAlert.showWarning(
              screenContext,
              AppText.pick(screenContext,
                  zh: '这份配置只包含校准与硬件设置，没有可导入的功能参数。请在本机重新完成校准。',
                  en: 'This configuration only contains calibration and hardware settings; '
                      'there are no functional parameters to import.'),
              duration: const Duration(seconds: 4));
        }
        return;
      }
      if (filterResult.hasWarning && screenContext.mounted) {
        final proceed = await showDialog<bool>(
          context: screenContext,
          builder: (ctx) => ParamImportFilterPreviewDialog(
            result: filterResult,
            sourceTotal: parsedParams.length,
          ),
        );
        if (proceed != true || !screenContext.mounted) return;
      }
      // 导入前备份本机不可重建的参数（校准值、器件 ID、遥控器/舵机行程、电池系数等），
      // 导入后若出现传感器异常，可用「恢复导入前参数」回退。
      unawaited(ParamSnapshotService.save(
        sourceName: configInfo.baseName,
        currentParams: Map<String, double>.from(provider.parameters),
      ));
      final params = filterResult.accepted;
      // 成功提示带上"跳过多少项"，让用户知道需要在本机重新校准
      final importSuccessMessage = filterResult.skippedCount > 0
          ? '${localizations.paramConfigDownloadSuccess}'
              '${AppText.pick(screenContext, zh: '（已跳过 ${filterResult.skippedCount} 项校准/硬件参数，请在本机重新校准）', en: ' (${filterResult.skippedCount} calibration/hardware parameters skipped, please recalibrate on this vehicle)')}'
          : localizations.paramConfigDownloadSuccess;
      final rootParamsToSet = <String, double>{};
      final otherParams = <String, double>{};
      for (final entry in params.entries) {
        if (ardupilotRootParameters.contains(entry.key)) {
          final currentVal = provider.parameters[entry.key]?.toDouble();
          if (currentVal == null || currentVal != entry.value) {
            rootParamsToSet[entry.key] = entry.value;
          }
        } else {
          otherParams[entry.key] = entry.value;
        }
      }

      if (!screenContext.mounted) return;
      final progressCurrent = ValueNotifier<int>(0);
      final navigator = Navigator.of(screenContext);

      if (rootParamsToSet.isNotEmpty) {
        debugPrint(
            '📥 [下载网络配置] 存在 ${rootParamsToSet.length} 个根参数，先设根参数再重启，剩余 ${otherParams.length} 个待重连后导入');
        if (!screenContext.mounted) return;
        provider.setSuppressAutoParamRequest(true); // 写第二批期间抑制重连后自动拉参
        try {
          await showDialog<bool>(
            context: screenContext,
            barrierDismissible: false,
            builder: (ctx) => DownloadNetworkConfigApplyDialog(
              provider: provider,
              rootParamsToSet: rootParamsToSet,
              otherParams: otherParams,
              saveParametersToEeprom: widget.saveParametersToEeprom,
              importParams: _importParamsFromMap,
              successMessage: importSuccessMessage,
            ),
          );
        } finally {
          provider.setSuppressAutoParamRequest(false);
        }
      } else {
        debugPrint('📥 [下载网络配置] 无根参数或无需变更，一次性导入 ${params.length} 个参数');
        final connectionService = ConnectionService();
        final fcT = provider.resolveMavlinkAutopilotCommandTarget();
        final targetSystem = fcT.$1;
        final targetComponent = fcT.$2;
        final armingRudderResult =
            await ParamImportArmingHelper.suppressArmingRudderBeforeImport(
          connectionService,
          targetSystem,
          targetComponent,
          provider.parameters,
          [params],
        );
        await ParamImportArmingHelper.suppressArmingRequireBeforeImport(
          connectionService,
          targetSystem,
          targetComponent,
          provider.parameters,
          [params],
        );
        // 立即保存，使 ARMING_RUDDER=0 写入 EEPROM，避免后续写参触发飞控重启时从 EEPROM 读出旧值导致真解锁
        if (connectionService.isConnected && screenContext.mounted) {
          await widget.saveParametersToEeprom?.call();
          await Future.delayed(_saveToEepromWaitAfter); // 方案 A：保存后等待再继续
        }
        try {
          final total = params.length;
          if (!screenContext.mounted) return;
          showDialog<void>(
            context: screenContext,
            barrierDismissible: false,
            builder: (ctx) => ValueListenableBuilder<int>(
              valueListenable: progressCurrent,
              builder: (_, current, __) => AlertDialog(
                contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(localizations.paramConfigImportingProgress),
                    const SizedBox(height: 16),
                    LinearProgressIndicator(
                        value: total > 0 ? current / total : null),
                    const SizedBox(height: 8),
                    Text('$current / $total'),
                  ],
                ),
              ),
            ),
          );
          try {
            if (!screenContext.mounted) return;
            await _importParamsFromMap(screenContext, provider, params,
                onProgress: (c, t) {
              progressCurrent.value = c;
            });
          } finally {
            if (navigator.mounted) navigator.pop();
          }
          if (screenContext.mounted && provider.isConnected) {
            await widget.saveParametersToEeprom?.call();
            await Future.delayed(_saveToEepromWaitAfter); // 方案 A：保存后等待再重启
            if (screenContext.mounted) {
              // 导入完成后自动执行二次重启，无需用户确认
              await _rebootAndRefreshParams(
                provider,
                frameTypeName: localizations.downloadParamConfig,
                armingRudderToRestore: armingRudderResult,
                onReconnected: () async {
                  // 重连后执行二次重启，完成时由 _rebootAndRefreshParams 显示成功提示
                  await _rebootAndRefreshParams(
                    provider,
                    frameTypeName: localizations.downloadParamConfig,
                    armingRudderToRestore: armingRudderResult,
                  );
                },
              );
            }
          } else if (screenContext.mounted) {
            final restoreVal =
                armingRudderResult.intended ?? armingRudderResult.original;
            if (restoreVal != null && connectionService.isConnected) {
              await ParamImportArmingHelper.restoreArmingRudderAfterImport(
                  connectionService, targetSystem, targetComponent, restoreVal);
            }
            if (!screenContext.mounted) return;
            CustomAlert.showSuccess(
                screenContext, importSuccessMessage,
                duration: const Duration(seconds: 3));
          }
        } finally {
          // suppress 由外层 finally 统一清除
        }
      }
    } finally {
      provider.setSuppressLockStateUpdate(false);
    }
  }

  /// 解析参数内容为 Map
  Map<String, double> _parseParamContent(String content) {
    final params = <String, double>{};
    for (final line in content.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final comma = trimmed.indexOf(',');
      if (comma <= 0) continue;
      final name = trimmed.substring(0, comma).trim();
      final valueStr = trimmed.substring(comma + 1).trim();
      final value = double.tryParse(valueStr);
      if (name.isNotEmpty && value != null) params[name] = value;
    }
    return params;
  }

  /// 从 Map 导入参数到飞控
  /// [context] 可选，用于 UI 回调；下载网络配置重连后二次导入时可能为 null（仅写参数，不依赖 context）
  /// [onProgress] 可选，汇报进度 (currentIndex, totalCount)
  Future<void> _importParamsFromMap(
    BuildContext? context,
    TelemetryProvider provider,
    Map<String, double> params, {
    void Function(int current, int total)? onProgress,
  }) async {
    if (params.isEmpty) return;
    final total = params.length;
    provider.clearParametersAndStopRefresh();
    _localParameters.clear();
    _localMavType = null;
    int successCount = 0;
    int failCount = 0;
    int index = 0;
    for (final entry in params.entries) {
      onProgress?.call(index, total);
      final ok = await widget.setParameterSync(entry.key, entry.value);
      if (ok) {
        successCount++;
        final existingType = provider.getParameterType(entry.key);
        provider.updateParameter(entry.key, entry.value, existingType ?? 9);
      } else {
        failCount++;
      }
      index++;
      await Future.delayed(const Duration(milliseconds: 50));
    }
    onProgress?.call(total, total);
    provider.resumeParameterRefresh();
    debugPrint('📊 [下载配置导入] 成功 $successCount, 失败 $failCount');
  }

  /// 导入参数内容到飞控（从字符串解析）
  /// [onProgress] 可选，汇报进度 (currentIndex, totalCount)
  Future<void> _importParamContent(
    BuildContext context,
    TelemetryProvider provider,
    String content, {
    void Function(int current, int total)? onProgress,
  }) async {
    final params = _parseParamContent(content);
    await _importParamsFromMap(context, provider, params,
        onProgress: onProgress);
  }

  /// 机架设置
  Widget _buildFrameSettings() {
    // ????????????????
    final parameters = _localParameters.isNotEmpty ? _localParameters : {};
    final mavType = _localMavType;

    return Builder(
      builder: (context) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);

        // ?????????provider?????????
        final rawParameters =
            parameters.isNotEmpty ? parameters : provider.parameters;
        // ??????? Map<String, dynamic>
        final displayParameters =
            rawParameters.map((key, value) => MapEntry(key.toString(), value));
        final displayMavType = mavType ?? provider.telemetryData.mavType;

        _maybeHandleInitialAction(
          context,
          provider,
          displayParameters,
          displayMavType,
        );

        // 与侧边栏菜单一致：优先固件版本与 mavType，避免仅按 FRAME_CLASS 误判（通用下拉里“无人车”=4 会被当成直升机）
        final vt = VehicleTypeDetector.detectVehicleType(
          displayParameters,
          displayMavType,
          firmwareVersion: provider.telemetryData.firmwareVersion,
          firmwareName: provider.telemetryData.firmwareName,
        );

        final Widget frameBody;
        if (vt == VehicleType.copter) {
          frameBody = _buildCopterFrameSelector(context, displayParameters);
        } else if (vt == VehicleType.plane || vt == VehicleType.vtol) {
          frameBody = _buildFixedWingSettings(displayParameters);
        } else if (vt == VehicleType.rover || vt == VehicleType.boat) {
          frameBody = _buildRoverFrameSelector(context, displayParameters);
        } else if (vt == VehicleType.helicopter) {
          frameBody = _buildHelicopterFrameSelector(context, displayParameters);
        } else {
          frameBody = _buildGenericFrameSelector(displayParameters);
        }

        return fcSettingsLazyScroll(
          padding: const EdgeInsets.all(16),
          sections: [
            _buildParamConfigUploadDownloadBar(
              context,
              provider,
              displayParameters,
              displayMavType,
            ),
            const SizedBox(height: 16),
            frameBody,
          ],
        );
      },
    );
  }

  /// 起飞设置状态数据（用于Selector优化性能）
  static Set<String> _getLaunchParamNames() {
    // 起飞设置主要使用TKOFF_、RTL_、LAND_、NAV_等参数
    return {
      'TKOFF_ALT', 'TKOFF_DIST', 'TKOFF_LVL_ALT', 'TKOFF_LVL_PITCH',
      'TKOFF_THR_MAX', 'TKOFF_THR_MINACC',
      // ArduPlane/QuadPlane（固定翼固件）
      'RTL_ALTITUDE', 'RTL_RADIUS', 'RTL_AUTOLAND',
      'TECS_LAND_ARSPD', 'TECS_LAND_THR', 'LAND_PF_ARSPD',
      'WP_LOITER_RAD', 'NAVL1_PERIOD',
      'PTCH_LIM_MAX_DEG', 'PTCH_LIM_MIN_DEG', 'ROLL_LIMIT_DEG',
      // Multirotor（保留兼容）
      'RTL_ALT', 'RTL_LOITER_RAD', 'LAND_SPEED', 'NAV_LOITER_RAD', 'ANGLE_MAX',
    };
  }

  /// 方案 A：构建起飞相关参数值指纹，使刷新后参数值变化时 Selector 能重建，界面与飞控一致
  static String _launchParamValueFingerprint(
      Map<String, dynamic> parameters, Set<String> paramNames) {
    final keys = paramNames.toList()..sort();
    return keys.map((k) => '$k:${parameters[k]}').join('|');
  }

  /// ????????
  Widget _buildLaunchSettings(Map<String, dynamic> parameters,
      {bool? isFixedWing}) {
    // 方案 A：Selector 同时监听参数名集合与参数值指纹，刷新后值变化时重建，界面与飞控一致
    return Selector<TelemetryProvider,
        ({Set<String> names, String valueFingerprint})>(
      selector: (context, provider) {
        final params = provider.parameters;
        final launchParamNames = <String>{};
        for (final paramName in params.keys) {
          if (paramName == 'Q_ENABLE' ||
              paramName.startsWith('TKOFF_') ||
              paramName.startsWith('RTL_') ||
              paramName.startsWith('LAND_') ||
              paramName.startsWith('TECS_LAND_') ||
              paramName.startsWith('NAV_') ||
              paramName == 'WP_LOITER_RAD' ||
              paramName == 'ANGLE_MAX' ||
              paramName.startsWith('PTCH_LIM_') ||
              paramName == 'ROLL_LIMIT_DEG') {
            launchParamNames.add(paramName);
          }
        }
        final valueFingerprint =
            _launchParamValueFingerprint(params, launchParamNames);
        return (names: launchParamNames, valueFingerprint: valueFingerprint);
      },
      shouldRebuild: (prev, next) {
        if (prev.names.length != next.names.length) return true;
        if (prev.names.difference(next.names).isNotEmpty) return true;
        if (next.names.difference(prev.names).isNotEmpty) return true;
        if (prev.valueFingerprint != next.valueFingerprint) return true;
        return false;
      },
      builder: (context, launchData, child) {
        // 从provider获取参数值；展示用 merged = 飞控参数 + 待保存（与垂起一致）
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final parameters = provider.parameters;
        final merged = Map<String, dynamic>.from(parameters);
        for (final e in _pendingLaunchParameters.entries) {
          merged[e.key] = e.value;
        }
        final localizations = AppLocalizations.of(context)!;

        // ?parameter_metadata.json???????
        final paramMetadata = ParameterMetadataService.instance;

        // ?????????????
        // TKOFF_* ????????????????
        // ???????isFixedWing?????????parameters???
        final bool isFixedWingValue = isFixedWing ??
            (parameters['FRAME_CLASS']?.toInt() == 2); // FRAME_CLASS = 2 ????

        // ??????????????????
        if (isFixedWingValue && _launchSettingsControllers.isEmpty) {
          _initLaunchSettingsControllers(context, merged);
        }

        // ????????????????????????????????????????
        // ?? postFrameCallback ????????????????? build ????????
        if (_launchSettingsControllers.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _launchSettingsControllers.isNotEmpty) {
              _updateLaunchSettingsFromParameters(context, parameters);
            }
          });
        }

        // ????????????ArduPilot?????
        final allLaunchSettings = [
          // ?????????????
          {
            'paramName': 'TKOFF_ALT',
            'label': localizations.takeoffAltitude,
            'unit': localizations.meters,
            'description': localizations.takeoffAltitudeDescription,
            'fixedWingOnly': true
          },
          {
            'paramName': 'TKOFF_DIST',
            'label': localizations.takeoffDistance,
            'unit': localizations.meters,
            'description': localizations.takeoffDistanceDescription,
            'fixedWingOnly': true
          },
          {
            'paramName': 'TKOFF_LVL_ALT',
            'label': localizations.takeoffLevelAltitude,
            'unit': localizations.meters,
            'description': localizations.takeoffLevelAltitudeDescription,
            'fixedWingOnly': true
          },
          {
            'paramName': 'TKOFF_LVL_PITCH',
            'label': localizations.takeoffLevelPitch,
            'unit': localizations.degrees,
            'description': localizations.takeoffLevelPitchDescription,
            'fixedWingOnly': true
          },
          {
            'paramName': 'TKOFF_THR_MAX',
            'label': localizations.takeoffMaxThrottle,
            'unit': localizations.percent,
            'description': localizations.takeoffMaxThrottleDescription,
            'fixedWingOnly': true
          },
          // ArduPlane: TKOFF_THR_MINACC 单位为 m/s/s
          {
            'paramName': 'TKOFF_THR_MINACC',
            'label': localizations.takeoffMinAcceleration,
            'unit': 'm/s²',
            'description': localizations.takeoffMinAccelerationDescription,
            'fixedWingOnly': true
          },

          // RTL（固定翼 vs 多旋翼参数名不同）
          {
            'paramName': 'RTL_ALTITUDE',
            'label': localizations.rtlAltitude,
            'unit': localizations.meters,
            'description': localizations.rtlAltitudeDescription,
            'fixedWingOnly': true
          },
          {
            'paramName': 'RTL_ALT',
            'label': localizations.rtlAltitude,
            'unit': localizations.centimeters,
            'description': localizations.rtlAltitudeDescription,
            'multirotorOnly': true
          },

          {
            'paramName': 'RTL_AUTOLAND',
            'label': localizations.autoLand,
            'unit': '',
            'description': localizations.autoLandDescription,
            'fixedWingOnly': true
          },

          // LAND（固定翼没有LAND_SPEED，使用TECS_LAND_* 控制降落进近）
          {
            'paramName': 'TECS_LAND_ARSPD',
            'label': localizations.descentSpeed,
            'unit': localizations.metersPerSecond,
            'description': localizations.descentSpeedDescription,
            'fixedWingOnly': true
          },
          {
            'paramName': 'TECS_LAND_THR',
            'label': '${localizations.descentSpeed}(TECS_LAND_THR)',
            'unit': localizations.percent,
            'description': AppText.ui('无空速计时用于降落进近的油门百分比（-1表示禁用，改用TECS_LAND_ARSPD）'),
            'fixedWingOnly': true
          },
          {
            'paramName': 'LAND_PF_ARSPD',
            'label': AppText.ui('预拉平空速'),
            'unit': localizations.metersPerSecond,
            'description': AppText.ui('LAND预拉平阶段目标空速（0禁用）'),
            'fixedWingOnly': true
          },

          // RTL_LOITER_RAD（多旋翼） / RTL_RADIUS（固定翼）
          {
            'paramName': 'RTL_RADIUS',
            'label': localizations.rtlLoiterRadius,
            'unit': localizations.meters,
            'description': localizations.rtlLoiterRadiusDescription,
            'fixedWingOnly': true
          },
          {
            'paramName': 'RTL_LOITER_RAD',
            'label': localizations.rtlLoiterRadius,
            'unit': localizations.centimeters,
            'description': localizations.rtlLoiterRadiusDescription,
            'fixedWingOnly': false,
            'multirotorOnly': true
          },

          // Loiter半径（固定翼 vs 多旋翼参数名不同）
          {
            'paramName': 'WP_LOITER_RAD',
            'label': localizations.loiterRadius,
            'unit': localizations.meters,
            'description': localizations.loiterRadiusDescription,
            'fixedWingOnly': true
          },
          {
            'paramName': 'NAV_LOITER_RAD',
            'label': localizations.loiterRadius,
            'unit': localizations.metersOrCentimeters,
            'description': localizations.loiterRadiusDescription,
            'fixedWingOnly': false
          },

          {
            'paramName': 'NAVL1_PERIOD',
            'label': localizations.navL1Period,
            'unit': localizations.secondsUnit,
            'description': localizations.navL1PeriodDescription,
            'fixedWingOnly': true
          },
          // 多旋翼最大倾角（固定翼不存在该参数）
          {
            'paramName': 'ANGLE_MAX',
            'label': localizations.angleMax,
            'unit': localizations.degrees,
            'description': localizations.angleMaxDescription,
            'multirotorOnly': true
          },
          {
            'paramName': 'PTCH_LIM_MAX_DEG',
            'label': localizations.maxPitchAngle,
            'unit': localizations.degrees,
            'description': localizations.maxPitchAngleDescription,
            'fixedWingOnly': true
          },
          {
            'paramName': 'PTCH_LIM_MIN_DEG',
            'label': localizations.minPitchAngle,
            'unit': localizations.degrees,
            'description': localizations.minPitchAngleDescription,
            'fixedWingOnly': true
          },
          {
            'paramName': 'ROLL_LIMIT_DEG',
            'label': localizations.maxRollAngle,
            'unit': localizations.degrees,
            'description': localizations.maxRollAngleDescription,
            'fixedWingOnly': true
          },
          // 失速预防：开关 + 失速空速（ArduPlane，固定翼专用）
          {
            'paramName': 'STALL_PREVENTION',
            'label': AppText.tr('失速预防开关', 'Stall Prevention'),
            'unit': '',
            'description': AppText.tr(
                '在横滚限制模式下启用基于低空速的横滚角限制，需正确设置最小空速',
                'Enable low-airspeed roll limits in roll-limiting modes; requires correct minimum airspeed'),
            'fixedWingOnly': true
          },
          {
            'paramName': 'AIRSPEED_STALL',
            'label': AppText.tr('失速空速', 'Stall Airspeed'),
            'unit': localizations.metersPerSecond,
            'description': AppText.tr(
                '失速基准空速，用于计算转弯最小空速；设为 0 则按最小空速估算',
                'Stall airspeed used to compute minimum airspeed while banking; 0 = assume minimum airspeed'),
            'fixedWingOnly': true
          },
        ];

        // ???????????????????????????????????????
        final launchSettings = allLaunchSettings.where((setting) {
          final fixedWingOnly = setting['fixedWingOnly'] as bool? ?? false;
          final multirotorOnly = setting['multirotorOnly'] as bool? ?? false;
          // ???????????????????
          if (fixedWingOnly && !isFixedWingValue) {
            return false;
          }
          // ???????????????????
          if (multirotorOnly && isFixedWingValue) {
            return false;
          }
          // ???????????????????????????????
          return true;
        }).toList();

        // ???????????????????
        if (launchSettings.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 48,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    AppLocalizations.of(context)!.noParameterData,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            final screenWidth = MediaQuery.of(context).size.width;

            // ????????????????
            final itemsPerRow =
                FcSettingsUi.itemsPerRowForWidth(screenWidth, context);

            // ???????
            final takeoffParams = launchSettings
                .where((s) => s['paramName'].toString().startsWith('TKOFF_'))
                .map((setting) {
              final paramName = setting['paramName'] as String;
              final paramInfo = paramMetadata.getParameterInfo(paramName,
                  locale: Localizations.localeOf(context));
              final displayName = paramInfo['displayName'] ?? '';
              final desc = (displayName.isEmpty ||
                      displayName == localizations.parameterDescription)
                  ? (setting['description'] as String)
                  : displayName;
              return {
                'paramName': paramName,
                'label': setting['label'] as String,
                'unit': setting['unit'] as String,
                'description': desc,
              };
            }).toList();

            final rtlParams = launchSettings
                .where((s) => s['paramName'].toString().startsWith('RTL_'))
                .map((setting) {
              final paramName = setting['paramName'] as String;
              final paramInfo = paramMetadata.getParameterInfo(paramName,
                  locale: Localizations.localeOf(context));
              final displayName = paramInfo['displayName'] ?? '';
              final desc = (displayName.isEmpty ||
                      displayName == localizations.parameterDescription)
                  ? (setting['description'] as String)
                  : displayName;
              return {
                'paramName': paramName,
                'label': setting['label'] as String,
                'unit': setting['unit'] as String,
                'description': desc,
              };
            }).toList();

            final landParams = launchSettings.where((s) {
              final name = s['paramName'].toString();
              return name.startsWith('LAND_') || name.startsWith('TECS_LAND_');
            }).map((setting) {
              final paramName = setting['paramName'] as String;
              final paramInfo = paramMetadata.getParameterInfo(paramName,
                  locale: Localizations.localeOf(context));
              final displayName = paramInfo['displayName'] ?? '';
              final desc = (displayName.isEmpty ||
                      displayName == localizations.parameterDescription)
                  ? (setting['description'] as String)
                  : displayName;
              return {
                'paramName': paramName,
                'label': setting['label'] as String,
                'unit': setting['unit'] as String,
                'description': desc,
              };
            }).toList();

            final otherParams = launchSettings.where((s) {
              final name = s['paramName'].toString();
              return !name.startsWith('TKOFF_') &&
                  !name.startsWith('RTL_') &&
                  !name.startsWith('LAND_') &&
                  !name.startsWith('TECS_LAND_');
            }).map((setting) {
              final paramName = setting['paramName'] as String;
              final paramInfo = paramMetadata.getParameterInfo(paramName,
                  locale: Localizations.localeOf(context));
              final displayName = paramInfo['displayName'] ?? '';
              final desc = (displayName.isEmpty ||
                      displayName == localizations.parameterDescription)
                  ? (setting['description'] as String)
                  : displayName;
              return {
                'paramName': paramName,
                'label': setting['label'] as String,
                'unit': setting['unit'] as String,
                'description': desc,
              };
            }).toList();

            return Stack(
              children: [
                KeyedSubtree(
                  key: ValueKey('launch_$_launchRefreshTick'),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      border: Border.all(
                        color: Theme.of(context)
                            .colorScheme
                            .outlineVariant
                            .withValues(alpha: 0.3),
                        width: 1,
                      ),
                    ),
                    child: fcSettingsLazyScroll(
                      padding: EdgeInsets.zero,
                      physics: _launchNamedRefreshBusy
                          ? const NeverScrollableScrollPhysics()
                          : const ClampingScrollPhysics(),
                      sections: [
                        Row(
                          children: [
                            Icon(Icons.flight_takeoff,
                                color: Theme.of(context).colorScheme.onSurface,
                                size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                localizations.launchSettings,
                                style: TextStyle(
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: provider.isConnected &&
                                      !_launchNamedRefreshBusy
                                  ? () async {
                                      await _refreshLaunchParametersFromFc();
                                    }
                                  : null,
                              child: Text(localizations.refresh),
                            ),
                            TextButton(
                              onPressed: (_pendingLaunchParameters.isEmpty ||
                                      _isSavingLaunchParameters ||
                                      _launchNamedRefreshBusy)
                                  ? null
                                  : () async {
                                      await _savePendingLaunchParameters();
                                    },
                              child: Text(localizations.save),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (isFixedWingValue) ...[
                          _buildQEnableSwitchCard(
                            parameters: merged,
                            localizations: localizations,
                            provider: provider,
                          ),
                          const SizedBox(height: 16),
                        ],
                        // 1. ????
                        if (takeoffParams.isNotEmpty) ...[
                          _buildLaunchParameterGroupSection(
                            title: localizations.takeoffSettings,
                            params: takeoffParams,
                            itemsPerRow: itemsPerRow,
                            parameters: merged,
                            isFixedWing: isFixedWingValue,
                          ),
                          const SizedBox(height: 16),
                        ],
                        // 2. ????
                        if (rtlParams.isNotEmpty) ...[
                          _buildLaunchParameterGroupSection(
                            title: localizations.rtlSettings,
                            params: rtlParams,
                            itemsPerRow: itemsPerRow,
                            parameters: merged,
                            isFixedWing: isFixedWingValue,
                          ),
                          const SizedBox(height: 16),
                        ],
                        // 3. ????
                        if (landParams.isNotEmpty) ...[
                          _buildLaunchParameterGroupSection(
                            title: localizations.landingSettings,
                            params: landParams,
                            itemsPerRow: itemsPerRow,
                            parameters: merged,
                            isFixedWing: isFixedWingValue,
                          ),
                          const SizedBox(height: 16),
                        ],
                        // 4. ????
                        if (otherParams.isNotEmpty)
                          _buildLaunchParameterGroupSection(
                            title: localizations.otherSettings,
                            params: otherParams,
                            itemsPerRow: itemsPerRow,
                            parameters: merged,
                            isFixedWing: isFixedWingValue,
                          ),
                      ],
                    ),
                  ),
                ),
                _buildQuickNamedRefreshOverlay(context, forLaunch: true),
              ],
            );
          },
        );
      },
    );
  }

  /// 固定翼设置顶部的垂起开关卡片（Q_ENABLE，左右滑动开关，设置后弹窗提示重启并可选立即重启）
  Widget _buildQEnableSwitchCard({
    required Map<String, dynamic> parameters,
    required AppLocalizations localizations,
    required TelemetryProvider provider,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final qEnable = parameters['Q_ENABLE']?.toInt() ?? 0;
    final isOn = qEnable == 1;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.surface,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.outlineVariant.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              localizations.qEnableSwitchLabel,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Switch(
            value: isOn,
            onChanged: (bool value) async {
              FocusScope.of(context).unfocus();
              final success =
                  await widget.setParameterSync('Q_ENABLE', value ? 1.0 : 0.0);
              if (!mounted) return;
              if (!success) {
                CustomAlert.showError(
                    context, localizations.rebootCommandFailed);
                return;
              }
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(localizations.confirmReboot),
                  content: Text(localizations.qEnableRestartPrompt),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text(localizations.cancel),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(localizations.rebootFlightController),
                    ),
                  ],
                ),
              );
              if (confirmed == true && mounted) {
                await _rebootAndRefreshParams(provider,
                    frameTypeName: localizations.launchSettings);
              }
            },
          ),
        ],
      ),
    );
  }

  /// 执行重启飞控并在重连后刷新参数（供垂起开关等设置后使用）
  /// [onReconnected] 可选，重连成功后执行（如自动导入剩余参数）
  /// [armingRudderToRestore] 写参前屏蔽 ARMING_RUDDER 的恢复值，流程结束时恢复
  /// ARMING_REQUIRE 导入期间强制为 1，导入后不恢复（始终保留为 1）
  Future<void> _rebootAndRefreshParams(
    TelemetryProvider provider, {
    String? frameTypeName,
    Future<void> Function()? onReconnected,
    ({double? original, double? intended})? armingRudderToRestore,
  }) async {
    final screenContext = context;
    final connectionService = ConnectionService();
    if (!connectionService.isConnected) {
      if (screenContext.mounted) {
        final localizations = AppLocalizations.of(screenContext)!;
        CustomAlert.showError(
            screenContext, localizations.notConnectedCannotReboot);
      }
      return;
    }
    final wasConnected = connectionService.isConnected;
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;
    final result = await MavlinkCommandBuilder.sendRebootCommand(
      connectionService,
      targetSystem,
      targetComponent,
    );
    if (!result) {
      if (screenContext.mounted) {
        final localizations = AppLocalizations.of(screenContext)!;
        CustomAlert.showError(screenContext, localizations.rebootCommandFailed);
      }
      return;
    }
    if (screenContext.mounted) {
      final localizations = AppLocalizations.of(screenContext)!;
      CustomAlert.showSuccess(
        screenContext,
        localizations.parameterRebootCommandSentAutoLoad,
        duration: const Duration(seconds: 3),
      );
    }
    final name = frameTypeName ??
        (screenContext.mounted
            ? AppLocalizations.of(screenContext)!.launchSettings
            : '');
    await _waitForRebootComplete(provider, wasConnected, name,
        onReconnected: onReconnected,
        armingRudderToRestore: armingRudderToRestore);
  }

  /// ???????????????????
  Widget _buildLaunchParameterGroupSection({
    required String title,
    required List<Map<String, dynamic>> params,
    required int itemsPerRow,
    required Map<String, dynamic> parameters,
    required bool isFixedWing,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.surface,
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
            title,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 12.0;
              final totalSpacing = spacing * (itemsPerRow - 1);
              final availableWidth = constraints.maxWidth - totalSpacing;
              final itemWidth = availableWidth / itemsPerRow;

              final rows = <List<Map<String, dynamic>>>[];
              for (int i = 0; i < params.length; i += itemsPerRow) {
                final end = (i + itemsPerRow < params.length)
                    ? i + itemsPerRow
                    : params.length;
                rows.add(params.sublist(i, end));
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: rows.map((row) {
                  return Padding(
                    padding: EdgeInsets.only(
                        bottom:
                            rows.indexOf(row) < rows.length - 1 ? spacing : 0),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: List.generate(itemsPerRow, (index) {
                          if (index < row.length) {
                            final setting = row[index];
                            final isLastInRow = index == row.length - 1;

                            return Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: isLastInRow ? 0 : spacing,
                                ),
                                child: _buildLaunchParameterCard(
                                  paramName: setting['paramName'] as String,
                                  label: setting['label'] as String,
                                  unit: setting['unit'] as String,
                                  description: setting['description'] as String,
                                  parameters: parameters,
                                  isFixedWing: isFixedWing,
                                ),
                              ),
                            );
                          } else {
                            return Expanded(child: const SizedBox());
                          }
                        }),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  /// ????????????????
  Widget _buildLaunchParameterCard({
    required String paramName,
    required String label,
    required String unit,
    required String description,
    required Map<String, dynamic> parameters,
    required bool isFixedWing,
  }) {
    final controller = _launchSettingsControllers[paramName];
    final focusNode = _launchSettingsFocusNodes[paramName];

    if (controller == null || focusNode == null) {
      return const SizedBox.shrink();
    }
    // 使用传入的 parameters（merged = 待保存 ?? 飞控），与垂起一致
    double defaultValue = 0.0;
    switch (paramName) {
      case 'RTL_ALTITUDE':
      case 'RTL_ALT':
        defaultValue = 100.0;
        break;
      case 'RTL_AUTOLAND':
        defaultValue = 0.0;
        break;
      case 'RTL_RADIUS':
      case 'RTL_LOITER_RAD':
        defaultValue = 0.0;
        break;
      case 'TECS_LAND_ARSPD':
        defaultValue = 10.0;
        break;
      case 'TECS_LAND_THR':
        defaultValue = -1.0;
        break;
      case 'LAND_PF_ARSPD':
        defaultValue = 0.0;
        break;
      case 'WP_LOITER_RAD':
        defaultValue = 80.0;
        break;
      case 'NAV_LOITER_RAD':
        defaultValue = 200.0;
        break;
      default:
        defaultValue = 0.0;
    }
    final currentValue = parameters[paramName]?.toDouble() ?? defaultValue;

    return Builder(
      builder: (context) {
        final localizations = AppLocalizations.of(context)!;
        final ColorScheme glass = Theme.of(context).colorScheme;
        String displayUnit;
        if (paramName == 'NAV_LOITER_RAD' &&
            unit == localizations.metersOrCentimeters) {
          displayUnit = (isFixedWing == true)
              ? localizations.meters
              : localizations.centimeters;
        } else if (paramName == 'WP_LOITER_RAD' &&
            unit == localizations.metersOrCentimeters) {
          displayUnit = localizations.meters;
        } else {
          displayUnit = unit;
        }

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
            mainAxisSize: MainAxisSize.max,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            color: glass.onSurface,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (displayUnit.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Text(
                          '($displayUnit)',
                          style: TextStyle(
                            color: glass.onSurfaceVariant,
                            fontSize: AgcType.bodySmall,
                            fontWeight: FontWeight.normal,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '($paramName)',
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: 11,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: _buildLaunchParameterInput(
                  paramName: paramName,
                  currentValue: currentValue,
                  displayValue: currentValue,
                  unit: unit,
                  isFixedWing: isFixedWing,
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Tooltip(
                  message: description,
                  child: Text(
                    description,
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: AgcType.micro,
                      height: 1.3,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// ??????????2??????????+??+?????????
  Widget _buildLaunchParameterRow({
    required String paramName,
    required String label,
    required String unit,
    required String description,
    required Map<String, dynamic> parameters,
    bool? isFixedWing,
  }) {
    // ??????????_initLaunchSettingsControllers?????
    double defaultValue = 0.0;
    switch (paramName) {
      case 'RTL_ALTITUDE':
      case 'RTL_ALT':
        defaultValue = 100.0; // ?????100?
        break;
      case 'RTL_AUTOLAND':
        defaultValue = 0.0; // ????
        break;
      case 'RTL_RADIUS':
        defaultValue = 0.0;
        break;
      case 'TECS_LAND_ARSPD':
        defaultValue = 10.0;
        break;
      case 'TECS_LAND_THR':
        defaultValue = -1.0;
        break;
      case 'LAND_PF_ARSPD':
        defaultValue = 0.0;
        break;
      case 'WP_LOITER_RAD':
        defaultValue = 80.0;
        break;
      default:
        defaultValue = 0.0;
    }
    final currentValue = parameters[paramName]?.toDouble() ?? defaultValue;
    // ???????????????
    String displayUnit;
    double displayValue;
    return Builder(
      builder: (context) {
        final localizations = AppLocalizations.of(context)!;
        final ColorScheme glass = Theme.of(context).colorScheme;
        // ???????????????????
        // ????NAV_LOITER_RAD??????/?????????
        if (paramName == 'NAV_LOITER_RAD' &&
            unit == localizations.metersOrCentimeters) {
          displayUnit = (isFixedWing == true)
              ? localizations.meters
              : localizations.centimeters;
        } else if (paramName == 'WP_LOITER_RAD' &&
            unit == localizations.metersOrCentimeters) {
          displayUnit = localizations.meters;
        } else {
          displayUnit = unit;
        }
        displayValue = currentValue;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: Colors.white.withOpacity(0.2),
              width: 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ???????+??+???
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                label,
                                style: TextStyle(
                                  color: glass.onSurface,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '($displayUnit)',
                              style: TextStyle(
                                color: glass.onSurfaceVariant,
                                fontSize: AgcType.bodySmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '($paramName)',
                          style: TextStyle(
                            color: glass.onSurfaceVariant,
                            fontSize: 11,
                            fontWeight: FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _buildLaunchParameterInput(
                      paramName: paramName,
                      currentValue: currentValue,
                      displayValue: displayValue,
                      unit: unit,
                      isFixedWing: isFixedWing,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              // ???????
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.only(top: 28), // ??????
                  child: Text(
                    description,
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: AgcType.bodySmall,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// ??????????????????????????????????
  Widget _buildLaunchParameterInput({
    required String paramName,
    required double currentValue,
    required double displayValue,
    required String unit,
    bool? isFixedWing,
  }) {
    // ???????
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final mavType = provider.telemetryData.mavType;
    final languageProvider =
        Provider.of<LanguageProvider>(context, listen: false);
    final locale = languageProvider.locale;

    // 失速预防开关：0=关闭 / 1=开启，用 Switch 渲染（value 走 merged，写值走待保存队列）
    if (paramName == 'STALL_PREVENTION') {
      return Switch(
        value: currentValue == 1.0,
        onChanged: (bool value) {
          final numValue = value ? 1.0 : 0.0;
          // 同步 controller 文本，使 AI 助手上下文拿到的也是开关当前值
          _launchSettingsControllers[paramName]?.text =
              _formatLaunchDisplayValue(numValue);
          _onLaunchValueChanged(paramName, numValue);
        },
      );
    }

    final metadata = ParameterMetadataService.instance.getParameterMetadata(
      paramName,
      mavType: mavType,
      locale: locale,
    );

    // ????????????? ParameterInputWidget
    if (!_forceTextInputParams.contains(paramName) &&
        metadata != null &&
        ((metadata.enumValues != null && metadata.enumValues!.isNotEmpty) ||
            (metadata.bitmaskOptions != null &&
                metadata.bitmaskOptions!.isNotEmpty))) {
      return ParameterInputWidget(
        paramName: paramName,
        paramValue: currentValue,
        metadata: metadata,
        onChanged: (newValue) {
          _onLaunchValueChanged(
              paramName,
              newValue is num
                  ? newValue.toDouble()
                  : (double.tryParse(newValue.toString()) ?? 0.0));
        },
        enabled: true,
      );
    }

    // ?????????
    return Builder(
      builder: (context) {
        final localizations = AppLocalizations.of(context)!;
        final controller = _launchSettingsControllers.putIfAbsent(
          paramName,
          () => TextEditingController(
            text: _formatLaunchDisplayValue(displayValue),
          ),
        );
        final focusNode = _launchSettingsFocusNodes.putIfAbsent(
          paramName,
          () => FocusNode(),
        );

        // 在 build 之后添加监听器，避免 Android 上在 build 阶段添加 FocusNode 监听导致点击输入框崩溃/键盘不弹出
        if (!_launchSettingsFocusListenersAdded.contains(paramName)) {
          _launchSettingsFocusListenersAdded.add(paramName);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            focusNode.addListener(() {
              if (focusNode.hasFocus) {
                SettingsInputFocusScope.hasFocus.value = true;
              } else {
                _commitLaunchParameterInput(
                    paramName, controller, displayValue);
                _updateSettingsInputFocusScope();
              }
            });
          });
        }

        return TextField(
          controller: controller,
          focusNode: focusNode,
          style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface, fontSize: 14),
          decoration: InputDecoration(
            hintText: localizations.inputValue,
            hintStyle: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(
                  color: Theme.of(context)
                      .colorScheme
                      .outlineVariant
                      .withValues(alpha: 0.3)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(
                  color: Theme.of(context)
                      .colorScheme
                      .outlineVariant
                      .withValues(alpha: 0.3)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: AgcStatus.info, width: 2),
            ),
            filled: true,
            fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            isDense: false,
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onSubmitted: (_) {
            _commitLaunchParameterInput(paramName, controller, displayValue);
          },
          onEditingComplete: () {
            _commitLaunchParameterInput(paramName, controller, displayValue);
          },
        );
      },
    );
  }

  /// ???????????????????????
  @Deprecated('Use _buildLaunchParameterRow instead')
  Widget _buildLaunchInputField({
    required String label,
    required String paramName,
    required String hint,
    required Map<String, dynamic> parameters,
  }) {
    final currentValue = parameters[paramName]?.toDouble() ?? 0.0;

    return _LaunchInputFieldWidget(
      label: label,
      hint: hint,
      currentValue: currentValue,
      controller: _launchSettingsControllers.putIfAbsent(
        paramName,
        () => TextEditingController(
          text: _formatLaunchDisplayValue(currentValue),
        ),
      ),
      focusNode: _launchSettingsFocusNodes.putIfAbsent(
        paramName,
        () => FocusNode(),
      ),
      onSave: (value) => _saveLaunchParameter(paramName, value),
    );
  }

  /// 方案 A：构建垂起相关参数值指纹，使刷新后参数值变化时 Selector 能重建，界面与飞控一致
  static String _vtolParamValueFingerprint(
      Map<String, dynamic> parameters, Set<String> paramNames) {
    final keys = paramNames.toList()..sort();
    return keys.map((k) => '$k:${parameters[k]}').join('|');
  }

  /// ?????????????????????????
  Widget _buildVtolSettings(Map<String, dynamic> parameters) {
    // 方案 A：Selector 同时监听参数名集合与参数值指纹，刷新后值变化时重建，界面与飞控一致
    return Selector<TelemetryProvider,
        ({Set<String> names, String valueFingerprint})>(
      selector: (context, provider) {
        final params = provider.parameters;
        final vtolParamNames = <String>{};
        for (final paramName in params.keys) {
          if (paramName.startsWith('Q_')) {
            vtolParamNames.add(paramName);
          }
        }
        final valueFingerprint =
            _vtolParamValueFingerprint(params, vtolParamNames);
        return (names: vtolParamNames, valueFingerprint: valueFingerprint);
      },
      shouldRebuild: (prev, next) {
        if (prev.names.length != next.names.length) return true;
        if (prev.names.difference(next.names).isNotEmpty) return true;
        if (next.names.difference(prev.names).isNotEmpty) return true;
        if (prev.valueFingerprint != next.valueFingerprint) return true;
        return false;
      },
      builder: (context, vtolData, child) {
        // 从 provider 获取参数，与 PID 一致：显示值 = 待保存 ?? 飞控参数
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final parameters = provider.parameters;
        final merged = Map<String, dynamic>.from(parameters);
        for (final e in _pendingVtolParameters.entries) {
          merged[e.key] = e.value;
        }

        // ?????????
        if (_vtolSettingsControllers.isEmpty) {
          _initVtolSettingsControllers(merged);
        }

        // ????????????????????????????????????????
        // 防止频繁更新：只在未调度时添加回调（从 parameters 同步到 controller，与 PID 刷新一致）
        if (_vtolSettingsControllers.isNotEmpty &&
            !_vtolSettingsUpdateScheduled) {
          _vtolSettingsUpdateScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _vtolSettingsUpdateScheduled = false;
            if (mounted && _vtolSettingsControllers.isNotEmpty) {
              _updateVtolSettingsFromParameters(merged);
            }
          });
        }

        final localizations = AppLocalizations.of(context)!;
        final screenWidth = MediaQuery.of(context).size.width;

        // ????????????????
        // ??????(<480)??1????(480-600)??2????(600-900)??3?
        // ??????(>900)??4?
        final itemsPerRow =
            FcSettingsUi.itemsPerRowForWidth(screenWidth, context);

        // ????????????????
        // 1. ????
        final tiltParams = [
          {
            'paramName': 'Q_TILT_ENABLE',
            'label': AppText.tr('倾转功能使能', 'Tilt Enable'),
            'unit': '',
            'description': AppText.tr(
                '倾转机构总开关，关闭后倾转舵机不工作；修改后需重启飞控',
                'Master switch for the tilt mechanism; tilt servos are inactive when off; requires reboot'),
          },
          {
            'paramName': 'Q_TILT_MAX',
            'label': localizations.maxTiltAngle,
            'unit': localizations.degrees,
            'description': localizations.maxTiltAngleDescription
          },
          {
            'paramName': 'Q_TILT_RATE_UP',
            'label': localizations.tiltRateUp,
            'unit': localizations.degreesPerSecond,
            'description': localizations.tiltRateUpDescription
          },
          {
            'paramName': 'Q_TILT_RATE_DN',
            'label': localizations.tiltRateDown,
            'unit': localizations.degreesPerSecond,
            'description': localizations.tiltRateDownDescription
          },
          {
            'paramName': 'Q_TILT_YAW_ANGLE',
            'label': localizations.tiltYawAngle,
            'unit': localizations.degrees,
            'description': localizations.tiltYawAngleDescription
          },
          {
            'paramName': 'Q_TILT_MASK',
            'label': localizations.tiltMask,
            'unit': '',
            'description': localizations.tiltMaskDescription
          },
          {
            'paramName': 'Q_TILT_TYPE',
            'label': localizations.tiltType,
            'unit': '',
            'description': localizations.tiltTypeDescription
          },
        ];

        // 2. ????
        final transitionParams = [
          {
            'paramName': 'Q_TRANSITION_MS',
            'label': localizations.transitionTime,
            'unit': localizations.milliseconds,
            'description': localizations.transitionTimeDescription
          },
          {
            'paramName': 'Q_BACKTRANS_MS',
            'label': localizations.backTransitionTime,
            'unit': localizations.milliseconds,
            'description': localizations.backTransitionTimeDescription
          },
          {
            'paramName': 'Q_TRAN_PIT_MAX',
            'label': localizations.transitionMaxPitch,
            'unit': localizations.degrees,
            'description': localizations.transitionMaxPitchDescription
          },
          {
            'paramName': 'Q_TRANS_DECEL',
            'label': localizations.transitionDeceleration,
            'unit': 'm/s²',
            'description': localizations.transitionDecelerationDescription
          },
          // Q_M_SPEED, Q_FW_SPEED, Q_FW_ALT_MIN 在官方 ArduPlane 参数表中不存在，已移除
          {
            'paramName': 'Q_VFWD_ALT',
            'label': localizations.verticalForwardAltitude,
            'unit': localizations.meters,
            'description': localizations.verticalForwardAltitudeDescription
          },
          {
            'paramName': 'Q_VFWD_GAIN',
            'label': localizations.verticalForwardGain,
            'unit': '',
            'description': localizations.verticalForwardGainDescription
          },
        ];

        // 3. ????
        final assistParams = [
          {
            'paramName': 'Q_ASSIST_ANGLE',
            'label': localizations.assistAngle,
            'unit': localizations.degrees,
            'description': localizations.assistAngleDescription
          },
          {
            'paramName': 'Q_ASSIST_SPEED',
            'label': localizations.assistSpeed,
            'unit': localizations.metersPerSecond,
            'description': localizations.assistSpeedDescription
          },
          {
            'paramName': 'Q_ASSIST_ALT',
            'label': localizations.assistAltitude,
            'unit': localizations.meters,
            'description': localizations.assistAltitudeDescription
          },
          {
            'paramName': 'Q_ASSIST_DELAY',
            'label': localizations.assistDelay,
            'unit': localizations.secondsUnit,
            'description': localizations.assistDelayDescription
          },
        ];

        // 4. ????
        final landParams = [
          // Q_LAND_SPEED、Q_LAND_ANGLE 在官方 apm.pdef_ArduPlane.xml 中无独立定义，已移除
          {
            'paramName': 'Q_LAND_FINAL_SPD',
            'label': localizations.finalLandSpeed,
            'unit': localizations.metersPerSecond,
            'description': localizations.finalLandSpeedDescription
          },
          {
            'paramName': 'Q_LAND_FINAL_ALT',
            'label': localizations.finalLandAltitude,
            'unit': localizations.meters,
            'description': localizations.finalLandAltitudeDescription
          },
          {
            'paramName': 'Q_LAND_ALTCHG',
            'label': localizations.landAltitudeChangeRate,
            'unit': localizations.meters,
            'description': localizations.landAltitudeChangeRateDescription
          },
          {
            'paramName': 'Q_LAND_ICE_CUT',
            'label': localizations.landIceCut,
            'unit': '',
            'description': localizations.landIceCutDescription
          },
        ];

        // 5. ????
        final motorParams = [
          {
            'paramName': 'Q_M_SPIN_ARM',
            'label': localizations.idleAfterArm,
            'unit': '',
            'description': localizations.idleAfterArmDescription
          },
          {
            'paramName': 'Q_M_SPIN_MIN',
            'label': localizations.motorMinSpeed,
            'unit': '',
            'description': localizations.motorMinSpeedDescription
          },
          {
            'paramName': 'Q_M_SPIN_MAX',
            'label': localizations.motorMaxSpeed,
            'unit': '',
            'description': localizations.motorMaxSpeedDescription
          },
          {
            'paramName': 'Q_M_THST_HOVER',
            'label': localizations.hoverThrottle,
            'unit': '',
            'description': localizations.hoverThrottleDescription
          },
          {
            'paramName': 'Q_M_HOVER_LEARN',
            'label': localizations.hoverLearnTime,
            'unit': '',
            'description': localizations.hoverLearnTimeDescription
          },
          {
            'paramName': 'Q_M_PWM_MIN',
            'label': localizations.motorMinPwm,
            'unit': '',
            'description': localizations.motorMinPwmDescription
          },
          {
            'paramName': 'Q_M_PWM_MAX',
            'label': localizations.motorMaxPwm,
            'unit': '',
            'description': localizations.motorMaxPwmDescription
          },
          {
            'paramName': 'Q_M_PWM_TYPE',
            'label': localizations.motorPwmType,
            'unit': '',
            'description': localizations.motorPwmTypeDescription
          },
        ];

        // 6. ???????
        final speedAngleParams = [
          {
            'paramName': 'Q_ANGLE_MAX',
            'label': localizations.multirotorModeMaxAngle,
            'unit': localizations.degrees,
            'description': localizations.multirotorModeMaxAngleDescription
          },
          // Q_M_PITCH_MAX、Q_M_ANGLE 在官方 apm.pdef_ArduPlane.xml 中不存在，已移除
        ];

        // 7. ????
        final loiterParams = [
          {
            'paramName': 'Q_LOIT_SPEED',
            'label': localizations.loiterSpeed,
            'unit': localizations.metersPerSecond,
            'description': localizations.loiterSpeedDescription
          },
          {
            'paramName': 'Q_LOIT_ACC_MAX',
            'label': localizations.loiterMaxAcceleration,
            'unit': 'm/s²',
            'description': localizations.loiterMaxAccelerationDescription
          },
          {
            'paramName': 'Q_LOIT_ANG_MAX',
            'label': localizations.loiterMaxAngle,
            'unit': localizations.degrees,
            'description': localizations.loiterMaxAngleDescription
          },
          {
            'paramName': 'Q_LOIT_BRK_ACCEL',
            'label': localizations.loiterBrakeAcceleration,
            'unit': 'm/s²',
            'description': localizations.loiterBrakeAccelerationDescription
          },
          {
            'paramName': 'Q_LOIT_BRK_DELAY',
            'label': localizations.loiterBrakeDelay,
            'unit': localizations.secondsUnit,
            'description': localizations.loiterBrakeDelayDescription
          },
          {
            'paramName': 'Q_LOIT_BRK_JERK',
            'label': localizations.loiterBrakeJerk,
            'unit': '',
            'description': localizations.loiterBrakeJerkDescription
          },
          // Q_LOITER_RADIUS、Q_LOITER_ALT_MIN、Q_LOITER_ALT_MAX 在官方 ArduPlane 中不存在，已移除
        ];

        // 8. ????
        final rtlParams = [
          {
            'paramName': 'Q_RTL_ALT',
            'label': localizations.rtlAltitudeVtol,
            'unit': localizations.meters,
            'description': localizations.rtlAltitudeVtolDescription
          },
          {
            'paramName': 'Q_RTL_ALT_MIN',
            'label': localizations.rtlMinAltitude,
            'unit': localizations.meters,
            'description': localizations.rtlMinAltitudeDescription
          },
          {
            'paramName': 'Q_RTL_MODE',
            'label': localizations.rtlMode,
            'unit': '',
            'description': localizations.rtlModeDescription
          },
          // Q_RTL_SPEED 在官方 apm.pdef_ArduPlane.xml 中不存在，已移除
        ];

        // 9. ??????
        final List<Map<String, dynamic>> verticalSpeedParams = [
          // Q_VELZ_MAX、Q_ACCEL_Z_MAX 在官方 apm.pdef_ArduPlane.xml 中不存在（垂起用 Q_PILOT_SPD_UP/DN、Q_PILOT_ACCEL_Z），已移除
        ];

        // 10. ??????
        final waypointParams = [
          {
            'paramName': 'Q_WP_SPEED',
            'label': localizations.waypointSpeed,
            'unit': localizations.metersPerSecond,
            'description': localizations.waypointSpeedDescription
          },
          {
            'paramName': 'Q_WP_SPEED_UP',
            'label': localizations.waypointSpeedUp,
            'unit': localizations.metersPerSecond,
            'description': localizations.waypointSpeedUpDescription
          },
          {
            'paramName': 'Q_WP_SPEED_DN',
            'label': localizations.waypointSpeedDown,
            'unit': localizations.metersPerSecond,
            'description': localizations.waypointSpeedDownDescription
          },
          {
            'paramName': 'Q_WP_RADIUS',
            'label': localizations.waypointRadius,
            'unit': localizations.meters,
            'description': localizations.waypointRadiusDescription
          },
          {
            'paramName': 'Q_WP_ACCEL',
            'label': localizations.waypointAcceleration,
            'unit': 'm/s²',
            'description': localizations.waypointAccelerationDescription
          },
          {
            'paramName': 'Q_WP_ACCEL_Z',
            'label': localizations.waypointZAxisAcceleration,
            'unit': 'm/s²',
            'description': localizations.waypointZAxisAccelerationDescription
          },
          {
            'paramName': 'Q_WP_JERK',
            'label': localizations.waypointJerk,
            'unit': '',
            'description': localizations.waypointJerkDescription
          },
          {
            'paramName': 'Q_WP_TER_MARGIN',
            'label': localizations.waypointTerrainMargin,
            'unit': localizations.meters,
            'description': localizations.waypointTerrainMarginDescription
          },
        ];

        final ColorScheme glass = Theme.of(context).colorScheme;
        return Stack(
          children: [
            KeyedSubtree(
              key: ValueKey('vtol_$_vtolRefreshTick'),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  // 与“起飞设置/固定翼设置”一致：使用主题面板样式，确保浅色主题下分组“有框包裹”
                  color: glass.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  border: Border.all(
                    color: glass.outlineVariant.withValues(alpha: 0.3),
                    width: 1,
                  ),
                ),
                child: fcSettingsLazyScroll(
                  padding: EdgeInsets.zero,
                  physics: _vtolNamedRefreshBusy
                      ? const NeverScrollableScrollPhysics()
                      : const ClampingScrollPhysics(),
                  sections: [
                    Row(
                      children: [
                        Icon(Icons.flight_takeoff,
                            color: Theme.of(context).colorScheme.onSurface,
                            size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            localizations.quadplaneSettings,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed:
                              provider.isConnected && !_vtolNamedRefreshBusy
                                  ? () async {
                                      await _refreshVtolParametersFromFc();
                                    }
                                  : null,
                          child: Text(localizations.refresh),
                        ),
                        TextButton(
                          onPressed: (_pendingVtolParameters.isEmpty ||
                                  _isSavingVtolParameters ||
                                  _vtolNamedRefreshBusy)
                              ? null
                              : () async {
                                  await _savePendingVtolParameters();
                                },
                          child: Text(localizations.save),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // 1. ????
                    _buildVtolParameterGroupSection(
                      title: localizations.tiltSettings,
                      params: tiltParams,
                      itemsPerRow: itemsPerRow,
                      parameters: merged,
                    ),
                    const SizedBox(height: 16),
                    // 2. ????
                    _buildVtolParameterGroupSection(
                      title: localizations.transitionSettings,
                      params: transitionParams,
                      itemsPerRow: itemsPerRow,
                      parameters: merged,
                    ),
                    const SizedBox(height: 16),
                    // 3. ????
                    _buildVtolParameterGroupSection(
                      title: localizations.assistSettings,
                      params: assistParams,
                      itemsPerRow: itemsPerRow,
                      parameters: merged,
                    ),
                    const SizedBox(height: 16),
                    // 4. ????
                    _buildVtolParameterGroupSection(
                      title: localizations.landingSettings,
                      params: landParams,
                      itemsPerRow: itemsPerRow,
                      parameters: merged,
                    ),
                    const SizedBox(height: 16),
                    // 5. ????
                    _buildVtolParameterGroupSection(
                      title: localizations.motorSettings,
                      params: motorParams,
                      itemsPerRow: itemsPerRow,
                      parameters: merged,
                    ),
                    const SizedBox(height: 16),
                    // 6. ???????
                    _buildVtolParameterGroupSection(
                      title: localizations.speedAndAngleSettings,
                      params: speedAngleParams,
                      itemsPerRow: itemsPerRow,
                      parameters: merged,
                    ),
                    const SizedBox(height: 16),
                    // 7. ????
                    _buildVtolParameterGroupSection(
                      title: localizations.loiterSettings,
                      params: loiterParams,
                      itemsPerRow: itemsPerRow,
                      parameters: merged,
                    ),
                    const SizedBox(height: 16),
                    // 8. ????
                    _buildVtolParameterGroupSection(
                      title: localizations.rtlSettings,
                      params: rtlParams,
                      itemsPerRow: itemsPerRow,
                      parameters: merged,
                    ),
                    if (verticalSpeedParams.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _buildVtolParameterGroupSection(
                        title: localizations.verticalSpeedSettings,
                        params: verticalSpeedParams,
                        itemsPerRow: itemsPerRow,
                        parameters: merged,
                      ),
                    ],
                    const SizedBox(height: 16),
                    // 10. ??????
                    _buildVtolParameterGroupSection(
                      title: localizations.waypointNavigationSettings,
                      params: waypointParams,
                      itemsPerRow: itemsPerRow,
                      parameters: merged,
                    ),
                  ],
                ),
              ),
            ),
            _buildQuickNamedRefreshOverlay(context, forLaunch: false),
          ],
        );
      },
    );
  }

  /// 多轴设置界面
  Widget _buildCopterSettings(Map<String, dynamic> parameters) {
    return Selector<TelemetryProvider, Set<String>>(
      selector: (context, provider) {
        final names = <String>{};
        for (final key in provider.parameters.keys) {
          if (key == 'ANGLE_MAX') {
            names.add(key);
            continue;
          }
          if (key.startsWith('MOT_') ||
              key.startsWith('MC_') ||
              key.startsWith('WP_') ||
              key.startsWith('WPNAV_') ||
              key.startsWith('RTL_') ||
              key.startsWith('PILOT_') ||
              key.startsWith('LOIT_')) {
            names.add(key);
          }
        }
        return names;
      },
      shouldRebuild: (prev, next) =>
          prev.length != next.length ||
          prev.difference(next).isNotEmpty ||
          next.difference(prev).isNotEmpty,
      builder: (context, _, child) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final params = provider.parameters;
        final merged = Map<String, dynamic>.from(params);
        for (final e in _pendingCopterParameters.entries) {
          merged[e.key] = e.value;
        }
        if (_copterSettingsControllers.isEmpty) {
          _initCopterSettingsControllers(merged);
        }
        if (_copterSettingsControllers.isNotEmpty &&
            !_copterSettingsUpdateScheduled) {
          _copterSettingsUpdateScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _copterSettingsUpdateScheduled = false;
            if (mounted && _copterSettingsControllers.isNotEmpty) {
              _updateCopterSettingsFromParameters(merged);
            }
          });
        }
        final localizations = AppLocalizations.of(context)!;
        final screenWidth = MediaQuery.of(context).size.width;
        final itemsPerRow =
            FcSettingsUi.itemsPerRowForWidth(screenWidth, context);
        final motorParams = [
          {
            'paramName': 'MOT_PWM_MIN',
            'label': localizations.motorMinPwm,
            'unit': '',
            'description': localizations.motorMinPwmDescription
          },
          {
            'paramName': 'MOT_PWM_MAX',
            'label': localizations.motorMaxPwm,
            'unit': '',
            'description': localizations.motorMaxPwmDescription
          },
          {
            'paramName': 'MOT_THST_EXPO',
            'label': localizations.throttleCurveExpo,
            'unit': '',
            'description': localizations.throttleCurveExpoDescription
          },
          {
            'paramName': 'MOT_YAW_HEADROOM',
            'label': localizations.yawHeadroom,
            'unit': localizations.degreesPerSecond,
            'description': localizations.yawHeadroomDescription
          },
          {
            'paramName': 'MOT_SPIN_ARM',
            'label': localizations.idleAfterArm,
            'unit': '',
            'description': localizations.idleAfterArmDescription
          },
          {
            'paramName': 'MOT_SPIN_MIN',
            'label': localizations.motorMinSpeed,
            'unit': '',
            'description': localizations.motorMinSpeedDescription
          },
          {
            'paramName': 'MOT_SPIN_MAX',
            'label': localizations.motorMaxSpeed,
            'unit': '',
            'description': localizations.motorMaxSpeedDescription
          },
          {
            'paramName': 'MOT_THST_HOVER',
            'label': localizations.hoverThrottle,
            'unit': '',
            'description': localizations.hoverThrottleDescription
          },
        ];
        final pilotParams = [
          {
            'paramName': 'PILOT_SPEED',
            'label': localizations.copterPilotSpeedHorizontal,
            'unit': localizations.metersPerSecond,
            'description': localizations.copterPilotSpeedHorizontalDescription
          },
          {
            'paramName': 'PILOT_SPEED_UP',
            'label': localizations.copterPilotClimbSpeed,
            'unit': localizations.metersPerSecond,
            'description': localizations.copterPilotClimbSpeedDescription
          },
          {
            'paramName': 'PILOT_SPEED_DN',
            'label': localizations.copterPilotDescentSpeed,
            'unit': localizations.metersPerSecond,
            'description': localizations.copterPilotDescentSpeedDescription
          },
          {
            'paramName': 'PILOT_ACCEL_Z',
            'label': localizations.copterPilotAccelVertical,
            'unit': 'm/s²',
            'description': localizations.copterPilotAccelVerticalDescription
          },
        ];
        final angleParams = [
          {
            'paramName': 'ANGLE_MAX',
            'label': localizations.angleMax,
            'unit': localizations.degrees,
            'description': localizations.angleMaxDescription
          },
        ];
        final rateParams = [
          {
            'paramName': 'MC_ROLLRATE_MAX',
            'label': localizations.rollRateMax,
            'unit': localizations.degreesPerSecond,
            'description': localizations.rollRateMaxDescription
          },
          {
            'paramName': 'MC_PITCHRATE_MAX',
            'label': localizations.pitchRateMax,
            'unit': localizations.degreesPerSecond,
            'description': localizations.pitchRateMaxDescription
          },
          {
            'paramName': 'MC_YAWRATE_MAX',
            'label': localizations.yawRateMax,
            'unit': localizations.degreesPerSecond,
            'description': localizations.yawRateMaxDescription
          },
        ];
        final acroRateParams = [
          {
            'paramName': 'MC_ACRO_R_RATE',
            'label': localizations.copterAcroRollRate,
            'unit': localizations.degreesPerSecond,
            'description': localizations.copterAcroRollRateDescription
          },
          {
            'paramName': 'MC_ACRO_P_RATE',
            'label': localizations.copterAcroPitchRate,
            'unit': localizations.degreesPerSecond,
            'description': localizations.copterAcroPitchRateDescription
          },
          {
            'paramName': 'MC_ACRO_Y_RATE',
            'label': localizations.copterAcroYawRate,
            'unit': localizations.degreesPerSecond,
            'description': localizations.copterAcroYawRateDescription
          },
        ];
        final loiterParams = [
          {
            'paramName': 'WP_LOITER_RAD',
            'label': localizations.loiterRadius,
            'unit': localizations.meters,
            'description': localizations.loiterRadiusDescription
          },
          {
            'paramName': 'WPNAV_LOIT_SPEED',
            'label': localizations.loiterSpeed,
            'unit': localizations.metersPerSecond,
            'description': localizations.loiterSpeedDescription
          },
          {
            'paramName': 'LOIT_ACC_MAX',
            'label': localizations.loiterMaxAcceleration,
            'unit': 'm/s²',
            'description': localizations.loiterMaxAccelerationDescription
          },
          {
            'paramName': 'LOIT_ANG_MAX',
            'label': localizations.loiterMaxAngle,
            'unit': localizations.degrees,
            'description': localizations.loiterMaxAngleDescription
          },
          {
            'paramName': 'LOIT_BRK_ACCEL',
            'label': localizations.loiterBrakeAcceleration,
            'unit': 'm/s²',
            'description': localizations.loiterBrakeAccelerationDescription
          },
          {
            'paramName': 'LOIT_BRK_DELAY',
            'label': localizations.loiterBrakeDelay,
            'unit': localizations.secondsUnit,
            'description': localizations.loiterBrakeDelayDescription
          },
        ];
        final rtlParams = [
          {
            'paramName': 'RTL_ALT',
            'label': localizations.rtlAltitude,
            'unit': localizations.meters,
            'description': localizations.rtlAltitudeDescription
          },
          {
            'paramName': 'RTL_SPEED',
            'label': localizations.copterRtlReturnSpeed,
            'unit': localizations.metersPerSecond,
            'description': localizations.copterRtlReturnSpeedDescription
          },
        ];
        final waypointParams = [
          {
            'paramName': 'WPNAV_SPEED',
            'label': localizations.waypointSpeed,
            'unit': localizations.metersPerSecond,
            'description': localizations.waypointSpeedDescription
          },
          {
            'paramName': 'WPNAV_SPEED_UP',
            'label': localizations.waypointSpeedUp,
            'unit': localizations.metersPerSecond,
            'description': localizations.waypointSpeedUpDescription
          },
          {
            'paramName': 'WPNAV_SPEED_DN',
            'label': localizations.waypointSpeedDown,
            'unit': localizations.metersPerSecond,
            'description': localizations.waypointSpeedDownDescription
          },
          {
            'paramName': 'WPNAV_RADIUS',
            'label': localizations.waypointRadius,
            'unit': localizations.meters,
            'description': localizations.waypointRadiusDescription
          },
          {
            'paramName': 'WPNAV_ACCEL',
            'label': localizations.waypointAcceleration,
            'unit': 'm/s²',
            'description': localizations.waypointAccelerationDescription
          },
          {
            'paramName': 'WPNAV_JERK',
            'label': localizations.waypointJerk,
            'unit': '',
            'description': localizations.waypointJerkDescription
          },
        ];
        final ColorScheme glass = Theme.of(context).colorScheme;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: glass.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: glass.outlineVariant.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: fcSettingsLazyScroll(
            physics: const ClampingScrollPhysics(),
            padding: EdgeInsets.zero,
            sections: [
              Row(
                children: [
                  Icon(Icons.gps_fixed, color: glass.onSurface, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      localizations.copterSettings,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: provider.isConnected
                        ? () async {
                            await _refreshCopterParametersFromFc();
                          }
                        : null,
                    child: Text(localizations.refresh),
                  ),
                  TextButton(
                    onPressed: (_pendingCopterParameters.isEmpty ||
                            _isSavingCopterParameters)
                        ? null
                        : () async {
                            await _savePendingCopterParameters();
                          },
                    child: Text(localizations.save),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildCopterParameterGroupSection(
                title: localizations.motorSettings,
                params: motorParams,
                itemsPerRow: itemsPerRow,
                parameters: merged,
              ),
              const SizedBox(height: 16),
              _buildCopterParameterGroupSection(
                title: localizations.copterPilotModeSettings,
                params: pilotParams,
                itemsPerRow: itemsPerRow,
                parameters: merged,
              ),
              const SizedBox(height: 16),
              _buildCopterParameterGroupSection(
                title: localizations.speedAndAngleSettings,
                params: angleParams,
                itemsPerRow: itemsPerRow,
                parameters: merged,
              ),
              const SizedBox(height: 16),
              _buildCopterParameterGroupSection(
                title: localizations.rateLimitSettings,
                params: rateParams,
                itemsPerRow: itemsPerRow,
                parameters: merged,
              ),
              const SizedBox(height: 16),
              _buildCopterParameterGroupSection(
                title: localizations.copterAcroRateSettings,
                params: acroRateParams,
                itemsPerRow: itemsPerRow,
                parameters: merged,
              ),
              const SizedBox(height: 16),
              _buildCopterParameterGroupSection(
                title: localizations.loiterSettings,
                params: loiterParams,
                itemsPerRow: itemsPerRow,
                parameters: merged,
              ),
              const SizedBox(height: 16),
              _buildCopterParameterGroupSection(
                title: localizations.rtlSettings,
                params: rtlParams,
                itemsPerRow: itemsPerRow,
                parameters: merged,
              ),
              const SizedBox(height: 16),
              _buildCopterParameterGroupSection(
                title: localizations.waypointNavigationSettings,
                params: waypointParams,
                itemsPerRow: itemsPerRow,
                parameters: merged,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCopterParameterGroupSection({
    required String title,
    required List<Map<String, dynamic>> params,
    required int itemsPerRow,
    required Map<String, dynamic> parameters,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.surface,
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
            title,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 12.0;
              final totalSpacing = spacing * (itemsPerRow - 1);
              final availableWidth = constraints.maxWidth - totalSpacing;
              final itemWidth = availableWidth / itemsPerRow;
              final rows = <List<Map<String, dynamic>>>[];
              for (int i = 0; i < params.length; i += itemsPerRow) {
                final end = (i + itemsPerRow < params.length)
                    ? i + itemsPerRow
                    : params.length;
                rows.add(params.sublist(i, end));
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: rows.asMap().entries.map((entry) {
                  final rowIndex = entry.key;
                  final row = entry.value;
                  final isLastRow = rowIndex == rows.length - 1;
                  return Padding(
                    padding: EdgeInsets.only(bottom: isLastRow ? 0 : spacing),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: List.generate(itemsPerRow, (index) {
                        if (index < row.length) {
                          final setting = row[index];
                          final isLastInRow = index == row.length - 1;
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                  right: isLastInRow ? 0 : spacing),
                              child: _buildCopterParameterCard(
                                paramName: setting['paramName'] as String,
                                label: setting['label'] as String,
                                unit: setting['unit'] as String,
                                description: setting['description'] as String,
                                parameters: parameters,
                              ),
                            ),
                          );
                        }
                        return Expanded(child: const SizedBox());
                      }),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCopterParameterCard({
    required String paramName,
    required String label,
    required String unit,
    required String description,
    required Map<String, dynamic> parameters,
  }) {
    final localizations = AppLocalizations.of(context)!;
    var fwValue = parameters[paramName]?.toDouble();
    if (paramName == 'WPNAV_LOIT_SPEED' && fwValue == null) {
      fwValue = parameters['WPNAV_SPEED']?.toDouble();
    }
    final currentDisplay =
        fwValue != null ? _copterFirmwareToDisplay(paramName, fwValue) : 0.0;
    final controller = _copterSettingsControllers[paramName];
    final focusNode = _copterSettingsFocusNodes[paramName];
    if (controller == null || focusNode == null) {
      return const SizedBox.shrink();
    }
    if (!focusNode.hasFocus) {
      final displayStr = _formatCopterDisplayValue(paramName, currentDisplay);
      if (controller.text != displayStr) controller.text = displayStr;
    }
    if (!_copterSettingsFocusListenersAdded.contains(paramName)) {
      _copterSettingsFocusListenersAdded.add(paramName);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        focusNode.addListener(() {
          if (focusNode.hasFocus) {
            SettingsInputFocusScope.hasFocus.value = true;
          } else {
            _commitCopterParameterInput(paramName, controller);
            _updateSettingsInputFocusScope();
          }
        });
      });
    }
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: Colors.white.withOpacity(0.1),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  '($unit)',
                  style: TextStyle(
                    color: glass.onSurfaceVariant,
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            focusNode: focusNode,
            style: TextStyle(color: glass.onSurface),
            decoration: InputDecoration(
              hintText: localizations.inputValue,
              hintStyle: TextStyle(color: glass.onSurfaceVariant),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                    color: glass.outlineVariant.withValues(alpha: 0.3)),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onSubmitted: (_) {
              _commitCopterParameterInput(paramName, controller);
            },
          ),
        ],
      ),
    );
  }

  /// ????????????????
  Widget _buildVtolParameterGroupSection({
    required String title,
    required List<Map<String, dynamic>> params,
    required int itemsPerRow,
    required Map<String, dynamic> parameters,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        // 与“起飞设置”分组一致：浅色主题下必须有明显的白底分组框
        color: glass.surface,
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
            title,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              // ??????????????
              const spacing = 12.0; // ??????
              final totalSpacing = spacing * (itemsPerRow - 1); // ???
              final availableWidth = constraints.maxWidth - totalSpacing;
              final itemWidth = availableWidth / itemsPerRow;

              // ???????
              final rows = <List<Map<String, dynamic>>>[];
              for (int i = 0; i < params.length; i += itemsPerRow) {
                final end = (i + itemsPerRow < params.length)
                    ? i + itemsPerRow
                    : params.length;
                rows.add(params.sublist(i, end));
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: rows.asMap().entries.map((entry) {
                  final rowIndex = entry.key;
                  final row = entry.value;
                  final isLastRow = rowIndex == rows.length - 1;

                  return Padding(
                    padding: EdgeInsets.only(bottom: isLastRow ? 0 : spacing),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: List.generate(itemsPerRow, (index) {
                        if (index < row.length) {
                          final setting = row[index];
                          final isLastInRow = index == row.length - 1;

                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: isLastInRow ? 0 : spacing,
                              ),
                              child: RepaintBoundary(
                                child: _buildVtolParameterCard(
                                  paramName: setting['paramName'] as String,
                                  label: setting['label'] as String,
                                  unit: setting['unit'] as String,
                                  description: setting['description'] as String,
                                  parameters: parameters,
                                ),
                              ),
                            ),
                          );
                        } else {
                          // ????????
                          return Expanded(child: const SizedBox());
                        }
                      }),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  /// ?????????????
  /// 与 PID 一致：parameters 为 merged（待保存 ?? 飞控参数），用于显示
  Widget _buildVtolParameterCard({
    required String paramName,
    required String label,
    required String unit,
    required String description,
    required Map<String, dynamic> parameters,
  }) {
    final controller = _vtolSettingsControllers[paramName];
    final focusNode = _vtolSettingsFocusNodes[paramName];

    if (controller == null || focusNode == null) {
      return const SizedBox.shrink();
    }

    final ColorScheme glass = Theme.of(context).colorScheme;
    // 显示值 = 待保存 ?? 飞控参数（parameters 已为 merged）
    final rawValue = parameters[paramName]?.toDouble() ?? 0.0;
    final currentValue = _vtolFirmwareToInputDisplay(paramName, rawValue);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: Colors.white.withOpacity(0.1),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min, // 改为min，减少布局计算
        children: [
          // 标签 + 单位（有单位时显示）
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (unit.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Text(
                      '($unit)',
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '($paramName)',
                style: TextStyle(
                  color: glass.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 使用与固定翼设置相同的 _buildVtolParameterInput，以便注册焦点监听、输入焦点时降低刷新
          SizedBox(
            width: double.infinity,
            child: _buildVtolParameterInput(
              paramName: paramName,
              currentValue: currentValue,
              unit: unit,
            ),
          ),
          const SizedBox(height: 6),
          Tooltip(
            message: description,
            child: Text(
              description,
              style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: AgcType.micro,
                height: 1.3,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  /// ??????????2??????????+??+?????????
  Widget _buildVtolParameterRow({
    required String paramName,
    required String label,
    required String unit,
    required String description,
    required Map<String, dynamic> parameters,
  }) {
    return Builder(
      builder: (context) {
        final localizations = AppLocalizations.of(context)!;
        final ColorScheme glass = Theme.of(context).colorScheme;
        final rawValue = parameters[paramName]?.toDouble() ?? 0.0;
        final currentValue = _vtolFirmwareToInputDisplay(paramName, rawValue);
        // ?????????????????
        final displayUnit = unit;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: Colors.white.withOpacity(0.2),
              width: 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ???????+??+???
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              color: glass.onSurface,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (unit.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text(
                            '($displayUnit)',
                            style: TextStyle(
                              color: glass.onSurfaceVariant,
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    _buildVtolParameterInput(
                      paramName: paramName,
                      currentValue: currentValue,
                      unit: unit,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              // ???????
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.only(top: 28), // ??????
                  child: Text(
                    description,
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: AgcType.bodySmall,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// ??????????????????????????????????
  Widget _buildVtolParameterInput({
    required String paramName,
    required double currentValue,
    required String unit,
  }) {
    return Builder(
      builder: (context) {
        final localizations = AppLocalizations.of(context)!;
        // ???????
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final mavType = provider.telemetryData.mavType;
        final languageProvider =
            Provider.of<LanguageProvider>(context, listen: false);
        final locale = languageProvider.locale;

        // 倾转总开关：0=关闭 / 1=开启，用 Switch 渲染（value 走 merged，写值走待保存队列）
        if (paramName == 'Q_TILT_ENABLE') {
          return Switch(
            value: currentValue == 1.0,
            onChanged: (bool value) {
              final numValue = value ? 1.0 : 0.0;
              _vtolSettingsControllers[paramName]?.text =
                  numValue.toStringAsFixed(0);
              _onVtolValueChanged(paramName, numValue);
            },
          );
        }

        final metadata = ParameterMetadataService.instance.getParameterMetadata(
          paramName,
          mavType: mavType,
          locale: locale,
        );

        // ????????????? ParameterInputWidget
        if (!_forceTextInputParams.contains(paramName) &&
            metadata != null &&
            ((metadata.enumValues != null && metadata.enumValues!.isNotEmpty) ||
                (metadata.bitmaskOptions != null &&
                    metadata.bitmaskOptions!.isNotEmpty))) {
          return ParameterInputWidget(
            paramName: paramName,
            paramValue: currentValue,
            metadata: metadata,
            onChanged: (newValue) {
              _onVtolValueChanged(paramName, newValue);
            },
            enabled: true,
          );
        }

        // ?????????
        // ??????????????????
        // currentValue 已经在 _buildVtolParameterRow 中转换过了（如果是 Q_ANGLE_MAX）
        final initValue = currentValue;

        final controller = _vtolSettingsControllers.putIfAbsent(
          paramName,
          () => TextEditingController(
            text: _formatVtolDisplayValue(paramName, initValue),
          ),
        );
        final focusNode = _vtolSettingsFocusNodes.putIfAbsent(
          paramName,
          () => FocusNode(),
        );

        // 在 build 之后添加监听器，避免 Android 上在 build 阶段添加 FocusNode 监听导致点击输入框崩溃/键盘不弹出
        if (!_vtolSettingsFocusListenersAdded.contains(paramName)) {
          _vtolSettingsFocusListenersAdded.add(paramName);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            focusNode.addListener(() {
              if (focusNode.hasFocus) {
                SettingsInputFocusScope.hasFocus.value = true;
              } else {
                _commitVtolParameterInput(paramName, controller, initValue);
                _updateSettingsInputFocusScope();
              }
            });
          });
        }

        // 与 PID 一致：无焦点时用外部值（merged）同步 controller，便于刷新后显示飞控值
        if (!focusNode.hasFocus) {
          final displayStr = _formatVtolDisplayValue(paramName, initValue);
          if (controller.text != displayStr) controller.text = displayStr;
        }

        return TextField(
          controller: controller,
          focusNode: focusNode,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
          decoration: InputDecoration(
            hintText: localizations.inputValue,
            hintStyle: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(
                  color: Theme.of(context)
                      .colorScheme
                      .outlineVariant
                      .withValues(alpha: 0.3)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(
                  color: Theme.of(context)
                      .colorScheme
                      .outlineVariant
                      .withValues(alpha: 0.3)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: AgcStatus.info, width: 2),
            ),
            filled: true,
            fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onSubmitted: (_) {
            _commitVtolParameterInput(paramName, controller, initValue);
          },
          onEditingComplete: () {
            _commitVtolParameterInput(paramName, controller, initValue);
          },
        );
      },
    );
  }

  /// ?????????????????????????
  @Deprecated('Use _buildVtolParameterRow instead')
  Widget _buildVtolParameterInputOld({
    required String label,
    required String paramName,
    required String hint,
  }) {
    if (!_vtolSettingsControllers.containsKey(paramName)) {
      _vtolSettingsControllers[paramName] = TextEditingController(text: '0.0');
    }

    // ??????????
    if (!_vtolSettingsFocusNodes.containsKey(paramName)) {
      _vtolSettingsFocusNodes[paramName] = FocusNode();
    }

    final controller = _vtolSettingsControllers[paramName]!;
    final focusNode = _vtolSettingsFocusNodes[paramName]!;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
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
        children: [
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            focusNode: focusNode,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                    color: Theme.of(context)
                        .colorScheme
                        .outlineVariant
                        .withValues(alpha: 0.3)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                    color: Theme.of(context)
                        .colorScheme
                        .outlineVariant
                        .withValues(alpha: 0.3)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(color: AgcStatus.info, width: 2),
              ),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            // 按Enter键时保存参数
            onSubmitted: (value) {
              _saveVtolParameter(paramName, value);
            },
            // 失去焦点时也保存参数（点击其他地方或按Tab键）
            onEditingComplete: () {
              final value = controller.text;
              _saveVtolParameter(paramName, value);
            },
          ),
        ],
      ),
    );
  }

  /// ????????????
  void _initLaunchSettingsControllers(
      BuildContext context, Map<String, dynamic> parameters) {
    // ????????????
    final frameClass = parameters['FRAME_CLASS']?.toInt();
    final isFixedWing = frameClass == 2; // FRAME_CLASS = 2 ????

    // ?????????
    final (frameType, wingspan) = _inferFrameTypeAndWingspan(parameters);

    // ??????
    Map<String, double>? presetParams;
    if (frameType != null && _selectedFcModel != null && isFixedWing) {
      final config = FrameParameterPreset.getConfig(
        fcModel: _selectedFcModel!,
        frameType: frameType,
      );
      if (config != null && config.launchParameters != null) {
        presetParams = config.launchParameters![wingspan];
      }
    }

    // 飞控参数优先，再预设，再默认（与垂起一致，重开界面以飞控/merged 为准）
    final launchParams = {
      'LAUNCH_SPEED': ApParamUnitSpec.readFirmwareRaw(
            'LAUNCH_SPEED',
            parameters,
            isPlaneContext: true,
          ) ??
          presetParams?['LAUNCH_SPEED'] ??
          ApParamUnitSpec.readFirmwareRaw(
            'TKOFF_ROTATE_SPD',
            parameters,
            isPlaneContext: true,
          ) ??
          (presetParams != null ? null : 0.0),
      'LAUNCH_ALT': ApParamUnitSpec.readFirmwareRaw(
            'LAUNCH_ALT',
            parameters,
            isPlaneContext: true,
          ) ??
          presetParams?['LAUNCH_ALT'] ??
          parameters['TKOFF_ALT']?.toDouble() ??
          (presetParams != null ? null : 0.0),
      'TKOFF_ROTATE_SPD': ApParamUnitSpec.readFirmwareRaw(
            'TKOFF_ROTATE_SPD',
            parameters,
            isPlaneContext: true,
          ) ??
          presetParams?['LAUNCH_SPEED'],
      'TKOFF_THR_MINSPD': parameters['TKOFF_THR_MINSPD']?.toDouble(),
      'TKOFF_ALT': parameters['TKOFF_ALT']?.toDouble() ??
          presetParams?['TKOFF_ALT'] ??
          (presetParams != null ? null : 0.0),
      'TKOFF_DIST': parameters['TKOFF_DIST']?.toDouble() ??
          presetParams?['TKOFF_DIST'] ??
          (presetParams != null ? null : 0.0),
      'TKOFF_LVL_ALT': parameters['TKOFF_LVL_ALT']?.toDouble() ??
          presetParams?['TKOFF_LVL_ALT'] ??
          (presetParams != null ? null : 0.0),
      'TKOFF_LVL_PITCH': parameters['TKOFF_LVL_PITCH']?.toDouble() ??
          presetParams?['TKOFF_LVL_PITCH'] ??
          (presetParams != null ? null : 0.0),
      'TKOFF_THR_MAX': parameters['TKOFF_THR_MAX']?.toDouble() ??
          presetParams?['TKOFF_THR_MAX'] ??
          (presetParams != null ? null : 0.0),
      'TKOFF_THR_MINACC': parameters['TKOFF_THR_MINACC']?.toDouble() ??
          presetParams?['TKOFF_THR_MINACC'] ??
          (presetParams != null ? null : 0.0),
      'RTL_ALTITUDE': parameters['RTL_ALTITUDE']?.toDouble() ??
          presetParams?['RTL_ALTITUDE'] ??
          (presetParams != null ? null : 100.0),
      'RTL_RADIUS': parameters['RTL_RADIUS']?.toDouble() ??
          presetParams?['RTL_RADIUS'] ??
          (presetParams != null ? null : 0.0),
      'RTL_ALT': parameters['RTL_ALT']?.toDouble() ??
          presetParams?['RTL_ALT'] ??
          (presetParams != null ? null : 100.0),
      'RTL_AUTOLAND': parameters['RTL_AUTOLAND']?.toDouble() ??
          presetParams?['RTL_AUTOLAND'] ??
          (presetParams != null ? null : 0.0),
      'RTL_LOITER_RAD': parameters['RTL_LOITER_RAD']?.toDouble() ??
          presetParams?['RTL_LOITER_RAD'] ??
          (presetParams != null ? null : 0.0),
      'TECS_LAND_ARSPD': parameters['TECS_LAND_ARSPD']?.toDouble() ??
          presetParams?['TECS_LAND_ARSPD'] ??
          (presetParams != null ? null : 10.0),
      'TECS_LAND_THR': parameters['TECS_LAND_THR']?.toDouble() ??
          presetParams?['TECS_LAND_THR'] ??
          (presetParams != null ? null : -1.0),
      'LAND_PF_ARSPD': parameters['LAND_PF_ARSPD']?.toDouble() ??
          presetParams?['LAND_PF_ARSPD'] ??
          (presetParams != null ? null : 0.0),
      'WP_LOITER_RAD': parameters['WP_LOITER_RAD']?.toDouble() ??
          presetParams?['WP_LOITER_RAD'] ??
          (presetParams != null ? null : 80.0),
      'NAV_LOITER_RAD': parameters['NAV_LOITER_RAD']?.toDouble() ??
          presetParams?['NAV_LOITER_RAD'] ??
          (presetParams != null ? null : 80.0),
      'NAVL1_PERIOD': parameters['NAVL1_PERIOD']?.toDouble() ??
          presetParams?['NAVL1_PERIOD'] ??
          (presetParams != null ? null : 0.0),
      'ANGLE_MAX': parameters['ANGLE_MAX']?.toDouble() ??
          presetParams?['ANGLE_MAX'] ??
          (presetParams != null ? null : 45.0),
      'PTCH_LIM_MAX_DEG': parameters['PTCH_LIM_MAX_DEG']?.toDouble() ??
          presetParams?['PTCH_LIM_MAX_DEG'] ??
          (presetParams != null ? null : 35.0),
      'PTCH_LIM_MIN_DEG': parameters['PTCH_LIM_MIN_DEG']?.toDouble() ??
          presetParams?['PTCH_LIM_MIN_DEG'] ??
          (presetParams != null ? null : -30.0),
      'ROLL_LIMIT_DEG': parameters['ROLL_LIMIT_DEG']?.toDouble() ??
          presetParams?['ROLL_LIMIT_DEG'] ??
          (presetParams != null ? null : 60.0),
      'STALL_PREVENTION': parameters['STALL_PREVENTION']?.toDouble() ??
          (presetParams != null ? null : 0.0),
      'AIRSPEED_STALL': parameters['AIRSPEED_STALL']?.toDouble() ??
          (presetParams != null ? null : 0.0),
    };

    // ???????TextEditingController?FocusNode?????null?????????0.0?
    launchParams.forEach((paramName, value) {
      // ????null??????0.0????????????
      final finalValue = value ?? 0.0;

      // ??????????
      _launchSettingsControllers[paramName] = TextEditingController(
        text: _formatLaunchDisplayValue(finalValue),
      );
      _launchSettingsFocusNodes[paramName] = FocusNode();
    });
  }

  /// ?????????
  String _getParameterUnit(BuildContext context, String paramName,
      {bool? isFixedWing}) {
    final localizations = AppLocalizations.of(context)!;
    // ??????????
    final allLaunchSettings = [
      {'paramName': 'TKOFF_ALT', 'unit': localizations.meters},
      {'paramName': 'TKOFF_DIST', 'unit': localizations.meters},
      {'paramName': 'TKOFF_LVL_ALT', 'unit': localizations.meters},
      {'paramName': 'TKOFF_LVL_PITCH', 'unit': localizations.degrees},
      {'paramName': 'TKOFF_THR_MAX', 'unit': localizations.percent},
      {'paramName': 'TKOFF_THR_MINACC', 'unit': 'm/s²'},
      {'paramName': 'RTL_ALTITUDE', 'unit': localizations.meters},
      {'paramName': 'RTL_RADIUS', 'unit': localizations.meters},
      {'paramName': 'RTL_ALT', 'unit': localizations.centimeters},
      {'paramName': 'RTL_AUTOLAND', 'unit': ''},
      {'paramName': 'TECS_LAND_ARSPD', 'unit': localizations.metersPerSecond},
      {'paramName': 'TECS_LAND_THR', 'unit': localizations.percent},
      {'paramName': 'LAND_PF_ARSPD', 'unit': localizations.metersPerSecond},
      {'paramName': 'WP_LOITER_RAD', 'unit': localizations.meters},
      {'paramName': 'RTL_LOITER_RAD', 'unit': localizations.centimeters},
      {
        'paramName': 'NAV_LOITER_RAD',
        'unit': localizations.metersOrCentimeters
      },
      {'paramName': 'NAVL1_PERIOD', 'unit': localizations.secondsUnit},
    ];

    final setting = allLaunchSettings.firstWhere(
      (s) => s['paramName'] == paramName,
      orElse: () => <String, String>{},
    );

    final unit = setting['unit'] as String? ?? '';

    // ????NAV_LOITER_RAD
    if (paramName == 'NAV_LOITER_RAD') {
      return (isFixedWing == true)
          ? localizations.meters
          : localizations.centimeters;
    }
    // ArduPlane: WP_LOITER_RAD
    if (paramName == 'WP_LOITER_RAD') {
      return localizations.meters;
    }

    return unit;
  }

  /// ???????????????
  void _updateLaunchSettingsFromParameters(
      BuildContext context, Map<String, dynamic> parameters) {
    // ????????????
    final frameClass = parameters['FRAME_CLASS']?.toInt();
    final isFixedWing = frameClass == 2; // FRAME_CLASS = 2 ????

    // ????????????LAUNCH???
    final launchParams = [
      'LAUNCH_SPEED', 'LAUNCH_ALT',
      'TKOFF_ALT', 'TKOFF_DIST', 'TKOFF_LVL_ALT', 'TKOFF_LVL_PITCH',
      'TKOFF_THR_MAX', 'TKOFF_THR_MINACC',

      // ArduPlane/QuadPlane
      'RTL_ALTITUDE', 'RTL_RADIUS', 'RTL_AUTOLAND',
      'TECS_LAND_ARSPD', 'TECS_LAND_THR', 'LAND_PF_ARSPD',
      'WP_LOITER_RAD', 'NAVL1_PERIOD',

      // Multirotor（保留兼容）
      'RTL_ALT', 'LAND_SPEED', 'RTL_LOITER_RAD', 'NAV_LOITER_RAD', 'ANGLE_MAX',

      // 角度限制
      'PTCH_LIM_MAX_DEG', 'PTCH_LIM_MIN_DEG', 'ROLL_LIMIT_DEG',
    ];

    // ?????????
    final now = DateTime.now();
    _savingParameters.removeWhere((paramName, saveTime) {
      return now.difference(saveTime) > _parameterSaveIgnoreDuration;
    });

    for (final paramName in launchParams) {
      if (_pendingLaunchParameters.containsKey(paramName)) continue;
      if (_savingParameters.containsKey(paramName)) {
        final saveTime = _savingParameters[paramName]!;
        if (now.difference(saveTime) <= _parameterSaveIgnoreDuration) {
          continue;
        } else {
          _savingParameters.remove(paramName);
        }
      }
      final controller = _launchSettingsControllers[paramName];
      final focusNode = _launchSettingsFocusNodes[paramName];
      if (controller == null || focusNode == null || focusNode.hasFocus)
        continue;
      final rawValue = parameters[paramName]?.toDouble();
      if (rawValue == null) continue;
      final displayStr = _formatLaunchDisplayValue(rawValue);
      if (controller.text != displayStr) controller.text = displayStr;
    }
  }

  /// 固定翼参数保存后显示格式化：整数值显示为整数，否则保留小数，避免整数参数显示为 "3.00"
  static String _formatLaunchDisplayValue(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(value.abs() < 1 ? 2 : 1);
  }

  double? _parseSettingsNumericInput(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    return double.tryParse(trimmed);
  }

  void _commitLaunchParameterInput(
    String paramName,
    TextEditingController controller,
    double fallbackDisplay,
  ) {
    final numValue = _parseSettingsNumericInput(controller.text);
    if (numValue == null) {
      final provider = Provider.of<TelemetryProvider>(context, listen: false);
      final revert = _pendingLaunchParameters[paramName] ??
          provider.parameters[paramName]?.toDouble() ??
          fallbackDisplay;
      final displayStr = _formatLaunchDisplayValue(revert);
      if (controller.text != displayStr) controller.text = displayStr;
      return;
    }
    _onLaunchValueChanged(paramName, numValue);
    final displayStr = _formatLaunchDisplayValue(numValue);
    if (controller.text != displayStr) controller.text = displayStr;
  }

  void _commitVtolParameterInput(
    String paramName,
    TextEditingController controller,
    double fallbackDisplay,
  ) {
    final numValue = _parseSettingsNumericInput(controller.text);
    if (numValue == null) {
      final provider = Provider.of<TelemetryProvider>(context, listen: false);
      final fw = _pendingVtolParameters[paramName] ??
          provider.parameters[paramName]?.toDouble();
      final revertDisplay = fw != null
          ? _vtolFirmwareToInputDisplay(paramName, fw)
          : fallbackDisplay;
      final canon = _canonicalTextForPendingVtolField(paramName);
      final displayStr =
          canon ?? _formatVtolDisplayValue(paramName, revertDisplay);
      if (controller.text != displayStr) controller.text = displayStr;
      return;
    }
    _onVtolValueChanged(paramName, numValue);
    final canon = _canonicalTextForPendingVtolField(paramName);
    final displayStr = canon ?? _formatVtolDisplayValue(paramName, numValue);
    if (controller.text != displayStr) controller.text = displayStr;
  }

  void _commitCopterParameterInput(
    String paramName,
    TextEditingController controller,
  ) {
    final numValue = _parseSettingsNumericInput(controller.text);
    if (numValue == null) {
      final provider = Provider.of<TelemetryProvider>(context, listen: false);
      var fw = _pendingCopterParameters[paramName];
      if (fw == null) {
        fw = provider.parameters[paramName]?.toDouble();
        if (paramName == 'WPNAV_LOIT_SPEED' && fw == null) {
          fw = provider.parameters['WPNAV_SPEED']?.toDouble();
        }
      }
      final revertDisplay =
          fw != null ? _copterFirmwareToDisplay(paramName, fw) : 0.0;
      final canon = _canonicalTextForPendingCopterField(paramName);
      final displayStr =
          canon ?? _formatCopterDisplayValue(paramName, revertDisplay);
      if (controller.text != displayStr) controller.text = displayStr;
      return;
    }
    _onCopterValueChanged(paramName, numValue);
    final canon = _canonicalTextForPendingCopterField(paramName);
    final displayStr = canon ?? _formatCopterDisplayValue(paramName, numValue);
    if (controller.text != displayStr) controller.text = displayStr;
  }

  /// QuadPlane：以下参数按 ArduPilot 为油门/推力归一比例 0～1（勿按百分整数直写飞控）。
  static Set<String> get _vtolThrustNormalizedFractionParams =>
      ApParamUnitSpec.thrustNormalizedFractionParams;

  /// 多轴 Copter：`MOT_SPIN_*`、`MOT_THST_HOVER` 同为 0～1（与 QuadPlane/Mission Planner 一致）。
  static const Set<String> _copterThrustNormalizedFractionParams = {
    'MOT_SPIN_ARM',
    'MOT_SPIN_MIN',
    'MOT_SPIN_MAX',
    'MOT_THST_HOVER',
  };

  /// 这类参数虽然在元数据中可能带有 Low/Default/High 枚举提示，但实际是连续小数（0～1）。
  /// Quick 设置中强制使用输入框，避免被误导为离散下拉选项。
  static Set<String> get _forceTextInputParams => {
        ..._vtolThrustNormalizedFractionParams,
        ..._copterThrustNormalizedFractionParams,
      };

  /// 用户输入：`1 < x <= 100` 视为百分数误填（与 [_spinFirmwareMispercentToUiDisplay] 互为逆过程）。
  static double _spinUiPercentOrNormalizedToFirmware(double displayInput) {
    if (displayInput > 1.0 && displayInput <= 100.0) {
      return displayInput / 100.0;
    }
    return displayInput;
  }

  /// 若飞控件为误填的百分刻度（`(1,100]`），在输入框中显示为按比例缩小后的归一值。
  static double _spinFirmwareMispercentToUiDisplay(double firmware) {
    if (firmware > 1.0 && firmware <= 100.0) {
      return firmware / 100.0;
    }
    return firmware;
  }

  ApFirmwareVersion? _parseApFirmwareVersion(TelemetryProvider provider) =>
      ApFirmwareVersion.parse(provider.telemetryData.firmwareVersion);

  static String _vtolSpecLegacyName(String paramName) =>
      paramName == 'Q_LAND_FINAL_SPD' ? 'Q_LAND_SPEED' : paramName;

  bool _copterReadFrom47Name(
    String legacyName,
    Map<String, dynamic> parameters,
    ApFirmwareVersion? version,
  ) {
    if (!ApParamUnitSpec.copterUses47(
        version: version, parameters: parameters)) {
      return false;
    }
    final name47 = ApCopter47ParameterProfile.renamedName(legacyName);
    return name47 != null && parameters.containsKey(name47);
  }

  bool _planeReadFrom47Name(
    String legacyName,
    Map<String, dynamic> parameters,
    ApFirmwareVersion? version,
  ) {
    if (!ApParamUnitSpec.planeUses47(
        version: version, parameters: parameters)) {
      return false;
    }
    final name47 = ApPlane47ParameterProfile.renamedName(legacyName);
    return name47 != null && parameters.containsKey(name47);
  }

  /// 飞控读出或待写入的「飞控件」→ 与垂起 Quick 输入框展示一致。
  double _vtolFirmwareToInputDisplay(
    String paramName,
    double firmwareValue, {
    Map<String, dynamic>? parameters,
    ApFirmwareVersion? version,
  }) {
    final legacy = _vtolSpecLegacyName(paramName);
    if (ApParamUnitSpec.legacyCentidegreeParams.contains(legacy) ||
        ApParamUnitSpec.legacyCentiSpeedParams.contains(legacy) ||
        ApParamUnitSpec.legacyCentiLengthParams.contains(legacy) ||
        ApParamUnitSpec.legacyCentiAccelParams.contains(legacy)) {
      final uses47 = parameters != null
          ? ApParamUnitSpec.planeUses47(
              version: version, parameters: parameters)
          : false;
      final readFrom47 = parameters != null
          ? _planeReadFrom47Name(legacy, parameters, version)
          : false;
      return ApParamUnitSpec.firmwareToUi(
        legacy,
        firmwareValue,
        isPlaneContext: true,
        uses47OnFc: uses47,
        readFrom47Name: readFrom47,
      );
    }
    if (_vtolThrustNormalizedFractionParams.contains(paramName)) {
      return _spinFirmwareMispercentToUiDisplay(firmwareValue);
    }
    return firmwareValue;
  }

  /// 输入框数值 → 飞控待写入数值（4.6 遗留单位 canonical，写飞控时再分流 4.7）。
  double _vtolInputDisplayToFirmware(String paramName, double inputDisplay) {
    final legacy = _vtolSpecLegacyName(paramName);
    if (ApParamUnitSpec.legacyCentidegreeParams.contains(legacy) ||
        ApParamUnitSpec.legacyCentiSpeedParams.contains(legacy) ||
        ApParamUnitSpec.legacyCentiLengthParams.contains(legacy) ||
        ApParamUnitSpec.legacyCentiAccelParams.contains(legacy)) {
      return ApParamUnitSpec.uiToLegacyCanonical(legacy, inputDisplay);
    }
    if (_vtolThrustNormalizedFractionParams.contains(paramName)) {
      return _spinUiPercentOrNormalizedToFirmware(inputDisplay)
          .clamp(0.0, 1.0);
    }
    return inputDisplay;
  }

  /// 垂起输入框在用户编辑后应按归一语义刷新显示的可读文案（依赖 [_pendingVtolParameters] 中已是飞控件）。
  String? _canonicalTextForPendingVtolField(String paramName) {
    final fw = _pendingVtolParameters[paramName];
    if (fw == null) return null;
    final ui = _vtolFirmwareToInputDisplay(paramName, fw);
    return _formatVtolDisplayValue(paramName, ui);
  }

  /// 垂起参数是否应按整数显示（与 _initVtolSettingsControllers 中逻辑一致）
  static bool _isVtolParamDisplayAsInt(String paramName) {
    return paramName.contains('_MS') ||
        paramName.contains('_ALT') ||
        paramName.contains('_ALT_MIN') ||
        paramName.contains('_ALT_MAX') ||
        paramName.contains('_ALT_FINAL') ||
        (paramName.contains('ANGLE_MAX') && paramName != 'Q_ANGLE_MAX') ||
        paramName.contains('HOVER_LEARN') ||
        paramName == 'Q_RTL_MODE' ||
        paramName == 'Q_LAND_ICE_CUT' ||
        paramName == 'Q_M_PWM_TYPE' ||
        paramName == 'Q_WP_JERK' ||
        paramName == 'Q_LOIT_BRK_JERK' ||
        paramName == 'Q_LOIT_BRK_DELAY' ||
        paramName == 'Q_WP_TER_MARGIN' ||
        paramName == 'Q_ASSIST_DELAY' ||
        paramName == 'Q_TILT_MASK' ||
        paramName == 'Q_TILT_TYPE';
  }

  /// 垂起参数保存后显示格式化：整型参数显示为整数，浮点参数按需小数位
  static String _formatVtolDisplayValue(String paramName, double value) {
    if (_isVtolParamDisplayAsInt(paramName)) {
      return value.round().toString();
    }
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(value.abs() < 1 ? 2 : 1);
  }

  /// ????????
  Future<void> _saveLaunchParameter(String paramName, String valueText) async {
    final value = double.tryParse(valueText);
    if (value == null) {
      debugPrint('?? [????] ?????: $valueText');
      return;
    }

    // ???????????????????????
    double clampedValue = value;
    switch (paramName) {
      case 'RTL_ALT':
        // ?????0-1000????100?
        clampedValue = value.clamp(0.0, 1000.0);
        break;
      case 'RTL_ALTITUDE':
        // ArduPlane RTL_ALTITUDE (m)
        clampedValue = value.clamp(-1.0, 1000.0);
        break;
      case 'RTL_RADIUS':
        // ArduPlane RTL_RADIUS (m), 支持负值表示反方向盘旋
        clampedValue = value.clamp(-10000.0, 10000.0);
        break;
      case 'WP_LOITER_RAD':
        // ArduPlane WP_LOITER_RAD (m), 支持负值表示反方向盘旋
        clampedValue = value.clamp(-10000.0, 10000.0);
        break;
      case 'RTL_AUTOLAND':
        // ArduPlane: 0..4（见官方参数说明）
        clampedValue = value.clamp(0.0, 4.0);
        break;
      case 'TECS_LAND_ARSPD':
        // TECS_LAND_ARSPD: -1..127 (m/s)
        clampedValue = value.clamp(-1.0, 127.0);
        break;
      case 'TECS_LAND_THR':
        // TECS_LAND_THR: -1..100 (%)
        clampedValue = value.clamp(-1.0, 100.0);
        break;
      case 'LAND_PF_ARSPD':
        // LAND_PF_ARSPD: 0 禁用
        clampedValue = value.clamp(0.0, 127.0);
        break;
      case 'ANGLE_MAX':
        // ?????????0-90????45?
        clampedValue = value.clamp(0.0, 90.0);
        break;
      case 'PTCH_LIM_MAX_DEG':
        // ??????0-90????35?
        clampedValue = value.clamp(0.0, 90.0);
        break;
      case 'PTCH_LIM_MIN_DEG':
        // ??????-90?0????-30?
        clampedValue = value.clamp(-90.0, 0.0);
        break;
      case 'ROLL_LIMIT_DEG':
        // ??????0-90????60?
        clampedValue = value.clamp(0.0, 90.0);
        break;
    }

    if (clampedValue != value) {
      debugPrint('?? [????] ???????????: $paramName = $value -> $clampedValue');
    }

    _savingParameters[paramName] = DateTime.now();

    final provider =
        Provider.of<TelemetryProvider>(context, listen: false);
    final params = provider.parameters;
    final mavType = provider.telemetryData.mavType;
    final isPlane = mavType == 1 || params['FRAME_CLASS']?.toInt() == 2;
    var writeName = paramName;
    var writeValue = clampedValue;
    if (isPlane) {
      final mapped = ApPlane47ParameterProfile.writeFromLegacy(
        paramName,
        clampedValue,
      );
      if (mapped != null) {
        writeName = mapped.key;
        writeValue = mapped.value;
      }
    } else {
      final mapped = ApCopter47ParameterProfile.writeFromLegacy(
        paramName,
        clampedValue,
      );
      if (mapped != null) {
        writeName = mapped.key;
        writeValue = mapped.value;
      }
    }

    await widget.setParameterSync(writeName, writeValue);
    debugPrint('✅ [抛飞/起飞] $paramName -> $writeName = $writeValue');
  }

  /// 将推断的 FrameType 转为服务器子目录名（与 getSubDirsForCategory 一致，用于上传下拉框初始值）
  String? _frameTypeToServerSubDir(
      FrameType? frameType, VehicleType vehicleType) {
    if (frameType == null) return null;
    if (vehicleType != VehicleType.plane && vehicleType != VehicleType.vtol)
      return null;
    switch (frameType) {
      case FrameType.fourPlusOneVtol:
        // 服务器目录名是中文内部键，不能随界面语言翻译。
        return '4+1垂起';
      case FrameType.fourPlusTwoTilt:
        return '4+2倾转';
      default:
        return frameType.name;
    }
  }

  /// ????????????
  /// ?? (FrameType?, WingspanCategory)
  (FrameType?, WingspanCategory) _inferFrameTypeAndWingspan(
      Map<String, dynamic> parameters) {
    // ?????????
    FrameType? frameType;
    final qFrameClass = parameters['Q_FRAME_CLASS']?.toInt();
    final qFrameType = parameters['Q_FRAME_TYPE']?.toInt();
    final frameTypeValue = parameters['FRAME_TYPE']?.toInt();
    final qTiltType = parameters['Q_TILT_TYPE']?.toInt();

    // ??Q_FRAME_CLASS?FRAME_TYPE??????
    if (qFrameClass == 4) {
      // Y6????Y3?
      if (frameTypeValue == 0) {
        frameType = FrameType.y3VtolTail;
      } else if (frameTypeValue == 2) {
        frameType = FrameType.y3VtolVTail;
      }
    } else if (qFrameClass == 1 && qFrameType == 1) {
      // X????
      if (qTiltType == 1 || parameters['Q_TILT_MASK']?.toInt() != null) {
        // ????
        final tiltMask = parameters['Q_TILT_MASK']?.toInt() ?? 0;
        if (tiltMask == 3) {
          // ??1?2?????????
          frameType = FrameType.twoAxisTilt;
        } else {
          // 4+2??
          frameType = FrameType.fourPlusTwoTilt;
        }
      } else {
        // 4+1??
        frameType = FrameType.fourPlusOneVtol;
      }
    }

    // ???????????????
    WingspanCategory wingspan = WingspanCategory.medium;
    // ????Q_TRANSITION_MS????????
    final transitionMs = parameters['Q_TRANSITION_MS']?.toDouble();
    if (transitionMs != null) {
      if (transitionMs <= 4000) {
        wingspan = WingspanCategory.small;
      } else if (transitionMs >= 6000) {
        wingspan = WingspanCategory.large;
      }
    }

    return (frameType, wingspan);
  }

  /// ????????????
  void _initVtolSettingsControllers(Map<String, dynamic> parameters) {
    // ?????????
    final (frameType, wingspan) = _inferFrameTypeAndWingspan(parameters);

    // ??????
    Map<String, double>? presetParams;
    if (frameType != null && _selectedFcModel != null) {
      final config = FrameParameterPreset.getConfig(
        fcModel: _selectedFcModel!,
        frameType: frameType,
      );
      if (config != null && config.vtolParameters != null) {
        presetParams = config.vtolParameters![wingspan];
      }
    }

    // 显示值优先用飞控当前参数（保存后重开界面才能看到已保存的值），无则用预设，再无则用默认
    final vtolParams = {
      // ??????
      'Q_TILT_ENABLE': parameters['Q_TILT_ENABLE']?.toDouble() ??
          presetParams?['Q_TILT_ENABLE'] ??
          (presetParams != null ? null : 0.0),
      'Q_TILT_MAX': parameters['Q_TILT_MAX']?.toDouble() ??
          presetParams?['Q_TILT_MAX'] ??
          (presetParams != null ? null : 45.0),
      'Q_TILT_RATE_UP': parameters['Q_TILT_RATE_UP']?.toDouble() ??
          presetParams?['Q_TILT_RATE_UP'] ??
          (presetParams != null ? null : 80.0),
      'Q_TILT_RATE_DN': parameters['Q_TILT_RATE_DN']?.toDouble() ??
          presetParams?['Q_TILT_RATE_DN'] ??
          (presetParams != null ? null : 0.0),
      'Q_TILT_YAW_ANGLE': parameters['Q_TILT_YAW_ANGLE']?.toDouble() ??
          presetParams?['Q_TILT_YAW_ANGLE'] ??
          (presetParams != null ? null : 14.0),
      'Q_TILT_FIX_ANGLE': parameters['Q_TILT_FIX_ANGLE']?.toDouble() ??
          presetParams?['Q_TILT_FIX_ANGLE'] ??
          (presetParams != null ? null : 10.0),
      'Q_TILT_FIX_GAIN': parameters['Q_TILT_FIX_GAIN']?.toDouble() ??
          presetParams?['Q_TILT_FIX_GAIN'] ??
          (presetParams != null ? null : 0.5),
      'Q_TILT_MASK': parameters['Q_TILT_MASK']?.toDouble() ??
          presetParams?['Q_TILT_MASK'] ??
          (presetParams != null ? null : 0.0),
      'Q_TILT_TYPE': parameters['Q_TILT_TYPE']?.toDouble() ??
          presetParams?['Q_TILT_TYPE'] ??
          (presetParams != null ? null : 0.0),
      // ??????
      'Q_TRANSITION_MS': parameters['Q_TRANSITION_MS']?.toDouble() ??
          presetParams?['Q_TRANSITION_MS'] ??
          (presetParams != null ? null : 6000.0),
      'Q_BACKTRANS_MS': parameters['Q_BACKTRANS_MS']?.toDouble() ??
          presetParams?['Q_BACKTRANS_MS'] ??
          (presetParams != null ? null : 3000.0),
      'Q_TRAN_PIT_MAX': parameters['Q_TRAN_PIT_MAX']?.toDouble() ??
          presetParams?['Q_TRAN_PIT_MAX'] ??
          (presetParams != null ? null : 3.0),
      'Q_TRANS_DECEL': parameters['Q_TRANS_DECEL']?.toDouble() ??
          presetParams?['Q_TRANS_DECEL'] ??
          (presetParams != null ? null : 2.0),
      // Q_M_SPEED, Q_FW_SPEED, Q_FW_ALT_MIN 在官方 apm.pdef_ArduPlane.xml 中不存在，已从 UI 与预设中移除
      // ??????
      'Q_ASSIST_ANGLE': parameters['Q_ASSIST_ANGLE']?.toDouble() ??
          presetParams?['Q_ASSIST_ANGLE'] ??
          (presetParams != null ? null : 30.0),
      'Q_ASSIST_SPEED': parameters['Q_ASSIST_SPEED']?.toDouble() ??
          presetParams?['Q_ASSIST_SPEED'] ??
          (presetParams != null ? null : null),
      'Q_ASSIST_ALT': parameters['Q_ASSIST_ALT']?.toDouble() ??
          presetParams?['Q_ASSIST_ALT'] ??
          (presetParams != null ? null : 0.0),
      'Q_ASSIST_DELAY': parameters['Q_ASSIST_DELAY']?.toDouble() ??
          presetParams?['Q_ASSIST_DELAY'] ??
          (presetParams != null ? null : 0.5),
      // ??????
      'Q_LAND_FINAL_ALT': parameters['Q_LAND_FINAL_ALT']?.toDouble() ??
          presetParams?['Q_LAND_FINAL_ALT'] ??
          (presetParams != null ? null : 6.0),
      'Q_LAND_FINAL_SPD': ApParamUnitSpec.readFirmwareRaw(
            'Q_LAND_SPEED',
            parameters,
            isPlaneContext: true,
            version: mounted
                ? _parseApFirmwareVersion(
                    Provider.of<TelemetryProvider>(context, listen: false))
                : null,
          ) ??
          parameters['Q_LAND_FINAL_SPD']?.toDouble() ??
          presetParams?['Q_LAND_FINAL_SPD'] ??
          presetParams?['Q_LAND_SPEED'] ??
          (presetParams != null
              ? null
              : ApParamUnitSpec.qLandSpeedDefaultLegacyCmS),
      'Q_LAND_ALTCHG': parameters['Q_LAND_ALTCHG']?.toDouble() ??
          presetParams?['Q_LAND_ALTCHG'] ??
          (presetParams != null ? null : 0.2),
      'Q_LAND_ICE_CUT': parameters['Q_LAND_ICE_CUT']?.toDouble() ??
          presetParams?['Q_LAND_ICE_CUT'] ??
          (presetParams != null ? null : 1.0),
      // ??????
      'Q_M_SPIN_ARM': parameters['Q_M_SPIN_ARM']?.toDouble() ??
          presetParams?['Q_M_SPIN_ARM'] ??
          (presetParams != null ? null : 0.2),
      'Q_M_SPIN_MIN': parameters['Q_M_SPIN_MIN']?.toDouble() ??
          presetParams?['Q_M_SPIN_MIN'] ??
          (presetParams != null ? null : 0.15),
      'Q_M_SPIN_MAX': parameters['Q_M_SPIN_MAX']?.toDouble() ??
          presetParams?['Q_M_SPIN_MAX'] ??
          (presetParams != null ? null : 0.95),
      'Q_M_THST_HOVER': parameters['Q_M_THST_HOVER']?.toDouble() ??
          presetParams?['Q_M_THST_HOVER'] ??
          (presetParams != null ? null : null),
      'Q_M_HOVER_LEARN': parameters['Q_M_HOVER_LEARN']?.toDouble() ??
          presetParams?['Q_M_HOVER_LEARN'] ??
          (presetParams != null ? null : 2.0),
      'Q_M_PWM_MIN': parameters['Q_M_PWM_MIN']?.toDouble() ??
          presetParams?['Q_M_PWM_MIN'] ??
          (presetParams != null ? null : 1000.0),
      'Q_M_PWM_MAX': parameters['Q_M_PWM_MAX']?.toDouble() ??
          presetParams?['Q_M_PWM_MAX'] ??
          (presetParams != null ? null : 2000.0),
      'Q_M_PWM_TYPE': parameters['Q_M_PWM_TYPE']?.toDouble() ??
          presetParams?['Q_M_PWM_TYPE'] ??
          (presetParams != null ? null : 5.0),
      // ?????????
      'Q_ANGLE_MAX': parameters['Q_ANGLE_MAX']?.toDouble() ??
          presetParams?['Q_ANGLE_MAX'] ??
          (presetParams != null ? null : 4500.0),
      // ??????
      'Q_LOIT_SPEED': parameters['Q_LOIT_SPEED']?.toDouble() ??
          parameters['Q_LOITER_SPEED']?.toDouble() ??
          presetParams?['Q_LOIT_SPEED'] ??
          presetParams?['Q_LOITER_SPEED'] ??
          (presetParams != null ? null : null),
      'Q_LOIT_ACC_MAX': parameters['Q_LOIT_ACC_MAX']?.toDouble() ??
          parameters['Q_LOITER_ACC_MAX']?.toDouble() ??
          presetParams?['Q_LOIT_ACC_MAX'] ??
          presetParams?['Q_LOITER_ACC_MAX'] ??
          (presetParams != null ? null : 250.0),
      'Q_LOIT_ANG_MAX': parameters['Q_LOIT_ANG_MAX']?.toDouble() ??
          parameters['Q_LOITER_ANG_MAX']?.toDouble() ??
          presetParams?['Q_LOIT_ANG_MAX'] ??
          presetParams?['Q_LOITER_ANG_MAX'] ??
          (presetParams != null ? null : 15.0),
      'Q_LOIT_BRK_ACCEL': parameters['Q_LOIT_BRK_ACCEL']?.toDouble() ??
          parameters['Q_LOITER_BRK_ACCEL']?.toDouble() ??
          presetParams?['Q_LOIT_BRK_ACCEL'] ??
          presetParams?['Q_LOITER_BRK_ACCEL'] ??
          (presetParams != null ? null : 50.0),
      'Q_LOIT_BRK_DELAY': parameters['Q_LOIT_BRK_DELAY']?.toDouble() ??
          parameters['Q_LOITER_BRK_DELAY']?.toDouble() ??
          presetParams?['Q_LOIT_BRK_DELAY'] ??
          presetParams?['Q_LOITER_BRK_DELAY'] ??
          (presetParams != null ? null : 1.0),
      'Q_LOIT_BRK_JERK': parameters['Q_LOIT_BRK_JERK']?.toDouble() ??
          parameters['Q_LOITER_BRK_JERK']?.toDouble() ??
          presetParams?['Q_LOIT_BRK_JERK'] ??
          presetParams?['Q_LOITER_BRK_JERK'] ??
          (presetParams != null ? null : 250.0),
      // ??????
      'Q_RTL_ALT': parameters['Q_RTL_ALT']?.toDouble() ??
          presetParams?['Q_RTL_ALT'] ??
          (presetParams != null ? null : null),
      'Q_RTL_ALT_MIN': parameters['Q_RTL_ALT_MIN']?.toDouble() ??
          presetParams?['Q_RTL_ALT_MIN'] ??
          (presetParams != null ? null : 45.0),
      'Q_RTL_MODE': parameters['Q_RTL_MODE']?.toDouble() ??
          presetParams?['Q_RTL_MODE'] ??
          (presetParams != null ? null : null),
      // ????????
      'Q_VFWD_ALT': parameters['Q_VFWD_ALT']?.toDouble() ??
          presetParams?['Q_VFWD_ALT'] ??
          (presetParams != null ? null : 0.0),
      'Q_VFWD_GAIN': parameters['Q_VFWD_GAIN']?.toDouble() ??
          presetParams?['Q_VFWD_GAIN'] ??
          (presetParams != null ? null : 0.0),
      // ??????????
      'Q_WP_SPEED': parameters['Q_WP_SPEED']?.toDouble() ??
          presetParams?['Q_WP_SPEED'] ??
          (presetParams != null ? null : 500.0),
      'Q_WP_SPEED_UP': parameters['Q_WP_SPEED_UP']?.toDouble() ??
          presetParams?['Q_WP_SPEED_UP'] ??
          (presetParams != null ? null : 250.0),
      'Q_WP_SPEED_DN': parameters['Q_WP_SPEED_DN']?.toDouble() ??
          presetParams?['Q_WP_SPEED_DN'] ??
          (presetParams != null ? null : 150.0),
      'Q_WP_RADIUS': parameters['Q_WP_RADIUS']?.toDouble() ??
          presetParams?['Q_WP_RADIUS'] ??
          (presetParams != null ? null : 200.0),
      'Q_WP_ACCEL': parameters['Q_WP_ACCEL']?.toDouble() ??
          presetParams?['Q_WP_ACCEL'] ??
          (presetParams != null ? null : 100.0),
      'Q_WP_ACCEL_Z': parameters['Q_WP_ACCEL_Z']?.toDouble() ??
          presetParams?['Q_WP_ACCEL_Z'] ??
          (presetParams != null ? null : 100.0),
      'Q_WP_JERK': parameters['Q_WP_JERK']?.toDouble() ??
          presetParams?['Q_WP_JERK'] ??
          (presetParams != null ? null : 1.0),
      'Q_WP_TER_MARGIN': parameters['Q_WP_TER_MARGIN']?.toDouble() ??
          presetParams?['Q_WP_TER_MARGIN'] ??
          (presetParams != null ? null : 10.0),
    };

    // ???????TextEditingController???null??
    ApFirmwareVersion? version;
    if (mounted) {
      version = _parseApFirmwareVersion(
          Provider.of<TelemetryProvider>(context, listen: false));
    }
    vtolParams.forEach((paramName, value) {
      // ????null??????0.0????????????
      final rawValue = value ?? 0.0;
      final finalValue = _vtolFirmwareToInputDisplay(
        paramName,
        rawValue,
        parameters: parameters,
        version: version,
      );

      String displayValue;
      // ????????????????????????????????
      final isCmUnit = paramName == 'Q_LOIT_SPEED' ||
          paramName == 'Q_WP_SPEED' ||
          paramName == 'Q_WP_SPEED_UP' ||
          paramName == 'Q_WP_SPEED_DN' ||
          paramName == 'Q_WP_RADIUS' ||
          paramName == 'Q_WP_ACCEL' ||
          paramName == 'Q_WP_ACCEL_Z' ||
          paramName == 'Q_LOIT_ACC_MAX' ||
          paramName == 'Q_LOIT_BRK_ACCEL';

      if (paramName.contains('_MS') ||
          paramName.contains('_ALT') ||
          paramName.contains('_ALT_MIN') ||
          paramName.contains('_ALT_MAX') ||
          paramName.contains('_ALT_FINAL') ||
          (paramName.contains('ANGLE_MAX') && paramName != 'Q_ANGLE_MAX') ||
          paramName.contains('HOVER_LEARN') ||
          paramName == 'Q_RTL_MODE' ||
          paramName == 'Q_LAND_ICE_CUT' ||
          paramName == 'Q_M_PWM_TYPE' ||
          paramName == 'Q_WP_JERK' ||
          paramName == 'Q_LOIT_BRK_JERK' ||
          paramName == 'Q_LOIT_BRK_DELAY' ||
          paramName == 'Q_WP_TER_MARGIN' ||
          paramName == 'Q_ASSIST_DELAY' ||
          paramName == 'Q_TILT_MASK' ||
          paramName == 'Q_TILT_TYPE') {
        displayValue = finalValue.toInt().toString();
      } else {
        displayValue = finalValue.toStringAsFixed(
            finalValue == finalValue.toInt()
                ? 0
                : (finalValue.abs() < 1 ? 2 : 1));
      }

      _vtolSettingsControllers[paramName] = TextEditingController(
        text: displayValue,
      );
      // ????????
      _vtolSettingsFocusNodes[paramName] = FocusNode();
    });
  }

  /// ???????????????
  void _updateVtolSettingsFromParameters(Map<String, dynamic> parameters) {
    final vtolParams = [
      'Q_TILT_MAX',
      'Q_TILT_RATE_UP',
      'Q_TILT_RATE_DN',
      'Q_TILT_YAW_ANGLE',
      'Q_TILT_FIX_ANGLE',
      'Q_TILT_FIX_GAIN',
      'Q_TILT_MASK',
      'Q_TILT_TYPE',
      'Q_TRANSITION_MS',
      'Q_BACKTRANS_MS',
      'Q_TRAN_PIT_MAX',
      'Q_TRANS_DECEL',
      'Q_VFWD_ALT',
      'Q_VFWD_GAIN',
      'Q_ASSIST_ANGLE',
      'Q_ASSIST_SPEED',
      'Q_ASSIST_ALT',
      'Q_ASSIST_DELAY',
      'Q_LAND_FINAL_ALT',
      'Q_LAND_FINAL_SPD',
      'Q_LAND_ALTCHG',
      'Q_LAND_ICE_CUT',
      'Q_M_SPIN_ARM',
      'Q_M_SPIN_MIN',
      'Q_M_SPIN_MAX',
      'Q_M_THST_HOVER',
      'Q_M_HOVER_LEARN',
      'Q_M_PWM_MIN',
      'Q_M_PWM_MAX',
      'Q_M_PWM_TYPE',
      'Q_ANGLE_MAX',
      'Q_LOIT_SPEED',
      'Q_LOIT_ACC_MAX',
      'Q_LOIT_ANG_MAX',
      'Q_LOIT_BRK_ACCEL',
      'Q_LOIT_BRK_DELAY',
      'Q_LOIT_BRK_JERK',
      'Q_RTL_ALT',
      'Q_RTL_ALT_MIN',
      'Q_RTL_MODE',
      'Q_WP_SPEED',
      'Q_WP_SPEED_UP',
      'Q_WP_SPEED_DN',
      'Q_WP_RADIUS',
      'Q_WP_ACCEL',
      'Q_WP_ACCEL_Z',
      'Q_WP_JERK',
      'Q_WP_TER_MARGIN',
    ];

    // ?????????
    final now = DateTime.now();
    _savingParameters.removeWhere((paramName, saveTime) {
      return now.difference(saveTime) > _parameterSaveIgnoreDuration;
    });

    for (final paramName in vtolParams) {
      if (_pendingVtolParameters.containsKey(paramName)) continue;
      if (_savingParameters.containsKey(paramName)) {
        final saveTime = _savingParameters[paramName]!;
        if (now.difference(saveTime) <= _parameterSaveIgnoreDuration) continue;
        _savingParameters.remove(paramName);
      }
      final controller = _vtolSettingsControllers[paramName];
      final focusNode = _vtolSettingsFocusNodes[paramName];
      if (controller == null || focusNode == null || focusNode.hasFocus)
        continue;
      ApFirmwareVersion? version;
      if (mounted) {
        version = _parseApFirmwareVersion(
            Provider.of<TelemetryProvider>(context, listen: false));
      }
      final legacy = _vtolSpecLegacyName(paramName);
      double? rawValue;
      if (ApParamUnitSpec.legacyCentiSpeedParams.contains(legacy) ||
          ApParamUnitSpec.legacyCentiLengthParams.contains(legacy) ||
          ApParamUnitSpec.legacyCentiAccelParams.contains(legacy) ||
          ApParamUnitSpec.legacyCentidegreeParams.contains(legacy)) {
        rawValue = ApParamUnitSpec.readFirmwareRaw(
          legacy,
          parameters,
          isPlaneContext: true,
          version: version,
        );
      } else {
        rawValue = parameters[paramName]?.toDouble();
      }
      if (rawValue == null) continue;
      final displayValue = _vtolFirmwareToInputDisplay(
        paramName,
        rawValue,
        parameters: parameters,
        version: version,
      );
      final displayStr = _formatVtolDisplayValue(paramName, displayValue);
      if (controller.text != displayStr) controller.text = displayStr;
    }
  }

  /// 初始化多轴设置参数控制器（输入框为「显示单位」，与飞控原始值转换见 [_copterFirmwareToDisplay]）
  void _initCopterSettingsControllers(Map<String, dynamic> parameters) {
    ApFirmwareVersion? version;
    if (mounted) {
      version = _parseApFirmwareVersion(
          Provider.of<TelemetryProvider>(context, listen: false));
    }
    double fw(String k, double def) =>
        ApParamUnitSpec.readFirmwareRaw(
              k,
              parameters,
              isPlaneContext: false,
              version: version,
            ) ??
            def;

    final firmwareDefaults = <String, double>{
      'MOT_PWM_MIN': fw('MOT_PWM_MIN', 1000.0),
      'MOT_PWM_MAX': fw('MOT_PWM_MAX', 2000.0),
      'MOT_THST_EXPO': fw('MOT_THST_EXPO', 0.4),
      'MOT_YAW_HEADROOM': fw('MOT_YAW_HEADROOM', 50.0),
      'MOT_SPIN_ARM': fw('MOT_SPIN_ARM', 0.1),
      'MOT_SPIN_MIN': fw('MOT_SPIN_MIN', 0.15),
      'MOT_SPIN_MAX': fw('MOT_SPIN_MAX', 0.95),
      'MOT_THST_HOVER': fw('MOT_THST_HOVER', 0.39),
      'PILOT_SPEED': fw('PILOT_SPEED', 500.0),
      'PILOT_SPEED_UP': fw('PILOT_SPEED_UP', 250.0),
      'PILOT_SPEED_DN': fw('PILOT_SPEED_DN', 150.0),
      'PILOT_ACCEL_Z': fw('PILOT_ACCEL_Z', 250.0),
      'ANGLE_MAX': fw('ANGLE_MAX', 3000.0),
      'MC_ROLLRATE_MAX': fw('MC_ROLLRATE_MAX', 300.0),
      'MC_PITCHRATE_MAX': fw('MC_PITCHRATE_MAX', 300.0),
      'MC_YAWRATE_MAX': fw('MC_YAWRATE_MAX', 180.0),
      'MC_ACRO_R_RATE': fw('MC_ACRO_R_RATE', 360.0),
      'MC_ACRO_P_RATE': fw('MC_ACRO_P_RATE', 360.0),
      'MC_ACRO_Y_RATE': fw('MC_ACRO_Y_RATE', 360.0),
      'WP_LOITER_RAD': fw('WP_LOITER_RAD', 200.0),
      'WPNAV_LOIT_SPEED': ApParamUnitSpec.readFirmwareRaw(
            'WPNAV_LOIT_SPEED',
            parameters,
            isPlaneContext: false,
            version: version,
          ) ??
          ApParamUnitSpec.readFirmwareRaw(
            'WPNAV_SPEED',
            parameters,
            isPlaneContext: false,
            version: version,
          ) ??
          300.0,
      'LOIT_ACC_MAX': fw('LOIT_ACC_MAX', 500.0),
      'LOIT_ANG_MAX': fw('LOIT_ANG_MAX', 0.0),
      'LOIT_BRK_ACCEL': fw('LOIT_BRK_ACCEL', 250.0),
      'LOIT_BRK_DELAY': fw('LOIT_BRK_DELAY', 1.0),
      'RTL_ALT': fw('RTL_ALT', 1500.0),
      'RTL_SPEED': fw('RTL_SPEED', 0.0),
      'WPNAV_SPEED': fw('WPNAV_SPEED', 500.0),
      'WPNAV_SPEED_UP': fw('WPNAV_SPEED_UP', 250.0),
      'WPNAV_SPEED_DN': fw('WPNAV_SPEED_DN', 150.0),
      'WPNAV_RADIUS': fw('WPNAV_RADIUS', 200.0),
      'WPNAV_ACCEL': fw('WPNAV_ACCEL', 250.0),
      'WPNAV_JERK': fw('WPNAV_JERK', 500.0),
    };

    for (final e in firmwareDefaults.entries) {
      final displayVal = _copterFirmwareToDisplay(
        e.key,
        e.value,
        parameters: parameters,
        version: version,
      );
      final displayStr = _formatCopterDisplayValue(e.key, displayVal);
      _copterSettingsControllers[e.key] =
          TextEditingController(text: displayStr);
      _copterSettingsFocusNodes[e.key] = FocusNode();
    }
  }

  /// 从飞控刷新多轴设置参数
  void _updateCopterSettingsFromParameters(Map<String, dynamic> parameters) {
    ApFirmwareVersion? version;
    if (mounted) {
      version = _parseApFirmwareVersion(
          Provider.of<TelemetryProvider>(context, listen: false));
    }
    for (final paramName in _copterParamNamesForRefresh) {
      if (_pendingCopterParameters.containsKey(paramName)) continue;
      if (_savingParameters.containsKey(paramName)) {
        final saveTime = _savingParameters[paramName]!;
        if (DateTime.now().difference(saveTime) <=
            _parameterSaveIgnoreDuration) {
          continue;
        }
        _savingParameters.remove(paramName);
      }
      final controller = _copterSettingsControllers[paramName];
      final focusNode = _copterSettingsFocusNodes[paramName];
      if (controller == null || focusNode == null || focusNode.hasFocus)
        continue;
      var rawValue = ApParamUnitSpec.readFirmwareRaw(
        paramName,
        parameters,
        isPlaneContext: false,
        version: version,
      );
      if (paramName == 'WPNAV_LOIT_SPEED' && rawValue == null) {
        rawValue = ApParamUnitSpec.readFirmwareRaw(
          'WPNAV_SPEED',
          parameters,
          isPlaneContext: false,
          version: version,
        );
      }
      if (rawValue == null) continue;
      final displayVal = _copterFirmwareToDisplay(
        paramName,
        rawValue,
        parameters: parameters,
        version: version,
      );
      final displayStr = _formatCopterDisplayValue(paramName, displayVal);
      if (controller.text != displayStr) controller.text = displayStr;
    }
  }

  double _copterFirmwareToDisplay(
    String paramName,
    double firmware, {
    Map<String, dynamic>? parameters,
    ApFirmwareVersion? version,
  }) {
    final uses47 = parameters != null
        ? ApParamUnitSpec.copterUses47(
            version: version, parameters: parameters)
        : false;
    final readFrom47 = parameters != null
        ? _copterReadFrom47Name(paramName, parameters, version)
        : false;
    return ApParamUnitSpec.firmwareToUi(
      paramName,
      firmware,
      isPlaneContext: false,
      uses47OnFc: uses47,
      readFrom47Name: readFrom47,
    );
  }

  double _copterDisplayToFirmware(String paramName, double display) =>
      ApParamUnitSpec.uiToLegacyCanonical(paramName, display);

  /// 多轴 Quick 输入：待保存值为飞控件，编辑后回填输入框时需经 [_copterFirmwareToDisplay]。
  String? _canonicalTextForPendingCopterField(String paramName) {
    final fw = _pendingCopterParameters[paramName];
    if (fw == null) return null;
    final ui = _copterFirmwareToDisplay(paramName, fw);
    return _formatCopterDisplayValue(paramName, ui);
  }

  String _formatCopterDisplayValue(String paramName, double displayValue) {
    if (paramName == 'WP_LOITER_RAD' ||
        paramName == 'WPNAV_LOIT_SPEED' ||
        paramName == 'WPNAV_SPEED' ||
        paramName == 'WPNAV_SPEED_UP' ||
        paramName == 'WPNAV_SPEED_DN' ||
        paramName == 'WPNAV_RADIUS' ||
        paramName == 'WPNAV_ACCEL' ||
        paramName == 'WPNAV_JERK' ||
        paramName == 'PILOT_SPEED' ||
        paramName == 'PILOT_SPEED_UP' ||
        paramName == 'PILOT_SPEED_DN' ||
        paramName == 'PILOT_ACCEL_Z' ||
        paramName == 'RTL_SPEED' ||
        paramName == 'RTL_ALT' ||
        paramName == 'LOIT_ACC_MAX' ||
        paramName == 'LOIT_BRK_ACCEL') {
      return displayValue
          .toStringAsFixed(displayValue == displayValue.toInt() ? 0 : 1);
    }
    if (_copterCentidegreeParams.contains(paramName)) {
      return displayValue
          .toStringAsFixed(displayValue == displayValue.toInt() ? 0 : 1);
    }
    if (paramName == 'LOIT_BRK_DELAY') {
      return displayValue
          .toStringAsFixed(displayValue == displayValue.toInt() ? 0 : 2);
    }
    return displayValue.toStringAsFixed(displayValue == displayValue.toInt()
        ? 0
        : (displayValue.abs() < 1 ? 2 : 1));
  }

  /// 方案 B：固定翼/QuadPlane 刷新时请求的参数名（ArduPlane 专有）
  static const List<String> _launchParamNamesPlane = [
    'LAUNCH_SPEED',
    'LAUNCH_ALT',
    'TKOFF_ROTATE_SPD',
    'TKOFF_THR_MINSPD',
    'TKOFF_ALT',
    'TKOFF_DIST',
    'TKOFF_LVL_ALT',
    'TKOFF_LVL_PITCH',
    'TKOFF_THR_MAX',
    'TKOFF_THR_MINACC',
    'RTL_ALTITUDE',
    'RTL_RADIUS',
    'RTL_AUTOLAND',
    'TECS_LAND_ARSPD',
    'TECS_LAND_THR',
    'LAND_PF_ARSPD',
    'WP_LOITER_RAD',
    'NAVL1_PERIOD',
    'PTCH_LIM_MAX_DEG',
    'PTCH_LIM_MIN_DEG',
    'ROLL_LIMIT_DEG',
  ];

  /// 方案 B：多旋翼固定翼设置刷新时请求的参数名（Copter 专有）
  static const List<String> _launchParamNamesCopter = [
    'TKOFF_ALT',
    'TKOFF_DIST',
    'TKOFF_LVL_ALT',
    'TKOFF_LVL_PITCH',
    'TKOFF_THR_MAX',
    'TKOFF_THR_MINACC',
    'RTL_ALT',
    'LAND_SPEED',
    'RTL_LOITER_RAD',
    'NAV_LOITER_RAD',
    'ANGLE_MAX',
    'WP_LOITER_RAD',
    'PTCH_LIM_MAX_DEG',
    'PTCH_LIM_MIN_DEG',
    'ROLL_LIMIT_DEG',
  ];

  /// ArduCopter：界面以度显示，飞控存百分度（×100）
  static Set<String> get _copterCentidegreeParams =>
      ApParamUnitSpec.legacyCentidegreeParams;

  static const List<String> _copterParamNamesForRefresh = [
    'MOT_PWM_MIN',
    'MOT_PWM_MAX',
    'MOT_THST_EXPO',
    'MOT_YAW_HEADROOM',
    'MOT_SPIN_ARM',
    'MOT_SPIN_MIN',
    'MOT_SPIN_MAX',
    'MOT_THST_HOVER',
    'PILOT_SPEED',
    'PILOT_SPEED_UP',
    'PILOT_SPEED_DN',
    'PILOT_ACCEL_Z',
    'ANGLE_MAX',
    'MC_ROLLRATE_MAX',
    'MC_PITCHRATE_MAX',
    'MC_YAWRATE_MAX',
    'MC_ACRO_R_RATE',
    'MC_ACRO_P_RATE',
    'MC_ACRO_Y_RATE',
    'WP_LOITER_RAD',
    'WPNAV_LOIT_SPEED',
    'LOIT_ACC_MAX',
    'LOIT_ANG_MAX',
    'LOIT_BRK_ACCEL',
    'LOIT_BRK_DELAY',
    'RTL_ALT',
    'RTL_SPEED',
    'WPNAV_SPEED',
    'WPNAV_SPEED_UP',
    'WPNAV_SPEED_DN',
    'WPNAV_RADIUS',
    'WPNAV_ACCEL',
    'WPNAV_JERK',
  ];

  /// 从飞控刷新多轴参数（方案 C：协议提示与等待策略）
  Future<void> _refreshCopterParametersFromFc() async {
    if (!mounted) return;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (!provider.isConnected) {
      CustomAlert.showError(
          context, AppLocalizations.of(context)!.notConnectedCannotRefresh,
          duration: const Duration(seconds: 2));
      return;
    }
    if (provider.isCrsfProtocol) {
      CustomAlert.showError(
          context,
          AppLocalizations.of(context)!
              .quickSettingsNameRefreshUnsupportedInProtocol,
          duration: const Duration(seconds: 2));
      return;
    }
    _pendingCopterParameters.clear();
    provider.invalidateParametersByNames(_copterParamNamesForRefresh);
    provider.requestParametersByNames(_copterParamNamesForRefresh);
    await _waitForParamsOrTimeout(provider, _copterParamNamesForRefresh,
        maxWaitMs: 4000);
    if (!mounted) return;
    final parameters = provider.parameters;
    _updateCopterSettingsFromParameters(parameters);
    await Future.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;
    _updateCopterSettingsFromParameters(provider.parameters);
    setState(() {});
  }

  /// 将待保存的多轴参数批量写入飞控（仅点「保存」时调用）
  Future<void> _savePendingCopterParameters() async {
    if (_pendingCopterParameters.isEmpty ||
        _isSavingCopterParameters ||
        !mounted) return;
    final screenContext = context;
    setState(() => _isSavingCopterParameters = true);
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final version = _parseApFirmwareVersion(provider);
    final toSave = Map<String, double>.from(_pendingCopterParameters);
    int successCount = 0;
    int failCount = 0;
    for (final entry in toSave.entries) {
      final paramName = entry.key;
      final value = entry.value;
      final write = ApParamUnitSpec.legacyCanonicalToFirmwareWrite(
        paramName,
        value,
        isPlaneContext: false,
        version: version,
        parameters: provider.parameters,
      );
      try {
        final success =
            await widget.setParameterSync(write.key, write.value);
        if (!mounted) break;
        if (success) {
          _savingParameters[paramName] = DateTime.now();
          successCount++;
          await Future.delayed(const Duration(milliseconds: 150));
        } else {
          failCount++;
        }
      } catch (_) {
        if (screenContext.mounted) failCount++;
      }
    }
    if (screenContext.mounted) {
      for (final key in toSave.keys) _pendingCopterParameters.remove(key);
      setState(() => _isSavingCopterParameters = false);
      final localizations = AppLocalizations.of(screenContext)!;
      if (failCount > 0 && successCount == 0) {
        CustomAlert.showError(
            screenContext, localizations.parameterSetFailed(toSave.keys.first),
            duration: const Duration(seconds: 2));
      } else if (failCount > 0) {
        CustomAlert.showError(screenContext,
            '${localizations.parameterSetFailed(toSave.keys.first)} ($failCount)',
            duration: const Duration(seconds: 2));
      }
    }
  }

  /// 多轴参数编辑后仅入待保存，不写飞控；写飞控由「保存」按钮触发（存飞控原始单位）
  void _onCopterValueChanged(String paramName, double displayValue) {
    final firmware = _copterDisplayToFirmware(paramName, displayValue);
    setState(() => _pendingCopterParameters[paramName] = firmware);
  }

  static const List<String> _vtolParamNamesForRefresh = [
    'Q_TILT_ENABLE',
    'Q_TILT_MAX',
    'Q_TILT_RATE_UP',
    'Q_TILT_RATE_DN',
    'Q_TILT_YAW_ANGLE',
    'Q_TILT_FIX_ANGLE',
    'Q_TILT_FIX_GAIN',
    'Q_TILT_MASK',
    'Q_TILT_TYPE',
    'Q_TRANSITION_MS',
    'Q_BACKTRANS_MS',
    'Q_TRAN_PIT_MAX',
    'Q_TRANS_DECEL',
    'Q_VFWD_ALT',
    'Q_VFWD_GAIN',
    'Q_ASSIST_ANGLE',
    'Q_ASSIST_SPEED',
    'Q_ASSIST_ALT',
    'Q_ASSIST_DELAY',
    'Q_LAND_FINAL_ALT',
    'Q_LAND_FINAL_SPD',
    'Q_LAND_ALTCHG',
    'Q_LAND_ICE_CUT',
    'Q_M_SPIN_ARM',
    'Q_M_SPIN_MIN',
    'Q_M_SPIN_MAX',
    'Q_M_THST_HOVER',
    'Q_M_HOVER_LEARN',
    'Q_M_PWM_MIN',
    'Q_M_PWM_MAX',
    'Q_M_PWM_TYPE',
    'Q_ANGLE_MAX',
    'Q_LOIT_SPEED',
    'Q_LOIT_ACC_MAX',
    'Q_LOIT_ANG_MAX',
    'Q_LOIT_BRK_ACCEL',
    'Q_LOIT_BRK_DELAY',
    'Q_LOIT_BRK_JERK',
    'Q_RTL_ALT',
    'Q_RTL_ALT_MIN',
    'Q_RTL_MODE',
    'Q_WP_SPEED',
    'Q_WP_SPEED_UP',
    'Q_WP_SPEED_DN',
    'Q_WP_RADIUS',
    'Q_WP_ACCEL',
    'Q_WP_ACCEL_Z',
    'Q_WP_JERK',
    'Q_WP_TER_MARGIN',
  ];

  /// 从飞控刷新垂起参数（方案 C：协议提示与等待策略）
  Future<void> _refreshVtolParametersFromFc() async {
    if (!mounted) return;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (!provider.isConnected) {
      CustomAlert.showError(
          context, AppLocalizations.of(context)!.notConnectedCannotRefresh,
          duration: const Duration(seconds: 2));
      return;
    }
    if (provider.isCrsfProtocol) {
      CustomAlert.showError(
          context,
          AppLocalizations.of(context)!
              .quickSettingsNameRefreshUnsupportedInProtocol,
          duration: const Duration(seconds: 2));
      return;
    }
    final paramNames = _vtolParamNamesForRefresh;
    setState(() {
      _vtolNamedRefreshBusy = true;
      _vtolNamedRefreshTotal = paramNames.length;
      _vtolNamedRefreshReceived = 0;
    });
    void tickProgress() {
      if (!mounted || !_vtolNamedRefreshBusy) return;
      final received =
          paramNames.where((k) => provider.parameters.containsKey(k)).length;
      if (received != _vtolNamedRefreshReceived) {
        setState(() => _vtolNamedRefreshReceived = received);
      }
    }

    try {
      _pendingVtolParameters.clear();
      provider.invalidateParametersByNames(paramNames);
      provider.requestParametersByNames(paramNames);
      final computedMax = paramNames.length * _paramRequestStaggerMs +
          _paramRefreshExtraMarginMs +
          _paramRefreshPollReserveMs +
          3000;
      final maxWaitMs = computedMax.clamp(8000, 60000);
      tickProgress();
      await _waitForParamsOrTimeout(provider, paramNames,
          maxWaitMs: maxWaitMs, onProgress: tickProgress);
      if (!mounted) return;
      final parameters = provider.parameters;
      _updateVtolSettingsFromParameters(parameters);
      await Future.delayed(const Duration(milliseconds: 150));
      if (!mounted) return;
      _updateVtolSettingsFromParameters(provider.parameters);
      setState(() => _vtolRefreshTick++);
    } finally {
      if (context.mounted) {
        setState(() {
          _vtolNamedRefreshBusy = false;
          _vtolNamedRefreshTotal = 0;
          _vtolNamedRefreshReceived = 0;
        });
      }
    }
  }

  /// 将待保存的垂起参数批量写入飞控（与 PID 一致，仅点“保存”时调用）
  Future<void> _savePendingVtolParameters() async {
    if (_pendingVtolParameters.isEmpty || _isSavingVtolParameters || !mounted)
      return;
    final screenContext = context;
    setState(() => _isSavingVtolParameters = true);
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final version = _parseApFirmwareVersion(provider);
    final toSave = Map<String, double>.from(_pendingVtolParameters);
    int successCount = 0;
    int failCount = 0;
    for (final entry in toSave.entries) {
      final paramName = entry.key;
      final legacy = _vtolSpecLegacyName(paramName);
      final value = entry.value;
      final write = ApParamUnitSpec.legacyCentiSpeedParams.contains(legacy) ||
              ApParamUnitSpec.legacyCentiLengthParams.contains(legacy) ||
              ApParamUnitSpec.legacyCentiAccelParams.contains(legacy) ||
              ApParamUnitSpec.legacyCentidegreeParams.contains(legacy)
          ? ApParamUnitSpec.legacyCanonicalToFirmwareWrite(
              legacy,
              value,
              isPlaneContext: true,
              version: version,
              parameters: provider.parameters,
            )
          : MapEntry(paramName, value);
      try {
        final success =
            await widget.setParameterSync(write.key, write.value);
        if (!mounted) break;
        if (success) {
          _savingParameters[write.key] = DateTime.now();
          _savingParameters[paramName] = DateTime.now();
          successCount++;
          await Future.delayed(const Duration(milliseconds: 150));
        } else {
          failCount++;
        }
      } catch (_) {
        if (screenContext.mounted) failCount++;
      }
    }
    if (screenContext.mounted) {
      for (final key in toSave.keys) _pendingVtolParameters.remove(key);
      setState(() => _isSavingVtolParameters = false);
      final localizations = AppLocalizations.of(screenContext)!;
      if (failCount > 0 && successCount == 0) {
        CustomAlert.showError(
            screenContext, localizations.parameterSetFailed(toSave.keys.first),
            duration: const Duration(seconds: 2));
      } else if (failCount > 0) {
        CustomAlert.showError(screenContext,
            '${localizations.parameterSetFailed(toSave.keys.first)} ($failCount)',
            duration: const Duration(seconds: 2));
      }
    }
  }

  /// 垂起参数编辑后仅入待保存（与 PID 一致），不写飞控；写飞控由“保存”按钮触发
  void _onVtolValueChanged(String paramName, double displayValue) {
    final paramValue = _vtolInputDisplayToFirmware(paramName, displayValue);
    setState(() => _pendingVtolParameters[paramName] = paramValue);
  }

  /// 单参数即时写飞控（保留供其他入口使用；垂起界面已改为“保存”按钮批量写入）
  Future<void> _saveVtolParameter(String paramName, String valueText) async {
    final value = double.tryParse(valueText);
    if (value == null) {
      debugPrint('?? [????] ?????: $valueText');
      return;
    }
    final paramValue = _vtolInputDisplayToFirmware(paramName, value);
    _savingParameters[paramName] = DateTime.now();
    await widget.setParameterSync(paramName, paramValue);
    debugPrint('[VTOL param] $paramName = $paramValue (displayInput: $value)');
  }

  /// 与 [TelemetryProvider.requestParametersByNames] 的错开发送间隔一致
  static const int _paramRequestStaggerMs = 25;
  static const int _paramRefreshExtraMarginMs = 500;

  /// 轮询阶段至少保留的窗口，避免最小等待占满 maxWaitMs 后无法再查缺键
  static const int _paramRefreshPollReserveMs = 400;

  /// 方案 C：先等错发完毕，再轮询直到参数键齐全或超时（可与 [invalidateParametersByNames] 配合）
  Future<void> _waitForParamsOrTimeout(
    TelemetryProvider provider,
    List<String> paramNames, {
    int maxWaitMs = 2000,
    int staggerMsPerParam = _paramRequestStaggerMs,
    int extraMarginMs = _paramRefreshExtraMarginMs,
    void Function()? onProgress,
  }) async {
    if (paramNames.isEmpty) return;
    final start = DateTime.now();
    final deadline = start.add(Duration(milliseconds: maxWaitMs));
    final idealMin = paramNames.length * staggerMsPerParam + extraMarginMs;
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

  /// 固定翼 / 垂起按名刷新时的遮罩 + 进度（文案与 PID 页共用 l10n）
  Widget _buildQuickNamedRefreshOverlay(BuildContext context,
      {required bool forLaunch}) {
    final busy = forLaunch ? _launchNamedRefreshBusy : _vtolNamedRefreshBusy;
    if (!busy) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final total = forLaunch ? _launchNamedRefreshTotal : _vtolNamedRefreshTotal;
    final received =
        forLaunch ? _launchNamedRefreshReceived : _vtolNamedRefreshReceived;
    final progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
    final scrimColor = isLight
        ? Colors.black.withValues(alpha: 0.18)
        : Colors.black.withValues(alpha: 0.38);
    final titleColor = isLight ? scheme.onSurface : glass.onSurface;
    final bodyColor =
        isLight ? scheme.onSurfaceVariant : glass.onSurfaceVariant;
    final borderColor = isLight
        ? scheme.outlineVariant.withValues(alpha: 0.65)
        : glass.outlineVariant.withValues(alpha: 0.35);
    final trackColor = isLight
        ? scheme.surfaceContainerHighest.withValues(alpha: 0.8)
        : glass.outlineVariant.withValues(alpha: 0.25);
    final progressBody = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 42,
          height: 42,
          child: CircularProgressIndicator(
            strokeWidth: 3.2,
            color: scheme.primary,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          l10n.refreshingParameters,
          style: TextStyle(
            color: titleColor,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          l10n.pidNamedRefreshSubtitle,
          style: TextStyle(
            color: bodyColor,
            fontSize: AgcType.bodySmall,
            height: 1.4,
          ),
          textAlign: TextAlign.center,
        ),
        if (total > 0) ...[
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(AgcRadius.xs),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: trackColor,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            l10n.pidNamedRefreshProgress(received, total),
            style: TextStyle(
              color: bodyColor,
              fontSize: 13,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
    return Positioned.fill(
      child: AbsorbPointer(
        child: Material(
          color: scrimColor,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: isLight
                  ? Card(
                      elevation: 3,
                      shadowColor: Colors.black26,
                      color: scheme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AgcRadius.md),
                        side: BorderSide(color: borderColor),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 22, vertical: 22),
                        child: progressBody,
                      ),
                    )
                  : AgcFlatMissionPanel(
                      borderRadius: AgcRadius.md,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 22, vertical: 22),
                      child: progressBody,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  /// 方案 B：按飞控固件类型选择固定翼刷新参数列表，使界面与飞控一致
  List<String> _getLaunchParamNamesForRefresh(TelemetryProvider provider) {
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      provider.parameters,
      provider.telemetryData.mavType,
      firmwareVersion: provider.telemetryData.firmwareVersion,
      firmwareName: provider.telemetryData.firmwareName,
    );
    switch (vehicleType) {
      case VehicleType.copter:
        return _launchParamNamesCopter;
      case VehicleType.plane:
      case VehicleType.vtol:
        return _launchParamNamesPlane;
      default:
        return _launchParamNamesPlane;
    }
  }

  /// 从飞控刷新固定翼参数（方案 B 按固件类型选列表；方案 C 协议提示与等待策略）
  Future<void> _refreshLaunchParametersFromFc() async {
    if (!mounted) return;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (!provider.isConnected) {
      CustomAlert.showError(
          context, AppLocalizations.of(context)!.notConnectedCannotRefresh,
          duration: const Duration(seconds: 2));
      return;
    }
    if (provider.isCrsfProtocol) {
      CustomAlert.showError(
          context,
          AppLocalizations.of(context)!
              .quickSettingsNameRefreshUnsupportedInProtocol,
          duration: const Duration(seconds: 2));
      return;
    }
    final paramNames = _getLaunchParamNamesForRefresh(provider);
    setState(() {
      _launchNamedRefreshBusy = true;
      _launchNamedRefreshTotal = paramNames.length;
      _launchNamedRefreshReceived = 0;
    });
    void tickProgress() {
      if (!mounted || !_launchNamedRefreshBusy) return;
      final received =
          paramNames.where((k) => provider.parameters.containsKey(k)).length;
      if (received != _launchNamedRefreshReceived) {
        setState(() => _launchNamedRefreshReceived = received);
      }
    }

    try {
      _pendingLaunchParameters.clear();
      provider.invalidateParametersByNames(paramNames);
      provider.requestParametersByNames(paramNames);
      final computedMax = paramNames.length * _paramRequestStaggerMs +
          _paramRefreshExtraMarginMs +
          _paramRefreshPollReserveMs +
          3000;
      final maxWaitMs = computedMax.clamp(8000, 60000);
      tickProgress();
      await _waitForParamsOrTimeout(provider, paramNames,
          maxWaitMs: maxWaitMs, onProgress: tickProgress);
      if (!mounted) return;
      final parameters = provider.parameters;
      _updateLaunchSettingsFromParameters(context, parameters);
      await Future.delayed(const Duration(milliseconds: 150));
      if (!mounted) return;
      _updateLaunchSettingsFromParameters(context, provider.parameters);
      setState(() => _launchRefreshTick++);
    } finally {
      if (context.mounted) {
        setState(() {
          _launchNamedRefreshBusy = false;
          _launchNamedRefreshTotal = 0;
          _launchNamedRefreshReceived = 0;
        });
      }
    }
  }

  /// 将待保存的固定翼参数批量写入飞控（仅点“保存”时调用）
  Future<void> _savePendingLaunchParameters() async {
    if (_pendingLaunchParameters.isEmpty ||
        _isSavingLaunchParameters ||
        !mounted) return;
    final screenContext = context;
    setState(() => _isSavingLaunchParameters = true);
    final toSave = Map<String, double>.from(_pendingLaunchParameters);
    int successCount = 0;
    int failCount = 0;
    for (final entry in toSave.entries) {
      final paramName = entry.key;
      final value = entry.value;
      try {
        final success = await widget.setParameterSync(paramName, value);
        if (!mounted) break;
        if (success) {
          _savingParameters[paramName] = DateTime.now();
          successCount++;
          await Future.delayed(const Duration(milliseconds: 150));
        } else {
          failCount++;
        }
      } catch (_) {
        if (screenContext.mounted) failCount++;
      }
    }
    if (screenContext.mounted) {
      for (final key in toSave.keys) _pendingLaunchParameters.remove(key);
      setState(() => _isSavingLaunchParameters = false);
      final localizations = AppLocalizations.of(screenContext)!;
      if (failCount > 0 && successCount == 0) {
        CustomAlert.showError(
            screenContext, localizations.parameterSetFailed(toSave.keys.first),
            duration: const Duration(seconds: 2));
      } else if (failCount > 0) {
        CustomAlert.showError(screenContext,
            '${localizations.parameterSetFailed(toSave.keys.first)} ($failCount)',
            duration: const Duration(seconds: 2));
      }
    }
  }

  /// 固定翼参数编辑后仅入待保存，不写飞控；写飞控由“保存”按钮触发
  void _onLaunchValueChanged(String paramName, double value) {
    setState(() => _pendingLaunchParameters[paramName] = value);
  }

  String _copterFrameDisplayName(CopterFrameType type) {
    final loc = AppLocalizations.of(context)!;
    switch (type) {
      case CopterFrameType.quadPlus:
        return loc.quickSettingsFrameQuadPlus;
      case CopterFrameType.quadX:
        return loc.quickSettingsFrameQuadX;
      case CopterFrameType.quadWide:
        return loc.quickSettingsFrameQuadWide;
      case CopterFrameType.quadHTail:
        return loc.quickSettingsFrameQuadHTail;
      case CopterFrameType.quadVTail:
        return loc.quickSettingsFrameQuadVTail;
      case CopterFrameType.quadATail:
        return loc.quickSettingsFrameQuadATail;
      case CopterFrameType.hexPlus:
        return loc.quickSettingsFrameHexPlus;
      case CopterFrameType.hexX:
        return loc.quickSettingsFrameHexX;
      case CopterFrameType.y6:
        return loc.quickSettingsFrameY6;
      case CopterFrameType.y6B:
        return loc.quickSettingsFrameY6B;
      case CopterFrameType.y6F:
        return loc.quickSettingsFrameY6F;
      case CopterFrameType.octa:
        return loc.quickSettingsFrameOcta;
      case CopterFrameType.octaX:
        return loc.quickSettingsFrameOctaX;
      case CopterFrameType.octaQuad:
        return loc.quickSettingsFrameOctaQuad;
      case CopterFrameType.octaQuadX:
        return loc.quickSettingsFrameOctaQuadX;
      case CopterFrameType.tri:
        return loc.quickSettingsFrameTri;
      default:
        return type.name;
    }
  }

  /// ??????????????QGC???
  Widget _buildCopterFrameSelector(
      BuildContext context, Map<String, dynamic> parameters) {
    final frameClassRaw = parameters['FRAME_CLASS']?.toInt();
    final frameTypeRaw = parameters['FRAME_TYPE']?.toInt() ?? 0;

    // ?????????
    final selectedFrame =
        CopterFrameType.fromFrameParams(frameClassRaw, frameTypeRaw);
    final inferredSize = _inferCopterSize(parameters);

    // ArduPilot Copter 机架（对齐 QGC）
    final frameTypes = [
      {
        'name': _copterFrameDisplayName(CopterFrameType.quadPlus),
        'frameClass': CopterFrameType.quadPlus.frameClass,
        'frameType': CopterFrameType.quadPlus.frameType,
        'image': 'assets/images/frames/plus.svg',
        'copterType': CopterFrameType.quadPlus,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.quadX),
        'frameClass': CopterFrameType.quadX.frameClass,
        'frameType': CopterFrameType.quadX.frameType,
        'image': 'assets/images/frames/x.svg',
        'copterType': CopterFrameType.quadX,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.quadWide),
        'frameClass': CopterFrameType.quadWide.frameClass,
        'frameType': CopterFrameType.quadWide.frameType,
        'image': 'assets/images/frames/quadwide.svg',
        'copterType': CopterFrameType.quadWide,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.quadHTail),
        'frameClass': CopterFrameType.quadHTail.frameClass,
        'frameType': CopterFrameType.quadHTail.frameType,
        'image': 'assets/images/frames/htail.svg',
        'copterType': CopterFrameType.quadHTail,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.quadVTail),
        'frameClass': CopterFrameType.quadVTail.frameClass,
        'frameType': CopterFrameType.quadVTail.frameType,
        'image': 'assets/images/frames/vtail.svg',
        'copterType': CopterFrameType.quadVTail,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.quadATail),
        'frameClass': CopterFrameType.quadATail.frameClass,
        'frameType': CopterFrameType.quadATail.frameType,
        'image': 'assets/images/frames/atail.svg',
        'copterType': CopterFrameType.quadATail,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.hexPlus),
        'frameClass': CopterFrameType.hexPlus.frameClass,
        'frameType': CopterFrameType.hexPlus.frameType,
        'image': 'assets/images/frames/hexplus.svg',
        'copterType': CopterFrameType.hexPlus,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.hexX),
        'frameClass': CopterFrameType.hexX.frameClass,
        'frameType': CopterFrameType.hexX.frameType,
        'image': 'assets/images/frames/hexx.svg',
        'copterType': CopterFrameType.hexX,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.y6),
        'frameClass': CopterFrameType.y6.frameClass,
        'frameType': CopterFrameType.y6.frameType,
        'image': 'assets/images/frames/y6.svg',
        'copterType': CopterFrameType.y6,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.y6B),
        'frameClass': CopterFrameType.y6B.frameClass,
        'frameType': CopterFrameType.y6B.frameType,
        'image': 'assets/images/frames/y6b.svg',
        'copterType': CopterFrameType.y6B,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.y6F),
        'frameClass': CopterFrameType.y6F.frameClass,
        'frameType': CopterFrameType.y6F.frameType,
        'image': 'assets/images/frames/y6.svg',
        'copterType': CopterFrameType.y6F,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.octa),
        'frameClass': CopterFrameType.octa.frameClass,
        'frameType': CopterFrameType.octa.frameType,
        'image': 'assets/images/frames/octa.svg',
        'copterType': CopterFrameType.octa,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.octaX),
        'frameClass': CopterFrameType.octaX.frameClass,
        'frameType': CopterFrameType.octaX.frameType,
        'image': 'assets/images/frames/octax.svg',
        'copterType': CopterFrameType.octaX,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.octaQuad),
        'frameClass': CopterFrameType.octaQuad.frameClass,
        'frameType': CopterFrameType.octaQuad.frameType,
        'image': 'assets/images/frames/octaquad.svg',
        'copterType': CopterFrameType.octaQuad,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.octaQuadX),
        'frameClass': CopterFrameType.octaQuadX.frameClass,
        'frameType': CopterFrameType.octaQuadX.frameType,
        'image': 'assets/images/frames/octaquadx.svg',
        'copterType': CopterFrameType.octaQuadX,
      },
      {
        'name': _copterFrameDisplayName(CopterFrameType.tri),
        'frameClass': CopterFrameType.tri.frameClass,
        'frameType': CopterFrameType.tri.frameType,
        'image': 'assets/images/frames/tri.svg',
        'copterType': CopterFrameType.tri,
      },
    ];

    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final localizations = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFlightControllerModelSelector(provider),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: AgcSurface.inputCard(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                frameTypeRaw >= 0 && frameTypeRaw <= 20
                    ? localizations.currentFrameType(
                        frameTypes.firstWhere(
                          (f) =>
                              f['frameClass'] == frameClassRaw &&
                              f['frameType'] == frameTypeRaw,
                          orElse: () => {
                            'name':
                                localizations.unknownFrameType(frameTypeRaw),
                          },
                        )['name'] as String,
                      )
                    : localizations.frameTypeNotSet,
                style: TextStyle(
                  color: glass.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (selectedFrame != null && inferredSize != null) ...[
                const SizedBox(height: 8),
                Text(
                  localizations.inferredSize(
                      inferredSize.label, inferredSize.range),
                  style: TextStyle(
                    color: glass.onSurfaceVariant,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 12.0;
            final cw = constraints.maxWidth;
            final itemsPerRow = FcSettingsUi.itemsPerRowForWidth(cw, context);
            final totalSpacing = spacing * (itemsPerRow - 1);
            final availableWidth = cw - totalSpacing;
            final itemWidth = availableWidth / itemsPerRow;
            final useRowInsideCard = itemWidth < 240;
            final itemHeight = useRowInsideCard ? 88.0 : 200.0;

            final rows = <List<Map<String, dynamic>>>[];
            for (int i = 0; i < frameTypes.length; i += itemsPerRow) {
              final end = (i + itemsPerRow < frameTypes.length)
                  ? i + itemsPerRow
                  : frameTypes.length;
              rows.add(frameTypes.sublist(i, end));
            }

            Widget buildFrameCard(
                Map<String, dynamic> frameType, bool isSelected) {
              final nameStyle = TextStyle(
                color: isSelected ? AgcStatus.info : glass.onSurface,
                fontSize: AgcType.bodySmall,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              );
              final svg = SvgPicture.asset(
                frameType['image'] as String,
                fit: BoxFit.contain,
                placeholderBuilder: (context) {
                  return Container(
                    color: glass.surfaceContainerHighest,
                    child: Icon(
                      Icons.image_not_supported,
                      color: glass.onSurfaceVariant,
                      size: 48,
                    ),
                  );
                },
                colorFilter: ColorFilter.mode(glass.onSurface, BlendMode.srcIn),
              );
              if (useRowInsideCard) {
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 64,
                        height: 64,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: svg,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            frameType['name'] as String,
                            style: nameStyle,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      frameType['name'] as String,
                      style: nameStyle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      child: svg,
                    ),
                  ),
                ],
              );
            }

            return Column(
              children: rows.map((row) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: spacing),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: List.generate(itemsPerRow, (index) {
                      if (index < row.length) {
                        final frameType = row[index];
                        final copterType =
                            frameType['copterType'] as CopterFrameType?;
                        final isSelected = copterType != null &&
                            copterType.frameClass == frameClassRaw &&
                            copterType.frameType == frameTypeRaw;
                        final isLastInRow = index == row.length - 1;

                        return SizedBox(
                          width: itemWidth,
                          height: itemHeight,
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: isLastInRow ? 0 : spacing,
                            ),
                            child: GestureDetector(
                              onTap: () async {
                                final frameClassValue =
                                    frameType['frameClass'] as int;
                                final frameTypeValue =
                                    frameType['frameType'] as int;

                                await widget.setParameterSync(
                                  'FRAME_CLASS',
                                  frameClassValue.toDouble(),
                                );
                                await widget.setParameterSync(
                                  'FRAME_TYPE',
                                  frameTypeValue.toDouble(),
                                );

                                if (copterType != null &&
                                    _selectedFcModel != null) {
                                  await Future.delayed(
                                    const Duration(milliseconds: 300),
                                  );
                                  if (context.mounted) {
                                    _showCopterFrameParameterConfigDialog(
                                      context,
                                      provider,
                                      copterType,
                                      frameType['image'] as String,
                                      frameType['name'] as String,
                                      AppLocalizations.of(context)!
                                          .quickSettingsMultirotorPresetHint,
                                      CopterSizeCategory.medium,
                                    );
                                  }
                                }
                              },
                              child: Container(
                                decoration: _selectableInputCardDecoration(
                                  context,
                                  isSelected: isSelected,
                                ),
                                child: buildFrameCard(frameType, isSelected),
                              ),
                            ),
                          ),
                        );
                      } else {
                        return SizedBox(
                          width: itemWidth,
                          height: itemHeight,
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: index < itemsPerRow - 1 ? spacing : 0,
                            ),
                          ),
                        );
                      }
                    }),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  /// ?????????
  Widget _buildFixedWingSettings(Map<String, dynamic> parameters) {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final detectedFcName = provider.telemetryData.flightControllerName;
    if (provider.isConnected) {
      if (detectedFcName != null && _selectedFcModel == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _detectFlightControllerModel(provider);
        });
      } else if (_selectedFcModel == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _detectFlightControllerModel(provider);
        });
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFlightControllerModelSelector(provider),
        const SizedBox(height: 24),
        _buildFixedWingFrameTypes(parameters),
      ],
    );
  }

  /// ?????????
  Widget _buildFlightControllerModelSelector(TelemetryProvider provider) {
    return Builder(
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final localizations = AppLocalizations.of(context)!;
        return Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<FlightControllerModel>(
                value: _selectedFcModel,
                decoration: InputDecoration(
                  labelText: localizations.selectFlightControllerModel,
                  labelStyle: TextStyle(color: glass.onSurfaceVariant),
                  hintText: _selectedFcModel?.displayName ??
                      localizations.autoDetecting,
                  hintStyle: TextStyle(color: glass.onSurfaceVariant),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(
                        color: glass.outlineVariant.withValues(alpha: 0.3)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(
                        color: glass.outlineVariant.withValues(alpha: 0.3)),
                  ),
                  filled: true,
                  // 黑色UI下下拉框本体背景不要透明
                  fillColor: isDark
                      ? AppTheme.darkDropdownFieldBackground
                      : glass.surfaceContainerHighest,
                ),
                // 下拉菜单弹出层背景：暗色模式下必须不透明
                dropdownColor: AppTheme.dropdownMenuBackground(context),
                style: TextStyle(color: glass.onSurface),
                items: [
                  FlightControllerModel.aetH743Basic,
                  FlightControllerModel.aet405AWing,
                  FlightControllerModel.aet405Mini,
                  FlightControllerModel.aetU7,
                  FlightControllerModel.aetH743Air,
                  FlightControllerModel.aetH743AirPro,
                ].map((model) {
                  final isSupported =
                      FlightControllerModel.supportsFrameProfile(model);
                  return DropdownMenuItem<FlightControllerModel>(
                    value: model,
                    enabled: isSupported,
                    child: Text(
                      '${model.displayName}${!isSupported ? ' (${localizations.pendingSupport})' : ''}',
                      style: TextStyle(
                        color: isSupported
                            ? glass.onSurface
                            : glass.onSurfaceVariant,
                      ),
                    ),
                  );
                }).toList(),
                onChanged: (value) async {
                  if (value != null) {
                    setState(() {
                      _selectedFcModel = value;
                    });
                    await _storageService.setString(
                        'flight_controller_model', value.name);
                    await _syncPortsForFcModel(value);
                  }
                },
              ),
            ),
            const SizedBox(width: 12),
            TextButton.icon(
              onPressed: () {
                if (_selectedFcModel == null) {
                  CustomAlert.showError(
                      context, localizations.pleaseSelectFlightControllerModel);
                  return;
                }
                final url = _selectedFcModel!.wiringDiagramUrl;
                if (url == null) {
                  CustomAlert.showError(context,
                      localizations.flightControllerManualNotAvailable);
                  return;
                }
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => WiringDiagramScreen(
                      flightControllerModel: _selectedFcModel!,
                      url: url,
                    ),
                  ),
                );
              },
              icon: Icon(Icons.cable, color: glass.onSurface, size: 18),
              label: Text(
                localizations.flightControllerManual,
                style: TextStyle(color: glass.onSurface),
              ),
            ),
            if (!provider.isConnected) ...[
              const SizedBox(width: 12),
              TextButton.icon(
                onPressed: () {
                  _detectFlightControllerModel(provider);
                },
                icon: Icon(Icons.refresh, color: glass.onSurface, size: 18),
                label: Text(
                  localizations.redetect,
                  style: TextStyle(color: glass.onSurface),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  /// ?????section??????PID?????
  BoxDecoration _buildRefinedSectionDecoration({bool isNarrowScreen = false}) =>
      FcSettingsUi.sectionDecoration(context);

  BoxDecoration _selectableInputCardDecoration(
    BuildContext context, {
    required bool isSelected,
    Color accent = AgcStatus.info,
    double radius = 8,
    double selectedAlpha = 0.3,
  }) {
    if (isSelected) {
      return BoxDecoration(
        color: accent.withValues(alpha: selectedAlpha),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: accent.withValues(alpha: 0.8),
          width: 2,
        ),
      );
    }
    return AgcSurface.inputCard(context, radius: radius);
  }

  /// ??section??????????PID?????
  Widget _buildSectionTitle({
    required String title,
    IconData? icon,
    bool isNarrowScreen = false,
    Color? accentColor,
  }) {
    return FcSettingsSectionTitle(
      title: title,
      icon: icon,
      accentColor: accentColor,
      compact: isNarrowScreen,
      titleFontSize: isNarrowScreen ? 18 : 16,
      showTitle: true,
    );
  }

  /// 响应式布局：竖屏/窄内容区纵向排列
  Widget _buildResponsiveRow({
    required List<Widget> children,
    double breakpoint = 600,
    double spacing = 8,
    required BuildContext context,
  }) {
    return FcSettingsResponsiveRow(
      spacing: spacing,
      runSpacing: spacing,
      breakpoint: breakpoint,
      children: children,
    );
  }

  /// ???????????
  Widget _buildFixedWingFrameTypes(Map<String, dynamic> parameters) {
    return Builder(
      builder: (context) {
        final localizations = AppLocalizations.of(context)!;

        // 单发固定翼类型
        final singleEngineTypes = [
          {
            'name': localizations.singleEngineTail,
            'image': 'assets/images/frames/单发平尾.png',
            'fallbackIcon': Icons.airplanemode_active,
            'iconColor': AgcStatus.info,
            'description': localizations.singleEngineTailDescription,
          },
          {
            'name': localizations.singleEngineVTail,
            'image': 'assets/images/frames/单发V尾.png',
            'fallbackIcon': Icons.airplanemode_active,
            'iconColor': AgcStatus.success,
            'description': localizations.singleEngineVTailDescription,
          },
          {
            'name': localizations.singleEngineFlyingWing,
            'image': 'assets/images/frames/单发飞翼.png',
            'fallbackIcon': Icons.airplanemode_active,
            'iconColor': AgcStatus.warning,
            'description': localizations.singleEngineFlyingWingDescription,
          },
        ];

        // 双发固定翼类型
        final twinEngineTypes = [
          {
            'name': localizations.dualEngineTail,
            'image': 'assets/images/frames/双发平尾.png',
            'fallbackIcon': Icons.airplanemode_active,
            'iconColor': AgcSpaceColors.orbitalPurple,
            'description': localizations.dualEngineTailDescription,
          },
          {
            'name': localizations.dualEngineVTail,
            'image': 'assets/images/frames/双发V尾.png',
            'fallbackIcon': Icons.airplanemode_active,
            'iconColor': Colors.teal,
            'description': localizations.dualEngineVTailDescription,
          },
        ];

        // 垂起固定翼类型
        final vtolTypes = [
          {
            'name': localizations.y3VtolTail,
            'image': 'assets/images/frames/Y3垂起平尾.png',
            'fallbackIcon': Icons.flight_takeoff,
            'iconColor': AgcStatus.danger,
            'description': localizations.y3VtolTailDescription,
          },
          {
            'name': localizations.y3VtolVTail,
            'image': 'assets/images/frames/Y3垂起V尾.png',
            'fallbackIcon': Icons.flight_takeoff,
            'iconColor': AgcStatus.warning,
            'description': localizations.y3VtolVTailDescription,
          },
          {
            'name': localizations.fourPlusOneVtol,
            'image': 'assets/images/frames/4+1垂起.png',
            'fallbackIcon': Icons.flight_takeoff,
            'iconColor': Colors.indigo,
            'description': localizations.fourPlusOneVtolDescription,
          },
        ];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ?????
            _buildFrameTypeSection(
              title: localizations.singleEngineFixedWing,
              frameTypes: singleEngineTypes,
              itemsPerRow: 4,
            ),
            const SizedBox(height: 24),
            // ?????
            _buildFrameTypeSection(
              title: localizations.dualEngineFixedWing,
              frameTypes: twinEngineTypes,
              itemsPerRow: 4,
            ),
            const SizedBox(height: 24),
            // ?????
            _buildFrameTypeSection(
              title: localizations.vtolFixedWing,
              frameTypes: vtolTypes,
              itemsPerRow: 4,
            ),
          ],
        );
      },
    );
  }

  /// ???????????????????- ??????
  Widget _buildFixedWingFrameTypesCompact(Map<String, dynamic> parameters) {
    return Builder(
      builder: (context) {
        final localizations = AppLocalizations.of(context)!;
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        // 单发固定翼类型
        final singleEngineTypes = [
          {
            'id': 'singleEngineTail',
            'name': localizations.singleEngineTail,
            'image': 'assets/images/frames/单发平尾.png',
            'fallbackIcon': Icons.airplanemode_active,
            'iconColor': AgcStatus.info,
            'description': localizations.singleEngineTailDescription,
          },
          {
            'id': 'singleEngineVTail',
            'name': localizations.singleEngineVTail,
            'image': 'assets/images/frames/单发V尾.png',
            'fallbackIcon': Icons.airplanemode_active,
            'iconColor': AgcStatus.success,
            'description': localizations.singleEngineVTailDescription,
          },
          {
            'id': 'singleEngineFlyingWing',
            'name': localizations.singleEngineFlyingWing,
            'image': 'assets/images/frames/单发飞翼.png',
            'fallbackIcon': Icons.airplanemode_active,
            'iconColor': AgcStatus.warning,
            'description': localizations.singleEngineFlyingWingDescription,
          },
        ];

        // 双发固定翼类型
        final twinEngineTypes = [
          {
            'id': 'dualEngineTail',
            'name': localizations.dualEngineTail,
            'image': 'assets/images/frames/双发平尾.png',
            'fallbackIcon': Icons.airplanemode_active,
            'iconColor': AgcSpaceColors.orbitalPurple,
            'description': localizations.dualEngineTailDescription,
          },
          {
            'id': 'dualEngineVTail',
            'name': localizations.dualEngineVTail,
            'image': 'assets/images/frames/双发V尾.png',
            'fallbackIcon': Icons.airplanemode_active,
            'iconColor': Colors.teal,
            'description': localizations.dualEngineVTailDescription,
          },
        ];

        // 垂起固定翼类型
        final vtolTypes = [
          {
            'id': 'y3VtolTail',
            'name': localizations.y3VtolTail,
            'image': 'assets/images/frames/Y3垂起平尾.png',
            'fallbackIcon': Icons.flight_takeoff,
            'iconColor': AgcStatus.danger,
            'description': localizations.y3VtolTailDescription,
          },
          {
            'id': 'y3VtolVTail',
            'name': localizations.y3VtolVTail,
            'image': 'assets/images/frames/Y3垂起V尾.png',
            'fallbackIcon': Icons.flight_takeoff,
            'iconColor': AgcStatus.warning,
            'description': localizations.y3VtolVTailDescription,
          },
          {
            'id': 'fourPlusOneVtol',
            'name': localizations.fourPlusOneVtol,
            'image': 'assets/images/frames/4+1垂起.png',
            'fallbackIcon': Icons.flight_takeoff,
            'iconColor': Colors.indigo,
            'description': localizations.fourPlusOneVtolDescription,
          },
        ];

        final itemsPerRow = FcSettingsUi.itemsPerRowForWidth(
          MediaQuery.sizeOf(context).width,
          context,
        );

        // ?????????????
        final allFrameTypes = [
          ...singleEngineTypes,
          ...twinEngineTypes,
          ...vtolTypes,
        ];

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(
                title: localizations.frameTypeSelection,
                icon: Icons.airplanemode_active,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              // ????????????
              LayoutBuilder(
                builder: (context, constraints) {
                  final spacing =
                      isNarrowScreen ? (isSmallScreen ? 10.0 : 8.0) : 8.0;
                  final totalSpacing = spacing * (itemsPerRow - 1);
                  final availableWidth = constraints.maxWidth - totalSpacing;
                  final itemWidth = availableWidth / itemsPerRow;

                  // ????
                  final rows = <List<Map<String, dynamic>>>[];
                  for (int i = 0; i < allFrameTypes.length; i += itemsPerRow) {
                    final end = (i + itemsPerRow < allFrameTypes.length)
                        ? i + itemsPerRow
                        : allFrameTypes.length;
                    rows.add(allFrameTypes.sublist(i, end));
                  }

                  return Column(
                    children: rows.map((row) {
                      return Padding(
                        padding: EdgeInsets.only(
                            bottom: rows.indexOf(row) < rows.length - 1
                                ? spacing
                                : 0),
                        child: Row(
                          children: List.generate(itemsPerRow, (index) {
                            if (index < row.length) {
                              final type = row[index];
                              return _buildCompactFrameTypeItem(
                                context: context,
                                type: type,
                                itemWidth: itemWidth,
                                spacing: spacing,
                                isLastInRow: index == row.length - 1,
                                parameters: parameters,
                              );
                            }
                            return SizedBox(width: itemWidth);
                          }),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  /// ??????????
  Widget _buildCompactFrameTypeItem({
    required BuildContext context,
    required Map<String, dynamic> type,
    required double itemWidth,
    required double spacing,
    required bool isLastInRow,
    required Map<String, dynamic> parameters,
  }) {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final typeName = type['name'] as String;
    final detectedFrameType = _detectFrameTypeFromParameters(parameters);
    final isSelected = detectedFrameType == typeName;
    final ColorScheme glass = Theme.of(context).colorScheme;

    return SizedBox(
      width: itemWidth,
      child: Padding(
        padding: EdgeInsets.only(right: isLastInRow ? 0 : spacing),
        child: GestureDetector(
          onTap: () {
            final localizations = AppLocalizations.of(context)!;
            if (_selectedFcModel == null) {
              CustomAlert.showWarning(
                context,
                localizations.pleaseSelectFlightControllerModel,
                duration: const Duration(seconds: 2),
              );
              return;
            }

            // ??????????FrameType???????
            final frameType =
                _mapLocalizedTypeNameToFrameType(typeName, localizations);

            if (frameType == null) {
              CustomAlert.showWarning(
                context,
                localizations.frameParameterConfigNotImplemented(typeName),
                duration: const Duration(seconds: 2),
              );
              return;
            }

            // ?????????
            _showFrameParameterConfigDialog(
              context,
              provider,
              frameType,
              typeName,
              ((type['forceFallback'] as bool?) ?? false)
                  ? ''
                  : (type['image'] as String),
              type['description'] as String,
            );
          },
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
            decoration: _selectableInputCardDecoration(
              context,
              isSelected: isSelected,
              selectedAlpha: 0.2,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 机架示意图
                SizedBox(
                  width: double.infinity,
                  height: itemWidth * 0.58,
                  child: Builder(
                    builder: (context) {
                      final imagePath = type['image'] as String;
                      final fallbackIcon = type['fallbackIcon'] as IconData;
                      final iconColor = type['iconColor'] as Color;
                      final forceFallback =
                          (type['forceFallback'] as bool?) ?? false;
                      final fallback = Icon(
                        fallbackIcon,
                        size: itemWidth * 0.3,
                        color: iconColor.withValues(alpha: 0.8),
                      );

                      if (forceFallback) return fallback;

                      // 这里的图片既可能是 PNG，也可能是 SVG（frames/ 目录里两种格式都有）
                      // SVG 不能用 Image.asset 解码，否则 Android 侧会报 Failed to decode image 并可能导致闪退
                      if (imagePath.toLowerCase().endsWith('.svg')) {
                        return SvgPicture.asset(
                          imagePath,
                          fit: BoxFit.contain,
                          placeholderBuilder: (_) => fallback,
                          colorFilter: ColorFilter.mode(
                            iconColor.withValues(alpha: 0.8),
                            BlendMode.srcIn,
                          ),
                        );
                      }

                      return Image.asset(
                        imagePath,
                        width: double.infinity,
                        fit: BoxFit.fitWidth,
                        alignment: Alignment.center,
                        errorBuilder: (context, error, stackTrace) => fallback,
                      );
                    },
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  typeName,
                  style: TextStyle(
                    color: isSelected ? AgcStatus.info : glass.onSurface,
                    fontSize: AgcType.micro,
                    fontWeight:
                        isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// ???ID???FrameType
  FrameType? _mapTypeIdToFrameType(String typeId, String typeName) {
    switch (typeId) {
      case 'singleEngineTail':
      case '????':
        return FrameType.singleEngineTail;
      case 'singleEngineVTail':
      case '??V?':
        return FrameType.singleEngineVTail;
      case 'singleEngineFlyingWing':
      case '????':
        return FrameType.singleEngineFlyingWing;
      case 'dualEngineTail':
      case '????':
        return FrameType.twinEngineTail;
      case 'dualEngineVTail':
      case '??V?':
        return FrameType.twinEngineVTail;
      case 'y3VtolTail':
      case 'Y3??(??)':
        return FrameType.y3VtolTail;
      case 'y3VtolVTail':
      case 'Y3??(V?)':
        return FrameType.y3VtolVTail;
      case 'fourPlusOneVtol':
      case '4+1??????':
        return FrameType.fourPlusOneVtol;
      case 'fourPlusTwoTilt':
      case '4+2??????':
        return FrameType.fourPlusTwoTilt;
      case 'twoAxisTilt':
      case '????':
        return FrameType.twoAxisTilt;
      default:
        return null;
    }
  }

  /// ?????????????FrameType
  FrameType? _mapLocalizedTypeNameToFrameType(
      String typeName, AppLocalizations localizations) {
    // ?????????????????FrameType
    if (typeName == localizations.singleEngineTail) {
      return FrameType.singleEngineTail;
    } else if (typeName == localizations.singleEngineVTail) {
      return FrameType.singleEngineVTail;
    } else if (typeName == localizations.singleEngineFlyingWing) {
      return FrameType.singleEngineFlyingWing;
    } else if (typeName == localizations.dualEngineTail) {
      return FrameType.twinEngineTail;
    } else if (typeName == localizations.dualEngineVTail) {
      return FrameType.twinEngineVTail;
    } else if (typeName == localizations.y3VtolTail) {
      return FrameType.y3VtolTail;
    } else if (typeName == localizations.y3VtolVTail) {
      return FrameType.y3VtolVTail;
    } else if (typeName == localizations.fourPlusOneVtol) {
      return FrameType.fourPlusOneVtol;
    } else if (typeName == localizations.fourPlusTwoTilt) {
      return FrameType.fourPlusTwoTilt;
    } else if (typeName == localizations.twoAxisTilt) {
      return FrameType.twoAxisTilt;
    }
    return null;
  }

  /// ??????????????????UI???
  Widget _buildFrameTypeSection({
    required String title,
    required List<Map<String, dynamic>> frameTypes,
    required int itemsPerRow,
    Map<String, dynamic>? parameters,
  }) {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final currentParameters = parameters ?? provider.parameters;
    final detectedFrameType = _detectFrameTypeFromParameters(currentParameters);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 12.0;
            final totalSpacing = spacing * (itemsPerRow - 1);
            final availableWidth = constraints.maxWidth - totalSpacing;
            final itemWidth = availableWidth / itemsPerRow;

            final rows = <List<Map<String, dynamic>>>[];
            for (int i = 0; i < frameTypes.length; i += itemsPerRow) {
              final end = (i + itemsPerRow < frameTypes.length)
                  ? i + itemsPerRow
                  : frameTypes.length;
              rows.add(frameTypes.sublist(i, end));
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: rows.asMap().entries.map((entry) {
                final rowIndex = entry.key;
                final row = entry.value;
                return Padding(
                  padding: EdgeInsets.only(
                      bottom: rowIndex < rows.length - 1 ? spacing : 0),
                  child: Row(
                    children: List.generate(itemsPerRow, (index) {
                      if (index < row.length) {
                        final type = row[index];
                        final typeName = type['name'] as String;
                        final fallbackIcon = type['fallbackIcon'] as IconData;
                        final iconColor = type['iconColor'] as Color;
                        final isLastInRow = index == row.length - 1;
                        final isSelected = detectedFrameType == typeName;

                        return SizedBox(
                          width: itemWidth,
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: isLastInRow ? 0 : spacing,
                            ),
                            child: Column(
                              children: [
                                GestureDetector(
                                  onTap: () {
                                    if (_selectedFcModel == null) {
                                      final localizations =
                                          AppLocalizations.of(context)!;
                                      CustomAlert.showWarning(
                                        context,
                                        localizations
                                            .pleaseSelectFlightControllerModel,
                                        duration: const Duration(seconds: 2),
                                      );
                                      return;
                                    }

                                    if (!FlightControllerModel
                                        .supportsFrameProfile(
                                            _selectedFcModel)) {
                                      CustomAlert.showWarning(
                                        context,
                                        AppLocalizations.of(context)!
                                            .quickSettingsFcModelNotSupportFrameProfile(
                                                _selectedFcModel!.displayName),
                                        duration: const Duration(seconds: 2),
                                      );
                                      return;
                                    }

                                    final localizations =
                                        AppLocalizations.of(context)!;
                                    final frameType =
                                        _mapLocalizedTypeNameToFrameType(
                                            typeName, localizations);

                                    if (frameType == null) {
                                      CustomAlert.showWarning(
                                        context,
                                        localizations
                                            .frameParameterConfigNotImplemented(
                                                typeName),
                                        duration: const Duration(seconds: 2),
                                      );
                                      return;
                                    }

                                    _showFrameParameterConfigDialog(
                                      context,
                                      provider,
                                      frameType,
                                      typeName,
                                      ((type['forceFallback'] as bool?) ??
                                              false)
                                          ? ''
                                          : (type['image'] as String),
                                      type['description'] as String,
                                    );
                                  },
                                  child: Container(
                                    decoration: _selectableInputCardDecoration(
                                      context,
                                      isSelected: isSelected,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        SizedBox(
                                          width: double.infinity,
                                          height: itemWidth * 0.58,
                                          child: Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                                4, 4, 4, 2),
                                            child: Builder(
                                              builder: (context) {
                                                final imagePath =
                                                    type['image'] as String;
                                                final forceFallback =
                                                    (type['forceFallback']
                                                            as bool?) ??
                                                        false;
                                                final fallback = SizedBox(
                                                  width: double.infinity,
                                                  height: itemWidth * 0.52,
                                                  child: Icon(
                                                    fallbackIcon,
                                                    size: itemWidth * 0.36,
                                                    color: iconColor.withValues(
                                                        alpha: 0.8),
                                                  ),
                                                );
                                                if (forceFallback ||
                                                    imagePath.isEmpty) {
                                                  return fallback;
                                                }
                                                // PNG 与 SVG 混用：SVG 不能用 Image.asset 解码
                                                if (imagePath
                                                    .toLowerCase()
                                                    .endsWith('.svg')) {
                                                  return SvgPicture.asset(
                                                    imagePath,
                                                    width: double.infinity,
                                                    fit: BoxFit.fitWidth,
                                                    alignment: Alignment.center,
                                                    placeholderBuilder: (_) =>
                                                        fallback,
                                                  );
                                                }
                                                return Image.asset(
                                                  imagePath,
                                                  width: double.infinity,
                                                  fit: BoxFit.fitWidth,
                                                  alignment: Alignment.center,
                                                  errorBuilder: (context, error,
                                                          stackTrace) =>
                                                      fallback,
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                              6, 2, 6, 6),
                                          child: Text(
                                            typeName,
                                            style: TextStyle(
                                              color: isSelected
                                                  ? AgcStatus.info
                                                  : Theme.of(context)
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                            ),
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      } else {
                        return SizedBox(
                          width: itemWidth,
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: index < itemsPerRow - 1 ? spacing : 0,
                            ),
                          ),
                        );
                      }
                    }),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  /// ????????????????????????
  Widget _buildGenericFrameSelector(Map<String, dynamic> parameters) {
    final frameClassRaw = parameters['FRAME_CLASS']?.toInt();

    return Builder(
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final localizations = AppLocalizations.of(context)!;
        // ?????????ArduPilot?FRAME_CLASS???
        final frameClasses = [
          {'label': localizations.multirotorLabel, 'value': 1},
          {'label': localizations.fixedWingLabel, 'value': 2},
          {'label': localizations.helicopterLabel, 'value': 3},
          {'label': localizations.roverLabel, 'value': 4},
          {'label': localizations.boatLabel, 'value': 5},
          {'label': localizations.submarineLabel, 'value': 6},
        ];

        // ????????????1-6?
        // ?????????? null????????
        final validFrameClasses =
            frameClasses.map((f) => f['value'] as int).toList();
        final frameClass =
            (frameClassRaw != null && validFrameClasses.contains(frameClassRaw))
                ? frameClassRaw
                : null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: AgcSurface.inputCard(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    localizations.frameType,
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    value: frameClass,
                    decoration: InputDecoration(
                      labelText: localizations.frameClass,
                      labelStyle: TextStyle(color: glass.onSurfaceVariant),
                      hintText: frameClassRaw != null
                          ? localizations
                              .currentValueInvalid(frameClassRaw.toString())
                          : localizations.pleaseSelect,
                      hintStyle: TextStyle(color: glass.onSurfaceVariant),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(
                            color: glass.outlineVariant.withValues(alpha: 0.3)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(
                            color: glass.outlineVariant.withValues(alpha: 0.3)),
                      ),
                      filled: true,
                      // 黑色UI下下拉框本体背景不要透明
                      fillColor: isDark
                          ? AppTheme.darkDropdownFieldBackground
                          : glass.surfaceContainerHighest,
                    ),
                    // 下拉菜单弹出层背景：暗色模式下必须不透明
                    dropdownColor: AppTheme.dropdownMenuBackground(context),
                    style: TextStyle(color: glass.onSurface),
                    items: frameClasses.map((frame) {
                      return DropdownMenuItem<int>(
                        value: frame['value'] as int,
                        child: Text(frame['label'] as String),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) {
                        widget.setParameterSync(
                            'FRAME_CLASS', value.toDouble());
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // ??????
            Container(
              padding: const EdgeInsets.all(12),
              decoration: AgcSurface.inputCard(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    localizations.descriptionLabel,
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    localizations.frameTypeSettingDescription,
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  String _roverSteeringHintForValue(BuildContext context, int value) {
    final l = AppLocalizations.of(context)!;
    switch (value) {
      case 0:
        return l.roverSteeringHint0;
      case 1:
        return l.roverSteeringHint1;
      case 2:
        return l.roverSteeringHint2;
      case 3:
        return l.roverSteeringHint3;
      case 4:
        return l.roverSteeringHint4;
      default:
        return '';
    }
  }

  /// 与 `AP_MotorsUGV::frame_type` 一致，仅 0–4；其它取值（如历史误设的 5）显示未知。
  String _roverFrameTypeListTitle(AppLocalizations l, int frameType) {
    switch (frameType) {
      case 0:
        return l.roverFrameTypeList0;
      case 1:
        return l.roverFrameTypeList1;
      case 2:
        return l.roverFrameTypeList2;
      case 3:
        return l.roverFrameTypeList3;
      case 4:
        return l.roverFrameTypeList4;
      default:
        return l.unknownFrameType(frameType);
    }
  }

  /// Rover/Boat 机架与转向类型（仅订阅 FRAME_CLASS / FRAME_TYPE，避免整页随遥测刷新卡顿）
  Widget _buildRoverFrameSelector(
      BuildContext context, Map<String, dynamic> _) {
    final roverFrameTypes = [
      {'name': AppText.ui('地面车辆'), 'value': 1, 'image': 'assets/images/frames/rover.svg'},
      {'name': AppText.ui('水面船只'), 'value': 2, 'image': 'assets/images/frames/boat.svg'},
    ];

    /// `FRAME_TYPE` 与 ArduPilot `AP_MotorsUGV::frame_type` 一致（0–4，无 5）。
    const roverFrameTypeValues = [0, 1, 2, 3, 4];

    return Selector<TelemetryProvider, (int, int)>(
      selector: (context, p) {
        final fc = (p.parameters['FRAME_CLASS'] as num?)?.toInt() ?? 1;
        final ft = (p.parameters['FRAME_TYPE'] as num?)?.toInt() ?? 0;
        return (fc, ft);
      },
      shouldRebuild: (prev, next) => prev != next,
      builder: (context, tuple, _) {
        final frameClassRaw = tuple.$1;
        final frameTypeRaw = tuple.$2;
        final ColorScheme glass = Theme.of(context).colorScheme;
        final loc = AppLocalizations.of(context)!;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: AgcSurface.inputCard(context, radius: AgcRadius.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AgcStatus.info.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          frameClassRaw == 2
                              ? Icons.directions_boat
                              : Icons.directions_car,
                          color: AgcStatus.info,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              loc.quickSettingsCurrentFrameConfiguration,
                              style: TextStyle(
                                color: glass.onSurface,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${roverFrameTypes.firstWhere((f) => f['value'] == frameClassRaw, orElse: () => {
                                    'name': loc.unknown
                                  })['name']} · ${_roverFrameTypeListTitle(loc, frameTypeRaw)}',
                              style: TextStyle(
                                color: glass.onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // 配置按钮
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final buttonContext = context;
                        final provider = Provider.of<TelemetryProvider>(
                            buttonContext,
                            listen: false);
                        final result = await showRoverParameterConfigDialog(
                          context: buttonContext,
                          provider: provider,
                          setParameterSync: widget.setParameterSync,
                        );
                        // 对话框返回true表示参数已Apply
                        if (result == true && buttonContext.mounted) {
                          CustomAlert.showSuccess(buttonContext,
                              loc.quickSettingsFrameParamsApplied);
                        }
                      },
                      icon: const Icon(Icons.settings),
                      label: Text(loc.quickSettingsConfigureVehicleParams),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AgcStatus.info,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AgcRadius.sm),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // 提示信息
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AgcStatus.warning.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                border: Border.all(
                  color: AgcStatus.warning.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: AgcStatus.warning, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      loc.quickSettingsVehicleConfigHint,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.bodySmall,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // 机架选择和转向类型已移除，统一到预设参数界面配置
          ],
        );
      },
    );
  }

  /// 直升机机架配置入口（简化版）
  Widget _buildHelicopterFrameSelector(
      BuildContext context, Map<String, dynamic> _) {
    // 机架类型名称映射（基于H_HELI_TYPE）
    final heliTypeNames = {
      0: 'Traditional single rotor',
    };

    // Dual rotor模式名称映射（基于H_DUAL_MODE）
    final dualModeNames = {
      0: 'Tandem dual rotor',
      1: 'Transverse dual rotor',
      2: 'Coaxial dual rotor',
    };

    // 尾桨类型名称映射
    final tailTypeNames = {
      0: 'No tail rotor',
      1: 'Servo tail rotor',
      2: 'External gyro',
      3: 'Direct-drive variable pitch',
      4: 'Direct-drive fixed pitch',
    };

    return Selector<TelemetryProvider, (int, int, int)>(
      selector: (context, p) {
        final ht = (p.parameters['H_HELI_TYPE'] as num?)?.toInt() ?? 0;
        final tt = (p.parameters['H_TAIL_TYPE'] as num?)?.toInt() ?? 1;
        final dm = (p.parameters['H_DUAL_MODE'] as num?)?.toInt() ?? -1;
        return (ht, tt, dm);
      },
      shouldRebuild: (prev, next) => prev != next,
      builder: (context, tuple, _) {
        final heliTypeRaw = tuple.$1;
        final tailTypeRaw = tuple.$2;
        final dualModeRaw = tuple.$3;
        final ColorScheme glass = Theme.of(context).colorScheme;
        final loc = AppLocalizations.of(context)!;

        // 判断机型类型：优先检查H_DUAL_MODE（Dual rotor）
        String heliTypeName;
        String tailTypeName;

        if (dualModeRaw >= 0) {
          // Dual rotor机型（H_DUAL_MODE >= 0）
          heliTypeName = dualModeNames[dualModeRaw] ?? 'Dual rotor';
          tailTypeName = 'No tail rotor'; // Dual rotor没有尾桨
        } else {
          // Traditional single rotor（H_HELI_TYPE = 0 或未设置H_DUAL_MODE）
          heliTypeName =
              heliTypeNames[heliTypeRaw] ?? 'Traditional single rotor';
          tailTypeName = tailTypeNames[tailTypeRaw] ?? 'Servo tail rotor';
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Current frame configuration卡片
            Container(
              padding: const EdgeInsets.all(16),
              decoration: AgcSurface.inputCard(context, radius: AgcRadius.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AgcStatus.info.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.flight,
                          color: AgcStatus.info,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              loc.quickSettingsCurrentFrameConfiguration,
                              style: TextStyle(
                                color: glass.onSurface,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$heliTypeName · $tailTypeName',
                              style: TextStyle(
                                color: glass.onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // 配置按钮
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        // 导航到全屏配置页面
                        final buttonContext = context;
                        final result = await Navigator.of(buttonContext).push(
                          MaterialPageRoute(
                            builder: (context) => HeliParameterConfigScreen(
                              setParameterSync: widget.setParameterSync,
                              saveParametersToEeprom: () async {
                                final p = Provider.of<TelemetryProvider>(
                                    context,
                                    listen: false);
                                final t =
                                    p.resolveMavlinkAutopilotCommandTarget();
                                await MavlinkCommandBuilder
                                    .saveParametersToEeprom(
                                  ConnectionService(),
                                  t.$1,
                                  t.$2,
                                );
                              },
                            ),
                          ),
                        );

                        // 页面返回true表示参数已Apply
                        if (result == true && buttonContext.mounted) {
                          CustomAlert.showSuccess(buttonContext,
                              loc.quickSettingsFrameParamsApplied);
                        }
                      },
                      icon: const Icon(Icons.settings),
                      label: Text(loc.quickSettingsConfigureVehicleParams),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AgcStatus.info,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AgcRadius.sm),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 提示信息
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AgcStatus.warning.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                border: Border.all(
                  color: AgcStatus.warning.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: AgcStatus.warning, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      AppText.ui('点击上方按钮进入机型配置页面，选择机型类型和尺寸后一键Apply优化参数。'),
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.bodySmall,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  /// ?????????????????????
  String? _detectFrameTypeFromParameters(Map<String, dynamic> parameters) {
    // ??SERVO1-12_FUNCTION??
    final servo1 = parameters['SERVO1_FUNCTION']?.toInt();
    final servo2 = parameters['SERVO2_FUNCTION']?.toInt();
    final servo3 = parameters['SERVO3_FUNCTION']?.toInt();
    final servo4 = parameters['SERVO4_FUNCTION']?.toInt();
    final servo5 = parameters['SERVO5_FUNCTION']?.toInt();
    final servo6 = parameters['SERVO6_FUNCTION']?.toInt();

    // ?????S1=70, S2=0, S3=4, S4=4, S5=19, S6=21
    if (servo1 == 70 &&
        servo2 == 0 &&
        servo3 == 4 &&
        servo4 == 4 &&
        servo5 == 19 &&
        servo6 == 21) {
      return 'singleEngineTail';
    }

    // ??V??S1=70, S2=0, S3=4, S4=4, S5=79, S6=80
    if (servo1 == 70 &&
        servo2 == 0 &&
        servo3 == 4 &&
        servo4 == 4 &&
        servo5 == 79 &&
        servo6 == 80) {
      return 'singleEngineVTail';
    }

    // ?????S1=70, S2=0, S3=77, S4=78, S5=0, S6=0
    if (servo1 == 70 &&
        servo2 == 0 &&
        servo3 == 77 &&
        servo4 == 78 &&
        (servo5 == null || servo5 == 0) &&
        (servo6 == null || servo6 == 0)) {
      return 'singleEngineFlyingWing';
    }

    // ?????S1=70, S2=70, S3=4, S4=4, S5=19, S6=21
    if (servo1 == 70 &&
        servo2 == 70 &&
        servo3 == 4 &&
        servo4 == 4 &&
        servo5 == 19 &&
        servo6 == 21) {
      return 'dualEngineTail';
    }

    // ??V??S1=70, S2=70, S3=4, S4=4, S5=79, S6=80
    if (servo1 == 70 &&
        servo2 == 70 &&
        servo3 == 4 &&
        servo4 == 4 &&
        servo5 == 79 &&
        servo6 == 80) {
      return 'dualEngineVTail';
    }

    // Y3??(??)?S1=34(Motor2), S2=33(Motor1), S3=75, S4=76, S5=4, S6=4, S7=19, S8=21, S11=36
    final servo7 = parameters['SERVO7_FUNCTION']?.toInt();
    final servo8 = parameters['SERVO8_FUNCTION']?.toInt();
    final servo9 = parameters['SERVO9_FUNCTION']?.toInt();
    final servo10 = parameters['SERVO10_FUNCTION']?.toInt();
    final servo11 = parameters['SERVO11_FUNCTION']?.toInt();
    final servo12 = parameters['SERVO12_FUNCTION']?.toInt();

    // Y3??(??)?S1=34, S2=33, S3=75, S4=76, S5=4, S6=4, S7=19, S8=21, S11=36
    if (servo1 == 34 &&
        servo2 == 33 &&
        servo3 == 75 &&
        servo4 == 76 &&
        servo5 == 4 &&
        servo6 == 4 &&
        servo7 == 19 &&
        servo8 == 21 &&
        servo11 == 36) {
      return 'y3VtolTail';
    }

    // Y3??(V?)?S1=34, S2=33, S3=75, S4=76, S5=4, S6=4, S7=79, S8=80, S11=36
    if (servo1 == 34 &&
        servo2 == 33 &&
        servo3 == 75 &&
        servo4 == 76 &&
        servo5 == 4 &&
        servo6 == 4 &&
        servo7 == 79 &&
        servo8 == 80 &&
        servo11 == 36) {
      return 'y3VtolVTail';
    }

    // 4+1???????S1=33(Motor1), S2=34(Motor2), S5=4, S6=4, S7=35, S8=36, S9=19, S10=21, S11=70
    if (servo1 == 33 &&
        servo2 == 34 &&
        servo5 == 4 &&
        servo6 == 4 &&
        servo7 == 35 &&
        servo8 == 36 &&
        servo9 == 19 &&
        servo10 == 21 &&
        servo11 == 70) {
      return 'fourPlusOneVtol';
    }

    // 4+2???????S1=33, S2=34, S5=4, S6=4, S7=35, S8=36, S11=19, S12=21
    final qTiltMask = parameters['Q_TILT_MASK']?.toInt();
    final qTiltType = parameters['Q_TILT_TYPE']?.toInt();
    if (qTiltMask == 3 &&
        qTiltType == 1 &&
        servo1 == 33 &&
        servo2 == 34 &&
        servo5 == 4 &&
        servo6 == 4 &&
        servo7 == 35 &&
        servo8 == 36 &&
        servo11 == 19 &&
        servo12 == 21) {
      return 'fourPlusTwoTilt';
    }

    // ?????S1=75, S2=76, S3=4, S4=4
    if (servo1 == 75 &&
        servo2 == 76 &&
        servo3 == 4 &&
        servo4 == 4 &&
        (servo5 == null || servo5 == 0) &&
        (servo6 == null || servo6 == 0)) {
      return 'twoAxisTilt';
    }

    return null; // ????
  }

  /// ?????????????????
  String _getFrameTypeLocalizedName(BuildContext context, String? frameTypeId) {
    if (frameTypeId == null) return '';
    final localizations = AppLocalizations.of(context)!;
    switch (frameTypeId) {
      case 'singleEngineTail':
        return localizations.singleEngineTail;
      case 'singleEngineVTail':
        return localizations.singleEngineVTail;
      case 'singleEngineFlyingWing':
        return localizations.singleEngineFlyingWing;
      case 'dualEngineTail':
        return localizations.dualEngineTail;
      case 'dualEngineVTail':
        return localizations.dualEngineVTail;
      case 'twoAxisTilt':
        return localizations.twoAxisTilt;
      case 'y3VtolTail':
        return localizations.y3VtolTail;
      case 'y3VtolVTail':
        return localizations.y3VtolVTail;
      case 'fourPlusOneVtol':
        return localizations.quad4Plus1Tail;
      case 'fourPlusTwoTilt':
        return localizations.quad4Plus2Tilt;
      default:
        return frameTypeId;
    }
  }

  /// ?????????
  void _showFrameParameterConfigDialog(
    BuildContext context,
    TelemetryProvider provider,
    FrameType frameType,
    String frameTypeName,
    String imagePath,
    String description,
  ) async {
    if (_selectedFcModel == null) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showWarning(
        context,
        localizations.pleaseSelectFlightControllerModel,
        duration: const Duration(seconds: 2),
      );
      return;
    }

    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => FrameParameterConfigDialog(
          fcModel: _selectedFcModel!,
          frameType: frameType,
          frameTypeName: frameTypeName,
          imagePath: imagePath,
          description: description,
          provider: provider,
          setParameterSync: widget.setParameterSync,
          saveParametersToEeprom: widget.saveParametersToEeprom,
        ),
      ),
    );

    // ??????? true????????
    if (result == true) {
      final connectionService = ConnectionService();
      final isCurrentlyConnected =
          connectionService.isConnected && provider.isConnected;

      // ???????????????????????????????????
      Future.delayed(const Duration(milliseconds: 1000), () {
        if (!mounted) return;

        final isStillConnected =
            connectionService.isConnected && provider.isConnected;

        // ????????????????????
        if (isCurrentlyConnected && !isStillConnected) {
          debugPrint('? [????] ????????????????????????...');
          _waitForRebootAndRequestParams(provider);
        } else if (isStillConnected) {
          // ?????????????????????????
          // ??????????????????
          debugPrint('? [????] ???????????????????...');
          provider.requestParamsForFcUi(FcSettingsScreenId.quickSettings);

          // ?????????????????????????
          Future.delayed(const Duration(seconds: 2), () {
            if (!mounted) return;
            if (!connectionService.isConnected || !provider.isConnected) {
              debugPrint('? [????] ??????????????????????...');
              _waitForRebootAndRequestParams(provider);
            }
          });
        } else {
          // ????????????
          debugPrint('? [????] ?????????????????...');
          _waitForRebootAndRequestParams(provider);
        }
      });
    }
  }

  /// 显示多旋翼机架Parameter configuration对话框（与固定翼流程对齐：选尺寸+Apply，重启/重连后写剩余参数）
  Future<void> _showCopterFrameParameterConfigDialog(
    BuildContext context,
    TelemetryProvider provider,
    CopterFrameType frameType,
    String imagePath,
    String frameTypeName,
    String description,
    CopterSizeCategory initialSize,
  ) async {
    if (_selectedFcModel == null) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showWarning(
        context,
        localizations.pleaseSelectFlightControllerModel,
        duration: const Duration(seconds: 2),
      );
      return;
    }

    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => CopterFrameParameterConfigDialog(
          fcModel: _selectedFcModel!,
          frameType: frameType,
          frameTypeName: frameTypeName,
          imagePath: imagePath,
          description: description,
          initialSize: initialSize,
          provider: provider,
          setParameterSync: widget.setParameterSync,
          saveParametersToEeprom: widget.saveParametersToEeprom,
        ),
      ),
    );

    if (result == true) {
      final connectionService = ConnectionService();
      final isCurrentlyConnected =
          connectionService.isConnected && provider.isConnected;

      Future.delayed(const Duration(milliseconds: 1000), () {
        if (!mounted) return;

        final isStillConnected =
            connectionService.isConnected && provider.isConnected;

        if (isCurrentlyConnected && !isStillConnected) {
          _waitForRebootAndRequestParams(provider);
        } else if (isStillConnected) {
          provider.requestParamsForFcUi(FcSettingsScreenId.quickSettings);
          Future.delayed(const Duration(seconds: 2), () {
            if (!mounted) return;
            if (!connectionService.isConnected || !provider.isConnected) {
              _waitForRebootAndRequestParams(provider);
            }
          });
        } else {
          _waitForRebootAndRequestParams(provider);
        }
      });
    }
  }

  /// ?????????????????????????????
  /// 等待飞控重启完成并刷新参数
  void _waitForRebootAndRequestParams(TelemetryProvider provider) {
    unawaited(_waitForRebootAndRequestParamsAsync(provider));
  }

  Future<void> _waitForRebootAndRequestParamsAsync(
      TelemetryProvider provider) async {
    if (_isWaitingForReboot) {
      debugPrint('⏳ [快速设置] 已在等待重启中，忽略重复调用');
      return;
    }
    _isWaitingForReboot = true;
    final connectionService = ConnectionService();
    // 统一等待真正重启完成（重连任务 + 重启后新 HEARTBEAT），不能只看 isConnected
    final ready = await provider.waitForFcRebootAndReady(
      reconnectTimeout: const Duration(seconds: 45),
      heartbeatTimeout: const Duration(seconds: 15),
      postHeartbeatDelay: const Duration(seconds: 3),
      onFirstHeartbeat: () {
        if (connectionService.isConnected) {
          final h = provider.resolveMavlinkAutopilotCommandTarget();
          MavlinkCommandBuilder.sendForceDisarmCommand(
              connectionService, h.$1, h.$2);
        }
      },
    );
    _isWaitingForReboot = false;
    if (!mounted) return;
    if (!ready) {
      debugPrint('⏳ [快速设置] 等待重启完成失败或超时');
      CustomAlert.showWarning(
        context,
        AppText.ui('自动重连未成功，请手动重新连接飞控（在连接设置中操作），连接成功后刷新参数。'),
        duration: const Duration(seconds: 5),
      );
      return;
    }
    debugPrint('✅ [快速设置] 飞控已重启并重新就绪，刷新参数');
    provider.clearArmedStateForParamImport();
    provider.requestParamsForFcUi(FcSettingsScreenId.quickSettings);
    final localizations = AppLocalizations.of(context)!;
    CustomAlert.showSuccess(context, localizations.fcRebootComplete,
        duration: const Duration(seconds: 3));
  }

  /// ???????????
  void _showFrameTypeDescriptionDialog(
      BuildContext context, String frameTypeName, String description) {
    showDialog(
      context: context,
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor:
              isDark ? glass.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Row(
            children: [
              Icon(Icons.info_outline, color: glass.onSurface, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  frameTypeName,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Text(
              description,
              style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: 14,
                height: 1.5,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.close);
                },
              ),
              style: TextButton.styleFrom(foregroundColor: glass.onSurface),
            ),
          ],
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AgcRadius.md),
            side: BorderSide(
              color: glass.outlineVariant.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
        );
      },
    );
  }

  /// ????????????
  Future<void> _applySingleEngineTailSettings(
      BuildContext context, TelemetryProvider provider) async {
    if (!provider.isConnected) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(
          context, localizations.notConnectedCannotSetParameters,
          duration: const Duration(seconds: 2));
      return;
    }

    final parameters = provider.parameters;

    // ??Q_ENABLE??????1?????
    final qEnable = parameters['Q_ENABLE']?.toInt();
    if (qEnable == 1) {
      final shouldContinue = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.detectedVtolMode,
                  style: const TextStyle(color: AgcStatus.warning));
            },
          ),
          content: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(
                '${localizations.fcInVtolMode(localizations.singleEngineTail)}\n'
                '${localizations.step1DisableQEnable}\n'
                '${localizations.step2WaitReboot}\n'
                '${localizations.step3ClickAgain(localizations.singleEngineTail)}\n'
                '${localizations.setQEnableToZero}',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.cancel);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.setAndReboot);
                },
              ),
            ),
          ],
        ),
      );

      if (shouldContinue == true) {
        final screenContext = context;
        if (!screenContext.mounted) return;
        final localizations = AppLocalizations.of(screenContext)!;
        try {
          await widget.setParameterSync('Q_ENABLE', 0.0);
          debugPrint('? [??????] Q_ENABLE = 0 ???');

          // ?????????????
          await _setQEnableAndReboot(
              provider, 0.0, localizations.singleEngineTail);
        } catch (e) {
          debugPrint('? [??????] ??Q_ENABLE??: $e');
          if (screenContext.mounted) {
            CustomAlert.showError(
                screenContext, localizations.settingQEnableFailed(e.toString()),
                duration: const Duration(seconds: 3));
          }
        }
      }
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor:
              isDark ? glass.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.confirmSetSingleEngineTailParameters,
                  style: TextStyle(color: glass.onSurface));
            },
          ),
          content: Builder(
            builder: (context) => _buildFrameApplyConfirmContent(
              context,
              AppLocalizations.of(context)!
                  .quickSettingsServoMapSingleEngineTail,
              glass,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.cancel);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.confirm);
                },
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      // ??????
      if (_selectedFcModel == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(
              context, localizations.pleaseSelectFlightControllerModel);
        }
        return;
      }

      // ???????????
      await _resetParametersBeforeQuickSettings(provider);

      // ????
      final config = FrameParameterPreset.getConfig(
        fcModel: _selectedFcModel!,
        frameType: FrameType.singleEngineTail,
      );

      if (config == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(context, localizations.cannotGetConfiguration);
        }
        return;
      }

      // ??????????????????????????
      const defaultWingspan = WingspanCategory.medium;

      // 1. ??????
      for (final entry in config.baseParameters.entries) {
        if (entry.value is num) {
          try {
            await widget.setParameterSync(
                entry.key, (entry.value as num).toDouble());
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint('? [????] ??${entry.key}??: $e');
          }
        }
      }

      // 2. ????????????????AET-H743-Basic?S1?S2??????
      final servoChannels = config.getServoChannelsForFC(_selectedFcModel!);
      // ???????????????MIN?MAX?TRIM???????????
      int servoSuccessCount = await _setServoChannels(servoChannels);

      // 3. ????????????????????PID?
      final presetResults = await _applyPresetParameters(
        FrameType.singleEngineTail,
        defaultWingspan,
      );

      if (context.mounted) {
        final presetSummary = _generatePresetSummary(
          context,
          presetResults,
          servoCount: servoSuccessCount,
        );

        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showSuccess(
          context,
          localizations.parametersSetSuccessfully(
              localizations.singleEngineTail, presetSummary),
          duration: const Duration(seconds: 5),
        );

        // ???????????????
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted && provider.isConnected) {
            debugPrint('? [??????] ???????????????...');
            provider.requestParamsForFcUi(FcSettingsScreenId.quickSettings);
          }
        });
      }
    } catch (e) {
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(
            context, localizations.parameterSettingFailed(e.toString()));
      }
    }
  }

  /// ????V???????
  Future<void> _applySingleEngineVTailSettings(
      BuildContext context, TelemetryProvider provider) async {
    if (!provider.isConnected) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(
          context, localizations.notConnectedCannotSetParameters);
      return;
    }

    final parameters = provider.parameters;

    // ??Q_ENABLE??????1?????
    final qEnable = parameters['Q_ENABLE']?.toInt();
    if (qEnable == 1) {
      // Q_ENABLE?1???????????????0???
      final shouldContinue = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.detectedVtolMode,
                  style: const TextStyle(color: AgcStatus.warning));
            },
          ),
          content: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return SingleChildScrollView(
                child: Text(
                  '${localizations.fcInVtolMode(localizations.singleEngineVTail)}\n'
                  '${localizations.step1DisableQEnable}\n'
                  '${localizations.step2WaitReboot}\n'
                  '${localizations.step3ClickAgain(localizations.singleEngineVTail)}\n'
                  '${localizations.setQEnableToZero}',
                ),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.cancel);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.setAndReboot);
                },
              ),
            ),
          ],
        ),
      );

      if (shouldContinue == true) {
        final screenContext = context;
        if (!screenContext.mounted) return;
        final localizations = AppLocalizations.of(screenContext)!;
        // ??????Q_ENABLE?0
        try {
          await widget.setParameterSync('Q_ENABLE', 0.0);
          debugPrint('? [??V???] Q_ENABLE = 0 ???');

          // ?????????????
          await _setQEnableAndReboot(
              provider, 0.0, localizations.singleEngineVTail);
        } catch (e) {
          debugPrint('? [??V???] ??Q_ENABLE??: $e');
          if (screenContext.mounted) {
            CustomAlert.showError(
                screenContext, localizations.settingQEnableFailed(e.toString()),
                duration: const Duration(seconds: 3));
          }
        }
      }
      return; // ???????????????????????
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor:
              isDark ? glass.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.confirmSetSingleEngineVTailParameters,
                  style: TextStyle(color: glass.onSurface));
            },
          ),
          content: Builder(
            builder: (context) => _buildFrameApplyConfirmContent(
              context,
              AppLocalizations.of(context)!
                  .quickSettingsServoMapSingleEngineVTail,
              glass,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.cancel);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.confirm);
                },
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      // ??????
      if (_selectedFcModel == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(
              context, localizations.pleaseSelectFlightControllerModel);
        }
        return;
      }

      // ???????????
      await _resetParametersBeforeQuickSettings(provider);

      // ????
      final config = FrameParameterPreset.getConfig(
        fcModel: _selectedFcModel!,
        frameType: FrameType.singleEngineVTail,
      );

      if (config == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(context, localizations.cannotGetConfiguration);
        }
        return;
      }

      const defaultWingspan = WingspanCategory.medium;

      // 1. ??????
      for (final entry in config.baseParameters.entries) {
        if (entry.value is num) {
          try {
            await widget.setParameterSync(
                entry.key, (entry.value as num).toDouble());
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint('? [????] ??${entry.key}??: $e');
          }
        }
      }

      // 2. ?????????MIN?MAX?TRIM???????????
      final servoChannels = config.getServoChannelsForFC(_selectedFcModel!);
      int servoSuccessCount = await _setServoChannels(servoChannels);

      // 3. ??????
      final presetResults = await _applyPresetParameters(
        FrameType.singleEngineVTail,
        defaultWingspan,
      );

      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        final presetSummary = _generatePresetSummary(
          context,
          presetResults,
          servoCount: servoSuccessCount,
        );

        CustomAlert.showSuccess(
          context,
          localizations.parametersSetSuccessfully(
              localizations.singleEngineVTail, presetSummary),
          duration: const Duration(seconds: 5),
        );

        // ???????????????
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted && provider.isConnected) {
            debugPrint('? [??V???] ???????????????...');
            provider.requestParamsForFcUi(FcSettingsScreenId.quickSettings);
          }
        });
      }
    } catch (e) {
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(
            context, localizations.parameterSettingFailed(e.toString()));
      }
    }
  }

  /// ????????????
  Future<void> _applySingleEngineFlyingWingSettings(
      BuildContext context, TelemetryProvider provider) async {
    if (!provider.isConnected) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(
          context, localizations.notConnectedCannotSetParameters);
      return;
    }

    final parameters = provider.parameters;

    // ??Q_ENABLE??????1?????
    final qEnable = parameters['Q_ENABLE']?.toInt();
    if (qEnable == 1) {
      // Q_ENABLE?1???????????????0???
      final shouldContinue = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.detectedVtolMode,
                  style: const TextStyle(color: AgcStatus.warning));
            },
          ),
          content: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return SingleChildScrollView(
                child: Text(
                  '${localizations.fcInVtolMode(localizations.singleEngineFlyingWing)}\n'
                  '${localizations.step1DisableQEnable}\n'
                  '${localizations.step2WaitReboot}\n'
                  '${localizations.step3ClickAgain(localizations.singleEngineFlyingWing)}\n'
                  '${localizations.setQEnableToZero}',
                ),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.cancel);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.setAndReboot);
                },
              ),
            ),
          ],
        ),
      );

      if (shouldContinue == true) {
        final screenContext = context;
        if (!screenContext.mounted) return;
        final localizations = AppLocalizations.of(screenContext)!;
        // ??????Q_ENABLE?0
        try {
          await widget.setParameterSync('Q_ENABLE', 0.0);
          debugPrint('? [??????] Q_ENABLE = 0 ???');

          // ?????????????
          await _setQEnableAndReboot(
              provider, 0.0, localizations.singleEngineFlyingWing);
        } catch (e) {
          debugPrint('? [??????] ??Q_ENABLE??: $e');
          if (screenContext.mounted) {
            CustomAlert.showError(
                screenContext, localizations.settingQEnableFailed(e.toString()),
                duration: const Duration(seconds: 3));
          }
        }
      }
      return; // ???????????????????????
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            return Text(
                localizations.confirmSetSingleEngineFlyingWingParameters);
          },
        ),
        content: Builder(
          builder: (context) => _buildFrameApplyConfirmContent(
            context,
            AppLocalizations.of(context)!
                .quickSettingsServoMapSingleEngineFlyingWing,
            Theme.of(context).colorScheme,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.cancel);
              },
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.confirm);
              },
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // ??????
      if (_selectedFcModel == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(
              context, localizations.pleaseSelectFlightControllerModel);
        }
        return;
      }

      // ???????????
      await _resetParametersBeforeQuickSettings(provider);

      // ????
      final config = FrameParameterPreset.getConfig(
        fcModel: _selectedFcModel!,
        frameType: FrameType.singleEngineFlyingWing,
      );

      if (config == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(context, localizations.cannotGetConfiguration);
        }
        return;
      }

      const defaultWingspan = WingspanCategory.medium;

      // 1. ??????
      for (final entry in config.baseParameters.entries) {
        if (entry.value is num) {
          try {
            await widget.setParameterSync(
                entry.key, (entry.value as num).toDouble());
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint('? [????] ??${entry.key}??: $e');
          }
        }
      }

      // 2. ?????????MIN?MAX?TRIM???????????
      final servoChannels = config.getServoChannelsForFC(_selectedFcModel!);
      int servoSuccessCount = await _setServoChannels(servoChannels);

      // 3. ??????
      final presetResults = await _applyPresetParameters(
        FrameType.singleEngineFlyingWing,
        defaultWingspan,
      );

      if (context.mounted) {
        final presetSummary = StringBuffer();
        final localizations = AppLocalizations.of(context)!;
        presetSummary.writeln(localizations.servoChannelsSet(
            servoSuccessCount, servoChannels.length));
        if (presetResults['flightMode']! > 0) {
          presetSummary.writeln(
              localizations.flightModePresetSet(presetResults['flightMode']!));
        }
        if (presetResults['failsafe']! > 0) {
          presetSummary.writeln(
              localizations.failsafePresetSet(presetResults['failsafe']!));
        }

        CustomAlert.showSuccess(
          context,
          localizations.parametersSetSuccessfully(
              localizations.singleEngineFlyingWing, presetSummary.toString()),
          duration: const Duration(seconds: 5),
        );

        // ???????????????
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted && provider.isConnected) {
            debugPrint('? [??????] ???????????????...');
            provider.requestParamsForFcUi(FcSettingsScreenId.quickSettings);
          }
        });
      }
    } catch (e) {
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(
            context, localizations.parameterSettingFailed(e.toString()));
      }
    }
  }

  /// ????????????
  Future<void> _applyTwinEngineTailSettings(
      BuildContext context, TelemetryProvider provider) async {
    if (!provider.isConnected) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(
          context, localizations.notConnectedCannotSetParameters);
      return;
    }

    final parameters = provider.parameters;

    // ??Q_ENABLE??????1?????
    final qEnable = parameters['Q_ENABLE']?.toInt();
    if (qEnable == 1) {
      // Q_ENABLE?1???????????????0???
      final shouldContinue = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.detectedVtolMode,
                  style: const TextStyle(color: AgcStatus.warning));
            },
          ),
          content: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return SingleChildScrollView(
                child: Text(
                  '${localizations.fcInVtolMode(localizations.dualEngineTail)}\n'
                  '${localizations.step1DisableQEnable}\n'
                  '${localizations.step2WaitReboot}\n'
                  '${localizations.step3ClickAgain(localizations.dualEngineTail)}\n'
                  '${localizations.setQEnableToZero}',
                ),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.cancel);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.setAndReboot);
                },
              ),
            ),
          ],
        ),
      );

      if (shouldContinue == true) {
        final screenContext = context;
        if (!screenContext.mounted) return;
        final localizations = AppLocalizations.of(screenContext)!;
        // ??????Q_ENABLE?0
        try {
          await widget.setParameterSync('Q_ENABLE', 0.0);
          debugPrint('? [??????] Q_ENABLE = 0 ???');

          // ?????????????
          await _setQEnableAndReboot(
              provider, 0.0, localizations.dualEngineTail);
        } catch (e) {
          debugPrint('? [??????] ??Q_ENABLE??: $e');
          if (screenContext.mounted) {
            CustomAlert.showError(
                screenContext, localizations.settingQEnableFailed(e.toString()),
                duration: const Duration(seconds: 3));
          }
        }
      }
      return; // ???????????????????????
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            return Text(localizations.confirmSetDualEngineTailParameters);
          },
        ),
        content: Builder(
          builder: (context) => _buildFrameApplyConfirmContent(
            context,
            AppLocalizations.of(context)!
                .quickSettingsServoMapTwinEngineTail,
            Theme.of(context).colorScheme,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.cancel);
              },
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.confirm);
              },
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // ??????
      if (_selectedFcModel == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(
              context, localizations.pleaseSelectFlightControllerModel);
        }
        return;
      }

      // ???????????
      await _resetParametersBeforeQuickSettings(provider);

      // ????
      final config = FrameParameterPreset.getConfig(
        fcModel: _selectedFcModel!,
        frameType: FrameType.twinEngineTail,
      );

      if (config == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(context, localizations.cannotGetConfiguration);
        }
        return;
      }

      const defaultWingspan = WingspanCategory.medium;

      // 1. ??????
      for (final entry in config.baseParameters.entries) {
        if (entry.value is num) {
          try {
            await widget.setParameterSync(
                entry.key, (entry.value as num).toDouble());
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint('? [????] ??${entry.key}??: $e');
          }
        }
      }

      // 2. ?????????MIN?MAX?TRIM???????????
      final servoChannels = config.getServoChannelsForFC(_selectedFcModel!);
      int servoSuccessCount = await _setServoChannels(servoChannels);

      // 3. ??????
      final presetResults = await _applyPresetParameters(
        FrameType.twinEngineTail,
        defaultWingspan,
      );

      if (context.mounted) {
        final presetSummary = StringBuffer();
        final localizations = AppLocalizations.of(context)!;
        presetSummary.writeln(localizations.servoChannelsSet(
            servoSuccessCount, servoChannels.length));
        if (presetResults['flightMode']! > 0) {
          presetSummary.writeln(
              localizations.flightModePresetSet(presetResults['flightMode']!));
        }
        if (presetResults['failsafe']! > 0) {
          presetSummary.writeln(
              localizations.failsafePresetSet(presetResults['failsafe']!));
        }

        CustomAlert.showSuccess(
          context,
          localizations.parametersSetSuccessfully(
              localizations.dualEngineTail, presetSummary.toString()),
          duration: const Duration(seconds: 5),
        );

        // ???????????????
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted && provider.isConnected) {
            debugPrint('? [??????] ???????????????...');
            provider.requestParamsForFcUi(FcSettingsScreenId.quickSettings);
          }
        });
      }
    } catch (e) {
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(
            context, localizations.parameterSettingFailed(e.toString()));
      }
    }
  }

  /// ????V???????
  Future<void> _applyTwinEngineVTailSettings(
      BuildContext context, TelemetryProvider provider) async {
    if (!provider.isConnected) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(
          context, localizations.notConnectedCannotSetParameters);
      return;
    }

    final parameters = provider.parameters;

    // ??Q_ENABLE??????1?????
    final qEnable = parameters['Q_ENABLE']?.toInt();
    if (qEnable == 1) {
      // Q_ENABLE?1???????????????0???
      final shouldContinue = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.detectedVtolMode,
                  style: const TextStyle(color: AgcStatus.warning));
            },
          ),
          content: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return SingleChildScrollView(
                child: Text(
                  '${localizations.fcInVtolMode(localizations.dualEngineVTail)}\n'
                  '${localizations.step1DisableQEnable}\n'
                  '${localizations.step2WaitReboot}\n'
                  '${localizations.step3ClickAgain(localizations.dualEngineVTail)}\n'
                  '${localizations.setQEnableToZero}',
                ),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.cancel);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.setAndReboot);
                },
              ),
            ),
          ],
        ),
      );

      if (shouldContinue == true) {
        final screenContext = context;
        if (!screenContext.mounted) return;
        final localizations = AppLocalizations.of(screenContext)!;
        // ??????Q_ENABLE?0
        try {
          await widget.setParameterSync('Q_ENABLE', 0.0);
          debugPrint('? [??V???] Q_ENABLE = 0 ???');

          // ?????????????
          await _setQEnableAndReboot(
              provider, 0.0, localizations.dualEngineVTail);
        } catch (e) {
          debugPrint('? [??V???] ??Q_ENABLE??: $e');
          if (screenContext.mounted) {
            CustomAlert.showError(
                screenContext, localizations.settingQEnableFailed(e.toString()),
                duration: const Duration(seconds: 3));
          }
        }
      }
      return; // ???????????????????????
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            return Text(localizations.confirmSetDualEngineVTailParameters);
          },
        ),
        content: Builder(
          builder: (context) => _buildFrameApplyConfirmContent(
            context,
            AppLocalizations.of(context)!
                .quickSettingsServoMapTwinEngineVTail,
            Theme.of(context).colorScheme,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.cancel);
              },
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.confirm);
              },
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // ??????
      if (_selectedFcModel == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(
              context, localizations.pleaseSelectFlightControllerModel);
        }
        return;
      }

      // ???????????
      await _resetParametersBeforeQuickSettings(provider);

      // ????
      final config = FrameParameterPreset.getConfig(
        fcModel: _selectedFcModel!,
        frameType: FrameType.twinEngineVTail,
      );

      if (config == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(context, localizations.cannotGetConfiguration);
        }
        return;
      }

      const defaultWingspan = WingspanCategory.medium;

      // 1. ??????
      for (final entry in config.baseParameters.entries) {
        if (entry.value is num) {
          try {
            await widget.setParameterSync(
                entry.key, (entry.value as num).toDouble());
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint('? [????] ??${entry.key}??: $e');
          }
        }
      }

      // 2. ?????????MIN?MAX?TRIM???????????
      final servoChannels = config.getServoChannelsForFC(_selectedFcModel!);
      int servoSuccessCount = await _setServoChannels(servoChannels);

      // 3. ??????
      final presetResults = await _applyPresetParameters(
        FrameType.twinEngineVTail,
        defaultWingspan,
      );

      if (context.mounted) {
        final presetSummary = StringBuffer();
        final localizations = AppLocalizations.of(context)!;
        presetSummary.writeln(localizations.servoChannelsSet(
            servoSuccessCount, servoChannels.length));
        if (presetResults['flightMode']! > 0) {
          presetSummary.writeln(
              localizations.flightModePresetSet(presetResults['flightMode']!));
        }
        if (presetResults['failsafe']! > 0) {
          presetSummary.writeln(
              localizations.failsafePresetSet(presetResults['failsafe']!));
        }

        CustomAlert.showSuccess(
          context,
          localizations.parametersSetSuccessfully(
              localizations.dualEngineVTail, presetSummary.toString()),
          duration: const Duration(seconds: 5),
        );

        // ???????????????
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted && provider.isConnected) {
            debugPrint('? [??V???] ???????????????...');
            provider.requestParamsForFcUi(FcSettingsScreenId.quickSettings);
          }
        });
      }
    } catch (e) {
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(
            context, localizations.parameterSettingFailed(e.toString()));
      }
    }
  }

  /// ??Y3??(??)??????
  Future<void> _applyY3VtolTailSettings(
      BuildContext context, TelemetryProvider provider) async {
    if (!provider.isConnected) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(
          context, localizations.notConnectedCannotSetParameters);
      return;
    }

    final localizations = AppLocalizations.of(context)!;
    final parameters = provider.parameters;

    // ??Q_Enable??
    final qEnable = parameters['Q_ENABLE']?.toInt();
    if (qEnable != 1) {
      // Q_Enable????1????????
      final shouldContinue = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.needToEnableVtol);
            },
          ),
          content: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return SingleChildScrollView(
                child: Text(
                  '${localizations.qEnableNotSetToOne}'
                  '${localizations.pleaseFollowSteps}'
                  '${localizations.step1SetQEnableToOne}\n'
                  '${localizations.step2WaitReboot}\n'
                  '${localizations.step3ClickAgainVtol(localizations.y3VtolTail)}\n'
                  '${localizations.setQEnableToOne}',
                ),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.cancel);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.setAndReboot);
                },
              ),
            ),
          ],
        ),
      );

      if (shouldContinue == true) {
        // ??????Q_ENABLE
        try {
          await widget.setParameterSync('Q_ENABLE', 1.0);
          debugPrint('? [Y3????] Q_ENABLE = 1 ???');

          // ?????????????
          await _setQEnableAndReboot(provider, 1.0, localizations.y3VtolTail);
        } catch (e) {
          debugPrint('? [Y3????] ??Q_ENABLE??: $e');
          if (context.mounted) {
            final localizations = AppLocalizations.of(context)!;
            CustomAlert.showError(
                context, localizations.settingQEnableFailed(e.toString()),
                duration: const Duration(seconds: 3));
          }
        }
      }
      return; // ???????????????????????
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            return Text(localizations.confirmSetY3QuadplaneTailParameters);
          },
        ),
        content: Builder(
          builder: (context) => _buildFrameApplyConfirmContent(
            context,
            AppLocalizations.of(context)!.quickSettingsServoMapY3VtolTail,
            Theme.of(context).colorScheme,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.cancel);
              },
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.confirm);
              },
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // ??????
      if (_selectedFcModel == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(
              context, localizations.pleaseSelectFlightControllerModel);
        }
        return;
      }

      // ???????????
      await _resetParametersBeforeQuickSettings(provider);

      // ????
      final config = FrameParameterPreset.getConfig(
        fcModel: _selectedFcModel!,
        frameType: FrameType.y3VtolTail,
      );

      if (config == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(context, localizations.cannotGetConfiguration);
        }
        return;
      }

      // ??????????????????????????
      const defaultWingspan = WingspanCategory.medium;

      // 1. ????????????????AET-H743-Basic?S1?S2??????
      final servoChannels = config.getServoChannelsForFC(_selectedFcModel!);
      // ???????????????MIN?MAX?TRIM???????????
      int servoSuccessCount = await _setServoChannels(servoChannels);

      // 2. ??PreArm?????Q_ASSIST_SPEED, Q_M_SPIN_MIN, Q_M_SPIN_ARM?
      final preArmSuccessCount = await _setQuadPlanePreArmRequiredParameters();

      // 3. ????????????????????PID?
      final presetResults = await _applyPresetParameters(
        FrameType.y3VtolTail,
        defaultWingspan,
      );

      if (context.mounted) {
        final presetSummary = _generatePresetSummary(
          context,
          presetResults,
          servoCount: servoSuccessCount,
          preArmCount: preArmSuccessCount,
        );

        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showSuccess(
          context,
          localizations.parametersSetSuccessfully(
              localizations.y3VtolTail, presetSummary),
          duration: const Duration(seconds: 5),
        );

        // ???????????????
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted && provider.isConnected) {
            debugPrint('? [Y3??(??)??] ???????????????...');
            provider.requestParamsForFcUi(FcSettingsScreenId.quickSettings);
          }
        });
      }
    } catch (e) {
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(
            context, localizations.parameterSettingFailed(e.toString()));
      }
    }
  }

  /// ??Y3??(V?)??????
  Future<void> _applyY3VtolVTailSettings(
      BuildContext context, TelemetryProvider provider) async {
    if (!provider.isConnected) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(
          context, localizations.notConnectedCannotSetParameters);
      return;
    }

    final localizations = AppLocalizations.of(context)!;
    final parameters = provider.parameters;

    // ??Q_Enable??
    final qEnable = parameters['Q_ENABLE']?.toInt();
    if (qEnable != 1) {
      // Q_Enable????1????????
      final shouldContinue = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.needToEnableVtol);
            },
          ),
          content: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return SingleChildScrollView(
                child: Text(
                  '${localizations.qEnableNotSetToOne}'
                  '${localizations.pleaseFollowSteps}'
                  '${localizations.step1SetQEnableToOne}\n'
                  '${localizations.step2WaitReboot}\n'
                  '${localizations.step3ClickAgainVtol(localizations.y3VtolVTail)}\n'
                  '${localizations.setQEnableToOne}',
                ),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.cancel);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.setAndReboot);
                },
              ),
            ),
          ],
        ),
      );

      if (shouldContinue == true) {
        // ??????Q_ENABLE
        try {
          await widget.setParameterSync('Q_ENABLE', 1.0);
          debugPrint('? [Y3??(V?)??] Q_ENABLE = 1 ???');

          // ?????????????
          await _setQEnableAndReboot(provider, 1.0, localizations.y3VtolVTail);
        } catch (e) {
          debugPrint('? [Y3??(V?)??] ??Q_ENABLE??: $e');
          if (context.mounted) {
            final localizations = AppLocalizations.of(context)!;
            CustomAlert.showError(
                context, localizations.settingQEnableFailed(e.toString()),
                duration: const Duration(seconds: 3));
          }
        }
      }
      return; // ???????????????????????
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            return Text(localizations.confirmSetY3QuadplaneVTailParameters);
          },
        ),
        content: Builder(
          builder: (context) => _buildFrameApplyConfirmContent(
            context,
            AppLocalizations.of(context)!
                .quickSettingsServoMapY3VtolVTail,
            Theme.of(context).colorScheme,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.cancel);
              },
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.confirm);
              },
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // ??????
      if (_selectedFcModel == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(
              context, localizations.pleaseSelectFlightControllerModel);
        }
        return;
      }

      // ???????????
      await _resetParametersBeforeQuickSettings(provider);

      // ????
      final config = FrameParameterPreset.getConfig(
        fcModel: _selectedFcModel!,
        frameType: FrameType.y3VtolVTail,
      );

      if (config == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(context, localizations.cannotGetConfiguration);
        }
        return;
      }

      const defaultWingspan = WingspanCategory.medium;

      // 1. ??????
      for (final entry in config.baseParameters.entries) {
        if (entry.value is num) {
          try {
            await widget.setParameterSync(
                entry.key, (entry.value as num).toDouble());
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint('? [????] ??${entry.key}??: $e');
          }
        }
      }

      // 2. ????????????????AET-H743-Basic?S1?S2??????
      final servoChannels = config.getServoChannelsForFC(_selectedFcModel!);
      // ???????????????MIN?MAX?TRIM???????????
      int servoSuccessCount = await _setServoChannels(servoChannels);

      // 3. ??PreArm?????Q_ASSIST_SPEED, Q_M_SPIN_MIN, Q_M_SPIN_ARM?
      final preArmSuccessCount = await _setQuadPlanePreArmRequiredParameters();

      // 4. ????????????????????PID?
      final presetResults = await _applyPresetParameters(
        FrameType.y3VtolVTail,
        defaultWingspan,
      );

      if (context.mounted) {
        final presetSummary = StringBuffer();
        final localizations = AppLocalizations.of(context)!;
        presetSummary.writeln(localizations.servoChannelsSet(
            servoSuccessCount, servoChannels.length));
        presetSummary
            .writeln(localizations.preArmParametersSet(preArmSuccessCount));
        if (presetResults['flightMode']! > 0) {
          presetSummary.writeln(
              localizations.flightModePresetSet(presetResults['flightMode']!));
        }
        if (presetResults['failsafe']! > 0) {
          presetSummary.writeln(
              localizations.failsafePresetSet(presetResults['failsafe']!));
        }
        if (presetResults['pid']! > 0) {
          presetSummary
              .writeln(localizations.pidPresetSet(presetResults['pid']!));
        }

        CustomAlert.showSuccess(
          context,
          localizations.parametersSetSuccessfully(
              localizations.y3VtolVTail, presetSummary.toString()),
          duration: const Duration(seconds: 5),
        );

        // ???????????????
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted && provider.isConnected) {
            debugPrint('? [Y3??(V?)??] ???????????????...');
            provider.requestParamsForFcUi(FcSettingsScreenId.quickSettings);
          }
        });
      }
    } catch (e) {
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(
            context, localizations.parameterSettingFailed(e.toString()));
      }
    }
  }

  /// ??4+1????????????
  Future<void> _apply4Plus1VtolSettings(
      BuildContext context, TelemetryProvider provider) async {
    if (!provider.isConnected) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(
          context, localizations.notConnectedCannotSetParameters);
      return;
    }

    final localizations = AppLocalizations.of(context)!;
    final parameters = provider.parameters;

    // ??Q_Enable??
    final qEnable = parameters['Q_ENABLE']?.toInt();
    if (qEnable != 1) {
      // Q_Enable????1????????
      final shouldContinue = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.needToEnableVtol);
            },
          ),
          content: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return SingleChildScrollView(
                child: Text(
                  '${localizations.qEnableNotSetToOne}'
                  '${localizations.pleaseFollowSteps}'
                  '${localizations.step1SetQEnableToOne}\n'
                  '${localizations.step2WaitReboot}\n'
                  '${localizations.step3ClickAgainVtol(localizations.fourPlusOneVtol)}\n'
                  '${localizations.setQEnableToOne}',
                ),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.cancel);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.setAndReboot);
                },
              ),
            ),
          ],
        ),
      );

      if (shouldContinue == true) {
        // ??????Q_ENABLE
        try {
          await widget.setParameterSync('Q_ENABLE', 1.0);
          debugPrint('? [4+1????????] Q_ENABLE = 1 ???');

          // ?????????????
          await _setQEnableAndReboot(
              provider, 1.0, localizations.fourPlusOneVtol);
        } catch (e) {
          debugPrint('? [4+1????????] ??Q_ENABLE??: $e');
          if (context.mounted) {
            final localizations = AppLocalizations.of(context)!;
            CustomAlert.showError(
                context, localizations.settingQEnableFailed(e.toString()),
                duration: const Duration(seconds: 3));
          }
        }
      }
      return; // ???????????????????????
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            return Text(localizations.confirmSet4Plus1QuadplaneParameters);
          },
        ),
        content: Builder(
          builder: (context) => _buildFrameApplyConfirmContent(
            context,
            AppLocalizations.of(context)!.quickSettingsServoMap4Plus1Vtol,
            Theme.of(context).colorScheme,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.cancel);
              },
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.confirm);
              },
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // ??????
      if (_selectedFcModel == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(
              context, localizations.pleaseSelectFlightControllerModel);
        }
        return;
      }

      // ???????????
      await _resetParametersBeforeQuickSettings(provider);

      // ????
      final config = FrameParameterPreset.getConfig(
        fcModel: _selectedFcModel!,
        frameType: FrameType.fourPlusOneVtol,
      );

      if (config == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(context, localizations.cannotGetConfiguration);
        }
        return;
      }

      const defaultWingspan = WingspanCategory.medium;

      // 1. ??????
      for (final entry in config.baseParameters.entries) {
        if (entry.value is num) {
          try {
            await widget.setParameterSync(
                entry.key, (entry.value as num).toDouble());
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint('? [????] ??${entry.key}??: $e');
          }
        }
      }

      // 2. ????????????????AET-H743-Basic?S1?S2??????
      final servoChannels = config.getServoChannelsForFC(_selectedFcModel!);
      // ???????????????MIN?MAX?TRIM???????????
      int servoSuccessCount = await _setServoChannels(servoChannels);

      // 3. ??PreArm?????Q_ASSIST_SPEED, Q_M_SPIN_MIN, Q_M_SPIN_ARM?
      final preArmSuccessCount = await _setQuadPlanePreArmRequiredParameters();

      // 4. ????????????????????PID?
      final presetResults = await _applyPresetParameters(
        FrameType.fourPlusOneVtol,
        defaultWingspan,
      );

      if (context.mounted) {
        final presetSummary = StringBuffer();
        final localizations = AppLocalizations.of(context)!;
        presetSummary.writeln(localizations.servoChannelsSet(
            servoSuccessCount, servoChannels.length));
        presetSummary
            .writeln(localizations.preArmParametersSet(preArmSuccessCount));
        if (presetResults['flightMode']! > 0) {
          presetSummary.writeln(
              localizations.flightModePresetSet(presetResults['flightMode']!));
        }
        if (presetResults['failsafe']! > 0) {
          presetSummary.writeln(
              localizations.failsafePresetSet(presetResults['failsafe']!));
        }
        if (presetResults['pid']! > 0) {
          presetSummary
              .writeln(localizations.pidPresetSet(presetResults['pid']!));
        }

        CustomAlert.showSuccess(
          context,
          localizations.parametersSetSuccessfully(
              localizations.fourPlusOneVtol, presetSummary.toString()),
          duration: const Duration(seconds: 5),
        );

        // ???????????????
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted && provider.isConnected) {
            debugPrint('? [4+1????] ???????????????...');
            provider.requestParamsForFcUi(FcSettingsScreenId.quickSettings);
          }
        });
      }
    } catch (e) {
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(
            context, localizations.parameterSettingFailed(e.toString()));
      }
    }
  }

  /// ??4+2????????
  Future<void> _apply4Plus2TiltSettings(
      BuildContext context, TelemetryProvider provider) async {
    if (!provider.isConnected) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(
          context, localizations.notConnectedCannotSetParameters);
      return;
    }

    final localizations = AppLocalizations.of(context)!;
    final parameters = provider.parameters;

    // ??Q_Enable??
    final qEnable = parameters['Q_ENABLE']?.toInt();
    if (qEnable != 1) {
      // Q_Enable????1????????
      final shouldContinue = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.needToEnableVtol);
            },
          ),
          content: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return SingleChildScrollView(
                child: Text(
                  '${localizations.qEnableNotSetToOne}'
                  '${localizations.pleaseFollowSteps}'
                  '${localizations.step1SetQEnableToOne}\n'
                  '${localizations.step2WaitReboot}\n'
                  '${localizations.step3ClickAgainVtol(localizations.fourPlusTwoTilt)}\n'
                  '${localizations.setQEnableToOne}',
                ),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.cancel);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.setAndReboot);
                },
              ),
            ),
          ],
        ),
      );

      if (shouldContinue == true) {
        // ??????Q_ENABLE
        try {
          await widget.setParameterSync('Q_ENABLE', 1.0);
          debugPrint('? [4+2????] Q_ENABLE = 1 ???');

          // ?????????????
          await _setQEnableAndReboot(
              provider, 1.0, localizations.fourPlusTwoTilt);
        } catch (e) {
          debugPrint('? [4+2????] ??Q_ENABLE??: $e');
          if (context.mounted) {
            final localizations = AppLocalizations.of(context)!;
            CustomAlert.showError(
                context, localizations.settingQEnableFailed(e.toString()),
                duration: const Duration(seconds: 3));
          }
        }
      }
      return; // ???????????????????????
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            return Text(localizations.confirmSet4Plus2TiltParameters);
          },
        ),
        content: Builder(
          builder: (context) => _buildFrameApplyConfirmContent(
            context,
            AppLocalizations.of(context)!.quickSettingsServoMap4Plus2Tilt,
            Theme.of(context).colorScheme,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.cancel);
              },
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.confirm);
              },
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // ??????
      if (_selectedFcModel == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(
              context, localizations.pleaseSelectFlightControllerModel);
        }
        return;
      }

      // ???????????
      await _resetParametersBeforeQuickSettings(provider);

      // ????
      final config = FrameParameterPreset.getConfig(
        fcModel: _selectedFcModel!,
        frameType: FrameType.fourPlusTwoTilt,
      );

      if (config == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(context, localizations.cannotGetConfiguration);
        }
        return;
      }

      const defaultWingspan = WingspanCategory.medium;

      // 1. ??????
      for (final entry in config.baseParameters.entries) {
        if (entry.value is num) {
          try {
            await widget.setParameterSync(
                entry.key, (entry.value as num).toDouble());
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint('? [????] ??${entry.key}??: $e');
          }
        }
      }

      // 2. ????????????????AET-H743-Basic?S1?S2??????
      final servoChannels = config.getServoChannelsForFC(_selectedFcModel!);
      // ???????????????MIN?MAX?TRIM???????????
      int servoSuccessCount = await _setServoChannels(servoChannels);

      // 3. ??PreArm?????Q_ASSIST_SPEED, Q_M_SPIN_MIN, Q_M_SPIN_ARM?
      final preArmSuccessCount = await _setQuadPlanePreArmRequiredParameters();

      // 4. ????????????????????PID?
      final presetResults = await _applyPresetParameters(
        FrameType.fourPlusTwoTilt,
        defaultWingspan,
      );

      if (context.mounted) {
        final presetSummary = StringBuffer();
        final localizations = AppLocalizations.of(context)!;
        presetSummary.writeln(localizations.servoChannelsSet(
            servoSuccessCount, servoChannels.length));
        presetSummary
            .writeln(localizations.preArmParametersSet(preArmSuccessCount));
        if (presetResults['flightMode']! > 0) {
          presetSummary.writeln(
              localizations.flightModePresetSet(presetResults['flightMode']!));
        }
        if (presetResults['failsafe']! > 0) {
          presetSummary.writeln(
              localizations.failsafePresetSet(presetResults['failsafe']!));
        }
        if (presetResults['pid']! > 0) {
          presetSummary
              .writeln(localizations.pidPresetSet(presetResults['pid']!));
        }

        CustomAlert.showSuccess(
          context,
          localizations.parametersSetSuccessfully(
              localizations.fourPlusTwoTilt, presetSummary.toString()),
          duration: const Duration(seconds: 5),
        );
      }
    } catch (e) {
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(
            context, localizations.parameterSettingFailed(e.toString()));
      }
    }
  }

  /// ????????????
  Future<void> _apply2AxisTiltSettings(
      BuildContext context, TelemetryProvider provider) async {
    if (!provider.isConnected) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(
          context, localizations.notConnectedCannotSetParameters);
      return;
    }

    final parameters = provider.parameters;

    // ??Q_Enable??
    final qEnable = parameters['Q_ENABLE']?.toInt();
    if (qEnable != 1) {
      // Q_Enable????1????????
      final shouldContinue = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.needToEnableVtol);
            },
          ),
          content: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return SingleChildScrollView(
                child: Text(
                  '${localizations.qEnableNotSetToOne}'
                  '${localizations.pleaseFollowSteps}'
                  '${localizations.step1SetQEnableToOne}\n'
                  '${localizations.step2WaitReboot}\n'
                  '${localizations.step3ClickAgainVtol(localizations.twoAxisTilt)}\n'
                  '${localizations.setQEnableToOne}',
                ),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.cancel);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.setAndReboot);
                },
              ),
            ),
          ],
        ),
      );

      if (shouldContinue == true) {
        final screenContext = context;
        if (!screenContext.mounted) return;
        final localizations = AppLocalizations.of(screenContext)!;
        // ??????Q_ENABLE
        try {
          await widget.setParameterSync('Q_ENABLE', 1.0);
          debugPrint('? [??????] Q_ENABLE = 1 ???');

          // ?????????????
          await _setQEnableAndReboot(provider, 1.0, localizations.twoAxisTilt);
        } catch (e) {
          debugPrint('? [??????] ??Q_ENABLE??: $e');
          if (screenContext.mounted) {
            CustomAlert.showError(
                screenContext, localizations.settingQEnableFailed(e.toString()),
                duration: const Duration(seconds: 3));
          }
        }
      }
      return; // ???????????????????????
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            return Text(localizations.confirmSetTwoAxisTiltParameters);
          },
        ),
        content: Builder(
          builder: (context) => _buildFrameApplyConfirmContent(
            context,
            AppLocalizations.of(context)!.quickSettingsServoMapTwoAxisTilt,
            Theme.of(context).colorScheme,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.cancel);
              },
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.confirm);
              },
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // ??????
      if (_selectedFcModel == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(
              context, localizations.pleaseSelectFlightControllerModel);
        }
        return;
      }

      // ???????????
      await _resetParametersBeforeQuickSettings(provider);

      // ????
      final config = FrameParameterPreset.getConfig(
        fcModel: _selectedFcModel!,
        frameType: FrameType.twoAxisTilt,
      );

      if (config == null) {
        if (context.mounted) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showError(context, localizations.cannotGetConfiguration);
        }
        return;
      }

      const defaultWingspan = WingspanCategory.medium;

      // 1. ??????
      for (final entry in config.baseParameters.entries) {
        if (entry.value is num) {
          try {
            await widget.setParameterSync(
                entry.key, (entry.value as num).toDouble());
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint('? [????] ??${entry.key}??: $e');
          }
        }
      }

      // 2. ????????????????AET-H743-Basic?S1?S2??????
      final servoChannels = config.getServoChannelsForFC(_selectedFcModel!);
      // ???????????????MIN?MAX?TRIM???????????
      int servoSuccessCount = await _setServoChannels(servoChannels);

      // 3. ??PreArm?????Q_ASSIST_SPEED, Q_M_SPIN_MIN, Q_M_SPIN_ARM?
      final preArmSuccessCount = await _setQuadPlanePreArmRequiredParameters();

      // 4. ????????????????????PID?
      final presetResults = await _applyPresetParameters(
        FrameType.twoAxisTilt,
        defaultWingspan,
      );

      if (context.mounted) {
        final presetSummary = _generatePresetSummary(
          context,
          presetResults,
          servoCount: servoSuccessCount,
          preArmCount: preArmSuccessCount,
        );

        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showSuccess(
          context,
          localizations.parametersSetSuccessfully(
              localizations.twoAxisTilt, presetSummary),
          duration: const Duration(seconds: 5),
        );
      }
    } catch (e) {
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(
            context, localizations.parameterSettingFailed(e.toString()));
      }
    }
  }

  /// ????????????????
  String _getServoFunctionName(int function) {
    final loc = AppLocalizations.of(context)!;
    switch (function) {
      case 0:
        return loc.quickSettingsServoFunctionNone;
      case 70:
        return loc.quickSettingsServoFunctionThrottle;
      case 33:
        return loc.quickSettingsServoFunctionMotor1;
      case 34:
        return loc.quickSettingsServoFunctionMotor2;
      case 35:
        return loc.quickSettingsServoFunctionMotor3;
      case 36:
        return loc.quickSettingsServoFunctionMotor4;
      case 75:
        return loc.quickSettingsServoFunctionTiltMotorLeft;
      case 76:
        return loc.quickSettingsServoFunctionTiltMotorRight;
      case 4:
        return loc.quickSettingsServoFunctionAileron;
      case 19:
        return loc.quickSettingsServoFunctionElevator;
      case 21:
        return loc.quickSettingsServoFunctionRudder;
      case 79:
        return loc.quickSettingsServoFunctionVTailLeft;
      case 80:
        return loc.quickSettingsServoFunctionVTailRight;
      case 77:
        return loc.quickSettingsServoFunctionElevonLeft;
      case 78:
        return loc.quickSettingsServoFunctionElevonRight;
      default:
        return loc.quickSettingsServoFunctionGeneric(function);
    }
  }

  /// ???????????FUNCTION?MIN?MAX?TRIM?
  /// ???????????????????TRIM??????????
  ///
  /// ?????????????????MIN/MAX/TRIM??
  /// 1. ???Throttle?function=70??MIN=1100, MAX=1900, TRIM=MIN?1100?
  /// 2. ???Motor?function 33-36??MIN=1100, MAX=1900, TRIM=1500
  /// 3. ?????Aileron/Elevator/Rudder??function 4/19/21???MIN=1100, MAX=1900, TRIM=1500
  /// 4. ?????TiltMotor?function 75-76??MIN=1000, MAX=2000, TRIM=1500
  Future<int> _setServoChannels(List<ServoChannelConfig> servoChannels) async {
    int servoSuccessCount = 0;

    for (final servo in servoChannels) {
      bool functionSuccess = false;
      try {
        // ??????
        functionSuccess = await widget.setParameterSync(
          'SERVO${servo.servoNumber}_FUNCTION',
          servo.function.toDouble(),
        );

        if (functionSuccess) {
          servoSuccessCount++;
          debugPrint(
              '? [????] SERVO${servo.servoNumber}_FUNCTION = ${servo.function} (${servo.description}) ???');
        } else {
          debugPrint(
              '?? [????] SERVO${servo.servoNumber}_FUNCTION = ${servo.function} ????false???????????????');
        }
        await Future.delayed(const Duration(milliseconds: 100));

        // ??FUNCTION???????????MIN/MAX/TRIM?
        // ??FUNCTION???????????????????
        // ??????????????TRIM?????????
        // ??function=0????????????TRIM?1500??????????1100?
        if (servo.function != 0) {
          // ?????????????????MIN?MAX?TRIM?
          // ??ArduPilot?????Mission Planner???????
          // 1. ???Throttle?function=70??MIN=1100, MAX=1900, TRIM=MIN?1100?
          //    - ?????"Mid point value (same as min for throttle)" (ParameterFactMetaData.xml)
          // 2. ???Motor?function 33-36??MIN=1100, MAX=1900, TRIM=1500
          //    - ?????????????1100-1900????????????????
          // 3. ?????Aileron/Elevator/Rudder??function 4/19/21???MIN=1000, MAX=2000, TRIM=1500
          //    - ??????1000-2000??????1100-1900????????????
          // 4. ?????TiltMotor?function 75-76??MIN=1000, MAX=2000, TRIM=1500
          //    - ????????????????1000-2000??

          double minValue;
          double maxValue;
          double trimValue;

          if (servo.function == 70) {
            // ???Throttle?
            minValue = 1100.0;
            maxValue = 1900.0;
            trimValue = minValue; // TRIM??MIN?1100?
          } else if (servo.function >= 33 && servo.function <= 36) {
            // ???Motor1-4?function 33-36?
            minValue = 1100.0;
            maxValue = 1900.0;
            trimValue = 1500.0; // ??TRIM???????1500
          } else if (servo.function == 75 || servo.function == 76) {
            // ?????TiltMotor?function 75-76?
            minValue = 1000.0;
            maxValue = 2000.0;
            trimValue = 1500.0; // ???????????1500?????
          } else {
            // ?????Aileron/Elevator/Rudder??function 4/19/21??
            // ????????????????1100-1900?
            // ?????????????1000-2000
            minValue = 1100.0;
            maxValue = 1900.0;
            trimValue = 1500.0; // ??TRIM???????1500
          }

          // ??MIN????FUNCTION???????????MIN/MAX/TRIM?
          try {
            final minSuccess = await widget.setParameterSync(
              'SERVO${servo.servoNumber}_MIN',
              minValue,
            );
            if (minSuccess) {
              debugPrint(
                  '? [????] SERVO${servo.servoNumber}_MIN = $minValue ??? (??: ${_getServoFunctionName(servo.function)})');
            } else {
              debugPrint(
                  '?? [????] SERVO${servo.servoNumber}_MIN = $minValue ????false??????????');
            }
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint('? [????] ??SERVO${servo.servoNumber}_MIN??: $e');
          }

          // ??MAX?
          try {
            final maxSuccess = await widget.setParameterSync(
              'SERVO${servo.servoNumber}_MAX',
              maxValue,
            );
            if (maxSuccess) {
              debugPrint(
                  '? [????] SERVO${servo.servoNumber}_MAX = $maxValue ??? (??: ${_getServoFunctionName(servo.function)})');
            } else {
              debugPrint(
                  '?? [????] SERVO${servo.servoNumber}_MAX = $maxValue ????false??????????');
            }
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint('? [????] ??SERVO${servo.servoNumber}_MAX??: $e');
          }

          // ??TRIM??????- ????????????????
          try {
            final trimSuccess = await widget.setParameterSync(
              'SERVO${servo.servoNumber}_TRIM',
              trimValue,
            );
            if (trimSuccess) {
              debugPrint(
                  '? [????] SERVO${servo.servoNumber}_TRIM = $trimValue ??? (??: ${_getServoFunctionName(servo.function)})');
            } else {
              debugPrint(
                  '?? [????] SERVO${servo.servoNumber}_TRIM = $trimValue ????false???????????????');
            }
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint('? [????] ??SERVO${servo.servoNumber}_TRIM??: $e');
          }
        } else {
          // function=0???????????TRIM??1500????????
          try {
            final trimSuccess = await widget.setParameterSync(
              'SERVO${servo.servoNumber}_TRIM',
              1500.0,
            );
            if (trimSuccess) {
              debugPrint(
                  '? [????] SERVO${servo.servoNumber}_TRIM = 1500 ??? (??: None/??????????)');
            } else {
              debugPrint(
                  '?? [????] SERVO${servo.servoNumber}_TRIM = 1500 ????false??????????');
            }
            await Future.delayed(const Duration(milliseconds: 100));
          } catch (e) {
            debugPrint('? [????] ??SERVO${servo.servoNumber}_TRIM??: $e');
          }
        }
      } catch (e) {
        debugPrint('? [????] ??SERVO${servo.servoNumber}???????: $e');
      }
    }

    // ????16???????????????????????????
    // ??SERVO1?SERVO16????????????????????
    // 1. ??SERVO*_FUNCTION = 0????
    // 2. ??SERVO*_TRIM = 1500?????????????????1100?
    final configuredServoNumbers =
        servoChannels.map((s) => s.servoNumber).toSet();
    for (int i = 1; i <= 16; i++) {
      // ????????????????????????????
      if (!configuredServoNumbers.contains(i)) {
        try {
          // 1. ??FUNCTION?0???????????
          final functionSuccess = await widget.setParameterSync(
            'SERVO${i}_FUNCTION',
            0.0,
          );
          if (functionSuccess) {
            debugPrint('? [????] SERVO${i}_FUNCTION = 0 ??? (?????????)');
          } else {
            debugPrint('?? [????] SERVO${i}_FUNCTION = 0 ????false?????0?');
          }
          await Future.delayed(const Duration(milliseconds: 50));

          // 2. ??TRIM?1500??????1100??????
          final trimSuccess = await widget.setParameterSync(
            'SERVO${i}_TRIM',
            1500.0,
          );
          if (trimSuccess) {
            debugPrint('? [????] SERVO${i}_TRIM = 1500 ??? (?????????????)');
          } else {
            debugPrint('?? [????] SERVO${i}_TRIM = 1500 ????false?????1500?');
          }
          await Future.delayed(const Duration(milliseconds: 50));
        } catch (e) {
          // ?????????????????????
          debugPrint('?? [????] ??SERVO${i}?????????????: $e');
        }
      }
    }

    return servoSuccessCount;
  }

  /// ?????????MP?????????
  /// ????FORMAT_VERSION?SYSID_SW_MREV?0??????????????
  /// ?ArduPilot????????0????????????????????
  /// ???Mission Planner ConfigRawParams.cs BUT_reset_params_Click??
  ///
  /// ?????????????????????????????????
  Future<void> _resetParametersBeforeQuickSettings(
      TelemetryProvider provider) async {
    debugPrint('?? [????] ???????????????MP???...');
    final cannotSendRebootCommand =
        AppLocalizations.of(context)!.cannotSendRebootCommand;

    try {
      // 1. ??FORMAT_VERSION?SYSID_SW_MREV?0
      // ??ArduPilot???????????
      // ???????????0????????????????????
      debugPrint('?? [????] ??FORMAT_VERSION = 0????????');
      final formatVersionSuccess =
          await widget.setParameterSync('FORMAT_VERSION', 0.0);
      if (!formatVersionSuccess) {
        debugPrint('?? [????] ??FORMAT_VERSION?????????SYSID_SW_MREV');
      }
      await Future.delayed(const Duration(milliseconds: 200));

      debugPrint('?? [????] ??SYSID_SW_MREV = 0????????');
      final sysidSuccess = await widget.setParameterSync('SYSID_SW_MREV', 0.0);
      if (!sysidSuccess) {
        debugPrint('?? [????] ??SYSID_SW_MREV??????????');
      }

      // ????????
      await Future.delayed(const Duration(milliseconds: 1000));

      // 2. ?????????
      provider.clearParametersAndStopRefresh();
      debugPrint('? [????] ?????????');

      // 3. ??????
      debugPrint('?? [????] ????????...');
      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      final connectionService = provider.connectionService;
      final rebootSuccess = await MavlinkCommandBuilder.sendRebootCommand(
        connectionService,
        targetSystem,
        targetComponent,
      );

      if (rebootSuccess) {
        debugPrint('? [????] ?????????');
        debugPrint('?? [????] ??????????FORMAT_VERSION=0?SYSID_SW_MREV=0');
        debugPrint('?? [????] ??????????????????');
        debugPrint('?? [????] ????????????????');

        // 4. ??????????????
        // ????????5-10??????15????????
        debugPrint('? [????] ???????15??...');
        await Future.delayed(const Duration(seconds: 15));

        // 5. ???????????????????
        int reconnectAttempts = 0;
        const maxReconnectAttempts = 10; // ????10???10??
        while (
            !provider.isConnected && reconnectAttempts < maxReconnectAttempts) {
          debugPrint(
              '? [????] ????????... (${reconnectAttempts + 1}/$maxReconnectAttempts)');
          await Future.delayed(const Duration(seconds: 1));
          reconnectAttempts++;
        }

        if (!provider.isConnected) {
          debugPrint('?? [????] ???????????????????');
          debugPrint('?? [????] ????????????????????');
        } else {
          debugPrint('? [????] ???????');
        }

        // 6. 恢复参数接收回调（clearParametersAndStopRefresh 会置空回调）
        // 否则会出现：收到 PARAM_VALUE 但无法存储 -> “[参数存储] onParameterValueReceived回调未设置”
        debugPrint('?? [????] ????????(恢复参数回调)...');
        provider.resumeParameterRefresh();

        // 7. 刷新参数
        debugPrint('?? [????] ????????...');
        provider.requestParamsForFcUi(FcSettingsScreenId.quickSettings);

        // 8. ???????????????????
        debugPrint('? [????] ???????5??...');
        await Future.delayed(const Duration(seconds: 5));

        debugPrint('? [????] ????????');
        debugPrint('?? [????] ?????????????????????');
      } else {
        debugPrint('? [????] ??????????');
        throw Exception(cannotSendRebootCommand);
      }
    } catch (e) {
      debugPrint('? [????] ??????: $e');
      debugPrint('?? [????] ??????????????????');
      // ????????????????
      // ?????????????????????
    }
  }

  /// ??QuadPlane PreArm????
  /// ?????ArduPilot PreArm???????????????????
  Future<int> _setQuadPlanePreArmRequiredParameters() async {
    int successCount = 0;

    // PreArm?????????
    // ?????ArduPilot?????Q_M_SPIN_ARM????Q_M_SPIN_MIN
    // Q_M_SPIN_ARM?????????????0.1 (10%)
    // Q_M_SPIN_MIN?????????????0.15 (15%)
    // MIN???ARM?0.03?????0.05??????????
    final preArmParams = {
      'Q_ASSIST_SPEED': 10.0, // 单位m/s，建议设为“最低飞行空速 - 3m/s”
      'Q_M_SPIN_ARM': 0.10, // ??????????10%?????Q_M_SPIN_MIN
      'Q_M_SPIN_MIN': 0.15, // ??????????15%?????Q_M_SPIN_ARM?0.1 + 0.05?????
    };

    // ???Q_M_SPIN_ARM????Q_M_SPIN_MIN???????
    for (final entry in preArmParams.entries) {
      try {
        final success = await widget.setParameterSync(entry.key, entry.value);
        if (success) {
          successCount++;
          debugPrint('? [PreArm????] ${entry.key} = ${entry.value} ???');
          // ???????????????
          await Future.delayed(const Duration(milliseconds: 200));
        } else {
          debugPrint('? [PreArm????] ??${entry.key}??');
        }
      } catch (e) {
        debugPrint('? [PreArm????] ??${entry.key}??: $e');
      }
    }

    // ?????????????????
    await Future.delayed(const Duration(milliseconds: 300));
    debugPrint('? [PreArm????] ??????????${successCount}?');

    return successCount;
  }

  /// ??????????
  String _generatePresetSummary(
      BuildContext context, Map<String, int> presetResults,
      {int? servoCount, int? preArmCount}) {
    final localizations = AppLocalizations.of(context)!;
    final summary = StringBuffer();
    if (servoCount != null) {
      summary.writeln(localizations.servoChannelsSetCount(servoCount));
    }
    if (preArmCount != null) {
      summary.writeln(localizations.preArmParametersSet(preArmCount));
    }
    if (presetResults['flightMode']! > 0) {
      summary.writeln(
          localizations.flightModePresetSet(presetResults['flightMode']!));
    }
    if (presetResults['failsafe']! > 0) {
      summary
          .writeln(localizations.failsafePresetSet(presetResults['failsafe']!));
    }
    if (presetResults['pid']! > 0) {
      summary.writeln(localizations.pidPresetSet(presetResults['pid']!));
    }
    if (presetResults['arming']! > 0) {
      summary.writeln(localizations.armingPresetSet(presetResults['arming']!));
    }
    if (presetResults['navigation']! > 0) {
      summary.writeln(
          localizations.navigationPresetSet(presetResults['navigation']!));
    }
    return summary.toString();
  }

  /// ????????????????????PID?????????
  /// ???????????????
  Future<Map<String, int>> _applyPresetParameters(
    FrameType frameType,
    WingspanCategory wingspan,
  ) async {
    final results = <String, int>{
      'flightMode': 0,
      'failsafe': 0,
      'pid': 0,
      'arming': 0,
      'navigation': 0,
    };

    if (_selectedFcModel == null) {
      debugPrint('?? [????] ????????????????');
      return results;
    }

    // ????
    final config = FrameParameterPreset.getConfig(
      fcModel: _selectedFcModel!,
      frameType: frameType,
    );

    if (config == null) {
      debugPrint('?? [????] ???????????????');
      return results;
    }

    // 参数存在性过滤：不同固件版本/裁剪可能缺少部分参数，缺失则跳过（不算失败）
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final existingParamNames =
        provider.parameters.keys.map((e) => e.toString()).toSet();
    bool hasParam(String name) => existingParamNames.contains(name);

    debugPrint(
        '?? [????] ??????????: $frameType, ????: ${_selectedFcModel!.name}');
    debugPrint(
        '?? [????] flightModeParameters???null: ${config.flightModeParameters == null}');
    if (config.flightModeParameters != null) {
      debugPrint(
          '?? [????] flightModeParameters?????: ${config.flightModeParameters!.keys.join(", ")}');
      debugPrint('?? [????] ????: $wingspan');
      debugPrint(
          '?? [????] ?????????: ${config.flightModeParameters![wingspan]?.length ?? 0}');
    }

    // 1. ????????
    if (config.flightModeParameters != null) {
      final flightModeParams = config.flightModeParameters![wingspan] ?? {};
      debugPrint('?? [??????] ????: $frameType, ??: $wingspan');
      debugPrint('?? [??????] ????: ${flightModeParams.length}');
      if (flightModeParams.isEmpty) {
        debugPrint('?? [??????] ????????????');
      } else {
        debugPrint('?? [??????] ????: ${flightModeParams.keys.join(", ")}');
      }
      int successCount = 0;
      int failCount = 0;
      for (final entry in flightModeParams.entries) {
        if (!hasParam(entry.key)) {
          debugPrint('?? [??????] ????${entry.key} (?????????)');
          continue;
        }
        try {
          debugPrint('?? [??????] ???? ${entry.key} = ${entry.value}');
          final success = await widget.setParameterSync(entry.key, entry.value);
          if (success) {
            successCount++;
            debugPrint('? [??????] ${entry.key} = ${entry.value} ???');
            await Future.delayed(const Duration(milliseconds: 100));
          } else {
            failCount++;
            debugPrint(
                '? [??????] ${entry.key} = ${entry.value} ?????setParameterSync??false?');
          }
        } catch (e) {
          failCount++;
          debugPrint('? [??????] ??${entry.key}??: $e');
        }
      }
      results['flightMode'] = successCount;
      debugPrint(
          '?? [??????] ??: $successCount, ??: $failCount, ??: ${flightModeParams.length}');
    } else {
      debugPrint('?? [??????] ???config.flightModeParameters ? null?');
    }

    // 2. 失控保护预设（不含电源/电池相关参数）
    if (config.failsafeParameters != null) {
      final failsafeParams = config.failsafeParameters![wingspan] ?? {};
      int successCount = 0;
      for (final entry in failsafeParams.entries) {
        if (!hasParam(entry.key)) {
          debugPrint('?? [??????] ????${entry.key} (?????????)');
          continue;
        }
        try {
          final success = await widget.setParameterSync(entry.key, entry.value);
          if (success) {
            successCount++;
            debugPrint('? [??????] ${entry.key} = ${entry.value} ???');
            await Future.delayed(const Duration(milliseconds: 100));
          }
        } catch (e) {
          debugPrint('? [??????] ??${entry.key}??: $e');
        }
      }
      results['failsafe'] = successCount;
    }

    // 4. ??PID????
    if (config.pidParameters != null) {
      final pidParams = config.pidParameters![wingspan] ?? {};
      int successCount = 0;
      for (final entry in pidParams.entries) {
        if (!hasParam(entry.key)) {
          debugPrint('?? [PID??] ????${entry.key} (?????????)');
          continue;
        }
        try {
          final success = await widget.setParameterSync(entry.key, entry.value);
          if (success) {
            successCount++;
            debugPrint('? [PID??] ${entry.key} = ${entry.value} ???');
            await Future.delayed(const Duration(milliseconds: 100));
          }
        } catch (e) {
          debugPrint('? [PID??] ??${entry.key}??: $e');
        }
      }
      results['pid'] = successCount;
    }

    // 5. ??????????
    if (config.armingParameters != null) {
      final armingParams = config.armingParameters![wingspan] ?? {};
      int successCount = 0;
      for (final entry in armingParams.entries) {
        if (!hasParam(entry.key)) {
          debugPrint('?? [??????] ????${entry.key} (?????????)');
          continue;
        }
        try {
          final success = await widget.setParameterSync(entry.key, entry.value);
          if (success) {
            successCount++;
            debugPrint('? [??????] ${entry.key} = ${entry.value} ???');
            await Future.delayed(const Duration(milliseconds: 100));
          }
        } catch (e) {
          debugPrint('? [??????] ??${entry.key}??: $e');
        }
      }
      results['arming'] = successCount;
    }

    // 6. ????????
    if (config.navigationParameters != null) {
      final navParams = config.navigationParameters![wingspan] ?? {};
      int successCount = 0;
      for (final entry in navParams.entries) {
        if (!hasParam(entry.key)) {
          debugPrint('?? [????] ????${entry.key} (?????????)');
          continue;
        }
        try {
          final success = await widget.setParameterSync(entry.key, entry.value);
          if (success) {
            successCount++;
            debugPrint('? [????] ${entry.key} = ${entry.value} ???');
            await Future.delayed(const Duration(milliseconds: 100));
          }
        } catch (e) {
          debugPrint('? [????] ??${entry.key}??: $e');
        }
      }
      results['navigation'] = successCount;
    }

    // 7. ?????????AHRS_EKF_TYPE??????????
    try {
      if (hasParam('AHRS_EKF_TYPE')) {
        final success = await widget.setParameterSync('AHRS_EKF_TYPE', 3.0);
        if (success) {
          debugPrint('? [??????] AHRS_EKF_TYPE = 3.0 ???');
        }
      } else {
        debugPrint('?? [??????] ????AHRS_EKF_TYPE (?????????)');
      }
    } catch (e) {
      debugPrint('? [??????] ??AHRS_EKF_TYPE??: $e');
    }

    // 8. ??????????QuadPlane????Y3???4+1????
    final isQuadPlane = frameType == FrameType.y3VtolTail ||
        frameType == FrameType.y3VtolVTail ||
        frameType == FrameType.fourPlusOneVtol ||
        frameType == FrameType.fourPlusTwoTilt ||
        frameType == FrameType.twoAxisTilt;

    if (isQuadPlane && config.vtolParameters != null) {
      final vtolParams = config.vtolParameters![wingspan] ?? {};
      int successCount = 0;
      for (final entry in vtolParams.entries) {
        if (!hasParam(entry.key)) {
          debugPrint('?? [??????] ????${entry.key} (?????????)');
          continue;
        }
        try {
          final success = await widget.setParameterSync(entry.key, entry.value);
          if (success) {
            successCount++;
            debugPrint('? [??????] ${entry.key} = ${entry.value} ???');
            await Future.delayed(const Duration(milliseconds: 100));
          }
        } catch (e) {
          debugPrint('? [??????] ??${entry.key}??: $e');
        }
      }
      // ???vtolParameters??????????????????
      debugPrint('? [??????] ???${successCount}?????');
    }

    // 9. ??????????
    debugPrint('? [????] ??????????...');
    await Future.delayed(const Duration(milliseconds: 500));
    debugPrint('? [????] ??????????');

    return results;
  }

  /// ??Q_ENABLE???????????????????????
  Future<void> _setQEnableAndReboot(TelemetryProvider provider,
      double qEnableValue, String frameTypeName) async {
    final screenContext = context;
    final connectionService = ConnectionService();
    if (!connectionService.isConnected) {
      if (screenContext.mounted) {
        final localizations = AppLocalizations.of(screenContext)!;
        CustomAlert.showError(
            screenContext, localizations.notConnectedCannotReboot);
      }
      return;
    }

    // ????????
    final wasConnected = connectionService.isConnected;

    // ??????
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    final rebootResult = await MavlinkCommandBuilder.sendRebootCommand(
      connectionService,
      targetSystem,
      targetComponent,
    );

    if (!rebootResult) {
      if (screenContext.mounted) {
        final localizations = AppLocalizations.of(screenContext)!;
        CustomAlert.showError(screenContext, localizations.rebootCommandFailed);
      }
      return;
    }

    if (screenContext.mounted) {
      CustomAlert.showWarning(
          screenContext, 'Q_ENABLE????${qEnableValue.toInt()}???????...',
          duration: const Duration(seconds: 2));
    }

    // ?????????????
    _waitForRebootComplete(provider, wasConnected, frameTypeName);
  }

  /// 等待飞控重启完成，重连后刷新参数；若提供 onReconnected 则在重连后执行
  /// 返回 Future，在重连完成并执行 clearArmedStateForParamImport 后完成，供参数导入流程延后释放 suppress
  Future<void> _waitForRebootComplete(
    TelemetryProvider provider,
    bool wasConnected,
    String frameTypeName, {
    Future<void> Function()? onReconnected,
    ({double? original, double? intended})? armingRudderToRestore,
  }) async {
    if (_isWaitingForReboot) {
      debugPrint('⏳ [快速设置] 已在等待重启中，忽略重复调用');
      return;
    }

    _isWaitingForReboot = true;
    final connectionService = ConnectionService();

    // 统一等待飞控重启完成：重连任务（Windows USB 主动关旧串口）+ 重启后的新 HEARTBEAT。
    // 不能只看 isConnected：重启期间链路句柄可能仍“已连接”，会提前触发 onReconnected。
    final ready = await provider.waitForFcRebootAndReady(
      reconnectTimeout: const Duration(seconds: 45),
      heartbeatTimeout: const Duration(seconds: 15),
      postHeartbeatDelay: const Duration(seconds: 5),
      onFirstHeartbeat: () {
        if (connectionService.isConnected) {
          final h = provider.resolveMavlinkAutopilotCommandTarget();
          MavlinkCommandBuilder.sendForceDisarmCommand(
              connectionService, h.$1, h.$2);
        }
      },
    );
    _isWaitingForReboot = false;
    if (!ready) {
      debugPrint('⏳ [快速设置] 等待重启完成失败/超时');
      if (mounted) {
        CustomAlert.showWarning(
            context, AppText.ui('自动重连未成功，请手动重新连接飞控（在连接设置中操作），连接成功后刷新参数。'),
            duration: const Duration(seconds: 5));
      }
      return;
    }
    if (!connectionService.isConnected || !provider.isConnected) return;

    debugPrint('✅ [快速设置] 飞控已重连，执行后续回调...');
    provider.clearArmedStateForParamImport();
    provider.requestParamsForFcUi(FcSettingsScreenId.quickSettings);
    if (onReconnected != null) {
      try {
        await onReconnected();
      } catch (e, st) {
        debugPrint('❌ [快速设置] onReconnected 异常: $e\n$st');
      }
    } else {
      final restoreVal =
          armingRudderToRestore?.intended ?? armingRudderToRestore?.original;
      if (restoreVal != null && connectionService.isConnected) {
        final fcR = provider.resolveMavlinkAutopilotCommandTarget();
        await ParamImportArmingHelper.restoreArmingRudderAfterImport(
            connectionService, fcR.$1, fcR.$2, restoreVal);
      }
      if (mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showSuccess(
            context, localizations.fcRebootCompleteReloadParams(frameTypeName),
            duration: const Duration(seconds: 5));
      }
    }
  }

  /// ???????????
  CopterSizeCategory? _inferCopterSize(Map<String, dynamic> parameters) {
    // ??????????
    // ANGLE_MAX / ATC_ANGLE_MAX：4.5–4.6 为百分度，4.7+ 为 ATC_ANGLE_MAX（度）
    final angleMax = parameters['ANGLE_MAX']?.toDouble() ??
        parameters['ATC_ANGLE_MAX']?.toDouble();
    final yawRateP = parameters['ATC_RAT_YAW_P']?.toDouble();
    final pilotSpeedUp = parameters['PILOT_SPEED_UP']?.toDouble();

    // ANGLE_MAX 飞控单位为 度×100（4500=45°）；旧版误写为 45/40/35 时也兼容
    if (angleMax != null) {
      if (parameters.containsKey('ATC_ANGLE_MAX') ||
          (angleMax >= 10.0 &&
              angleMax <= 80.0 &&
              !parameters.containsKey('ANGLE_MAX'))) {
        // 4.7+ ATC_ANGLE_MAX（度）
        if (angleMax >= 44.0) {
          return CopterSizeCategory.small;
        } else if (angleMax <= 36.0) {
          return CopterSizeCategory.large;
        } else {
          return CopterSizeCategory.medium;
        }
      }
      if (angleMax >= 100.0) {
        if (angleMax >= 4400.0) {
          return CopterSizeCategory.small;
        } else if (angleMax <= 3600.0) {
          return CopterSizeCategory.large;
        } else {
          return CopterSizeCategory.medium;
        }
      } else {
        if (angleMax >= 44.0) {
          return CopterSizeCategory.small;
        } else if (angleMax <= 36.0) {
          return CopterSizeCategory.large;
        } else {
          return CopterSizeCategory.medium;
        }
      }
    }

    // 按 ATC_RAT_YAW_P 推断（small=0.2, medium=0.18, large=0.15）
    if (yawRateP != null) {
      if (yawRateP >= 0.19) {
        return CopterSizeCategory.small;
      } else if (yawRateP <= 0.155) {
        return CopterSizeCategory.large;
      } else {
        return CopterSizeCategory.medium;
      }
    }

    // ??PILOT_SPEED_UP?????300cm/s???250cm/s???200cm/s?
    if (pilotSpeedUp != null) {
      if (pilotSpeedUp >= 280.0) {
        return CopterSizeCategory.small;
      } else if (pilotSpeedUp <= 220.0) {
        return CopterSizeCategory.large;
      } else {
        return CopterSizeCategory.medium;
      }
    }

    // ??????
    return CopterSizeCategory.medium;
  }

  /// ???????????
  void _showCopterPresetDialog(
    BuildContext context,
    CopterFrameType frameType,
    CopterSizeCategory size,
    Map<String, dynamic> parameters,
  ) {
    if (_selectedFcModel == null) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(
        context,
        localizations.pleaseSelectFlightControllerModel,
        duration: const Duration(seconds: 2),
      );
      return;
    }

    final config = CopterFrameParameterPreset.getConfig(
      fcModel: _selectedFcModel!,
      frameType: frameType,
    );

    if (config == null) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(
        context,
        localizations.cannotGetPresetConfig,
        duration: const Duration(seconds: 2),
      );
      return;
    }

    // ???????????????????????
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(
          '${frameType.name} - ${size.label}????',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(
                    localizations.willApplyPresetParameters,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 14,
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              ..._buildPresetParameterList(context, config, size),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.cancel);
              },
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _applyCopterPresetParameters(config, size);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AgcStatus.info,
              foregroundColor: Colors.white,
            ),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.apply);
              },
            ),
          ),
        ],
      ),
    );
  }

  /// ??????????
  List<Widget> _buildPresetParameterList(
    BuildContext context,
    CopterFrameParameterConfig config,
    CopterSizeCategory size,
  ) {
    final localizations = AppLocalizations.of(context)!;
    final widgets = <Widget>[];

    // ???????
    final categories = [
      {'name': localizations.baseParameters, 'params': config.baseParameters},
      {
        'name': localizations.motorParameters,
        'params': config.motorParameters?[size]
      },
      {
        'name': localizations.pidParameters,
        'params': config.pidParameters?[size]
      },
      {
        'name': localizations.filterParameters,
        'params': config.filterParameters?[size]
      },
      {
        'name': localizations.safetyParameters,
        'params': config.safetyParameters?[size]
      },
      {
        'name': localizations.navigationParameters,
        'params': config.navigationParameters?[size]
      },
      {
        'name': localizations.armingParameters,
        'params': config.armingParameters?[size]
      },
    ];

    for (final category in categories) {
      final params = category['params'] as Map<String, dynamic>?;
      if (params == null || params.isEmpty) continue;

      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                category['name'] as String,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              ...params.entries.map((entry) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          entry.key,
                          style: TextStyle(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            fontSize: AgcType.bodySmall,
                          ),
                        ),
                      ),
                      Text(
                        entry.value.toString(),
                        style: const TextStyle(
                          color: AgcStatus.info,
                          fontSize: AgcType.bodySmall,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ],
          ),
        ),
      );
    }

    return widgets;
  }

  /// ????????
  Future<void> _applyCopterPresetParameters(
    CopterFrameParameterConfig config,
    CopterSizeCategory size,
  ) async {
    final screenContext = context;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final allParams = config.getAllParameters(
      size,
      firmwareVersion: provider.telemetryData.firmwareVersion,
      fcParameters: provider.parameters,
    );

    int successCount = 0;
    int failCount = 0;

    for (final entry in allParams.entries) {
      try {
        final success = await widget.setParameterSync(entry.key, entry.value);
        if (success) {
          successCount++;
          _savingParameters[entry.key] = DateTime.now();
        } else {
          failCount++;
        }
      } catch (e) {
        debugPrint('? [??????] ??${entry.key}??: $e');
        failCount++;
      }
    }

    if (screenContext.mounted) {
      if (failCount == 0) {
        final localizations = AppLocalizations.of(screenContext)!;
        CustomAlert.showSuccess(
          screenContext,
          localizations.presetParametersAppliedSuccessfully(successCount),
          duration: const Duration(seconds: 2),
        );
      } else {
        final localizations = AppLocalizations.of(screenContext)!;
        CustomAlert.showWarning(
          screenContext,
          localizations.presetParametersPartiallyApplied(
              successCount, failCount),
          duration: const Duration(seconds: 3),
        );
      }
    }
  }
}

/// 延迟到 TabBarView 实际挂载页面时才创建重内容。
class _LazyQuickSettingsTab extends StatelessWidget {
  const _LazyQuickSettingsTab({
    super.key,
    required this.builder,
  });

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => builder(context);
}

/// ???????Widget?????????????
class _LaunchInputFieldWidget extends StatefulWidget {
  final String label;
  final String hint;
  final double currentValue;
  final TextEditingController controller;
  final FocusNode focusNode;
  final Future<void> Function(String) onSave;

  const _LaunchInputFieldWidget({
    required this.label,
    required this.hint,
    required this.currentValue,
    required this.controller,
    required this.focusNode,
    required this.onSave,
  });

  @override
  State<_LaunchInputFieldWidget> createState() =>
      _LaunchInputFieldWidgetState();
}

class _LaunchInputFieldWidgetState extends State<_LaunchInputFieldWidget> {
  double _lastValue = 0.0;
  bool _isUserEditing = false; // 标记用户是否正在编辑

  @override
  void initState() {
    super.initState();
    _lastValue = widget.currentValue;
    widget.controller.text = widget.currentValue.toStringAsFixed(2);
    widget.focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(_LaunchInputFieldWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!mounted) return;
    // 只有在输入框未聚焦且用户没有正在编辑时才更新
    if (!widget.focusNode.hasFocus &&
        !_isUserEditing &&
        widget.currentValue != oldWidget.currentValue) {
      _lastValue = widget.currentValue;
      final newValueStr = widget.currentValue.toStringAsFixed(2);
      if (widget.controller.text != newValueStr) {
        widget.controller.text = newValueStr;
      }
    }
  }

  void _onFocusChange() {
    if (!mounted) return;
    if (!widget.focusNode.hasFocus) {
      // 失去焦点时，先保存用户输入的值
      final userInputValue = double.tryParse(widget.controller.text);
      if (userInputValue != null) {
        _lastValue = userInputValue;
      }

      // 只有在用户没有正在编辑时，才检查是否需要更新
      // 如果用户正在编辑，onEditingComplete会处理保存和重置标志
      if (!_isUserEditing) {
        // 检查是否需要更新（只有当provider的值与用户输入的值不同时才更新）
        final newDisplayValue = widget.currentValue;
        if ((newDisplayValue - _lastValue).abs() > 0.0001) {
          _lastValue = newDisplayValue;
          final newValueStr = newDisplayValue.toStringAsFixed(2);
          if (widget.controller.text != newValueStr) {
            widget.controller.text = newValueStr;
          }
        }
      }
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.outlineVariant,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.label,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: widget.controller,
            focusNode: widget.focusNode,
            style: TextStyle(color: glass.onSurface),
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: TextStyle(color: glass.onSurfaceVariant),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                    color: glass.outlineVariant.withValues(alpha: 0.3)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                    color: glass.outlineVariant.withValues(alpha: 0.3)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(color: AgcStatus.info, width: 2),
              ),
              filled: true,
              fillColor: glass.surfaceContainerHighest,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (value) {
              // 用户输入时，标记为正在编辑
              _isUserEditing = true;
            },
            onSubmitted: (value) async {
              if (!mounted) return;
              _isUserEditing = true; // 标记为正在编辑
              try {
                await widget.onSave(value);
                if (context.mounted) {
                  final parsedValue = double.tryParse(value);
                  if (parsedValue != null) {
                    _lastValue = parsedValue;
                  }
                  // 保存完成后重置编辑标志
                  _isUserEditing = false;
                }
              } catch (e) {
                debugPrint('❌ [快速设置] 保存参数失败: $e');
                if (context.mounted) {
                  _isUserEditing = false;
                }
              }
            },
            onEditingComplete: () async {
              if (!mounted) return;
              _isUserEditing = true; // 标记为正在编辑
              try {
                final value = widget.controller.text;
                await widget.onSave(value);
                if (context.mounted) {
                  final parsedValue = double.tryParse(value);
                  if (parsedValue != null) {
                    _lastValue = parsedValue;
                  }
                  // 保存完成后重置编辑标志
                  _isUserEditing = false;
                }
              } catch (e) {
                debugPrint('❌ [快速设置] 保存参数失败: $e');
                if (context.mounted) {
                  _isUserEditing = false;
                }
              }
            },
          ),
        ],
      ),
    );
  }
}

/// Parameter configuration详情对话框（点击列表项后展示，内部自管加载 param 内容，用户确认后再导入）
class _ParamConfigDetailDialog extends StatefulWidget {
  final ParamConfigInfo info;
  final Uint8List? imageBytes;
  final ParamConfigUploadService service;

  const _ParamConfigDetailDialog(
      {required this.info, this.imageBytes, required this.service});

  @override
  State<_ParamConfigDetailDialog> createState() =>
      _ParamConfigDetailDialogState();
}

class _ParamConfigDetailDialogState extends State<_ParamConfigDetailDialog> {
  bool _loading = true;
  String? _paramContent;
  String? _error;
  bool _showAllParams = false;

  /// 当前选中的分类名，null 表示主视图（分类卡片），非 null 表示该分类下的参数列表
  String? _selectedCategory;

  @override
  void initState() {
    super.initState();
    _loadContent();
  }

  Future<void> _loadContent() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final content = await widget.service
          .downloadParamContent(widget.info.fullPath, widget.info.baseName);
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      final failMsg = l10n?.paramConfigDownloadFailed ?? 'Download failed';
      setState(() {
        if (content != null && content.isNotEmpty) {
          _paramContent = content;
          _loading = false;
          _error = null;
        } else {
          _error = failMsg;
          _loading = false;
        }
      });
    } catch (e) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      setState(() {
        // 401/403 是「未登录」，给明确指引，别让用户以为网络坏了。
        _error = e is ParamConfigListException
            ? e.message
            : (l10n?.paramConfigDownloadFailed ?? 'Download failed');
        _loading = false;
      });
    }
  }

  /// 解析 .param 内容为 (name, value) 列表，用于全部参数展示
  static List<MapEntry<String, String>> _parseParamLines(String? content) {
    if (content == null || content.isEmpty) return [];
    final list = <MapEntry<String, String>>[];
    for (final line in content.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final comma = trimmed.indexOf(',');
      if (comma <= 0) continue;
      final name = trimmed.substring(0, comma).trim();
      final value = trimmed.substring(comma + 1).trim();
      if (name.isNotEmpty) list.add(MapEntry(name, value));
    }
    return list;
  }

  /// 按分类分组参数（分类名 -> 该分类下的 name,value 列表）
  static Map<String, List<MapEntry<String, String>>> _groupParamsByCategory(
      List<MapEntry<String, String>> paramList) {
    final map = <String, List<MapEntry<String, String>>>{};
    for (final e in paramList) {
      final cat = ParamConfigUploadService.paramNameToCategory(e.key);
      map.putIfAbsent(cat, () => []).add(e);
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dialogBg = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF5F5F5);

    if (_loading) {
      return Dialog(
        insetPadding: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: dialogBg,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  localizations.paramConfigDetail,
                  style: TextStyle(color: glass.onSurface, fontSize: 16),
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: glass.onSurface),
                    ),
                    const SizedBox(width: 16),
                    Flexible(
                      child: Text(
                        localizations.paramConfigLoadingParams,
                        style: TextStyle(
                            color: glass.onSurfaceVariant, fontSize: 14),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.pop(context, null),
                    child: Text(localizations.cancel,
                        style: TextStyle(color: glass.onSurface)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_error != null) {
      return Dialog(
        insetPadding: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: dialogBg,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  localizations.paramConfigDetail,
                  style: TextStyle(color: glass.onSurface, fontSize: 16),
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: SingleChildScrollView(
                    child: Text(
                      _error!,
                      style: TextStyle(
                          color: glass.onSurfaceVariant, fontSize: 14),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, null),
                      child: Text(localizations.cancel,
                          style: TextStyle(color: glass.onSurface)),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () => _loadContent(),
                      child: Text(localizations.retry),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    final paramList = _parseParamLines(_paramContent);
    final paramsByCategory = _groupParamsByCategory(paramList);

    return Dialog(
      insetPadding: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      backgroundColor: dialogBg,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 36,
                child: _selectedCategory != null
                    ? Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.arrow_back),
                            onPressed: () =>
                                setState(() => _selectedCategory = null),
                            style: IconButton.styleFrom(
                                foregroundColor: glass.onSurface),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                paramConfigCategoryLabel(
                                    localizations, _selectedCategory!),
                                style: TextStyle(
                                    color: glass.onSurface,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          localizations.paramConfigDetail,
                          style: TextStyle(
                              color: glass.onSurface,
                              fontSize: 16,
                              fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _selectedCategory != null
                    ? _buildCategoryParamList(
                        _selectedCategory!, paramsByCategory, glass)
                    : CustomScrollView(
                        slivers: [
                          if (widget.imageBytes != null) ...[
                            SliverToBoxAdapter(
                              child: Center(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                                  child: Image.memory(widget.imageBytes!,
                                      height: 160, fit: BoxFit.contain),
                                ),
                              ),
                            ),
                            const SliverToBoxAdapter(
                                child: SizedBox(height: 12)),
                          ],
                          SliverToBoxAdapter(
                              child: _buildDetailRow(
                                  localizations.paramConfigUploader,
                                  widget.info.uploader,
                                  glass)),
                          SliverToBoxAdapter(
                              child: _buildDetailRow(
                                  localizations.paramConfigAircraftModel,
                                  widget.info.aircraftModel,
                                  glass)),
                          SliverToBoxAdapter(
                              child: _buildDetailRow(
                                  localizations.paramConfigWingspan,
                                  widget.info.wingspan,
                                  glass)),
                          if (widget.info.flightControllerModel.isNotEmpty)
                            SliverToBoxAdapter(
                                child: _buildDetailRow(
                                    localizations
                                        .paramConfigFlightControllerModel,
                                    widget.info.flightControllerModel,
                                    glass)),
                          if (widget.info.firmwareVersion.isNotEmpty)
                            SliverToBoxAdapter(
                                child: _buildDetailRow(
                                    localizations.paramConfigVersion,
                                    widget.info.firmwareVersion,
                                    glass)),
                          if (widget.info.frameType.isNotEmpty)
                            SliverToBoxAdapter(
                                child: _buildDetailRow(
                                    localizations.paramConfigFrameSubtype,
                                    widget.info.frameType,
                                    glass)),
                          if (widget.info.uploadTime.isNotEmpty)
                            SliverToBoxAdapter(
                                child: _buildDetailRow(
                                    localizations.paramConfigUploadTime,
                                    _formatUploadTime(widget.info.uploadTime),
                                    glass)),
                          if (widget.info.paramCount > 0)
                            SliverToBoxAdapter(
                                child: _buildDetailRow(
                                    localizations.paramConfigParamCount,
                                    '${widget.info.paramCount}',
                                    glass)),
                          if (widget.info.paramCategoryCounts.isNotEmpty) ...[
                            const SliverToBoxAdapter(
                                child: SizedBox(height: 8)),
                            SliverToBoxAdapter(
                              child: Text(
                                  localizations.paramConfigParamCategory,
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: glass.onSurfaceVariant)),
                            ),
                            const SliverToBoxAdapter(
                                child: SizedBox(height: 8)),
                            SliverPadding(
                              padding: const EdgeInsets.only(bottom: 12),
                              sliver: SliverGrid(
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  childAspectRatio: 2.8,
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 8,
                                ),
                                delegate: SliverChildBuilderDelegate(
                                  (ctx, i) {
                                    final entries = widget
                                        .info.paramCategoryCounts.entries
                                        .where((e) => e.value > 0)
                                        .toList();
                                    if (i >= entries.length) return null;
                                    final e = entries[i];
                                    final icon = _paramCategoryIcon(e.key);
                                    return InkWell(
                                      onTap: () => setState(
                                          () => _selectedCategory = e.key),
                                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                                      child: Card(
                                        margin: EdgeInsets.zero,
                                        elevation: 0,
                                        color: isDark
                                            ? const Color(0xFF3A3A3C)
                                            : const Color(0xFFEEEEEE),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 8),
                                          child: Row(
                                            children: [
                                              Icon(icon,
                                                  size: 20,
                                                  color: glass.onSurface),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Column(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                        paramConfigCategoryLabel(
                                                            localizations,
                                                            e.key),
                                                        style: TextStyle(
                                                            fontSize: AgcType.bodySmall,
                                                            color: glass
                                                                .onSurface),
                                                        overflow: TextOverflow
                                                            .ellipsis),
                                                    Text('${e.value}',
                                                        style: TextStyle(
                                                            fontSize: 14,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: glass
                                                                .onSurface)),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                  childCount: widget
                                      .info.paramCategoryCounts.entries
                                      .where((e) => e.value > 0)
                                      .length,
                                ),
                              ),
                            ),
                          ],
                          if (widget.info.description.isNotEmpty) ...[
                            const SliverToBoxAdapter(
                                child: SizedBox(height: 8)),
                            SliverToBoxAdapter(
                              child: Text(localizations.paramConfigDescription,
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: glass.onSurfaceVariant)),
                            ),
                            const SliverToBoxAdapter(
                                child: SizedBox(height: 4)),
                            SliverToBoxAdapter(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      widget.info.description,
                                      style: TextStyle(
                                          fontSize: 14, color: glass.onSurface),
                                      softWrap: true,
                                      maxLines: null,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (paramList.isNotEmpty) ...[
                            if (_showAllParams) ...[
                              const SliverToBoxAdapter(
                                  child: SizedBox(height: 12)),
                              SliverToBoxAdapter(
                                child: Text(localizations.paramConfigAllParams,
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: glass.onSurfaceVariant)),
                              ),
                              const SliverToBoxAdapter(
                                  child: SizedBox(height: 6)),
                              SliverList(
                                delegate: SliverChildBuilderDelegate(
                                  (ctx, i) {
                                    final e = paramList[i];
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 2),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Text(e.key,
                                                style: TextStyle(
                                                    fontSize: AgcType.bodySmall,
                                                    color: glass.onSurface),
                                                overflow:
                                                    TextOverflow.ellipsis),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(e.value,
                                              style: TextStyle(
                                                  fontSize: AgcType.bodySmall,
                                                  color: Colors.blue.shade700)),
                                        ],
                                      ),
                                    );
                                  },
                                  childCount: paramList.length,
                                ),
                              ),
                            ] else ...[
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: SizedBox(
                                    width: double.infinity,
                                    child: FilledButton.icon(
                                      onPressed: () =>
                                          setState(() => _showAllParams = true),
                                      icon: const Icon(Icons.list, size: 18),
                                      label: Text(localizations
                                          .paramConfigViewAllParams),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: 12),
              _buildParamApplyHardwareWiringHint(
                context,
                textColor: glass.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 40,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => Navigator.pop(context, null),
                      child: Text(localizations.cancel),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () =>
                          Navigator.pop(context, (widget.info, _paramContent)),
                      child: Text(localizations.paramConfigConfirmImport),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryParamList(
      String category,
      Map<String, List<MapEntry<String, String>>> paramsByCategory,
      ColorScheme glass) {
    final list = paramsByCategory[category] ?? [];
    return ListView.builder(
      itemCount: list.length,
      itemBuilder: (ctx, i) {
        final e = list[i];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(e.key,
                    style: TextStyle(fontSize: 13, color: glass.onSurface),
                    overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 12),
              Text(e.value,
                  style: TextStyle(fontSize: 13, color: Colors.blue.shade700)),
            ],
          ),
        );
      },
    );
  }

  static IconData _paramCategoryIcon(String category) {
    switch (category) {
      case '舵机参数':
        return Icons.tune;
      case '串口配置':
        return Icons.settings_ethernet;
      case '导航参数':
        return Icons.navigation;
      case '电池管理':
        return Icons.battery_charging_full;
      case '遥控器':
        return Icons.radio;
      default:
        return Icons.more_horiz;
    }
  }

  Widget _buildDetailRow(String label, String value, ColorScheme glass) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 90,
              child: Text('$label:',
                  style:
                      TextStyle(fontSize: 13, color: glass.onSurfaceVariant))),
          Expanded(
              child: Text(value,
                  style: TextStyle(fontSize: 14, color: glass.onSurface))),
        ],
      ),
    );
  }

  String _formatUploadTime(String iso) {
    try {
      final dt = DateTime.parse(iso);
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return iso.length > 19 ? iso.substring(0, 19) : iso;
    }
  }
}

/// 分类名 → 预设机架图 asset 路径（下载网络配置第一屏用）
String? _categoryNameToFrameImagePath(String name) {
  // 处理名称，去除前后空格
  final trimmedName = name.trim();
  const map = {
    // 固定翼机架
    '单发平尾': 'assets/images/frames/单发平尾.png',
    '单发V尾': 'assets/images/frames/单发V尾.png',
    '单发飞翼': 'assets/images/frames/单发飞翼.png',
    '双发平尾': 'assets/images/frames/双发平尾.png',
    '双发V尾': 'assets/images/frames/双发V尾.png',
    'Y3垂起(平尾)': 'assets/images/frames/Y3垂起平尾.png',
    'Y3垂起(V尾)': 'assets/images/frames/Y3垂起V尾.png',
    '4+1垂起': 'assets/images/frames/4+1垂起.png',
    '4+2倾转': 'assets/images/frames/vtol_4plus2_tilt.svg',
    '两轴倾转': 'assets/images/frames/vtol_2axis_tilt.svg',
    // 车船分类
    '车': 'assets/images/frames/rover.svg',
    '船': 'assets/images/frames/boat.svg',
    '地面车辆': 'assets/images/frames/rover.svg',
    '水面船只': 'assets/images/frames/boat.svg',
    // 直升机分类
    'Traditional single rotor': 'assets/images/frames/helicopter.svg',
    'Coaxial dual rotor': 'assets/images/frames/coaxial.svg',
    '直升机': 'assets/images/frames/helicopter.svg',
    // 多旋翼机架（与 [CopterFrameType.name] 一致）
    '四轴Plus型': 'assets/images/frames/plus.svg',
    '四轴X型': 'assets/images/frames/x.svg',
    '四轴宽V型': 'assets/images/frames/quadwide.svg',
    '四轴V尾': 'assets/images/frames/vtail.svg',
    '四轴A尾': 'assets/images/frames/atail.svg',
    '四轴H尾': 'assets/images/frames/htail.svg',
    '六轴Plus型': 'assets/images/frames/hexplus.svg',
    '六轴X型': 'assets/images/frames/hexx.svg',
    'Y6A型': 'assets/images/frames/y6.svg',
    'Y6F型': 'assets/images/frames/y6.svg',
    'Y6型六轴': 'assets/images/frames/y6.svg',
    '八轴Plus型': 'assets/images/frames/octa.svg',
    '八轴': 'assets/images/frames/octa.svg',
    '八轴X型': 'assets/images/frames/octax.svg',
    '八轴同轴Plus型': 'assets/images/frames/octaquad.svg',
    '八轴同轴X型': 'assets/images/frames/octaquadx.svg',
    '八轴四轴型': 'assets/images/frames/octaquad.svg',
    'Y6B型': 'assets/images/frames/y6b.svg',
    '三轴': 'assets/images/frames/tri.svg',
    // 其他
    '通用': 'assets/images/frames/quad_x.svg',
  };
  return map[trimmedName];
}

/// 下载网络配置：第一屏分类选择（按飞控路径下的子目录，卡片 + 预设机架图）
class _ParamConfigCategoryPickerDialog extends StatelessWidget {
  final List<String> categoryNames;
  final String title;

  const _ParamConfigCategoryPickerDialog({
    required this.categoryNames,
    required this.title,
  });

  static int _crossAxisCountForWidth(double width) {
    if (width < 400) return 2;
    if (width < 600) return 3;
    return 4;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final mq = MediaQuery.of(context);
    final innerWidth = mq.size.width - 40;
    final crossAxisCount = _crossAxisCountForWidth(innerWidth);
    const titleBarHeight = 28.0;
    const actionBarHeight = 36.0;

    return Dialog(
      insetPadding: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: titleBarHeight,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: GridView.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    childAspectRatio: 0.85,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: categoryNames.length,
                  itemBuilder: (ctx, i) {
                    final name = categoryNames[i];
                    final path = _categoryNameToFrameImagePath(name);
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      margin: EdgeInsets.zero,
                      child: InkWell(
                        onTap: () => Navigator.pop(context, name),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Expanded(
                              flex: 3,
                              child: SizedBox(
                                width: double.infinity,
                                child: path != null
                                    ? (path.endsWith('.svg')
                                        ? SvgPicture.asset(path,
                                            fit: BoxFit.contain)
                                        : Image.asset(path,
                                            fit: BoxFit.contain))
                                    : Center(
                                        child: Icon(Icons.airplanemode_active,
                                            size: 48, color: glass.onSurface)),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                              child: Text(
                                name,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: glass.onSurface),
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              SizedBox(
                height: actionBarHeight,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: Text(AppLocalizations.of(context)!.cancel),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Parameter configuration列表选择对话框（卡片网格，支持返回分类）
class _ParamConfigListDialog extends StatefulWidget {
  final List<ParamConfigInfo> configs;
  final ParamConfigUploadService service;
  final String categoryName;

  const _ParamConfigListDialog({
    required this.configs,
    required this.service,
    required this.categoryName,
  });

  @override
  State<_ParamConfigListDialog> createState() => _ParamConfigListDialogState();
}

class _ParamConfigListDialogState extends State<_ParamConfigListDialog> {
  final ImageCacheService _cacheService = ImageCacheService();
  final Map<int, Uint8List?> _memoryImageCache = {};
  final List<int> _downloadQueue = [];
  final Set<int> _requestedIndices = {};
  bool _isDownloading = false;

  static const int _preloadCount = 8;

  @override
  void initState() {
    super.initState();
    _initCache();
  }

  Future<void> _initCache() async {
    await _cacheService.init();
    // 预加载前8个配置的图片
    for (var i = 0; i < widget.configs.length && i < _preloadCount; i++) {
      if (widget.configs[i].imagePath != null) {
        _requestedIndices.add(i);
        _downloadQueue.add(i);
      }
    }
    _tryStartNextDownload();
  }

  /// 生成配置图片的缓存键
  /// 格式: fullPath/baseName_uploadTime
  /// 使用uploadTime确保配置更新后能重新加载
  String _generateCacheKey(ParamConfigInfo info) {
    final timeKey = info.uploadTime.isNotEmpty ? info.uploadTime : '0';
    return '${info.fullPath}/${info.baseName}_$timeKey';
  }

  Future<void> _tryStartNextDownload() async {
    if (_isDownloading || _downloadQueue.isEmpty || !mounted) return;
    final i = _downloadQueue.removeAt(0);
    final info = widget.configs[i];
    final path = info.imagePath;
    if (path == null) {
      _tryStartNextDownload();
      return;
    }

    _isDownloading = true;

    try {
      // 生成基于uploadTime的缓存键
      final cacheKey = _generateCacheKey(info);

      // 首先尝试从缓存获取
      Uint8List? bytes = await _cacheService.getCachedImage(cacheKey);

      // 如果缓存中没有，从网络下载
      if (bytes == null) {
        final downloadedBytes = await widget.service.downloadFile(path);
        if (downloadedBytes != null && downloadedBytes.isNotEmpty) {
          bytes = Uint8List.fromList(downloadedBytes);
          // 保存到缓存
          await _cacheService.saveImageToCache(cacheKey, bytes);
        }
      }

      if (!mounted) return;
      setState(() {
        _memoryImageCache[i] = bytes;
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint('📷 [配置图片] 加载失败: $e');
      }
    } finally {
      _isDownloading = false;
      _tryStartNextDownload();
    }
  }

  void _enqueueDownload(int i) {
    if (_requestedIndices.contains(i)) return;
    if (widget.configs[i].imagePath == null) return;
    _requestedIndices.add(i);
    _downloadQueue.add(i);
    _tryStartNextDownload();
  }

  static int _crossAxisCountForWidth(double width) {
    if (width < 360) return 2;
    if (width < 560) return 3;
    return 4;
  }

  static const double _cardImageHeight = 180;

  Widget _buildConfigCard(
    BuildContext context,
    ParamConfigInfo info,
    Uint8List? img,
    ColorScheme glass,
    AppLocalizations l10n,
  ) {
    final metaLine = [
      if (info.flightControllerModel.isNotEmpty)
        info.flightControllerModel
      else
        info.frameType,
      if (info.firmwareVersion.isNotEmpty) info.firmwareVersion,
      info.wingspan,
      if (info.uploadTime.isNotEmpty)
        info.uploadTime.length > 19
            ? info.uploadTime.substring(0, 19)
            : info.uploadTime,
    ].where((s) => s.isNotEmpty).join(' | ');
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () =>
            Navigator.pop(context, (back: false, selection: (info, img))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: _cardImageHeight,
              width: double.infinity,
              child: img != null
                  ? Image.memory(img, fit: BoxFit.cover)
                  : ColoredBox(
                      color: glass.surface,
                      child: Center(
                          child: Icon(Icons.description,
                              size: 64, color: glass.onSurface)),
                    ),
            ),
            ClipRect(
              child: SizedBox(
                height: 140,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${info.aircraftModel.isNotEmpty ? info.aircraftModel : info.frameType} - ${info.uploader}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 13),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (info.downloadCount > 0)
                        Text(
                          '${info.downloadCount}${l10n.paramConfigDownloadsSuffix}',
                          style: TextStyle(
                              fontSize: 11, color: glass.onSurfaceVariant),
                        ),
                      if (metaLine.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            metaLine,
                            style: TextStyle(
                                fontSize: 11, color: glass.onSurfaceVariant),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      if (info.description.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            info.description,
                            style: TextStyle(
                                fontSize: 11, color: glass.onSurfaceVariant),
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final mq = MediaQuery.of(context);
    final innerWidth = mq.size.width - 40;
    final crossAxisCount = _crossAxisCountForWidth(innerWidth);
    const titleBarHeight = 28.0;
    const actionBarHeight = 36.0;

    return Dialog(
      insetPadding: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: titleBarHeight,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${l10n.downloadParamConfig} - ${widget.categoryName}',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: GridView.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    mainAxisExtent: _cardImageHeight + 140,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: widget.configs.length,
                  itemBuilder: (ctx, i) {
                    final info = widget.configs[i];
                    if (info.imagePath != null &&
                        !_memoryImageCache.containsKey(i)) {
                      _enqueueDownload(i);
                    }
                    final img = _memoryImageCache[i];
                    return _buildConfigCard(context, info, img, glass, l10n);
                  },
                ),
              ),
              SizedBox(
                height: actionBarHeight,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () =>
                          Navigator.pop(context, (back: true, selection: null)),
                      child: Text(l10n.back),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => Navigator.pop(
                          context, (back: false, selection: null)),
                      child: Text(l10n.cancel),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
