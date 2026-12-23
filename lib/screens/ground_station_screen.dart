import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:ui';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'dart:math' as math;
import '../config/app_config.dart';
import '../config/app_breakpoints.dart';
import '../config/app_performance_hints.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc_center_sheet.dart';
import '../providers/telemetry_provider.dart';
import '../providers/telemetry_speed_unit_provider.dart';
import '../widgets/telemetry_hud/telemetry_hud_top_bar_config.dart';
import '../models/telemetry_data.dart';
import '../utils/coordinate_converter.dart'; // 坐标转换工具
import '../platform/windows_host_channel.dart';
import '../utils/agc_system_ui.dart';
import '../widgets/attitude_indicator_widget.dart';
import '../widgets/mp_style_attitude_display.dart';
import '../widgets/alert_history_button.dart';
import '../widgets/telemetry_vehicle_selector.dart';
import '../widgets/alert_bubble_overlay.dart';
import '../widgets/alert_history_panel_widget.dart';
import '../widgets/main_menu_panel.dart';
import '../widgets/settings_panel.dart';
import '../widgets/flight_mode_dialog.dart';
import '../widgets/lock_status_dialog.dart';
import '../firmware/firmware_capabilities.dart';
import '../firmware/firmware_plugin_registry.dart';
import 'connection_settings_screen.dart';
import 'system_settings_screen.dart';
import 'map_settings_screen.dart';
import 'telemetry_settings_screen.dart';
import 'interface_settings_screen.dart';
import 'virtual_joystick_settings_screen.dart';
import 'physical_joystick_settings_screen.dart';
import 'elrs_transmitter_settings_screen.dart';
import '../services/crsf_platform.dart';
import 'voice_settings_screen.dart';
import 'voice_control_screen.dart';
import '../widgets/guided_alt_input_dialog.dart';
import '../models/mission_alt_mode.dart';
import '../services/guided_move_service.dart';
import 'language_settings_screen.dart';
import 'ai_settings_screen.dart';
import 'about_screen.dart';
import 'flight_controller_manual_screen.dart';
import 'flight_record_screen.dart';
import 'more_data_screen.dart';
import 'analyze_tools_screen.dart';
import 'flight_control_settings_router_screen.dart';
import '../widgets/mission_planning/mission_planning_embedded.dart';
import '../widgets/ground_station_overlays.dart';
import '../widgets/telemetry_hud/telemetry_hud.dart';
import 'package:go_router/go_router.dart';
import '../widgets/mission_planning/mission_planning_layout.dart';
import 'video_settings_screen.dart';
import '../services/usb/usb_attach_service.dart';
import '../services/video/uvc_connect_service.dart';
import '../features/rtk/rtk_platform_binding.dart';
import 'remote_id_screen.dart';
import 'rid_scanner_screen.dart';
import 'uom_registration_screen.dart';
import 'flight_control_settings/firmware_update_settings.dart';
import 'login_screen.dart';
import 'account_profile_screen.dart';
import '../providers/auth_provider.dart';
import '../widgets/video_window_widget.dart';
import '../widgets/map_window_widget.dart';
import '../widgets/ground_station_main_map.dart';
import '../widgets/map_offline_status_control.dart';
import '../models/map_offline_mode.dart';
import '../services/network_status_service.dart';
import 'dart:convert' show jsonDecode;
import '../widgets/live_3d_viewer.dart';
import '../widgets/cached_network_image.dart';
import '../widgets/mission_map_embedded_layers.dart';
import '../protocol/mavlink_command_builder.dart';
import '../protocol/mavlink_data_decoder.dart'
    as mavlink_decoder; // 用于访问MAV_TYPE和MODE常量，使用别名避免冲突
import '../utils/vehicle_type_detector.dart';
import '../services/connection_service.dart'
    show ConnectionService, ConnectionStatus, ProtocolType, ConnectionType;
import '../services/dtu_gps_service.dart';
import '../services/dtu_gps_track_overlay.dart';
import '../utils/fc_gps_validity.dart';
import '../utils/sitl_connection_utils.dart';
import '../utils/map_navigation.dart';
import '../utils/map_tile_layers.dart';
import '../utils/map_geometry_limits.dart';
import '../providers/dtu_tracking_provider.dart';
import '../models/map_marker_type.dart';
import '../widgets/map_marker_type_icon.dart';
import 'dtu/dtu_tracking_shell_screen.dart';
import 'dtu_remote_assist_screen.dart';
import '../services/storage_service.dart';
import '../services/video/video_telemetry_link_service.dart';
import '../services/rid_nearby_scan_controller.dart';
import '../services/voice_control/voice_control_service.dart';
import '../services/voice_control/voice_command_parser.dart';
import '../services/voice_control/voice_command_executor.dart';
import '../services/voice_control/voice_control_preferences.dart';
import '../utils/custom_alert.dart';
import '../widgets/flight_compliance_reminder_dialog.dart';
import '../widgets/health_status_panel_widget.dart';
import '../services/ai_assistant/flight_controller_health_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../utils/statustext_dialog_helper.dart';
import '../config/app_theme.dart';
import '../utils/remote_id_arm_error_hints.dart';
import '../widgets/frosted_glass.dart';
import '../widgets/voice_wake_listening_pulse.dart';
import '../providers/ai_feature_provider.dart';
import '../providers/theme_provider.dart';
import '../widgets/ai_assistant_floating_window.dart';
import '../widgets/rid_aircraft_detail_sheet.dart';
import '../utils/performance_monitor.dart';
import '../utils/mobile_orientation_helper.dart';
import '../utils/flight_duration_tracker.dart';
import '../services/crash_log_service.dart';
import '../utils/app_text.dart';

class GroundStationScreen extends StatefulWidget {
  const GroundStationScreen({
    super.key,
    this.phoneTelemetryMode = false,
    this.initialOpenMissionPlanning = false,
    this.initialShowSitlSheet = false,
  });

  /// 手机 Hub 进入遥测：横屏全屏，左上角返回回 Hub。
  final bool phoneTelemetryMode;

  /// Hub / 深链进入时自动展开任务规划（航点）侧栏。
  final bool initialOpenMissionPlanning;

  /// 与 [initialOpenMissionPlanning] 联用：展开后弹出 SITL 任务仿真面板。
  final bool initialShowSitlSheet;

  @override
  State<GroundStationScreen> createState() => _GroundStationScreenState();
}

class _GroundStationScreenState extends State<GroundStationScreen>
    with WidgetsBindingObserver {
  bool get _lockGroundStationLandscape =>
      MobileOrientationHelper.isMobilePlatform;

  void _applyGroundStationLandscapeLock() {
    if (!_lockGroundStationLandscape) return;
    unawaited(MobileOrientationHelper.lockLandscapeForGroundStation());
  }

  final MapController _mapController = MapController();
  bool _isMapInitialized = false;
  bool _telemetryDepsInitialized = false;

  /// 避免在 build 中重复注册地图中心初始化的 post-frame 回调。
  bool _mapCenterInitPostFrameScheduled = false;
  AppLifecycleState? _lastLifecycleState; // 记录上次的生命周期状态
  bool _isRightPanelVisible = false;
  bool _isFlightModeSelectorVisible = false; // 飞行模式选择面板是否可见
  bool _isSettingsPanelVisible = false;
  bool _lastShownWasSettingsPanel = false; // 记住上次显示的是设置面板还是主菜单
  bool _isConnectionSettingsVisible = false;
  bool _isMapSettingsVisible = false; // 地图设置界面可见性
  bool _isTelemetrySettingsVisible = false; // 遥测设置界面可见性
  bool _isInterfaceSettingsVisible = false; // 界面设置界面可见性
  bool _isVirtualJoystickSettingsVisible = false; // 虚拟摇杆设置界面可见性
  bool _isPhysicalJoystickSettingsVisible = false; // 物理手柄设置界面可见性
  bool _isElrsTransmitterSettingsVisible = false; // ELRS 高频头（USB/CRSF）设置
  bool _isVoiceSettingsVisible = false; // 语音设置界面可见性
  bool _isVoiceControlVisible = false; // 语音控制（MAVLink 指令）
  bool _isLanguageSettingsVisible = false; // 语言设置界面可见性
  bool _isAISettingsVisible = false; // AI 设置界面可见性
  bool _isDtu4gSettingsVisible = false; // 4G 追踪（横屏侧栏）
  bool _isRemoteAssistVisible = false;
  ({String displayName, String deviceId})? _pendingRemoteDeviceOpen;
  bool _isDtuTrackingShellVisible = false; // 4G 追踪紧凑底栏（竖屏）
  Orientation? _dtuTrackingPlacement;
  bool _isAboutVisible = false; // 关于界面可见性
  bool _isFlightControllerManualVisible = false; // 飞控说明书界面可见性
  bool _isFlightRecordVisible = false; // 飞行记录界面可见性
  bool _isMoreDataVisible = false; // 更多数据界面可见性
  bool _isAnalyzeToolsVisible = false; // 分析工具界面可见性
  bool _isFlightControlSettingsVisible = false; // 飞控设置界面可见性
  bool _isMissionPlanningVisible = false; // 任务规划界面可见性
  /// 任务规划内右侧航点列表是否展开（收起列表时主界面应恢复右侧竖条、地平仪）。
  bool _isMissionPlanningSidePanelExpanded = true;
  bool _missionMapGesturesLocked = false;
  final GlobalKey<MissionPlanningEmbeddedState> _missionPlanningKey =
      GlobalKey<MissionPlanningEmbeddedState>();
  MissionMapEmbeddedLayersState? _missionMapEmbeddedLayerState;
  Timer? _missionPlanningTapTimer;
  LatLng? _pendingMissionPlanningTapPoint;

  bool _isVideoSettingsVisible = false; // 视频设置界面可见性
  String? _pendingUvcAttachDeviceId; // USB 视频设备插入后预选设备
  StreamSubscription<UsbAttachEvent>? _usbAttachSub;
  bool _isRtkNtripSettingsVisible = false; // RTK/NTRIP（仅 Windows 入口注册绑定）
  bool _isFirmwareUpdateVisible = false; // 升级固件界面可见性
  bool _isRemoteIdVisible = false; // 远程 ID（OpenDroneID GCS）界面可见性
  bool _isUomRegistrationVisible = false; // UOM 实名登记侧栏
  bool _isAIAssistantWindowVisible = false; // AI 助手悬浮窗口是否显示（全局）

  // 固件升级页：用于拦截“点地图关闭面板”的请求，复用返回的弹窗确认逻辑
  final FirmwareUpdateController _firmwareUpdateController =
      FirmwareUpdateController();

  // 使用 GlobalKey 确保 VideoWindowWidget 在导航时不被销毁，保持视频流运行
  final GlobalKey<VideoWindowWidgetState> _videoWindowKey = GlobalKey();
  bool _usbAttachDialogOpen = false;
  bool _isVideoFullscreen = false; // 视频是否全屏
  // ignore: unused_field
  bool _isVideoMinimized = false; // 视频是否Minimize（目前仅在回调中设置，用于跟踪状态）
  bool _isMapFullscreen = false; // 地图是否全屏
  bool _isMapMinimized = false; // 地图是否Minimize
  /// 当前是否有 [FlutterMap] 挂载在 [_mapController] 上（贴边最小化时无 Map）。
  bool get _isFlutterMapMountedForController {
    if (_is3DViewEnabled) return false;
    if (_isMapFullscreen || _isVideoFullscreen) {
      return !_isMapMinimized;
    }
    return true;
  }

  bool _is3DViewEnabled = false; // 主界面是否显示 3D 视图（否则为 2D 地图）
  bool _isVideoEnabled = false; // 视频开关是否启用（使用私有变量避免频繁setState）
  /// 法规提示关闭前不挂视频窗：GStreamer gst_init 会卡住 UI 并可能 abort。
  late bool _videoOverlayReady;
  bool _isUIOverlayVisible =
      true; // UI覆盖层（顶部状态栏、底部状态栏、右侧面板、地平仪）是否可见，全屏视频时可通过双击切换
  bool _isTelemetryHudSidePanelVisible = false;
  String _tg(String zh, String en) {
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    return isZh ? zh : en;
  }

  Timer? _videoEnabledCheckTimer; // 视频开关状态检查定时器
  bool get isVideoEnabled => _isVideoEnabled; // 公开的getter
  bool _isFollowingAircraft = true; // 地图跟随飞机
  double _maxObservedGroundSpeedMs = 0;
  TelemetryHudFlightStats? _cachedHudFlightStats;
  int _cachedHudFlightStatsRevision = -1;
  int _currentMapLayerType = AppConfig.defaultMapLayerType; // 当前地图图层类型
  MapSourceType _currentMapSource = MapSourceType.tianditu; // 当前地图源，默认天地图
  // 主地图是否叠加“已下载离线区域覆盖”图层
  bool _showOfflineCoverage = false;
  // 已下载区域缓存（用于覆盖图层），懒加载
  List<List<LatLng>>? _offlineCoveragePolygons;

  // 飞行轨迹点列表（2D 地图显示用，可能为 GCJ02）
  final List<LatLng> _flightPath = [];
  // 3D 用轨迹：WGS84 经纬度，与 _flightPath 一一对应
  final List<LatLng> _flightPathWgs84For3D = [];
  // 与 _flightPath 一一对应的相对高度（米），用于 3D 实时轨迹与地图贴图
  final List<double> _flightPathAltitudeM = [];

  // 地图跟随节流机制（避免频繁移动地图导致卡顿）；低性能模式下拉长间隔
  DateTime? _lastMapMoveTime;
  ThemeProvider? _themeProviderForLowPerf;
  LatLng? _homePosition; // 返航点位置
  /// 引导模式长按/右键选点（地图显示坐标系，与飞机图标一致）
  LatLng? _guidedMapPickPoint;

  /// 可变间隔的轨迹/跟随轮询（替代固定 200ms periodic）
  Timer? _flightPathUpdateTimer;

  /// 轨迹折线或 3D 路径几何变化时递增，用于局部刷新地图层。
  final ValueNotifier<int> _flightPathGeometryRevision = ValueNotifier<int>(0);

  /// DTU 定位/RID 等外部地图叠加变化时递增，避免根 [setState] 刷整屏。
  final ValueNotifier<int> _mapOverlayExternalRevision = ValueNotifier<int>(0);

  /// 任务规划嵌入地图层（航点/航线）几何变化时递增；避免 [MissionPlanningEmbedded] 每次写回任务时整页 [setState]。
  final ValueNotifier<int> _missionPlanningMapRevision = ValueNotifier<int>(0);

  // 用于获取按钮位置的GlobalKey
  final GlobalKey _lockButtonKey = GlobalKey();
  final GlobalKey _flightModeButtonKey = GlobalKey();
  final GlobalKey _bottomStatusBarKey = GlobalKey(); // 用于获取底部状态栏位置
  final GlobalKey _topStatusBarKey = GlobalKey(); // 用于获取顶部状态栏位置
  final GlobalKey _healthStatusButtonKey = GlobalKey(); // 用于获取健康状态按钮位置
  /// 历史报警展开态：用 [ValueNotifier] 避免 toggle 时 setState 重建整页地图。
  final ValueNotifier<bool> _alertHistoryExpanded = ValueNotifier(false);
  final GlobalKey _mainGroundStationMapKey = GlobalKey();
  LatLng _fixedMainMapInitialCenter = const LatLng(31.4139, 120.7263);
  Listenable? _mapFlutterOverlayListenable;
  bool _isHealthStatusExpanded = false; // 健康状态面板是否展开

  // 手机罗盘方向（度，0-360），PC端固定为0（上为北）
  // 注意：这个值只用于NWES标记的旋转，不影响航向刻度（0-360度）
  final ValueNotifier<double> _phoneBearingNotifier =
      ValueNotifier<double>(0.0);
  DateTime? _lastPhoneBearingNotifyAt;
  LatLng? _displayAircraftMapPoint;
  double? _displayAircraftYaw;
  bool? _displayAircraftFromDtu;
  String? _lastAircraftMarkerRawKey;
  StreamSubscription<MagnetometerEvent>? _magnetometerSubscription; // 磁力计数据订阅
  StreamSubscription<Position>? _phoneBearingPositionSubscription;
  StreamSubscription<ProtocolType>?
      _protocolDetectedSubscription; // 协议检测订阅（检测到 MSP 时自动进入飞控设置）
  bool _mspProbeDoneForSession = false; // 本连接周期内是否已做过 MSP 探测（断开后需重置）
  bool _mspProbeInProgress = false; // 防止重叠探测
  Timer? _mspProbeTimer; // 连接后周期检查，对协议未知时主动探测 MSP
  Timer? _mspAutoOpenFcSettingsTimer; // MSP 识别后延迟打开飞控设置，避免连接瞬间 UI 洪峰
  DateTime? _connectedSince; // 本次连接建立时间，用于延迟强制 MSP，避免 MAVLink 尚未识别就被覆盖
  VoidCallback? _dtuGpsListener;
  VoidCallback? _dtuTrackOverlayListener;

  // 速度平滑处理：保存上一次的有效速度值，避免在0和实际值之间跳动
  static const double _speedThreshold = 0.1; // 速度阈值（km/h），低于此值认为是无效数据

  // 遥测显示设置（用于底部状态栏：高度/速度的数值与图标）
  final StorageService _storageService = StorageService();
  AltitudeType _selectedAltitudeType = AltitudeType.relative; // 默认相对高度（对齐 MP）
  SpeedType _selectedSpeedType = SpeedType.ground; // 默认地速
  Color _trackLineColor = const Color(0xFF00FF00);
  double _trackLineStrokeWidth = 3.0;

  // 主界面布局（姿态球、底部状态栏）- 大小在界面设置调节，位置在主界面拖动
  // 主界面底部区域（姿态球+底部栏绑定）
  double _mainLayoutScale = 1.0; // 整体缩放 0.6~1.5
  double _mainLayoutBottom = 8.0; // 底部位置
  double _mainLayoutLeft = -1; // 水平位置，-1 表示居中
  int _attitudeIndicatorStyle = 2; // 0=经典默认 1=MP 2=HUD附图
  Timer? _mainLayoutPersistTimer;
  double? _lastPersistedLayoutScale;
  double? _lastPersistedLayoutBottom;
  double? _lastPersistedLayoutLeft;
  static const double _hudDragSlop = 6.0;
  Offset _mainLayoutDragStart = Offset.zero;
  double _mainLayoutDragStartBottom = 0;
  double _mainLayoutDragStartLeft = 0;
  double? _pinchStartScale;
  bool _hudPointerDragging = false;
  bool _hudPointerDidDrag = false;
  bool _hudScaleDidChange = false;
  int? _hudPointerId;
  ValueNotifier<double>? _mainLayoutScaleNotifier;
  ValueNotifier<double>? _mainLayoutBottomNotifier;
  ValueNotifier<double>? _mainLayoutLeftNotifier;

  /// MP 风格姿态块位置/缩放变化监听（避免拖动时每帧 [setState] 重建整页含地图）。
  late Listenable _mainLayoutMpBlockListenable;
  final ValueNotifier<int> _mpHudTelemetryRevision = ValueNotifier<int>(0);
  TelemetryProvider? _mpHudTelemetryProvider;
  String _lastMpHudPfdDigest = '';

  // 底部状态栏缓存：避免重复计算距离
  double? _cachedHomeDistance;
  double? _cachedFlightDistance;
  LatLng? _lastCachedHomePosition;
  List<LatLng>? _lastCachedFlightPath;
  LatLng? _lastCachedCurrentPosition;

  /// 上一帧的解锁状态，用于检测 解锁 时清空轨迹并重置已飞距离
  bool? _wasArmedForFlightPath;
  final FlightDurationTracker _flightDurationTracker = FlightDurationTracker();
  Timer? _flightDurationUiTimer;
  /// 仅刷新飞行时长 UI，避免每秒 setState 重建整页地图。
  final ValueNotifier<int> _flightDurationUiRevision = ValueNotifier<int>(0);
  bool _flightPathGeometryPendingDuringGesture = false;
  int _lastSyncedFlightTrailRevision = -1;

  /// 语音识别原文气泡（顶栏下 3 秒消失）
  Timer? _voiceSttBubbleTimer;
  Timer? _voicePartialBubbleThrottle;
  String? _voiceSttBubbleText;

  /// 合并首帧与 resumed 的同步，避免并行 [startListening] 触发 error_busy
  Timer? _voiceListenPrefSyncDebounce;
  DateTime? _lastVoiceSetupUserNotice;

  late final void Function(ParsedVoiceInput) _voiceParsedExecutionListener =
      _onVoiceParsedForGroundStationExecution;

  late final void Function(String) _voiceSttErrorListener = (msg) {
    if (VoiceControlService.messageImpliesRecognizerUnavailable(msg)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final loc = AppLocalizations.of(context);
        if (loc == null) return;
        StatustextDialogHelper.showVoiceControlSnackBarThrottled(
          loc.voiceRecognizerUnavailableAutoDisabled,
          isError: true,
        );
      });
      return;
    }
    StatustextDialogHelper.showVoiceControlSnackBarThrottled(
      msg,
      isError: true,
    );
  };

  late final void Function(String prefix, String normalizedUtterance)
      _voiceWakePrefixMismatchListener = (prefix, _) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = StatustextDialogHelper.maybeRootContext;
      final loc = ctx != null ? AppLocalizations.of(ctx) : null;
      if (loc == null) return;
      StatustextDialogHelper.showVoiceControlSnackBarThrottled(
        loc.voiceWakePrefixMismatch(prefix),
      );
    });
  };

  // 文件处理MethodChannel
  static const MethodChannel _fileChannel =
      MethodChannel('com.agc.groundcontrol/file_handler');
  String? _pendingFilePath; // 待处理的文件路径

  @override
  void initState() {
    super.initState();
    // 添加生命周期监听器
    WidgetsBinding.instance.addObserver(this);
    AgcSystemUi.applyImmersiveFullscreen();
    // 同步读取已保存的地图源/图层（main 已 init StorageService）
    _initMapPreferencesFromStorage();
    // 异步再校验一次，避免 prefs 延迟就绪
    _loadMapPreferences();
    // 加载遥测显示设置（高度/速度）
    _loadTelemetryDisplaySettings();
    _mainLayoutScaleNotifier = ValueNotifier<double>(1.0);
    _mainLayoutBottomNotifier = ValueNotifier<double>(8.0);
    _mainLayoutLeftNotifier = ValueNotifier<double>(-1);
    // 加载主界面布局设置（姿态球、底部状态栏）
    _loadMainLayoutSettings();
    _loadMainMap3dFromStorage();
    _mainLayoutScaleNotifier!.value = _mainLayoutScale;
    _mainLayoutBottomNotifier!.value = _mainLayoutBottom;
    _mainLayoutLeftNotifier!.value = _mainLayoutLeft;
    _mainLayoutMpBlockListenable = Listenable.merge([
      _mainLayoutScaleNotifier!,
      _mainLayoutBottomNotifier!,
      _mainLayoutLeftNotifier!,
    ]);
    _mapFlutterOverlayListenable = Listenable.merge([
      // 2026-11-30 G2-8：航迹 revision 已从此处移除。
      // 航迹 PolylineLayer 自己有 ListenableBuilder(_flightPathGeometryRevision)
      // （见 _buildMainMapFlutterOverlay），常驻挂载、独立重建；这里再监听
      // 会让整棵 overlay（两个 MarkerLayer + 任务图层）跟着 5Hz 白 rebuild。
      _mapOverlayExternalRevision,
      _missionPlanningMapRevision,
    ]);
    // 初始化手机罗盘方向（仅手机端）
    _initPhoneBearing();
    // 设置文件打开监听（仅Android）
    if (Platform.isAndroid) {
      _setupFileHandler();
      UsbAttachService.instance.start();
      _usbAttachSub = UsbAttachService.instance.onAttach.listen(
        _onUsbDeviceAttached,
      );
    }
    _bootstrapMainMapCenter();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scheduleNextFlightPathPoll();
      _scheduleMainMapTileRepaintKick();
      // 首帧立即同步：仅依赖 debounce 时，若 Timer 被频繁重置可能迟迟不执行
      voiceControlTrace(AppText.ui('地面站首帧：立即 _syncVoiceListeningFromPrefs'));
      unawaited(_syncVoiceListeningFromPrefs());
    });
    _dtuGpsListener = () {
      if (mounted) _bumpMapOverlayExternalRevision();
    };
    DtuGpsService().fixesNotifier.addListener(_dtuGpsListener!);
    _dtuTrackOverlayListener = () {
      if (!mounted) return;
      _bumpFlightPathGeometry();
      _bumpMapOverlayExternalRevision();
    };
    DtuGpsTrackOverlayController.instance
        .addListener(_dtuTrackOverlayListener!);
    if (widget.phoneTelemetryMode) {
      _isRightPanelVisible = false;
    }
    _applyGroundStationLandscapeLock();
    // Windows 上 gst_init 会扫插件并可能 abort；任何模式都先不挂视频窗。
    _videoOverlayReady = false;
    // 加载视频开关状态
    _loadVideoEnabledState();
    // 启动视频开关状态监听
    _startVideoEnabledListener();
    // 启动时恢复数传 / OpenIPC / QGC 式 UDP AutoConnect
    _autoStartTelemetryLink();
    // 延迟检查Apply更新（不阻塞启动）；法规温馨提示仅在进入遥测全屏时展示。
    if (widget.phoneTelemetryMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_runTelemetryEntryFlow().then((_) {
          if (mounted) unawaited(_applyInitialLaunchIntent());
        }));
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _videoOverlayReady = true);
        unawaited(_applyInitialLaunchIntent());
      });
    }
    VoiceControlService.instance.recognizedSpeechDisplay
        .addListener(_onVoiceRecognitionDisplayChanged);
    VoiceControlService.instance
        .addParsedInputListener(_voiceParsedExecutionListener);
    VoiceControlService.instance.addErrorListener(_voiceSttErrorListener);
    VoiceControlService.instance
        .addWakePrefixMismatchListener(_voiceWakePrefixMismatchListener);
    // 监听协议检测：连接后若识别为 MSP（被动或 forceDetectedProtocol），延迟自动进入飞控设置
    _protocolDetectedSubscription = ConnectionService()
        .onProtocolDetectedStream
        .listen((ProtocolType protocol) {
      if (protocol != ProtocolType.msp || !mounted) return;
      _scheduleMspAutoOpenFlightControlSettings();
    });
    // 连接后若协议一直为 unknown（MSP 设备常不主动发数据），主动探测 MSP；延迟 5 秒再开始周期探测，避免串口刚连上时 MAVLink 尚未识别就被误判为 MSP（先给协议检测器时间收到 HEARTBEAT）
    final mspProbeDelay = AppPerformanceHints.lowPerformanceMode
        ? const Duration(seconds: 8)
        : const Duration(seconds: 5);
    _mspProbeTimer = Timer(mspProbeDelay, () {
      if (!mounted) return;
      _mspProbeTimer?.cancel();
      _mspProbeTimer =
          Timer.periodic(const Duration(seconds: 2), _onMspProbeTick);
    });
  }

  static const String _prefMainMap3dEnabled = 'main_map_3d_view_enabled';
  static const String _prefUserExplicitMainMap3d =
      'user_explicitly_enabled_main_map_3d';

  Future<void> _loadMainMap3dFromStorage() async {
    try {
      if (!_storageService.isInitialized) {
        await _storageService.init();
      }
      if (!mounted) return;
      var v = _storageService.getBool(_prefMainMap3dEnabled, false);
      // Windows 桌面不因持久化偏好自动进入 3D：WebView2 初始化可能导致进入遥测即闪退。
      if (v && !kIsWeb && Platform.isWindows) {
        v = false;
      }
      setState(() => _is3DViewEnabled = v);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onThemeForLowPerfChanged();
      });
    } catch (_) {}
  }

  Future<void> _enableMainMap3dView(BuildContext context) async {
    final isEn =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'en';
    if (!kIsWeb && Platform.isWindows) {
      final supported = await Live3DViewer.isPlatformSupported();
      if (!mounted) return;
      if (!supported) {
        CustomAlert.showWarning(
          context,
          isEn
              ? '3D view requires WebView2 Runtime (Windows).'
              : AppText.ui('3D 视图需要安装 WebView2 Runtime（Windows）。'),
        );
        return;
      }
    }
    if (!mounted) return;
    setState(() => _is3DViewEnabled = true);
    _storageService.setBool(_prefMainMap3dEnabled, true);
    _storageService.setBool(_prefUserExplicitMainMap3d, true);
  }

  void _onThemeForLowPerfChanged() {
    if (!mounted) return;
    final tp = _themeProviderForLowPerf;
    if (tp == null) return;
    final explicit = _storageService.getBool(_prefUserExplicitMainMap3d, false);
    if (tp.lowPerformanceMode && !explicit && _is3DViewEnabled) {
      setState(() => _is3DViewEnabled = false);
      _storageService.setBool(_prefMainMap3dEnabled, false);
    }
    _invalidateMapTileLayerCache();
    setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_telemetryDepsInitialized) {
      _telemetryDepsInitialized = true;
      // 延后到帧后执行：ensureFullInit / TelemetryHudTopBarConfig.load 会 notifyListeners，
      // 若在 didChangeDependencies（build 阶段）同步触发会抛 "setState() called during build"。
      final telemetry = context.read<TelemetryProvider>();
      final hudConfig = context.read<TelemetryHudTopBarConfig>();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        telemetry.ensureFullInit();
        unawaited(hudConfig.load());
      });
    }
    final tp = context.watch<ThemeProvider>();
    if (!identical(_themeProviderForLowPerf, tp)) {
      _themeProviderForLowPerf?.removeListener(_onThemeForLowPerfChanged);
      _themeProviderForLowPerf = tp;
      _themeProviderForLowPerf!.addListener(_onThemeForLowPerfChanged);
      _onThemeForLowPerfChanged();
    }
  }

  void _onMspProbeTick(Timer timer) {
    if (!mounted) return;
    final cs = ConnectionService();
    if (!cs.isConnected) {
      _mspProbeDoneForSession = false;
      _mspProbeInProgress = false;
      _connectedSince = null;
      return;
    }
    if (_connectedSince == null) _connectedSince = DateTime.now();
    if (cs.detectedProtocol == ProtocolType.msp) return; // 已识别为 MSP，无需探测
    // 已由真实 HEARTBEAT 确认的 MAVLink 不探测（避免把 AP 误标成 INAV）；
    // 但「MSP 探测超时后默认 MAVLink2」只是暂定分类，必须允许重探，
    // 否则 INAV 一旦首次探测没赶上就会被永久当成 ArduPilot。
    if ((cs.detectedProtocol == ProtocolType.mavlink ||
            cs.detectedProtocol == ProtocolType.mavlink2) &&
        cs.mavlinkHeartbeatConfirmed) {
      return;
    }
    if (_mspProbeDoneForSession || _mspProbeInProgress) return;
    _mspProbeInProgress = true;
    _runMspProbeThenOpen(cs);
  }

  Future<void> _runMspProbeThenOpen(ConnectionService cs) async {
    try {
      if (!mounted) return;
      if (_connectedSince != null &&
          DateTime.now().difference(_connectedSince!).inSeconds < 4) {
        return;
      }
      final mspOk = await cs.probeMspProtocol();
      if (!mounted) return;
      _mspProbeDoneForSession = true;
      if (mspOk) {
        cs.forceVerifiedMspProtocol('ground_station_timer');
      }
    } catch (_) {
      _mspProbeDoneForSession = true;
    } finally {
      if (mounted) _mspProbeInProgress = false;
    }
  }

  Future<void> _loadTelemetryDisplaySettings() async {
    try {
      if (!_storageService.isInitialized) {
        await _storageService.init();
      }

      final altitudeIndex =
          _storageService.getInt('altitude_type', AltitudeType.relative.index);
      final speedIndex =
          _storageService.getInt('speed_type', SpeedType.ground.index);

      final safeAltitudeIndex =
          altitudeIndex.clamp(0, AltitudeType.values.length - 1);
      final safeSpeedIndex = speedIndex.clamp(0, SpeedType.values.length - 1);

      final trackColorValue =
          _storageService.getInt('track_line_color', 0xFF00FF00);
      final trackWidthIndex = _storageService.getInt('track_line_width', 1);

      if (!mounted) return;
      setState(() {
        _selectedAltitudeType = AltitudeType.values[safeAltitudeIndex];
        _selectedSpeedType = SpeedType.values[safeSpeedIndex];
        _trackLineColor = Color(trackColorValue);
        _trackLineStrokeWidth = switch (trackWidthIndex) {
          0 => 5.0,
          2 => 2.0,
          _ => 3.0,
        };
      });
      _bumpMpHudTelemetryRevision();
      _bumpFlightPathGeometry();
    } catch (e) {
      debugPrint('加载遥测显示设置失败: $e');
    }
  }

  void _onTrackLineAppearanceChanged() {
    if (!_storageService.isInitialized) return;
    final trackColorValue =
        _storageService.getInt('track_line_color', 0xFF00FF00);
    final trackWidthIndex = _storageService.getInt('track_line_width', 1);
    setState(() {
      _trackLineColor = Color(trackColorValue);
      _trackLineStrokeWidth = switch (trackWidthIndex) {
        0 => 5.0,
        2 => 2.0,
        _ => 3.0,
      };
    });
    _bumpFlightPathGeometry();
  }

  void _loadMainLayoutSettings() {
    final m = _storageService.loadMainLayoutSettings();
    if (!mounted) return;
    setState(() {
      _mainLayoutScale = (m['scale'] ?? 1.0) as double;
      _mainLayoutBottom = (m['bottom'] ?? 8.0) as double;
      _mainLayoutLeft = (m['left'] ?? -1) as double;
      _attitudeIndicatorStyle = ((m['attitudeStyle'] ?? 2) as int).clamp(0, 2);
    });
    _mainLayoutScaleNotifier?.value = _mainLayoutScale;
    _mainLayoutBottomNotifier?.value = _mainLayoutBottom;
    _mainLayoutLeftNotifier?.value = _mainLayoutLeft;
    _lastPersistedLayoutScale = _mainLayoutScale;
    _lastPersistedLayoutBottom = _mainLayoutBottom;
    _lastPersistedLayoutLeft = _mainLayoutLeft;
  }

  void _schedulePersistMainLayoutGeometry() {
    _mainLayoutPersistTimer?.cancel();
    _mainLayoutPersistTimer = Timer(const Duration(milliseconds: 400), () {
      unawaited(_persistMainLayoutGeometry());
    });
  }

  Future<void> _persistMainLayoutGeometry() async {
    _mainLayoutPersistTimer?.cancel();
    _mainLayoutPersistTimer = null;
    final scale = _mainLayoutScale;
    final bottom = _mainLayoutBottom;
    final left = _mainLayoutLeft;
    if (_lastPersistedLayoutScale == scale &&
        _lastPersistedLayoutBottom == bottom &&
        _lastPersistedLayoutLeft == left) {
      return;
    }
    _lastPersistedLayoutScale = scale;
    _lastPersistedLayoutBottom = bottom;
    _lastPersistedLayoutLeft = left;
    try {
      // 让松手后的一帧先画完，再写盘，避免 SharedPreferences 堵住当前帧。
      await Future<void>.delayed(Duration.zero);
      await _storageService.saveMainLayoutGeometry(
        scale: scale,
        bottom: bottom,
        left: left,
      );
    } catch (e) {
      debugPrint('保存姿态HUD位置失败: $e');
      _lastPersistedLayoutScale = null;
      _lastPersistedLayoutBottom = null;
      _lastPersistedLayoutLeft = null;
    }
  }

  /// 进入遥测全屏时展示法规温馨提示（更新检查已移至主界面 [AgcAppShell]）。
  Future<void> _runTelemetryEntryFlow() async {
    if (!mounted) return;
    await showFlightComplianceReminderDialog(context);
    if (!mounted) return;
    setState(() => _videoOverlayReady = true);
  }

  Future<void> _applyInitialLaunchIntent() async {
    if (!widget.initialOpenMissionPlanning || !mounted) return;
    _enterMissionPlanning();
    if (!widget.initialShowSitlSheet || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _missionPlanningKey.currentState?.showSitlMissionSheet();
    });
  }

  void _safeMoveMainMap(
    LatLng center,
    double zoom, {
    String reason = 'main_map',
  }) {
    if (!mounted || !_isMapInitialized || !_isFlutterMapMountedForController) {
      if (!kReleaseMode) {
        debugPrint('📍 [任务地图] move 跳过（地图控制器未就绪）: $reason');
      }
      return;
    }
    try {
      _mapController.move(center, zoom);
    } catch (e) {
      if (!kReleaseMode) {
        final message = e.toString();
        if (message.contains('_internalController') ||
            message.contains('has not been initialized')) {
          debugPrint('📍 [任务地图] move 跳过（地图控制器未就绪）: $e');
        } else {
          debugPrint('📍 [任务地图] move 失败: $e');
        }
      }
    }
  }

  double _safeMainMapZoom({double fallback = 15.0}) {
    if (!mounted ||
        !_isMapInitialized ||
        !_isFlutterMapMountedForController) {
      return fallback;
    }
    try {
      return _mapController.camera.zoom;
    } catch (_) {
      return fallback;
    }
  }

  void _bumpFlightPathGeometry() {
    _flightPathGeometryRevision.value++;
  }

  void _bumpMapOverlayExternalRevision() {
    _mapOverlayExternalRevision.value++;
    if (!kReleaseMode) {
      PerformanceMonitor().recordScenarioEvent(
        PerformanceMonitor.scenarioMainMapVideo,
        'map_overlay_external_revision',
      );
    }
  }

  void _setGuidedMapPickMarker(LatLng? point) {
    if (point != null &&
        _guidedMapPickPoint != null &&
        _guidedMapPickPoint!.latitude == point.latitude &&
        _guidedMapPickPoint!.longitude == point.longitude) {
      return;
    }
    if (point == null && _guidedMapPickPoint == null) {
      return;
    }
    _guidedMapPickPoint = point;
    _bumpMapOverlayExternalRevision();
  }

  /// 引导模式长按菜单：暂停/继续、环绕飞行仅对多旋翼/直升机/垂起有意义。
  bool _guidedMenuShowsPauseAndOrbit(TelemetryProvider provider) {
    final telemetry = provider.telemetryData;
    final type = VehicleTypeDetector.detectVehicleType(
      provider.parameters,
      telemetry.mavType,
      firmwareVersion: telemetry.firmwareVersion,
      firmwareName: telemetry.firmwareName,
    );
    return type == VehicleType.copter ||
        type == VehicleType.helicopter ||
        type == VehicleType.vtol;
  }

  void _setPhoneBearing(double bearing, {bool force = false}) {
    if (!bearing.isFinite) return;
    var normalized = bearing % 360.0;
    if (normalized < 0) normalized += 360.0;

    final now = DateTime.now();
    final last = _phoneBearingNotifier.value;
    final delta = (normalized - last).abs();
    final circularDelta = delta > 180.0 ? 360.0 - delta : delta;
    final throttled = _lastPhoneBearingNotifyAt != null &&
        now.difference(_lastPhoneBearingNotifyAt!) <
            const Duration(milliseconds: 120);

    if (!force && throttled && circularDelta < 1.0) return;
    if (!force && circularDelta < 0.5) return;

    _phoneBearingNotifier.value = normalized;
    _lastPhoneBearingNotifyAt = now;
    if (!kReleaseMode) {
      PerformanceMonitor().recordScenarioEvent(
        PerformanceMonitor.scenarioMainMapVideo,
        'phone_bearing_updates',
      );
    }
  }

  Duration _computeFlightPathPollDelay(TelemetryProvider? telemetryProvider) {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == AppLifecycleState.paused ||
        lifecycle == AppLifecycleState.inactive ||
        lifecycle == AppLifecycleState.detached) {
      return const Duration(seconds: 30);
    }
    if (!ConnectionService().isConnected) {
      return const Duration(seconds: 2);
    }
    if (telemetryProvider == null) return const Duration(milliseconds: 500);
    final telemetry = telemetryProvider.telemetryData;
    final isArmed = telemetryProvider.isArmedForDisplay;
    final hasValidPosition =
        telemetry.latitude.abs() >= 1.0 || telemetry.longitude.abs() >= 1.0;
    if (isArmed && hasValidPosition)
      return AppPerformanceHints.flightPathPollArmed;
    if (hasValidPosition) return const Duration(milliseconds: 600);
    return const Duration(seconds: 2);
  }

  void _scheduleNextFlightPathPoll() {
    _flightPathUpdateTimer?.cancel();
    if (!mounted) return;
    TelemetryProvider? tp;
    try {
      tp = Provider.of<TelemetryProvider>(context, listen: false);
    } catch (_) {
      tp = null;
    }
    final delay = _computeFlightPathPollDelay(tp);
    _flightPathUpdateTimer = Timer(delay, () {
      if (!mounted) return;
      _onFlightPathPoll();
    });
  }

  void _syncFlightPathFromTelemetry(TelemetryProvider telemetryProvider) {
    final revision = telemetryProvider.flightTrailRevision;
    if (revision == _lastSyncedFlightTrailRevision) return;
    _lastSyncedFlightTrailRevision = revision;

    final isArmed = telemetryProvider.isArmedForDisplay;
    if (_wasArmedForFlightPath == false && isArmed) {
      _cachedFlightDistance = null;
      _lastCachedFlightPath = null;
    }
    _flightDurationTracker.syncArmed(isArmed);
    _syncFlightDurationUiTimer(isArmed);
    _wasArmedForFlightPath = isArmed;

    final maxPoints = AppPerformanceHints.maxFlightPathMapPoints;
    final samples = MapGeometryLimits.tail(
      telemetryProvider.flightTrailSamples,
      maxPoints: maxPoints,
    );
    _flightPath.clear();
    _flightPathWgs84For3D.clear();
    _flightPathAltitudeM.clear();
    for (final sample in samples) {
      final mapPos =
          _smartConvertWgs84ForMap(sample.latitude, sample.longitude);
      _flightPath.add(mapPos);
      _flightPathWgs84For3D.add(LatLng(sample.latitude, sample.longitude));
      _flightPathAltitudeM.add(sample.relativeAltitudeM);
    }
    _cachedFlightDistance = null;
    _lastCachedFlightPath = null;
    // 拖地图期间也刷新轨迹层，避免长时间手势后轨迹「突然接上/消失」的错觉。
    _flightPathGeometryPendingDuringGesture = false;
    _bumpFlightPathGeometry();
  }

  void _syncFlightDurationUiTimer(bool isArmed) {
    if (isArmed) {
      _flightDurationUiTimer ??=
          Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        _flightDurationUiRevision.value++;
      });
    } else {
      _flightDurationUiTimer?.cancel();
      _flightDurationUiTimer = null;
      _flightDurationUiRevision.value++;
    }
  }

  void _onFlightPathPoll() {
    if (!mounted) return;
    try {
      final context = this.context;
      if (!context.mounted) return;

      final telemetryProvider =
          Provider.of<TelemetryProvider>(context, listen: false);
      _syncFlightPathFromTelemetry(telemetryProvider);

      final telemetry = telemetryProvider.telemetryData;
      final mapPos = _resolveMapPosition(telemetry);
      final connectionService = ConnectionService();
      bool shouldUseGpsPosition = mapPos.valid;
      if (!mapPos.fromDtu &&
          Platform.isWindows &&
          !hasDisplayableMapPosition(telemetry) &&
          !isLocalSitlOrSimulationLink(connectionService)) {
        shouldUseGpsPosition = false;
      }

      final hasValidPosition = mapPos.valid;
      if (telemetry.groundSpeed > _maxObservedGroundSpeedMs) {
        _maxObservedGroundSpeedMs = telemetry.groundSpeed;
      }
      if (shouldUseGpsPosition && hasValidPosition) {
        final currentPos = _smartConvertWgs84ForMap(mapPos.lat, mapPos.lon);

        if (_isFollowingAircraft &&
            _isMapInitialized &&
            _isFlutterMapMountedForController &&
            !GroundStationMainMap.userGestureActive) {
          final now = DateTime.now();
          final mapMoveThrottle = AppPerformanceHints.mapMoveThrottle;
          if (_lastMapMoveTime == null ||
              now.difference(_lastMapMoveTime!) >= mapMoveThrottle) {
            _lastMapMoveTime = now;
            _safeMoveMainMap(
              currentPos,
              _safeMainMapZoom(),
              reason: 'follow_aircraft',
            );
          }
        }
      }
    } catch (_) {
      // 保持轮询，避免异常后轨迹停止更新
    } finally {
      if (mounted) {
        _scheduleNextFlightPathPoll();
      }
    }
  }

  bool _isDtuMapLink() {
    final cs = ConnectionService();
    if (cs.isDtuLocatorActive) return true;
    return cs.isConnected && cs.currentType == ConnectionType.dtuCloud;
  }

  ({bool valid, double lat, double lon, bool fromDtu}) _resolveMapPosition(
      TelemetryData telemetry) {
    final cs = ConnectionService();

    if (cs.isDtuLocatorActive) {
      final imei = cs.dtuLocatorImei;
      final dtu = imei != null
          ? (DtuGpsService().fixForImei(imei) ??
              DtuGpsService().fixNotifier.value)
          : DtuGpsService().fixNotifier.value;
      if (dtu != null) {
        return (valid: true, lat: dtu.lat, lon: dtu.lon, fromDtu: true);
      }
      return (valid: false, lat: 0.0, lon: 0.0, fromDtu: false);
    }

    if (cs.isConnected && cs.currentType == ConnectionType.dtuCloud) {
      if (isFcGpsFixValid(telemetry)) {
        return (
          valid: true,
          lat: telemetry.latitude,
          lon: telemetry.longitude,
          fromDtu: false,
        );
      }
      final dtuFix = DtuGpsService().fixNotifier.value;
      if (dtuFix != null) {
        return (
          valid: true,
          lat: dtuFix.lat,
          lon: dtuFix.lon,
          fromDtu: true,
        );
      }
      return (valid: false, lat: 0.0, lon: 0.0, fromDtu: false);
    }

    if (isFcGpsFixValid(telemetry) || hasDisplayableMapPosition(telemetry)) {
      return (
        valid: true,
        lat: telemetry.latitude,
        lon: telemetry.longitude,
        fromDtu: false,
      );
    }
    return (valid: false, lat: 0.0, lon: 0.0, fromDtu: false);
  }

  /// 仅当地图飞机/家等标记相关遥测变化时重建 [MarkerLayer]。
  String _mapOverlayTelemetryDigest(TelemetryProvider p) {
    final t = p.telemetryData;
    final sb = StringBuffer();
    sb.write(p.activeDisplayVehicleKey);
    sb.write('|');
    final dtuFixes = DtuGpsService().fixesNotifier.value;
    for (final e in dtuFixes.entries) {
      sb.write('dtu:${e.key}:${e.value.lat}|${e.value.lon}|');
    }
    sb.write(
        'dtuP:${DtuGpsService().fixNotifier.value?.lat}|${DtuGpsService().fixNotifier.value?.lon}|');
    sb.write(t.latitude.toStringAsFixed(5));
    sb.write('|');
    sb.write(t.longitude.toStringAsFixed(5));
    sb.write('|');
    sb.write((t.yaw * 180 / math.pi / 2).round());
    sb.write('|');
    sb.write(t.satellitesVisible);
    sb.write('|');
    sb.write(t.mavType);
    sb.write('|');
    sb.write(p.currentVehicleId ?? '');
    final mp = p.missionPlanningHome;
    sb.write('|h:${mp.$1}|${mp.$2}');
    final th = p.lastTelemetryHomePosition;
    sb.write('|th:${th?.lat}|${th?.lon}');
    var homeMission = '';
    final m = p.missionFromFc;
    if (m != null) {
      for (final i in m.items) {
        if (i.seq == 0) {
          homeMission = '${i.latitude}|${i.longitude}';
          break;
        }
      }
    }
    sb.write('|hm:$homeMission');
    return sb.toString();
  }

  Widget _buildMapOverlayTelemetryHost({
    required Widget Function(
      TelemetryProvider provider,
      RidNearbyScanController ridNearby,
    ) builder,
  }) {
    return ListenableBuilder(
      listenable: _mapOverlayExternalRevision,
      builder: (context, _) {
        return Selector<TelemetryProvider, String>(
          selector: (_, p) =>
              '${_mapOverlayExternalRevision.value}|${_mapOverlayTelemetryDigest(p)}',
          builder: (context, _, __) {
            final provider =
                Provider.of<TelemetryProvider>(context, listen: false);
            return Consumer<RidNearbyScanController>(
              builder: (context, ridNearby, ___) =>
                  builder(provider, ridNearby),
            );
          },
        );
      },
    );
  }

  /// MP 风格姿态块 [MpStyleAttitudeDisplayWidget] 所需遥测摘要；仅当摘要变化时递增 [_mpHudTelemetryRevision]。
  String _mpPfdTelemetryDigest(TelemetryProvider p) {
    final t = p.telemetryData;
    final sb = StringBuffer();
    sb.write(_selectedAltitudeType.index);
    sb.write('|');
    sb.write(p.isArmedForDisplay ? 1 : 0);
    sb.write(t.prearmOk ? 1 : 0);
    sb.write('|');
    sb.write((t.pitch * 1000).round());
    sb.write('|');
    sb.write((t.roll * 1000).round());
    sb.write('|');
    sb.write(t.heading);
    sb.write('|');
    sb.write((t.courseOverGround * 10).round());
    sb.write('|');
    sb.write((t.groundSpeed * 100).round());
    sb.write('|');
    sb.write((t.airSpeed * 100).round());
    sb.write('|');
    sb.write((t.relativeAltitudeM * 10).round());
    sb.write('|');
    sb.write((t.altitudeM * 10).round());
    sb.write('|');
    sb.write(t.linkQualityGcs);
    sb.write('|');
    sb.write(t.lq);
    sb.write('|');
    sb.write(t.rssi);
    sb.write('|');
    sb.write((t.voltage * 100).round());
    sb.write('|');
    sb.write((t.current * 10).round());
    sb.write('|');
    sb.write(t.batteryRemaining);
    sb.write('|');
    sb.write(t.gpsFixType);
    sb.write('|');
    sb.write(t.satellitesVisible);
    sb.write('|');
    sb.write(t.flightMode);
    sb.write('|');
    sb.write((t.latitude * 1e5).round());
    sb.write('|');
    sb.write((t.longitude * 1e5).round());
    return sb.toString();
  }

  /// 嵌入主地图的任务规划图层：盘旋参数 + 任务草稿摘要（航点坐标/数量变化时必须重建）。
  String _missionEmbeddedLayersParamDigest(TelemetryProvider p) {
    final m = p.parameters;
    double dk(String k) => m[k] ?? double.nan;
    final missionSig =
        _missionPlanningKey.currentState?.missionMapLayerDigest ?? 'm:none';
    return '${dk('LOITER_RADIUS')}|${dk('WP_LOITER_RAD')}|${dk('WPNAV_RADIUS')}|'
        '${dk('Q_WP_RADIUS')}|${dk('NAV_LOITER_RAD')}|${dk('MC_CIRCLE_RADIUS')}|n:${m.length}|$missionSig';
  }

  /// 任务图层挂载宿主（全屏/小窗切换时变更 Key，强制重建图层 State）。
  String _missionMapLayerHostKey() {
    if (_missionLayerKeyOnMainMap) return 'main';
    if (_isMapFullscreen) return 'map_fs';
    if (_isVideoFullscreen) return 'map_pip';
    return 'none';
  }

  /// 任务图层挂载宿主 + 交互开关（航点列表展开时必须参与 Selector 重建）。
  String _missionMapOverlayHostSignature() {
    return '${_missionMapLayerHostKey()}|plan:$_isMissionPlanningVisible|panel:$_isMissionPlanningSidePanelExpanded';
  }

  /// 主地图与 [MapWindowWidget]（全屏/小窗）共用的任务规划航点/HOME/航线图层。
  Widget _buildMissionMapEmbeddedOverlay({
    ValueChanged<MissionMapEmbeddedLayersState?>? onLayerStateAttached,
  }) {
    return ListenableBuilder(
      listenable: _missionPlanningMapRevision,
      builder: (context, _) {
        return Selector<TelemetryProvider, String>(
          selector: (_, p) =>
              '${_missionEmbeddedLayersParamDigest(p)}|${_missionMapOverlayHostSignature()}',
          builder: (context, _, __) {
            final provider = Provider.of<TelemetryProvider>(
              context,
              listen: false,
            );
            final planningState = _missionPlanningKey.currentState;
            if (planningState == null) {
              return const SizedBox.shrink();
            }
            return planningState.buildMissionMapEmbeddedLayers(
              provider,
              layerHostKey: ValueKey(_missionMapLayerHostKey()),
              markerInteractionEnabled: _missionPlanningMapEditGesturesActive,
              onLayerStateAttached: onLayerStateAttached,
            );
          },
        );
      },
    );
  }

  void _attachMissionMapEmbeddedLayerState(
    MissionMapEmbeddedLayersState? state,
  ) {
    if (_missionMapEmbeddedLayerState == state) return;
    _missionMapEmbeddedLayerState = state;
    if (state != null && _missionMapGesturesLocked && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _missionMapEmbeddedLayerState != state) return;
        if (_missionMapGesturesLocked) {
          setState(() => _missionMapGesturesLocked = false);
        }
      });
    }
  }

  /// 底层主地图是否承载任务规划图层（与 MapWindow 互斥，同一时刻仅一处挂载）。
  bool get _missionLayerKeyOnMainMap =>
      !_is3DViewEnabled && !_isMapFullscreen && !_isVideoFullscreen;

  /// 全屏/小窗 [MapWindowWidget] 是否承载带 key 的任务图层（同一帧仅一处为 true）。
  bool _missionLayerKeyOnMapWindow({required bool mapFullscreenBranch}) {
    if (_missionLayerKeyOnMainMap) return false;
    if (_isMapFullscreen && _isVideoFullscreen) {
      // 异常重叠：优先全屏地图分支，避免双 MapWindow 各挂同一任务图层
      return mapFullscreenBranch;
    }
    if (_isMapFullscreen) return mapFullscreenBranch;
    if (_isVideoFullscreen) return !mapFullscreenBranch;
    return false;
  }

  Widget _buildMissionMapEmbeddedOverlayForMainMap() {
    if (!_missionLayerKeyOnMainMap) return const SizedBox.shrink();
    return _buildMissionMapEmbeddedOverlay(
      onLayerStateAttached: _attachMissionMapEmbeddedLayerState,
    );
  }

  Widget? _buildMissionMapEmbeddedOverlayForMapWindow({
    required bool mapFullscreenBranch,
  }) {
    if (!_missionLayerKeyOnMapWindow(
        mapFullscreenBranch: mapFullscreenBranch)) {
      return null;
    }
    return _buildMissionMapEmbeddedOverlay(
      onLayerStateAttached: _attachMissionMapEmbeddedLayerState,
    );
  }

  void _invalidateMissionMapEmbeddedLayersAfterLayoutChange() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _missionPlanningMapRevision.value++;
    });
  }

  /// 视频/地图全屏切换后：重置手势锁、清空图层 State 引用并强制重建任务图层。
  void _syncMissionMapAfterLayoutChange({Duration? deferTileKick}) {
    _cancelMissionPlanningMapTapDetection();
    _invalidateMissionMapEmbeddedLayersAfterLayoutChange();
    _scheduleMainMapTileRepaintKick(delay: deferTileKick);
    if (!mounted) return;
    setState(() {
      _missionMapEmbeddedLayerState = null;
      _missionMapGesturesLocked = false;
    });
    _invalidateMainMapOptionsCache();
  }

  void _onMapWindowMinimizedChanged(bool isMinimized) {
    setState(() {
      _isMapMinimized = isMinimized;
      if (isMinimized) {
        _isVideoFullscreen = true;
        _isVideoMinimized = false;
        _isMapFullscreen = false;
      }
    });
    _syncMissionMapAfterLayoutChange(
      deferTileKick: isMinimized
          ? null
          : const Duration(milliseconds: 450),
    );
  }

  void _enterMapFullscreenLayout() {
    _isMapFullscreen = true;
    _isVideoFullscreen = false;
    _isMapMinimized = false;
  }

  /// 与主地图 [Listener] 一致：航点拖动、航线中点插入依赖指针事件。
  Widget _wrapMissionMapPointerListener(Widget child) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _missionMapEmbeddedLayerState?.handlePointerDown(event);
      },
      onPointerMove: (event) {
        _missionMapEmbeddedLayerState?.handlePointerMove(event);
      },
      onPointerUp: (event) {
        _missionMapEmbeddedLayerState?.handlePointerUp(event);
      },
      onPointerHover: (event) {
        _missionMapEmbeddedLayerState?.handlePointerHover(event);
      },
      child: child,
    );
  }

  bool get _missionPlanningMapEditGesturesActive =>
      _isMissionPlanningVisible && _isMissionPlanningSidePanelExpanded;

  void _cancelMissionPlanningMapTapDetection() {
    _missionPlanningTapTimer?.cancel();
    _missionPlanningTapTimer = null;
    _pendingMissionPlanningTapPoint = null;
  }

  void _onMissionMapGesturesLockChanged(bool locked) {
    if (!mounted || _missionMapGesturesLocked == locked) return;
    _invalidateMainMapOptionsCache();
    setState(() => _missionMapGesturesLocked = locked);
  }

  /// 地图中心初始化：仅记录固定中心，实际 [move] 在 [onMapReady] 后执行。
  void _bootstrapMainMapCenter() {
    if (_mapCenterInitPostFrameScheduled) return;
    _mapCenterInitPostFrameScheduled = true;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      const defaultCenter = LatLng(31.4139, 120.7263);
      _fixedMainMapInitialCenter = defaultCenter;
      _isMapInitialized = true;

      final telemetryProvider =
          Provider.of<TelemetryProvider>(context, listen: false);
      final telemetry = telemetryProvider.telemetryData;
      LatLng? targetLocation;

      if (hasDisplayableMapPosition(telemetry)) {
        targetLocation =
            _smartConvertWgs84ForMap(telemetry.latitude, telemetry.longitude);
        _homePosition = targetLocation;
        _flightPath.add(targetLocation);
        _flightPathWgs84For3D
            .add(LatLng(telemetry.latitude, telemetry.longitude));
        _flightPathAltitudeM.add(telemetry.relativeAltitudeM);
        _bumpFlightPathGeometry();
      } else if (telemetry.satellitesVisible == 0) {
        debugPrint('📍 [地图初始化] 卫星数为0，优先尝试获取手机位置');
        final getLocationTimeoutMessage =
            AppLocalizations.of(context)!.getLocationTimeout;
        bool isMobile = false;
        if (!kIsWeb) {
          try {
            isMobile = Platform.isAndroid || Platform.isIOS;
          } catch (e) {
            isMobile = false;
          }
        }

        if (isMobile) {
          try {
            LocationPermission permission = await Geolocator.checkPermission();
            if (permission == LocationPermission.denied) {
              permission = await Geolocator.requestPermission();
            }

            if (permission == LocationPermission.whileInUse ||
                permission == LocationPermission.always) {
              try {
                final position = await Geolocator.getCurrentPosition(
                  desiredAccuracy: LocationAccuracy.medium,
                  timeLimit: const Duration(seconds: 3),
                ).timeout(
                  const Duration(seconds: 3),
                  onTimeout: () {
                    throw TimeoutException(
                        getLocationTimeoutMessage, const Duration(seconds: 3));
                  },
                );
                targetLocation = _smartConvertWgs84ForMap(
                    position.latitude, position.longitude);
                debugPrint(
                    '📍 [地图初始化] 手机位置: 原始(WGS84) 纬度=${position.latitude}, 经度=${position.longitude}');
                debugPrint(
                    '📍 [地图初始化] 手机位置: 转换后 纬度=${targetLocation.latitude}, 经度=${targetLocation.longitude}');
              } on TimeoutException {
                debugPrint('📍 [地图初始化] 获取手机位置超时，使用默认位置（阳澄湖）');
              } catch (e) {
                debugPrint('📍 [地图初始化] 获取手机位置失败: $e，使用默认位置（阳澄湖）');
              }
            } else {
              debugPrint('📍 [地图初始化] 定位权限被拒绝，使用默认位置（阳澄湖）');
            }
          } catch (e) {
            debugPrint('📍 [地图初始化] 获取手机位置异常: $e，使用默认位置（阳澄湖）');
          }
        } else {
          debugPrint('📍 [地图初始化] 非手机端，使用默认位置（阳澄湖）');
        }
      }

      if (targetLocation != null) {
        _fixedMainMapInitialCenter = targetLocation;
      }
    });
  }

  bool _mapFollowUiDirty = false;

  /// 用户拖拽/滚轮缩放后退出跟随，避免轮询把相机拽回飞机导致“拖不动”。
  void _onMainMapPositionChanged(MapPosition position, bool hasGesture) {
    final wasGesturing = GroundStationMainMap.userGestureActive;
    GroundStationMainMap.userGestureActive = hasGesture;
    if (!hasGesture) {
      if (wasGesturing) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_isFlutterMapMountedForController) return;
          GroundStationMainMap.refreshMapTiles(_mapController);
          if (_flightPathGeometryPendingDuringGesture) {
            _flightPathGeometryPendingDuringGesture = false;
            _bumpFlightPathGeometry();
          }
          if (_isFollowingAircraft && _isMapInitialized) {
            try {
              final telemetryProvider =
                  Provider.of<TelemetryProvider>(context, listen: false);
              final mapPos =
                  _resolveMapPosition(telemetryProvider.telemetryData);
              if (mapPos.valid) {
                final currentPos =
                    _smartConvertWgs84ForMap(mapPos.lat, mapPos.lon);
                _safeMoveMainMap(
                  currentPos,
                  _safeMainMapZoom(),
                  reason: 'follow_after_gesture',
                );
              }
            } catch (_) {}
          }
        });
      }
      if (_mapFollowUiDirty && mounted) {
        _mapFollowUiDirty = false;
        setState(() {});
      }
      return;
    }
    if (!_isFollowingAircraft) return;
    _isFollowingAircraft = false;
    _mapFollowUiDirty = true;
    _missionPlanningKey.currentState?.setSitlMapFollow(false);
  }

  void _onMainMapReadyApplyCenter() {
    _isMapInitialized = true;
    _safeMoveMainMap(
      _fixedMainMapInitialCenter,
      15.0,
      reason: 'main_map_ready_apply_center',
    );
    _scheduleMainMapTileRepaintKick();
  }

  Widget _buildMainMapFlutterOverlay(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ListenableBuilder(
          listenable: _flightPathGeometryRevision,
          builder: (context, _) {
            final polylines = _buildMapPolylines();
            if (polylines.isEmpty) {
              return const SizedBox.shrink();
            }
            return RepaintBoundary(
              child: PolylineLayer(polylines: polylines),
            );
          },
        ),
        RepaintBoundary(
          child: _buildMapOverlayTelemetryHost(
            builder: (provider, ridNearby) {
              if (!kReleaseMode) {
                PerformanceMonitor().recordScenarioEvent(
                  PerformanceMonitor.scenarioMainMapVideo,
                  'map_marker_layer_build',
                );
              }
              return MarkerLayer(
                markers: _buildMapMarkers(
                  context,
                  provider,
                  ridNearby,
                  false,
                ),
              );
            },
          ),
        ),
        _buildMissionMapEmbeddedOverlayForMainMap(),
        RepaintBoundary(
          child: _buildMapOverlayTelemetryHost(
            builder: (provider, ridNearby) {
              return MarkerLayer(
                markers: _buildAircraftMapMarkers(context, provider),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildGroundStationMapBaseLayer({
    required LatLng initialCenter,
    required BuildContext context,
  }) {
    return ColoredBox(
      color: const Color(0xFF243040),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage: _is3DViewEnabled,
            child: _wrapMissionMapPointerListener(
              GroundStationMainMap(
                key: _mainGroundStationMapKey,
                mapController: _mapController,
                mapOptions: _getStableMainMapOptions(
                  initialCenter: initialCenter,
                  context: context,
                ),
                tileLayersKey: _mapTileLayerCacheKey(),
                tileLayers: _buildMapLayers(),
                overlayListenable: _mapFlutterOverlayListenable!,
                overlayBuilder: _buildMainMapFlutterOverlay,
              ),
            ),
          ),
          if (_is3DViewEnabled)
            ListenableBuilder(
              listenable: _flightPathGeometryRevision,
              builder: (context, _) {
                return Selector<TelemetryProvider, String>(
                  selector: (_, p) => _live3dViewDigest(p),
                  builder: (context, _, __) {
                    final provider = Provider.of<TelemetryProvider>(
                      context,
                      listen: false,
                    );
                    return Live3DViewer(
                      telemetry: provider.telemetryData,
                      flightPath: _flightPathWgs84For3D,
                      flightPathAltitudeM: _flightPathAltitudeM,
                      flightPathRevision: _flightPathGeometryRevision.value,
                      isVisible: true,
                      onSwitchToMap: () {
                        setState(() => _is3DViewEnabled = false);
                        _storageService.setBool(_prefMainMap3dEnabled, false);
                        _scheduleMainMapTileRepaintKick();
                      },
                      isCopter: VehicleTypeDetector.isMultirotor(
                        provider.parameters,
                        provider.telemetryData.mavType,
                      ),
                      chromeOverlay: _buildLive3dChromeOverlay(context),
                      suppressBuiltInMapReturn:
                          _showMainMapCornerControls(context),
                      pinFirstPersonControlRight: true,
                      viewToolbarTopPx: _live3dViewToolbarTopPx(context),
                      viewModeControlRightPx:
                          _mainMapCornerControlsRightInset(context),
                      mapLayerType: _currentMapLayerType,
                    );
                  },
                );
              },
            ),
        ],
      ),
    );
  }

  MapOptions _buildSharedFlutterMapOptions({
    required LatLng initialCenter,
    required BuildContext context,
  }) {
    return MapOptions(
      initialCenter: initialCenter,
      initialZoom: 15.0,
      minZoom: 3.0,
      maxZoom: AppConfig.mapInteractionMaxZoom,
      backgroundColor: const Color(0xFF243040),
      interactionOptions: InteractionOptions(
        flags: _missionMapGesturesLocked
            ? InteractiveFlag.none
            : (InteractiveFlag.all &
                ~InteractiveFlag.rotate &
                ~InteractiveFlag.doubleTapZoom),
      ),
      onPositionChanged: _onMainMapPositionChanged,
      onMapReady: _onMainMapReadyApplyCenter,
      onTap: _missionPlanningMapEditGesturesActive
          ? (tapPosition, point) {
              _handleMissionPlanningMapTap(point);
            }
          : null,
      onLongPress: (tapPosition, point) {
        _handleMapLongPress(
          context,
          _resolveMapPickLatLng(tapPosition, point),
        );
      },
      onSecondaryTap: (tapPosition, point) {
        _handleMapLongPress(
          context,
          _resolveMapPickLatLng(tapPosition, point),
        );
      },
    );
  }

  void _forwardMissionMapPointerDown(PointerDownEvent event) {
    _missionMapEmbeddedLayerState?.handlePointerDown(event);
  }

  void _forwardMissionMapPointerMove(PointerMoveEvent event) {
    _missionMapEmbeddedLayerState?.handlePointerMove(event);
  }

  void _forwardMissionMapPointerUp(PointerUpEvent event) {
    _missionMapEmbeddedLayerState?.handlePointerUp(event);
  }

  void _forwardMissionMapPointerHover(PointerHoverEvent event) {
    _missionMapEmbeddedLayerState?.handlePointerHover(event);
  }

  /// 经典布局底部独立姿态球：仅姿态角变化时重建。
  String _classicAttitudeBallDigest(TelemetryProvider p) {
    final t = p.telemetryData;
    return '${p.activeDisplayVehicleKey}|${(t.pitch * 1000).round()}|${(t.roll * 1000).round()}|${(t.yaw * 1000).round()}';
  }

  /// 经典布局底部数据条：与 [_buildBottomDataPanel] 展示字段对齐的紧凑摘要。
  String _classicBottomStatusDigest(TelemetryProvider p) {
    final t = p.telemetryData;
    final sb = StringBuffer();
    sb.write(p.activeDisplayVehicleKey);
    sb.write('|');
    sb.write(p.isConnected ? 1 : 0);
    sb.write('|');
    sb.write(t.satellitesVisible);
    sb.write('|');
    sb.write(t.gpsFixType);
    sb.write('|');
    sb.write((t.latitude * 1e5).round());
    sb.write('|');
    sb.write((t.longitude * 1e5).round());
    sb.write('|');
    sb.write((t.airSpeed * 100).round());
    sb.write('|');
    sb.write((t.groundSpeed * 100).round());
    sb.write('|');
    sb.write((t.speedKmh * 10).round());
    sb.write('|');
    sb.write(_selectedSpeedType.index);
    sb.write('|');
    // 速度单位变化时强制刷新经典 HUD 速度文案
    try {
      sb.write(Provider.of<TelemetrySpeedUnitProvider>(context, listen: false)
          .unit
          .index);
    } catch (_) {
      sb.write(0);
    }
    sb.write('|');
    sb.write(_normalizeHeading(t.heading));
    sb.write('|');
    sb.write((t.relativeAltitudeM * 10).round());
    sb.write('|');
    sb.write((t.altitudeM * 10).round());
    sb.write('|');
    sb.write(_selectedAltitudeType.index);
    sb.write('|');
    sb.write(t.mavType);
    final mp = p.missionPlanningHome;
    sb.write('|h:${mp.$1},${mp.$2}');
    final th = p.lastTelemetryHomePosition;
    sb.write('|th:${th?.lat},${th?.lon}');
    var hm = '';
    final m = p.missionFromFc;
    if (m != null) {
      for (final i in m.items) {
        if (i.seq == 0) {
          hm = '${i.latitude},${i.longitude}';
          break;
        }
      }
    }
    sb.write('|hm:$hm');
    return sb.toString();
  }

  /// 顶部状态栏：汇总影响顶栏展示与下拉入口的遥测/连接状态。
  String _topStatusBarDigest(TelemetryProvider p) {
    final t = p.telemetryData;
    final sb = StringBuffer();
    sb.write(p.isConnected ? 1 : 0);
    sb.write('|');
    sb.write(p.parameterLoadProgress.toStringAsFixed(3));
    sb.write('|');
    sb.write(p.isLoadingParameters ? 1 : 0);
    sb.write('|');
    sb.write((t.current * 10).round());
    sb.write('|');
    sb.write(t.batteryRemaining);
    sb.write('|');
    sb.write((t.voltage * 10).round());
    sb.write('|');
    sb.write(t.flightMode);
    sb.write('|');
    sb.write(t.mavType);
    sb.write('|');
    sb.write(t.customMode);
    sb.write('|');
    sb.write(p.isArmedForDisplay ? 1 : 0);
    sb.write('|');
    sb.write(p.isCrsfProtocol ? 1 : 0);
    sb.write('|');
    sb.write(t.lq);
    sb.write('|');
    sb.write(t.rssi);
    sb.write('|');
    sb.write(t.linkQualityGcs);
    sb.write('|');
    sb.write(p.currentVehicleId ?? '');
    sb.write('|k:${p.knownDeviceIds.length}');
    // knownDeviceIds 明细省略：多 SYSID 心跳登记会导致顶栏无意义重建/闪烁
    sb.write('|sec:${p.connectionService.secondaryVehicleList.length}');
    sb.write('|${p.connectionService.detectedProtocol}');
    final (ovSys, ovComp) = p.missionTargetOverrideValues;
    sb.write('|ov:$ovSys,$ovComp');
    sb.write('|rtk1:${t.rtkGps1Nsats ?? -1},${t.rtkGps1Health ?? -1}');
    sb.write('|rtk2:${t.rtkGps2Nsats ?? -1},${t.rtkGps2Health ?? -1}');
    return sb.toString();
  }

  /// 主界面 3D 视图：降低比全量 notify 更细的重建粒度（仍保持流畅位姿）。
  String _live3dViewDigest(TelemetryProvider p) {
    final t = p.telemetryData;
    final sb = StringBuffer();
    sb.write((t.latitude * 1e5).round());
    sb.write('|');
    sb.write((t.longitude * 1e5).round());
    sb.write('|');
    sb.write((t.relativeAltitudeM * 10).round());
    sb.write('|');
    sb.write((t.pitch * 500).round());
    sb.write('|');
    sb.write((t.roll * 500).round());
    sb.write('|');
    sb.write((t.yaw * 500).round());
    sb.write('|');
    sb.write(t.satellitesVisible);
    sb.write('|');
    sb.write(t.mavType);
    sb.write('|pc:${p.parameters.length}');
    return sb.toString();
  }

  /// 健康浮层：粗粒度摘要，避免面板打开时每帧整面板 build。
  String _healthOverlayDigest(TelemetryProvider p) {
    final t = p.telemetryData;
    return '${p.isConnected ? 1 : 0}|${(t.voltage * 10).round()}|${t.batteryRemaining}|'
        '${(t.current * 10).round()}|${t.flightMode}|${t.satellitesVisible}|${t.gpsFixType}';
  }

  void _mpHudTelemetryListener() {
    final p = _mpHudTelemetryProvider;
    if (p == null || !mounted) return;
    final d = _mpPfdTelemetryDigest(p);
    if (d != _lastMpHudPfdDigest) {
      _lastMpHudPfdDigest = d;
      _mpHudTelemetryRevision.value++;
    }
  }

  void _ensureMpHudTelemetryListener() {
    if (_mpHudTelemetryProvider != null) return;
    final p = Provider.of<TelemetryProvider>(context, listen: false);
    _mpHudTelemetryProvider = p;
    _lastMpHudPfdDigest = _mpPfdTelemetryDigest(p);
    p.addListener(_mpHudTelemetryListener);
  }

  void _bumpMpHudTelemetryRevision() {
    _lastMpHudPfdDigest = '';
    _mpHudTelemetryRevision.value++;
  }

  void _onUsbDeviceAttached(UsbAttachEvent event) {
    if (!mounted || event.deviceId.isEmpty) return;
    if (event.category == UsbAttachCategory.uvc) {
      unawaited(_autoConnectUvcOnAttach(event));
      return;
    }
    // 视频已开启/开流时 USB 网卡重枚举不再弹「打开视频设置」，避免误报重试叠窗
    if (event.category == UsbAttachCategory.wifi && _isVideoEnabled) {
      return;
    }
    final name = event.deviceName;
    late final String title;
    late final String message;
    late final String actionLabel;
    switch (event.category) {
      case UsbAttachCategory.uvc:
        return;
      case UsbAttachCategory.wifi:
        title = _tg(AppText.ui('检测到 USB 网卡'), 'USB WiFi adapter detected');
        message = _tg(
          '${AppText.ui('已识别「')}${name}${AppText.ui('」。是否打开视频设置配置 OpenIPC？')}',
          'Detected "$name". Open video settings for OpenIPC?',
        );
        actionLabel = _tg(AppText.ui('打开视频设置'), 'Open video settings');
      case UsbAttachCategory.serial:
        title = _tg(AppText.ui('检测到 USB 飞控/数传'), 'USB flight controller / radio detected');
        message = _tg(
          '${AppText.ui('已识别「')}${name}${AppText.ui('」。是否打开连接设置？')}',
          'Detected "$name". Open connection settings?',
        );
        actionLabel = _tg(AppText.ui('打开连接设置'), 'Open connection settings');
      case UsbAttachCategory.dfu:
        title = _tg(AppText.ui('检测到 DFU 设备'), 'DFU device detected');
        message = _tg(
          '${AppText.ui('已识别「')}${name}${AppText.ui('」。是否打开固件升级？')}',
          'Detected "$name". Open firmware update?',
        );
        actionLabel = _tg(AppText.ui('打开固件升级'), 'Open firmware update');
      case UsbAttachCategory.crsf:
        title = _tg(AppText.ui('检测到 ELRS/CRSF 设备'), 'ELRS/CRSF device detected');
        message = _tg(
          '${AppText.ui('已识别「')}${name}${AppText.ui('」。是否打开 ELRS 高频头设置？')}',
          'Detected "$name". Open ELRS transmitter settings?',
        );
        actionLabel = _tg(AppText.ui('打开 ELRS 设置'), 'Open ELRS settings');
      case UsbAttachCategory.unknown:
        return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _usbAttachDialogOpen) return;
      _usbAttachDialogOpen = true;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(_tg(AppText.tr('稍后', 'Later'), 'Later')),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                _openPanelForUsbAttach(event);
              },
              child: Text(actionLabel),
            ),
          ],
        ),
      ).whenComplete(() {
        _usbAttachDialogOpen = false;
      });
    });
  }

  Future<void> _autoConnectUvcOnAttach(UsbAttachEvent event) async {
    if (!mounted) return;
    final isZh = Localizations.localeOf(context).languageCode.startsWith('zh');
    // 插入时系统可能先弹「为 USB 设备选择应用」，自动连接触发权限/预览会与之多线程竞态并 ANR。
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isZh
              ? '${AppText.ui('检测到 USB 视频设备「')}${event.deviceName}${AppText.ui('」。若系统询问打开方式，请选择 AGC GCS，再到视频设置中点击「连接 USB 视频」。')}'
              : 'USB video device "${event.deviceName}" detected. If asked, open with AGC GCS, then tap Connect USB Video in video settings.',
        ),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: isZh ? '视频设置' : 'Settings',
          textColor: Colors.white,
          onPressed: () {
            setState(() {
              _pendingUvcAttachDeviceId = event.deviceId;
              _isRightPanelVisible = true;
              _isVideoSettingsVisible = true;
            });
          },
        ),
      ),
    );
  }

  void _openPanelForUsbAttach(UsbAttachEvent event) {
    if (!mounted) return;
    setState(() {
      _pendingUvcAttachDeviceId = null;
      _isRightPanelVisible = true;
      _isSettingsPanelVisible = false;
      _isConnectionSettingsVisible = false;
      _isMapSettingsVisible = false;
      _isTelemetrySettingsVisible = false;
      _isInterfaceSettingsVisible = false;
      _isVirtualJoystickSettingsVisible = false;
      _isElrsTransmitterSettingsVisible = false;
      _isVoiceSettingsVisible = false;
      _isVoiceControlVisible = false;
      _isAboutVisible = false;
      _isFlightControllerManualVisible = false;
      _isFlightRecordVisible = false;
      _isMoreDataVisible = false;
      _isFlightControlSettingsVisible = false;
      _isMissionPlanningVisible = false;
      _isFirmwareUpdateVisible = false;
      _isRemoteIdVisible = false;
      _isUomRegistrationVisible = false;
      _isVideoSettingsVisible = false;
      switch (event.category) {
        case UsbAttachCategory.uvc:
        case UsbAttachCategory.wifi:
          _pendingUvcAttachDeviceId = event.deviceId;
          _isVideoSettingsVisible = true;
        case UsbAttachCategory.serial:
          _isConnectionSettingsVisible = true;
        case UsbAttachCategory.dfu:
          _isFirmwareUpdateVisible = true;
        case UsbAttachCategory.crsf:
          _isElrsTransmitterSettingsVisible = true;
        case UsbAttachCategory.unknown:
          break;
      }
    });
  }

  /// 设置文件处理监听
  void _setupFileHandler() {
    _fileChannel.setMethodCallHandler((call) async {
      if (call.method == 'onFileOpened') {
        final filePath = call.arguments as String?;
        if (filePath != null && filePath.endsWith('.param')) {
          debugPrint('收到文件打开事件: $filePath');
          // 保存文件路径，等待界面准备好后处理
          _pendingFilePath = filePath;
          // 自动打开飞控设置界面
          if (mounted) {
            setState(() {
              _isFlightControlSettingsVisible = true;
              _isMissionPlanningVisible = false;
            });
            _collapseMissionPlanningPanelOnExternalScreen();
            // 延迟一下，确保界面已加载
            Future.delayed(const Duration(milliseconds: 500), () {
              if (!mounted) return;
              _handlePendingFile();
            });
          }
        }
      }
    });
  }

  /// 处理待处理的文件
  void _handlePendingFile() {
    if (!mounted) return;
    if (_pendingFilePath != null) {
      // 通知飞控设置界面导入文件
      // 这里我们需要通过某种方式通知FlightControlSettingsScreen
      // 可以使用回调或者全局状态
      debugPrint('准备导入文件: $_pendingFilePath');
      // 文件路径已保存，在FlightControlSettingsScreen中检查并导入
      _pendingFilePath = null;
    }
  }

  /// 初始化手机罗盘方向（仅用于NWES标记旋转，不影响航向刻度）
  /// 如果是手机端（Android/iOS），使用磁力计传感器获取设备朝向
  /// 如果是PC端（Windows/macOS/Linux/Web），固定为0（上为北）
  /// 注意：这个值只影响NWES四个方向标记的旋转，航向刻度（0-360度）使用飞机的yaw角度
  Future<void> _initPhoneBearing() async {
    try {
      // 检测平台：仅Android和iOS支持罗盘
      // Web平台使用kIsWeb检测，其他平台使用Platform检测
      bool isMobile = false;
      if (kIsWeb) {
        // Web平台不支持罗盘
        isMobile = false;
      } else {
        try {
          isMobile = Platform.isAndroid || Platform.isIOS;
        } catch (e) {
          // 平台检测失败，假设是PC端
          isMobile = false;
        }
      }

      if (isMobile) {
        // 手机端：使用磁力计传感器获取罗盘方向
        try {
          // 取消之前的订阅
          await _magnetometerSubscription?.cancel();
          _magnetometerSubscription = null;

          // 使用磁力计传感器获取手机朝向
          // 注意：磁力计传感器不需要位置权限，只需要设备有磁力计硬件
          _magnetometerSubscription = magnetometerEventStream().listen(
            (MagnetometerEvent event) {
              // 计算磁方位角（0-360度）
              // 磁力计的坐标系：x指向东，y指向北，z指向上
              // atan2(y, x) 返回从x轴到y轴的角度
              // 我们需要计算从北（y轴正方向）的角度
              double bearing = math.atan2(event.x, event.y) * 180.0 / math.pi;

              // 转换为0-360度范围（0度=北，90度=东，180度=南，270度=西）
              if (bearing < 0) {
                bearing += 360.0;
              }

              if (mounted) {
                _setPhoneBearing(bearing);
              }
            },
            onError: (error) {
              debugPrint('⚠️ [手机罗盘] 磁力计传感器错误: $error');
              // 传感器错误时，尝试使用GPS heading作为备选
              _initPhoneBearingWithGPS();
            },
            cancelOnError: false,
          );

          debugPrint('✅ [手机罗盘] 磁力计传感器已启动，NWES标记将跟随手机朝向旋转');
        } catch (e) {
          // 磁力计不可用，尝试使用GPS heading作为备选
          debugPrint('⚠️ [手机罗盘] 磁力计传感器不可用: $e，尝试使用GPS heading');
          _initPhoneBearingWithGPS();
        }
      } else {
        // PC端：固定为0（上为北）
        _setPhoneBearing(0.0, force: true);
      }
    } catch (e) {
      // 平台检测失败或其他错误，使用默认值0
      debugPrint('⚠️ [手机罗盘] 初始化失败: $e');
      _setPhoneBearing(0.0, force: true);
    }
  }

  /// 使用GPS heading作为备选方案（需要位置权限和设备移动）
  Future<void> _initPhoneBearingWithGPS() async {
    try {
      // 检查位置服务是否启用
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('⚠️ [手机罗盘] 位置服务未启用');
        _setPhoneBearing(0.0, force: true);
        return;
      }

      // 检查位置权限
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          debugPrint('⚠️ [手机罗盘] 位置权限被拒绝');
          _setPhoneBearing(0.0, force: true);
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint('⚠️ [手机罗盘] 位置权限被永久拒绝');
        _setPhoneBearing(0.0, force: true);
        return;
      }

      // 监听位置更新以获取实时heading（需要设备移动）
      await _phoneBearingPositionSubscription?.cancel();
      _phoneBearingPositionSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 0,
        ),
      ).listen((Position position) {
        if (position.heading >= 0 && position.heading <= 360) {
          if (mounted) {
            _setPhoneBearing(position.heading);
          }
        }
      });

      debugPrint('✅ [手机罗盘] GPS heading监听已启动（需要设备移动才能获取数据）');
    } catch (e) {
      debugPrint('⚠️ [手机罗盘] GPS heading初始化失败: $e');
      _setPhoneBearing(0.0, force: true);
    }
  }

  void _initMapPreferencesFromStorage() {
    final storageService = StorageService();
    final savedIndex = storageService.getMapSourceIndex();
    if (savedIndex != null &&
        savedIndex >= 0 &&
        savedIndex < MapSourceType.values.length) {
      _currentMapSource = MapSourceType.values[savedIndex];
    }
    _currentMapLayerType = loadMapLayerTypeFromStorage(
      storageService.getMapLayerType(),
    );
    // 网络可达性探测尽早启动，供“无网无缝切换缓存”使用
    NetworkStatusService().init();
    // 离线区域覆盖图层显隐及数据
    _showOfflineCoverage = storageService.getMapOfflineCoverageOverlayEnabled();
    if (_showOfflineCoverage) {
      _loadOfflineCoveragePolygons();
    }
  }

  Future<void> _loadMapPreferences() async {
    final storageService = StorageService();
    await storageService.init();
    final savedIndex = storageService.getMapSourceIndex();
    final savedLayerType = loadMapLayerTypeFromStorage(
      storageService.getMapLayerType(),
    );

    MapSourceType? newSource;
    if (savedIndex != null &&
        savedIndex >= 0 &&
        savedIndex < MapSourceType.values.length) {
      newSource = MapSourceType.values[savedIndex];
    }

    final sourceChanged = newSource != null && newSource != _currentMapSource;
    final layerChanged = savedLayerType != _currentMapLayerType;
    if (!sourceChanged && !layerChanged) return;

    if (!mounted) return;
    setState(() {
      if (newSource != null) {
        _currentMapSource = newSource;
      }
      _currentMapLayerType = savedLayerType;
    });
    _invalidateMapTileLayerCache();
    _scheduleMainMapTileRepaintKick();
  }

  /// 加载视频开关状态（读取用户上次「启用视频显示」设置）
  Future<void> _loadVideoEnabledState() async {
    final storageService = StorageService();
    await storageService.loadVideoEnabledFromStorage();

    if (mounted) {
      setState(() {
        _isVideoEnabled = storageService.isVideoEnabled();
      });
      debugPrint(
          '📹 [地面站] 视频开关已恢复: enabled=$_isVideoEnabled');
    }
  }

  // RC信号显示改为按协议自动切换：MAVLink仅显示RSSI，CRSF显示RSSI+LQ（无需持久化选择）

  /// 启动视频开关状态监听定时器
  void _startVideoEnabledListener() {
    _videoEnabledCheckTimer?.cancel();
    _videoEnabledCheckTimer =
        Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      final storageService = StorageService();
      final isEnabled = storageService.isVideoEnabled();

      // 如果状态发生变化，更新UI（减少检查频率，避免频繁重建）
      if (isEnabled != _isVideoEnabled) {
        _isVideoEnabled = isEnabled;
        if (mounted) {
          setState(() {
            // setState 会触发重建，但只在状态真正变化时调用
          });
        }
      }
    });
  }

  /// 启动时自动连接数传：优先恢复已保存链路，其次 OpenIPC / QGC 式 UDP 14550 监听。
  void _autoStartTelemetryLink() {
    Future.delayed(AppPerformanceHints.groundStationAutoConnectDelay, () async {
      if (!mounted) return;
      try {
        await VideoTelemetryLinkService.autoConnectOnStartup();
      } catch (e) {
        debugPrint('⚠️ [数传联动] 启动自动连接异常: $e');
      }
    });
  }

  void _scheduleVoiceListenSyncFromPrefs() {
    _voiceListenPrefSyncDebounce?.cancel();
    voiceControlTrace(AppText.ui('地面站：400ms 后防抖执行语音同步（lifecycle）'));
    _voiceListenPrefSyncDebounce = Timer(const Duration(milliseconds: 400), () {
      _voiceListenPrefSyncDebounce = null;
      if (!mounted) return;
      voiceControlTrace(AppText.ui('地面站：防抖到期，执行 _syncVoiceListeningFromPrefs'));
      unawaited(_syncVoiceListeningFromPrefs());
    });
  }

  String _messageForVoiceSetupFailure(AppLocalizations loc) {
    final svc = VoiceControlService.instance;
    switch (svc.lastSetupFailure) {
      case VoiceEngineSetupFailure.microphoneDenied:
        return loc.voiceMicPermissionRequired;
      case VoiceEngineSetupFailure.speechRecognitionDenied:
        return loc.voiceSpeechRecognitionPermissionRequired;
      case VoiceEngineSetupFailure.speechUnavailable:
        return loc.voiceRecognizerUnavailableAutoDisabled;
      case VoiceEngineSetupFailure.other:
      case null:
        final err = svc.currentError;
        if (err != null && err.isNotEmpty) return loc.voiceError(err);
        return loc.voiceSpeechUnavailableShort;
    }
  }

  void _maybeNotifyVoiceSetupFailure() {
    final now = DateTime.now();
    final last = _lastVoiceSetupUserNotice;
    if (last != null && now.difference(last) < const Duration(seconds: 45)) {
      return;
    }
    _lastVoiceSetupUserNotice = now;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final loc = AppLocalizations.of(context);
      if (loc == null) return;
      CustomAlert.showWarning(
        context,
        _messageForVoiceSetupFailure(loc),
        duration: const Duration(seconds: 5),
      );
    });
  }

  /// 与语音设置页一致：偏好开启则初始化并进入连续监听（无需先打开语音控制页）。
  Future<void> _syncVoiceListeningFromPrefs() async {
    try {
      voiceControlTrace(AppText.ui('地面站 _syncVoiceListeningFromPrefs 开始'));
      await VoiceControlPreferences.instance.ensureInit();
      if (!mounted) return;
      final prefs = VoiceControlPreferences.instance;
      voiceControlTrace(
        '${AppText.ui('地面站 语音开关 enabled=')}${prefs.enabled}${' storageKey='}${VoiceControlPreferences.keyEnabled}',
      );
      final svc = VoiceControlService.instance;
      if (!prefs.enabled) {
        voiceControlTrace(AppText.ui('地面站 语音已关闭：stopListening + 退出同步'));
        svc.wantContinuousListening = false;
        await svc.stopListening();
        return;
      }
      svc.wantContinuousListening = true;
      voiceControlTrace(AppText.ui('地面站 调用 VoiceControlService.initialize'));
      final ok = await svc.initialize(notifyError: false);
      if (!mounted) return;
      if (!ok) {
        svc.wantContinuousListening = false;
        debugPrint(
          '⚠️ [VoiceControl] 地面站同步监听失败: ${svc.lastSetupFailure} ${svc.currentError ?? ''}',
        );
        voiceControlTrace(
          '${AppText.ui('地面站 initialize 失败 failure=')}${svc.lastSetupFailure}${' err='}${svc.currentError ?? ""}',
        );
        _maybeNotifyVoiceSetupFailure();
        return;
      }
      voiceControlTrace(AppText.ui('地面站 调用 startListening'));
      final started = await svc.startListening(notifyError: false);
      if (!mounted) return;
      if (!started) {
        svc.wantContinuousListening = false;
        debugPrint(
          '⚠️ [VoiceControl] 地面站 startListening 失败: ${svc.currentError ?? ''}',
        );
        voiceControlTrace(
          '${AppText.ui('地面站 startListening 失败 err=')}${svc.currentError ?? ""}',
        );
        _maybeNotifyVoiceSetupFailure();
      } else {
        debugPrint('✅ [VoiceControl] 地面站已进入语音识别监听');
        voiceControlTrace(AppText.ui('地面站 startListening 成功'));
      }
    } catch (e, st) {
      voiceControlTrace('${AppText.ui('地面站 _syncVoiceListeningFromPrefs 异常: ')}${e}');
      debugPrint('❌ [VoiceControl] 同步异常堆栈: $st');
    }
  }

  void _onVoiceParsedForGroundStationExecution(ParsedVoiceInput parsed) {
    unawaited(_runVoiceParsedExecution(parsed));
  }

  Future<void> _runVoiceParsedExecution(ParsedVoiceInput parsed) async {
    await VoiceControlPreferences.instance.ensureInit();
    if (!VoiceControlPreferences.instance.enabled) return;
    if (!mounted) return;
    final isUnknown = (parsed.isControl &&
            parsed.controlIntent == VoiceControlIntent.unknown) ||
        (parsed.isQuery && parsed.queryType == VoiceQueryType.unknown);
    if (isUnknown) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = StatustextDialogHelper.maybeRootContext;
        final loc = ctx != null ? AppLocalizations.of(ctx) : null;
        if (loc != null) {
          StatustextDialogHelper.showVoiceControlSnackBarThrottled(
            loc.voiceUnknownCommandSnack,
          );
        }
      });
    }
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final ex = VoiceCommandExecutor.instance;
    if (parsed.isControl &&
        parsed.controlIntent != VoiceControlIntent.unknown &&
        !ex.validateParsed(parsed, provider.telemetryData)) {
      return;
    }
    await ex.executeParsed(parsed, provider);
  }

  void _onVoiceRecognitionDisplayChanged() {
    final e = VoiceControlService.instance.recognizedSpeechDisplay.value;
    if (e == null) return;
    if (e.isFinal) {
      _voicePartialBubbleThrottle?.cancel();
      _voicePartialBubbleThrottle = null;
      _showVoiceSttBubble(e.text);
      return;
    }
    _voicePartialBubbleThrottle?.cancel();
    _voicePartialBubbleThrottle = Timer(const Duration(milliseconds: 450), () {
      _voicePartialBubbleThrottle = null;
      if (!mounted) return;
      final cur = VoiceControlService.instance.recognizedSpeechDisplay.value;
      if (cur != null && !cur.isFinal) {
        _showVoiceSttBubble(cur.text);
      }
    });
  }

  void _toggleAlertHistory() {
    _alertHistoryExpanded.value = !_alertHistoryExpanded.value;
  }

  void _showVoiceSttBubble(String text) {
    _voiceSttBubbleTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _voiceSttBubbleText = text;
    });
    _voiceSttBubbleTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _voiceSttBubbleText = null);
    });
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    // 退出地图过程中的旋转回调不能再把屏幕锁回横屏，否则会来回旋转两次。
    if (_lockGroundStationLandscape &&
        !MobileOrientationHelper.isLeavingGroundStation) {
      unawaited(MobileOrientationHelper.ensureLandscapeIfPortrait());
    }
  }

  @override
  void dispose() {
    unawaited(_persistMainLayoutGeometry());
    if (_lockGroundStationLandscape) {
      // 与 PopScope / route dispose 共用同一个合并恢复任务：
      // 只下发一次方向切换，避免退回首页时横竖旋转两次。
      MobileOrientationHelper.beginLeavingGroundStation();
      unawaited(MobileOrientationHelper.scheduleOrientationRestore());
    }
    VoiceControlService.instance
        .removeParsedInputListener(_voiceParsedExecutionListener);
    VoiceControlService.instance.recognizedSpeechDisplay
        .removeListener(_onVoiceRecognitionDisplayChanged);
    VoiceControlService.instance.removeErrorListener(_voiceSttErrorListener);
    VoiceControlService.instance
        .removeWakePrefixMismatchListener(_voiceWakePrefixMismatchListener);
    _voicePartialBubbleThrottle?.cancel();
    _voicePartialBubbleThrottle = null;
    _voiceSttBubbleTimer?.cancel();
    _voiceSttBubbleTimer = null;
    _voiceListenPrefSyncDebounce?.cancel();
    _voiceListenPrefSyncDebounce = null;
    _mainLayoutPersistTimer?.cancel();
    _mainLayoutPersistTimer = null;
    _themeProviderForLowPerf?.removeListener(_onThemeForLowPerfChanged);
    _mainLayoutScaleNotifier?.dispose();
    _mainLayoutBottomNotifier?.dispose();
    _mainLayoutLeftNotifier?.dispose();
    // 移除生命周期监听器
    WidgetsBinding.instance.removeObserver(this);
    _flightPathUpdateTimer?.cancel();
    _flightPathUpdateTimer = null;
    _flightDurationUiTimer?.cancel();
    _flightDurationUiTimer = null;
    _flightDurationUiRevision.dispose();
    _flightPathGeometryRevision.dispose();
    _mapOverlayExternalRevision.dispose();
    _missionPlanningMapRevision.dispose();
    _mpHudTelemetryProvider?.removeListener(_mpHudTelemetryListener);
    _mpHudTelemetryRevision.dispose();
    _phoneBearingNotifier.dispose();
    _alertHistoryExpanded.dispose();
    // 取消视频开关状态监听定时器
    _videoEnabledCheckTimer?.cancel();
    _videoEnabledCheckTimer = null;
    _usbAttachSub?.cancel();
    _usbAttachSub = null;
    _missionPlanningTapTimer?.cancel();
    _missionPlanningTapTimer = null;
    // 取消磁力计传感器订阅
    _magnetometerSubscription?.cancel();
    _magnetometerSubscription = null;
    _phoneBearingPositionSubscription?.cancel();
    _phoneBearingPositionSubscription = null;
    // 取消协议检测订阅
    _protocolDetectedSubscription?.cancel();
    _protocolDetectedSubscription = null;
    // 取消 MSP 探测定时器
    _mspProbeTimer?.cancel();
    _mspProbeTimer = null;
    _mspAutoOpenFcSettingsTimer?.cancel();
    _mspAutoOpenFcSettingsTimer = null;
    if (_dtuGpsListener != null) {
      DtuGpsService().fixesNotifier.removeListener(_dtuGpsListener!);
      _dtuGpsListener = null;
    }
    if (_dtuTrackOverlayListener != null) {
      DtuGpsTrackOverlayController.instance
          .removeListener(_dtuTrackOverlayListener!);
      _dtuTrackOverlayListener = null;
    }
    // 恢复系统UI显示（手机遥测页返回 Hub 时保持沉浸式，不显示状态栏）
    if (_lockGroundStationLandscape || widget.phoneTelemetryMode) {
      AgcSystemUi.applyImmersiveFullscreen();
    } else {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.edgeToEdge,
      );
    }
    // 主地图控制器持有 StreamController 与相机状态，页面销毁时必须释放，
    // 否则每进出一次主界面就积一份。
    _mapController.dispose();
    super.dispose();
  }

  void _handleMissionPlanningMapTap(LatLng point) {
    if (!_missionPlanningMapEditGesturesActive) return;
    final planning = _missionPlanningKey.currentState;
    if (planning == null) return;
    if (_missionPlanningTapTimer != null &&
        _missionPlanningTapTimer!.isActive) {
      _missionPlanningTapTimer?.cancel();
      _missionPlanningTapTimer = null;
      _pendingMissionPlanningTapPoint = null;
      planning.onMissionMapDoubleTap(point);
      return;
    }
    _pendingMissionPlanningTapPoint = point;
    _missionPlanningTapTimer = Timer(const Duration(milliseconds: 240), () {
      if (!mounted) return;
      final p = _pendingMissionPlanningTapPoint;
      _pendingMissionPlanningTapPoint = null;
      final planning = _missionPlanningKey.currentState;
      if (planning == null) return;
      if (p != null) {
        planning.onMissionMapSingleTap(p);
      }
    });
  }

  void _ensureMissionPlanningPanelExpandedOnEnter() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _missionPlanningKey.currentState
          ?.setMissionRightWaypointPanelVisible(true);
    });
  }

  void _applyMainLayoutHudDrag({
    required Offset focalPoint,
    required double maxLeft,
    required double maxBottom,
    double? scaleOverride,
  }) {
    final delta = focalPoint - _mainLayoutDragStart;
    final newBottom =
        (_mainLayoutDragStartBottom - delta.dy).clamp(0.0, maxBottom);
    final newLeft = (_mainLayoutDragStartLeft + delta.dx).clamp(0.0, maxLeft);
    final layoutScale = _mainLayoutScale;
    final newScale = (scaleOverride ?? layoutScale).clamp(0.6, 2.5);
    _mainLayoutBottom = newBottom;
    _mainLayoutLeft = newLeft;
    _mainLayoutScale = newScale;
    // 只触发一次 rebuild：builder 读字段，避免 left/bottom/scale 各 notify 一次。
    final leftN = _mainLayoutLeftNotifier;
    final bottomN = _mainLayoutBottomNotifier;
    final scaleN = _mainLayoutScaleNotifier;
    if (leftN != null && leftN.value != newLeft) {
      leftN.value = newLeft;
    } else if (bottomN != null && bottomN.value != newBottom) {
      bottomN.value = newBottom;
    } else if (scaleN != null && scaleN.value != newScale) {
      scaleN.value = newScale;
    }
  }

  void _bumpMainLayoutHudScale(double factor) {
    final curScale = _mainLayoutScaleNotifier?.value ?? _mainLayoutScale;
    final newScale = (curScale * factor).clamp(0.6, 2.5);
    _mainLayoutScale = newScale;
    _mainLayoutScaleNotifier?.value = newScale;
    _schedulePersistMainLayoutGeometry();
  }

  Widget _wrapHudDragScale({
    required Widget child,
    required double maxLeft,
    required double maxBottom,
    required double effectiveLeft,
    required double effectiveBottom,
    required double layoutScale,
  }) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerSignal: (event) {
        if (event is PointerScrollEvent) {
          final delta = event.scrollDelta.dy;
          if (delta == 0) return;
          _bumpMainLayoutHudScale(delta > 0 ? 0.94 : 1.06);
        }
      },
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            event.buttons == kPrimaryMouseButton &&
            _hudPointerId == null) {
          _hudPointerId = event.pointer;
          _hudPointerDragging = true;
          _hudPointerDidDrag = false;
          _mainLayoutDragStart = event.position;
          _mainLayoutDragStartBottom = effectiveBottom;
          _mainLayoutDragStartLeft = effectiveLeft;
        }
      },
      onPointerMove: (event) {
        if (!_hudPointerDragging ||
            event.pointer != _hudPointerId ||
            event.kind != PointerDeviceKind.mouse ||
            event.buttons != kPrimaryMouseButton) {
          return;
        }
        if (!_hudPointerDidDrag) {
          final delta = event.position - _mainLayoutDragStart;
          if (delta.distance <= _hudDragSlop) return;
          _hudPointerDidDrag = true;
        }
        _applyMainLayoutHudDrag(
          focalPoint: event.position,
          maxLeft: maxLeft,
          maxBottom: maxBottom,
        );
      },
      onPointerUp: (event) {
        if (!_hudPointerDragging || event.pointer != _hudPointerId) return;
        final didDrag = _hudPointerDidDrag;
        _hudPointerId = null;
        _hudPointerDragging = false;
        _hudPointerDidDrag = false;
        if (didDrag) _schedulePersistMainLayoutGeometry();
      },
      onPointerCancel: (event) {
        if (!_hudPointerDragging || event.pointer != _hudPointerId) return;
        final didDrag = _hudPointerDidDrag;
        _hudPointerId = null;
        _hudPointerDragging = false;
        _hudPointerDidDrag = false;
        if (didDrag) _schedulePersistMainLayoutGeometry();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        supportedDevices: const {
          PointerDeviceKind.touch,
          PointerDeviceKind.stylus,
          PointerDeviceKind.invertedStylus,
          PointerDeviceKind.trackpad,
        },
        onScaleStart: (details) {
          _mainLayoutDragStart = details.focalPoint;
          _mainLayoutDragStartBottom = effectiveBottom;
          _mainLayoutDragStartLeft = effectiveLeft;
          _pinchStartScale = layoutScale;
          _hudScaleDidChange = false;
        },
        onScaleUpdate: (details) {
          final startScale = _pinchStartScale;
          if (startScale == null) return;
          final nextScale = (startScale * details.scale).clamp(0.6, 2.5);
          if (!_hudScaleDidChange) {
            final moved = (details.focalPoint - _mainLayoutDragStart).distance >
                _hudDragSlop;
            final scaled = (nextScale - startScale).abs() > 0.01;
            if (!moved && !scaled) return;
            _hudScaleDidChange = true;
          }
          _applyMainLayoutHudDrag(
            focalPoint: details.focalPoint,
            maxLeft: maxLeft,
            maxBottom: maxBottom,
            scaleOverride: nextScale,
          );
        },
        onScaleEnd: (_) {
          final didChange = _hudScaleDidChange;
          _pinchStartScale = null;
          _hudScaleDidChange = false;
          if (didChange) _schedulePersistMainLayoutGeometry();
        },
        child: child,
      ),
    );
  }

  void _collapseMissionPlanningPanelOnExternalScreen() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _missionPlanningKey.currentState
          ?.setMissionRightWaypointPanelVisible(false);
    });
  }

  bool get _isInNonMainScreen {
    return _isMissionPlanningVisible ||
        _isFlightControlSettingsVisible ||
        _isSettingsPanelVisible ||
        _isConnectionSettingsVisible ||
        _isMapSettingsVisible ||
        _isTelemetrySettingsVisible ||
        _isInterfaceSettingsVisible ||
        _isVirtualJoystickSettingsVisible ||
        _isPhysicalJoystickSettingsVisible ||
        _isElrsTransmitterSettingsVisible ||
        _isVoiceSettingsVisible ||
        _isVoiceControlVisible ||
        _isLanguageSettingsVisible ||
        _isAISettingsVisible ||
        _isDtu4gSettingsVisible ||
        _isRemoteAssistVisible ||
        _isVideoSettingsVisible ||
        _isRtkNtripSettingsVisible ||
        _isFirmwareUpdateVisible ||
        _isRemoteIdVisible ||
        _isUomRegistrationVisible ||
        _isAboutVisible ||
        _isFlightControllerManualVisible ||
        _isFlightRecordVisible ||
        _isMoreDataVisible ||
        _isAnalyzeToolsVisible ||
        _isAIAssistantWindowVisible;
  }

  void _enterMissionPlanning() {
    _invalidateMainMapOptionsCache();
    setState(() {
      _isMissionPlanningVisible = true;
      _isMissionPlanningSidePanelExpanded = true;
      _isFlightControlSettingsVisible = false;
      _isRightPanelVisible = false;
      _isUIOverlayVisible = true;
    });
    _ensureMissionPlanningPanelExpandedOnEnter();
    _invalidateMissionMapEmbeddedLayersAfterLayoutChange();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _missionPlanningMapRevision.value++;
    });
  }

  void _enterFlightControlSettings() {
    setState(() {
      _isFlightControlSettingsVisible = true;
      _isMissionPlanningVisible = false;
      _isRightPanelVisible = false;
      _isUIOverlayVisible = true;
    });
    _collapseMissionPlanningPanelOnExternalScreen();
  }

  /// MSP 协议识别后延迟打开飞控设置，避免与连接/拉参 UI 更新叠加导致卡顿或闪退。
  void _scheduleMspAutoOpenFlightControlSettings() {
    _mspAutoOpenFcSettingsTimer?.cancel();
    _mspAutoOpenFcSettingsTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      if (_isFlightControlSettingsVisible) return;
      final cs = ConnectionService();
      if (!cs.isConnected || cs.detectedProtocol != ProtocolType.msp) return;
      setState(() {
        _isRightPanelVisible = true;
        _isFlightControlSettingsVisible = true;
        _isSettingsPanelVisible = false;
        _isConnectionSettingsVisible = false;
        _isMapSettingsVisible = false;
        _isTelemetrySettingsVisible = false;
        _isInterfaceSettingsVisible = false;
        _isVirtualJoystickSettingsVisible = false;
        _isElrsTransmitterSettingsVisible = false;
        _isVoiceSettingsVisible = false;
        _isVoiceControlVisible = false;
        _isAISettingsVisible = false;
        _isDtu4gSettingsVisible = false;
        _isAboutVisible = false;
        _isFlightControllerManualVisible = false;
        _isFlightRecordVisible = false;
        _isMoreDataVisible = false;
        _isAnalyzeToolsVisible = false;
        _isMissionPlanningVisible = false;
        _isVideoSettingsVisible = false;
        _isFirmwareUpdateVisible = false;
        _isRemoteIdVisible = false;
        _isUomRegistrationVisible = false;
      });
      _collapseMissionPlanningPanelOnExternalScreen();
    });
  }

  /// 处理Apply生命周期变化
  /// 确保Apply在后台时继续运行，恢复时正确恢复状态
  @override
  void didHaveMemoryPressure() {
    super.didHaveMemoryPressure();
    CrashLogService.instance.recordEvent(
      'memory_pressure',
      'ground_station low memory warning',
    );
    AppPerformanceHints.trimCachesOnMemoryPressure();
  }

  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      unawaited(_persistMainLayoutGeometry());
      _flightPathUpdateTimer?.cancel();
      _flightPathUpdateTimer = null;
    } else if (state == AppLifecycleState.resumed) {
      _lastSyncedFlightTrailRevision = -1;
      _scheduleNextFlightPathPoll();
    }
    debugPrint('🔄 [生命周期] Apply状态变化: $_lastLifecycleState -> $state');

    if (_lastLifecycleState == AppLifecycleState.resumed &&
        state == AppLifecycleState.paused) {
      // Apply进入后台
      debugPrint('📱 [生命周期] Apply进入后台，保持运行状态');
      // 不停止任何服务，让Apply在后台继续运行
      // 这样可以保持连接和数据接收
    } else if (_lastLifecycleState == AppLifecycleState.paused &&
        state == AppLifecycleState.resumed) {
      // Apply从后台恢复
      debugPrint('✅ [生命周期] Apply从后台恢复，重新初始化UI');

      AgcSystemUi.applyImmersiveFullscreen();
      if (_lockGroundStationLandscape) {
        unawaited(MobileOrientationHelper.lockLandscapeForGroundStation());
      } else if (widget.phoneTelemetryMode) {
        unawaited(MobileOrientationHelper.lockLandscapeForTelemetry());
      }

      // 强制刷新UI，避免黑屏
      if (mounted) {
        setState(() {
          // 触发UI重建
        });
      }

      // 确保连接服务继续运行
      final connectionService = ConnectionService();
      if (connectionService.isConnected) {
        debugPrint('✅ [生命周期] 连接服务已连接，保持运行');
      } else {
        debugPrint('⚠️ [生命周期] 连接服务未连接，尝试静默重连');
        unawaited(connectionService.reconnectIfNeededAfterResume());
      }
    } else if (state == AppLifecycleState.resumed) {
      // Apply首次启动或从其他状态恢复（Android 切后台回来常见 inactive→resumed）
      debugPrint('🚀 [生命周期] Apply已恢复运行');

      AgcSystemUi.applyImmersiveFullscreen();

      // 强制刷新UI
      if (mounted) {
        setState(() {
          // 触发UI重建
        });
      }
      if (_lastLifecycleState == AppLifecycleState.inactive ||
          _lastLifecycleState == AppLifecycleState.paused) {
        final connectionService = ConnectionService();
        if (!connectionService.isConnected) {
          unawaited(connectionService.reconnectIfNeededAfterResume());
        }
      }
    }

    if (state == AppLifecycleState.resumed && mounted) {
      // 从后台恢复后系统常已结束 STT 会话，按偏好重新拉起连续监听
      _scheduleVoiceListenSyncFromPrefs();
    }

    _lastLifecycleState = state;
  }

  @override
  Widget build(BuildContext context) {
    // 让遥测 HUD 配色随应用主题（深色 Space / 浅色 Daylight）切换。
    TelemetryHudTheme.applyBrightness(Theme.of(context).brightness);
    if (_isDtuTrackingShellVisible || _isDtu4gSettingsVisible) {
      context.watch<DtuTrackingProvider>();
    }
    _syncDtuTrackingForOrientation(
      widget.phoneTelemetryMode
          ? Orientation.landscape
          : MediaQuery.orientationOf(context),
    );
    // 全屏地图用无 padding 的 MediaQuery；顶栏等需自行避让系统区。
    // edge-to-edge 下 padding.top 可能为 0，须与 viewPadding.top 取大，否则仍会顶到刘海/状态栏。
    final mediaQuery = MediaQuery.of(context);
    final topSafeInset = math.max(
      mediaQuery.padding.top,
      mediaQuery.viewPadding.top,
    );
    // 与 _buildTopStatusBar 区域大致对齐，供任务规划/右侧竖条与顶栏错开
    final double kGroundStationTopBarBodyHeight =
        _groundStationTopBarBodyHeight(context);
    // 任务规划内嵌顶栏/右侧面板起点：必须在主顶栏（约 46dp）之下。
    // Android edge-to-edge 时常有 topSafeInset==0，若回退 28dp 会导致右栏「全选航点」等与顶栏右侧（设置/头像）重叠。
    const double kMissionChromeTopGap = 6.0;
    double missionChromeTop =
        topSafeInset + kGroundStationTopBarBodyHeight + kMissionChromeTopGap;
    // HUD 主界面：任务规划叠在遥测顶栏之下；经典布局：规划顶栏独占顶部。
    if (_isMissionPlanningVisible) {
      if (_telemetryHudBaseEligible(context)) {
        missionChromeTop = topSafeInset +
            TelemetryHudTheme.topBarHeight +
            kMissionChromeTopGap;
      } else {
        missionChromeTop = topSafeInset + kMissionChromeTopGap;
      }
    }
    if (!Platform.isAndroid && !Platform.isIOS && topSafeInset <= 0) {
      missionChromeTop = math.max(missionChromeTop, 28.0);
    }
    // 主界面「弹出任务规划」箭头略低于任务规划顶栏基准
    final missionPlanningPopoutEntryTop = missionChromeTop + 10.0;
    // 右侧竖条：从本屏顶栏下缘再留间距，避免与遥测顶栏叠在一起
    final rightVerticalToolbarTop =
        topSafeInset + kGroundStationTopBarBodyHeight + 6.0;
    final noPaddingMediaQuery = mediaQuery.copyWith(
      padding: EdgeInsets.zero,
      viewPadding: EdgeInsets.zero,
      viewInsets: EdgeInsets.zero,
    );

    return PopScope(
      canPop: widget.phoneTelemetryMode,
      onPopInvoked: (didPop) async {
        if (widget.phoneTelemetryMode) {
          if (didPop && context.mounted) {
            unawaited(_persistMainLayoutGeometry());
            MobileOrientationHelper.restoreAfterPhoneTelemetryDeferred();
          } else if (context.mounted) {
            await _popPhoneTelemetryHub();
          }
          return;
        }
        if (didPop) return; // 如果已经弹出，直接返回

        // 视频全屏时返回键先退出全屏，不弹「退出应用」
        if (_isVideoFullscreen) {
          _videoWindowKey.currentState?.exitFullscreenFromParent();
          return;
        }

        // 显示退出确认对话框
        final shouldExit = await showDialog<bool>(
          context: context,
          barrierDismissible: false, // 点击外部不关闭
          builder: (BuildContext dialogContext) {
            final localizations = AppLocalizations.of(dialogContext)!;
            final glass = FrostedGlassTheme.of(dialogContext);
            final isDark =
                Theme.of(dialogContext).brightness == Brightness.dark;
            return AlertDialog(
              backgroundColor: isDark ? glass.controlBackground : Colors.white,
              surfaceTintColor: Colors.transparent,
              title: Text(
                localizations.exitApp,
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: Text(
                localizations.confirmExitApp,
                style: TextStyle(color: glass.textSecondary, fontSize: 16),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop(false); // 取消退出
                  },
                  child: Text(
                    localizations.cancel,
                    style: TextStyle(color: glass.textSecondary, fontSize: 16),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop(true); // 确认退出
                  },
                  child: Text(
                    localizations.exit,
                    style: const TextStyle(
                      color: Colors.red,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            );
          },
        );

        // 如果用户确认退出，则退出应用
        if (shouldExit == true && context.mounted) {
          await _persistMainLayoutGeometry();
          if (!kIsWeb && Platform.isWindows) {
            await requestWindowsForceExit();
          } else {
            SystemNavigator.pop();
          }
        }
      },
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: const Color(0xFF1A2332),
            body: MediaQuery(
              data: noPaddingMediaQuery,
              child: Builder(
                builder: (context) {
                  // 获取TelemetryProvider（用于设置回调，不用于监听）
                  final telemetryProvider =
                      Provider.of<TelemetryProvider>(context, listen: false);
                  final aiUnlocked =
                      Provider.of<AIFeatureProvider>(context, listen: false)
                          .isAiUnlocked;

                  // 如果 AI 不可用（未登录或已关闭总开关），确保悬浮窗也被关闭（避免下次打开设置后意外弹出）
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    if (!aiUnlocked && _isAIAssistantWindowVisible) {
                      setState(() {
                        _isAIAssistantWindowVisible = false;
                      });
                    }
                  });

                  // 设置命令成功回调，用于显示弹窗（只设置一次）
                  // 已关闭：取消所有命令执行成功的弹窗
                  // telemetryProvider.onCommandSuccess ??= (String message) {
                  //   CustomAlert.showSuccess(context, message, duration: const Duration(seconds: 2));
                  // };

                  // 获取初始地图中心（用于FlutterMap的initialCenter）
                  final initialCenter = _fixedMainMapInitialCenter;

                  // Android：仅当航点列表展开时隐藏地平仪；收起列表后恢复。桌面等仍仅在紧凑横屏且列表展开时隐藏。
                  final hideAttitudeForMission = _isMissionPlanningVisible &&
                      _isMissionPlanningSidePanelExpanded &&
                      (Platform.isAndroid ||
                          MissionPlanningLayoutSpec.of(context)
                              .isCompactLandscape);
                  final classicBottomCenterGap =
                      hideAttitudeForMission ? 28.0 : 110.0;

                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      if (!_isMapFullscreen && !_isVideoFullscreen)
                        Positioned.fill(
                          key: const ValueKey('main_ground_station_map'),
                          child: _buildGroundStationMapBaseLayer(
                            initialCenter: initialCenter,
                            context: context,
                          ),
                        ),
                      Positioned.fill(
                        child: GestureDetector(
                          onTap: () {
                            if (_alertHistoryExpanded.value) {
                              _alertHistoryExpanded.value = false;
                            }
                          },
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // 规则：全屏窗口在底层，小窗口在上层
                              // 1. 如果地图全屏：地图窗口在前（底层），视频窗口在后（上层，小窗口）
                              // 2. 如果视频全屏：视频窗口在前（底层），地图窗口在后（上层，小窗口）

                              // 地图全屏时：地图窗口在前（底层，全屏）
                              if (_isMapFullscreen)
                                _buildMapOverlayTelemetryHost(
                                  builder: (provider, ridNearby) {
                                    return ListenableBuilder(
                                      listenable: _flightPathGeometryRevision,
                                      builder: (context, ___) {
                                        final allPolylines =
                                            _buildMapPolylines();
                                        return MapWindowWidget(
                                          key: const ValueKey(
                                              'map_window_fullscreen'),
                                          mapController: _mapController,
                                          mapLayers: _buildMapLayers(),
                                          mapOverlay:
                                              _buildMissionMapEmbeddedOverlayForMapWindow(
                                            mapFullscreenBranch: true,
                                          ),
                                          onPointerDown:
                                              _forwardMissionMapPointerDown,
                                          onPointerMove:
                                              _forwardMissionMapPointerMove,
                                          onPointerUp:
                                              _forwardMissionMapPointerUp,
                                          onPointerHover:
                                              _forwardMissionMapPointerHover,
                                          polylines: allPolylines.isNotEmpty
                                              ? allPolylines
                                              : null,
                                          markers: _buildMapMarkers(
                                            context,
                                            provider,
                                            ridNearby,
                                            false,
                                          ),
                                          aircraftMarkers:
                                              _buildAircraftMapMarkers(
                                            context,
                                            provider,
                                          ),
                                          mapOptions: _getStableMainMapOptions(
                                            initialCenter: initialCenter,
                                            context: context,
                                          ),
                                          initialState:
                                              MapWindowState.fullscreen,
                                          onFullscreenChanged: (isFullscreen) {
                                            setState(() {
                                              if (isFullscreen) {
                                                _enterMapFullscreenLayout();
                                              } else {
                                                _isMapFullscreen = isFullscreen;
                                              }
                                            });
                                            _syncMissionMapAfterLayoutChange();
                                          },
                                          onMinimizedChanged:
                                              _onMapWindowMinimizedChanged,
                                        );
                                      },
                                    );
                                  },
                                ),

                              // 视频窗口（VideoWindowWidget内部已使用Positioned）
                              // 使用 GlobalKey 确保 VideoWindowWidget 在导航时不被销毁，保持视频流运行
                              // 当地图全屏时，强制视频显示为正常窗口（小窗口模式）
                              // 只有在视频开关开启时才显示视频窗口
                              // 关键：使用私有变量 _isVideoEnabled，确保默认值为 false
                              if (_isVideoEnabled && _videoOverlayReady)
                                RepaintBoundary(
                                  child: VideoWindowWidget(
                                    key: _videoWindowKey,
                                    onFullscreenChanged: (isFullscreen) {
                                      setState(() {
                                        _isVideoFullscreen = isFullscreen;
                                        // 如果视频全屏，地图不能全屏
                                        if (isFullscreen) {
                                          _isMapFullscreen = false;
                                        }
                                        // 当退出全屏时，恢复UI覆盖层显示
                                        if (!isFullscreen) {
                                          _isUIOverlayVisible = true;
                                        }
                                      });
                                      _syncMissionMapAfterLayoutChange();
                                    },
                                    onMinimizedChanged: (isMinimized) {
                                      setState(() {
                                        _isVideoMinimized = isMinimized;
                                        // 如果视频Minimize，地图必须全屏
                                        if (isMinimized) {
                                          _enterMapFullscreenLayout();
                                        }
                                      });
                                      _syncMissionMapAfterLayoutChange();
                                    },
                                    onSwapWithMapLayout: () {
                                      setState(() {
                                        if (_isMapFullscreen) {
                                          _isMapFullscreen = false;
                                          _isVideoFullscreen = true;
                                        } else {
                                          _enterMapFullscreenLayout();
                                        }
                                      });
                                      _syncMissionMapAfterLayoutChange();
                                    },
                                    onDoubleTap: () {
                                      // 双击全屏视频窗口，切换UI覆盖层显示/隐藏
                                      if (_isVideoFullscreen) {
                                        setState(() {
                                          _isUIOverlayVisible =
                                              !_isUIOverlayVisible;
                                        });
                                      }
                                    },
                                    forceNormal:
                                        _isMapFullscreen, // 地图全屏时，强制视频显示为小窗口
                                    preventMinimize:
                                        _isMapMinimized, // 地图Minimize时，阻止视频Minimize
                                  ),
                                ),

                              // 视频全屏时：地图窗口在后（上层，小窗口）
                              if (_isVideoFullscreen)
                                _buildMapOverlayTelemetryHost(
                                  builder: (provider, ridNearby) {
                                    return ListenableBuilder(
                                      listenable: _flightPathGeometryRevision,
                                      builder: (context, ___) {
                                        final allPolylines =
                                            _buildMapPolylines();
                                        return MapWindowWidget(
                                          key: const ValueKey(
                                              'map_window_video_pip'),
                                          mapController: _mapController,
                                          mapLayers: _buildMapLayers(),
                                          mapOverlay:
                                              _buildMissionMapEmbeddedOverlayForMapWindow(
                                            mapFullscreenBranch: false,
                                          ),
                                          onPointerDown:
                                              _forwardMissionMapPointerDown,
                                          onPointerMove:
                                              _forwardMissionMapPointerMove,
                                          onPointerUp:
                                              _forwardMissionMapPointerUp,
                                          onPointerHover:
                                              _forwardMissionMapPointerHover,
                                          polylines: allPolylines.isNotEmpty
                                              ? allPolylines
                                              : null,
                                          markers: _buildMapMarkers(
                                            context,
                                            provider,
                                            ridNearby,
                                            false,
                                          ),
                                          aircraftMarkers:
                                              _buildAircraftMapMarkers(
                                            context,
                                            provider,
                                          ),
                                          mapOptions: _getStableMainMapOptions(
                                            initialCenter: initialCenter,
                                            context: context,
                                          ),
                                          initialState: MapWindowState.normal,
                                          onSwapWithVideo: () {
                                            setState(_enterMapFullscreenLayout);
                                            _syncMissionMapAfterLayoutChange();
                                          },
                                          onFullscreenChanged: (isFullscreen) {
                                            setState(() {
                                              if (isFullscreen) {
                                                _enterMapFullscreenLayout();
                                              } else {
                                                _isMapFullscreen = isFullscreen;
                                              }
                                            });
                                            _syncMissionMapAfterLayoutChange();
                                          },
                                          onMinimizedChanged:
                                              _onMapWindowMinimizedChanged,
                                        );
                                      },
                                    );
                                  },
                                ),

                              // 地图/3D 切换与离线控件见 [_buildMainMapCornerControlsOverlay]（置于 Stack 较后层，避免被底栏遮挡）

                              // 经典布局（参考备份）：地平仪与底部状态栏分离，固定位置不随菜单变化，仅在 2D 地图显示
                              // 任务规划弹出时隐藏底部状态栏和地平仪
                              if ((!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_is3DViewEnabled &&
                                  _attitudeIndicatorStyle == 0 &&
                                  !_isMissionPlanningVisible &&
                                  !_useTelemetryHudLayout(context)) ...[
                                // 底部状态栏（中间留空与地平仪对齐），right: 0 固定不随菜单变化
                                Positioned(
                                  bottom: 10,
                                  left: 0,
                                  right: 0,
                                  child: Builder(
                                    builder: (context) {
                                      final flightPath =
                                          List<LatLng>.from(_flightPath);
                                      return Selector<TelemetryProvider,
                                          String>(
                                        selector: (_, p) =>
                                            _classicBottomStatusDigest(p),
                                        builder: (context, _, __) {
                                          final provider =
                                              Provider.of<TelemetryProvider>(
                                            context,
                                            listen: false,
                                          );
                                          final latestTelemetry =
                                              provider.telemetryData;
                                          final homePosition =
                                              _getEffectiveHomePosition(
                                                      provider) ??
                                                  _homePosition;
                                          return RepaintBoundary(
                                            child: _buildBottomDataPanel(
                                              latestTelemetry,
                                              _bottomStatusBarKey,
                                              homePosition,
                                              flightPath,
                                              fontScale: 1.0,
                                              centerGap: classicBottomCenterGap,
                                            ),
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                                // 地平仪（独立，bottom: -30 可超出屏幕），right: 0 固定不随菜单变化
                                if (!hideAttitudeForMission)
                                  Selector<TelemetryProvider, String>(
                                    selector: (_, p) =>
                                        _classicAttitudeBallDigest(p),
                                    builder: (context, _, __) {
                                      const double attitudeBottom = -30.0;
                                      const double attitudeDiameter = 160.0;
                                      final latestTelemetry =
                                          Provider.of<TelemetryProvider>(
                                        context,
                                        listen: false,
                                      ).telemetryData;
                                      return Positioned(
                                        bottom: attitudeBottom,
                                        left: 0,
                                        right: 0,
                                        child: Center(
                                          child: RepaintBoundary(
                                            child: SizedBox(
                                              width: attitudeDiameter,
                                              height: attitudeDiameter,
                                              child: _buildAttitudeIndicator(
                                                  latestTelemetry,
                                                  attitudeDiameter),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                              ],

                              // MP 风格：1:1 正方形，支持拖动与缩放（经典布局 + HUD 布局可选）。
                              if ((!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_is3DViewEnabled &&
                                  !hideAttitudeForMission &&
                                  !_isFlightControlSettingsVisible &&
                                  !_isAnalyzeToolsVisible &&
                                  _showMpAttitudeBlock(context))
                                ListenableBuilder(
                                  listenable: Listenable.merge([
                                    _flightPathGeometryRevision,
                                    _flightDurationUiRevision,
                                    _mpHudTelemetryRevision,
                                  ]),
                                  builder: (context, _) {
                                    _ensureMpHudTelemetryListener();
                                    final provider =
                                        Provider.of<TelemetryProvider>(context,
                                            listen: false);
                                    return _buildMpStyleBlockPositioned(
                                      provider.telemetryData,
                                      provider,
                                    );
                                  },
                                ),

                              // HUD 附图姿态球：罗盘 + ALT/V.S 竖尺（经典/HUD 均可选）。
                              if ((!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_is3DViewEnabled &&
                                  !hideAttitudeForMission &&
                                  !_isFlightControlSettingsVisible &&
                                  !_isAnalyzeToolsVisible &&
                                  _usesHudAttitudeStyle(context) &&
                                  (_showTelemetryHudAttitude(context) ||
                                      (!_useTelemetryHudLayout(context) &&
                                          _attitudeIndicatorStyle == 2)))
                                _buildTelemetryHudAttitudePositioned(context),

                              // 透明覆盖层，用于关闭菜单（只覆盖左侧区域，不覆盖右侧面板）
                              // 只在视频非全屏或UI覆盖层可见时显示（避免在全屏视频隐藏UI时还能点击关闭菜单）
                              if ((!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  _isRightPanelVisible &&
                                  !_isMissionPlanningVisible &&
                                  !widget.phoneTelemetryMode &&
                                  !_useTelemetryHudLayout(context))
                                Positioned(
                                  top: 0,
                                  bottom: 0,
                                  left: 0,
                                  right: 300, // 右侧面板宽度为300，覆盖层不覆盖这个区域
                                  child: GestureDetector(
                                    onTap: () async {
                                      // 升级固件/下载固件中：禁止直接“点地图关闭”，需要弹窗确认（复用返回逻辑）
                                      if (_isFirmwareUpdateVisible) {
                                        final canClose =
                                            await _firmwareUpdateController
                                                .requestClose();
                                        if (!canClose) return;
                                      }

                                      if (!mounted) return;
                                      setState(() {
                                        // 关闭右侧面板和所有子界面
                                        _isRightPanelVisible = false;
                                        _isSettingsPanelVisible = false;
                                        _isConnectionSettingsVisible = false;
                                        _isMoreDataVisible = false;
                                        _isFlightRecordVisible = false;
                                        _isFlightControllerManualVisible =
                                            false;
                                        _isMapSettingsVisible = false;
                                        _isTelemetrySettingsVisible = false;
                                        _isInterfaceSettingsVisible = false;
                                        _isVirtualJoystickSettingsVisible =
                                            false;
                                        _isElrsTransmitterSettingsVisible =
                                            false;
                                        _isVoiceSettingsVisible = false;
                                        _isVoiceControlVisible = false;
                                        _isLanguageSettingsVisible = false;
                                        _isAISettingsVisible = false;
                                        _isDtu4gSettingsVisible = false;
                                        _isVideoSettingsVisible = false;
                                        _isRtkNtripSettingsVisible = false;
                                        _isFirmwareUpdateVisible = false;
                                        _isRemoteIdVisible = false;
                                        _isUomRegistrationVisible = false;
                                        _isAboutVisible = false;
                                        _isFlightModeSelectorVisible =
                                            false; // 关闭飞行模式选择面板
                                      });
                                    },
                                    child: Container(
                                      color: Colors.transparent,
                                    ),
                                  ),
                                ),

                              // 飞控设置界面（全屏显示，带高斯模糊背景）
                              if (_isFlightControlSettingsVisible)
                                Positioned.fill(
                                  child: FlightControlSettingsRouterScreen(
                                    onBack: () {
                                      setState(() {
                                        _isFlightControlSettingsVisible = false;
                                        _isRightPanelVisible = false;
                                        _pendingFilePath = null; // 清除待处理的文件路径
                                      });
                                    },
                                  ),
                                ),

                              // 分析工具（全屏）
                              if (_isAnalyzeToolsVisible)
                                Positioned.fill(
                                  child: AnalyzeToolsScreen(
                                    onBack: () {
                                      setState(() {
                                        _isAnalyzeToolsVisible = false;
                                      });
                                    },
                                  ),
                                ),

                              // 任务规划界面（复用主地图，仅叠加规划UI）
                              GroundStationMissionPlanningSlot(
                                missionPlanningKey: _missionPlanningKey,
                                mapController: _mapController,
                                mapSource: _currentMapSource,
                                mapLayerType: _currentMapLayerType,
                                showPlanningChrome: _isMissionPlanningVisible,
                                topOverlayInset: missionChromeTop,
                                useTelemetryHudChrome:
                                    _telemetryHudBaseEligible(context) &&
                                        _isMissionPlanningVisible,
                                onBack: () {
                                  if (!mounted) return;
                                  _cancelMissionPlanningMapTapDetection();
                                  _missionPlanningKey.currentState
                                      ?.syncMissionDraftToProvider();
                                  setState(() {
                                    _isMissionPlanningVisible = false;
                                    _missionMapGesturesLocked = false;
                                  });
                                },
                                onWaypointSidePanelVisibilityChanged:
                                    (expanded) {
                                  if (!mounted) return;
                                  if (!expanded) {
                                    _cancelMissionPlanningMapTapDetection();
                                  }
                                  setState(() =>
                                      _isMissionPlanningSidePanelExpanded =
                                          expanded);
                                  _invalidateMainMapOptionsCache();
                                  _invalidateMissionMapEmbeddedLayersAfterLayoutChange();
                                },
                                onMainMapDisplayChanged: (source, layerType) {
                                  setState(() {
                                    _currentMapSource = source;
                                    _currentMapLayerType = layerType;
                                  });
                                  _invalidateMapTileLayerCache();
                                  _scheduleMainMapTileRepaintKick();
                                  _storageService.saveMapSource(source.index);
                                  _storageService.saveMapLayerType(layerType);
                                },
                                onMapLayersInvalidated: () {
                                  if (!mounted) return;
                                  _missionPlanningMapRevision.value++;
                                },
                                onMapGesturesLockChanged:
                                    _onMissionMapGesturesLockChanged,
                                mapFollowAircraft: _isFollowingAircraft,
                              ),

                              // 主界面右上角任务规划 / 飞控设置入口（经典布局；HUD 模式改由右侧竖条 [TelemetryHudRightRail]）
                              if ((!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_isInNonMainScreen &&
                                  !_useTelemetryHudLayout(context))
                                Positioned(
                                  top: missionPlanningPopoutEntryTop,
                                  right: 8,
                                  child: Builder(
                                    builder: (context) {
                                      final glass =
                                          FrostedGlassTheme.of(context);
                                      final loc = AppLocalizations.of(context)!;
                                      return Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (!_isMissionPlanningVisible)
                                            Tooltip(
                                              message: loc.missionPlanning,
                                              child:
                                                  FrostedGlassButtonBackground(
                                                radius: AgcRadius.sm,
                                                padding:
                                                    const EdgeInsets.all(8),
                                                onTap: _enterMissionPlanning,
                                                child: Icon(
                                                  Icons.chevron_left,
                                                  color: glass.iconColor,
                                                  size: 24,
                                                ),
                                              ),
                                            ),
                                          if (!_isFlightControlSettingsVisible)
                                            const SizedBox(height: 8),
                                          if (!_isFlightControlSettingsVisible)
                                            Tooltip(
                                              message:
                                                  loc.flightControlSettings,
                                              child:
                                                  FrostedGlassButtonBackground(
                                                radius: AgcRadius.sm,
                                                padding:
                                                    const EdgeInsets.all(8),
                                                onTap:
                                                    _enterFlightControlSettings,
                                                child: Icon(
                                                  Icons.flight,
                                                  color:
                                                      AgcPalette.flightControl,
                                                  size: 22,
                                                ),
                                              ),
                                            ),
                                        ],
                                      );
                                    },
                                  ),
                                ),

                              // 右侧垂直控制按钮（放在最后，确保显示在最上层，不被其他元素遮挡）
                              // 只在右侧面板不可见且不在其他全屏界面时显示
                              // 全屏视频时，双击视频窗口会切换UI覆盖层（包括右侧垂直控制按钮）的显示/隐藏
                              // 任务规划进行中但已收起航点列表时，仍显示右侧竖条（与收回列表后主界面一致）。
                              if ((!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_isRightPanelVisible &&
                                  !_isFlightControlSettingsVisible &&
                                  !_useTelemetryHudLayout(context) &&
                                  (!_isMissionPlanningVisible ||
                                      !_isMissionPlanningSidePanelExpanded))
                                Positioned(
                                  top: rightVerticalToolbarTop,
                                  bottom: 8,
                                  right: 8,
                                  // 在「顶栏以下～距底」范围内垂直居中；此前用 topCenter 会整列贴顶，显得不居中
                                  child: Center(
                                    child: _buildRightControlButtons(),
                                  ),
                                ),

                              // 顶部状态栏（放在最后，确保显示在最顶层，不受地图和视频窗口切换影响）
                              // 只在主界面显示，其他界面（飞控设置、任务规划等）不显示
                              // 使用Consumer确保数据实时更新，使用RepaintBoundary优化性能
                              // 注意：顶部状态栏保持全宽显示，即使主菜单弹出时也保持全宽，允许被主菜单覆盖（显示在主菜单下层）
                              // 只在视频非全屏或UI覆盖层可见时显示
                              if ((!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_isFlightControlSettingsVisible &&
                                  !_isAnalyzeToolsVisible &&
                                  _showTelemetryHudTopBar(context))
                                Positioned(
                                  top: topSafeInset,
                                  left: 0,
                                  right: 0,
                                  child: ValueListenableBuilder<bool>(
                                    valueListenable: _alertHistoryExpanded,
                                    builder:
                                        (context, alertHistoryExpanded, _) {
                                      return TelemetryHudTopBar(
                                        // 返回改由左上角大圆「返回枢纽」承担。
                                        showBack: false,
                                        useRelativeAltitude:
                                            _selectedAltitudeType ==
                                                AltitudeType.relative,
                                        onBack: _popPhoneTelemetryHub,
                                        onFlightModeTap:
                                            _buildTelemetryHudCallbacks()
                                                .onFlightModeTap,
                                        onLockTap: () {
                                          final provider =
                                              Provider.of<TelemetryProvider>(
                                                  context,
                                                  listen: false);
                                          _showLockStatusDialog(context,
                                              provider.isArmedForDisplay);
                                        },
                                        onSettingsTap:
                                            _onTelemetryHudSettingsTap,
                                        onAlertHistoryTap: _toggleAlertHistory,
                                        alertHistoryExpanded:
                                            alertHistoryExpanded,
                                        lockButtonKey: _lockButtonKey,
                                        topBarKey: _topStatusBarKey,
                                      );
                                    },
                                  ),
                                ),

                              if (_showTelemetryHudSidePanel(context) &&
                                  (!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_isFlightControlSettingsVisible &&
                                  !_isAnalyzeToolsVisible)
                                ListenableBuilder(
                                  listenable: Listenable.merge([
                                    _flightPathGeometryRevision,
                                    _flightDurationUiRevision,
                                  ]),
                                  builder: (context, _) {
                                    return Selector<TelemetryProvider, bool>(
                                      selector: (_, p) =>
                                          p.connectionService.isDtuLink,
                                      builder: (context, dtuLink, __) {
                                        return Positioned(
                                          top: topSafeInset +
                                              TelemetryHudTheme.topBarHeight +
                                              TelemetryHudTheme.sidePanelMargin,
                                          right:
                                              TelemetryHudTheme.sidePanelMargin,
                                          bottom:
                                              TelemetryHudTheme.sidePanelMargin,
                                          width: _telemetryHudSidePanelWidth(
                                            context,
                                            dtuLink: dtuLink,
                                          ),
                                          child: TelemetryHudSidePanel(
                                            stats:
                                                _buildTelemetryHudFlightStats(),
                                            callbacks:
                                                _buildTelemetryHudCallbacks(),
                                            isFollowing: _isFollowingAircraft,
                                            compact: widget
                                                    .phoneTelemetryMode ||
                                                AppBreakpoints.isPhone(context),
                                            onCollapse: () => setState(
                                              () =>
                                                  _isTelemetryHudSidePanelVisible =
                                                      false,
                                            ),
                                          ),
                                        );
                                      },
                                    );
                                  },
                                ),

                              if (_useTelemetryHudLayout(context) &&
                                  !_is3DViewEnabled &&
                                  !_showTelemetryHudSidePanel(context) &&
                                  (!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_isFlightControlSettingsVisible &&
                                  !_isAnalyzeToolsVisible)
                                Positioned(
                                  right: TelemetryHudTheme.sidePanelMargin,
                                  top: topSafeInset +
                                      TelemetryHudTheme.topBarHeight +
                                      TelemetryHudTheme.sidePanelMargin,
                                  child: TelemetryHudRightRail(
                                    showFlightPanelHandle:
                                        !_showTelemetryHudSidePanel(context),
                                    showMissionPlanning:
                                        !_isMissionPlanningVisible,
                                    showFlightControlSettings:
                                        !_isFlightControlSettingsVisible,
                                    flightPanelTooltip:
                                        AppLocalizations.of(context)!
                                            .flightStatus,
                                    missionPlanningTooltip:
                                        AppLocalizations.of(context)!
                                            .missionPlanning,
                                    flightControlSettingsTooltip:
                                        AppLocalizations.of(context)!
                                            .flightControlSettings,
                                    onOpenFlightPanel: () => setState(
                                      () => _isTelemetryHudSidePanelVisible =
                                          true,
                                    ),
                                    onOpenMissionPlanning:
                                        _enterMissionPlanning,
                                    onOpenFlightControlSettings:
                                        _enterFlightControlSettings,
                                  ),
                                ),

                              if (_telemetryHudBaseEligible(context) &&
                                  !_is3DViewEnabled &&
                                  (!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_isFlightControlSettingsVisible &&
                                  !_isAnalyzeToolsVisible)
                                TelemetryHudMapTools(
                                  top: topSafeInset +
                                      TelemetryHudTheme.topBarHeight +
                                      TelemetryHudTheme.sidePanelMargin +
                                      (widget.phoneTelemetryMode
                                          ? TelemetryHudTheme.backButtonSize +
                                              32
                                          : 0),
                                  onLocate: _phoneTelemetryLocateAircraft,
                                  isFollowing: _isFollowingAircraft,
                                  onFollowToggle: _toggleMapFollowAircraft,
                                ),

                              // 左上角「返回枢纽」大圆按钮（仅手机遥测路由）。
                              if (widget.phoneTelemetryMode &&
                                  !_is3DViewEnabled &&
                                  (!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_isFlightControlSettingsVisible &&
                                  !_isAnalyzeToolsVisible)
                                TelemetryHudBackHubButton(
                                  onBack: _popPhoneTelemetryHub,
                                  label:
                                      AppLocalizations.of(context)!.returnToHub,
                                  top: topSafeInset +
                                      TelemetryHudTheme.topBarHeight +
                                      TelemetryHudTheme.sidePanelMargin,
                                  left: TelemetryHudTheme.toolLeft,
                                ),

                              if ((!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_isFlightControlSettingsVisible &&
                                  !_isAnalyzeToolsVisible &&
                                  !_useTelemetryHudLayout(context) &&
                                  !_isMissionPlanningVisible)
                                Positioned(
                                  top: topSafeInset,
                                  left: 0,
                                  right: 0,
                                  child: Selector<TelemetryProvider, String>(
                                    selector: (_, p) => _topStatusBarDigest(p),
                                    builder: (context, _, __) {
                                      final provider =
                                          Provider.of<TelemetryProvider>(
                                        context,
                                        listen: false,
                                      );
                                      return RepaintBoundary(
                                        child: _buildTopStatusBar(
                                            provider.telemetryData, provider),
                                      );
                                    },
                                  ),
                                ),

                              if (_voiceSttBubbleText != null &&
                                  (!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_isFlightControlSettingsVisible &&
                                  !_isAnalyzeToolsVisible)
                                Positioned(
                                  top: topSafeInset +
                                      kGroundStationTopBarBodyHeight +
                                      6,
                                  left: 12,
                                  right: 12,
                                  child: IgnorePointer(
                                    child: Builder(
                                      builder: (bubbleContext) {
                                        final glass =
                                            FrostedGlassTheme.of(bubbleContext);
                                        return Material(
                                          color: Colors.transparent,
                                          elevation: 6,
                                          shadowColor: Colors.black
                                              .withValues(alpha: 0.35),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: glass.panelBackground
                                                  .withValues(alpha: 0.94),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: glass.panelBorder
                                                    .withValues(alpha: 0.45),
                                              ),
                                            ),
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Icon(
                                                  Icons.mic_none_rounded,
                                                  size: 20,
                                                  color: glass.textSecondary,
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    _voiceSttBubbleText!,
                                                    maxLines: 4,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: glass.textPrimary,
                                                      fontSize: 14,
                                                      height: 1.25,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),

                              if ((!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_isFlightControlSettingsVisible &&
                                  !_isAnalyzeToolsVisible &&
                                  !_isInNonMainScreen)
                                Builder(
                                  builder: (context) {
                                    final alertService = context
                                        .read<TelemetryProvider>()
                                        .alertService;
                                    final bubbleTop = topSafeInset +
                                        _groundStationTopBarBodyHeight(
                                            context) +
                                        6;
                                    final bubbleLeft =
                                        _telemetryHudBaseEligible(context)
                                            ? TelemetryHudTheme
                                                .leftRailClearance
                                            : 12.0;
                                    return AlertBubbleOverlay(
                                      alertService: alertService,
                                      top: bubbleTop,
                                      horizontalPadding: bubbleLeft,
                                    );
                                  },
                                ),

                              if ((!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_isFlightControlSettingsVisible &&
                                  !_isInNonMainScreen)
                                Positioned.fill(
                                  child: ValueListenableBuilder<bool>(
                                    valueListenable: VoiceControlService
                                        .instance.wakeCommandSessionActive,
                                    builder: (context, active, _) {
                                      if (!active)
                                        return const SizedBox.shrink();
                                      final loc = AppLocalizations.of(context);
                                      return VoiceWakeListeningPulse(
                                        hint: loc?.voiceWakeListeningHint ?? '',
                                      );
                                    },
                                  ),
                                ),

                              // 地图右下角：离线 / 图层 / 3D（置于底栏与姿态球之上）
                              if (_showMainMapCornerControls(context) &&
                                  !_is3DViewEnabled)
                                Selector<TelemetryProvider, bool>(
                                  selector: (_, p) =>
                                      p.connectionService.isDtuLink,
                                  builder: (context, dtuLink, _) {
                                    return _buildMainMapCornerControlsOverlay(
                                      context,
                                      dtuLink: dtuLink,
                                    );
                                  },
                                ),

                              // 右侧菜单面板（放在最后，确保在最上层，包括主菜单，显示在顶部状态栏之上）
                              // 只在视频非全屏或UI覆盖层可见时显示
                              // 全屏视频时，双击视频窗口会切换UI覆盖层（包括右侧面板）的显示/隐藏
                              if ((!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  _isRightPanelVisible &&
                                  !_isFlightControlSettingsVisible &&
                                  !widget.phoneTelemetryMode &&
                                  !_useTelemetryHudLayout(context))
                                Positioned(
                                  top: 0,
                                  bottom: 0,
                                  right: 0,
                                  // 连接设置/RTK 时全屏（left: 0），否则右侧固定 300 宽
                                  left: (_isConnectionSettingsVisible ||
                                          _isRtkNtripSettingsVisible ||
                                          _isPhysicalJoystickSettingsVisible ||
                                          _isElrsTransmitterSettingsVisible)
                                      ? 0
                                      : null,
                                  width: (_isConnectionSettingsVisible ||
                                          _isRtkNtripSettingsVisible ||
                                          _isPhysicalJoystickSettingsVisible ||
                                          _isElrsTransmitterSettingsVisible)
                                      ? null
                                      : 300,
                                  child: _buildRightPanel(telemetryProvider),
                                ),

                              // 健康状态面板（放在最后，确保显示在最上层，不被其他元素遮挡）
                              // 显示在健康状态按钮下方，靠右显示，避免与历史报警窗口重叠
                              // 只在视频非全屏或UI覆盖层可见时显示
                              if (_isHealthStatusExpanded &&
                                  (!_isVideoFullscreen ||
                                      _isUIOverlayVisible) &&
                                  !_isFlightControlSettingsVisible &&
                                  !_isMissionPlanningVisible)
                                Builder(
                                  builder: (context) {
                                    // 获取顶部状态栏的高度
                                    double topOffset = 0;
                                    final RenderBox? topStatusBarBox =
                                        _topStatusBarKey.currentContext
                                            ?.findRenderObject() as RenderBox?;
                                    if (topStatusBarBox != null &&
                                        topStatusBarBox.hasSize) {
                                      topOffset = topSafeInset +
                                          topStatusBarBox.size.height;
                                    } else {
                                      topOffset = topSafeInset +
                                          kGroundStationTopBarBodyHeight;
                                    }

                                    // 获取健康状态按钮的位置
                                    double leftOffset = 0;
                                    final RenderBox? healthButtonBox =
                                        _healthStatusButtonKey.currentContext
                                            ?.findRenderObject() as RenderBox?;
                                    if (healthButtonBox != null &&
                                        healthButtonBox.hasSize &&
                                        healthButtonBox.attached) {
                                      try {
                                        final Offset buttonPosition =
                                            healthButtonBox
                                                .localToGlobal(Offset.zero);
                                        final double buttonWidth =
                                            healthButtonBox.size.width;
                                        // 面板左边缘对齐按钮左边缘，但考虑到历史报警窗口在左侧（宽度约267），
                                        // 如果按钮位置太靠左，则向右偏移，确保不重叠
                                        final double screenWidth =
                                            MediaQuery.of(context).size.width;
                                        const double alertPanelWidth =
                                            267; // 历史报警面板宽度
                                        const double panelWidth =
                                            300; // 健康状态面板宽度

                                        if (buttonPosition.dx <
                                            alertPanelWidth + 20) {
                                          // 如果按钮位置太靠左，面板靠右显示
                                          leftOffset = screenWidth -
                                              panelWidth -
                                              8; // 右边留8px边距
                                        } else {
                                          // 否则面板显示在按钮下方，左边缘对齐按钮左边缘
                                          leftOffset = buttonPosition.dx;
                                          // 确保面板不会超出屏幕右边界
                                          if (leftOffset + panelWidth >
                                              screenWidth - 8) {
                                            leftOffset =
                                                screenWidth - panelWidth - 8;
                                          }
                                        }
                                      } catch (e) {
                                        debugPrint('⚠️ [健康状态面板] 获取按钮位置失败: $e');
                                        // 如果获取位置失败，默认靠右显示
                                        final double screenWidth =
                                            MediaQuery.of(context).size.width;
                                        const double panelWidth = 300;
                                        leftOffset =
                                            screenWidth - panelWidth - 8;
                                      }
                                    } else {
                                      // 如果无法获取按钮位置，默认靠右显示
                                      final double screenWidth =
                                          MediaQuery.of(context).size.width;
                                      const double panelWidth = 300;
                                      leftOffset = screenWidth - panelWidth - 8;
                                    }

                                    return Positioned(
                                      top: topOffset, // 顶部对齐状态栏下边缘
                                      left: leftOffset, // 左边缘位置（按钮下方或靠右）
                                      child: GestureDetector(
                                        // 阻止点击健康状态面板时触发外层的GestureDetector
                                        onTap: () {},
                                        child:
                                            Selector<TelemetryProvider, String>(
                                          selector: (_, p) =>
                                              _healthOverlayDigest(p),
                                          builder: (context, _, __) {
                                            final provider =
                                                Provider.of<TelemetryProvider>(
                                              context,
                                              listen: false,
                                            );
                                            return _HealthStatusPanelStateful(
                                              telemetryData:
                                                  provider.telemetryData,
                                              isConnected: provider.isConnected,
                                              onClose: () {
                                                setState(() {
                                                  _isHealthStatusExpanded =
                                                      false;
                                                });
                                              },
                                            );
                                          },
                                        ),
                                      ),
                                    );
                                  },
                                ),

                              ValueListenableBuilder<bool>(
                                valueListenable: _alertHistoryExpanded,
                                builder: (context, isAlertHistoryExpanded, _) {
                                  if (!isAlertHistoryExpanded ||
                                      (_isVideoFullscreen &&
                                          !_isUIOverlayVisible) ||
                                      _isFlightControlSettingsVisible ||
                                      _isMissionPlanningVisible) {
                                    return const SizedBox.shrink();
                                  }

                                  double topOffset = topSafeInset +
                                      kGroundStationTopBarBodyHeight;
                                  final RenderBox? topStatusBarBox =
                                      _topStatusBarKey.currentContext
                                          ?.findRenderObject() as RenderBox?;
                                  if (topStatusBarBox != null &&
                                      topStatusBarBox.hasSize) {
                                    topOffset = topSafeInset +
                                        topStatusBarBox.size.height;
                                  }

                                  return Positioned(
                                    top: topOffset,
                                    left: 0,
                                    child: GestureDetector(
                                      onTap: () {},
                                      child: Builder(
                                        builder: (context) {
                                          final alertService =
                                              Provider.of<TelemetryProvider>(
                                            context,
                                            listen: false,
                                          ).alertService;
                                          return ListenableBuilder(
                                            listenable: alertService,
                                            builder: (context, child) {
                                              return AlertHistoryPanelWidget(
                                                alerts:
                                                    alertService.alertHistory,
                                                onClearAlerts: () {
                                                  alertService.clearHistory();
                                                },
                                              );
                                            },
                                          );
                                        },
                                      ),
                                    ),
                                  );
                                },
                              ),

                              // 同时监听登录态与 AI 开关，避免仅依赖 isAiUnlocked 时
                              // Auth 恢复/绑定顺序导致 Selector 不刷新。
                              Selector2<AIFeatureProvider, AuthProvider, bool>(
                                selector: (_, ai, auth) =>
                                    auth.isLoggedIn && ai.aiFeatureEnabled,
                                builder: (context, aiFeatureUnlocked, _) {
                                  if (!aiFeatureUnlocked ||
                                      (_isVideoFullscreen &&
                                          !_isUIOverlayVisible)) {
                                    return const SizedBox.shrink();
                                  }
                                  return AIAssistantFloatingButton(
                                    screenContext: null,
                                    onTap: () {
                                      setState(() {
                                        _isAIAssistantWindowVisible = true;
                                      });
                                    },
                                  );
                                },
                              ),
                              Selector2<AIFeatureProvider, AuthProvider, bool>(
                                selector: (_, ai, auth) =>
                                    auth.isLoggedIn && ai.aiFeatureEnabled,
                                builder: (context, aiFeatureUnlocked, _) {
                                  if (!aiFeatureUnlocked ||
                                      !_isAIAssistantWindowVisible ||
                                      (_isVideoFullscreen &&
                                          !_isUIOverlayVisible)) {
                                    return const SizedBox.shrink();
                                  }
                                  return AIAssistantFloatingWindow(
                                    screenContext: null,
                                    onClose: () {
                                      setState(() {
                                        _isAIAssistantWindowVisible = false;
                                      });
                                    },
                                  );
                                },
                              ),

                              if (_isDtuTrackingShellVisible &&
                                  MediaQuery.orientationOf(context) ==
                                      Orientation.portrait)
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: DtuTrackingShellScreen(
                                    onClose: _closeDtuTrackingShell,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 顶部状态栏
  /// 构建健康状态按钮
  Widget _buildHealthStatusButton(
      TelemetryData telemetry, TelemetryProvider provider) {
    // 异步获取健康状态报告（用于显示按钮颜色）
    return FutureBuilder<HealthStatusReport>(
      future: FlightControllerHealthService.instance.performHealthCheck(
        telemetry,
        isConnected: provider.isConnected,
      ),
      builder: (context, snapshot) {
        HealthLevel level = HealthLevel.healthy;
        if (snapshot.hasData) {
          level = snapshot.data!.overallLevel;
        }

        final statusColor = _getHealthLevelColor(level);
        final statusIcon = _getHealthLevelIcon(level);

        return GestureDetector(
          onTap: () {
            setState(() {
              _isHealthStatusExpanded = !_isHealthStatusExpanded;
            });
          },
          child: Container(
            key: _healthStatusButtonKey,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              color: statusColor.withOpacity(0.2),
              borderRadius: BorderRadius.circular(AgcRadius.xs),
              border: Border.all(
                color: statusColor.withOpacity(0.5),
                width: 1,
              ),
            ),
            child: Icon(
              statusIcon,
              size: 14,
              color: statusColor,
            ),
          ),
        );
      },
    );
  }

  Color _getHealthLevelColor(HealthLevel level) {
    switch (level) {
      case HealthLevel.healthy:
        return AgcStatus.success;
      case HealthLevel.warning:
        return AgcStatus.warning;
      case HealthLevel.critical:
        return AgcStatus.danger;
    }
  }

  IconData _getHealthLevelIcon(HealthLevel level) {
    switch (level) {
      case HealthLevel.healthy:
        return Icons.check_circle;
      case HealthLevel.warning:
        return Icons.warning;
      case HealthLevel.critical:
        return Icons.error;
    }
  }

  /// 手机竖屏顶栏分两行：上行报警/设置，下行遥测，避免整行 FittedBox 压小字号。
  bool _useTwoLineTopStatusBar(BuildContext context) {
    if (kIsWeb) return false;
    try {
      if (!Platform.isAndroid && !Platform.isIOS) return false;
    } catch (_) {
      return false;
    }
    return MediaQuery.orientationOf(context) == Orientation.portrait;
  }

  double _groundStationTopBarBodyHeight(BuildContext context) {
    if (_telemetryHudBaseEligible(context)) {
      return TelemetryHudTheme.topBarHeight;
    }
    // 竖屏：报警行 + 单行遥测（FittedBox 缩放）
    return _useTwoLineTopStatusBar(context) ? 44.0 : 32.0;
  }

  /// 是否采用遥测 HUD 体系（手机遥测路由 / 桌面无右侧面板时）。
  bool _telemetryHudBaseEligible(BuildContext context) {
    if (_isFlightControlSettingsVisible || _isAnalyzeToolsVisible) {
      return false;
    }
    if (_isVideoFullscreen && !_isUIOverlayVisible) return false;
    if (widget.phoneTelemetryMode) return true;
    if (!AppBreakpoints.isPhone(context) && !_isRightPanelVisible) {
      return true;
    }
    return false;
  }

  /// 主界面 HUD 浮层（侧栏、地图工具、姿态球等）；任务规划时由规划 UI 接管右侧。
  bool _useTelemetryHudLayout(BuildContext context) {
    if (!_telemetryHudBaseEligible(context)) return false;
    return !_isMissionPlanningVisible;
  }

  /// 遥测顶栏：主界面与任务规划共用，保持飞行状态一致可见。
  bool _showTelemetryHudTopBar(BuildContext context) =>
      _telemetryHudBaseEligible(context);

  bool _showTelemetryHudSidePanel(BuildContext context) =>
      _useTelemetryHudLayout(context) && _isTelemetryHudSidePanelVisible;

  bool _usesMpAttitudeStyle() => _attitudeIndicatorStyle == 1;

  /// HUD 附图：罗盘环 + 航向徽标 + ALT/V.S 竖尺（[TelemetryHudAttitude]）。
  bool _usesHudAttitudeStyle(BuildContext context) {
    if (_attitudeIndicatorStyle == 2) return true;
    // HUD 布局下 style 0 与 HUD 样式一致（兼容旧存储）。
    if (_attitudeIndicatorStyle == 0 && _useTelemetryHudLayout(context)) {
      return true;
    }
    return false;
  }

  bool _showMpAttitudeBlock(BuildContext context) {
    if (!_usesMpAttitudeStyle()) return false;
    if (_useTelemetryHudLayout(context)) {
      return _showTelemetryHudAttitude(context);
    }
    return true;
  }

  bool _showTelemetryHudAttitude(BuildContext context) {
    if (_isFlightControlSettingsVisible || _isAnalyzeToolsVisible) return false;
    if (_isVideoFullscreen && !_isUIOverlayVisible) return false;
    return _telemetryHudBaseEligible(context);
  }

  double _telemetryHudSidePanelWidth(BuildContext context,
      {bool dtuLink = false}) {
    // 与 4G 追踪侧栏同宽，视频设置等表单不再因 compact 变窄。
    return TelemetryHudTheme.sidePanelWidthDtu;
  }

  TelemetryHudFlightStats _buildTelemetryHudFlightStats() {
    final revision = _flightPathGeometryRevision.value;
    final flightSec = _flightDurationTracker.totalSeconds;
    if (_cachedHudFlightStats != null &&
        _cachedHudFlightStatsRevision == revision &&
        _cachedHudFlightStats!.totalFlightSeconds == flightSec) {
      return _cachedHudFlightStats!;
    }
    var totalM = 0.0;
    for (var i = 1; i < _flightPath.length; i++) {
      totalM += _calculateDistance(_flightPath[i - 1], _flightPath[i]);
    }
    var maxAlt = 0.0;
    for (final alt in _flightPathAltitudeM) {
      if (alt > maxAlt) maxAlt = alt;
    }
    final stats = TelemetryHudFlightStats(
      totalDistanceKm: totalM / 1000.0,
      totalFlightSeconds: _flightDurationTracker.totalSeconds,
      maxAltitudeM: maxAlt,
      maxSpeedMs: _maxObservedGroundSpeedMs,
    );
    _cachedHudFlightStatsRevision = revision;
    _cachedHudFlightStats = stats;
    return stats;
  }

  TelemetryHudCallbacks _buildTelemetryHudCallbacks() {
    return TelemetryHudCallbacks(
      onBack: widget.phoneTelemetryMode ? _popPhoneTelemetryHub : null,
      onFlightModeTap: () {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        _showFlightModeDialog(context, provider.telemetryData.customMode);
      },
      onLockTap: () {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        _showLockStatusDialog(context, provider.isArmedForDisplay);
      },
      onSettingsTap: _onTelemetryHudSettingsTap,
      onLocate: _phoneTelemetryLocateAircraft,
      onFollowToggle: _toggleMapFollowAircraft,
      onMapLayerTap: _switchMapLayer,
      onNorthUpTap: () => _mapController.rotate(0),
      onCameraTap: _toggleVideoFromHud,
      onRecordTap: _openFlightRecordFromHud,
      onMoreTap: _onTelemetryHudSettingsTap,
    );
  }

  void _onTelemetryHudSettingsTap() {
    // 与旧版右侧菜单/设置面板完全分离：HUD「设置/更多」直接打开新版「系统设置」。
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SystemSettingsScreen(showAppBar: true),
      ),
    );
  }

  Future<void> _toggleVideoFromHud() async {
    if (!_storageService.isInitialized) {
      await _storageService.init();
    }
    final next = !_isVideoEnabled;
    await _storageService.setVideoEnabled(next);
    if (mounted) setState(() => _isVideoEnabled = next);
  }

  void _openFlightRecordFromHud() {
    if (widget.phoneTelemetryMode || AppBreakpoints.isPhone(context)) {
      showTelemetryHudSettingsSheet(context);
      return;
    }
    setState(() {
      _isRightPanelVisible = true;
      _isFlightRecordVisible = true;
      _isSettingsPanelVisible = false;
      _isMoreDataVisible = false;
    });
  }

  void _toggleMapFollowAircraft() {
    setState(() {
      _isFollowingAircraft = !_isFollowingAircraft;
      if (!_isFollowingAircraft) {
        _missionPlanningKey.currentState?.setSitlMapFollow(false);
      }
    });
    final localizations = AppLocalizations.of(context)!;
    if (_isFollowingAircraft) {
      CustomAlert.showInfo(context, localizations.mapFollowModeEnabled,
          duration: const Duration(seconds: 2));
    } else {
      CustomAlert.showInfo(context, localizations.mapFollowModeDisabled,
          duration: const Duration(seconds: 2));
    }
  }

  Future<void> _popPhoneTelemetryHub() async {
    await _persistMainLayoutGeometry();
    if (!mounted) return;
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      // 直接回到枢纽首页，避免多层 push 时只退一级到中间页。
      context.go('/');
      MobileOrientationHelper.restoreAfterPhoneTelemetryDeferred();
      return;
    }
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.popUntil((route) => route.isFirst);
      MobileOrientationHelper.restoreAfterPhoneTelemetryDeferred();
      return;
    }
    MobileOrientationHelper.restoreAfterPhoneTelemetryDeferred();
  }

  /// 设备详情「遥测」：收起连接/协助面板，回到当前地图 HUD（不退出地面站）。
  void _openTelemetryMapFromConnectionSettings() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _isConnectionSettingsVisible = false;
        _pendingRemoteDeviceOpen = null;
        _isRemoteAssistVisible = false;
        _isRightPanelVisible = false;
        _isUIOverlayVisible = true;
      });
    });
  }

  void _showPhoneTelemetrySettingsMenu() {
    showTelemetryHudSettingsSheet(context);
  }

  Future<void> _phoneTelemetryLocateAircraft() async {
    final telemetry = context.read<TelemetryProvider>().telemetryData;
    final localizations = AppLocalizations.of(context)!;
    final locatedToPhoneMessage = localizations.locatedToPhone;
    final locatedToDefaultMessage = localizations.locatedToDefault;
    LatLng targetLocation;
    String message;

    if (telemetry.satellitesVisible > 0 &&
        telemetry.gpsFixType >= 2 &&
        telemetry.latitude != 0 &&
        telemetry.longitude != 0) {
      targetLocation =
          _smartConvertWgs84ForMap(telemetry.latitude, telemetry.longitude);
      message = localizations.locatedToAircraft;
    } else if (telemetry.satellitesVisible == 0) {
      try {
        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.whileInUse ||
            permission == LocationPermission.always) {
          try {
            final position = await Geolocator.getCurrentPosition(
              desiredAccuracy: LocationAccuracy.medium,
              timeLimit: const Duration(seconds: 3),
            ).timeout(const Duration(seconds: 3));
            targetLocation =
                _smartConvertWgs84ForMap(position.latitude, position.longitude);
            message = locatedToPhoneMessage;
          } catch (_) {
            targetLocation = const LatLng(31.4139, 120.7263);
            message = locatedToDefaultMessage;
          }
        } else {
          targetLocation = const LatLng(31.4139, 120.7263);
          message = locatedToDefaultMessage;
        }
      } catch (_) {
        targetLocation = const LatLng(31.4139, 120.7263);
        message = locatedToDefaultMessage;
      }
    } else {
      targetLocation = const LatLng(31.4139, 120.7263);
      message = locatedToDefaultMessage;
    }

    if (!mounted) return;
    _safeMoveMainMap(targetLocation, 15.0, reason: 'locate_current_position');
    CustomAlert.showInfo(context, message,
        duration: const Duration(seconds: 2));
  }

  /// 顶栏遥测簇：单行 Row，宽度不足时整体等比缩小，避免 Wrap 多行。
  Widget _buildTopStatusBarTelemetryWrap({
    required BuildContext context,
    required TelemetryData telemetry,
    required TelemetryProvider provider,
    required FrostedGlassTheme glass,
    required bool useTwoLineTopBar,
    required AppLocalizations loc,
  }) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final maxWidth = useTwoLineTopBar ? screenWidth - 20 : screenWidth * 0.78;
    final itemSpacing = useTwoLineTopBar ? 2.0 : 4.0;
    final currentW = useTwoLineTopBar ? 52.0 : 56.0;
    final batteryW = useTwoLineTopBar ? 70.0 : 80.0;
    final flightModeW = useTwoLineTopBar ? 90.0 : 104.0;
    final lockW = useTwoLineTopBar ? 74.0 : 84.0;
    final rcMetricW = useTwoLineTopBar ? 64.0 : 72.0;
    final telemetryFontSize = useTwoLineTopBar ? 11.0 : 12.0;
    final telemetryIconSize = useTwoLineTopBar ? 12.0 : 13.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final fitWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth.clamp(0.0, maxWidth)
            : maxWidth;
        return SizedBox(
          width: fitWidth,
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildHealthStatusButton(telemetry, provider),
                  SizedBox(width: itemSpacing),
                  if (telemetry.openDroneIdArmStatus != null) ...[
                    Tooltip(
                      message: remoteIdArmStatusTooltip(
                        armStatus: telemetry.openDroneIdArmStatus,
                        armError: telemetry.openDroneIdArmError,
                        loc: loc,
                      ),
                      child: Icon(
                        Icons.broadcast_on_personal,
                        size: telemetryIconSize,
                        color: telemetry.openDroneIdArmStatus == 0
                            ? const Color(0xFF69F0AE)
                            : Colors.orangeAccent,
                      ),
                    ),
                    SizedBox(width: itemSpacing),
                  ],
                  SizedBox(
                    width: currentW,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.electric_bolt,
                            size: telemetryIconSize, color: glass.iconColor),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            '${telemetry.current.toStringAsFixed(1)}A',
                            style: TextStyle(
                              color: glass.textPrimary,
                              fontSize: telemetryFontSize,
                            ),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: itemSpacing),
                  SizedBox(
                    width: batteryW,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.battery_full,
                            size: telemetryIconSize, color: glass.iconColor),
                        const SizedBox(width: 3),
                        Text(
                          '${telemetry.batteryRemaining}%',
                          style: TextStyle(
                            color: glass.textPrimary,
                            fontSize: telemetryFontSize,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            '${telemetry.voltage.toStringAsFixed(1)}v',
                            style: TextStyle(
                              color: glass.textSecondary,
                              fontSize: telemetryFontSize - 1,
                            ),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: itemSpacing),
                  SizedBox(
                    width: flightModeW,
                    child: _buildDropdownButton(
                      key: _flightModeButtonKey,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.flight,
                              size: telemetryIconSize, color: glass.iconColor),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              FlightModeItem.getDisplayLabelForModeName(
                                telemetry.flightMode,
                                context,
                                mavType: telemetry.mavType,
                              ),
                              style: TextStyle(
                                color: glass.textPrimary,
                                fontSize: telemetryFontSize,
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                          Icon(Icons.arrow_drop_down,
                              size: 11, color: glass.iconColor),
                        ],
                      ),
                      onTap: () {
                        _showFlightModeDialog(context, telemetry.customMode);
                      },
                    ),
                  ),
                  SizedBox(width: itemSpacing),
                  SizedBox(
                    width: lockW,
                    child: _buildDropdownButton(
                      key: _lockButtonKey,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            provider.isArmedForDisplay
                                ? Icons.lock_open
                                : Icons.lock,
                            size: telemetryIconSize,
                            color: glass.iconColor,
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Builder(
                              builder: (context) {
                                final localizations =
                                    AppLocalizations.of(context)!;
                                return Text(
                                  provider.isArmedForDisplay
                                      ? localizations.armed
                                      : localizations.disarmed,
                                  style: TextStyle(
                                    color: glass.textPrimary,
                                    fontSize: telemetryFontSize,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                );
                              },
                            ),
                          ),
                          Icon(Icons.arrow_drop_down,
                              size: 11, color: glass.iconColor),
                        ],
                      ),
                      onTap: () {
                        _showLockStatusDialog(
                            context, provider.isArmedForDisplay);
                      },
                    ),
                  ),
                  if (provider.shouldShowVehicleSelector)
                    SizedBox(
                      width: 100,
                      child: TelemetryVehicleSelector(glass: glass),
                    ),
                  if (telemetry.rtkGps1Nsats != null)
                    Tooltip(
                      message: _tg(
                          '${AppText.ui('GPS_RTK 卫星数=')}${telemetry.rtkGps1Nsats}${AppText.ui(' 健康度=')}${telemetry.rtkGps1Health}${AppText.ui(' 精度=')}${telemetry.rtkGps1AccuracyMm}${'mm'}',
                          'GPS_RTK nsats=${telemetry.rtkGps1Nsats} health=${telemetry.rtkGps1Health} acc=${telemetry.rtkGps1AccuracyMm}mm'),
                      child: Text(
                        '${loc.rtkTopBarRtk1} ${telemetry.rtkGps1Nsats}@${telemetry.rtkGps1Health ?? 0}',
                        style:
                            TextStyle(color: glass.textPrimary, fontSize: 11),
                      ),
                    ),
                  if (telemetry.rtkGps2Nsats != null)
                    Tooltip(
                      message: _tg(
                          '${AppText.ui('GPS2_RTK 卫星数=')}${telemetry.rtkGps2Nsats}${AppText.ui(' 健康度=')}${telemetry.rtkGps2Health}${AppText.ui(' 精度=')}${telemetry.rtkGps2AccuracyMm}${'mm'}',
                          'GPS2_RTK nsats=${telemetry.rtkGps2Nsats} health=${telemetry.rtkGps2Health} acc=${telemetry.rtkGps2AccuracyMm}mm'),
                      child: Text(
                        '${loc.rtkTopBarRtk2} ${telemetry.rtkGps2Nsats}@${telemetry.rtkGps2Health ?? 0}',
                        style:
                            TextStyle(color: glass.textPrimary, fontSize: 11),
                      ),
                    ),
                  if (provider.isCrsfProtocol)
                    _buildRcMetric(
                      glass: glass,
                      label: 'LQ',
                      percent: telemetry.lq,
                      width: rcMetricW,
                      compact: useTwoLineTopBar,
                      onTap: () =>
                          _showCrsfLinkDetailsDialog(context, telemetry),
                    )
                  else
                    _buildRcMetric(
                      glass: glass,
                      label: telemetry.linkQualityGcs > 0 ? 'LQ' : 'RSSI',
                      percent: telemetry.linkQualityGcs > 0
                          ? telemetry.linkQualityGcs
                          : telemetry.rssi,
                      width: rcMetricW,
                      compact: useTwoLineTopBar,
                    ),
                  if (!useTwoLineTopBar) ...[
                    SizedBox(width: itemSpacing),
                    _buildTopStatusBarSettingsActions(glass),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopStatusBarAlertBanner() {
    return ValueListenableBuilder<bool>(
      valueListenable: _alertHistoryExpanded,
      builder: (context, isExpanded, _) {
        return AlertHistoryIconButton(
          isExpanded: isExpanded,
          onTap: _toggleAlertHistory,
          compact: _useTwoLineTopStatusBar(context),
        );
      },
    );
  }

  Widget _buildTopStatusBarSettingsActions(FrostedGlassTheme glass) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(Icons.settings, size: 18, color: glass.iconColor),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(
            minWidth: 20,
            minHeight: 18,
          ),
          onPressed: () {
            setState(() {
              _isConnectionSettingsVisible = false;
              _isMapSettingsVisible = false;
              _isTelemetrySettingsVisible = false;
              _isInterfaceSettingsVisible = false;
              _isVirtualJoystickSettingsVisible = false;
              _isElrsTransmitterSettingsVisible = false;
              _isVoiceSettingsVisible = false;
              _isVoiceControlVisible = false;
              _isAISettingsVisible = false;
              _isDtu4gSettingsVisible = false;
              _isVideoSettingsVisible = false;
              _isRtkNtripSettingsVisible = false;
              _isFirmwareUpdateVisible = false;
              _isRemoteIdVisible = false;
              _isUomRegistrationVisible = false;
              _isAboutVisible = false;
              _isMoreDataVisible = false;
              _isFlightRecordVisible = false;
              _isFlightControllerManualVisible = false;
              _isSettingsPanelVisible = true;
              _lastShownWasSettingsPanel = true;
              _isRightPanelVisible = true;
              _isMissionPlanningVisible = false;
            });
            _collapseMissionPlanningPanelOnExternalScreen();
          },
        ),
        const SizedBox(width: 2),
        Consumer<AuthProvider>(
          builder: (_, auth, __) {
            return GestureDetector(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                      builder: (_) => const AccountProfileScreen()),
                );
              },
              child: auth.avatarUrl != null && auth.avatarUrl!.isNotEmpty
                  ? AppCachedNetworkAvatar(
                      avatarUrl: auth.avatarUrl,
                      baseUrl: AppConfig.baseUrl,
                      radius: 11,
                      fallback: CircleAvatar(
                        radius: 11,
                        backgroundColor: glass.controlBackground,
                        child: Icon(Icons.person,
                            size: 18, color: glass.iconColor),
                      ),
                    )
                  : CircleAvatar(
                      radius: 11,
                      backgroundColor: glass.controlBackground,
                      child:
                          Icon(Icons.person, size: 16, color: glass.iconColor),
                    ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildTopStatusBar(
      TelemetryData telemetry, TelemetryProvider provider) {
    final loc = AppLocalizations.of(context)!;
    final useTwoLineTopBar = _useTwoLineTopStatusBar(context);
    final glass = FrostedGlassTheme.of(context);
    final progress = provider.parameterLoadProgress.clamp(0.0, 1.0);
    final isLoadingParams = provider.isLoadingParameters;
    // 进度为0时给一个极小的可见起步值，避免“开始加载但完全看不出来”
    final displayProgress =
        isLoadingParams && progress <= 0.0 ? 0.01 : progress;
    final showProgressBackground = isLoadingParams;
    final progressFillColor = const Color(0xFF00FF00).withOpacity(0.22);
    return Container(
      key: _topStatusBarKey, // 添加GlobalKey用于获取位置
      padding: const EdgeInsets.only(
        left: 8,
        right: 12,
        top: 2.0,
        bottom: 2.0,
      ),
      decoration: BoxDecoration(
        color: glass.panelBackground,
      ),
      child: Stack(
        children: [
          if (showProgressBackground)
            Positioned.fill(
              child: IgnorePointer(
                ignoring: true,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.0, end: displayProgress),
                  duration: const Duration(milliseconds: 140),
                  curve: Curves.easeOut,
                  builder: (context, value, child) {
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: value,
                        heightFactor: 1.0,
                        alignment: Alignment.centerLeft,
                        child: ColoredBox(color: progressFillColor),
                      ),
                    );
                  },
                ),
              ),
            ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (useTwoLineTopBar) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _buildTopStatusBarAlertBanner(),
                      ),
                    ),
                    _buildTopStatusBarSettingsActions(glass),
                  ],
                ),
                const SizedBox(height: 1),
              ],
              if (useTwoLineTopBar)
                _buildTopStatusBarTelemetryWrap(
                  context: context,
                  telemetry: telemetry,
                  provider: provider,
                  glass: glass,
                  useTwoLineTopBar: useTwoLineTopBar,
                  loc: loc,
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _buildTopStatusBarAlertBanner(),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildTopStatusBarTelemetryWrap(
                        context: context,
                        telemetry: telemetry,
                        provider: provider,
                        glass: glass,
                        useTwoLineTopBar: useTwoLineTopBar,
                        loc: loc,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// 当前飞机下拉（单连接多 ID）：数据源 knownDeviceIds，选择后更新 TelemetryData + MissionService.setTarget，HeartbeatWindow 不覆盖手动选择。
  Widget _buildCurrentAircraftDropdown(BuildContext context,
      TelemetryProvider provider, FrostedGlassTheme glass) {
    final (ovSys, ovComp) = provider.missionTargetOverrideValues;
    final dropdownValue =
        (ovSys > 0 || ovComp > 0) ? '${ovSys}_$ovComp' : '0_0';
    final known = provider.knownDeviceIds;
    final options = <String>['0_0'];
    for (final e in known) {
      if (e.$1 > 0 || e.$2 > 0) options.add('${e.$1}_${e.$2}');
    }
    if (!options.contains(dropdownValue)) options.add(dropdownValue);
    final displayLabel =
        dropdownValue == '0_0' ? '自动' : dropdownValue.replaceFirst('_', ' / ');
    return SizedBox(
      width: 88,
      child: PopupMenuButton<String>(
        padding: EdgeInsets.zero,
        offset: const Offset(0, 32),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AgcRadius.sm)),
        color: glass.controlBackground,
        onSelected: (value) async {
          final parts = value.split('_');
          if (parts.length != 2) return;
          final sys = int.tryParse(parts[0]) ?? 0;
          final comp = int.tryParse(parts[1]) ?? 0;
          await provider.setMissionTargetOverride(sys, comp);
          if (mounted) setState(() {});
        },
        itemBuilder: (context) => options.map((key) {
          final label =
              key == '0_0' ? '自动 (从遥测)' : key.replaceFirst('_', ' / ');
          return PopupMenuItem(
              value: key,
              child: Text(label, style: const TextStyle(fontSize: 13)));
        }).toList(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.flight_takeoff, size: 14, color: glass.iconColor),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${AppText.ui('当前: ')}${displayLabel}',
                  style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(Icons.arrow_drop_down, size: 12, color: glass.iconColor),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDropdownButton({
    Key? key,
    required Widget child,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: child,
      ),
    );
  }

  Widget _buildRcMetric({
    required FrostedGlassTheme glass,
    required String label,
    required int percent,
    required double width,
    bool compact = false,
    VoidCallback? onTap,
  }) {
    final safePercent = percent.clamp(0, 100);
    final body = SizedBox(
      width: width,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 3 : 5,
          vertical: compact ? 1 : 3,
        ),
        child: Center(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$label ',
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: compact ? 10.5 : 11.5,
                    height: 1.2,
                    decoration: TextDecoration.none,
                  ),
                ),
                TextSpan(
                  text: '$safePercent%',
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: compact ? 10.5 : 11.5,
                    fontWeight: FontWeight.bold,
                    height: 1.2,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );

    if (onTap == null) return body;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        child: body,
      ),
    );
  }

  void _showCrsfLinkDetailsDialog(
      BuildContext context, TelemetryData telemetry) {
    String fmtInt(int? v, {String unit = ''}) => v == null ? '--' : '$v$unit';

    showDialog(
      context: context,
      barrierColor: Colors.transparent,
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(color: Colors.transparent),
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 56),
              child: FrostedGlassContainer(
                borderRadius: BorderRadius.circular(AgcRadius.lg),
                padding: const EdgeInsets.all(12),
                showBorder: true,
                child: SizedBox(
                  width: 320,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppText.ui('CRSF 链路详情'),
                        style: TextStyle(
                          color: FrostedGlassTheme.of(context).textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildCrsfDetailRow(_tg(AppText.ui('链路质量 LQ'), 'LQ'),
                          '${telemetry.lq.clamp(0, 100)}%'),
                      const SizedBox(height: 6),
                      _buildCrsfDetailRow(_tg(AppText.ui('上行 RSSI1'), 'Uplink RSSI1'),
                          fmtInt(telemetry.crsfUplinkRssi1Dbm, unit: ' dBm')),
                      _buildCrsfDetailRow(_tg(AppText.ui('上行 RSSI2'), 'Uplink RSSI2'),
                          fmtInt(telemetry.crsfUplinkRssi2Dbm, unit: ' dBm')),
                      _buildCrsfDetailRow(_tg(AppText.ui('上行 SNR'), 'Uplink SNR'),
                          fmtInt(telemetry.crsfUplinkSnrDb, unit: ' dB')),
                      const SizedBox(height: 6),
                      _buildCrsfDetailRow(_tg(AppText.ui('下行 RSSI'), 'Downlink RSSI'),
                          fmtInt(telemetry.crsfDownlinkRssiDbm, unit: ' dBm')),
                      _buildCrsfDetailRow(_tg(AppText.ui('下行 SNR'), 'Downlink SNR'),
                          fmtInt(telemetry.crsfDownlinkSnrDb, unit: ' dB')),
                      const SizedBox(height: 6),
                      _buildCrsfDetailRow(
                          _tg(AppText.ui('射频模式'), 'RF Mode'), fmtInt(telemetry.crsfRfMode)),
                      _buildCrsfDetailRow(_tg(AppText.ui('发射功率'), 'TX Power'),
                          fmtInt(telemetry.crsfTxPower)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCrsfDetailRow(String label, String value) {
    final glass = FrostedGlassTheme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: glass.textSecondary,
              fontSize: AgcType.bodySmall,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: glass.textPrimary,
            fontSize: AgcType.bodySmall,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );
  }

  // 右侧垂直控制按钮（不订阅遥测；定位等仅在点击时 read 最新值）
  Widget _buildRightControlButtons() {
    final glass = FrostedGlassTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: glass.panelBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildControlButton(
            icon: Icons.flight,
            onTap: _toggleMapFollowAircraft,
            isActive: _isFollowingAircraft,
          ),
          const SizedBox(height: 12),
          _buildControlButton(
            icon: Icons.assignment,
            onTap: () {
              print('=== 点击右侧控制按钮第4个（更多数据）===');
              setState(() {
                _isRightPanelVisible = true;
                _isMoreDataVisible = true;
                // 重置其他界面状态
                _isSettingsPanelVisible = false;
                _isConnectionSettingsVisible = false;
                _isMapSettingsVisible = false;
                _isTelemetrySettingsVisible = false;
                _isInterfaceSettingsVisible = false;
                _isVirtualJoystickSettingsVisible = false;
                _isElrsTransmitterSettingsVisible = false;
                _isVoiceSettingsVisible = false;
                _isVoiceControlVisible = false;
                _isAISettingsVisible = false;
                _isDtu4gSettingsVisible = false;
                _isAboutVisible = false;
                _isFlightControllerManualVisible = false;
                _isFlightRecordVisible = false;
              });
              print(
                  '更新后状态: _isRightPanelVisible=$_isRightPanelVisible, _isMoreDataVisible=$_isMoreDataVisible');
            },
          ),
          const SizedBox(height: 12),
          _buildControlButton(
            icon: Icons.my_location,
            onTap: () async {
              final telemetry = context.read<TelemetryProvider>().telemetryData;
              final localizations = AppLocalizations.of(context)!;
              final getLocationTimeoutMessage =
                  localizations.getLocationTimeout;
              final locatedToAircraftMessage = localizations.locatedToAircraft;
              final locatedToPhoneMessage = localizations.locatedToPhone;
              final locatedToDefaultMessage = localizations.locatedToDefault;
              final positionedToPhoneLocationMessage =
                  localizations.positionedToPhoneLocation;
              final locationPermissionDeniedMessage =
                  localizations.locationPermissionDenied;
              final positionedToDefaultLocationMessage =
                  localizations.positionedToDefaultLocation;
              // 定位逻辑：飞控GPS -> 手机GPS -> 默认坐标（阳澄湖）
              LatLng targetLocation;
              String message;

              // 第一优先级：检查飞控GPS是否定位（gpsFixType >= 2 表示已定位，且卫星数>0）
              if (telemetry.satellitesVisible > 0 &&
                  telemetry.gpsFixType >= 2 &&
                  telemetry.latitude != 0 &&
                  telemetry.longitude != 0) {
                // 使用飞控GPS位置（需要转换坐标系）
                targetLocation = _smartConvertWgs84ForMap(
                    telemetry.latitude, telemetry.longitude);
                message = locatedToAircraftMessage;
              } else if (telemetry.satellitesVisible == 0) {
                // 第二优先级：卫星数为0时，优先尝试获取手机当前位置
                debugPrint('📍 [定位] 卫星数为0，优先尝试获取手机位置');
                try {
                  // 检查定位权限
                  LocationPermission permission =
                      await Geolocator.checkPermission();
                  if (permission == LocationPermission.denied) {
                    permission = await Geolocator.requestPermission();
                  }

                  if (permission == LocationPermission.whileInUse ||
                      permission == LocationPermission.always) {
                    // 获取手机当前位置（带超时）
                    try {
                      Position position = await Geolocator.getCurrentPosition(
                        desiredAccuracy: LocationAccuracy.medium,
                        timeLimit: const Duration(seconds: 3),
                      ).timeout(
                        const Duration(seconds: 3),
                        onTimeout: () {
                          throw TimeoutException(getLocationTimeoutMessage,
                              const Duration(seconds: 3));
                        },
                      );
                      // 手机定位：Android返回WGS84，iOS在中国返回GCJ-02
                      // 使用智能转换函数，根据地图源决定是否需要转换
                      // 注意：天地图/高德地图使用GCJ-02，需要转换；谷歌地图根据位置判断
                      final phoneLocation = _smartConvertWgs84ForMap(
                          position.latitude, position.longitude);
                      debugPrint(
                          '📍 [定位] 手机位置: 原始(WGS84) 纬度=${position.latitude}, 经度=${position.longitude}');
                      debugPrint(
                          '📍 [定位] 手机位置: 转换后 纬度=${phoneLocation.latitude}, 经度=${phoneLocation.longitude}');
                      targetLocation = phoneLocation;
                      message = locatedToPhoneMessage;
                    } on TimeoutException {
                      debugPrint('📍 [定位] 获取手机位置超时，使用默认位置（阳澄湖）');
                      targetLocation = const LatLng(31.4139, 120.7263);
                      message = locatedToDefaultMessage;
                    } catch (e) {
                      debugPrint('📍 [定位] 获取手机位置失败: $e，使用默认位置（阳澄湖）');
                      targetLocation = const LatLng(31.4139, 120.7263);
                      message = locatedToDefaultMessage;
                    }
                  } else {
                    // 权限被拒绝，使用默认坐标
                    debugPrint('📍 [定位] 定位权限被拒绝，使用默认位置（阳澄湖）');
                    targetLocation = const LatLng(31.4139, 120.7263);
                    message = locatedToDefaultMessage;
                  }
                } catch (e) {
                  // 获取手机位置异常，使用默认坐标
                  debugPrint('📍 [定位] 获取手机位置异常: $e，使用默认位置（阳澄湖）');
                  targetLocation = const LatLng(31.4139, 120.7263);
                  message = locatedToDefaultMessage;
                }
              } else {
                // 卫星数>0但GPS未定位，尝试获取手机位置
                try {
                  // 检查定位权限
                  LocationPermission permission =
                      await Geolocator.checkPermission();
                  if (permission == LocationPermission.denied) {
                    permission = await Geolocator.requestPermission();
                  }

                  if (permission == LocationPermission.whileInUse ||
                      permission == LocationPermission.always) {
                    // 获取手机当前位置
                    Position position = await Geolocator.getCurrentPosition(
                      desiredAccuracy: LocationAccuracy.high,
                    );
                    // 手机定位：Android返回WGS84，iOS在中国返回GCJ-02
                    // 使用智能转换函数，根据地图源决定是否需要转换
                    // 注意：天地图/高德地图使用GCJ-02，需要转换；谷歌地图根据位置判断
                    final phoneLocation = _smartConvertWgs84ForMap(
                        position.latitude, position.longitude);
                    debugPrint(
                        '📍 [定位] 手机位置: 原始(WGS84) 纬度=${position.latitude}, 经度=${position.longitude}');
                    debugPrint(
                        '📍 [定位] 手机位置: 转换后 纬度=${phoneLocation.latitude}, 经度=${phoneLocation.longitude}');
                    targetLocation = phoneLocation;
                    message = positionedToPhoneLocationMessage;
                  } else {
                    // 权限被拒绝，使用默认坐标
                    throw Exception(locationPermissionDeniedMessage);
                  }
                } catch (e) {
                  // 第三优先级：使用默认坐标（阳澄湖）
                  targetLocation = const LatLng(31.4139, 120.7263);
                  message = positionedToDefaultLocationMessage;
                }
              }

              // 移动地图到目标位置
              // 注意：定位按钮应该暂时关闭跟随模式，避免监听器立即覆盖定位结果
              setState(() {
                _isFollowingAircraft = false; // 定位时关闭跟随，避免被监听器覆盖
              });
              // 使用缩放级别18，与原工程保持一致
              _safeMoveMainMap(
                targetLocation,
                18.0,
                reason: 'locate_button',
              );

              // 延迟一小段时间后，如果用户没有手动移动地图，可以重新开启跟随（可选）
              // 这里暂时不自动开启，让用户手动控制

              // 显示提示信息（已取消弹窗）
              // CustomAlert.showInfo(context, message, duration: const Duration(seconds: 1));
            },
          ),
        ],
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required VoidCallback onTap,
    bool isActive = false,
  }) {
    final glass = FrostedGlassTheme.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        padding: const EdgeInsets.all(6),
        decoration: isActive
            ? BoxDecoration(
                color: Colors.blue.withOpacity(0.3),
                borderRadius: BorderRadius.circular(AgcRadius.xs),
              )
            : null,
        child: Icon(
          icon,
          size: 20,
          color: isActive ? Colors.blue[300] : glass.iconColor,
        ),
      ),
    );
  }

  bool _shouldShowMainTelemetryAircraftMarker(ConnectionService cs) {
    if (!cs.isDtuLocatorActive) return true;
    return cs.isConnected &&
        cs.currentType != ConnectionType.dtuCloud &&
        cs.currentType != ConnectionType.dtuLocator &&
        cs.currentType != ConnectionType.none;
  }

  String _dtuLocatorShortId(String imei) {
    if (imei.length >= 4) return imei.substring(imei.length - 4);
    return imei;
  }

  Color _dtuLocatorLabelColor(String imei) {
    const colors = [
      Color(0xFF1565C0),
      Color(0xFF2E7D32),
      Color(0xFFEF6C00),
      Color(0xFF6A1B9A),
      Color(0xFFC62828),
    ];
    return colors[imei.hashCode.abs() % colors.length];
  }

  List<Marker> _buildDtuLocatorFleetMarkers(BuildContext context) {
    final cs = ConnectionService();
    if (!cs.isDtuLocatorActive) return const [];
    final fixes = DtuGpsService().fixesNotifier.value;
    final markers = <Marker>[];
    for (final imei in cs.dtuLocatorImeis) {
      final fix = fixes[imei];
      if (fix == null) continue;
      final markerType = loadMapMarkerTypeForImei(imei);
      final shortId = _dtuLocatorShortId(imei);
      final labelColor = _dtuLocatorLabelColor(imei);
      Widget markerIcon = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MapMarkerTypeIcon(
            type: markerType,
            size: 40,
            show4gBadge: true,
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: labelColor,
              borderRadius: BorderRadius.circular(AgcRadius.xs),
              border: Border.all(color: Colors.white, width: 0.6),
            ),
            child: Text(
              shortId,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
          ),
        ],
      );
      markerIcon = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _showDtuLocationSheet(fix.lat, fix.lon, imei: imei),
        child: markerIcon,
      );
      markers.add(
        Marker(
          point: _smartConvertWgs84ForMap(fix.lat, fix.lon),
          width: 48,
          height: 56,
          alignment: Alignment.topCenter,
          child: markerIcon,
        ),
      );
    }
    return markers;
  }

  // 构建地图标记（参考原工程样式和逻辑）
  /// 主界面飞机位置标记，单独图层绘制在任务航点之上。
  String _aircraftMarkerRawKey({
    required LatLng rawPoint,
    required double yaw,
    required bool fromDtu,
  }) {
    return '${fromDtu ? 1 : 0}|'
        '${rawPoint.latitude.toStringAsFixed(7)}|'
        '${rawPoint.longitude.toStringAsFixed(7)}|'
        '${yaw.toStringAsFixed(4)}';
  }

  LatLng _blendLatLng(LatLng from, LatLng to, double alpha) {
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * alpha,
      from.longitude + (to.longitude - from.longitude) * alpha,
    );
  }

  double _normalizeRadians(double angle) {
    var value = angle;
    while (value <= -math.pi) {
      value += math.pi * 2;
    }
    while (value > math.pi) {
      value -= math.pi * 2;
    }
    return value;
  }

  double _blendYaw(double from, double to, double alpha) {
    return _normalizeRadians(from + _normalizeRadians(to - from) * alpha);
  }

  ({LatLng point, double yaw}) _resolveDisplayAircraftMarker({
    required LatLng rawPoint,
    required double rawYaw,
    required bool fromDtu,
    required double groundSpeedMs,
  }) {
    final rawKey = _aircraftMarkerRawKey(
      rawPoint: rawPoint,
      yaw: rawYaw,
      fromDtu: fromDtu,
    );
    final cachedPoint = _displayAircraftMapPoint;
    final cachedYaw = _displayAircraftYaw;
    if (_lastAircraftMarkerRawKey == rawKey &&
        cachedPoint != null &&
        cachedYaw != null) {
      return (point: cachedPoint, yaw: cachedYaw);
    }
    _lastAircraftMarkerRawKey = rawKey;

    final sourceChanged =
        _displayAircraftFromDtu != null && _displayAircraftFromDtu != fromDtu;
    _displayAircraftFromDtu = fromDtu;

    if (cachedPoint == null ||
        cachedYaw == null ||
        sourceChanged ||
        !rawYaw.isFinite) {
      _displayAircraftMapPoint = rawPoint;
      _displayAircraftYaw = rawYaw.isFinite ? rawYaw : 0.0;
      return (point: _displayAircraftMapPoint!, yaw: _displayAircraftYaw!);
    }

    final jumpMeters = _calculateDistance(cachedPoint, rawPoint);
    if (jumpMeters > 80.0) {
      _displayAircraftMapPoint = rawPoint;
      _displayAircraftYaw = rawYaw;
      return (point: rawPoint, yaw: rawYaw);
    }

    final isNearlyStationary = groundSpeedMs < 0.8;
    final deadbandMeters = isNearlyStationary ? 1.8 : 0.35;
    if (jumpMeters < deadbandMeters) {
      _displayAircraftYaw = _blendYaw(cachedYaw, rawYaw, 0.18);
      return (point: cachedPoint, yaw: _displayAircraftYaw!);
    }

    final positionAlpha = fromDtu
        ? 0.45
        : (groundSpeedMs >= 8.0
            ? 0.70
            : groundSpeedMs >= 2.0
                ? 0.50
                : 0.32);
    final yawDelta = _normalizeRadians(rawYaw - cachedYaw).abs();
    final yawAlpha =
        isNearlyStationary && yawDelta < (8.0 * math.pi / 180.0) ? 0.12 : 0.35;
    _displayAircraftMapPoint = _blendLatLng(
      cachedPoint,
      rawPoint,
      positionAlpha,
    );
    _displayAircraftYaw = _blendYaw(cachedYaw, rawYaw, yawAlpha);
    return (point: _displayAircraftMapPoint!, yaw: _displayAircraftYaw!);
  }

  void _resetDisplayAircraftMarker() {
    _displayAircraftMapPoint = null;
    _displayAircraftYaw = null;
    _displayAircraftFromDtu = null;
    _lastAircraftMarkerRawKey = null;
  }

  MapMarkerType _resolveAircraftMapMarkerType(
    TelemetryProvider provider, {
    bool fromDtu = false,
  }) {
    final telemetry = provider.telemetryData;
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      provider.parameters,
      telemetry.mavType,
      firmwareVersion: telemetry.firmwareVersion,
      firmwareName: telemetry.firmwareName,
    );
    final savedImei =
        (_storageService.loadDtuCloudSettings()['imei'] as String?)?.trim();
    final useDtuMarkerPrefs =
        _isDtuMapLink() && savedImei != null && savedImei.length == 15;
    final markerType = loadMapMarkerTypeForImei(
      useDtuMarkerPrefs || fromDtu ? savedImei : null,
    );
    final hasManualMarkerOverride =
        _storageService.containsKey(MapMarkerTypeStorage.globalKey) ||
            _storageService.containsKey('aircraft_icon_type');
    return useDtuMarkerPrefs || fromDtu
        ? markerType
        : (hasManualMarkerOverride
            ? markerType
            : (vehicleType == VehicleType.copter ||
                    vehicleType == VehicleType.helicopter
                ? MapMarkerType.multirotor
                : MapMarkerType.fixedWing));
  }

  Widget _buildAircraftSysIdBadge(int systemId, {bool isActive = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
      decoration: BoxDecoration(
        color: isActive ? const Color(0xFFE65100) : Colors.black87,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: Colors.white, width: 0.6),
      ),
      child: Text(
        '$systemId',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          height: 1.0,
        ),
      ),
    );
  }

  /// 飞机图标 + SYSID 角标（角标叠在图标下方，避免 Marker 高度溢出）。
  Widget _buildAircraftMapMarkerChild({
    required Widget icon,
    required int systemId,
    bool isActive = false,
    double size = 40,
  }) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          icon,
          Positioned(
            top: size - 6,
            left: 0,
            right: 0,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: _buildAircraftSysIdBadge(systemId, isActive: isActive),
            ),
          ),
        ],
      ),
    );
  }

  Marker _aircraftMapMarker({
    required LatLng point,
    required Widget child,
    double size = 40,
    VoidCallback? onTap,
  }) {
    return Marker(
      point: point,
      width: size,
      height: size,
      alignment: Alignment.center,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: child,
      ),
    );
  }

  List<Marker> _buildAircraftMapMarkers(
    BuildContext context,
    TelemetryProvider provider,
  ) {
    final telemetry = provider.telemetryData;
    final mapPos = _resolveMapPosition(telemetry);
    final connectionService = ConnectionService();

    bool shouldShowAircraft = mapPos.valid &&
        _shouldShowMainTelemetryAircraftMarker(connectionService);
    if (!mapPos.fromDtu &&
        Platform.isWindows &&
        !hasDisplayableMapPosition(telemetry) &&
        !isLocalSitlOrSimulationLink(connectionService)) {
      shouldShowAircraft = false;
    }

    if (!shouldShowAircraft) {
      _resetDisplayAircraftMarker();
      return const [];
    }

    final MapMarkerType displayMarkerType =
        _resolveAircraftMapMarkerType(provider, fromDtu: mapPos.fromDtu);
    final rawMarkerPoint = _smartConvertWgs84ForMap(mapPos.lat, mapPos.lon);
    final displayMarker = _resolveDisplayAircraftMarker(
      rawPoint: rawMarkerPoint,
      rawYaw: telemetry.yaw,
      fromDtu: mapPos.fromDtu,
      groundSpeedMs: telemetry.groundSpeed,
    );

    Widget markerIcon = _buildAircraftMapMarkerChild(
      size: 40,
      systemId: provider.activeDisplayVehicle?.systemId ??
          (telemetry.systemId > 0 ? telemetry.systemId : 1),
      isActive: true,
      icon: Transform.rotate(
        angle: displayMarker.yaw,
        child: MapMarkerTypeIcon(
          type: displayMarkerType,
          size: 40,
          show4gBadge: mapPos.fromDtu,
        ),
      ),
    );
    return [
      _aircraftMapMarker(
        point: displayMarker.point,
        size: 40,
        onTap: () => _showDtuLocationSheet(mapPos.lat, mapPos.lon),
        child: markerIcon,
      ),
    ];
  }

  /// [provider] TelemetryProvider，用于获取遥测和从飞控下载的航点；
  /// [ridNearby] 附近 Remote ID 叠加（可选）。
  /// [includeAircraft] 为 false 时不含飞机标记。
  List<Marker> _buildMapMarkers(
    BuildContext context,
    TelemetryProvider provider, [
    RidNearbyScanController? ridNearby,
    bool includeAircraft = true,
  ]) {
    if (!kReleaseMode) {
      PerformanceMonitor().recordScenarioEvent(
        PerformanceMonitor.scenarioMainMapVideo,
        'build_map_markers',
      );
    }
    final loc = AppLocalizations.of(context)!;
    final List<Marker> markers = [];

    markers.addAll(_buildDtuLocatorFleetMarkers(context));

    if (includeAircraft) {
      markers.addAll(_buildAircraftMapMarkers(context, provider));
    }

    // 附近 Remote ID（主地图叠加；图标与已连接飞机区分）
    if (ridNearby != null &&
        ridNearby.mapOverlayEnabled &&
        ridNearby.merge.aircraft.isNotEmpty) {
      for (final a in ridNearby.merge.aircraft) {
        final pos = a.wgs84ForMapDisplay;
        final lat = pos.$1;
        final lon = pos.$2;
        final atNullIsland = lat == 0.0 && lon == 0.0;
        final headingDeg = a.directionDeg;
        final angleRad =
            headingDeg != null ? headingDeg * math.pi / 180.0 : 0.0;
        markers.add(
          Marker(
            point: _smartConvertWgs84ForMap(lat, lon),
            width: 216,
            height: 76,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (!context.mounted) return;
                showRidAircraftDetailBottomSheet(context, a);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Transform.rotate(
                      angle: angleRad,
                      child: Icon(
                        Icons.podcasts,
                        color: atNullIsland
                            ? Colors.deepOrange.shade200
                            : Colors.amber.shade700,
                        size: 26,
                        shadows: const [
                          Shadow(
                            blurRadius: 4,
                            color: Colors.black54,
                            offset: Offset(1, 1),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    SizedBox(
                      width: 206,
                      child: Text(
                        ridMapMarkerBriefLabel(loc, a),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                          height: 1.15,
                          shadows: [
                            Shadow(
                              blurRadius: 3,
                              color: Colors.black87,
                              offset: Offset(0, 1),
                            ),
                            Shadow(
                              blurRadius: 1,
                              color: Colors.black54,
                              offset: Offset(1, 0),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
    }

    // 返航点标记（任务规划模式下由任务图层绘制 HOME，避免重复且挡住点击）
    final effectiveHome = _getEffectiveHomePosition(provider);
    if (effectiveHome != null && !_isMissionPlanningVisible) {
      markers.add(
        Marker(
          point: effectiveHome,
          width: 30,
          height: 30,
          child: const Align(
            alignment: Alignment.center,
            child: Icon(
              Icons.home,
              color: Colors.green,
              size: 30,
            ),
          ),
        ),
      );
    }

    // 引导模式长按选点标记
    final guidedPick = _guidedMapPickPoint;
    if (guidedPick != null) {
      markers.add(
        Marker(
          point: guidedPick,
          width: 40,
          height: 48,
          alignment: Alignment.topCenter,
          child: Icon(
            Icons.location_pin,
            color: TelemetryHudTheme.cyan,
            size: 40,
            shadows: const [
              Shadow(
                blurRadius: 6,
                color: Colors.black54,
                offset: Offset(0, 2),
              ),
            ],
          ),
        ),
      );
    }

    return markers;
  }

  /// 主界面使用的有效 HOME 点（与任务规划右上角同步）：优先任务规划 HOME，否则本屏 _homePosition，否则 mission seq=0
  LatLng? _getEffectiveHomePosition(TelemetryProvider provider) {
    final mp = provider.missionPlanningHome;
    if (mp.$1 != null && mp.$2 != null && (mp.$1 != 0.0 || mp.$2 != 0.0)) {
      return _smartConvertWgs84ForMap(mp.$1!, mp.$2!);
    }
    // 兜底：使用飞控实时 HOME_POSITION，避免未加载任务时离家距离始终为 0
    final telemetryHome = provider.lastTelemetryHomePosition;
    if (telemetryHome != null) {
      return _smartConvertWgs84ForMap(telemetryHome.lat, telemetryHome.lon);
    }
    if (_homePosition != null) return _homePosition;
    final mission = provider.missionFromFc;
    if (mission != null && mission.items.isNotEmpty) {
      final homeItem = mission.items.where((i) => i.seq == 0).firstOrNull;
      if (homeItem != null && (homeItem.x != 0 || homeItem.y != 0)) {
        return _smartConvertWgs84ForMap(homeItem.latitude, homeItem.longitude);
      }
    }
    return null;
  }

  /// 有效 HOME 的 WGS84 坐标（与遥测 GPS 同属 WGS84，用于大地距离计算）。
  /// 注意：[_getEffectiveHomePosition] 为地图显示会走 [_smartConvertWgs84ForMap]，不能与 raw 遥测混算距离。
  LatLng? _getEffectiveHomePositionWgs84(TelemetryProvider provider) {
    final mp = provider.missionPlanningHome;
    if (mp.$1 != null && mp.$2 != null && (mp.$1 != 0.0 || mp.$2 != 0.0)) {
      return LatLng(mp.$1!, mp.$2!);
    }
    final telemetryHome = provider.lastTelemetryHomePosition;
    if (telemetryHome != null) {
      return LatLng(telemetryHome.lat, telemetryHome.lon);
    }
    if (_homePosition != null) {
      return _mapDisplayLatLngToWgs84(_homePosition!);
    }
    final mission = provider.missionFromFc;
    if (mission != null && mission.items.isNotEmpty) {
      final homeItem = mission.items.where((i) => i.seq == 0).firstOrNull;
      if (homeItem != null && (homeItem.x != 0 || homeItem.y != 0)) {
        return LatLng(homeItem.latitude, homeItem.longitude);
      }
    }
    return null;
  }

  /// 将当前地图上使用的坐标还原为 WGS84（与 [_smartConvertWgs84ForMap] 互逆，仅用于距离等物理量）
  LatLng _mapDisplayLatLngToWgs84(LatLng mapPoint) {
    return CoordinateConverter.mapDisplayToWgs84(
      mapPoint.latitude,
      mapPoint.longitude,
      _currentMapSource,
    );
  }

  /// 用地图相机将屏幕触点换算为与航点/飞机一致的地图显示坐标（比回调 [point] 更准）。
  LatLng _resolveMapPickLatLng(TapPosition tapPosition, LatLng fallback) {
    final relative = tapPosition.relative;
    if (relative == null) return fallback;
    try {
      return _mapController.camera.pointToLatLng(
        CustomPoint(relative.dx, relative.dy),
      );
    } catch (_) {
      return fallback;
    }
  }

  // 计算两点之间的距离（米）
  double _calculateDistance(LatLng point1, LatLng point2) {
    const Distance distance = Distance();
    return distance.as(LengthUnit.Meter, point1, point2);
  }

  /// 轨迹点是否有效（与遥测一致：纬/经度绝对值至少有一个 >= 1 才有效，避免 0/小数值导致指向 0,0 的线和已飞距离异常）
  bool _isValidFlightPathPoint(LatLng p) {
    return p.latitude.abs() >= 1.0 || p.longitude.abs() >= 1.0;
  }

  List<Polyline> _buildMapPolylines() {
    final lines = _buildFlightPathPolylines();
    final overlay = DtuGpsTrackOverlayController.instance;
    if (overlay.visible && overlay.points.length >= 2) {
      final maxPoints = AppPerformanceHints.lowPerformanceMode
          ? MapGeometryLimits.maxLowPerformanceTrackPoints
          : MapGeometryLimits.maxTrackPoints;
      final overlayPoints = MapGeometryLimits.sample(
        overlay.points,
        maxPoints: maxPoints,
      );
      lines.add(
        Polyline(
          points: overlayPoints
              .map(
                (p) => _smartConvertWgs84ForMap(p.lat, p.lon),
              )
              .toList(),
          strokeWidth: 4.0,
          color: Colors.orange.withValues(alpha: 0.85),
        ),
      );
    }
    return lines;
  }

  /// 仅用有效点构建飞行轨迹折线（在无效点处断开，避免画出一条指向 0,0 的线）
  List<Polyline> _buildFlightPathPolylines() {
    if (!kReleaseMode) {
      PerformanceMonitor().recordScenarioEvent(
        PerformanceMonitor.scenarioMainMapVideo,
        'build_flight_path_polylines',
      );
    }
    if (_flightPath.length < 2) return [];
    final List<Polyline> result = [];
    List<LatLng> segment = [];
    for (final p in _flightPath) {
      if (_isValidFlightPathPoint(p)) {
        segment.add(p);
      } else {
        if (segment.length >= 2) {
          result.add(Polyline(
            points: List.from(segment),
            strokeWidth: _trackLineStrokeWidth,
            color: _trackLineColor.withValues(alpha: 0.75),
          ));
        }
        segment = [];
      }
    }
    if (segment.length >= 2) {
      result.add(Polyline(
        points: segment,
        strokeWidth: _trackLineStrokeWidth,
        color: _trackLineColor.withValues(alpha: 0.75),
      ));
    }
    return result;
  }

  Future<void> _showDtuLocationSheet(
    double latWgs84,
    double lonWgs84, {
    String? imei,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final imeiLabel = imei != null && imei.length >= 4
        ? 'IMEI ···${imei.substring(imei.length - 4)}'
        : null;
    await showAgcCenterSheet<void>(
      context: context,
      builder: (ctx) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (imeiLabel != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    imeiLabel,
                    style: TextStyle(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      fontSize: AgcType.bodySmall,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ListTile(
              leading: const Icon(Icons.navigation),
              title: Text(l10n.dtu4gNavigate),
              onTap: () async {
                Navigator.pop(ctx);
                await openCoordinateInMapApp(
                  context,
                  latitudeWgs84: latWgs84,
                  longitudeWgs84: lonWgs84,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy),
              title: Text(l10n.dtu4gCopyCoordinates),
              onTap: () async {
                Navigator.pop(ctx);
                await copyCoordinateToClipboard(latWgs84, lonWgs84);
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text(l10n.dtu4gCoordinatesCopied)),
                );
              },
            ),
            if (DtuGpsTrackOverlayController.instance.visible)
              ListTile(
                leading: const Icon(Icons.layers_clear),
                title: Text(l10n.dtu4gTrackHideOnMap),
                onTap: () {
                  DtuGpsTrackOverlayController.instance.clear();
                  Navigator.pop(ctx);
                  if (mounted) setState(() {});
                },
              ),
          ],
        );
      },
    );
  }

  // 将航向从-180~180度转换为0~360度（cdeg单位）
  int _normalizeHeading(int headingCdeg) {
    // headingCdeg是百分度（cdeg），-18000~18000对应-180~180度
    // 转换为0~36000对应0~360度
    int normalized = headingCdeg;
    while (normalized < 0) {
      normalized += 36000;
    }
    while (normalized >= 36000) {
      normalized -= 36000;
    }
    return normalized ~/ 100; // 转换为度
  }

  double _getSmoothedSpeed(double currentSpeedKmh) {
    return currentSpeedKmh >= _speedThreshold ? currentSpeedKmh : 0.0;
  }

  /// 智能坐标转换：根据地图源和坐标位置决定是否转换
  ///
  /// [latitude] 纬度（WGS84，来自飞控）
  /// [longitude] 经度（WGS84，来自飞控）
  /// 返回：转换后的坐标（如果需要转换）或原始坐标（如果不需要转换）
  ///
  /// 坐标系说明：
  /// - 天地图：使用WGS84坐标系（URL中的_w表示WGS84），不需要转换
  /// - 高德地图：使用GCJ-02坐标系，需要从WGS84转换为GCJ-02
  /// - 谷歌地图：中国境内使用GCJ-02，境外使用WGS84
  LatLng _smartConvertWgs84ForMap(double latitude, double longitude) {
    // 判断坐标是否在中国境内
    final isInChina = longitude >= 73.0 &&
        longitude <= 135.0 &&
        latitude >= 18.0 &&
        latitude <= 54.0;

    switch (_currentMapSource) {
      case MapSourceType.tianditu:
        // 天地图使用WGS84坐标系（URL中的_w表示WGS84），不需要转换
        return LatLng(latitude, longitude);

      case MapSourceType.gaode:
        // 高德地图使用GCJ-02坐标系，需要从WGS84转换为GCJ-02
        return CoordinateConverter.wgs84ToGcj02(longitude, latitude);

      case MapSourceType.google:
        // 谷歌地图：根据坐标位置决定
        if (isInChina) {
          // 中国境内：需要转换为GCJ-02
          return CoordinateConverter.wgs84ToGcj02(longitude, latitude);
        } else {
          // 中国境外：直接使用WGS84，不需要转换
          return LatLng(latitude, longitude);
        }
    }
  }

  /// 智能坐标转换（反向）：从地图坐标转换为WGS84存储
  ///
  /// [latitude] 纬度（来自地图，可能是GCJ-02或WGS84）
  /// [longitude] 经度（来自地图，可能是GCJ-02或WGS84）
  /// 返回：WGS84坐标（用于存储到航点/发送给飞控）
  ///
  /// 坐标系说明：
  /// - 天地图：使用WGS84坐标系，直接返回
  /// - 高德地图：使用GCJ-02坐标系，需要转换为WGS84
  /// - 谷歌地图：中国境内是GCJ-02，境外是WGS84
  LatLng _smartConvertToWgs84ForStorage(double latitude, double longitude) {
    // 判断坐标是否在中国境内
    final isInChina = longitude >= 73.0 &&
        longitude <= 135.0 &&
        latitude >= 18.0 &&
        latitude <= 54.0;

    switch (_currentMapSource) {
      case MapSourceType.tianditu:
        // 天地图使用WGS84坐标系，直接返回
        return LatLng(latitude, longitude);

      case MapSourceType.gaode:
        // 高德地图使用GCJ-02坐标系，需要转换为WGS84
        return CoordinateConverter.gcj02ToWgs84(longitude, latitude);

      case MapSourceType.google:
        // 谷歌地图：根据坐标位置决定
        if (isInChina) {
          // 中国境内：地图坐标是GCJ-02，需要转换为WGS84
          return CoordinateConverter.gcj02ToWgs84(longitude, latitude);
        } else {
          // 中国境外：地图坐标已经是WGS84，直接返回
          return LatLng(latitude, longitude);
        }
    }
  }

  /// 按「地图源 + 图层 + 缓存开关」复用 TileProvider。
  final Map<String, TileProvider> _cachedMapTileProviders =
      <String, TileProvider>{};

  String _mapTileLayerCacheKey() {
    final coverageRev =
        _showOfflineCoverage ? (_offlineCoveragePolygons?.length ?? 0) : -1;
    return '${_currentMapSource.index}|$_currentMapLayerType|'
        '${StorageService().isMapCacheEnabled()}|'
        '${StorageService().getMapOfflineMode().storageValue}|'
        'lp:${AppPerformanceHints.lowPerformanceMode}|'
        'cov$coverageRev';
  }

  void _invalidateMapTileLayerCache() {
    _cachedMapTileProviders.clear();
  }

  /// 复用 MapOptions；仅在手势锁/任务规划编辑模式变化时重建。
  MapOptions? _cachedMainMapOptions;
  String? _cachedMainMapOptionsKey;

  String _mainMapOptionsCacheKey() {
    return 'g:$_missionMapGesturesLocked|e:$_missionPlanningMapEditGesturesActive';
  }

  void _invalidateMainMapOptionsCache() {
    _cachedMainMapOptions = null;
    _cachedMainMapOptionsKey = null;
  }

  MapOptions _getStableMainMapOptions({
    required LatLng initialCenter,
    required BuildContext context,
  }) {
    final key = _mainMapOptionsCacheKey();
    if (_cachedMainMapOptionsKey == key && _cachedMainMapOptions != null) {
      return _cachedMainMapOptions!;
    }
    _cachedMainMapOptionsKey = key;
    _cachedMainMapOptions = _buildSharedFlutterMapOptions(
      initialCenter: initialCenter,
      context: context,
    );
    return _cachedMainMapOptions!;
  }

  void _scheduleMainMapTileRepaintKick({Duration? delay}) {
    if (delay != null) {
      Future<void>.delayed(delay, () {
        if (!mounted) return;
        _tryKickFlutterMapTilesFirstPaint();
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _tryKickFlutterMapTilesFirstPaint();
    });
  }

  /// 部分桌面端（如 Windows）上 flutter_map 首帧可能不绘制瓦片，仅显示底色，需拖/缩才刷新。
  /// 地图 ready 后对 zoom 做极小扰动并在下一帧恢复，强制触发相机与瓦片重算。
  void _tryKickFlutterMapTilesFirstPaint() {
    if (!_isFlutterMapMountedForController) return;
    GroundStationMainMap.bootstrapDesktopMapTiles(_mapController);
  }

  // 构建地图图层列表
  List<Widget> _buildMapLayers() {
    final isCacheEnabled = StorageService().isMapCacheEnabled();
    final layers = buildStandardMapTileLayers(
      mapSource: _currentMapSource,
      mapLayerType: _currentMapLayerType,
      isCacheEnabled: isCacheEnabled,
      layerKeyPrefix: 'gs',
      tileProviderCache: _cachedMapTileProviders,
    );
    final coverage = _buildOfflineCoverageLayer();
    if (coverage != null) {
      return [...layers, coverage];
    }
    return layers;
  }

  /// 已下载离线区域覆盖图层（半透明多边形，作为“哪里有离线数据”的提示）。
  Widget? _buildOfflineCoverageLayer() {
    if (!_showOfflineCoverage) return null;
    final polygons = _offlineCoveragePolygons;
    if (polygons == null || polygons.isEmpty) return null;
    return PolygonLayer(
      polygons: polygons
          .map((pts) => Polygon(
                points: pts,
                color: const Color(0x3364B5F6),
                borderColor: const Color(0xFF64B5F6),
                borderStrokeWidth: 1.5,
                isFilled: true,
              ))
          .toList(),
    );
  }

  /// 从持久化记录加载已下载区域多边形（点为下载时的显示坐标，作为覆盖提示）。
  void _loadOfflineCoveragePolygons() {
    try {
      final raw = StorageService().getString('offline_map_regions_v1');
      if (raw == null || raw.trim().isEmpty) {
        _offlineCoveragePolygons = const [];
        return;
      }
      final decoded = jsonDecode(raw);
      final out = <List<LatLng>>[];
      if (decoded is List) {
        for (final item in decoded) {
          if (item is! Map) continue;
          final ptsRaw = (item['points'] as List?) ?? const [];
          final pts = <LatLng>[];
          for (final p in ptsRaw) {
            if (p is Map) {
              final lat = (p['lat'] as num?)?.toDouble();
              final lon = (p['lon'] as num?)?.toDouble();
              if (lat != null && lon != null) pts.add(LatLng(lat, lon));
            }
          }
          if (pts.length >= 3) out.add(pts);
        }
      }
      _offlineCoveragePolygons = out;
    } catch (_) {
      _offlineCoveragePolygons = const [];
    }
  }

  /// 一键在线/离线模式切换后：失效 Provider 缓存并刷新瓦片。
  void _onOfflineModeQuickToggled(MapOfflineMode mode) {
    setState(() {
      _invalidateMapTileLayerCache();
    });
    _scheduleMainMapTileRepaintKick();
    if (mode == MapOfflineMode.offlineOnly) {
      final hasCoverage = (_offlineCoveragePolygons?.isNotEmpty ?? false);
      if (!hasCoverage && mounted) {
        CustomAlert.showInfo(
          context,
          _tg(AppText.ui('已切到仅离线：当前无已下载区域，请先到地图设置预下载离线地图'),
              'Offline only: no downloaded regions yet. Pre-download offline maps in Map Settings'),
          duration: const Duration(seconds: 3),
        );
      }
    }
  }

  void _toggleOfflineCoverage() {
    setState(() {
      _showOfflineCoverage = !_showOfflineCoverage;
      if (_showOfflineCoverage) {
        _loadOfflineCoveragePolygons();
      }
      _invalidateMapTileLayerCache();
    });
    StorageService().setMapOfflineCoverageOverlayEnabled(_showOfflineCoverage);
    _scheduleMainMapTileRepaintKick();
  }

  // 获取图层类型名称
  String _getMapLayerTypeName(int layerType, BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    switch (layerType) {
      case 0:
        return localizations.satelliteMap;
      case 1:
        return localizations.vectorMap;
      default:
        return localizations.satelliteMap;
    }
  }

  String _getMapSourceName(MapSourceType source, BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    switch (source) {
      case MapSourceType.tianditu:
        return localizations.tianditu;
      case MapSourceType.google:
        return localizations.googleMap;
      case MapSourceType.gaode:
        return localizations.gaodeMap;
    }
  }

  // 切换地图图层（支持天地图、谷歌、高德）
  // 循环切换：影像图(0) <-> 矢量图(1)
  void _switchMapLayer() {
    setState(() {
      _currentMapLayerType = (_currentMapLayerType + 1) % 2;
      _invalidateMapTileLayerCache();
      final storageService = StorageService();
      storageService.saveMapLayerType(_currentMapLayerType);
      final layerName = _getMapLayerTypeName(_currentMapLayerType, context);
      debugPrint(
          '🔄 [地图图层] ${_getMapSourceName(_currentMapSource, context)} 已切换到: $layerName');
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showInfo(context, localizations.switchedTo(layerName),
          duration: const Duration(seconds: 1));
    });
    _scheduleMainMapTileRepaintKick();
  }

  /// 主地图右下角控件（离线、图层、3D）是否显示。
  bool _showMainMapCornerControls(BuildContext context) {
    if (_isFlightControlSettingsVisible || _isAnalyzeToolsVisible) {
      return false;
    }
    if (_isMissionPlanningVisible && _isMissionPlanningSidePanelExpanded) {
      return false;
    }
    if (_isVideoFullscreen && !_isUIOverlayVisible) return false;
    if (_isRightPanelVisible &&
        (_isConnectionSettingsVisible ||
            _isRtkNtripSettingsVisible ||
            _isPhysicalJoystickSettingsVisible ||
            _isElrsTransmitterSettingsVisible)) {
      return false;
    }
    return true;
  }

  double _mainMapCornerControlsBottomInset(BuildContext context) {
    final viewBottom = MediaQuery.viewPaddingOf(context).bottom;
    const base = 8.0;
    final showClassicBottomBar = (!_isVideoFullscreen || _isUIOverlayVisible) &&
        !_is3DViewEnabled &&
        _attitudeIndicatorStyle == 0 &&
        !_isMissionPlanningVisible &&
        !_useTelemetryHudLayout(context);
    if (showClassicBottomBar) {
      return 10.0 + 77.0 * _mainLayoutScale + 8.0 + viewBottom;
    }
    if (_isMissionPlanningVisible && _isMissionPlanningSidePanelExpanded) {
      return 88.0 + viewBottom + 8.0;
    }
    return base + viewBottom;
  }

  double _mainMapCornerControlsRightInset(
    BuildContext context, {
    bool dtuLink = false,
  }) {
    const base = 8.0;
    if (_showTelemetryHudSidePanel(context)) {
      return _telemetryHudSidePanelWidth(context, dtuLink: dtuLink) +
          TelemetryHudTheme.sidePanelMargin * 2;
    }
    if (!_useTelemetryHudLayout(context) && _isRightPanelVisible) {
      return 300 + base;
    }
    return base;
  }

  Widget _buildMainMapCornerControlsOverlay(
    BuildContext context, {
    bool dtuLink = false,
  }) {
    final glass = FrostedGlassTheme.of(context);
    final localizations = AppLocalizations.of(context)!;
    return Positioned(
      bottom: _mainMapCornerControlsBottomInset(context),
      right: _mainMapCornerControlsRightInset(context, dtuLink: dtuLink),
      child: _buildMainMapCornerControlsRow(context, glass, localizations),
    );
  }

  /// 3D WebView 内视角工具栏 top（px），避开左侧返回枢纽与顶栏。
  double _live3dViewToolbarTopPx(BuildContext context) {
    final topSafe = MediaQuery.viewPaddingOf(context).top;
    var y = topSafe +
        TelemetryHudTheme.topBarHeight +
        TelemetryHudTheme.sidePanelMargin;
    if (widget.phoneTelemetryMode) {
      y += TelemetryHudTheme.backButtonSize + 7 + 18 + 10;
    } else {
      y += 12;
    }
    return y;
  }

  /// 3D WebView 之上的 HUD / 右下角控件（避免被原生 WebView 遮挡）。
  Widget _buildLive3dChromeOverlay(BuildContext context) {
    final topSafeInset = MediaQuery.viewPaddingOf(context).top;
    final glass = FrostedGlassTheme.of(context);
    final localizations = AppLocalizations.of(context)!;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // 3D 视角切换（自由/HUD/跟随）在 Live3DViewer 右上角；此处仅保留地图|3D 等右下角控件。
        if (widget.phoneTelemetryMode &&
            (!_isVideoFullscreen || _isUIOverlayVisible) &&
            !_isFlightControlSettingsVisible &&
            !_isAnalyzeToolsVisible)
          TelemetryHudBackHubButton(
            onBack: _popPhoneTelemetryHub,
            label: localizations.returnToHub,
            top: topSafeInset +
                TelemetryHudTheme.topBarHeight +
                TelemetryHudTheme.sidePanelMargin,
            left: TelemetryHudTheme.toolLeft,
          ),
        if (_showMainMapCornerControls(context))
          Selector<TelemetryProvider, bool>(
            selector: (_, p) => p.connectionService.isDtuLink,
            builder: (context, dtuLink, _) {
              return Positioned(
                bottom: _mainMapCornerControlsBottomInset(context),
                right: _mainMapCornerControlsRightInset(
                  context,
                  dtuLink: dtuLink,
                ),
                child: _buildMainMapCornerControlsRow(
                  context,
                  glass,
                  localizations,
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildMainMapCornerControlsRow(
    BuildContext context,
    FrostedGlassTheme glass,
    AppLocalizations localizations,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!_is3DViewEnabled) ...[
          MapOfflineStatusControl(
            coverageEnabled: _showOfflineCoverage,
            onToggleOfflineMode: _onOfflineModeQuickToggled,
            onToggleCoverage: _toggleOfflineCoverage,
          ),
          const SizedBox(width: 6),
        ],
        GestureDetector(
          onTap: () {
            if (_is3DViewEnabled) {
              setState(() => _is3DViewEnabled = false);
              _storageService.setBool(_prefMainMap3dEnabled, false);
            } else {
              _switchMapLayer();
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: glass.panelBackground,
              borderRadius: BorderRadius.circular(AgcRadius.xs),
              border: Border.all(
                color: glass.panelBorder.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: Text(
              _is3DViewEnabled
                  ? AppText.ui('地图')
                  : _getMapLayerTypeName(_currentMapLayerType, context),
              style: TextStyle(
                fontSize: AgcType.micro,
                color: glass.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        GestureDetector(
          onTap: () {
            if (!_is3DViewEnabled) {
              unawaited(_enableMainMap3dView(context));
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _is3DViewEnabled
                  ? glass.panelBorder.withValues(alpha: 0.5)
                  : glass.panelBackground,
              borderRadius: BorderRadius.circular(AgcRadius.xs),
              border: Border.all(
                color: glass.panelBorder.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: Text(
              localizations.view3d,
              style: TextStyle(
                fontSize: AgcType.micro,
                color: glass.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // MP 风格：1:1 正方形布局，支持左右上下拖动
  Widget _buildMpStyleBlockPositioned(
      TelemetryData telemetry, TelemetryProvider provider) {
    final homeWgs84 = _getEffectiveHomePositionWgs84(provider);
    final homeDistanceM =
        homeWgs84 != null && telemetry.latitude != 0 && telemetry.longitude != 0
            ? _calculateDistance(
                LatLng(telemetry.latitude, telemetry.longitude),
                homeWgs84,
              )
            : 0.0;
    final flightDistanceM =
        _buildTelemetryHudFlightStats().totalDistanceKm * 1000.0;

    // 外形固定为正方形；拖动只动外层 Positioned，不重建姿态内容。
    final content = ClipRect(
      clipBehavior: Clip.hardEdge,
      child: RepaintBoundary(
        child: FittedBox(
          fit: BoxFit.fill,
          alignment: Alignment.center,
          child: SizedBox(
            width: MpStyleAttitudeDisplayWidget.designWidth,
            height: MpStyleAttitudeDisplayWidget.designHeight,
            child: MpStyleAttitudeDisplayWidget(
              telemetry: telemetry,
              isArmed: provider.isArmedForDisplay,
              useRelativeAltitude:
                  _selectedAltitudeType == AltitudeType.relative,
              homeDistanceM: homeDistanceM,
              flightDistanceM: flightDistanceM,
              flightDuration: _flightDurationTracker.current,
            ),
          ),
        ),
      ),
    );

    return ListenableBuilder(
      listenable: _mainLayoutMpBlockListenable,
      child: content,
      builder: (context, child) => _positionHudDragHost(
        context: context,
        child: child!,
        squareSize: MpStyleAttitudeDisplayWidget.designSize,
      ),
    );
  }

  /// 横屏遥测 HUD 左下角姿态球：拖动 + 捏合缩放（与 MP 风格块共用持久化几何）。
  Widget _buildTelemetryHudAttitudePositioned(BuildContext context) {
    final baseSize = TelemetryHudTheme.attitudeSize;
    final designW = TelemetryHudTheme.attitudeBlockWidth(baseSize);
    final designH = TelemetryHudTheme.attitudeBlockHeight(baseSize);
    final content = SizedBox(
      width: designW,
      height: designH,
      child: TelemetryHudAttitude(
        size: baseSize,
        useRelativeAltitude: _selectedAltitudeType == AltitudeType.relative,
      ),
    );

    return ListenableBuilder(
      listenable: _mainLayoutMpBlockListenable,
      child: ClipRect(
        child: FittedBox(
          fit: BoxFit.contain,
          alignment: Alignment.bottomLeft,
          child: content,
        ),
      ),
      builder: (context, child) => _positionHudDragHost(
        context: context,
        child: child!,
        width: designW,
        height: designH,
        defaultLeft: TelemetryHudTheme.toolLeft,
        liftDefaultBottomNearMissionBar: true,
      ),
    );
  }

  Widget _positionHudDragHost({
    required BuildContext context,
    required Widget child,
    double? squareSize,
    double? width,
    double? height,
    double? defaultLeft,
    bool liftDefaultBottomNearMissionBar = false,
  }) {
    final layoutScale = _mainLayoutScale;
    var layoutBottom = _mainLayoutBottom;
    var layoutLeft = _mainLayoutLeft;
    final blockW = (width ?? squareSize ?? 0) * layoutScale;
    final blockH = (height ?? squareSize ?? 0) * layoutScale;
    final screenSize = MediaQuery.sizeOf(context);
    final maxLeft = (screenSize.width - blockW).clamp(0.0, double.infinity);
    final maxBottom = (screenSize.height - blockH).clamp(0.0, double.infinity);
    if (defaultLeft != null && layoutLeft < 0) {
      layoutLeft = defaultLeft;
    }
    if (liftDefaultBottomNearMissionBar) {
      final missionBottomReserve =
          _isMissionPlanningVisible && _isMissionPlanningSidePanelExpanded
              ? 88.0 + MediaQuery.viewPaddingOf(context).bottom
              : 0.0;
      if (layoutBottom <= TelemetryHudTheme.attitudeBottom + 1 &&
          missionBottomReserve > 0) {
        layoutBottom = missionBottomReserve;
      }
    }
    final effectiveLeft = layoutLeft < 0
        ? (screenSize.width - blockW) / 2
        : layoutLeft.clamp(0.0, maxLeft);
    final effectiveBottom = layoutBottom.clamp(0.0, maxBottom);
    return Positioned(
      left: effectiveLeft,
      bottom: effectiveBottom,
      child: SizedBox(
        width: blockW,
        height: blockH,
        child: _wrapHudDragScale(
          maxLeft: maxLeft,
          maxBottom: maxBottom,
          effectiveLeft: effectiveLeft,
          effectiveBottom: effectiveBottom,
          layoutScale: layoutScale,
          child: child,
        ),
      ),
    );
  }

  // 底部数据面板
  Widget _buildBottomDataPanel(
    dynamic telemetry,
    GlobalKey key,
    LatLng? homePosition,
    List<LatLng> flightPath, {
    double fontScale = 1.0,
    double? centerGap,
    Widget? centerWidget,
    double? centerHeight,
  }) {
    final glass = FrostedGlassTheme.of(context);
    // 优化：使用缓存避免重复计算距离
    final currentPosition = LatLng(telemetry.latitude, telemetry.longitude);

    // 计算离家的直线距离（米）- 使用缓存
    double homeDistance = 0.0;
    bool shouldCalculateDistance = true;
    if (Platform.isWindows && telemetry.satellitesVisible == 0) {
      shouldCalculateDistance = false;
    }

    if (shouldCalculateDistance &&
        homePosition != null &&
        telemetry.latitude != 0 &&
        telemetry.longitude != 0) {
      // 检查缓存：如果位置或homePosition没有变化，使用缓存值
      if (_cachedHomeDistance != null &&
          _lastCachedHomePosition == homePosition &&
          _lastCachedCurrentPosition != null &&
          _calculateDistance(_lastCachedCurrentPosition!, currentPosition) <
              10.0) {
        // 当前位置变化小于10米，使用缓存
        homeDistance = _cachedHomeDistance!;
      } else {
        // 重新计算
        homeDistance = _calculateDistance(currentPosition, homePosition);
        _cachedHomeDistance = homeDistance;
        _lastCachedHomePosition = homePosition;
        _lastCachedCurrentPosition = currentPosition;
      }
    }

    // 计算航程距离（飞行轨迹总距离，米）- 使用缓存
    double flightDistance = 0.0;
    if (flightPath.length > 1) {
      // 检查缓存：如果flightPath没有变化，使用缓存值
      if (_cachedFlightDistance != null &&
          _lastCachedFlightPath != null &&
          _lastCachedFlightPath!.length == flightPath.length) {
        // 检查是否真的相同（比较最后一个点）
        if (_lastCachedFlightPath!.last == flightPath.last &&
            _lastCachedFlightPath!.first == flightPath.first) {
          // 使用缓存
          flightDistance = _cachedFlightDistance!;
        } else {
          // 重新计算（只计算新增的部分，且仅统计有效点之间的线段，避免 0,0 导致已飞距离异常）
          flightDistance = _cachedFlightDistance!;
          final lastIndex = _lastCachedFlightPath!.length - 1;
          if (lastIndex >= 0 && lastIndex < flightPath.length - 1) {
            for (int i = lastIndex + 1; i < flightPath.length; i++) {
              final a = flightPath[i - 1];
              final b = flightPath[i];
              if (_isValidFlightPathPoint(a) && _isValidFlightPathPoint(b)) {
                flightDistance += _calculateDistance(a, b);
              }
            }
          } else {
            flightDistance = 0.0;
            for (int i = 1; i < flightPath.length; i++) {
              final a = flightPath[i - 1];
              final b = flightPath[i];
              if (_isValidFlightPathPoint(a) && _isValidFlightPathPoint(b)) {
                flightDistance += _calculateDistance(a, b);
              }
            }
          }
          _cachedFlightDistance = flightDistance;
          _lastCachedFlightPath = List.from(flightPath);
        }
      } else {
        // 首次计算或flightPath变化，仅统计有效点之间的线段
        for (int i = 1; i < flightPath.length; i++) {
          final a = flightPath[i - 1];
          final b = flightPath[i];
          if (_isValidFlightPathPoint(a) && _isValidFlightPathPoint(b)) {
            flightDistance += _calculateDistance(a, b);
          }
        }
        _cachedFlightDistance = flightDistance;
        _lastCachedFlightPath = List.from(flightPath);
      }
    }

    // 左侧数据列
    final leftColumn = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Builder(
              builder: (context) {
                final isConnected =
                    context.read<TelemetryProvider>().isConnected;
                final localizations = AppLocalizations.of(context)!;
                final text = isConnected
                    ? '${telemetry.satellitesVisible}${localizations.satellitesUnit}'
                    : localizations.notConnected;
                return Text(
                  text,
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: 12 * fontScale,
                  ),
                );
              },
            ),
            SizedBox(width: 4 * fontScale),
            Icon(Icons.satellite, size: 14 * fontScale, color: glass.iconColor),
          ],
        ),
        const SizedBox(height: 4),
        Builder(
          builder: (context) {
            final provider =
                Provider.of<TelemetryProvider>(context, listen: false);
            final parameters = provider.parameters;
            // 保留车辆类型检测（后续若需按机型调整显示可直接使用）
            // ignore: unused_local_variable
            final vehicleType = VehicleTypeDetector.detectVehicleType(
              parameters,
              telemetry.mavType,
              firmwareVersion: telemetry.firmwareVersion,
              firmwareName: telemetry.firmwareName,
            );

            // 根据遥测设置选择显示空速还是地速，并按单位偏好格式化
            final preferAirSpeed = _selectedSpeedType == SpeedType.air;
            final showingAirSpeed = preferAirSpeed && telemetry.airSpeed > 0;
            final speedUnit = context.watch<TelemetrySpeedUnitProvider>().unit;

            final String speedText;
            if (showingAirSpeed) {
              speedText = TelemetrySpeedUnitProvider.formatMs(
                telemetry.displayAirSpeedMs,
                speedUnit,
              );
            } else {
              // 平滑在 km/h 域进行，再按单位输出
              final smoothedKmh = _getSmoothedSpeed(telemetry.displaySpeedKmh);
              final ms = smoothedKmh / 3.6;
              speedText = TelemetrySpeedUnitProvider.formatMs(ms, speedUnit);
            }

            final speedIcon = showingAirSpeed ? Icons.air : Icons.speed;

            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    speedText,
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 12 * fontScale,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
                SizedBox(width: 4 * fontScale),
                Icon(speedIcon, size: 14 * fontScale, color: glass.iconColor),
              ],
            );
          },
        ),
        const SizedBox(height: 4),
        Tooltip(
          message: Localizations.localeOf(context)
                  .languageCode
                  .toLowerCase()
                  .startsWith('zh')
              ? AppText.ui('离家距离')
              : 'Distance to home',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${(homeDistance / 1000.0).toStringAsFixed(2)} km',
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 12 * fontScale,
                ),
              ),
              SizedBox(width: 4 * fontScale),
              Icon(Icons.straighten,
                  size: 14 * fontScale, color: glass.iconColor),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Tooltip(
          message: Localizations.localeOf(context)
                  .languageCode
                  .toLowerCase()
                  .startsWith('zh')
              ? AppText.ui('总时间')
              : 'Flight time',
          child: ValueListenableBuilder<int>(
            valueListenable: _flightDurationUiRevision,
            builder: (context, _, __) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    FlightDurationTracker.format(
                        _flightDurationTracker.current),
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 12 * fontScale,
                    ),
                  ),
                  SizedBox(width: 4 * fontScale),
                  Icon(Icons.schedule,
                      size: 14 * fontScale, color: glass.iconColor),
                ],
              );
            },
          ),
        ),
      ],
    );

    // 右侧数据列
    final rightColumn = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.explore, size: 14 * fontScale, color: glass.iconColor),
            SizedBox(width: 4 * fontScale),
            Text(
              '${_normalizeHeading(telemetry.heading)}°',
              style: TextStyle(
                color: glass.textPrimary,
                fontSize: 12 * fontScale,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _selectedAltitudeType == AltitudeType.relative
                  ? Icons.swap_vert
                  : Icons.terrain,
              size: 14 * fontScale,
              color: glass.iconColor,
            ),
            SizedBox(width: 4 * fontScale),
            Text(
              '${(_selectedAltitudeType == AltitudeType.relative ? telemetry.relativeAltitudeM : telemetry.altitudeM).toStringAsFixed(0)} m',
              style: TextStyle(
                color: glass.textPrimary,
                fontSize: 12 * fontScale,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Tooltip(
          message: Localizations.localeOf(context)
                  .languageCode
                  .toLowerCase()
                  .startsWith('zh')
              ? AppText.ui('总航程')
              : 'Total range',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.route, size: 14 * fontScale, color: glass.iconColor),
              SizedBox(width: 4 * fontScale),
              Text(
                '${(flightDistance / 1000.0).toStringAsFixed(2)} km',
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 12 * fontScale,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final bool embedCenter = centerWidget != null && centerHeight != null;
    final double rowHeight = embedCenter ? centerHeight! : (92 * fontScale);
    final double gap = centerGap ?? 120.0; // 经典布局 105，与姿态球直径一致
    return Align(
      alignment: Alignment.center,
      child: Container(
        key: key, // 添加GlobalKey用于获取位置
        height: rowHeight,
        padding: embedCenter
            ? const EdgeInsets.symmetric(horizontal: 4)
            : const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: FrostedGlassTheme.of(context).panelBackground,
          borderRadius: BorderRadius.circular(60),
        ),
        clipBehavior: Clip.none,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(width: 80, child: Center(child: leftColumn)),
            if (embedCenter) centerWidget! else SizedBox(width: gap),
            SizedBox(width: 80, child: Center(child: rightColumn)),
          ],
        ),
      ),
    );
  }

  // 独立显示的地平仪（底部中间，尺寸可调）
  Widget _buildAttitudeIndicator(TelemetryData telemetry,
      [double? targetDiameter]) {
    final diameter = targetDiameter ?? (120.0 * _mainLayoutScale);
    const double originalSize = 214.84375;
    final scale = diameter / originalSize;

    // 将yaw从弧度转换为0-360度
    // yaw范围是-π到π（-180到180度），需要转换为0-360度
    double yawDegrees = telemetry.yaw * 180 / 3.141592653589793;
    // 确保在0-360度范围内
    while (yawDegrees < 0) {
      yawDegrees += 360;
    }
    while (yawDegrees >= 360) {
      yawDegrees -= 360;
    }
    // 转换回弧度（用于地平仪显示）
    double yawNormalized = yawDegrees * 3.141592653589793 / 180;

    return Transform.scale(
      scale: scale,
      child: RepaintBoundary(
        child: ValueListenableBuilder<double>(
          valueListenable: _phoneBearingNotifier,
          builder: (context, phoneBearing, _) {
            var normalizedPhoneBearing = phoneBearing;
            while (normalizedPhoneBearing < 0) {
              normalizedPhoneBearing += 360;
            }
            while (normalizedPhoneBearing >= 360) {
              normalizedPhoneBearing -= 360;
            }
            return AttitudeIndicatorWidget(
              pitch: telemetry.pitch,
              roll: telemetry.roll,
              yaw: yawNormalized, // 使用归一化后的yaw（0-360度对应的弧度）
              phoneBearing: normalizedPhoneBearing, // 使用手机罗盘方向（PC端为0，上为北）
              style: _attitudeIndicatorStyle, // 0=默认风格 1=MP风格
            );
          },
        ),
      ),
    );
  }

  void _openPhysicalJoystickSettings() {
    setState(() {
      _isRightPanelVisible = true;
      _isPhysicalJoystickSettingsVisible = true;
      _isVirtualJoystickSettingsVisible = false;
      _isElrsTransmitterSettingsVisible = false;
      _isSettingsPanelVisible = false;
      _isConnectionSettingsVisible = false;
      _isMapSettingsVisible = false;
      _isTelemetrySettingsVisible = false;
      _isInterfaceSettingsVisible = false;
    });
    _collapseMissionPlanningPanelOnExternalScreen();
  }

  /// 打开 ELRS 高频头（USB/CRSF）设置页；非 Android 仅提示。
  void _openElrsTransmitterSettings() {
    if (!crsfUsbPlatformSupported) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(AppLocalizations.of(context)!.elrsAndroidOnlyMessage)),
      );
      return;
    }
    setState(() {
      _isRightPanelVisible = true;
      _isElrsTransmitterSettingsVisible = true;
      _isSettingsPanelVisible = false;
      _isConnectionSettingsVisible = false;
    });
    _collapseMissionPlanningPanelOnExternalScreen();
  }

  void _openDtu4gSettings() {
    final portrait = !widget.phoneTelemetryMode &&
        MediaQuery.orientationOf(context) == Orientation.portrait;
    setState(() {
      _isDtuTrackingShellVisible = portrait;
      _isRightPanelVisible = !portrait;
      _isDtu4gSettingsVisible = !portrait;
      _dtuTrackingPlacement =
          portrait ? Orientation.portrait : Orientation.landscape;
      _isSettingsPanelVisible = false;
      _isConnectionSettingsVisible = false;
      _isMapSettingsVisible = false;
      _isTelemetrySettingsVisible = false;
      _isInterfaceSettingsVisible = false;
      _isVirtualJoystickSettingsVisible = false;
      _isElrsTransmitterSettingsVisible = false;
      _isVoiceSettingsVisible = false;
      _isVoiceControlVisible = false;
      _isLanguageSettingsVisible = false;
      _isAISettingsVisible = false;
      _isVideoSettingsVisible = false;
      _isFirmwareUpdateVisible = false;
      _isRemoteIdVisible = false;
      _isUomRegistrationVisible = false;
      _isAboutVisible = false;
      _isFlightControllerManualVisible = false;
      _isFlightRecordVisible = false;
      _isMoreDataVisible = false;
      _isFlightControlSettingsVisible = false;
      _isMissionPlanningVisible = false;
    });
    _collapseMissionPlanningPanelOnExternalScreen();
  }

  void _closeDtuTrackingShell() {
    setState(() {
      _isDtuTrackingShellVisible = false;
      _dtuTrackingPlacement = null;
    });
  }

  void _closeDtuTrackingPanel() {
    setState(() {
      _isDtu4gSettingsVisible = false;
      _isRightPanelVisible = false;
      _dtuTrackingPlacement = null;
    });
  }

  void _syncDtuTrackingForOrientation(Orientation orientation) {
    final trackingOpen = _isDtuTrackingShellVisible || _isDtu4gSettingsVisible;
    if (!trackingOpen) {
      _dtuTrackingPlacement = null;
      return;
    }
    if (_dtuTrackingPlacement == orientation) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_isDtuTrackingShellVisible && !_isDtu4gSettingsVisible) return;

      setState(() {
        if (orientation == Orientation.portrait) {
          _isDtuTrackingShellVisible = true;
          _isDtu4gSettingsVisible = false;
          if (_isRightPanelVisible &&
              !_rightPanelHasContentBesidesDtuTracking()) {
            _isRightPanelVisible = false;
          }
        } else {
          _isDtuTrackingShellVisible = false;
          _isDtu4gSettingsVisible = true;
          _isRightPanelVisible = true;
        }
        _dtuTrackingPlacement = orientation;
      });
    });
  }

  bool _rightPanelHasContentBesidesDtuTracking() {
    return _isSettingsPanelVisible ||
        _isConnectionSettingsVisible ||
        _isMapSettingsVisible ||
        _isTelemetrySettingsVisible ||
        _isInterfaceSettingsVisible ||
        _isVirtualJoystickSettingsVisible ||
        _isElrsTransmitterSettingsVisible ||
        _isVoiceSettingsVisible ||
        _isVoiceControlVisible ||
        _isLanguageSettingsVisible ||
        _isAISettingsVisible ||
        _isVideoSettingsVisible ||
        _isFirmwareUpdateVisible ||
        _isRemoteIdVisible ||
        _isUomRegistrationVisible ||
        _isAboutVisible ||
        _isFlightControllerManualVisible ||
        _isFlightRecordVisible ||
        _isMoreDataVisible ||
        _isAnalyzeToolsVisible ||
        _isFlightControlSettingsVisible ||
        _isMissionPlanningVisible ||
        _isRtkNtripSettingsVisible ||
        _isPhysicalJoystickSettingsVisible;
  }

  void _openRtkNtripSettings() {
    if (!RtkPlatformBinding.instance.showInSystemSettings) return;
    setState(() {
      _isRightPanelVisible = true;
      _isRtkNtripSettingsVisible = true;
      _isSettingsPanelVisible = false;
      _isConnectionSettingsVisible = false;
      _isMapSettingsVisible = false;
      _isTelemetrySettingsVisible = false;
      _isInterfaceSettingsVisible = false;
      _isVirtualJoystickSettingsVisible = false;
      _isElrsTransmitterSettingsVisible = false;
      _isVoiceSettingsVisible = false;
      _isVoiceControlVisible = false;
      _isLanguageSettingsVisible = false;
      _isAISettingsVisible = false;
      _isVideoSettingsVisible = false;
      _isFirmwareUpdateVisible = false;
      _isRemoteIdVisible = false;
      _isUomRegistrationVisible = false;
      _isAboutVisible = false;
      _isFlightControllerManualVisible = false;
      _isFlightRecordVisible = false;
      _isMoreDataVisible = false;
      _isFlightControlSettingsVisible = false;
      _isMissionPlanningVisible = false;
    });
    _collapseMissionPlanningPanelOnExternalScreen();
  }

  /// 右侧面板当前是否承载某个具体内容页（不含已废弃的旧版功能主菜单）。
  bool _rightPanelHasAnyScreen() {
    return _isRtkNtripSettingsVisible ||
        _isElrsTransmitterSettingsVisible ||
        _isPhysicalJoystickSettingsVisible ||
        _isRemoteAssistVisible ||
        _isConnectionSettingsVisible ||
        _isMapSettingsVisible ||
        _isTelemetrySettingsVisible ||
        _isInterfaceSettingsVisible ||
        _isVirtualJoystickSettingsVisible ||
        _isVoiceSettingsVisible ||
        _isVoiceControlVisible ||
        _isLanguageSettingsVisible ||
        _isDtu4gSettingsVisible ||
        _isAISettingsVisible ||
        _isVideoSettingsVisible ||
        _isFirmwareUpdateVisible ||
        _isRemoteIdVisible ||
        _isUomRegistrationVisible ||
        _isAboutVisible ||
        _isFlightControllerManualVisible ||
        _isMoreDataVisible ||
        _isFlightRecordVisible ||
        _isSettingsPanelVisible;
  }

  // 右侧菜单面板（连接设置时全屏，其余为 300 宽）
  Widget _buildRightPanel(TelemetryProvider provider) {
    // 旧版功能主菜单（MainMenuPanel）已废弃：当右面板没有任何具体内容页时，
    // 不再回落显示旧主菜单，而是收起右面板回到 HUD，避免“点设置/更多后跳回老主界面”。
    if (!_rightPanelHasAnyScreen()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isRightPanelVisible && !_rightPanelHasAnyScreen()) {
          setState(() {
            _isRightPanelVisible = false;
            _lastShownWasSettingsPanel = false;
          });
        }
      });
      return const SizedBox.shrink();
    }
    if (_isRtkNtripSettingsVisible) {
      return SizedBox.expand(
        child: RtkPlatformBinding.instance.buildSettingsPanel(
          embeddedInFlightControl: false,
          onBack: () {
            setState(() {
              _isRtkNtripSettingsVisible = false;
            });
          },
        ),
      );
    }
    if (_isElrsTransmitterSettingsVisible) {
      return SizedBox.expand(
        child: ElrsTransmitterSettingsScreen(
          onBack: () {
            setState(() {
              _isElrsTransmitterSettingsVisible = false;
            });
          },
        ),
      );
    }
    if (_isPhysicalJoystickSettingsVisible) {
      return SizedBox.expand(
        child: PhysicalJoystickSettingsScreen(
          onBack: () {
            setState(() {
              _isPhysicalJoystickSettingsVisible = false;
            });
          },
        ),
      );
    }
    if (_isRemoteAssistVisible) {
      return SizedBox.expand(
        child: DtuRemoteAssistScreen(
          onBack: () {
            setState(() => _isRemoteAssistVisible = false);
          },
          onRemoteConnected: (displayName, deviceId) {
            setState(() {
              _isRemoteAssistVisible = false;
              _isConnectionSettingsVisible = true;
              _isRightPanelVisible = true;
              _pendingRemoteDeviceOpen = (
                displayName: displayName,
                deviceId: deviceId,
              );
            });
          },
          initialMode: RemoteAssistMode.mavlink,
        ),
      );
    }
    if (_isConnectionSettingsVisible) {
      return SizedBox.expand(
        child: ConnectionSettingsScreen(
          initialOpenDeviceDetail: _pendingRemoteDeviceOpen,
          onBack: () {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() {
                _isConnectionSettingsVisible = false;
                _pendingRemoteDeviceOpen = null;
              });
            });
          },
          onOpenTelemetry: _openTelemetryMapFromConnectionSettings,
        ),
      );
    }
    return Container(
      width: 300,
      color: Colors.transparent,
      child: _isMapSettingsVisible
          ? MapSettingsScreen(
              initialMapSource: _currentMapSource,
              initialMapLayerType: _currentMapLayerType,
              onBack: () {
                setState(() {
                  _isMapSettingsVisible = false;
                });
              },
              onMapSourceChanged: (source) {
                setState(() {
                  _currentMapSource = source;
                  _invalidateMapTileLayerCache();
                });
                _scheduleMainMapTileRepaintKick();
              },
              onMapLayerTypeChanged: (layerType) {
                setState(() {
                  _currentMapLayerType = layerType == 2 ? 1 : layerType;
                  _invalidateMapTileLayerCache();
                });
                _storageService.saveMapLayerType(_currentMapLayerType);
                _scheduleMainMapTileRepaintKick();
              },
            )
          : _isTelemetrySettingsVisible
              ? RepaintBoundary(
                  child: TelemetrySettingsScreen(
                    onBack: () {
                      setState(() {
                        _isTelemetrySettingsVisible = false;
                      });
                    },
                    initialAltitudeType: _selectedAltitudeType,
                    initialSpeedType: _selectedSpeedType,
                    onAltitudeTypeChanged: (type) {
                      setState(() {
                        _selectedAltitudeType = type;
                      });
                      _bumpMpHudTelemetryRevision();
                    },
                    onSpeedTypeChanged: (type) {
                      setState(() {
                        _selectedSpeedType = type;
                      });
                    },
                  ),
                )
              : _isInterfaceSettingsVisible
                  ? InterfaceSettingsScreen(
                      onBack: () {
                        setState(() {
                          _isInterfaceSettingsVisible = false;
                        });
                        _loadMainLayoutSettings();
                      },
                      onMainLayoutChanged: () {
                        if (mounted) setState(() => _loadMainLayoutSettings());
                      },
                      onAircraftIconChanged: (_) {
                        if (mounted) setState(() {});
                      },
                      onTrackLineColorChanged: (_) {
                        if (mounted) _onTrackLineAppearanceChanged();
                      },
                      onTrackLineWidthChanged: (_) {
                        if (mounted) _onTrackLineAppearanceChanged();
                      },
                    )
                  : _isVirtualJoystickSettingsVisible
                      ? VirtualJoystickSettingsScreen(
                          onBack: () {
                            setState(() {
                              _isVirtualJoystickSettingsVisible = false;
                              _isElrsTransmitterSettingsVisible = false;
                            });
                          },
                        )
                      : _isVoiceSettingsVisible
                          ? VoiceSettingsScreen(
                              onBack: () {
                                setState(() {
                                  _isVoiceSettingsVisible = false;
                                });
                              },
                            )
                          : _isVoiceControlVisible
                              ? VoiceControlScreen(
                                  onBack: () {
                                    setState(() {
                                      _isVoiceControlVisible = false;
                                    });
                                  },
                                )
                              : _isLanguageSettingsVisible
                                  ? LanguageSettingsScreen(
                                      onBack: () {
                                        setState(() {
                                          _isLanguageSettingsVisible = false;
                                        });
                                      },
                                    )
                                  : _isDtu4gSettingsVisible
                                      ? DtuTrackingShellScreen(
                                          embedded: true,
                                          onClose: _closeDtuTrackingPanel,
                                        )
                                      : _isAISettingsVisible
                                          ? AISettingsScreen(
                                              onBack: () {
                                                setState(() {
                                                  _isAISettingsVisible = false;
                                                  _isDtu4gSettingsVisible =
                                                      false;
                                                });
                                              },
                                            )
                                          : _isVideoSettingsVisible
                                              ? VideoSettingsScreen(
                                                  initialUvcDeviceId:
                                                      _pendingUvcAttachDeviceId,
                                                  onBack: () {
                                                    setState(() {
                                                      _isVideoSettingsVisible =
                                                          false;
                                                      _pendingUvcAttachDeviceId =
                                                          null;
                                                    });
                                                  },
                                                )
                                              : _isFirmwareUpdateVisible
                                                  ? FirmwareUpdateSettings(
                                                      onBack: () {
                                                        setState(() {
                                                          _isFirmwareUpdateVisible =
                                                              false;
                                                        });
                                                      },
                                                      controller:
                                                          _firmwareUpdateController,
                                                    )
                                                  : _isRemoteIdVisible
                                                      ? RemoteIdScreen(
                                                          onBack: () {
                                                            setState(() {
                                                              _isRemoteIdVisible =
                                                                  false;
                                                              _isUomRegistrationVisible =
                                                                  false;
                                                            });
                                                          },
                                                        )
                                                      : _isUomRegistrationVisible
                                                          ? UomRegistrationScreen(
                                                              onBack: () {
                                                                setState(() {
                                                                  _isUomRegistrationVisible =
                                                                      false;
                                                                });
                                                              },
                                                            )
                                                          : _isAboutVisible
                                                              ? AboutScreen(
                                                                  onBack: () {
                                                                    setState(
                                                                        () {
                                                                      _isAboutVisible =
                                                                          false;
                                                                    });
                                                                  },
                                                                )
                                                              : _isFlightControllerManualVisible
                                                                  ? FlightControllerManualScreen(
                                                                      onBack:
                                                                          () {
                                                                        setState(
                                                                            () {
                                                                          _isFlightControllerManualVisible =
                                                                              false;
                                                                        });
                                                                      },
                                                                    )
                                                                  : _isMoreDataVisible
                                                                              ? MoreDataScreen(
                                                                                  onBack: () {
                                                                                    setState(() {
                                                                                      _isMoreDataVisible = false;
                                                                                    });
                                                                                  },
                                                                                  onLocate: (latitude, longitude) {
                                                                                    final targetLocation = LatLng(latitude, longitude);
                                                                                    _safeMoveMainMap(
                                                                                      targetLocation,
                                                                                      18.0,
                                                                                      reason: 'more_data_locate',
                                                                                    );
                                                                                  },
                                                                                )
                                                                              : _isFlightRecordVisible
                                                                                  ? FlightRecordScreen(
                                                                                      onBack: () {
                                                                                        setState(() {
                                                                                          _isFlightRecordVisible = false;
                                                                                        });
                                                                                      },
                                                                                    )
                                                                                  : _isSettingsPanelVisible
                                                                                      ? SettingsPanel(
                                                                                          title: AppLocalizations.of(context)!.systemSettings, // show "System Settings" when opened from main menu
                                                                                          onBack: () {
                                                                                            setState(() {
                                                                                              _isSettingsPanelVisible = false;
                                                                                              // 不更新 _lastShownWasSettingsPanel，保持上次通过设置按钮显示的状态
                                                                                            });
                                                                                          },
                                                                                          onConnectionSettings: () {
                                                                                            setState(() {
                                                                                              _isConnectionSettingsVisible = true;
                                                                                            });
                                                                                          },
                                                                                          onMapSettings: () {
                                                                                            setState(() {
                                                                                              _isMapSettingsVisible = true;
                                                                                            });
                                                                                          },
                                                                                          onTelemetrySettings: () {
                                                                                            setState(() {
                                                                                              _isTelemetrySettingsVisible = true;
                                                                                            });
                                                                                          },
                                                                                          onInterfaceSettings: () {
                                                                                            unawaited(_persistMainLayoutGeometry());
                                                                                            setState(() {
                                                                                              _isInterfaceSettingsVisible = true;
                                                                                            });
                                                                                          },
                                                                                          onVirtualJoystickSettings: () {
                                                                                            setState(() {
                                                                                              _isVirtualJoystickSettingsVisible = true;
                                                                                              _isPhysicalJoystickSettingsVisible = false;
                                                                                            });
                                                                                          },
                                                                                          onPhysicalJoystickSettings: _openPhysicalJoystickSettings,
                                                                                          onElrsTransmitterSettings: _openElrsTransmitterSettings,
                                                                                          onVoiceSettings: () {
                                                                                            setState(() {
                                                                                              _isVoiceSettingsVisible = true;
                                                                                            });
                                                                                          },
                                                                                          onVoiceControl: () {
                                                                                            setState(() {
                                                                                              _isVoiceControlVisible = true;
                                                                                            });
                                                                                          },
                                                                                          onLanguageSettings: () {
                                                                                            setState(() {
                                                                                              _isLanguageSettingsVisible = true;
                                                                                            });
                                                                                          },
                                                                                          onAISettings: () {
                                                                                            setState(() {
                                                                                              _isAISettingsVisible = true;
                                                                                            });
                                                                                          },
                                                                                          onAbout: () {
                                                                                            setState(() {
                                                                                              _isAboutVisible = true;
                                                                                              _isRemoteIdVisible = false;
                                                                                              _isUomRegistrationVisible = false;
                                                                                            });
                                                                                          },
                                                                                          onLoginOrAccount: () {
                                                                                            setState(() {
                                                                                              _isSettingsPanelVisible = false;
                                                                                            });
                                                                                            Navigator.of(context).push<void>(
                                                                                              MaterialPageRoute(
                                                                                                builder: (context) => const AccountProfileScreen(),
                                                                                              ),
                                                                                            );
                                                                                          },
                                                                                          connectionStatus: provider.isConnected ? AppLocalizations.of(context)!.connected : AppLocalizations.of(context)!.notConnected,
                                                                                          mapSource: _getMapSourceName(_currentMapSource, context),
                                                                                        )
                                                                                      : MainMenuPanel(
                                                                                          onConnectionSettings: () {
                                                                                            setState(() {
                                                                                              _isRightPanelVisible = true;
                                                                                              _isConnectionSettingsVisible = true;
                                                                                              _isRemoteAssistVisible = false;
                                                                                              _isSettingsPanelVisible = false;
                                                                                              _isMapSettingsVisible = false;
                                                                                              _isTelemetrySettingsVisible = false;
                                                                                              _isInterfaceSettingsVisible = false;
                                                                                              _isVirtualJoystickSettingsVisible = false;
                                                                                              _isElrsTransmitterSettingsVisible = false;
                                                                                              _isVoiceSettingsVisible = false;
                                                                                              _isVoiceControlVisible = false;
                                                                                              _isAboutVisible = false;
                                                                                              _isFlightControllerManualVisible = false;
                                                                                              _isFlightRecordVisible = false;
                                                                                              _isMoreDataVisible = false;
                                                                                              _isFlightControlSettingsVisible = false;
                                                                                              _isMissionPlanningVisible = false;
                                                                                              _isVideoSettingsVisible = false;
                                                                                              _isFirmwareUpdateVisible = false;
                                                                                              _isRemoteIdVisible = false;
                                                                                              _isUomRegistrationVisible = false;
                                                                                              _isDtu4gSettingsVisible = false;
                                                                                            });
                                                                                          },
                                                                                          onRemoteAssist: () {
                                                                                            setState(() {
                                                                                              _isRightPanelVisible = true;
                                                                                              _isRemoteAssistVisible = true;
                                                                                              _isConnectionSettingsVisible = false;
                                                                                              _isSettingsPanelVisible = false;
                                                                                              _isDtu4gSettingsVisible = false;
                                                                                            });
                                                                                          },
                                                                                          onDtu4gSettings: _openDtu4gSettings,
                                                                                          onSystemSettings: () {
                                                                                            setState(() {
                                                                                              _isSettingsPanelVisible = true;
                                                                                              _lastShownWasSettingsPanel = true; // 记住显示的是设置面板
                                                                                              _isDtu4gSettingsVisible = false;
                                                                                              _isMissionPlanningVisible = false;
                                                                                              _isFlightControlSettingsVisible = false;
                                                                                              _isRemoteIdVisible = false;
                                                                                              _isUomRegistrationVisible = false;
                                                                                            });
                                                                                            _collapseMissionPlanningPanelOnExternalScreen();
                                                                                          },
                                                                                          onMissionPlanning: () {
                                                                                            setState(() {
                                                                                              // 关闭其他界面
                                                                                              _isSettingsPanelVisible = false;
                                                                                              _isConnectionSettingsVisible = false;
                                                                                              _isMapSettingsVisible = false;
                                                                                              _isTelemetrySettingsVisible = false;
                                                                                              _isInterfaceSettingsVisible = false;
                                                                                              _isVirtualJoystickSettingsVisible = false;
                                                                                              _isElrsTransmitterSettingsVisible = false;
                                                                                              _isVoiceSettingsVisible = false;
                                                                                              _isVoiceControlVisible = false;
                                                                                              _isAboutVisible = false;
                                                                                              _isFlightControllerManualVisible = false;
                                                                                              _isFlightRecordVisible = false;
                                                                                              _isMoreDataVisible = false;
                                                                                              _isRemoteIdVisible = false;
                                                                                              _isUomRegistrationVisible = false;
                                                                                            });
                                                                                            _enterMissionPlanning();
                                                                                          },
                                                                                          onRemoteId: () {
                                                                                            setState(() {
                                                                                              _isRightPanelVisible = true;
                                                                                              _isRemoteIdVisible = true;
                                                                                              _isUomRegistrationVisible = false;
                                                                                              _isSettingsPanelVisible = false;
                                                                                              _isConnectionSettingsVisible = false;
                                                                                              _isMapSettingsVisible = false;
                                                                                              _isTelemetrySettingsVisible = false;
                                                                                              _isInterfaceSettingsVisible = false;
                                                                                              _isVirtualJoystickSettingsVisible = false;
                                                                                              _isElrsTransmitterSettingsVisible = false;
                                                                                              _isVoiceSettingsVisible = false;
                                                                                              _isVoiceControlVisible = false;
                                                                                              _isAboutVisible = false;
                                                                                              _isFlightControllerManualVisible = false;
                                                                                              _isFlightRecordVisible = false;
                                                                                              _isMoreDataVisible = false;
                                                                                              _isFlightControlSettingsVisible = false;
                                                                                              _isMissionPlanningVisible = false;
                                                                                              _isVideoSettingsVisible = false;
                                                                                              _isFirmwareUpdateVisible = false;
                                                                                            });
                                                                                            _collapseMissionPlanningPanelOnExternalScreen();
                                                                                          },
                                                                                          onRidNearbyScan: () {
                                                                                            Navigator.of(context).push(
                                                                                              MaterialPageRoute<void>(
                                                                                                builder: (ctx) => const RidScannerScreen(),
                                                                                              ),
                                                                                            );
                                                                                          },
                                                                                          onUomRegistration: () {
                                                                                            setState(() {
                                                                                              _isRightPanelVisible = true;
                                                                                              _isUomRegistrationVisible = true;
                                                                                              _isSettingsPanelVisible = false;
                                                                                              _isConnectionSettingsVisible = false;
                                                                                              _isMapSettingsVisible = false;
                                                                                              _isTelemetrySettingsVisible = false;
                                                                                              _isInterfaceSettingsVisible = false;
                                                                                              _isVirtualJoystickSettingsVisible = false;
                                                                                              _isElrsTransmitterSettingsVisible = false;
                                                                                              _isVoiceSettingsVisible = false;
                                                                                              _isVoiceControlVisible = false;
                                                                                              _isAboutVisible = false;
                                                                                              _isFlightControllerManualVisible = false;
                                                                                              _isFlightRecordVisible = false;
                                                                                              _isMoreDataVisible = false;
                                                                                              _isFlightControlSettingsVisible = false;
                                                                                              _isMissionPlanningVisible = false;
                                                                                              _isVideoSettingsVisible = false;
                                                                                              _isFirmwareUpdateVisible = false;
                                                                                              _isRemoteIdVisible = false;
                                                                                            });
                                                                                            _collapseMissionPlanningPanelOnExternalScreen();
                                                                                          },
                                                                                          onFlightControl: () {
                                                                                            setState(() {
                                                                                              _isRightPanelVisible = true;
                                                                                              _isFlightControlSettingsVisible = true;
                                                                                              _isMissionPlanningVisible = false;
                                                                                              // 重置其他界面状态
                                                                                              _isSettingsPanelVisible = false;
                                                                                              _isConnectionSettingsVisible = false;
                                                                                              _isMapSettingsVisible = false;
                                                                                              _isTelemetrySettingsVisible = false;
                                                                                              _isInterfaceSettingsVisible = false;
                                                                                              _isVirtualJoystickSettingsVisible = false;
                                                                                              _isElrsTransmitterSettingsVisible = false;
                                                                                              _isVoiceSettingsVisible = false;
                                                                                              _isVoiceControlVisible = false;
                                                                                              _isAboutVisible = false;
                                                                                              _isFlightControllerManualVisible = false;
                                                                                              _isFlightRecordVisible = false;
                                                                                              _isMoreDataVisible = false;
                                                                                              _isRemoteIdVisible = false;
                                                                                              _isUomRegistrationVisible = false;
                                                                                            });
                                                                                            _collapseMissionPlanningPanelOnExternalScreen();
                                                                                          },
                                                                                          onFlightControllerManual: () {
                                                                                            setState(() {
                                                                                              _isFlightControllerManualVisible = true;
                                                                                              _isRemoteIdVisible = false;
                                                                                              _isUomRegistrationVisible = false;
                                                                                            });
                                                                                          },
                                                                                          onFlightData: () {
                                                                                            print('=== 点击飞行数据按钮 ===');
                                                                                            print('当前状态: _isRightPanelVisible=$_isRightPanelVisible, _isFlightRecordVisible=$_isFlightRecordVisible');
                                                                                            setState(() {
                                                                                              _isRightPanelVisible = true; // 确保右侧面板可见
                                                                                              _isFlightRecordVisible = true;
                                                                                              // 重置其他界面状态
                                                                                              _isSettingsPanelVisible = false;
                                                                                              _isConnectionSettingsVisible = false;
                                                                                              _isMapSettingsVisible = false;
                                                                                              _isTelemetrySettingsVisible = false;
                                                                                              _isInterfaceSettingsVisible = false;
                                                                                              _isVirtualJoystickSettingsVisible = false;
                                                                                              _isElrsTransmitterSettingsVisible = false;
                                                                                              _isVoiceSettingsVisible = false;
                                                                                              _isVoiceControlVisible = false;
                                                                                              _isAboutVisible = false;
                                                                                              _isFlightControllerManualVisible = false;
                                                                                              _isRemoteIdVisible = false;
                                                                                              _isUomRegistrationVisible = false;
                                                                                            });
                                                                                            print('更新后状态: _isRightPanelVisible=$_isRightPanelVisible, _isFlightRecordVisible=$_isFlightRecordVisible');
                                                                                          },
                                                                                          onMoreData: () {
                                                                                            print('=== 点击更多数据按钮（主菜单）===');
                                                                                            setState(() {
                                                                                              _isRightPanelVisible = true;
                                                                                              _isMoreDataVisible = true;
                                                                                              _isAnalyzeToolsVisible = false;
                                                                                              // 重置其他界面状态
                                                                                              _isSettingsPanelVisible = false;
                                                                                              _isConnectionSettingsVisible = false;
                                                                                              _isMapSettingsVisible = false;
                                                                                              _isTelemetrySettingsVisible = false;
                                                                                              _isInterfaceSettingsVisible = false;
                                                                                              _isVirtualJoystickSettingsVisible = false;
                                                                                              _isElrsTransmitterSettingsVisible = false;
                                                                                              _isVoiceSettingsVisible = false;
                                                                                              _isVoiceControlVisible = false;
                                                                                              _isAISettingsVisible = false;
                                                                                              _isDtu4gSettingsVisible = false;
                                                                                              _isAboutVisible = false;
                                                                                              _isFlightControllerManualVisible = false;
                                                                                              _isFlightRecordVisible = false;
                                                                                              _isRemoteIdVisible = false;
                                                                                              _isUomRegistrationVisible = false;
                                                                                            });
                                                                                            print('更新后状态: _isRightPanelVisible=$_isRightPanelVisible, _isMoreDataVisible=$_isMoreDataVisible');
                                                                                          },
                                                                                          onAnalyzeTools: () {
                                                                                            setState(() {
                                                                                              _isRightPanelVisible = false;
                                                                                              _isAnalyzeToolsVisible = true;
                                                                                              _isMoreDataVisible = false;
                                                                                              _isSettingsPanelVisible = false;
                                                                                              _isConnectionSettingsVisible = false;
                                                                                              _isMapSettingsVisible = false;
                                                                                              _isTelemetrySettingsVisible = false;
                                                                                              _isInterfaceSettingsVisible = false;
                                                                                              _isVirtualJoystickSettingsVisible = false;
                                                                                              _isElrsTransmitterSettingsVisible = false;
                                                                                              _isVoiceSettingsVisible = false;
                                                                                              _isVoiceControlVisible = false;
                                                                                              _isAISettingsVisible = false;
                                                                                              _isDtu4gSettingsVisible = false;
                                                                                              _isAboutVisible = false;
                                                                                              _isFlightControllerManualVisible = false;
                                                                                              _isFlightRecordVisible = false;
                                                                                              _isRemoteIdVisible = false;
                                                                                              _isUomRegistrationVisible = false;
                                                                                            });
                                                                                          },
                                                                                          onVideoSettings: () {
                                                                                            setState(() {
                                                                                              _isRightPanelVisible = true;
                                                                                              _isVideoSettingsVisible = true;
                                                                                              // 重置其他界面状态
                                                                                              _isSettingsPanelVisible = false;
                                                                                              _isConnectionSettingsVisible = false;
                                                                                              _isMapSettingsVisible = false;
                                                                                              _isTelemetrySettingsVisible = false;
                                                                                              _isInterfaceSettingsVisible = false;
                                                                                              _isVirtualJoystickSettingsVisible = false;
                                                                                              _isElrsTransmitterSettingsVisible = false;
                                                                                              _isVoiceSettingsVisible = false;
                                                                                              _isVoiceControlVisible = false;
                                                                                              _isAboutVisible = false;
                                                                                              _isFlightControllerManualVisible = false;
                                                                                              _isFlightRecordVisible = false;
                                                                                              _isMoreDataVisible = false;
                                                                                              _isFlightControlSettingsVisible = false;
                                                                                              _isMissionPlanningVisible = false;
                                                                                              _isFirmwareUpdateVisible = false;
                                                                                              _isRemoteIdVisible = false;
                                                                                              _isUomRegistrationVisible = false;
                                                                                            });
                                                                                          },
                                                                                          onFirmwareUpdate: () {
                                                                                            setState(() {
                                                                                              _isRightPanelVisible = true;
                                                                                              _isFirmwareUpdateVisible = true;
                                                                                              // 重置其他界面状态
                                                                                              _isSettingsPanelVisible = false;
                                                                                              _isConnectionSettingsVisible = false;
                                                                                              _isMapSettingsVisible = false;
                                                                                              _isTelemetrySettingsVisible = false;
                                                                                              _isInterfaceSettingsVisible = false;
                                                                                              _isVirtualJoystickSettingsVisible = false;
                                                                                              _isElrsTransmitterSettingsVisible = false;
                                                                                              _isVoiceSettingsVisible = false;
                                                                                              _isVoiceControlVisible = false;
                                                                                              _isAboutVisible = false;
                                                                                              _isFlightControllerManualVisible = false;
                                                                                              _isFlightRecordVisible = false;
                                                                                              _isMoreDataVisible = false;
                                                                                              _isFlightControlSettingsVisible = false;
                                                                                              _isMissionPlanningVisible = false;
                                                                                              _isVideoSettingsVisible = false;
                                                                                              _isRemoteIdVisible = false;
                                                                                              _isUomRegistrationVisible = false;
                                                                                            });
                                                                                          },
                                                                                          onRtkNtripInject: RtkPlatformBinding.instance.showInSystemSettings ? _openRtkNtripSettings : null,
                                                                                          connectionStatus: provider.isConnected ? AppLocalizations.of(context)!.connected : AppLocalizations.of(context)!.notConnected,
                                                                                        ),
    );
  }

  bool _lockStatusDialogOpen = false;

  /// 锁定/解锁滑动条弹窗位置（尽量对齐顶栏与锁定按钮；失败时用安全区估算）。
  EdgeInsets _lockStatusDialogInsetPadding(BuildContext context) {
    const double dialogWidth = 320;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    double dialogLeft = screenWidth - dialogWidth - 8;
    double dialogTop = media.padding.top + 44;

    final RenderBox? topStatusBarBox =
        _topStatusBarKey.currentContext?.findRenderObject() as RenderBox?;
    if (topStatusBarBox != null &&
        topStatusBarBox.hasSize &&
        topStatusBarBox.attached) {
      try {
        final topLeft = topStatusBarBox.localToGlobal(Offset.zero);
        dialogTop = topLeft.dy + topStatusBarBox.size.height;
      } catch (e) {
        debugPrint('⚠️ [锁定状态对话框] 获取顶部状态栏位置失败: $e');
      }
    }

    final RenderBox? buttonBox =
        _lockButtonKey.currentContext?.findRenderObject() as RenderBox?;
    if (buttonBox != null && buttonBox.hasSize && buttonBox.attached) {
      try {
        final buttonPosition = buttonBox.localToGlobal(Offset.zero);
        final buttonCenterX = buttonPosition.dx + buttonBox.size.width / 2;
        dialogLeft = buttonCenterX - dialogWidth / 2;
        if (dialogLeft < 8) dialogLeft = 8;
        if (dialogLeft + dialogWidth > screenWidth - 8) {
          dialogLeft = screenWidth - dialogWidth - 8;
        }
      } catch (e) {
        debugPrint('⚠️ [锁定状态对话框] 获取按钮位置失败: $e');
      }
    }

    return EdgeInsets.only(top: dialogTop, left: dialogLeft);
  }

  void _showLockStatusDialog(BuildContext context, bool isArmed) {
    if (!mounted || _lockStatusDialogOpen) return;

    final forceArmSupported = FirmwarePluginRegistry.current
        .supports(FirmwareCapability.forceArmMagicNumber);
    final screenContext = context;
    final insetPadding = _lockStatusDialogInsetPadding(context);

    _lockStatusDialogOpen = true;
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'lock-status',
      barrierColor: Colors.transparent,
      transitionDuration: Duration.zero,
      transitionBuilder: (_, __, ___, child) => child,
      pageBuilder: (dialogContext, _, __) {
        return LockStatusDialogScaffold(
          insetPadding: insetPadding,
          onDismiss: () => Navigator.pop(dialogContext),
          dialog: LockStatusDialog(
            isArmed: isArmed,
            onClose: () => Navigator.pop(dialogContext),
            onArm: () async {
              // 滑到最右即发普通解锁，不关闭弹窗（保持 5s 可发强制解锁）
              final connectionService = ConnectionService();
              if (!connectionService.isConnected) {
                CustomAlert.showWarning(dialogContext,
                    AppLocalizations.of(dialogContext)!
                        .communicationNotConnected,
                    duration: const Duration(seconds: 2));
                return;
              }
              final telemetryProvider =
                  Provider.of<TelemetryProvider>(dialogContext, listen: false);
              final fcT =
                  telemetryProvider.resolveMavlinkAutopilotCommandTarget();
              final targetSystem = fcT.$1;
              final targetComponent = fcT.$2;
              final success = await MavlinkCommandBuilder.sendArmCommand(
                connectionService,
                targetSystem,
                targetComponent,
                onCommandSent: () => telemetryProvider.markCommandSent(400),
              );
              if (!dialogContext.mounted) return;
              final loc = AppLocalizations.of(dialogContext)!;
              if (success) {
                CustomAlert.showInfo(dialogContext, loc.unlockCommandSent,
                    duration: const Duration(seconds: 3));
              } else {
                CustomAlert.showError(dialogContext, loc.unlockCommandFailed,
                    duration: const Duration(seconds: 3));
              }
            },
                onDisarm: () async {
              // 滑到最左即发普通上锁，不关闭弹窗（保持 5s 可发强制上锁）
              final connectionService = ConnectionService();
              if (!connectionService.isConnected) {
                CustomAlert.showWarning(dialogContext,
                    AppLocalizations.of(dialogContext)!
                        .communicationNotConnected,
                    duration: const Duration(seconds: 2));
                return;
              }
              final telemetryProvider =
                  Provider.of<TelemetryProvider>(dialogContext, listen: false);
              final fcT =
                  telemetryProvider.resolveMavlinkAutopilotCommandTarget();
              final targetSystem = fcT.$1;
              final targetComponent = fcT.$2;
              final success = await MavlinkCommandBuilder.sendDisarmCommand(
                connectionService,
                targetSystem,
                targetComponent,
                onCommandSent: () => telemetryProvider.markCommandSent(400),
              );
              if (!dialogContext.mounted) return;
              final loc = AppLocalizations.of(dialogContext)!;
              if (success) {
                CustomAlert.showInfo(dialogContext, loc.lockCommandSent,
                    duration: const Duration(seconds: 3));
              } else {
                CustomAlert.showError(dialogContext, loc.lockCommandFailed,
                    duration: const Duration(seconds: 3));
              }
            },
                onForceDisarm: forceArmSupported
                ? () async {
                    Navigator.pop(dialogContext);
                    final connectionService = ConnectionService();
                    if (!connectionService.isConnected) {
                      CustomAlert.showWarning(
                          dialogContext,
                          AppLocalizations.of(dialogContext)!
                              .communicationNotConnected,
                          duration: const Duration(seconds: 2));
                      return;
                    }
                    final telemetryProvider = Provider.of<TelemetryProvider>(
                        dialogContext,
                        listen: false);
                    final fcT = telemetryProvider
                        .resolveMavlinkAutopilotCommandTarget();
                    final targetSystem = fcT.$1;
                    final targetComponent = fcT.$2;
                    final success =
                        await MavlinkCommandBuilder.sendForceDisarmCommand(
                      connectionService,
                      targetSystem,
                      targetComponent,
                      onCommandSent: () =>
                          telemetryProvider.markCommandSent(400),
                    );
                    if (!screenContext.mounted) return;
                    final loc = AppLocalizations.of(dialogContext)!;
                    if (success) {
                      CustomAlert.showInfo(
                          screenContext, loc.forceLockCommandSent,
                          duration: const Duration(seconds: 3));
                    } else {
                      CustomAlert.showError(
                          screenContext, loc.lockCommandFailed,
                          duration: const Duration(seconds: 3));
                    }
                  }
                : null,
                onForceArm: forceArmSupported
                ? () async {
                    Navigator.pop(dialogContext);
                    final connectionService = ConnectionService();
                    if (!connectionService.isConnected) {
                      CustomAlert.showWarning(
                          dialogContext,
                          AppLocalizations.of(dialogContext)!
                              .communicationNotConnected,
                          duration: const Duration(seconds: 2));
                      return;
                    }
                    final telemetryProvider = Provider.of<TelemetryProvider>(
                        dialogContext,
                        listen: false);
                    final fcT = telemetryProvider
                        .resolveMavlinkAutopilotCommandTarget();
                    final targetSystem = fcT.$1;
                    final targetComponent = fcT.$2;
                    final success =
                        await MavlinkCommandBuilder.sendForceArmCommand(
                      connectionService,
                      targetSystem,
                      targetComponent,
                      onCommandSent: () =>
                          telemetryProvider.markCommandSent(400),
                    );
                    if (!screenContext.mounted) return;
                    final loc = AppLocalizations.of(dialogContext)!;
                    if (success) {
                      CustomAlert.showInfo(
                          screenContext, loc.forceUnlockCommandSent,
                          duration: const Duration(seconds: 3));
                    } else {
                      CustomAlert.showError(
                          screenContext, loc.unlockCommandFailed,
                          duration: const Duration(seconds: 3));
                    }
                  }
                : null,
          ),
        );
      },
    ).whenComplete(() {
      _lockStatusDialogOpen = false;
    });
  }

  /// 处理地图长按事件
  /// 如果已连接且是MAVLink协议，弹出移动菜单
  void _handleMapLongPress(BuildContext context, LatLng point) {
    // 正在拖动航点/HOME 时跳过；任务规划侧栏展开仍可用长按发起引导飞行
    if (_missionMapGesturesLocked) return;

    final connectionService = ConnectionService();

    // 检查连接状态
    if (!connectionService.isConnected) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showInfo(context, localizations.notConnectedCannotMove,
          duration: const Duration(seconds: 2));
      return;
    }

    // 检查协议类型（必须是MAVLink）
    if (connectionService.detectedProtocol != ProtocolType.mavlink &&
        connectionService.detectedProtocol != ProtocolType.mavlink2) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showInfo(context, localizations.protocolNotSupportedMove,
          duration: const Duration(seconds: 2));
      return;
    }

    // 保存屏幕 context，供异步回调使用（避免 Navigator.pop 后 context 失效）
    final screenContext = context;

    // 标记点仅在用户确认「移动到此处」后显示；打开菜单时清除旧标记
    _setGuidedMapPickMarker(null);

    // 弹出引导模式选项菜单（参考QGC实现）
    showDialog(
      context: context,
      barrierColor: Colors.transparent,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        child: Builder(
          builder: (context) {
            final glass = FrostedGlassTheme.of(context);
            return FrostedGlassContainer(
              borderRadius: BorderRadius.circular(20),
              backgroundColor: glass.panelBackground,
              child: Container(
                constraints:
                    const BoxConstraints(maxWidth: 300, maxHeight: 500),
                padding: const EdgeInsets.all(16),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 标题
                      Builder(
                        builder: (context) {
                          final localizations = AppLocalizations.of(context)!;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                localizations.guidedModeOptions,
                                style: TextStyle(
                                  color: glass.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 12),
                              // 位置信息
                              Text(
                                localizations.position(
                                    point.latitude.toStringAsFixed(6),
                                    point.longitude.toStringAsFixed(6)),
                                style: TextStyle(
                                    color: glass.textSecondary, fontSize: 14),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                localizations.selectAction,
                                style: TextStyle(
                                  color: glass.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      // 2行3列网格布局
                      SizedBox(
                        width:
                            264, // 3列 * 80px + 2个间距 * 8px + 左右padding 8*2 = 240 + 16 = 256，稍微增加一点
                        child: Builder(
                          builder: (context) {
                            final localizations = AppLocalizations.of(context)!;
                            final telemetryProvider =
                                Provider.of<TelemetryProvider>(context,
                                    listen: false);
                            final showPauseAndOrbit =
                                _guidedMenuShowsPauseAndOrbit(
                                    telemetryProvider);
                            final actions = <Widget>[
                              _buildActionButton(
                                icon: Icons.navigation,
                                label: localizations.moveToHere,
                                onTap: () async {
                                  Navigator.pop(dialogContext);
                                  await _moveToPositionWithHeight(
                                      screenContext, point);
                                },
                              ),
                              _buildActionButton(
                                icon: Icons.home,
                                label: '${localizations.returnToLaunch} (RTL)',
                                onTap: () async {
                                  Navigator.pop(dialogContext);
                                  await _executeRTL(screenContext);
                                },
                              ),
                              _buildActionButton(
                                icon: Icons.vertical_align_bottom,
                                label: localizations.land,
                                onTap: () async {
                                  Navigator.pop(dialogContext);
                                  await _executeLand(screenContext);
                                },
                              ),
                              _buildActionButton(
                                icon: Icons.flight_takeoff,
                                label: localizations.takeoff,
                                onTap: () async {
                                  Navigator.pop(dialogContext);
                                  await _executeTakeoff(screenContext);
                                },
                              ),
                              if (showPauseAndOrbit) ...[
                                _buildActionButton(
                                  icon: Icons.pause_circle_outline,
                                  label: localizations.pauseResume,
                                  onTap: () async {
                                    Navigator.pop(dialogContext);
                                    await _executePause(screenContext);
                                  },
                                ),
                                _buildActionButton(
                                  icon: Icons.rotate_right,
                                  label: localizations.orbitFlight,
                                  onTap: () async {
                                    Navigator.pop(dialogContext);
                                    await _executeOrbit(screenContext, point);
                                  },
                                ),
                              ],
                            ];
                            return GridView.count(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              crossAxisCount: 3,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                              childAspectRatio: 1.0,
                              children: actions,
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                      // 取消按钮
                      Align(
                        alignment: Alignment.centerRight,
                        child: Builder(
                          builder: (context) {
                            final localizations = AppLocalizations.of(context)!;
                            return TextButton(
                              onPressed: () => Navigator.pop(dialogContext),
                              child: Text(
                                localizations.cancel,
                                style: const TextStyle(color: Colors.grey),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// 构建操作按钮（类似飞行模式选择界面的样式）
  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final glass = FrostedGlassTheme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.transparent, // 透明背景
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: glass.panelBorder,
            width: 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 24,
              color: glass.iconColor,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: glass.textPrimary,
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.normal,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  /// 移动飞机到指定位置（带高度设置和距离限制）
  /// 1. 检查距离限制（5km以内）
  /// 2. 弹出高度输入对话框
  /// 3. 设置GUIDED模式
  /// 4. 发送SET_POSITION_TARGET_GLOBAL_INT指令
  Future<void> _moveToPositionWithHeight(
      BuildContext context, LatLng targetPosition) async {
    final telemetryProvider =
        Provider.of<TelemetryProvider>(context, listen: false);
    final telemetry = telemetryProvider.telemetryData;

    // 检查是否已锁定（在确认移动时检查）
    final localizations = AppLocalizations.of(context)!;
    if (!telemetry.isArmed) {
      CustomAlert.showInfo(context, localizations.aircraftNotArmed,
          duration: const Duration(seconds: 2));
      return;
    }

    // 检查飞机当前位置是否有效
    if (telemetry.latitude == 0 || telemetry.longitude == 0) {
      CustomAlert.showError(context, localizations.cannotGetAircraftPosition,
          duration: const Duration(seconds: 2));
      return;
    }

    // 地图点击为显示坐标系；距离在地图坐标系下计算，发送飞控前转为 WGS84
    final targetDisplay = targetPosition;
    final currentDisplay = _smartConvertWgs84ForMap(
      telemetry.latitude,
      telemetry.longitude,
    );
    final distance = _calculateDistance(currentDisplay, targetDisplay);
    final targetWgs84 = _mapDisplayLatLngToWgs84(targetDisplay);

    debugPrint(
      '📍 [MOVE_TO] 地图源=$_currentMapSource 点击(显示)=${targetDisplay.latitude.toStringAsFixed(6)},${targetDisplay.longitude.toStringAsFixed(6)} '
      '→ WGS84=${targetWgs84.latitude.toStringAsFixed(6)},${targetWgs84.longitude.toStringAsFixed(6)} '
      '飞机(WGS84)=${telemetry.latitude.toStringAsFixed(6)},${telemetry.longitude.toStringAsFixed(6)} '
      '距离=${distance.toStringAsFixed(1)}m',
    );

    // 检查距离限制（5km = 5000米）
    if (distance > 5000.0) {
      CustomAlert.showError(
        context,
        localizations.targetTooFar((distance / 1000.0).toStringAsFixed(2)),
        duration: const Duration(seconds: 4),
      );
      return;
    }

    // GUIDED 高度（对标 MP AltInputBox）
    if (!_storageService.isInitialized) {
      await _storageService.init();
    }
    final savedGuidedAlt = _storageService.getGuidedAltM();
    final savedFrame =
        GuidedAltFrameX.fromIndex(_storageService.getGuidedAltFrameIndex());
    double initialAlt = telemetry.relativeAltitudeM;
    if (initialAlt <= 0) initialAlt = telemetry.altitudeM;
    if (savedGuidedAlt > 0) initialAlt = savedGuidedAlt;
    if (initialAlt <= 0) {
      final vt = VehicleTypeDetector.detectVehicleType(
        telemetryProvider.parameters,
        telemetry.mavType,
        firmwareVersion: telemetry.firmwareVersion,
        firmwareName: telemetry.firmwareName,
        autopilotType: telemetry.autopilotType,
      );
      initialAlt =
          (vt == VehicleType.plane || vt == VehicleType.vtol) ? 100.0 : 10.0;
    }

    final guidedResult = await showDialog<GuidedAltInputResult>(
      context: context,
      builder: (dialogContext) => GuidedAltInputDialog(
        initialAltitudeM: initialAlt,
        initialFrame: savedFrame,
        showCopterHint: guidedInputShowsCopterHint(dialogContext),
      ),
    );

    if (guidedResult == null) return;
    if (guidedResult.altitudeM <= 0) {
      if (!context.mounted) return;
      CustomAlert.showError(context, localizations.altitudeMustBePositive,
          duration: const Duration(seconds: 2));
      return;
    }

    unawaited(_storageService.saveGuidedAltM(guidedResult.altitudeM));
    unawaited(
        _storageService.saveGuidedAltFrameIndex(guidedResult.frame.index));

    // 用户已确认目标点后显示地图标记
    _setGuidedMapPickMarker(targetDisplay);

    // 执行移动（WGS84）
    if (!context.mounted) return;
    await _moveToPosition(
      context,
      targetWgs84,
      guidedResult.altitudeM,
      altFrame: guidedResult.frame,
    );
  }

  /// 移动飞机到指定位置（[targetPosition] 为 WGS84）
  Future<void> _moveToPosition(
    BuildContext context,
    LatLng targetPosition,
    double targetAltitude, {
    GuidedAltFrame altFrame = GuidedAltFrame.relative,
  }) async {
    final screenContext = context;
    final localizations = AppLocalizations.of(screenContext)!;
    final connectionService = ConnectionService();
    final telemetryProvider =
        Provider.of<TelemetryProvider>(screenContext, listen: false);
    final telemetry = telemetryProvider.telemetryData;

    try {
      debugPrint(
          '📤 [MOVE_TO] 经 GuidedMoveService: 纬度=${targetPosition.latitude}, 经度=${targetPosition.longitude}, 高度=$targetAltitude');
      final moveSuccess = await GuidedMoveService.setGuidedAndFlyTo(
        connectionService,
        telemetryProvider,
        targetPosition.latitude,
        targetPosition.longitude,
        targetAltitude,
        altFrame: altFrame,
        maxDistanceM: 5000,
        onModeCommandSent: () {
          final ap = telemetryProvider.telemetryData.autopilotType;
          telemetryProvider.markCommandSent(
              ap == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4 ? 11 : 176);
        },
      );

      if (moveSuccess) {
        final currentPos = LatLng(telemetry.latitude, telemetry.longitude);
        final distance = _calculateDistance(currentPos, targetPosition);
        if (!screenContext.mounted) return;
        CustomAlert.showInfo(
          screenContext,
          localizations.moveCommandSent(
            targetPosition.latitude.toStringAsFixed(6),
            targetPosition.longitude.toStringAsFixed(6),
            targetAltitude.toStringAsFixed(1),
            distance.toStringAsFixed(1),
          ),
          duration: const Duration(seconds: 3),
        );
      } else {
        if (!screenContext.mounted) return;
        CustomAlert.showError(screenContext, localizations.moveCommandFailed,
            duration: const Duration(seconds: 3));
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [MOVE_TO] 移动异常: $e');
      debugPrint('堆栈: $stackTrace');
      if (!screenContext.mounted) return;
      CustomAlert.showError(
          screenContext, localizations.moveFailed(e.toString()),
          duration: const Duration(seconds: 3));
    }
  }

  /// 执行返航（RTL）
  Future<void> _executeRTL(BuildContext context) async {
    final screenContext = context;
    final connectionService = ConnectionService();
    final telemetryProvider =
        Provider.of<TelemetryProvider>(screenContext, listen: false);
    final telemetry = telemetryProvider.telemetryData;

    // 检查是否已锁定
    final localizations = AppLocalizations.of(screenContext)!;
    if (!telemetry.isArmed) {
      CustomAlert.showInfo(screenContext, localizations.aircraftNotArmed,
          duration: const Duration(seconds: 2));
      return;
    }

    final fcT = telemetryProvider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    final rtlModeValue = FirmwarePluginRegistry.current.rtlModeValue(
      mavType: telemetry.mavType,
      firmwareName: telemetry.firmwareName,
    );

    try {
      final success = await MavlinkCommandBuilder.sendSetModeCommand(
        connectionService,
        targetSystem,
        targetComponent,
        rtlModeValue,
        autopilotType: telemetry.autopilotType,
        onCommandSent: () {
          telemetryProvider
              .markCommandSent(FirmwarePluginRegistry.isPx4 ? 11 : 176);
        },
      );

      if (success) {
        if (!screenContext.mounted) return;
        CustomAlert.showInfo(screenContext, localizations.rtlCommandSent,
            duration: const Duration(seconds: 2));
      } else {
        if (!screenContext.mounted) return;
        CustomAlert.showError(screenContext, localizations.rtlCommandFailed,
            duration: const Duration(seconds: 2));
      }
    } catch (e) {
      if (!screenContext.mounted) return;
      CustomAlert.showError(
          screenContext, localizations.rtlFailed(e.toString()),
          duration: const Duration(seconds: 3));
    }
  }

  /// 执行降落（Land）
  Future<void> _executeLand(BuildContext context) async {
    final screenContext = context;
    final connectionService = ConnectionService();
    final telemetryProvider =
        Provider.of<TelemetryProvider>(screenContext, listen: false);
    final telemetry = telemetryProvider.telemetryData;

    // 检查是否已锁定
    final localizations = AppLocalizations.of(screenContext)!;
    if (!telemetry.isArmed) {
      CustomAlert.showInfo(screenContext, localizations.aircraftNotArmed,
          duration: const Duration(seconds: 2));
      return;
    }

    final fcT = telemetryProvider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    final landModeValue = FirmwarePluginRegistry.current.landModeValue(
      mavType: telemetry.mavType,
      firmwareName: telemetry.firmwareName,
    );

    try {
      final success = await MavlinkCommandBuilder.sendSetModeCommand(
        connectionService,
        targetSystem,
        targetComponent,
        landModeValue,
        autopilotType: telemetry.autopilotType,
        onCommandSent: () {
          telemetryProvider
              .markCommandSent(FirmwarePluginRegistry.isPx4 ? 11 : 176);
        },
      );

      if (success) {
        if (!screenContext.mounted) return;
        CustomAlert.showInfo(screenContext, localizations.landCommandSent,
            duration: const Duration(seconds: 2));
      } else {
        if (!screenContext.mounted) return;
        CustomAlert.showError(screenContext, localizations.landCommandFailed,
            duration: const Duration(seconds: 2));
      }
    } catch (e) {
      if (!screenContext.mounted) return;
      CustomAlert.showError(
          screenContext, localizations.landFailed(e.toString()),
          duration: const Duration(seconds: 3));
    }
  }

  /// 执行起飞（Takeoff）
  /// 需要输入目标高度
  Future<void> _executeTakeoff(BuildContext context) async {
    final screenContext = context;
    final connectionService = ConnectionService();
    final telemetryProvider =
        Provider.of<TelemetryProvider>(screenContext, listen: false);
    final telemetry = telemetryProvider.telemetryData;

    // 检查是否已解锁
    final localizations = AppLocalizations.of(screenContext)!;
    if (!telemetryProvider.isArmedForDisplay) {
      CustomAlert.showInfo(screenContext, localizations.aircraftNotArmed,
          duration: const Duration(seconds: 2));
      return;
    }

    // 弹出输入对话框，输入目标高度
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        final altitudeController = TextEditingController(text: '50');
        final localizations = AppLocalizations.of(dialogContext)!;
        return AlertDialog(
          title: Text(localizations.takeoff),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(localizations.enterTakeoffAltitude),
              const SizedBox(height: 16),
              TextField(
                controller: altitudeController,
                keyboardType: TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: localizations.altitudeMeters,
                  hintText: localizations.altitudeExample,
                  border: const OutlineInputBorder(),
                ),
                autofocus: true,
                onSubmitted: (value) {
                  final altitude = double.tryParse(value);
                  if (altitude != null && altitude > 0) {
                    Navigator.pop(dialogContext, {'altitude': altitude});
                  } else {
                    CustomAlert.showError(
                        dialogContext, localizations.altitudeMustBePositive,
                        duration: const Duration(seconds: 2));
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(localizations.cancel),
            ),
            TextButton(
              onPressed: () {
                final altitude = double.tryParse(altitudeController.text);
                if (altitude != null && altitude > 0) {
                  Navigator.pop(dialogContext, {'altitude': altitude});
                } else {
                  CustomAlert.showError(
                      dialogContext, localizations.altitudeMustBePositive,
                      duration: const Duration(seconds: 2));
                }
              },
              child: Text(localizations.confirm),
            ),
          ],
        );
      },
    );

    if (result == null || result['altitude'] == null) {
      return;
    }

    final altitude = result['altitude'] as double;
    if (altitude <= 0) {
      if (!screenContext.mounted) return;
      CustomAlert.showError(screenContext, localizations.altitudeMustBePositive,
          duration: const Duration(seconds: 2));
      return;
    }

    final fcT = telemetryProvider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    try {
      // ArduPilot Copter/传统直升机：用户起飞通常放在 GUIDED 语境下执行。
      // QuadPlane 的 NAV_VTOL_TAKEOFF 是 AUTO mission 语义，不在这里强制切 GUIDED。
      // 普通固定翼不强制切 GUIDED；只发送专用 NAV_TAKEOFF，让飞控按当前可接受模式处理。
      final vehicleType = VehicleTypeDetector.detectVehicleType(
        telemetryProvider.parameters,
        telemetry.mavType,
        firmwareVersion: telemetry.firmwareVersion,
        firmwareName: telemetry.firmwareName,
        autopilotType: telemetry.autopilotType,
      );
      final takeoffCommand = vehicleType == VehicleType.vtol
          ? MavlinkCommandBuilder.MAV_CMD_NAV_VTOL_TAKEOFF
          : MavlinkCommandBuilder.MAV_CMD_NAV_TAKEOFF;
      if (vehicleType == VehicleType.copter ||
          vehicleType == VehicleType.helicopter) {
        final modeOk = await GuidedMoveService.ensureGuidedMode(
          connectionService,
          telemetryProvider,
          onCommandSent: () =>
              telemetryProvider.markCommandSent(176), // DO_SET_MODE
        );
        if (!modeOk) {
          if (!screenContext.mounted) return;
          CustomAlert.showError(
              screenContext, localizations.setGuidedModeFailed,
              duration: const Duration(seconds: 2));
          return;
        }
      }

      final success = await MavlinkCommandBuilder.sendTakeoffCommand(
        connectionService,
        targetSystem,
        targetComponent,
        altitude,
        commandId: takeoffCommand,
        onCommandSent: () {
          telemetryProvider.markCommandSent(takeoffCommand);
        },
      );

      if (success) {
        if (!screenContext.mounted) return;
        CustomAlert.showInfo(screenContext,
            localizations.takeoffCommandSent(altitude.toStringAsFixed(1)),
            duration: const Duration(seconds: 3));
      } else {
        if (!screenContext.mounted) return;
        CustomAlert.showError(screenContext, localizations.takeoffCommandFailed,
            duration: const Duration(seconds: 2));
      }
    } catch (e) {
      if (!screenContext.mounted) return;
      CustomAlert.showError(
          screenContext, localizations.takeoffFailed(e.toString()),
          duration: const Duration(seconds: 3));
    }
  }

  /// 执行暂停/继续（Pause）
  Future<void> _executePause(BuildContext context) async {
    final connectionService = ConnectionService();
    final telemetryProvider =
        Provider.of<TelemetryProvider>(context, listen: false);
    final telemetry = telemetryProvider.telemetryData;

    // 检查是否已锁定
    final localizations = AppLocalizations.of(context)!;
    if (!telemetry.isArmed) {
      CustomAlert.showInfo(context, localizations.aircraftNotArmed,
          duration: const Duration(seconds: 2));
      return;
    }

    // 弹出确认对话框，选择暂停或继续
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final localizations = AppLocalizations.of(dialogContext)!;
        return AlertDialog(
          title: Text(localizations.pauseResume),
          content: Text(localizations.selectAction),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, null),
              child: Text(localizations.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(localizations.pause),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(localizations.resume),
            ),
          ],
        );
      },
    );

    if (result == null) {
      return;
    }

    final fcT = telemetryProvider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    try {
      final success = await MavlinkCommandBuilder.sendPauseCommand(
        connectionService,
        targetSystem,
        targetComponent,
        result, // true=暂停, false=继续
        onCommandSent: () {
          telemetryProvider.markCommandSent(193); // MAV_CMD_DO_PAUSE_CONTINUE
        },
      );

      if (!context.mounted) return;
      final localizations = AppLocalizations.of(context)!;
      final actionText = result ? localizations.pause : localizations.resume;
      if (success) {
        CustomAlert.showInfo(
            context, localizations.pauseCommandSent(actionText),
            duration: const Duration(seconds: 2));
      } else {
        CustomAlert.showError(
            context, localizations.pauseCommandFailed(actionText),
            duration: const Duration(seconds: 2));
      }
    } catch (e) {
      if (!context.mounted) return;
      final localizations = AppLocalizations.of(context)!;
      final actionText = result ? localizations.pause : localizations.resume;
      CustomAlert.showError(
          context, localizations.pauseFailed(actionText, e.toString()),
          duration: const Duration(seconds: 3));
    }
  }

  /// 执行环绕飞行（Orbit）
  /// 需要输入半径
  Future<void> _executeOrbit(
      BuildContext context, LatLng centerPosition) async {
    final connectionService = ConnectionService();
    final telemetryProvider =
        Provider.of<TelemetryProvider>(context, listen: false);
    final telemetry = telemetryProvider.telemetryData;

    // 检查是否已锁定
    final localizations = AppLocalizations.of(context)!;
    if (!telemetry.isArmed) {
      CustomAlert.showInfo(context, localizations.aircraftNotArmed,
          duration: const Duration(seconds: 2));
      return;
    }

    // 弹出输入对话框，输入半径
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        final radiusController = TextEditingController(text: '50');
        final localizations = AppLocalizations.of(dialogContext)!;
        return AlertDialog(
          title: Text(localizations.orbitFlight),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(localizations.centerPosition(
                  centerPosition.latitude.toStringAsFixed(6),
                  centerPosition.longitude.toStringAsFixed(6))),
              const SizedBox(height: 16),
              Text(localizations.enterOrbitRadius),
              const SizedBox(height: 8),
              TextField(
                controller: radiusController,
                keyboardType: TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: localizations.radius,
                  hintText: localizations.radiusExample,
                  border: const OutlineInputBorder(),
                ),
                autofocus: true,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(localizations.cancel),
            ),
            TextButton(
              onPressed: () {
                final radius = double.tryParse(radiusController.text);
                if (radius != null && radius > 0) {
                  Navigator.pop(dialogContext, {'radius': radius});
                } else {
                  CustomAlert.showError(
                      dialogContext, localizations.radiusMustBePositive,
                      duration: const Duration(seconds: 2));
                }
              },
              child: Text(localizations.confirm),
            ),
          ],
        );
      },
    );

    if (result == null || result['radius'] == null) {
      return;
    }

    final radius = result['radius'] as double;
    if (radius <= 0) {
      if (!context.mounted) return;
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(context, localizations.radiusMustBePositive,
          duration: const Duration(seconds: 2));
      return;
    }

    final fcT = telemetryProvider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    // 获取当前高度（使用相对高度）
    double orbitAltitude = telemetry.relativeAltitude / 1000.0;
    if (orbitAltitude <= 0) {
      orbitAltitude = telemetry.altitude / 1000.0;
    }
    if (orbitAltitude <= 0) {
      orbitAltitude = 50.0; // 默认50米
    }

    try {
      final success = await MavlinkCommandBuilder.sendOrbitCommand(
        connectionService,
        targetSystem,
        targetComponent,
        centerPosition.latitude,
        centerPosition.longitude,
        radius,
        altitude: orbitAltitude,
        onCommandSent: () {
          telemetryProvider.markCommandSent(34); // MAV_CMD_DO_ORBIT
        },
      );

      if (success) {
        if (!context.mounted) return;
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showInfo(
          context,
          localizations.orbitCommandSent(
            centerPosition.latitude.toStringAsFixed(6),
            centerPosition.longitude.toStringAsFixed(6),
            radius.toStringAsFixed(1),
          ),
          duration: const Duration(seconds: 3),
        );
      } else {
        if (!context.mounted) return;
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(context, localizations.orbitCommandFailed,
            duration: const Duration(seconds: 2));
      }
    } catch (e) {
      if (!context.mounted) return;
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(context, localizations.orbitFailed(e.toString()),
          duration: const Duration(seconds: 3));
    }
  }

  /// 构建飞行模式选择面板（右侧面板，参考任务规划界面样式）
  Widget _buildFlightModeSelectorPanel(TelemetryProvider provider) {
    final telemetry = provider.telemetryData;
    final connectionService = ConnectionService();

    // 根据固件类型获取飞行模式列表（带参数回退，避免 Rover 误判为固定翼列表）
    final modes = FlightModeItem.getModesForAutopilot(
      telemetry.autopilotType,
      mavType: telemetry.mavType,
      firmwareName: telemetry.firmwareName,
      firmwareVersion: telemetry.firmwareVersion,
      parameters: Map<String, dynamic>.from(provider.parameters),
    );

    final currentMode = telemetry.customMode;
    final glass = FrostedGlassTheme.of(context);

    return MissionPlanningGlassPanel(
      margin: const EdgeInsets.all(4),
      borderRadius: AgcRadius.md,
      child: Column(
        children: [
          // 标题栏（与任务规划右侧栏同一套毛玻璃面板）
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                IconButton(
                  icon:
                      Icon(Icons.arrow_back, color: glass.iconColor, size: 24),
                  onPressed: () {
                    if (mounted) {
                      setState(() {
                        _isFlightModeSelectorVisible = false;
                        _isRightPanelVisible = false;
                        // 确保其他面板状态也重置
                        _isSettingsPanelVisible = false;
                        _isConnectionSettingsVisible = false;
                        _isMapSettingsVisible = false;
                        _isTelemetrySettingsVisible = false;
                        _isInterfaceSettingsVisible = false;
                        _isVirtualJoystickSettingsVisible = false;
                        _isElrsTransmitterSettingsVisible = false;
                        _isVoiceSettingsVisible = false;
                        _isVoiceControlVisible = false;
                        _isLanguageSettingsVisible = false;
                        _isAISettingsVisible = false;
                        _isDtu4gSettingsVisible = false;
                        _isVideoSettingsVisible = false;
                        _isFirmwareUpdateVisible = false;
                        _isRemoteIdVisible = false;
                        _isUomRegistrationVisible = false;
                        _isAboutVisible = false;
                        _isFlightControllerManualVisible = false;
                        _isFlightRecordVisible = false;
                        _isMoreDataVisible = false;
                        _isFlightControlSettingsVisible = false;
                        _isMissionPlanningVisible = false;
                      });
                    }
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!.selectFlightMode,
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(color: glass.dividerColor, height: 1),
          // 飞行模式列表（参考RC选择界面样式：矩形白色框线，四列显示）
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                const crossAxisCount = 4; // 四列显示
                const spacing = 8.0; // 间距
                final padding = 12.0;
                final availableWidth = constraints.maxWidth - (padding * 2);
                final itemWidth =
                    (availableWidth - (spacing * (crossAxisCount - 1))) /
                        crossAxisCount;
                final itemHeight = itemWidth * 1.2; // 高度为宽度的1.2倍

                return Padding(
                  padding: EdgeInsets.all(padding),
                  child: GridView.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: spacing,
                      mainAxisSpacing: spacing,
                      childAspectRatio: itemWidth / itemHeight,
                    ),
                    itemCount: modes.length,
                    itemBuilder: (context, index) {
                      final mode = modes[index];
                      final isSelected = mode.value == currentMode;
                      final cellGlass = FrostedGlassTheme.of(context);
                      return GestureDetector(
                        onTap: () {
                          _selectFlightMode(
                              mode.value,
                              mode.getDisplayLabel(context),
                              connectionService,
                              provider);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFF00BFFF)
                                : Colors.transparent,
                            border: Border.all(
                              color: cellGlass.panelBorder,
                              width: 1,
                            ),
                            borderRadius: BorderRadius.circular(AgcRadius.sm),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                mode.icon,
                                size: 22,
                                color: isSelected
                                    ? Colors.white
                                    : cellGlass.iconColor,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                mode.getDisplayLabel(context),
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : cellGlass.textPrimary,
                                  fontSize: 11,
                                  height: 1.2,
                                  decoration: TextDecoration.none,
                                ),
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// 选择飞行模式并发送命令
  void _selectFlightMode(int modeValue, String modeLabel,
      ConnectionService connectionService, TelemetryProvider provider) async {
    // 检查连接状态
    if (!connectionService.isConnected) {
      if (mounted) {
        CustomAlert.showWarning(
            context, AppLocalizations.of(context)!.communicationNotConnected,
            duration: const Duration(seconds: 2));
      }
      return;
    }

    // 获取目标系统ID和组件ID（AUTOPILOT1）
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    // 发送飞行模式切换命令
    final success = await MavlinkCommandBuilder.sendSetModeCommand(
      connectionService,
      targetSystem,
      targetComponent,
      modeValue,
      autopilotType: provider.telemetryData.autopilotType,
      onCommandSent: () {
        provider.markCommandSent(FirmwarePluginRegistry.isPx4 ? 11 : 176);
      },
    );

    // 关闭面板（在命令发送后关闭，避免黑屏）
    if (mounted) {
      setState(() {
        _isFlightModeSelectorVisible = false;
        _isRightPanelVisible = false;
        // 确保其他面板状态也重置
        _isSettingsPanelVisible = false;
        _isConnectionSettingsVisible = false;
        _isMapSettingsVisible = false;
        _isTelemetrySettingsVisible = false;
        _isInterfaceSettingsVisible = false;
        _isVirtualJoystickSettingsVisible = false;
        _isElrsTransmitterSettingsVisible = false;
        _isVoiceSettingsVisible = false;
        _isVoiceControlVisible = false;
        _isLanguageSettingsVisible = false;
        _isAISettingsVisible = false;
        _isDtu4gSettingsVisible = false;
        _isVideoSettingsVisible = false;
        _isFirmwareUpdateVisible = false;
        _isRemoteIdVisible = false;
        _isUomRegistrationVisible = false;
        _isAboutVisible = false;
        _isFlightControllerManualVisible = false;
        _isFlightRecordVisible = false;
        _isMoreDataVisible = false;
        _isFlightControlSettingsVisible = false;
        _isMissionPlanningVisible = false;
      });
    }

    // 确保context仍然有效后再显示提示
    if (!mounted) return;

    if (success) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showInfo(
          context, localizations.flightModeSwitchCommandSent(modeLabel),
          duration: const Duration(seconds: 3));
    } else {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(
          context, localizations.flightModeSwitchCommandFailed,
          duration: const Duration(seconds: 3));
    }
  }

  /// 显示飞行模式选择器（居中弹窗，响应式网格）
  void _showFlightModeDialog(BuildContext context, int currentMode) {
    if (!mounted) return;

    final connectionService = ConnectionService();
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final telemetry = provider.telemetryData;
    final modes = FlightModeItem.getModesForAutopilot(
      telemetry.autopilotType,
      mavType: telemetry.mavType,
      firmwareName: telemetry.firmwareName,
      firmwareVersion: telemetry.firmwareVersion,
      parameters: Map<String, dynamic>.from(provider.parameters),
    );

    showFlightModePicker(
      context: context,
      modes: modes,
      currentModeValue: currentMode,
      isConnected: connectionService.isConnected,
      currentModeSelector: (p) => p.telemetryData.customMode,
      onModeSelected: (modeValue) async {
        await Future.delayed(const Duration(milliseconds: 100));
        if (!context.mounted) return;
        final modeLabel = modes.firstWhere((m) => m.value == modeValue).label;
        _selectFlightMode(modeValue, modeLabel, connectionService, provider);
      },
    );
  }
}

/// 健康状态面板状态管理组件
class _HealthStatusPanelStateful extends StatefulWidget {
  final TelemetryData telemetryData;
  final bool isConnected;
  final VoidCallback? onClose;

  const _HealthStatusPanelStateful({
    required this.telemetryData,
    required this.isConnected,
    this.onClose,
  });

  @override
  State<_HealthStatusPanelStateful> createState() =>
      _HealthStatusPanelStatefulState();
}

class _HealthStatusPanelStatefulState
    extends State<_HealthStatusPanelStateful> {
  HealthStatusReport? _report;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHealthReport();
  }

  Future<void> _loadHealthReport() async {
    setState(() {
      _isLoading = true;
    });

    final report =
        await FlightControllerHealthService.instance.performHealthCheck(
      widget.telemetryData,
      isConnected: widget.isConnected,
    );

    if (mounted) {
      setState(() {
        _report = report;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return HealthStatusPanelWidget(
      telemetryData: widget.telemetryData,
      isConnected: widget.isConnected,
      report: _report,
      isLoading: _isLoading,
      onRefresh: _loadHealthReport,
      onClose: widget.onClose,
    );
  }
}
