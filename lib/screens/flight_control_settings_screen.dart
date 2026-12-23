import 'package:flutter/material.dart';
import 'dart:async';
import 'package:provider/provider.dart';
import '../providers/telemetry_provider.dart';
import '../protocol/mavlink_command_builder.dart';
import '../services/connection_service.dart'
    show ConnectionService, ConnectionType, ProtocolType;
import '../services/parameter_metadata_service.dart';
import '../services/fc_settings_param_manifest.dart';
import '../firmware/fc_screen_ui_kind.dart';
import '../firmware/firmware_plugin_registry.dart';
import 'flight_control_settings/px4/px4_arming_settings.dart';
import 'flight_control_settings/px4/px4_failsafe_settings.dart';
import 'flight_control_settings/px4/px4_quick_settings.dart';
import 'flight_control_settings/px4/px4_serial_settings.dart';
import 'flight_control_settings/px4/px4_overview_settings.dart';
import 'flight_control_settings/px4/px4_calibration_settings.dart';
import 'flight_control_settings/px4/px4_output_settings.dart';
import 'flight_control_settings/px4/px4_mode_settings.dart';
import 'flight_control_settings/px4/px4_power_settings.dart';
import 'flight_control_settings/px4/px4_pid_settings.dart';
import 'flight_control_settings/px4/px4_gps_settings.dart';
import 'flight_control_settings/px4/px4_dronecan_settings.dart';
import 'flight_control_settings/px4/px4_all_params_settings.dart';
import '../services/storage_service.dart';
import '../widgets/osd_font_renderer.dart';
import 'flight_control_settings/overview_settings.dart';
import 'flight_control_settings/serial_port_settings.dart';
import 'flight_control_settings/quick_settings.dart';
import 'flight_control_settings/output_settings.dart';
import 'flight_control_settings/mode_settings.dart';
import 'flight_control_settings/failsafe_settings.dart';
import 'flight_control_settings/power_settings.dart';
import 'flight_control_settings/arming_check_settings.dart';
import 'flight_control_settings/calibration_settings.dart';
import 'flight_control_settings/pid_settings.dart';
import 'flight_control_settings/osd_settings.dart';
import 'flight_control_settings/drone_id_settings.dart';
import 'flight_control_settings/dronecan_settings.dart';
import 'flight_control_settings/parameter_settings.dart';
import 'flight_control_settings/hwid_settings.dart';
import '../providers/dronecan_provider.dart';
// 直升机设置：仅在快速设置中显示，不导入此处
// import 'flight_control_settings/helicopter_settings.dart';
import '../utils/custom_alert.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';
import '../config/app_breakpoints.dart';
import '../features/rtk/rtk_platform_binding.dart';
import '../widgets/agc/agc.dart';
import '../widgets/flight_control/fc_settings_panel_slot.dart';
import '../widgets/flight_control/fc_settings_ui.dart';
import '../utils/flight_control_settings_scope.dart';
import '../utils/performance_monitor.dart';
import '../services/crash_log_service.dart';
import '../utils/app_text.dart';

/// 校准状态枚举（参考QGC实现，使用状态机管理）
enum CalibrationState {
  idle, // 空闲
  starting, // 启动中
  calibrating, // 校准中
  completed, // 完成
  failed, // 失败
  cancelled, // 已取消
  timeout, // 超时
}

/// 设置分类数据模型
class SettingCategory {
  final String title;
  final String subtitle;
  final IconData icon;

  /// 稳定子页 ID，供 4G 按需拉参（见 [FcSettingsScreenId]）。
  final String screenId;

  SettingCategory({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.screenId,
  });
}

/// 多机顶栏 [Selector] 快照：仅在协议/设备列表/目标变更时重建，避免订阅整棵 [TelemetryProvider]。
class _AircraftBarSelectorModel {
  final List<(int, int)> known;
  final int ovSys;
  final int ovComp;

  _AircraftBarSelectorModel({
    required this.known,
    required this.ovSys,
    required this.ovComp,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! _AircraftBarSelectorModel) return false;
    if (ovSys != other.ovSys || ovComp != other.ovComp) return false;
    if (known.length != other.known.length) return false;
    for (var i = 0; i < known.length; i++) {
      if (known[i] != other.known[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(ovSys, ovComp, Object.hashAll(known));
}

/// 飞控设置界面
class FlightControlSettingsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  /// 打开时选中的子页（如 [FcSettingsScreenId.quickSettings]）。
  final String? initialScreenId;

  /// 打开目标子页后需要触发的一次性动作。
  final String? initialAction;

  const FlightControlSettingsScreen({
    super.key,
    this.onBack,
    this.initialScreenId,
    this.initialAction,
  });

  @override
  State<FlightControlSettingsScreen> createState() =>
      _FlightControlSettingsScreenState();
}

class _FlightControlSettingsScreenState
    extends State<FlightControlSettingsScreen> {
  String _tf(String zh, String en) {
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    return isZh ? zh : en;
  }

  /// dispose 时不可用 context 取 Provider，故在 didChangeDependencies 中缓存引用。
  TelemetryProvider? _telemetryProviderForDispose;

  int _selectedIndex = 0; // 当前高亮的菜单项索引（点击后立即更新）
  final ValueNotifier<int> _selectedIndexNotifier = ValueNotifier<int>(0);
  int _contentIndex = 0; // 当前已挂载的内容索引（高亮首帧后再更新）
  int _categorySwitchGeneration = 0;
  Stopwatch? _categorySwitchStopwatch;

  bool _initialScreenApplied = false;

  /// 已访问过的子页 screenId（懒构建 [IndexedStack] 子槽，避免一次性 mount 全部子页）。
  final Set<String> _fcVisitedScreenIds = <String>{};

  /// 4G 数传：避免同一内容帧因重复 build 多次触发按需拉参。
  String? _lastDtuParamLoadKey;
  String? _pendingDtuParamLoadKey;

  /// 窄屏侧栏（图标 + 下方短标签，与 INAV 配置器一致）。
  static const double _sidebarWidthCompact = 88;

  /// 中等宽度侧栏，略增标签可读性。
  static const double _sidebarWidthMedium = 96;

  /// 宽屏侧栏上限，仍保持紧凑竖向布局。
  static const double _sidebarWidthWide = 108;

  double _sidebarWidthFor(double totalWidth) {
    final isCompactLocale = !Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    final localeExtra = isCompactLocale ? 20.0 : 0.0;
    if (totalWidth < 768) return _sidebarWidthCompact + localeExtra;
    if (totalWidth < AppBreakpoints.tablet)
      return _sidebarWidthMedium + localeExtra;
    return _sidebarWidthWide + localeExtra;
  }

  // 模式设置（参考QGC实现）
  final int _flightModeChannel = 5; // 飞行模式通道（默认通道5，可选5~10）
  final List<int?> _flightModes =
      List.filled(6, null); // 6个飞行模式位置的值（FLIGHT_MODE_1到FLIGHT_MODE_6）
  final List<String> _flightModeLabels =
      List.filled(6, 'Not Set'); // 6个飞行模式位置的标签
  final List<int> _rcChannelOptions =
      List.filled(16, 0); // 16个RC通道的选项（RC5_OPTION到RC16_OPTION，用于解锁、返航等功能）
  final List<int> _servoFunctions =
      List.filled(16, 0); // 16个舵机的功能（SERVO1_FUNCTION到SERVO16_FUNCTION，用于舵机设置界面）
  // 遥控设置
  final List<int> _rcChannelValues =
      List.generate(16, (index) => 1500); // 16个通道的值

  // 参数设置相关状态
  final String _parameterSearchText = ''; // 参数搜索文本
  String? _selectedParameterCategory; // 当前选中的参数分类
  final TextEditingController _searchController = TextEditingController();
  // 参数输入框控制器和焦点节点（防止输入时被刷新）
  final Map<String, TextEditingController> _parameterControllers = {};
  final Map<String, FocusNode> _parameterFocusNodes = {};
  // 失控设置和电源设置输入框控制器和焦点节点
  final Map<String, TextEditingController> _failsafeInputControllers = {};
  final Map<String, FocusNode> _failsafeInputFocusNodes = {};
  final Set<String> _failsafeInputFocusNodesAdded = {}; // 跟踪已添加监听器的焦点节点
  final Map<String, TextEditingController> _powerInputControllers = {};
  final Map<String, FocusNode> _powerInputFocusNodes = {};
  // 舵机设置输入框控制器和焦点节点（防止输入时被刷新）
  final Map<String, TextEditingController> _servoInputControllers = {};
  final Map<String, FocusNode> _servoInputFocusNodes = {};
  // OSD坐标输入框控制器和焦点节点（防止输入时被刷新）
  final Map<String, TextEditingController> _osdInputControllers = {};
  final Map<String, FocusNode> _osdInputFocusNodes = {};
  // 导入参数相关状态
  final bool _isImportingParameters = false; // 是否正在导入参数
  final double _importProgress = 0.0; // 导入进度（0.0-1.0）
  final String _importStatusText = ''; // 导入状态文本

  // 飞控校准相关状态
  String? _selectedCalibrationType; // 当前选中的校准类型：'accel', 'compass', 'rc'
  final bool _isAccelCalibrating = false; // 加速度计校准状态
  final bool _isCompassCalibrating = false; // 罗盘校准状态
  final bool _isAirspeedCalibrating = false; // 空速计校准状态
  String _accelCalibrationStatus = AppText.ui('未开始'); // 加速度计校准状态文本
  final String _compassCalibrationStatus = AppText.ui('未开始'); // 罗盘校准状态文本
  final String _airspeedCalibrationStatus = AppText.ui('未开始'); // 空速计校准状态文本
  int _accelCalibrationStep = 0; // 加速度计校准步骤
  int _compassCalibrationStep = 0; // 罗盘校准步骤
  final double _compassCalibrationProgress = 0.0; // 罗盘校准进度百分比（0.0-100.0）
  String _accelCalibrationStepMessage = ''; // 加速度计校准步骤消息
  String _compassCalibrationStepMessage = ''; // 罗盘校准步骤消息
  Timer? _calibrationTimeoutTimer; // 校准超时定时器
  String _accelCalibrationMode = AppText.ui('六面校准'); // 加速度计校准模式：'六面校准' 或 '水平校准'

  // 罗盘校准相关设置
  final int _ahrsOrientation = 0; // 飞控方向设置（AHRS_ORIENTATION）
  final String _compassDeviceId = AppText.ui('未知'); // 罗盘设备ID（COMPASS_DEV_ID）
  final bool _compassFastCalibration = false; // 快速校准选项
  final String _compassCalibrationMethod =
      'auto'; // 校准方式：'auto' = 自动选择, '241' = MAV_CMD_PREFLIGHT_CALIBRATION, '424' = MAV_CMD_DO_START_MAG_CAL (标准), '42424' = MAV_CMD_DO_START_MAG_CAL (扩展ID，Mission Planner)
  String? _detectedCalibrationMethod; // 自动检测到的校准方式
  final bool _compassParameterWarningPrinted = false; // 是否已打印罗盘参数缺失警告（避免重复打印）
  final bool _compassListDebugPrinted = false; // 是否已打印罗盘列表调试信息（避免重复打印）
  final bool _compassCalibrationFallbackTried =
      false; // 是否已尝试回退（当42424/424命令失败时）
  String? _compassCalibrationFallbackFrom; // 记录回退来源：'42424' -> '424' -> '241'
  double? _previousCompassCalFitness; // 保存的COMPASS_CAL_FIT原值（用于校准完成后恢复）
  final bool _restoreCompassCalFitness = false; // 是否需要恢复COMPASS_CAL_FIT参数
  final bool _waitingFor425CommandAck = false; // 是否正在等待425命令的ACK（用于检测支持）
  String? _lastProcessedCommandAck; // 最后处理的COMMAND_ACK消息（防重复处理）
  final bool _airspeedCalibrationFallbackTried = false; // 是否已尝试回退空速计校准
  String? _lastProcessedAirspeedCommandAck; // 最后处理的空速计校准COMMAND_ACK消息（防重复处理）
  String? _lastProcessedCompassMessageKey; // 最后处理的罗盘校准消息键（防重复处理）

  // 校准重试相关
  final int _accelCalibrationRetryCount = 0; // 加速度计校准重试次数
  static const int _maxCalibrationRetries = 2; // 最大重试次数

  // 6面校准手动确认相关（按照QGC方式）
  bool _canConfirmCurrentStep = false; // 当前步骤是否可以确认（用于启用"下一步"按钮）
  final List<bool> _accelCalibrationStepCompleted =
      List.filled(7, false); // 6个步骤的完成状态（索引0-6）

  // 遥控校准相关状态（参考QGC实现）
  bool _isRcCalibrating = false; // 是否正在校准遥控
  // 校准步骤：0=未开始，1=油门最小，2=油门最大，3=偏航最小，4=偏航最大，
  //           5=俯仰最小，6=俯仰最大，7=横滚最小，8=横滚最大，9=完成
  // 注意：通道5-16在后台自动记录最大最小值，不需要单独步骤
  int _rcCalibrationStep = 0;
  List<int> _rcCalibrationMin = List.filled(16, 1000); // 校准的最小值
  List<int> _rcCalibrationMax = List.filled(16, 2000); // 校准的最大值
  List<int> _rcCalibrationTrim = List.filled(16, 1500); // 校准的中位值（使用1500作为默认中位值）
  List<int> _rcCalibrationInitialValue =
      List.filled(16, 1500); // 校准开始时的初始值，用于判断通道5-16是否有拨动
  List<bool> _rcChannelHasMoved = List.filled(16, false); // 通道5-16是否被拨动过
  Timer? _rcCalibrationTimer; // 校准定时器
  List<bool> _rcChannelCalibrated =
      List.filled(16, false); // 每个通道是否已校准（MIN/MAX都已记录）
  List<bool> _rcStepCompleted = List.filled(8, false); // 8个摇杆校准步骤的完成状态

  // 遥控器模式选择（参考QGC实现）
  // Mode 1 = 日本手：左摇杆=俯仰+横滚（Pitch+Roll），右摇杆=油门+偏航（Throttle+Yaw）
  // Mode 2 = 美国手：左摇杆=油门+偏航（Throttle+Yaw），右摇杆=俯仰+横滚（Pitch+Roll）
  int _rcMode = 2; // 默认美国手（Mode 2）

  // 高频刷新定时器（用于提高摇杆和通道UI的刷新率）
  Timer? _highFrequencyRefreshTimer;
  int _refreshCounter = 0; // 刷新计数器，用于强制UI更新

  // 飞控重启相关状态
  final bool _isWaitingForReboot = false; // 是否正在等待飞控重启完成
  Timer? _rebootMonitorTimer; // 重启监控定时器

  // 参数写入 EEPROM 节流（任意子界面通过 _setParameterSync 写参后延迟发送“保存到持久存储”命令，重启飞控不丢失）
  Timer? _eepromSaveTimer;
  static const Duration _eepromSaveDelay =
      Duration(milliseconds: 2000); // 2 秒后再发，给飞控足够时间把参数写入 RAM
  Timer? _metadataLoadTimer;

  // 电机测试相关状态
  bool _isMotorTestEnabled = false; // 电机测试是否启用
  final List<double> _motorValues = <double>[]; // 电机值列表（可增长，支持最多16个电机）
  double _allMotorValue = 0.0; // "全部"滑块的值

  // 输出界面子项选择（0=通道输出设置，1=电机测试，2=电调校准）
  int _outputTabIndex = 0;

  final MotorTestLifecycle _motorTestLifecycle = MotorTestLifecycle();

  // 快速设置界面子项选择（0=机架设置，1=图传设置，2=接收机设置，3=GPS…）
  int _quickSettingsTabIndex = 0;
  bool _applyQuickSettingsTabOnNextOpen = false;

  // 抛飞设置参数控制器
  final Map<String, TextEditingController> _launchSettingsControllers = {};

  // 垂起设置参数控制器
  final Map<String, TextEditingController> _vtolSettingsControllers = {};

  // 图传设置状态
  int? _selectedVideoPort; // 选中的图传Port（1~n）
  String? _selectedVideoType; // 选中的高清图传类型

  // 接收机设置状态
  int? _selectedReceiverPort; // 选中的接收机Port（1~n）
  String? _selectedReceiverType; // 选中的接收机类型
  int? _selectedTelemetryPort; // 选中的数传Port（1~n）

  final StorageService _storageService = StorageService();

  // PID界面子项选择（0=基础PID，1=垂起PID）
  final int _pidTabIndex = 0;
  // 锁定Pitch和Roll的值
  final bool _lockPitchRoll = false;

  // 地面站故障保护本地状态
  bool? _localFsGcsEnable; // 本地保存的FS_GCS_ENABLE值
  int? _lastSyncedFsGcsEnable; // 上次同步的参数值

  // 失控设置界面本地参数缓存（进入时加载，退出时保存）
  Map<String, dynamic>? _failsafeLocalParameters; // 本地保存的失控设置参数

  @override
  void initState() {
    super.initState();
    CrashLogService.instance.recordEvent(
      'fc_settings_open',
      'initialScreen=${widget.initialScreenId ?? 'overview'}',
    );
    PerformanceMonitor()
        .startScenario(PerformanceMonitor.scenarioFcSettingsOpen);
    FlightControlSettingsScope.isVisible.value = true;
    final initStartTime = DateTime.now();
    debugPrint(
        '⏱️ [飞控设置] initState开始: ${initStartTime.millisecondsSinceEpoch}');

    // 预加载OSD字体（异步，不阻塞）
    OsdFontRenderer.loadFont().catchError((error) {
      debugPrint('⚠️ [OSD字体] 加载失败: $error');
    });

    // 初始化默认选中的校准类型
    _selectedCalibrationType ??= 'accel';

    // 初始化参数元数据服务：首帧和快速设置首屏稳定后再加载，避免和进入页面/拉参抢主线程。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      CrashLogService.instance.recordEvent(
        'fc_settings_first_frame',
        'mounted=$mounted',
      );
      _applyInitialScreenId();
      _scheduleActiveCategoryParamRequest();
      _scheduleMetadataLoad();
    });

    // 加载图传设置（异步，不阻塞）
    _loadVideoSettings().catchError((error) {
      debugPrint('⚠️ [图传设置] 加载失败: $error');
    });

    // 加载接收机设置（异步，不阻塞）
    _loadReceiverSettings().catchError((error) {
      debugPrint('⚠️ [接收机设置] 加载失败: $error');
    });

    // 确保参数已加载。导入配置入口直达快速设置时先按页拉参，避免首屏同时触发全量拉参。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = Provider.of<TelemetryProvider>(context, listen: false);
      final conn = ConnectionService();
      final isDtu4g = conn.currentType == ConnectionType.dtuCloud;
      final isQuickSettingsEntry =
          widget.initialScreenId == FcSettingsScreenId.quickSettings;
      if (provider.isConnected &&
          isQuickSettingsEntry &&
          FcSettingsParamManifest.shouldAutoLoadOnVisit(
              FcSettingsScreenId.quickSettings)) {
        debugPrint('📋 [飞控设置] 快速设置入口：按页拉取必要参数');
        provider.requestFcScreenParameters(
          FcSettingsScreenId.quickSettings,
          mavType: provider.telemetryData.mavType,
        );
      } else if (isDtu4g) {
        debugPrint('📋 [飞控设置] 4G数传：不自动全量拉参，子页按需拉取');
      } else if (provider.isConnected && provider.parameters.isEmpty) {
        // USB/BLE/SPP/TCP：连接时已应自动拉参；此处仅兜底一次，避免进设置页仍为空。
        debugPrint('📋 [飞控设置] 参数为空，兜底触发全量拉参');
        provider.requestParameterList();
      } else {
        debugPrint('📋 [飞控设置] 已有 ${provider.parameters.length} 个参数');
      }
    });

    final initEndTime = DateTime.now();
    final initDuration = initEndTime.difference(initStartTime);
    debugPrint('⏱️ [飞控设置] initState完成，耗时: ${initDuration.inMilliseconds}ms');
  }

  void _scheduleMetadataLoad() {
    _metadataLoadTimer?.cancel();
    final platform = Theme.of(context).platform;
    if (platform == TargetPlatform.android || platform == TargetPlatform.iOS) {
      // 概况页不依赖完整参数元数据。手机端由快速设置/全部参数等实际需要的
      // 子页按需触发，避免刚进入页面就产生 XML 解析内存峰值。
      CrashLogService.instance.recordEvent(
        'fc_metadata_preload_skipped',
        'platform=${platform.name}',
      );
      return;
    }
    _metadataLoadTimer = Timer(const Duration(milliseconds: 2500), () {
      if (!mounted) return;
      final metadataLoadStartTime = DateTime.now();
      debugPrint(
          '⏱️ [参数元数据] 延迟加载开始: ${metadataLoadStartTime.millisecondsSinceEpoch}');
      ParameterMetadataService.instance.loadMetadata().then((_) {
        final metadataLoadEndTime = DateTime.now();
        final metadataLoadDuration =
            metadataLoadEndTime.difference(metadataLoadStartTime);
        debugPrint(
            '⏱️ [参数元数据] 加载完成，耗时: ${metadataLoadDuration.inMilliseconds}ms');
      }).catchError((error) {
        debugPrint('⚠️ [参数元数据] 加载失败: $error');
      });
    });
  }

  /// 加载图传设置
  Future<void> _loadVideoSettings() async {
    final loadStartTime = DateTime.now();
    debugPrint('⏱️ [图传设置] 开始加载: ${loadStartTime.millisecondsSinceEpoch}');

    // 初始化存储服务（内部已有检查，不会重复初始化）
    await _storageService.init();
    if (!mounted) return;

    _selectedVideoPort = _storageService.getInt('video_transmitter_port', 1);
    _selectedVideoType =
        _storageService.getString('video_transmitter_type') ?? 'DJI O3/O4';

    // 如果已连接飞控，尝试根据参数自动判断图传类型
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (provider.isConnected && provider.parameters.isNotEmpty) {
      final detectedType = _detectVideoTypeFromParameters(provider.parameters);
      if (detectedType != null) {
        _selectedVideoType = detectedType;
        debugPrint('✅ [图传设置] 根据参数自动检测到图传类型: $detectedType');
      }
    }

    final loadEndTime = DateTime.now();
    final loadDuration = loadEndTime.difference(loadStartTime);
    debugPrint('⏱️ [图传设置] 加载完成，耗时: ${loadDuration.inMilliseconds}ms');

    if (mounted) {
      setState(() {});
    }
  }

  /// 根据飞控参数逆向判断图传类型
  String? _detectVideoTypeFromParameters(Map<String, dynamic> parameters) {
    // 检查所有可能的Port（1-8）
    for (int port = 1; port <= 8; port++) {
      final baudRate = parameters['SERIAL${port}_BAUDRTE']?.toDouble() ??
          parameters['SERIAL${port}_BAUD']?.toDouble();
      final protocol = parameters['SERIAL${port}_PROTOCOL']?.toDouble();
      final options = parameters['SERIAL${port}_OPTIONS']?.toDouble();

      // 如果找到符合图传特征的Port（PROTOCOL=42, BAUDRTE/BAUD=115, OPTIONS=0）
      if (protocol == 42.0 && baudRate == 115.0 && options == 0.0) {
        // 检查OSD相关参数来判断具体类型
        final osdType = parameters['OSD_TYPE']?.toDouble();
        final mspOption = parameters['MSP_OPTION']?.toDouble();
        final osd1TxtRes = parameters['OSD1_TXT_RES']?.toDouble();
        final osdOption = parameters['OSD_OPTION']?.toDouble();

        // 大疆O3\O4和蜗牛图传：OSD_TYPE=5, MSP_OPTION=4, OSD1_TXT_RES=1, OSD_OPTION=32
        // 注意：这两个图传类型的参数完全相同，无法通过参数区分
        // 默认判断为大疆O3\O4，用户可以根据实际情况手动选择
        if (osdType == 5.0 &&
            mspOption == 4.0 &&
            osd1TxtRes == 1.0 &&
            osdOption == 32.0) {
          _selectedVideoPort = port; // 同时更新Port
          // 优先检查是否之前保存过蜗牛图传类型
          try {
            final savedType =
                _storageService.getString('video_transmitter_type');
            if (savedType == 'Snail VTX') {
              return 'Snail VTX';
            }
          } catch (e) {
            debugPrint('⚠️ [图传设置] 读取保存的类型失败: $e');
          }
          // 默认返回大疆O3\O4
          return 'DJI O3/O4';
        }

        // OpenIpc：OSD_TYPE=5, MSP_OPTION=4, OSD1_TXT_RES=1（没有OSD_OPTION或OSD_OPTION!=32）
        // 注意：需要排除已经判断为大疆O3\O4或蜗牛图传的情况（OSD_OPTION==32）
        if (osdType == 5.0 &&
            mspOption == 4.0 &&
            osd1TxtRes == 1.0 &&
            (osdOption == null || osdOption != 32.0)) {
          _selectedVideoPort = port;
          return 'OpenIpc';
        }

        // Vista天空端：OSD_TYPE=3, MSP_OPTION=4, OSD1_TXT_RES=1（没有OSD_OPTION或OSD_OPTION!=32）
        if (osdType == 3.0 && mspOption == 4.0 && osd1TxtRes == 1.0) {
          _selectedVideoPort = port;
          return 'Vista Air Unit';
        }
      }
    }

    return null; // 无法判断
  }

  /// 保存图传Port设置
  Future<void> _saveVideoPort(int port) async {
    await _storageService.setInt('video_transmitter_port', port);
    // 如果已经选择了图传类型，自动设置参数
    if (_selectedVideoType != null && _selectedVideoType!.isNotEmpty) {
      await _applyVideoTransmitterSettings(_selectedVideoType!, port);
    }
  }

  /// 保存图传类型设置
  Future<void> _saveVideoType(String type) async {
    await _storageService.setString('video_transmitter_type', type);
    // 如果已经选择了图传Port，自动设置参数
    if (_selectedVideoPort != null && _selectedVideoPort! > 0) {
      await _applyVideoTransmitterSettings(type, _selectedVideoPort!);
    }
  }

  /// 同步设置参数（等待完成，参考QGC实现）
  Future<bool> _setParameterSync(String paramName, double paramValue) async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final connectionService = ConnectionService();

    // CRSF协议不支持参数写入
    if (provider.isCrsfProtocol) {
      debugPrint('⚠️ [参数设置] CRSF协议不支持参数写入: $paramName');
      CustomAlert.showWarning(
          context,
          _tf(AppText.ui('CRSF 协议不支持参数设置'),
              'CRSF protocol does not support parameter setting'),
          duration: const Duration(seconds: 2));
      return false;
    }

    if (!connectionService.isConnected) {
      return false;
    }

    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    // 关键修复：根据参数名称或已有类型确定参数类型
    // MAV_PARAM_TYPE枚举值：
    // 1 = INT8, 2 = INT16, 3 = INT32, 4 = UINT8, 5 = UINT16, 6 = UINT32, 9 = REAL32
    int paramType = 9; // 默认使用REAL32

    // 优先从已有参数获取类型（最准确）
    final existingType = provider.getParameterType(paramName);
    if (existingType != null && existingType > 0 && existingType <= 9) {
      paramType = existingType;
      debugPrint('🔍 [参数类型] 使用已有参数类型: $paramName -> type=$paramType');
    } else {
      // 如果参数不存在，根据参数名称推断类型
      // OSD参数通常是整数类型（INT16或INT8）
      if (paramName.contains('OSD1_')) {
        if (paramName.endsWith('_EN')) {
          // OSD启用参数通常是INT8或INT16
          paramType = 2; // MAV_PARAM_TYPE_INT16（ArduPilot中OSD参数常用）
        } else if (paramName.endsWith('_X') || paramName.endsWith('_Y')) {
          // OSD位置参数通常是INT16或INT8
          paramType = 2; // MAV_PARAM_TYPE_INT16
        } else {
          // 其他OSD参数，根据值判断
          if (paramValue == paramValue.toInt().toDouble()) {
            // 整数值，使用整数类型
            paramType = 2; // INT16
          }
        }
      } else if (paramName.contains('_EN') || paramName.contains('_FUNCTION')) {
        // 启用/功能类参数通常是整数
        paramType = 2; // MAV_PARAM_TYPE_INT16
      } else if (paramValue == paramValue.toInt().toDouble() &&
          paramValue.abs() < 32768) {
        // 如果是整数值且范围适合INT16，使用INT16
        paramType = 2; // MAV_PARAM_TYPE_INT16
      }
      debugPrint(
          '🔍 [参数类型] 推断参数类型: $paramName -> type=$paramType (值=$paramValue)');
    }

    // 整型参数必须传整数值，否则飞控可能不持久化或还原（MAV_PARAM_TYPE 1=INT8,2=INT16,3=INT32,4=UINT8,5=UINT16,6=UINT32）
    double valueToSend = paramValue;
    if (paramType >= 1 && paramType <= 6) {
      valueToSend = paramValue.roundToDouble();
      if (valueToSend != paramValue) {
        debugPrint(
            '🔍 [参数类型] 整型参数取整后发送: $paramName $paramValue -> $valueToSend (type=$paramType)');
      }
    }

    final success = await MavlinkCommandBuilder.setParam(
      connectionService,
      targetSystem,
      targetComponent,
      paramName,
      valueToSend,
      paramType,
    );

    // 如果设置成功，立即更新本地参数缓存，确保UI能立即刷新（缓存使用取整后的值）
    if (success) {
      provider.updateParameter(paramName, valueToSend, paramType);
      _scheduleSaveToEeprom(); // 写参成功后节流写入 EEPROM，重启飞控后不丢失
      debugPrint(
          '✅ [PID] 参数设置成功并已更新本地缓存: $paramName = $valueToSend (type=$paramType)');
    } else {
      debugPrint('❌ [PID] 参数设置失败: $paramName = $valueToSend (type=$paramType)');
    }

    return success;
  }

  /// 节流保存到 EEPROM：任意子界面写参后延迟发送写入持久存储命令（与失控设置、全部参数表逻辑一致）
  void _scheduleSaveToEeprom() {
    _eepromSaveTimer?.cancel();
    _eepromSaveTimer = Timer(_eepromSaveDelay, () async {
      await _saveParametersToEepromNow();
    });
  }

  /// 立即发送保存参数到 EEPROM（供快速设置等界面“保存到飞控存储”按钮调用；内部会连发两次提高成功率）
  Future<void> _saveParametersToEepromNow() async {
    final connectionService = ConnectionService();
    if (!connectionService.isConnected) return;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;
    await MavlinkCommandBuilder.saveParametersToEeprom(
        connectionService, targetSystem, targetComponent);
    await Future.delayed(const Duration(milliseconds: 400));
    await MavlinkCommandBuilder.saveParametersToEeprom(
        connectionService, targetSystem, targetComponent);
    if (mounted) debugPrint('💾 [飞控设置] 已发送保存参数到 EEPROM 命令（共 2 次）');
  }

  /// Apply图传设置（根据图传类型和Port自动设置参数）
  Future<void> _applyVideoTransmitterSettings(
      String videoType, int port) async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);

    // 检查连接状态
    if (!provider.isConnected) {
      debugPrint('⚠️ [图传设置] 未连接到飞控，无法设置参数');
      if (mounted) {
        CustomAlert.showWarning(
            context,
            _tf(AppText.ui('飞控未连接，无法设置图传参数'),
                'Flight controller not connected, cannot set video transmission parameters'),
            duration: const Duration(seconds: 2));
      }
      return;
    }

    debugPrint('🔧 [图传设置] 开始设置图传参数: 类型=$videoType, Port=$port');

    // 设置串口参数（同时设置BAUD和BAUDRTE，确保兼容性）
    // 检查飞控是否支持BAUD参数（旧版本）或BAUDRTE参数（新版本）
    final parameters = provider.parameters;
    final hasBaud = parameters.containsKey('SERIAL${port}_BAUD');
    final hasBaudrte = parameters.containsKey('SERIAL${port}_BAUDRTE');

    if (hasBaud) {
      await _setParameterSync('SERIAL${port}_BAUD', 115.0);
      debugPrint('✅ [图传设置] SERIAL${port}_BAUD = 115');
    }
    if (hasBaudrte) {
      await _setParameterSync('SERIAL${port}_BAUDRTE', 115.0);
      debugPrint('✅ [图传设置] SERIAL${port}_BAUDRTE = 115');
    }
    // 如果两个参数都不存在，默认设置BAUDRTE（新版本标准）
    if (!hasBaud && !hasBaudrte) {
      await _setParameterSync('SERIAL${port}_BAUDRTE', 115.0);
      debugPrint('✅ [图传设置] SERIAL${port}_BAUDRTE = 115 (默认使用BAUDRTE)');
    }

    // 设置SERIALx_OPTIONS参数（固定为0）
    await _setParameterSync('SERIAL${port}_OPTIONS', 0.0);
    debugPrint('✅ [图传设置] SERIAL${port}_OPTIONS = 0');

    // 设置SERIALx_PROTOCOL参数（固定为42）
    await _setParameterSync('SERIAL${port}_PROTOCOL', 42.0);
    debugPrint('✅ [图传设置] SERIAL${port}_PROTOCOL = 42');

    // 根据图传类型设置不同的参数
    if (videoType == 'DJI O3/O4') {
      // 大疆O3\O4：OSD_TYPE=5, MSP_OPTION=4, OSD1_TXT_RES=1, OSD_OPTION=32
      await _setParameterSync('OSD_TYPE', 5.0);
      debugPrint('✅ [图传设置] OSD_TYPE = 5');
      await _setParameterSync('MSP_OPTION', 4.0);
      debugPrint('✅ [图传设置] MSP_OPTION = 4');
      await _setParameterSync('OSD1_TXT_RES', 1.0);
      debugPrint('✅ [图传设置] OSD1_TXT_RES = 1');
      await _setParameterSync('OSD_OPTION', 32.0);
      debugPrint('✅ [图传设置] OSD_OPTION = 32');
    } else if (videoType == 'Snail VTX') {
      // 蜗牛图传：OSD_TYPE=5, MSP_OPTION=4, OSD1_TXT_RES=1, OSD_OPTION=32
      await _setParameterSync('OSD_TYPE', 5.0);
      debugPrint('✅ [图传设置] OSD_TYPE = 5');
      await _setParameterSync('MSP_OPTION', 4.0);
      debugPrint('✅ [图传设置] MSP_OPTION = 4');
      await _setParameterSync('OSD1_TXT_RES', 1.0);
      debugPrint('✅ [图传设置] OSD1_TXT_RES = 1');
      await _setParameterSync('OSD_OPTION', 32.0);
      debugPrint('✅ [图传设置] OSD_OPTION = 32');
    } else if (videoType == 'OpenIpc') {
      // OpenIpc：OSD_TYPE=5, MSP_OPTION=4, OSD1_TXT_RES=1（没有OSD_OPTION）
      await _setParameterSync('OSD_TYPE', 5.0);
      debugPrint('✅ [图传设置] OSD_TYPE = 5');
      await _setParameterSync('MSP_OPTION', 4.0);
      debugPrint('✅ [图传设置] MSP_OPTION = 4');
      await _setParameterSync('OSD1_TXT_RES', 1.0);
      debugPrint('✅ [图传设置] OSD1_TXT_RES = 1');
    } else if (videoType == 'Vista Air Unit') {
      // Vista天空端：OSD_TYPE=3, MSP_OPTION=4, OSD1_TXT_RES=1（没有OSD_OPTION）
      await _setParameterSync('OSD_TYPE', 3.0);
      debugPrint('✅ [图传设置] OSD_TYPE = 3');
      await _setParameterSync('MSP_OPTION', 4.0);
      debugPrint('✅ [图传设置] MSP_OPTION = 4');
      await _setParameterSync('OSD1_TXT_RES', 1.0);
      debugPrint('✅ [图传设置] OSD1_TXT_RES = 1');
    } else {
      debugPrint('⚠️ [图传设置] 未知的图传类型: $videoType');
      return;
    }

    // 显示成功提示
    if (mounted) {
      CustomAlert.showSuccess(
          context, 'Video transmission parameters set: $videoType, Port$port',
          duration: const Duration(seconds: 2));

      // 刷新UI
      setState(() {});
    }
  }

  /// 加载接收机设置
  Future<void> _loadReceiverSettings() async {
    final loadStartTime = DateTime.now();
    debugPrint('⏱️ [接收机设置] 开始加载: ${loadStartTime.millisecondsSinceEpoch}');

    // 初始化存储服务（内部已有检查，不会重复初始化）
    await _storageService.init();
    if (!mounted) return;

    _selectedReceiverPort = _storageService.getInt('receiver_port', 1);
    _selectedReceiverType =
        _storageService.getString('receiver_type') ?? 'SBUS';
    // 数传Port默认设置为null（无），如果存储的值为0也视为null
    final savedTelemetryPort = _storageService.getInt('telemetry_port', 0);
    _selectedTelemetryPort = savedTelemetryPort > 0 ? savedTelemetryPort : null;

    // 如果已连接飞控，尝试根据参数自动判断接收机类型
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (provider.isConnected && provider.parameters.isNotEmpty) {
      final detectedType =
          _detectReceiverTypeFromParameters(provider.parameters);
      if (detectedType != null) {
        _selectedReceiverType = detectedType;
        debugPrint('✅ [接收机设置] 根据参数自动检测到接收机类型: $detectedType');
      }
    }

    final loadEndTime = DateTime.now();
    final loadDuration = loadEndTime.difference(loadStartTime);
    debugPrint('⏱️ [接收机设置] 加载完成，耗时: ${loadDuration.inMilliseconds}ms');

    if (mounted) {
      setState(() {});
    }
  }

  /// 根据飞控参数逆向判断接收机类型
  String? _detectReceiverTypeFromParameters(Map<String, dynamic> parameters) {
    // 检查RC_PROTOCOLS参数（或RC_PROTOCOL作为备用）
    final rcProtocol = parameters['RC_PROTOCOLS']?.toDouble() ??
        parameters['RC_PROTOCOL']?.toDouble();

    // 如果RC_PROTOCOLS/RC_PROTOCOL不是9，则不是我们设置的接收机类型
    if (rcProtocol != 9.0) {
      return null;
    }

    // 检查所有可能的Port（1-8），查找符合接收机特征的Port
    for (int port = 1; port <= 8; port++) {
      final baudRate = parameters['SERIAL${port}_BAUDRTE']?.toDouble() ??
          parameters['SERIAL${port}_BAUD']?.toDouble();
      final protocol = parameters['SERIAL${port}_PROTOCOL']?.toDouble();
      final options = parameters['SERIAL${port}_OPTIONS']?.toDouble();

      // 如果找到符合接收机特征的Port（PROTOCOL=23, OPTIONS=0, RC_PROTOCOLS=9）
      if (protocol == 23.0 && options == 0.0) {
        // 根据波特率判断接收机类型
        if (baudRate == 57.0) {
          // SBUS：BAUDRTE/BAUD=57
          _selectedReceiverPort = port; // 同时更新Port
          return 'SBUS';
        } else if (baudRate == 115.0) {
          // ELRS：BAUDRTE/BAUD=115
          _selectedReceiverPort = port; // 同时更新Port
          return 'ELRS';
        }
      }
    }

    return null; // 无法判断
  }

  /// 保存接收机Port设置
  Future<void> _saveReceiverPort(int port) async {
    await _storageService.setInt('receiver_port', port);
    // 如果已经选择了接收机类型，自动设置参数
    if (_selectedReceiverType != null && _selectedReceiverType!.isNotEmpty) {
      await _applyReceiverSettings(
          _selectedReceiverType!, port, _selectedTelemetryPort);
    }
  }

  /// 保存数传Port设置
  Future<void> _saveTelemetryPort(int? port) async {
    // 如果port为null或0，保存为0（表示"无"）
    if (port == null || port <= 0) {
      await _storageService.setInt('telemetry_port', 0);
      // 如果已经选择了接收机类型和接收机Port，自动设置参数（不设置数传Port）
      if (_selectedReceiverType != null &&
          _selectedReceiverType!.isNotEmpty &&
          _selectedReceiverPort != null &&
          _selectedReceiverPort! > 0) {
        await _applyReceiverSettings(
            _selectedReceiverType!, _selectedReceiverPort!, null);
      }
    } else {
      await _storageService.setInt('telemetry_port', port);
      // 当用户选择数传Port时，设置SERIALx_BAUDRTE为115和SERIALx_PROTOCOL为2
      await _applyTelemetryPortSettings(port);
      // 如果已经选择了接收机类型和接收机Port，自动设置参数
      if (_selectedReceiverType != null &&
          _selectedReceiverType!.isNotEmpty &&
          _selectedReceiverPort != null &&
          _selectedReceiverPort! > 0) {
        await _applyReceiverSettings(
            _selectedReceiverType!, _selectedReceiverPort!, port);
      }
    }
  }

  /// Apply数传Port设置（MLRS 时默认 57600，否则 115200；SERIALx_PROTOCOL=2）
  Future<void> _applyTelemetryPortSettings(int port) async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);

    // 检查连接状态
    if (!provider.isConnected) {
      debugPrint('⚠️ [数传Port设置] 未连接到飞控，无法设置参数');
      if (mounted) {
        CustomAlert.showWarning(context,
            'Flight controller not connected, cannot set telemetry port parameters',
            duration: const Duration(seconds: 2));
      }
      return;
    }

    // MLRS/思翼 数传默认 57600(57)，其他 115200(115)
    // 思翼接收机类型在不同页面/语言下可能存为 'SIYI' 或 '思翼'，统一识别避免误写 115200。
    final telemetryBaud = (_selectedReceiverType == 'MLRS' ||
            _selectedReceiverType == 'SIYI' ||
            _selectedReceiverType == '思翼')
        ? 57.0
        : 115.0;
    debugPrint('🔧 [数传Port设置] 开始设置数传Port参数: Port=$port, 波特率=$telemetryBaud');

    // 设置串口参数（同时设置BAUD和BAUDRTE，确保兼容性）
    // 检查飞控是否支持BAUD参数（旧版本）或BAUDRTE参数（新版本）
    final parameters = provider.parameters;
    final hasBaud = parameters.containsKey('SERIAL${port}_BAUD');
    final hasBaudrte = parameters.containsKey('SERIAL${port}_BAUDRTE');

    if (hasBaud) {
      await _setParameterSync('SERIAL${port}_BAUD', telemetryBaud);
      debugPrint('✅ [数传Port设置] SERIAL${port}_BAUD = $telemetryBaud');
    }
    if (hasBaudrte) {
      await _setParameterSync('SERIAL${port}_BAUDRTE', telemetryBaud);
      debugPrint('✅ [数传Port设置] SERIAL${port}_BAUDRTE = $telemetryBaud');
    }
    // 如果两个参数都不存在，默认设置BAUDRTE（新版本标准）
    if (!hasBaud && !hasBaudrte) {
      await _setParameterSync('SERIAL${port}_BAUDRTE', telemetryBaud);
      debugPrint(
          '✅ [数传Port设置] SERIAL${port}_BAUDRTE = $telemetryBaud (默认使用BAUDRTE)');
    }

    // 设置SERIALx_PROTOCOL为2（MAVLink2）
    await _setParameterSync('SERIAL${port}_PROTOCOL', 2.0);
    debugPrint('✅ [数传Port设置] SERIAL${port}_PROTOCOL = 2 (MAVLink2)');

    // 显示成功提示
    if (mounted) {
      CustomAlert.showSuccess(
          context, 'Telemetry port parameters set: Port $port',
          duration: const Duration(seconds: 2));

      // 刷新UI
      setState(() {});
    }
  }

  /// 保存接收机类型设置
  Future<void> _saveReceiverType(String type) async {
    await _storageService.setString('receiver_type', type);
    // 如果已经选择了接收机Port，自动设置参数
    if (_selectedReceiverPort != null && _selectedReceiverPort! > 0) {
      await _applyReceiverSettings(
          type, _selectedReceiverPort!, _selectedTelemetryPort);
    }
  }

  /// Apply接收机设置（根据接收机类型和Port自动设置参数）
  Future<void> _applyReceiverSettings(
      String receiverType, int port, int? telemetryPort) async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);

    // 检查连接状态
    if (!provider.isConnected) {
      debugPrint('⚠️ [接收机设置] 未连接到飞控，无法设置参数');
      if (mounted) {
        CustomAlert.showWarning(context,
            'Flight controller not connected, cannot set receiver parameters',
            duration: const Duration(seconds: 2));
      }
      return;
    }

    debugPrint(
        '🔧 [接收机设置] 开始设置接收机参数: 类型=$receiverType, Port=$port, 数传Port=$telemetryPort');

    // 根据接收机类型设置不同的参数值
    int baudRate;
    if (receiverType == 'SBUS') {
      baudRate = 57; // SBUS波特率
    } else if (receiverType == 'ELRS') {
      baudRate = 115; // ELRS波特率
    } else if (receiverType == 'MLRS') {
      baudRate = 57; // MLRS波特率（与SBUS相同）
    } else if (receiverType == 'SIYI') {
      baudRate = 57; // 思翼波特率（与SBUS相同）
    } else {
      debugPrint('⚠️ [接收机设置] 未知的接收机类型: $receiverType');
      return;
    }

    // 设置串口参数（同时设置BAUD和BAUDRTE，确保兼容性）
    // 检查飞控是否支持BAUD参数（旧版本）或BAUDRTE参数（新版本）
    final parameters = provider.parameters;
    final hasBaud = parameters.containsKey('SERIAL${port}_BAUD');
    final hasBaudrte = parameters.containsKey('SERIAL${port}_BAUDRTE');

    if (hasBaud) {
      await _setParameterSync('SERIAL${port}_BAUD', baudRate.toDouble());
      debugPrint('✅ [接收机设置] SERIAL${port}_BAUD = $baudRate');
    }
    if (hasBaudrte) {
      await _setParameterSync('SERIAL${port}_BAUDRTE', baudRate.toDouble());
      debugPrint('✅ [接收机设置] SERIAL${port}_BAUDRTE = $baudRate');
    }
    // 如果两个参数都不存在，默认设置BAUDRTE（新版本标准）
    if (!hasBaud && !hasBaudrte) {
      await _setParameterSync('SERIAL${port}_BAUDRTE', baudRate.toDouble());
      debugPrint('✅ [接收机设置] SERIAL${port}_BAUDRTE = $baudRate (默认使用BAUDRTE)');
    }

    // 设置SERIALx_OPTIONS参数（固定为0）
    await _setParameterSync('SERIAL${port}_OPTIONS', 0.0);
    debugPrint('✅ [接收机设置] SERIAL${port}_OPTIONS = 0');

    // 设置SERIALx_PROTOCOL参数（固定为23）
    await _setParameterSync('SERIAL${port}_PROTOCOL', 23.0);
    debugPrint('✅ [接收机设置] SERIAL${port}_PROTOCOL = 23');

    // 设置RC_PROTOCOLS参数（按照用户要求使用RC_PROTOCOLS参数名）
    await _setParameterSync('RC_PROTOCOLS', 9.0);
    debugPrint('✅ [接收机设置] RC_PROTOCOLS = 9');

    // 注意：数传Port的设置（SERIALx_BAUDRTE=115, SERIALx_PROTOCOL=2）已由_saveTelemetryPort中的_applyTelemetryPortSettings处理
    // 这里不再单独设置数传Port参数，避免重复设置

    // 显示成功提示
    if (mounted) {
      CustomAlert.showSuccess(context,
          'Receiver parameters set: $receiverType, Port$port${telemetryPort != null && telemetryPort > 0 ? ', Telemetry Port $telemetryPort' : ''}',
          duration: const Duration(seconds: 2));

      // 刷新UI
      setState(() {});
    }
  }

  /// 根据车辆类型获取设置类别列表
  List<SettingCategory> _getCategories() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final localizations = AppLocalizations.of(context)!;
    final categories = <SettingCategory>[
      SettingCategory(
        screenId: FcSettingsScreenId.overview,
        title: localizations.overview,
        subtitle: localizations.flightControlSettingsOverview,
        icon: Icons.dashboard,
      ),
      SettingCategory(
        screenId: FcSettingsScreenId.calibration,
        title: localizations.flightControlCalibration,
        subtitle: localizations.accelerometerCompassRcCalibration,
        icon: Icons.tune,
      ),
      SettingCategory(
        screenId: FcSettingsScreenId.quickSettings,
        title: localizations.quickSettings,
        subtitle: localizations.frameVideoTransmitterReceiverSettings,
        icon: Icons.flash_on,
      ),
      SettingCategory(
        screenId: FcSettingsScreenId.serialPort,
        title: localizations.port(0), // 使用本地化字符串，传入0只是为了获取"Port"文本
        subtitle: localizations.portDescription,
        icon: Icons.settings_ethernet,
      ),
      SettingCategory(
        screenId: FcSettingsScreenId.output,
        title: localizations.output,
        subtitle: kOutputMotorTestUiEnabled
            ? localizations.channelOutputAndMotorTest
            : localizations.channelOutputSettings,
        icon: Icons.settings,
      ),
      SettingCategory(
        screenId: FcSettingsScreenId.mode,
        title: localizations.mode,
        subtitle: localizations.modeDescription,
        icon: Icons.flight,
      ),
      SettingCategory(
        screenId: FcSettingsScreenId.failsafe,
        title: localizations.failsafeSettings,
        subtitle: localizations.failsafeSettingsDescription,
        icon: Icons.warning,
      ),
      SettingCategory(
        screenId: FcSettingsScreenId.armingCheck,
        title: localizations.armingCheck,
        subtitle: localizations.armingCheckDescription,
        icon: Icons.verified_user,
      ),
      SettingCategory(
        screenId: FcSettingsScreenId.power,
        title: localizations.powerSettings,
        subtitle: localizations.batteryMonitoringAndPowerConfiguration,
        icon: Icons.battery_charging_full,
      ),
    ];

    // RTK/NTRIP（与系统设置入口一致；当前仅 Windows 注册实现）
    if (RtkPlatformBinding.instance.showInSystemSettings) {
      categories.add(
        SettingCategory(
          screenId: FcSettingsScreenId.rtkNtrip,
          title: localizations.rtkNtripMenu,
          subtitle: localizations.rtkNtripTitle,
          icon: Icons.satellite_alt,
        ),
      );
    }

    // PID设置始终显示；页面内部按当前机型/参数选择固定翼、多旋翼、车船等不同 PID。
    categories.add(
      SettingCategory(
        screenId: FcSettingsScreenId.pid,
        title: localizations.pidSettings,
        subtitle: localizations.basicPidAndVtolPidSettings,
        icon: Icons.tune,
      ),
    );

    categories.add(
      SettingCategory(
        screenId: FcSettingsScreenId.osd,
        title: _tf('OSD', 'OSD'),
        subtitle: _tf(AppText.ui('OSD 显示设置'), 'OSD display settings'),
        icon: Icons.video_label,
      ),
    );

    // Drone ID（OpenDroneID）：仅当飞控存在 DID_ENABLE 参数时显示（固件编译启用 OpenDroneID 时才有）
    if (parameters.containsKey('DID_ENABLE')) {
      categories.add(
        SettingCategory(
          screenId: FcSettingsScreenId.droneId,
          title: localizations.droneId,
          subtitle: localizations.droneIdDescription,
          icon: Icons.fingerprint,
        ),
      );
    }

    // DroneCAN：始终显示，避免因参数刷新导致菜单项消失而打断参数导入等操作
    categories.add(
      SettingCategory(
        screenId: FcSettingsScreenId.droneCan,
        title: localizations.droneCan,
        subtitle: localizations.droneCanDescription,
        icon: Icons.developer_board,
      ),
    );

    // 车船设置入口：仅在「快速设置 → 车船设置」Tab，不在飞控设置侧栏重复列出

    // 直升机设置入口：仅在「快速设置 → 直升机设置」Tab，不在飞控设置侧栏重复列出

    categories.add(
      SettingCategory(
        screenId: FcSettingsScreenId.allParameters,
        title: localizations.allParameters,
        subtitle: localizations.flightControlParameterConfiguration,
        icon: Icons.settings_applications,
      ),
    );

    categories.add(
      SettingCategory(
        screenId: FcSettingsScreenId.hwid,
        title: localizations.hwidTitle,
        subtitle: localizations.hwidDescription,
        icon: Icons.memory,
      ),
    );

    return categories
        .where((c) => FcSettingsParamManifest.supportsScreen(c.screenId))
        .toList();
  }

  /// 获取当前设置类别列表（带缓存）
  List<SettingCategory>? _categoriesCache;
  int _categoriesCacheParamCount = -1;
  int? _categoriesCacheMavType;
  bool _categoriesCacheHasDidEnable = false;

  /// 缓存键必须含固件类型：PX4 与 AP 的可用页面集合不同
  /// （PX4 隐藏 OSD / Drone ID / HWID），切换固件后必须重算。
  int? _categoriesCacheAutopilot;

  List<SettingCategory> get _categories {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final paramCount = provider.parameters.length;
    final mavType = provider.telemetryData.mavType;
    final hasDidEnable = provider.parameters.containsKey('DID_ENABLE');
    final autopilot = FirmwarePluginRegistry.autopilotType;
    if (_categoriesCache != null &&
        _categoriesCacheParamCount == paramCount &&
        _categoriesCacheMavType == mavType &&
        _categoriesCacheHasDidEnable == hasDidEnable &&
        _categoriesCacheAutopilot == autopilot) {
      return _categoriesCache!;
    }
    _categoriesCacheParamCount = paramCount;
    _categoriesCacheMavType = mavType;
    _categoriesCacheHasDidEnable = hasDidEnable;
    _categoriesCacheAutopilot = autopilot;
    _categoriesCache = _getCategories();
    return _categoriesCache!;
  }

  int _safeIndex(List<SettingCategory> cats, int index) {
    if (cats.isEmpty) return 0;
    return index.clamp(0, cats.length - 1);
  }

  int _safeSelectedIndex(List<SettingCategory> cats) =>
      _safeIndex(cats, _selectedIndex);

  int _safeContentIndex(List<SettingCategory> cats) =>
      _safeIndex(cats, _contentIndex);

  void _clampCategoryIndexesIfNeeded(List<SettingCategory> cats) {
    if (cats.isEmpty) return;
    final safeSelectedIndex = _safeSelectedIndex(cats);
    final safeContentIndex = _safeContentIndex(cats);
    if (safeSelectedIndex == _selectedIndex &&
        safeContentIndex == _contentIndex) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _selectedIndex = safeSelectedIndex;
        _contentIndex = safeContentIndex;
        _categorySwitchGeneration++;
      });
      _selectedIndexNotifier.value = safeSelectedIndex;
    });
  }

  void _applyInitialScreenId() {
    if (_initialScreenApplied || !mounted) return;
    final screenId = widget.initialScreenId;
    if (screenId == null || screenId.isEmpty) return;
    final cats = _categories;
    final idx = cats.indexWhere((c) => c.screenId == screenId);
    if (idx < 0) return;
    _initialScreenApplied = true;
    if (idx != _selectedIndex || idx != _contentIndex) {
      setState(() {
        _selectedIndex = idx;
        _contentIndex = idx;
      });
      _selectedIndexNotifier.value = idx;
    }
  }

  void _pruneFcVisitedScreenIds(List<SettingCategory> cats) {
    final ids = cats.map((c) => c.screenId).toSet();
    _fcVisitedScreenIds.removeWhere((id) => !ids.contains(id));
  }

  /// 4G 数传：子页首次进入时按 manifest 分批按名拉参。
  void _maybeRequestDtuScreenParams(String screenId, int mavType) {
    if (ConnectionService().currentType != ConnectionType.dtuCloud) return;
    if (!FcSettingsParamManifest.shouldAutoLoadOnVisit(screenId)) return;
    final provider = _telemetryProviderForDispose ??
        Provider.of<TelemetryProvider>(context, listen: false);
    if (!provider.isConnected) return;
    if (provider.dtuFullParameterCacheReady) return;
    provider.requestFcScreenParameters(screenId, mavType: mavType);
  }

  void _scheduleActiveCategoryParamRequest({int? expectedMavType}) {
    if (!mounted) return;
    if (ConnectionService().currentType != ConnectionType.dtuCloud) return;
    final cats = _categories;
    if (cats.isEmpty) return;
    final category = cats[_safeContentIndex(cats)];
    final provider = _telemetryProviderForDispose ??
        Provider.of<TelemetryProvider>(context, listen: false);
    final mavType = provider.telemetryData.mavType;
    if (expectedMavType != null && expectedMavType != mavType) return;
    final requestKey = '${category.screenId}:$mavType';
    if (_lastDtuParamLoadKey == requestKey ||
        _pendingDtuParamLoadKey == requestKey) {
      return;
    }
    _pendingDtuParamLoadKey = requestKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pendingDtuParamLoadKey != requestKey) return;
      _pendingDtuParamLoadKey = null;
      final currentCats = _categories;
      if (currentCats.isEmpty) return;
      final currentCategory = currentCats[_safeContentIndex(currentCats)];
      final currentProvider = _telemetryProviderForDispose ??
          Provider.of<TelemetryProvider>(context, listen: false);
      if (currentCategory.screenId != category.screenId ||
          currentProvider.telemetryData.mavType != mavType) {
        return;
      }
      _lastDtuParamLoadKey = requestKey;
      _maybeRequestDtuScreenParams(category.screenId, mavType);
    });
  }

  /// 右侧子页：[IndexedStack] + 懒构建；子页按 [mavType] 区分 [ValueKey]，机型切换后重建内容。
  /// 使用 [Selector] 订阅 mavType，勿在 [LayoutBuilder] 子树内对 [State.context] 使用 [BuildContext.select]（会触发 Provider 断言）。
  Widget _buildCategoryIndexedStack() {
    return Selector<TelemetryProvider, int>(
      selector: (_, p) => p.telemetryData.mavType,
      builder: (context, mavType, __) {
        final cats = _categories;
        if (cats.isEmpty) return const SizedBox.shrink();
        _pruneFcVisitedScreenIds(cats);
        _clampCategoryIndexesIfNeeded(cats);
        final safeIndex = _safeContentIndex(cats);
        _scheduleActiveCategoryParamRequest(expectedMavType: mavType);

        return FcSettingsUiScope(
          hideSectionTitles: true,
          child: IndexedStack(
            index: safeIndex,
            sizing: StackFit.expand,
            children: List<Widget>.generate(cats.length, (i) {
              final c = cats[i];
              final screenId = c.screenId;
              final isActive = i == safeIndex;

              if (!_fcVisitedScreenIds.contains(screenId) && !isActive) {
                return const SizedBox.shrink();
              }
              if (isActive) {
                _fcVisitedScreenIds.add(screenId);
              }

              final panel = RepaintBoundary(
                key: ValueKey<String>('fc_panel_${i}_${screenId}_$mavType'),
                child: _buildContentForCategory(
                  c,
                  isPanelActive: isActive,
                ),
              );

              final keepAlive = screenId == FcSettingsScreenId.quickSettings ||
                  screenId == FcSettingsScreenId.output;

              if (keepAlive) {
                return FcSettingsPanelSlot(
                  key: ValueKey<String>('fc_slot_${i}_$screenId'),
                  isActive: isActive,
                  builder: (_, __) => panel,
                );
              }

              if (!isActive) {
                return const SizedBox.shrink();
              }
              return panel;
            }),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isPhoneLayout = constraints.maxWidth < AppBreakpoints.phone;
          return SizedBox(
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            child: AgcFlatContainer(
              borderRadius: BorderRadius.zero,
              clipBehavior: Clip.hardEdge,
              backgroundColor: glass.surface,
              child: isPhoneLayout
                  ? _buildPhoneLayout()
                  : _buildDesktopLayout(constraints.maxWidth),
            ),
          );
        },
      ),
    );
  }

  Widget _buildDesktopLayout(double totalWidth) {
    return SizedBox(
      child: Stack(
        children: [
          Row(
            children: [
              _buildLeftPanel(totalWidth),
              Expanded(
                child: _buildRightContent(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPhoneLayout() {
    final cats = _categories;
    if (cats.isEmpty) return const SizedBox.shrink();
    final safeIndex = _safeSelectedIndex(cats);
    final category = cats[safeIndex];
    final ColorScheme glass = Theme.of(context).colorScheme;
    return SafeArea(
      child: Column(
        children: [
          Container(
            height: kToolbarHeight,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: glass.outlineVariant.withValues(alpha: 0.3),
                ),
              ),
            ),
            child: Row(
              children: [
                IconButton(
                  onPressed: () {
                    if (widget.onBack != null) {
                      widget.onBack!();
                    } else {
                      Navigator.pop(context);
                    }
                  },
                  icon: Icon(Icons.arrow_back, color: glass.onSurface),
                ),
                Expanded(
                  child: ValueListenableBuilder<int>(
                    valueListenable: _selectedIndexNotifier,
                    builder: (context, selectedIndex, _) {
                      final selectedCategory =
                          cats[_safeIndex(cats, selectedIndex)];
                      return Text(
                        selectedCategory.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: glass.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    },
                  ),
                ),
                IconButton(
                  tooltip: AppText.tr('分类', 'Category'),
                  onPressed: _openPhoneCategoryPicker,
                  icon: Icon(Icons.tune, color: glass.onSurface),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              children: [
                _buildCurrentAircraftBar(),
                Expanded(child: _buildCategoryIndexedStack()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 构建左侧导航面板
  Widget _buildLeftPanel(double totalWidth) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      width: _sidebarWidthFor(totalWidth),
      decoration: BoxDecoration(
        // 不设置背景色，使用父容器的背景色（与主菜单一致）
        border: Border(
          right: BorderSide(
            color: glass.outlineVariant.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
      ),
      child: Column(
        children: [
          // 标题栏
          _buildHeader(),
          // 菜单列表
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: _categories.length,
              itemBuilder: (context, index) {
                return _buildMenuItem(index);
              },
            ),
          ),
        ],
      ),
    );
  }

  void _handleSidebarBack() {
    if (widget.onBack != null) {
      widget.onBack!();
    } else {
      Navigator.pop(context);
    }
  }

  /// 构建标题栏
  Widget _buildHeader() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final title = AppLocalizations.of(context)!.flightControlSettings;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: title,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: _handleSidebarBack,
            icon: Icon(Icons.arrow_back, size: 18, color: glass.onSurface),
          ),
        ],
      ),
    );
  }

  /// 构建菜单项（扁平 AGC 风格：选中态左侧强调条 + selectedBackground）。
  Widget _buildMenuItem(int index) {
    final category = _categories[index];
    final ColorScheme glass = Theme.of(context).colorScheme;
    final accent = AgcPalette.flightControl;

    return ValueListenableBuilder<int>(
      valueListenable: _selectedIndexNotifier,
      builder: (context, selectedIndex, _) {
        final isSelected = selectedIndex == index;
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _handleCategorySelection(index),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? AgcPalette.selectedBackground(context)
                    : Colors.transparent,
                border: Border(
                  left: BorderSide(
                    color: isSelected ? accent : Colors.transparent,
                    width: 3,
                  ),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    category.icon,
                    color: isSelected ? accent : glass.onSurfaceVariant,
                    size: 20,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    category.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isSelected ? accent : glass.onSurfaceVariant,
                      fontSize: AgcType.micro,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.normal,
                      height: 1.1,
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

  void _handleCategorySelection(int index) {
    final cats = _categories;
    if (cats.isEmpty || index < 0 || index >= cats.length) return;
    final previousIndex = _safeContentIndex(cats);
    final previousCategory = cats[previousIndex];
    final newCategory = cats[index];
    final switchGeneration = ++_categorySwitchGeneration;
    _categorySwitchStopwatch?.stop();
    final switchStopwatch = PerformanceMonitor().startOperation();
    _categorySwitchStopwatch = switchStopwatch;
    if (newCategory.screenId == FcSettingsScreenId.quickSettings) {
      if (!_applyQuickSettingsTabOnNextOpen) {
        _quickSettingsTabIndex = 0;
      }
      _applyQuickSettingsTabOnNextOpen = false;
    }
    _selectedIndex = index;
    _selectedIndexNotifier.value = index;

    // 先让侧栏选中态完成一帧，再挂载可能很重的目标子页。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || switchGeneration != _categorySwitchGeneration) return;
      PerformanceMonitor().recordFcCategorySwitchPhase(
        phase: 'selection_first_frame',
        screenId: newCategory.screenId,
        duration: switchStopwatch.elapsed,
      );

      FocusScope.of(context).unfocus();
      if (_contentIndex != index) {
        setState(() => _contentIndex = index);
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || switchGeneration != _categorySwitchGeneration) return;
        PerformanceMonitor().recordFcCategorySwitchPhase(
          phase: 'content_first_frame',
          screenId: newCategory.screenId,
          duration: switchStopwatch.elapsed,
        );
        switchStopwatch.stop();
        if (identical(_categorySwitchStopwatch, switchStopwatch)) {
          _categorySwitchStopwatch = null;
        }
        _completeCategorySwitch(previousCategory, newCategory);
      });
    });
  }

  void _completeCategorySwitch(
    SettingCategory previousCategory,
    SettingCategory newCategory,
  ) {
    final outputTitle = AppLocalizations.of(context)!.output;
    if (previousCategory.title == outputTitle &&
        newCategory.title != outputTitle) {
      unawaited(_motorTestLifecycle.shutdownIfActive());
    }
    if (previousCategory.screenId == FcSettingsScreenId.failsafe &&
        newCategory.screenId != FcSettingsScreenId.failsafe) {
      _saveFailsafeParameters();
    } else if (previousCategory.screenId != FcSettingsScreenId.failsafe &&
        newCategory.screenId == FcSettingsScreenId.failsafe) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadFailsafeParameters();
      });
    }

    _scheduleActiveCategoryParamRequest();
  }

  Future<void> _openPhoneCategoryPicker() async {
    final selected = await showAgcCenterSheet<int>(
      context: context,
      scrollable: false,
      builder: (context) {
        final maxH = agcCenterSheetMaxHeight(context);
        final ColorScheme glass = Theme.of(context).colorScheme;
        return SizedBox(
          height: maxH,
          width: double.infinity,
          child: ListView.builder(
            itemCount: _categories.length,
            itemBuilder: (context, index) {
              final category = _categories[index];
              final selected = index == _selectedIndex;
              return ListTile(
                leading: Icon(category.icon, color: glass.onSurface),
                title: Text(category.title),
                trailing: selected ? const Icon(Icons.check) : null,
                onTap: () => Navigator.of(context).pop(index),
              );
            },
          ),
        );
      },
    );
    if (selected != null) {
      _handleCategorySelection(selected);
    }
  }

  /// 构建右侧主内容区
  Widget _buildRightContent() {
    final cats = _categories;
    if (cats.isEmpty) return const SizedBox.shrink();
    final category = cats[_safeSelectedIndex(cats)];

    return Container(
      // 不设置背景色，使用父容器的背景色（与主菜单一致）
      decoration: const BoxDecoration(),
      child: Column(
        children: [
          // 右侧标题栏
          _buildRightHeader(category.title),
          // 当前飞机（MAVLink 单连接多 ID 时展示并可选，与主界面逻辑一致）
          _buildCurrentAircraftBar(),
          // 内容区域：IndexedStack 保持已访问子页状态，避免切换时整页重复构建
          Expanded(
            child: _buildCategoryIndexedStack(),
          ),
        ],
      ),
    );
  }

  /// 飞控设置顶栏：当前飞机展示与选择（仅 MAVLink 且多台设备时显示，与主界面逻辑一致）
  Widget _buildCurrentAircraftBar() {
    return Selector<TelemetryProvider, _AircraftBarSelectorModel?>(
      selector: (context, p) {
        final cs = p.connectionService;
        if (cs.detectedProtocol != ProtocolType.mavlink &&
            cs.detectedProtocol != ProtocolType.mavlink2) {
          return null;
        }
        final known = p.knownDeviceIds;
        if (known.length < 2) return null;
        final (ovSys, ovComp) = p.missionTargetOverrideValues;
        return _AircraftBarSelectorModel(
          known: List<(int, int)>.from(known),
          ovSys: ovSys,
          ovComp: ovComp,
        );
      },
      builder: (context, model, child) {
        if (model == null) return const SizedBox.shrink();
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final ColorScheme glass = Theme.of(context).colorScheme;
        final dropdownValue = (model.ovSys > 0 || model.ovComp > 0)
            ? '${model.ovSys}_${model.ovComp}'
            : '0_0';
        final options = <String>['0_0'];
        for (final e in model.known) {
          if (e.$1 > 0 || e.$2 > 0) options.add('${e.$1}_${e.$2}');
        }
        if (!options.contains(dropdownValue)) options.add(dropdownValue);
        final displayLabel = dropdownValue == '0_0'
            ? _tf(AppText.ui('自动'), 'Auto')
            : dropdownValue.replaceFirst('_', ' / ');
        return RepaintBoundary(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(
                      color: glass.outlineVariant.withOpacity(0.3), width: 1)),
            ),
            child: Row(
              children: [
                Icon(Icons.flight_takeoff, size: 18, color: glass.onSurface),
                const SizedBox(width: 8),
                Text(_tf(AppText.tr('当前载具:', 'Current vehicle:'), 'Current aircraft:'),
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: 13)),
                const SizedBox(width: 8),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  offset: const Offset(0, 36),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AgcRadius.sm)),
                  color: glass.surfaceContainerHighest,
                  onSelected: (value) async {
                    final parts = value.split('_');
                    if (parts.length != 2) return;
                    final sys = int.tryParse(parts[0]) ?? 0;
                    final comp = int.tryParse(parts[1]) ?? 0;
                    await provider.setMissionTargetOverride(sys, comp);
                    if (mounted) setState(() {});
                  },
                  itemBuilder: (context) => options.map((key) {
                    final label = key == '0_0'
                        ? _tf(AppText.ui('自动（来自遥测）'), 'Auto (from telemetry)')
                        : key.replaceFirst('_', ' / ');
                    return PopupMenuItem(
                        value: key,
                        child:
                            Text(label, style: const TextStyle(fontSize: 13)));
                  }).toList(),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(displayLabel,
                            style: TextStyle(
                                color: glass.onSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.w500)),
                        const SizedBox(width: 4),
                        Icon(Icons.arrow_drop_down,
                            size: 20, color: glass.onSurface),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 构建右侧标题栏
  Widget _buildRightHeader(String title) {
    // 所有子项都不显示标题栏
    return const SizedBox.shrink();
  }

  /// 根据分类构建内容
  /// 使用类别标题而不是索引来判断，以支持动态显示/隐藏类别
  Widget _buildContentForCategory(
    SettingCategory category, {
    required bool isPanelActive,
  }) {
    // 性能取证：只在单页构建超过 30ms 时落盘一行，用于定位"切页卡顿"到底是
    // 哪一页、多贵。Release 下 debugPrint 被静默，所以走 CrashLogService
    // （与 fc_settings_open 同一份 crash.log），现场可直接回传。
    final sw = Stopwatch()..start();
    final built = _buildContentForCategoryImpl(
      category,
      isPanelActive: isPanelActive,
    );
    sw.stop();
    if (sw.elapsedMilliseconds >= 30) {
      CrashLogService.instance.recordEvent(
        'fc_page_build',
        '${category.screenId} ${sw.elapsedMilliseconds}ms '
            'active=$isPanelActive mavType=${_telemetryProviderForDispose?.telemetryData.mavType}',
      );
    }
    return built;
  }

  Widget _buildContentForCategoryImpl(
    SettingCategory category, {
    required bool isPanelActive,
  }) {
    final localizations = AppLocalizations.of(context)!;
    final screenId = category.screenId;

    if (FirmwarePluginRegistry.current.screenUiKind(screenId) ==
        FcScreenUiKind.dedicated) {
      switch (screenId) {
        case FcSettingsScreenId.armingCheck:
          return Px4ArmingSettings(setParameterSync: _setParameterSync);
        case FcSettingsScreenId.failsafe:
          return Px4FailsafeSettings(setParameterSync: _setParameterSync);
        case FcSettingsScreenId.quickSettings:
          return Px4QuickSettings(setParameterSync: _setParameterSync);
        case FcSettingsScreenId.serialPort:
          return Px4SerialSettings(setParameterSync: _setParameterSync);
        // PX4 专属页（与 ArduPilot 页面完全独立，不复用 AP 布局）
        case FcSettingsScreenId.overview:
          return Px4OverviewSettings(
            setParameterSync: _setParameterSync,
            onNavigateToScreen: _navigateToFcScreen,
          );
        case FcSettingsScreenId.calibration:
          return Px4CalibrationSettings(
            setParameterSync: _setParameterSync,
            isPanelActive: isPanelActive,
          );
        case FcSettingsScreenId.output:
          return Px4OutputSettings(setParameterSync: _setParameterSync);
        case FcSettingsScreenId.mode:
          return Px4ModeSettings(setParameterSync: _setParameterSync);
        case FcSettingsScreenId.power:
          return Px4PowerSettings(setParameterSync: _setParameterSync);
        case FcSettingsScreenId.pid:
          return Px4PidSettings(setParameterSync: _setParameterSync);
        case FcSettingsScreenId.gps:
          return Px4GpsSettings(setParameterSync: _setParameterSync);
        case FcSettingsScreenId.droneCan:
          return Px4DroneCanSettings(setParameterSync: _setParameterSync);
        case FcSettingsScreenId.allParameters:
          return Px4AllParamsSettings(setParameterSync: _setParameterSync);
      }
    }

    // 概况
    if (category.title == localizations.overview) {
      return _buildOverviewSettings();
    }
    // 飞控校准
    if (category.title == localizations.flightControlCalibration) {
      return CalibrationSettings(
        setParameterSync: _setParameterSync,
        isPanelActive: isPanelActive,
      );
    }
    // 快速设置
    if (category.title == localizations.quickSettings) {
      return QuickSettings(
        setParameterSync: _setParameterSync,
        saveParametersToEeprom: _saveParametersToEepromNow,
        isPanelActive: isPanelActive,
        initialTabIndex: _quickSettingsTabIndex,
        initialAction: isPanelActive ? widget.initialAction : null,
      );
    }
    // Port
    if (category.title == localizations.port(0)) {
      return _buildSerialPortSettings();
    }
    // 输出
    if (category.title == localizations.output) {
      return OutputSettings(
        motorTestLifecycle: _motorTestLifecycle,
        isSettingsCategoryActive: isPanelActive,
        outputTabIndex: kOutputMotorTestUiEnabled ? _outputTabIndex : 0,
        onTabChanged: (index) {
          setState(() {
            _outputTabIndex = index;
          });
        },
        setParameterSync: _setParameterSync,
        servoInputControllers: _servoInputControllers,
        servoInputFocusNodes: _servoInputFocusNodes,
        servoFunctions: _servoFunctions,
        isMotorTestEnabled: _isMotorTestEnabled,
        motorValues: _motorValues,
        allMotorValue: _allMotorValue,
        onMotorTestEnabledChanged: (value) {
          setState(() {
            _isMotorTestEnabled = value;
          });
        },
        onMotorValuesChanged: (index, value) {
          setState(() {
            if (index == -1) {
              _allMotorValue = value;
              // 动态扩展数组以支持更多电机（最多16个）
              // 使用索引赋值而不是add，避免固定长度列表问题
              for (int i = 0; i < 16; i++) {
                if (i >= _motorValues.length) {
                  _motorValues.add(0.0);
                }
                _motorValues[i] = value;
              }
            } else {
              // 确保数组足够大（使用索引赋值）
              while (_motorValues.length <= index) {
                _motorValues.add(0.0);
              }
              _motorValues[index] = value;
            }
          });
        },
        onAllMotorValueChanged: (value) {
          setState(() {
            _allMotorValue = value;
            // 动态扩展数组以支持更多电机（最多16个）
            while (_motorValues.length < 16) {
              _motorValues.add(0.0);
            }
            // 注意：实际更新的电机数量由OutputSettings内部根据配置决定
            // 这里我们只是确保数组足够大
            for (int i = 0; i < _motorValues.length; i++) {
              _motorValues[i] = value;
            }
          });
        },
      );
    }
    // 模式
    if (category.title == localizations.mode) {
      return ModeSettings(
        setParameterSync: _setParameterSync,
      );
    }
    // 失控设置
    if (category.title == localizations.failsafeSettings) {
      return FailsafeSettings(
        setParameterSync: _setParameterSync,
        failsafeInputControllers: _failsafeInputControllers,
        failsafeInputFocusNodes: _failsafeInputFocusNodes,
        failsafeInputFocusNodesAdded: _failsafeInputFocusNodesAdded,
        localFsGcsEnable: _localFsGcsEnable,
        lastSyncedFsGcsEnable: _lastSyncedFsGcsEnable,
        failsafeLocalParameters: _failsafeLocalParameters,
        onLocalFsGcsEnableChanged: (value) {
          setState(() {
            _localFsGcsEnable = value;
          });
        },
        onLastSyncedFsGcsEnableChanged: (value) {
          setState(() {
            _lastSyncedFsGcsEnable = value;
          });
        },
        onFailsafeLocalParametersChanged: (key, value) {
          setState(() {
            _failsafeLocalParameters?[key] = value;
          });
        },
        loadFailsafeParameters: _loadFailsafeParameters,
      );
    }
    // 解锁检查设置
    if (category.title == localizations.armingCheck) {
      return ArmingCheckSettings(
        setParameterSync: _setParameterSync,
      );
    }
    // 电源设置
    if (category.title == localizations.powerSettings) {
      return PowerSettings(
        setParameterSync: _setParameterSync,
      );
    }
    // RTK / NTRIP（Windows）
    if (category.title == localizations.rtkNtripMenu) {
      return RtkPlatformBinding.instance.buildSettingsPanel(
        embeddedInFlightControl: true,
        onBack: () {
          if (!mounted) return;
          final loc = AppLocalizations.of(context)!;
          final idx = _categories.indexWhere((c) => c.title == loc.overview);
          _handleCategorySelection(idx >= 0 ? idx : 0);
        },
      );
    }
    // PID设置
    if (category.title == localizations.pidSettings) {
      return PidSettings(
        setParameterSync: _setParameterSync,
      );
    }
    // OSD
    if (category.title == 'OSD') {
      return OsdSettings(
        setParameterSync: _setParameterSync,
        onOpenVideoTransmitterSettings: _openQuickSettingsVideoTransmission,
      );
    }
    // Drone ID（无人机识别码）
    if (category.title == localizations.droneId) {
      return DroneIdSettings(
        setParameterSync: _setParameterSync,
      );
    }
    // DroneCAN
    if (category.title == localizations.droneCan) {
      return ChangeNotifierProvider<DronecanProvider>(
        create: (_) => DronecanProvider(),
        child: DronecanSettings(setParameterSync: _setParameterSync),
      );
    }
    // 直升机设置：仅在快速设置中显示，不在侧边栏显示

    // 全部参数
    if (category.title == localizations.allParameters) {
      return ParameterSettings(
        setParameterSync: _setParameterSync,
      );
    }
    // HW ID（硬件信息）
    if (category.screenId == FcSettingsScreenId.hwid) {
      return const HwidSettings();
    }

    // 默认：未实现的界面
    return Center(
      child: Text(
        'Settings page not implemented: ${category.title}',
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }

  // ============================================
  // 以下方法已迁移到独立的子文件，不再使用
  // ============================================
  // 已迁移到 lib/screens/flight_control_settings/quick_settings.dart
  // 已迁移到 lib/screens/flight_control_settings/pid_settings.dart
  // 已迁移到 lib/screens/flight_control_settings/output_settings.dart
  // 已迁移到 lib/screens/flight_control_settings/mode_settings.dart
  // 已迁移到 lib/screens/flight_control_settings/failsafe_settings.dart
  // 已迁移到 lib/screens/flight_control_settings/power_settings.dart
  // 已迁移到 lib/screens/flight_control_settings/calibration_settings.dart
  // 已迁移到 lib/screens/flight_control_settings/osd_settings.dart
  // 已迁移到 lib/screens/flight_control_settings/parameter_settings.dart
  // ============================================

  void _navigateToFcScreen(String screenId) {
    final idx = _categories.indexWhere((c) => c.screenId == screenId);
    if (idx >= 0) {
      _handleCategorySelection(idx);
    }
  }

  /// 从 OSD 等页面跳转到「快速设置 → 图传设置」。
  void _openQuickSettingsVideoTransmission() {
    setState(() {
      _quickSettingsTabIndex = kQuickSettingsVideoTransmissionTabIndex;
      _applyQuickSettingsTabOnNextOpen = true;
    });
    _navigateToFcScreen(FcSettingsScreenId.quickSettings);
  }

  /// 构建概况页面（完全参考QGC界面）
  Widget _buildOverviewSettings() {
    return OverviewSettings(
      getCompassDeviceName: _getCompassDeviceName,
      onNavigateToScreen: _navigateToFcScreen,
    );
  }

  /// 构建串口设置内容（参考MP源码，表格布局）
  Widget _buildSerialPortSettings() {
    return SerialPortSettings(
      setParameterSync: _setParameterSync,
    );
  }

  static bool _isFailsafeParamKey(String key) {
    final k = key.toUpperCase();
    return k.startsWith('FS_') ||
        k.startsWith('BATT_FS_') ||
        k.startsWith('BATT2_FS_') ||
        k.startsWith('BATT_LOW_') ||
        k.startsWith('BATT_CRT_') ||
        k.startsWith('BATT2_LOW_') ||
        k.startsWith('BATT2_CRT_') ||
        k == 'THR_FAILSAFE' ||
        k == 'THR_FS_VALUE' ||
        k == 'THR_FS_ACTION' ||
        k.startsWith('FS_GCS') ||
        k.startsWith('FS_BATT') ||
        k.startsWith('AFS_') ||
        k.startsWith('RTL_') ||
        k == 'FRAME_CLASS' ||
        k == 'ARMING_CHECK';
  }

  dynamic _lookupParameterCaseInsensitive(
      Map<String, dynamic> parameters, String paramName) {
    try {
      final key = parameters.keys.firstWhere(
        (k) => k.toString().toUpperCase() == paramName.toUpperCase(),
      );
      return parameters[key];
    } catch (_) {
      return null;
    }
  }

  bool _paramValuesEqual(dynamic a, dynamic b) {
    if (a == null || b == null) return a == b;
    if (a is num && b is num) return a.toDouble() == b.toDouble();
    return a == b;
  }

  /// 加载失控设置参数到本地缓存
  void _loadFailsafeParameters() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final mavType = provider.telemetryData.mavType;

    _failsafeLocalParameters = {};

    for (final name in FcSettingsParamManifest.forScreen(
        FcSettingsScreenId.failsafe, mavType)) {
      final value = _lookupParameterCaseInsensitive(parameters, name);
      if (value != null) {
        _failsafeLocalParameters![name] = value;
      }
    }

    for (final entry in parameters.entries) {
      final key = entry.key.toString();
      if (!_isFailsafeParamKey(key)) continue;
      _failsafeLocalParameters!.putIfAbsent(key, () => entry.value);
    }

    if (mounted) {
      setState(() {});
    }
  }

  /// 更新失控设置本地参数（用于在界面中修改参数时更新本地缓存）
  /// 注意：不调用setState，避免频繁刷新。子组件使用StatefulBuilder管理本地状态
  void _updateFailsafeLocalParameter(String paramName, dynamic value) {
    if (_failsafeLocalParameters != null) {
      _failsafeLocalParameters![paramName] = value;
      // 不调用setState，让子组件通过StatefulBuilder的setLocalState来更新UI
    }
  }

  /// 保存失控设置参数到飞控（退出界面时的备份保存）
  /// 注意：现在所有参数在修改时已立即保存到飞控，此方法作为双重保险
  Future<void> _saveFailsafeParameters() async {
    if (_failsafeLocalParameters == null) return;

    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (!provider.isConnected) {
      debugPrint('⚠️ [失控设置] 未连接，无法保存参数');
      return;
    }

    final connectionService = ConnectionService();
    final currentParameters = provider.parameters;
    int savedCount = 0;

    // 保存所有修改的参数（与当前飞控参数比较，如果不同则保存）
    // 这样可以确保即使某些参数保存失败，退出时也能重新保存
    for (final entry in _failsafeLocalParameters!.entries) {
      final paramName = entry.key;
      final paramValue = entry.value;
      if (paramValue == null) continue;

      final currentValue =
          _lookupParameterCaseInsensitive(currentParameters, paramName);

      // 仅当本地缓存与飞控当前值不一致时才备份写入（避免用旧缓存覆盖刚写入的值）
      if (!_paramValuesEqual(currentValue, paramValue)) {
        final numValue = paramValue is num
            ? paramValue.toDouble()
            : double.tryParse(paramValue.toString());
        if (numValue == null) continue;
        final success = await _setParameterSync(paramName, numValue);
        if (success) {
          savedCount++;
          debugPrint(
              '💾 [失控设置] 备份保存参数: $paramName = $paramValue (当前值: $currentValue)');
        }
      }
    }

    // 如果有参数被保存，延迟后保存到EEPROM（确保参数写入完成）
    if (savedCount > 0) {
      await Future.delayed(const Duration(milliseconds: 500));

      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      final eepromSuccess = await MavlinkCommandBuilder.saveParametersToEeprom(
        connectionService,
        targetSystem,
        targetComponent,
      );

      if (eepromSuccess) {
        debugPrint('✅ [失控设置] 退出时保存参数到EEPROM命令已发送');
        debugPrint('ℹ️ [失控设置] 如果命令被拒绝(result=2)，这是正常的');
        debugPrint('ℹ️ [失控设置] 参数已经保存在RAM中，重启飞控时会自动写入EEPROM');
      } else {
        debugPrint('❌ [失控设置] 退出时保存参数到EEPROM命令发送失败');
        debugPrint('ℹ️ [失控设置] 但参数已经保存在RAM中，重启飞控时会自动写入EEPROM');
      }

      if (mounted) {
        CustomAlert.showSuccess(context,
            'Failsafe parameters saved ($savedCount parameters)\nParameters were written to RAM and will be saved to EEPROM on flight controller reboot',
            duration: const Duration(seconds: 4));
      }
    }
  }

  /// 获取罗盘设备名称
  String _getCompassDeviceName(int deviceId) {
    // 设备ID是32位整数，设备类型在第16-23位（8位）
    // 参考Mission Planner的Device.DeviceStructure定义：devtype = (devid >> 16) & 0xFF
    final deviceType = (deviceId >> 16) & 0xFF;

    // 根据设备类型返回型号名称（参考Mission Planner的compass_type枚举）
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
    return _tf(
        '${AppText.ui('未知 (0x')}${deviceType.toRadixString(16).toUpperCase().padLeft(2, '0')}${')'}',
        'Unknown (0x${deviceType.toRadixString(16).toUpperCase().padLeft(2, '0')})');
  }

  /// 解析加速度计校准步骤信息
  void _parseAccelCalibrationStep(String originalText, String alertText) {
    int? step;
    String stepMessage = '';

    // 尝试从消息中提取步骤号
    // 格式可能是: "step 1", "步骤 1", "calibration step 1", "place on side 1" 等
    final stepPatterns = [
      RegExp(r'step\s*(\d+)', caseSensitive: false),
      RegExp(r'步骤\s*(\d+)', caseSensitive: false),
      RegExp(r'calibration\s*step\s*(\d+)', caseSensitive: false),
      RegExp(r'place\s*on\s*side\s*(\d+)', caseSensitive: false),
      RegExp(r'position\s*(\d+)', caseSensitive: false),
      RegExp(r'(\d+)\s*of\s*\d+', caseSensitive: false), // "1 of 6"
      RegExp(r'(\d+)\s*/\s*\d+', caseSensitive: false), // "1/6"
    ];

    for (final pattern in stepPatterns) {
      final match = pattern.firstMatch(alertText);
      if (match != null) {
        step = int.tryParse(match.group(1) ?? '0');
        break;
      }
    }

    // 如果没有找到步骤号，尝试从消息中推断方向
    if (step == null) {
      // 检查是否包含方向信息（ArduPilot常见的STATUSTEXT消息格式）
      if (alertText.contains('level') ||
          alertText.contains('水平') ||
          alertText.contains('flat') ||
          alertText.contains('on its back') ||
          alertText.contains('back side')) {
        step = 0;
        stepMessage = 'Place the vehicle level (front side up)';
      } else if (alertText.contains('front') ||
          alertText.contains('正面') ||
          alertText.contains('on its front') ||
          alertText.contains('front side')) {
        // 注意：正面朝上和水平放置都是step 0
        step = 0;
        stepMessage = 'Place the vehicle front side up';
      } else if (alertText.contains('back') ||
          alertText.contains('背面') ||
          alertText.contains('on its back') ||
          alertText.contains('back side') ||
          alertText.contains('upside down') ||
          alertText.contains('倒置')) {
        step = 5; // 根据QGC源码：背面朝下（倒置）是第6步（索引5）
        stepMessage = 'Place the vehicle upside down (back side down)';
      } else if (alertText.contains('left') ||
          alertText.contains('左侧') ||
          alertText.contains('on its left') ||
          alertText.contains('left side')) {
        step = 1; // 根据QGC源码：左侧朝下是第2步（索引1）
        stepMessage = 'Place the vehicle with left side down';
      } else if (alertText.contains('right') ||
          alertText.contains('右侧') ||
          alertText.contains('on its right') ||
          alertText.contains('right side')) {
        step = 2; // 根据QGC源码：右侧朝下是第3步（索引2）
        stepMessage = 'Place the vehicle with right side down';
      } else if (alertText.contains('nose') ||
          alertText.contains('机头') ||
          alertText.contains('forward') ||
          alertText.contains('on its nose') ||
          alertText.contains('nose up') ||
          alertText.contains('nose down')) {
        // 需要区分机头朝上还是朝下
        if (alertText.contains('nose up') ||
            alertText.contains('nose pointing up') ||
            alertText.contains('pointing up')) {
          step = 4; // 根据QGC源码：机头朝上是第5步（索引4）
          stepMessage = 'Place the vehicle nose up';
        } else if (alertText.contains('nose down') ||
            alertText.contains('nose pointing down') ||
            alertText.contains('pointing down')) {
          step = 3; // 根据QGC源码：机头朝下是第4步（索引3）
          stepMessage = 'Place the vehicle nose down';
        } else {
          // 默认假设是机头朝上
          step = 4;
          stepMessage = 'Place the vehicle nose up';
        }
      } else if (alertText.contains('tail') ||
          alertText.contains('机尾') ||
          alertText.contains('backward') ||
          alertText.contains('on its tail')) {
        step = 6;
        stepMessage = 'Place the vehicle tail up';
      } else if (alertText.contains('hold') ||
          alertText.contains('保持') ||
          alertText.contains('wait') ||
          alertText.contains('等待')) {
        // 保持当前步骤
        if (_accelCalibrationStep > 0) {
          step = _accelCalibrationStep;
          stepMessage = _getAccelCalibrationStepMessage(step);
        }
      }
    }

    // 如果找到了步骤号，获取对应的说明
    if (step != null && stepMessage.isEmpty) {
      stepMessage = _getAccelCalibrationStepMessage(step);
    }

    // 如果仍然没有消息，使用原始文本（但过滤掉一些无关信息）
    if (stepMessage.isEmpty && originalText.isNotEmpty) {
      // 如果原始文本看起来像是校准步骤消息，直接使用
      if (originalText.length < 100 &&
          (originalText.toLowerCase().contains('place') ||
              originalText.toLowerCase().contains('hold') ||
              originalText.toLowerCase().contains('position'))) {
        stepMessage = originalText;
      } else if (step != null) {
        // 如果有步骤号但没有消息，使用默认消息
        stepMessage = _getAccelCalibrationStepMessage(step);
      }
    }

    // 检测"放置到位"确认消息的关键词
    // 当飞控检测到位置正确时，会发送这些消息，此时应该将当前步骤标记为完成（绿色）
    final messageLower = stepMessage.isNotEmpty
        ? stepMessage.toLowerCase()
        : originalText.toLowerCase();
    final alertTextLower = alertText.toLowerCase();
    final isPositionDetected = messageLower.contains('position detected') ||
        messageLower.contains('position ok') ||
        messageLower.contains('position confirmed') ||
        messageLower.contains('detected') ||
        messageLower.contains('检测到') ||
        messageLower.contains('位置确认') ||
        messageLower.contains('已检测到') ||
        messageLower.contains('stable') ||
        messageLower.contains('稳定') ||
        messageLower.contains('hold still') ||
        messageLower.contains('保持静止') ||
        alertTextLower.contains('position detected') ||
        alertTextLower.contains('position ok') ||
        alertTextLower.contains('detected') ||
        alertTextLower.contains('检测到') ||
        alertTextLower.contains('stable') ||
        alertTextLower.contains('稳定');

    // 使用addPostFrameCallback延迟setState，避免在build过程中调用
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {
          // 如果检测到"放置到位"确认消息，将当前步骤标记为完成（绿色）
          if (isPositionDetected &&
              _accelCalibrationStep >= 0 &&
              _accelCalibrationStep < 7) {
            _accelCalibrationStepCompleted[_accelCalibrationStep] = true;
            debugPrint(
                '✅ [ACCEL_CAL] 步骤$_accelCalibrationStep已检测到位置，标记为完成（绿色）');
            // 启用"下一步"按钮，允许用户继续
            _canConfirmCurrentStep = true;
          }

          // 如果检测到新的步骤，标记前一个步骤为已完成（按照QGC方式）
          if (step != null && step != _accelCalibrationStep) {
            // 标记前一个步骤为已完成
            if (_accelCalibrationStep >= 0 && _accelCalibrationStep < 7) {
              _accelCalibrationStepCompleted[_accelCalibrationStep] = true;
            }
            _accelCalibrationStep = step;
            _accelCalibrationStepMessage = stepMessage;
            // 检测到新步骤时，如果包含确认关键词，启用"下一步"按钮
            final newMessageLower = stepMessage.toLowerCase();
            if (newMessageLower.contains('press') ||
                newMessageLower.contains('ok') ||
                newMessageLower.contains('确认') ||
                newMessageLower.contains('ready') ||
                newMessageLower.contains('准备') ||
                newMessageLower.contains('any key') ||
                newMessageLower.contains('key') ||
                newMessageLower.contains('place vehicle')) {
              _canConfirmCurrentStep = true;
              debugPrint('📋 [ACCEL_CAL] 步骤$step可以确认: $stepMessage');
            } else {
              _canConfirmCurrentStep = false;
            }
          } else if (step != null) {
            // 即使步骤号相同，也要更新步骤消息，并检查是否可以确认
            _accelCalibrationStep = step;
            _accelCalibrationStepMessage = stepMessage;
            final sameStepMessageLower = stepMessage.toLowerCase();
            if (sameStepMessageLower.contains('press') ||
                sameStepMessageLower.contains('ok') ||
                sameStepMessageLower.contains('确认') ||
                sameStepMessageLower.contains('ready') ||
                sameStepMessageLower.contains('准备') ||
                sameStepMessageLower.contains('any key') ||
                sameStepMessageLower.contains('key') ||
                sameStepMessageLower.contains('place vehicle')) {
              _canConfirmCurrentStep = true;
              debugPrint('📋 [ACCEL_CAL] 步骤$step可以确认（步骤未变化）: $stepMessage');
            }
          } else {
            // 如果没有解析出步骤号，但消息包含确认关键词，也启用按钮
            // 这适用于 "Place vehicle level and press any key." 这种情况
            if (messageLower.contains('press') ||
                messageLower.contains('ok') ||
                messageLower.contains('确认') ||
                messageLower.contains('ready') ||
                messageLower.contains('准备') ||
                messageLower.contains('any key') ||
                messageLower.contains('key') ||
                messageLower.contains('place vehicle')) {
              _canConfirmCurrentStep = true;
              debugPrint(
                  '📋 [ACCEL_CAL] 未解析出步骤号，但消息包含确认关键词，启用按钮: $stepMessage');
            }
          }
        });
      }
    });
  }

  /// 获取加速度计校准步骤消息
  String _getAccelCalibrationStepMessage(int step) {
    switch (step) {
      case 0:
        return 'Place the vehicle level (front side up)';
      case 1:
        return 'Place the vehicle with left side down';
      case 2:
        return 'Place the vehicle with right side down';
      case 3:
        return 'Place the vehicle nose down';
      case 4:
        return 'Place the vehicle nose up';
      case 5:
        return 'Place the vehicle upside down (back side down)';
      case 6:
        return 'Place the vehicle tail up';
      default:
        return 'Place the vehicle as instructed';
    }
  }

  /// 构建校准模式选择按钮
  Widget _buildCalibrationModeButton(String mode, bool isSelected) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () {
        if (!_isAccelCalibrating) {
          setState(() {
            _accelCalibrationMode = mode;
            _accelCalibrationStatus = AppText.ui('未开始');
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
              : glass.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected
                ? AgcStatus.warning
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Text(
          mode,
          style: TextStyle(
            color: isSelected ? AgcStatus.warning : glass.onSurfaceVariant,
            fontSize: AgcType.bodySmall,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  /// 获取校准步骤的摆放姿态描述（用于网格卡片显示）
  String _getAccelCalibrationStepDescription(int step) {
    // 根据ArduPilot 6面校准标准顺序（QGC源码），返回简短的摆放姿态描述
    switch (step) {
      case 0:
        return 'Front up';
      case 1:
        return 'Left side down';
      case 2:
        return 'Right side down';
      case 3:
        return 'Nose down';
      case 4:
        return 'Nose up';
      case 5:
        return 'Back side down';
      default:
        return 'Not completed';
    }
  }

  /// 构建6面校准图形化网格（按照QGC方式）
  Widget _build6FaceCalibrationGrid() {
    // 6个步骤的方向定义（按照QGC的顺序）
    // 步骤0: 水平放置（正面朝上）
    // 步骤1: 机头朝上
    // 步骤2: 机头朝下
    // 步骤3: 倒置（背面朝下）
    // 步骤4: 右侧朝下（右滚90度）
    // 步骤5: 左侧朝下（左滚90度）

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 2x3网格布局（缩小版）
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 6,
            mainAxisSpacing: 6,
            childAspectRatio: 2.0, // 缩小一半：从1.0改为2.0（宽度是高度的2倍，即高度缩小一半）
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
    // 确定当前步骤的状态
    bool isCompleted = stepIndex < _accelCalibrationStepCompleted.length
        ? _accelCalibrationStepCompleted[stepIndex]
        : false;
    bool isCurrent = _isAccelCalibrating && _accelCalibrationStep == stepIndex;

    // 确定边框颜色和状态文本
    Color borderColor;
    String statusText;
    Color statusColor;

    // 获取当前步骤的摆放姿态描述
    String stepDescription = _getAccelCalibrationStepDescription(stepIndex);

    if (isCompleted) {
      borderColor = AgcStatus.success;
      statusText = 'Completed';
      statusColor = AgcStatus.success;
    } else if (isCurrent) {
      borderColor = AgcStatus.warning;
      statusText = stepDescription; // 显示摆放姿态
      statusColor = AgcStatus.warning;
    } else {
      borderColor = AgcStatus.danger;
      statusText = stepDescription; // 显示摆放姿态
      statusColor = AgcStatus.danger;
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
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
            // 飞机示意图（3D飞机图标）
            Flexible(
              child: Center(
                child: _buildAirplaneIcon(stepIndex),
              ),
            ),
            const SizedBox(height: 4),
            // 状态文本（增大字体）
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

  /// 构建2D飞机图标（使用QGC的图片资源）
  /// 根据ArduPilot 6面校准标准顺序，使用对应的QGC图片
  /// 参考QGC源码：APMSensorsComponentController.cc 中的 _handleCmdLongAccelcalVehiclePos 函数
  Widget _buildAirplaneIcon(int stepIndex) {
    // ArduPilot 6面校准标准顺序（根据QGC源码）：
    // 步骤0: ACCELCAL_VEHICLE_POS_LEVEL (正面朝上/水平) -> accel_down.png（与机头朝下图片互换）
    // 步骤1: ACCELCAL_VEHICLE_POS_LEFT (左侧朝下) -> accel_left.png
    // 步骤2: ACCELCAL_VEHICLE_POS_RIGHT (右侧朝下) -> accel_right.png
    // 步骤3: ACCELCAL_VEHICLE_POS_NOSEDOWN (机头朝下) -> accel_front.png（与正面朝上图片互换）
    // 步骤4: ACCELCAL_VEHICLE_POS_NOSEUP (机头朝上) -> accel_back.png（与背面朝下图片互换）
    // 步骤5: ACCELCAL_VEHICLE_POS_BACK (背面朝下/倒置) -> accel_up.png（与机头朝上图片互换）
    String imagePath;
    switch (stepIndex) {
      case 0: // 正面朝上（水平放置）- 使用机头朝下的图片
        imagePath = 'assets/images/calibration/accel_down.png';
        break;
      case 1: // 左侧朝下
        imagePath = 'assets/images/calibration/accel_left.png';
        break;
      case 2: // 右侧朝下
        imagePath = 'assets/images/calibration/accel_right.png';
        break;
      case 3: // 机头朝下 - 使用正面朝上的图片
        imagePath = 'assets/images/calibration/accel_front.png';
        break;
      case 4: // 机头朝上 - 与背面朝下图片互换
        imagePath = 'assets/images/calibration/accel_back.png';
        break;
      case 5: // 背面朝下（倒置） - 与机头朝上图片互换
        imagePath = 'assets/images/calibration/accel_up.png';
        break;
      default:
        imagePath = 'assets/images/calibration/accel_down.png';
        break;
    }

    return Image.asset(
      imagePath,
      width: 120, // 放大一倍：从60改为120
      height: 120, // 放大一倍：从60改为120
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        // 如果图片加载失败，显示一个占位符
        return Container(
          width: 120, // 放大一倍：从60改为120
          height: 120, // 放大一倍：从60改为120
          decoration: BoxDecoration(
            color: AgcSpaceColors.textTertiary.withOpacity(0.3),
            borderRadius: BorderRadius.circular(AgcRadius.xs),
          ),
          child: const Icon(
            Icons.flight,
            color: Colors.white,
            size: 60, // 放大一倍：从30改为60
          ),
        );
      },
    );
  }

  /// 解析罗盘校准步骤信息
  void _parseCompassCalibrationStep(String originalText, String alertText) {
    debugPrint('🔍 [COMPASS_CAL] ========== 解析校准步骤信息 ==========');
    debugPrint('🔍 [COMPASS_CAL] 原始文本: "$originalText"');
    debugPrint('🔍 [COMPASS_CAL] 小写文本: "$alertText"');
    debugPrint('🔍 [COMPASS_CAL] 当前步骤: $_compassCalibrationStep');

    int? step;
    String stepMessage = '';

    // 尝试从消息中提取步骤号
    final stepPatterns = [
      RegExp(r'step\s*(\d+)', caseSensitive: false),
      RegExp(r'步骤\s*(\d+)', caseSensitive: false),
      RegExp(r'(\d+)\s*of\s*\d+', caseSensitive: false),
      RegExp(r'(\d+)\s*/\s*\d+', caseSensitive: false),
    ];

    debugPrint('🔍 [COMPASS_CAL] 尝试使用正则表达式提取步骤号...');
    for (int i = 0; i < stepPatterns.length; i++) {
      final pattern = stepPatterns[i];
      final match = pattern.firstMatch(alertText);
      if (match != null) {
        final stepStr = match.group(1) ?? '0';
        step = int.tryParse(stepStr);
        debugPrint(
            '🔍 [COMPASS_CAL] 正则表达式${i + 1}匹配成功: 步骤号=$step (从"$stepStr"解析)');
        break;
      }
    }

    if (step == null) {
      debugPrint('🔍 [COMPASS_CAL] 正则表达式未匹配到步骤号，尝试从关键词推断...');
    }

    // 如果没有找到步骤号，尝试从消息中推断方向
    if (step == null) {
      if (alertText.contains('horizontal') ||
          alertText.contains('水平') ||
          alertText.contains('yaw') ||
          alertText.contains('rotate horizontally')) {
        step = 1;
        stepMessage = 'Rotate the vehicle horizontally 360° (Yaw axis)';
        debugPrint('🔍 [COMPASS_CAL] 关键词匹配: horizontal/yaw -> 步骤1');
      } else if (alertText.contains('vertical') ||
          alertText.contains('垂直') ||
          alertText.contains('roll') ||
          alertText.contains('pitch') ||
          alertText.contains('rotate vertically')) {
        step = 2;
        stepMessage = 'Rotate the vehicle vertically 360° (Roll/Pitch axis)';
        debugPrint('🔍 [COMPASS_CAL] 关键词匹配: vertical/roll/pitch -> 步骤2');
      } else if (alertText.contains('rotate') || alertText.contains('旋转')) {
        // 默认第一步
        if (_compassCalibrationStep == 0) {
          step = 1;
          stepMessage = 'Rotate the vehicle horizontally 360° (Yaw axis)';
          debugPrint('🔍 [COMPASS_CAL] 关键词匹配: rotate/旋转，当前步骤=0 -> 步骤1');
        } else {
          step = 2;
          stepMessage = 'Rotate the vehicle vertically 360° (Roll/Pitch axis)';
          debugPrint('🔍 [COMPASS_CAL] 关键词匹配: rotate/旋转，当前步骤>0 -> 步骤2');
        }
      } else if (alertText.contains('hold') ||
          alertText.contains('保持') ||
          alertText.contains('wait') ||
          alertText.contains('等待')) {
        // 保持当前步骤
        if (_compassCalibrationStep > 0) {
          step = _compassCalibrationStep;
          stepMessage = _getCompassCalibrationStepMessage(step);
          debugPrint(
              '🔍 [COMPASS_CAL] 关键词匹配: hold/保持 -> 保持当前步骤$_compassCalibrationStep');
        } else {
          debugPrint('🔍 [COMPASS_CAL] 关键词匹配: hold/保持，但当前步骤=0，无法保持');
        }
      } else {
        debugPrint('⚠️ [COMPASS_CAL] 未匹配到任何已知关键词');
      }
    }

    // 如果找到了步骤号，获取对应的说明
    if (step != null && stepMessage.isEmpty) {
      stepMessage = _getCompassCalibrationStepMessage(step);
      debugPrint('🔍 [COMPASS_CAL] 使用步骤说明生成器: 步骤=$step -> "$stepMessage"');
    }

    // 如果仍然没有消息，使用原始文本
    if (stepMessage.isEmpty && originalText.isNotEmpty) {
      if (originalText.length < 100) {
        stepMessage = originalText;
        debugPrint('🔍 [COMPASS_CAL] 使用原始文本作为步骤消息: "$stepMessage"');
      } else if (step != null) {
        stepMessage = _getCompassCalibrationStepMessage(step);
        debugPrint('🔍 [COMPASS_CAL] 原始文本过长，使用步骤说明: "$stepMessage"');
      } else {
        debugPrint(
            '⚠️ [COMPASS_CAL] 无法生成步骤消息: step=$step, originalText长度=${originalText.length}');
      }
    }

    debugPrint('🔍 [COMPASS_CAL] 解析结果: step=$step, stepMessage="$stepMessage"');

    // 使用addPostFrameCallback延迟setState，避免在build过程中调用
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final oldStep = _compassCalibrationStep;
        final oldMessage = _compassCalibrationStepMessage;
        setState(() {
          if (step != null) {
            _compassCalibrationStep = step;
          }
          if (stepMessage.isNotEmpty) {
            _compassCalibrationStepMessage = stepMessage;
          }
        });
        if (oldStep != _compassCalibrationStep ||
            oldMessage != _compassCalibrationStepMessage) {
          debugPrint(
              '✅ [COMPASS_CAL] 步骤状态已更新: step $oldStep -> $_compassCalibrationStep, message "$oldMessage" -> "$_compassCalibrationStepMessage"');
        } else {
          debugPrint('ℹ️ [COMPASS_CAL] 步骤状态未变化');
        }
      }
    });

    debugPrint('🔍 [COMPASS_CAL] ========== 解析完成 ==========');
  }

  /// 获取罗盘校准步骤说明
  String _getCompassCalibrationStepMessage(int step) {
    switch (step) {
      case 1:
        return 'Rotate the vehicle horizontally 360° (Yaw axis) at a steady speed for about 10-20 seconds';
      case 2:
        return 'Rotate the vehicle vertically 360° (Roll/Pitch axis) at a steady speed for about 10-20 seconds';
      default:
        return 'Rotate the vehicle as instructed';
    }
  }

  /// 构建罗盘信息行
  Widget _buildCompassInfoRow(String label, String value) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
        ),
        Text(
          value,
          style: TextStyle(
              color: glass.onSurface,
              fontSize: 11,
              fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  /// 构建罗盘参数行
  Widget _buildCompassParameterRow(String paramName, String value) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          paramName,
          style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
        ),
        Text(
          value,
          style: TextStyle(
              color: glass.onSurface,
              fontSize: 11,
              fontWeight: FontWeight.w500),
        ),
      ],
    );
  }

  /// 开始遥控校准（参考QGC实现）
  void _startRcCalibration(TelemetryProvider provider) {
    // 确认对话框（参考QGC实现）
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            return Text(localizations.startRcCalibration);
          },
        ),
        content: Text(_tf(
          AppText.ui('请按以下步骤进行校准：\n\n') +
              AppText.ui('1. 将所有摇杆移动到最小位置（MIN）\n') +
              AppText.ui('2. 将所有摇杆移动到最大位置（MAX）\n') +
              AppText.ui('3. 将所有摇杆移动到中位（TRIM）\n') +
              AppText.ui('4. 确认所有通道均已校准后，点击“保存校准”\n\n') +
              AppText.ui('注意：校准时请缓慢移动摇杆，确保每个位置都被正确记录。'),
          'Please follow these steps to calibrate:\n\n'
              '1. Move all sticks to minimum position (MIN)\n'
              '2. Move all sticks to maximum position (MAX)\n'
              '3. Move all sticks to trim/mid position (TRIM)\n'
              '4. Ensure all channels are calibrated, then click "Save Calibration"\n\n'
              'Note: move sticks slowly during calibration to ensure each position is recorded correctly.',
        )),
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
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _doStartRcCalibration(provider);
            },
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.startCalibration);
              },
            ),
          ),
        ],
      ),
    );
  }

  /// 执行开始遥控校准（参考QGC实现）
  /// 校准顺序：1=油门最小，2=油门最大，3=偏航最小，4=偏航最大，
  ///           5=俯仰最小，6=俯仰最大，7=横滚最小，8=横滚最大，
  ///           9=其他通道最小，10=其他通道最大
  void _doStartRcCalibration(TelemetryProvider provider) {
    setState(() {
      _isRcCalibrating = true;
      _rcCalibrationStep = 1; // 从步骤1开始（油门最小）
      // _rcCalibrationStatus = _getCalibrationStepDescription();
      // 初始化校准值（参考QGC：重置所有校准值，从极值开始记录）
      // 通道1-4（摇杆通道）：min初始化为最大值，max初始化为最小值，这样任何实际值都能更新它们
      // 通道5-16：默认使用1000-2000范围，只有用户拨动后才记录实际值
      final rcChannels = provider.telemetryData.rcChannels;
      for (int i = 0; i < 16; i++) {
        if (i < 4) {
          // 通道1-4（摇杆通道）：初始化为极值，确保任何实际值都能更新
          _rcCalibrationMin[i] = 2000; // 初始化为最大值，确保任何实际值都能更新它
          _rcCalibrationMax[i] = 1000; // 初始化为最小值，确保任何实际值都能更新它
        } else {
          // 通道5-16：默认使用1000-2000范围
          _rcCalibrationMin[i] = 1000;
          _rcCalibrationMax[i] = 2000;
        }
        // 记录初始值（用于判断通道5-16是否有拨动）
        if (rcChannels.isNotEmpty &&
            i < rcChannels.length &&
            rcChannels[i] > 0) {
          _rcCalibrationInitialValue[i] = rcChannels[i];
        } else {
          _rcCalibrationInitialValue[i] = 1500; // 默认中位值
        }
        _rcCalibrationTrim[i] = 1500; // 中位值默认1500
        _rcChannelCalibrated[i] = false; // 重置校准状态
        _rcChannelHasMoved[i] = false; // 重置拨动状态（通道5-16）
      }
      // 重置步骤完成状态（8个摇杆校准步骤）
      _rcStepCompleted = List.filled(8, false);
    });

    // 取消之前的定时器
    _rcCalibrationTimer?.cancel();

    // 启动定时器，实时更新校准值（参考QGC：50ms更新一次，更流畅）
    _rcCalibrationTimer =
        Timer.periodic(const Duration(milliseconds: 50), (timer) {
      if (!_isRcCalibrating || !mounted) {
        timer.cancel();
        return;
      }

      final rcChannels = provider.telemetryData.rcChannels;
      bool updated = false;

      // 持续记录所有通道（1-16）的最大最小值，记录用户在校准期间达到过的所有极值
      // 移除1000-2000的限制，允许记录低于1000和高于2000的值
      for (int i = 0; i < 16; i++) {
        if (rcChannels.isEmpty || i >= rcChannels.length) continue;
        final value = rcChannels[i];
        if (value > 0) {
          if (i < 4) {
            // 通道1-4（摇杆通道）：持续更新最小值和最大值，记录所有达到过的极值
            if (value < _rcCalibrationMin[i]) {
              _rcCalibrationMin[i] = value;
              updated = true;
            }
            if (value > _rcCalibrationMax[i]) {
              _rcCalibrationMax[i] = value;
              updated = true;
            }
          } else {
            // 通道5-16：只有当用户拨动了通道（值明显偏离初始值）时才记录
            // 判断是否拨动：值偏离初始值超过50，或者值超出1000-2000范围
            final initialValue = _rcCalibrationInitialValue[i];
            final deviation = (value - initialValue).abs();
            final hasMoved = deviation > 50 || value < 1000 || value > 2000;

            if (hasMoved) {
              // 标记为已拨动
              if (!_rcChannelHasMoved[i]) {
                _rcChannelHasMoved[i] = true;
                // 首次拨动时，开始记录用户拨动的最小值和最大值
                // 如果值超出1000-2000范围，则更新对应的边界
                // 如果值在范围内，也更新min/max以记录用户拨动的范围
                if (value < _rcCalibrationMin[i]) {
                  _rcCalibrationMin[i] = value;
                }
                if (value > _rcCalibrationMax[i]) {
                  _rcCalibrationMax[i] = value;
                }
                updated = true;
              } else {
                // 已拨动过，持续更新最小值和最大值（记录用户拨动过程中达到的所有极值）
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
            // 如果没有拨动，保持默认的1000-2000范围（已在初始化时设置）
          }
        }
      }

      // 根据当前步骤确定要校准的摇杆通道（步骤1-8）
      // 注意：虽然所有通道都在持续记录极值，但步骤1-8用于UI提示和流程控制
      // 通道1-4的极值已经在上面持续记录，这里不需要单独处理

      // 检查当前步骤是否完成（仅检查步骤1-8）
      if (_rcCalibrationStep >= 1 && _rcCalibrationStep <= 8) {
        bool stepCompleted = _checkStepCompleted();
        if (stepCompleted && !_rcStepCompleted[_rcCalibrationStep - 1]) {
          _rcStepCompleted[_rcCalibrationStep - 1] = true;
          updated = true;
        }
      }

      if (updated) {
        setState(() {
          // 更新校准状态提示
          // final calibratedCount = _rcChannelCalibrated.where((calibrated) => calibrated).length;
          // if (calibratedCount == 16) {
          //   _rcCalibrationStatus = '所有通道已校准完成，可以保存校准结果';
          // } else {
          //   _rcCalibrationStatus = '已校准 $calibratedCount/16 个通道，请继续移动摇杆';
          // }
        });
      }
    });
  }

  /// 保存遥控校准（参考QGC实现）
  Future<void> _saveRcCalibration(TelemetryProvider provider) async {
    final connectionService = ConnectionService();
    if (!connectionService.isConnected) {
      CustomAlert.showError(context,
          _tf(AppText.ui('未连接飞控，无法保存校准'), 'Not connected, cannot save calibration'));
      return;
    }

    // 验证校准结果（参考QGC：检查每个通道是否已校准）
    final calibratedCount =
        _rcChannelCalibrated.where((calibrated) => calibrated).length;
    if (calibratedCount < 16) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.calibrationIncomplete);
            },
          ),
          content: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(
                _tf(
                    '${AppText.ui('当前仅校准了 ')}${calibratedCount}${AppText.ui('/16 个通道。\n\n')}' +
                        AppText.ui('建议：\n') +
                        AppText.ui('1. 继续拨动摇杆，记录全部通道的 MIN、MAX、TRIM\n') +
                        '2. 或点击“${localizations.cancel}”重新开始校准\n\n' +
                        AppText.ui('仍要保存当前校准结果吗？'),
                    'Only $calibratedCount/16 channels are calibrated.\n\n'
                        'Suggestions:\n'
                        '1. Continue moving sticks to record MIN, MAX and TRIM for all channels\n'
                        '2. Or click "${localizations.cancel}" to restart calibration\n\n'
                        'Do you still want to save current calibration results?'),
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
                  return Text(localizations.stillSave);
                },
              ),
            ),
          ],
        ),
      );

      if (confirmed != true) return;
    }

    // 确认对话框（显示每个通道的校准值）
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        // 构建通道校准值列表
        final List<Widget> channelInfo = [];
        for (int i = 0; i < 16; i++) {
          final min = _rcCalibrationMin[i];
          final max = _rcCalibrationMax[i];
          final trim = _rcCalibrationTrim[i];

          // 通道1-4：总是显示
          // 通道5-16：只有拨动了（min != max）才显示
          if (i < 4 || (min != max && min < max)) {
            channelInfo.add(
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  _tf('${AppText.ui('通道 ')}${i + 1}${AppText.ui('：最小=')}${min}${AppText.ui('，最大=')}${max}${AppText.ui('，中位=')}${trim}',
                      'Channel ${i + 1}: min=$min, max=$max, trim=$trim'),
                  style: TextStyle(
                    fontSize: AgcType.bodySmall,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            );
          }
        }

        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.confirmSave);
            },
          ),
          backgroundColor:
              isDark ? glass.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  calibratedCount == 16
                      ? _tf(AppText.ui('保存遥控校准结果？\n\n全部 16 个通道已完成校准。\n\n校准行程范围：'),
                          'Save RC calibration results?\n\nAll 16 channels are calibrated.\n\nCalibrated travel ranges:')
                      : _tf(
                          '${AppText.ui('保存遥控校准结果？\n\n注意：当前仅校准了 ')}${calibratedCount}${AppText.ui('/16 个通道。\n\n校准行程范围：')}',
                          'Save RC calibration results?\n\nNote: only $calibratedCount/16 channels are calibrated.\n\nCalibrated travel ranges:'),
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 8),
                ...channelInfo,
              ],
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
      // 保存每个通道的校准值（参考QGC：逐个设置参数，等待完成）
      int successCount = 0;
      int failCount = 0;

      for (int i = 0; i < 16; i++) {
        final channelNum = i + 1;
        final min = _rcCalibrationMin[i];
        final max = _rcCalibrationMax[i];
        final trim = _rcCalibrationTrim[i];

        // 对于通道1-4（摇杆通道），必须验证校准值合理性
        // 对于通道5-16（其他通道），如果用户没有拨动（min==max），则跳过，保持默认值
        if (i < 4) {
          // 摇杆通道：验证校准值合理性（参考QGC：确保MIN < TRIM < MAX）
          if (min < trim && trim < max && (max - min) > 100) {
            // 设置最小值
            final minSuccess =
                await _setParameterSync('RC${channelNum}_MIN', min.toDouble());
            await Future.delayed(const Duration(milliseconds: 100)); // 等待参数设置完成

            // 设置最大值
            final maxSuccess =
                await _setParameterSync('RC${channelNum}_MAX', max.toDouble());
            await Future.delayed(const Duration(milliseconds: 100));

            // 设置中位值
            final trimSuccess = await _setParameterSync(
                'RC${channelNum}_TRIM', trim.toDouble());
            await Future.delayed(const Duration(milliseconds: 100));

            if (minSuccess && maxSuccess && trimSuccess) {
              successCount++;
            } else {
              failCount++;
            }
          } else {
            failCount++;
            debugPrint(
                '⚠️ [RC_CAL] 通道$channelNum校准值不合理: MIN=$min, MAX=$max, TRIM=$trim');
          }
        } else {
          // 其他通道（5-16）：只有当用户拨动了（min != max）时才保存
          if (min != max && min < max && (max - min) > 50) {
            // 用户拨动了通道，保存校准值
            final minSuccess =
                await _setParameterSync('RC${channelNum}_MIN', min.toDouble());
            await Future.delayed(const Duration(milliseconds: 100));

            final maxSuccess =
                await _setParameterSync('RC${channelNum}_MAX', max.toDouble());
            await Future.delayed(const Duration(milliseconds: 100));

            final trimSuccess = await _setParameterSync(
                'RC${channelNum}_TRIM', trim.toDouble());
            await Future.delayed(const Duration(milliseconds: 100));

            if (minSuccess && maxSuccess && trimSuccess) {
              successCount++;
            } else {
              failCount++;
            }
          } else {
            // 用户没有拨动此通道，保持默认值，不保存
            debugPrint('ℹ️ [RC_CAL] 通道$channelNum未拨动，保持默认值');
          }
        }
      }

      // 等待所有参数设置完成
      await Future.delayed(const Duration(milliseconds: 500));

      if (!mounted) return;
      setState(() {
        _isRcCalibrating = false;
        _rcCalibrationStep = 0;
        // _rcCalibrationStatus = '';
        _rcCalibrationTimer?.cancel();
        _rcStepCompleted = [false, false, false];
      });

      if (failCount == 0) {
        CustomAlert.showSuccess(
            context,
            _tf('${AppText.ui('遥控校准已保存（')}${successCount}${AppText.ui(' 个通道）')}',
                'RC calibration saved ($successCount channels)'),
            duration: const Duration(seconds: 3));
      } else {
        CustomAlert.showWarning(
            context,
            _tf('${AppText.ui('遥控校准已保存（成功：')}${successCount}${AppText.ui('，失败：')}${failCount}${'）'}',
                'RC calibration saved (success: $successCount, failed: $failCount)'),
            duration: const Duration(seconds: 3));
      }
    } catch (e) {
      if (!mounted) return;
      CustomAlert.showError(
          context, _tf('${AppText.ui('保存校准失败：')}${e}', 'Failed to save calibration: $e'));
    }
  }

  /// 取消遥控校准（参考QGC实现）
  void _cancelRcCalibration() {
    // 确认对话框
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            return Text(localizations.cancelCalibration);
          },
        ),
        content: Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            return Text(localizations.confirmCancelCalibration);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.continueCalibration);
              },
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _doCancelRcCalibration();
            },
            child: Text(AppLocalizations.of(context)!.confirmCancel),
          ),
        ],
      ),
    );
  }

  /// 执行取消遥控校准
  void _doCancelRcCalibration() {
    _rcCalibrationTimer?.cancel();
    setState(() {
      _isRcCalibrating = false;
      _rcCalibrationStep = 0;
      // _rcCalibrationStatus = '';
      // 重置校准值
      _rcCalibrationMin = List.filled(16, 1000);
      _rcCalibrationMax = List.filled(16, 2000);
      _rcCalibrationTrim = List.filled(16, 1500);
      _rcCalibrationInitialValue = List.filled(16, 1500);
      _rcChannelHasMoved = List.filled(16, false);
      _rcChannelCalibrated = List.filled(16, false);
      _rcStepCompleted = List.filled(8, false);
    });
  }

  /// 获取当前通道的校准提示
  String _getCurrentChannelCalibrationHint(int channelIndex) {
    if (!_isRcCalibrating) return '';

    int? targetChannel;
    bool isMinStep = false;
    switch (_rcCalibrationStep) {
      case 1:
        targetChannel = 2;
        isMinStep = true;
        break;
      case 2:
        targetChannel = 2;
        isMinStep = false;
        break;
      case 3:
        targetChannel = 3;
        isMinStep = true;
        break;
      case 4:
        targetChannel = 3;
        isMinStep = false;
        break;
      case 5:
        targetChannel = 1;
        isMinStep = true;
        break;
      case 6:
        targetChannel = 1;
        isMinStep = false;
        break;
      case 7:
        targetChannel = 0;
        isMinStep = true;
        break;
      case 8:
        targetChannel = 0;
        isMinStep = false;
        break;
    }

    if (targetChannel == channelIndex) {
      return isMinStep ? 'Move to minimum' : 'Move to maximum';
    }
    return '';
  }

  /// 获取当前正在校准的通道名称
  String? _getCurrentCalibratingChannel() {
    switch (_rcCalibrationStep) {
      case 1:
      case 2:
        return 'throttle'; // 油门
      case 3:
      case 4:
        return 'yaw'; // 偏航
      case 5:
      case 6:
        return 'pitch'; // 俯仰
      case 7:
      case 8:
        return 'roll'; // 横滚
      case 9:
      case 10:
        return 'other'; // 其他通道
      default:
        return null;
    }
  }

  /// 获取校准步骤标题（已简化，主要提示在UI上）

  /// 检查当前步骤是否完成
  bool _checkStepCompleted() {
    final rcChannels = Provider.of<TelemetryProvider>(context, listen: false)
        .telemetryData
        .rcChannels;
    if (rcChannels.isEmpty) return false;

    switch (_rcCalibrationStep) {
      case 1: // 油门最小
        if (rcChannels.length > 2) {
          final value = rcChannels[2];
          return value > 0 && value < 1100; // 接近最小值
        }
        return false;
      case 2: // 油门最大
        if (rcChannels.length > 2) {
          final value = rcChannels[2];
          return value > 0 && value > 1900; // 接近最大值
        }
        return false;
      case 3: // 偏航最小
        if (rcChannels.length > 3) {
          final value = rcChannels[3];
          return value > 0 && value < 1100;
        }
        return false;
      case 4: // 偏航最大
        if (rcChannels.length > 3) {
          final value = rcChannels[3];
          return value > 0 && value > 1900;
        }
        return false;
      case 5: // 俯仰最小
        if (rcChannels.length > 1) {
          final value = rcChannels[1];
          return value > 0 && value < 1100;
        }
        return false;
      case 6: // 俯仰最大
        if (rcChannels.length > 1) {
          final value = rcChannels[1];
          return value > 0 && value > 1900;
        }
        return false;
      case 7: // 横滚最小
        if (rcChannels.isNotEmpty) {
          final value = rcChannels[0];
          return value > 0 && value < 1100;
        }
        return false;
      case 8: // 横滚最大
        if (rcChannels.isNotEmpty) {
          final value = rcChannels[0];
          return value > 0 && value > 1900;
        }
        return false;
      default:
        return false;
    }
  }

  /// 检查是否可以进入下一步
  bool _canProceedToNextStep() {
    if (_rcCalibrationStep < 1 || _rcCalibrationStep > 8) return false;
    return _rcStepCompleted[_rcCalibrationStep - 1];
  }

  /// 进入下一个校准步骤
  void _nextRcCalibrationStep(TelemetryProvider provider) {
    if (_rcCalibrationStep < 8) {
      setState(() {
        _rcCalibrationStep++;
        // _rcCalibrationStatus = _getCalibrationStepDescription();
      });
    } else {
      // 步骤8完成，进入保存阶段（通道5-16已在后台自动记录）
      setState(() {
        _rcCalibrationStep = 9; // 标记为完成
        // _rcCalibrationStatus = '所有摇杆已校准完成，通道5-16已自动记录，可以保存校准结果';
      });
    }
  }

  /// 获取已校准的通道数量（参考QGC实现）
  /// 判断标准：最小值 < 中位值 < 最大值，且范围合理（> 100）

  /// 构建模式选择单选按钮（参考QGC实现）
  Widget _buildModeRadioButton({
    required int mode,
    required String label,
    required String description,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isSelected = _rcMode == mode;
    return InkWell(
      onTap: () {
        setState(() {
          _rcMode = mode;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color:
              isSelected ? AgcStatus.info.withOpacity(0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected
                ? AgcStatus.info
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? AgcStatus.info : glass.onSurfaceVariant,
                  width: 2,
                ),
                color: isSelected ? AgcStatus.info : Colors.transparent,
              ),
              child: isSelected
                  ? Icon(
                      Icons.check,
                      size: 12,
                      color: Theme.of(context).colorScheme.onPrimary,
                    )
                  : null,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                        color: glass.onSurface,
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.micro,
                        height: 1.2),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建校准统计项（参考QGC实现）

  /// 监听校准状态（从AlertService获取COMMAND_ACK和STATUSTEXT消息）
  void _listenToCalibrationStatus(
      TelemetryProvider provider, String calibrationType) {
    // 使用Consumer在UI中监听AlertService的变化
    // 实际的状态更新会在_buildAccelerometerCalibration和_buildCompassCalibration中通过Consumer实现
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _telemetryProviderForDispose =
        Provider.of<TelemetryProvider>(context, listen: false);
  }

  /// 启动高频刷新定时器（优化：降低刷新频率，避免性能问题）
  void _startHighFrequencyRefresh() {
    _highFrequencyRefreshTimer?.cancel();
    // 优化：从16ms改为200ms（5fps），大幅减少setState调用频率
    // 这样可以避免Flutter消息队列积压和ANR问题
    // 对于遥控通道显示，5fps已经足够流畅（与备份工程保持一致）
    _highFrequencyRefreshTimer =
        Timer.periodic(const Duration(milliseconds: 200), (timer) {
      if (mounted && _selectedCalibrationType == 'rc') {
        // 使用scheduleMicrotask避免在build过程中调用setState
        scheduleMicrotask(() {
          if (mounted && _selectedCalibrationType == 'rc') {
            setState(() {
              _refreshCounter++; // 递增计数器以强制UI重建
            });
          } else {
            timer.cancel();
          }
        });
      } else {
        timer.cancel();
      }
    });
  }

  /// 停止高频刷新定时器
  void _stopHighFrequencyRefresh() {
    _highFrequencyRefreshTimer?.cancel();
    _highFrequencyRefreshTimer = null;
  }

  @override
  void dispose() {
    CrashLogService.instance.recordEvent('fc_settings_close', 'dispose');
    PerformanceMonitor()
        .stopScenario(PerformanceMonitor.scenarioFcSettingsOpen);
    FlightControlSettingsScope.isVisible.value = false;
    FlightControlSettingsScope.calibrationActive.value = false;
    FlightControlSettingsScope.isScrolling.value = false;
    _stopHighFrequencyRefresh();
    // 注意：dispose 阶段禁止通过 context 读取 Provider/Localizations。
    // 失控参数已在交互时即时写入，这里不再做依赖 context 的兜底保存，避免
    // "Looking up a deactivated widget's ancestor is unsafe." 断言。

    unawaited(_motorTestLifecycle.shutdownIfActive());

    // 性能优化：清理积压的 UI 更新。不得在 dispose 同步调用 notifyListeners（树锁定会断言）
    final tp = _telemetryProviderForDispose;
    if (tp != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        tp.flushPendingUiUpdates();
      });
    }

    // 清理抛飞设置控制器
    for (final controller in _launchSettingsControllers.values) {
      controller.dispose();
    }
    _launchSettingsControllers.clear();

    _calibrationTimeoutTimer?.cancel();
    _rebootMonitorTimer?.cancel();
    _eepromSaveTimer?.cancel();
    _metadataLoadTimer?.cancel();
    _pendingDtuParamLoadKey = null;
    _selectedIndexNotifier.dispose();
    _categorySwitchStopwatch?.stop();
    _categorySwitchStopwatch = null;
    _rcCalibrationTimer?.cancel();
    _stopHighFrequencyRefresh();
    _searchController.dispose();
    // 清理参数控制器和焦点节点
    for (final controller in _parameterControllers.values) {
      controller.dispose();
    }
    _parameterControllers.clear();
    for (final focusNode in _parameterFocusNodes.values) {
      focusNode.dispose();
    }
    _parameterFocusNodes.clear();
    // 清理失控设置和电源设置输入框控制器和焦点节点
    for (final controller in _failsafeInputControllers.values) {
      controller.dispose();
    }
    _failsafeInputControllers.clear();
    for (final focusNode in _failsafeInputFocusNodes.values) {
      focusNode.dispose();
    }
    _failsafeInputFocusNodes.clear();
    for (final controller in _powerInputControllers.values) {
      controller.dispose();
    }
    _powerInputControllers.clear();
    for (final focusNode in _powerInputFocusNodes.values) {
      focusNode.dispose();
    }
    _powerInputFocusNodes.clear();
    // 清理舵机设置输入框控制器和焦点节点
    for (final controller in _servoInputControllers.values) {
      controller.dispose();
    }
    _servoInputControllers.clear();
    for (final focusNode in _servoInputFocusNodes.values) {
      focusNode.dispose();
    }
    _servoInputFocusNodes.clear();
    for (final controller in _failsafeInputControllers.values) {
      controller.dispose();
    }
    _failsafeInputControllers.clear();
    for (final focusNode in _failsafeInputFocusNodes.values) {
      focusNode.dispose();
    }
    _failsafeInputFocusNodes.clear();
    for (final controller in _powerInputControllers.values) {
      controller.dispose();
    }
    _powerInputControllers.clear();
    for (final focusNode in _powerInputFocusNodes.values) {
      focusNode.dispose();
    }
    _powerInputFocusNodes.clear();
    super.dispose();
  }
}

/// 十字线绘制器（用于OSD预览）
class _CrosshairPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.3)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    // 绘制中心点
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      3,
      Paint()..color = Colors.white.withOpacity(0.5),
    );

    // 绘制水平虚线
    const dashWidth = 5.0;
    const dashSpace = 3.0;
    double startX = 0;
    while (startX < size.width) {
      canvas.drawLine(
        Offset(startX, size.height / 2),
        Offset(startX + dashWidth, size.height / 2),
        paint,
      );
      startX += dashWidth + dashSpace;
    }

    // 绘制垂直虚线
    double startY = 0;
    while (startY < size.height) {
      canvas.drawLine(
        Offset(size.width / 2, startY),
        Offset(size.width / 2, startY + dashWidth),
        paint,
      );
      startY += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}

/// 网格绘制器（用于OSD预览调试，可选）

/// 3D飞机绘制器（用于6面校准显示）
