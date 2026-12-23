import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'dart:io' show Platform;
import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'dart:math' as math;
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../models/mission.dart';
import '../../models/mission_item.dart';
import '../mission_map_embedded_layers.dart';
import '../waypoint_edit_dialog.dart';
import '../mission_waypoint_command_picker_dialog.dart';
import '../survey_planning_dialog.dart';
import '../geofence_planning_dialog.dart';
import '../../models/geofence_plan.dart';
import '../../services/geofence_service.dart';
import '../../utils/geofence_mission_codec.dart';
import '../mission_altitude_confirm_dialog.dart';
import 'mission_planning_layout.dart';
import '../../services/mission_file_service.dart';
import '../../services/mission_service.dart';
import '../../services/connection_service.dart';
import '../../services/sitl_launcher_service.dart';
import '../../services/sitl_vehicle_profile.dart';
import '../../utils/sitl_connection_utils.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/storage_service.dart';
import '../../services/storage_write_queue.dart';
import '../../providers/mission_editor_controller.dart';
import '../../screens/map_settings_screen.dart';
import '../../config/app_theme.dart';
import '../frosted_glass.dart';
import '../telemetry_hud/telemetry_hud_theme.dart';
import '../../utils/custom_alert.dart';
import '../agc/agc_center_sheet.dart';
import '../../utils/coordinate_converter.dart'; // 坐标转换工具
import '../../utils/geo_bearing_offset.dart';
import '../../utils/mobile_orientation_helper.dart';
import '../../utils/map_geometry_limits.dart';
import '../../utils/mission_geometric_transform.dart';
import '../relative_waypoint_dialog.dart';
import '../rotate_waypoints_dialog.dart';
import '../translate_waypoints_dialog.dart';
import '../mission_advanced_settings_sheet.dart';
import '../mission_takeoff_landing_settings_sheet.dart';
import '../fixed_wing_landing_pattern_sheet.dart';
import '../../models/mission_execution_policy.dart';
import '../../models/mission_takeoff_landing_settings.dart';
import '../../utils/mission_item_altitude_display.dart';
import '../../models/mission_alt_mode.dart';
import '../../utils/mission_altitude_policy.dart';
import '../../services/srtm_elevation_service.dart';
import '../../utils/mission_execution_policy_apply.dart';
import '../../utils/mission_sync.dart';
import '../../utils/vehicle_type_detector.dart';
import '../../utils/mission_loiter_templates.dart';
import '../../utils/mission_fixed_wing_landing_pattern.dart';
import '../../utils/mavlink_mission_command_catalog.dart';
import '../../utils/mission_loiter_preview_geometry.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../models/mission_shape_template.dart';
import '../../utils/orientation_policy.dart';
import 'mission_template_editor_panel.dart';
import '../../utils/app_text.dart';
import '../../theme/agc_tokens.dart';

class MissionSelectAllWaypointsIntent extends Intent {
  const MissionSelectAllWaypointsIntent();
}

enum _CustomMissionPointPickMode {
  none,
  returnPoint,
  startPoint,
}

/// 主界面内嵌任务规划图层：顶栏/可收起右栏航点列表/底栏；底图与航线由 [GroundStationScreen] 唯一 [FlutterMap] 承载，
/// 任务数据与 [TelemetryProvider.missionFromFc] 同步，关闭本 overlay 后主地图仍持续显示同一航线。
class MissionPlanningEmbedded extends StatefulWidget {
  final MapController mapController;

  /// 已移除顶栏返回键；保留可选回调供将来扩展（如系统返回键）。
  final VoidCallback? onBack;

  /// 与主界面当前瓦片一致（底图由 [GroundStationScreen._buildMapLayers] 构建，此处不再重复一套图层状态）。
  final MapSourceType mapSource;
  final int mapLayerType;

  /// 任务规划内「地图设置」变更时同步主界面图源/图层与本地存储。
  final void Function(MapSourceType source, int layerType)?
      onMainMapDisplayChanged;

  /// 航点/HOME/测区等变化后通知主界面重建地图图层。
  final VoidCallback? onMapLayersInvalidated;

  /// 避让主界面顶部状态栏（规划顶栏第二行从此偏移向下）。
  final double topOverlayInset;

  /// 为 false 时不绘制顶栏/右栏/底栏，但 [State] 仍保留，供主地图挂载 [MissionMapEmbeddedLayers]（可编辑航点）。
  final bool showPlanningChrome;

  /// 与主界面 [TelemetryHudTopBar] 叠用：规划子工具栏使用 HUD 配色，顶栏由主界面绘制。
  final bool useTelemetryHudChrome;

  /// 右侧航点列表面板展开/收起时通知主界面，用于恢复右侧竖条、地平仪等。
  final ValueChanged<bool>? onWaypointSidePanelVisibilityChanged;

  /// 航点/HOME 拖动时通知主界面锁定 [FlutterMap] 手势。
  final ValueChanged<bool>? onMapGesturesLockChanged;

  /// 与主界面「跟随飞机」开关一致；SITL 任务跟踪也受此约束。
  final bool mapFollowAircraft;

  /// 主界面地面站内嵌：定位等流程不恢复竖屏策略，保持横屏。
  final bool lockGroundStationLandscape;

  const MissionPlanningEmbedded({
    super.key,
    required this.mapController,
    this.onBack,
    required this.mapSource,
    required this.mapLayerType,
    this.showPlanningChrome = true,
    this.useTelemetryHudChrome = false,
    this.onMainMapDisplayChanged,
    this.onMapLayersInvalidated,
    this.onMapGesturesLockChanged,
    this.topOverlayInset = 0,
    this.onWaypointSidePanelVisibilityChanged,
    this.mapFollowAircraft = true,
    this.lockGroundStationLandscape = false,
  });

  @override
  State<MissionPlanningEmbedded> createState() =>
      MissionPlanningEmbeddedState();
}

class MissionPlanningEmbeddedState extends State<MissionPlanningEmbedded>
    with WidgetsBindingObserver {
  /// dispose 阶段要用，但那时 element 已停用、不能 `Provider.of`。
  /// 之前写成 `try { Provider.of(context) } catch {}`，debug 下必然抛异常被吞，
  /// 于是「关闭规划后重连任务服务并重新下载航点」这段从来没执行过。
  TelemetryProvider? _telemetry;

  /// 命名 handler：匿名闭包无法 removeListener，之前每次打开任务规划页
  /// 都会永久多挂两个监听，notify 时白白执行同步逻辑（2026-11-30 修复）。
  void Function()? _missionTargetListener;
  void Function()? _geofenceTargetListener;

  late final MissionService _missionService;
  late final GeofenceService _geofenceService;
  final MissionFileService _fileService = MissionFileService();

  Mission _mission = Mission.empty();
  final Set<int> _selectedWaypointIndices = {};
  bool _showPostFlightSyncHint = true;
  final FocusNode _missionPlanningFocusNode = FocusNode();
  bool _isRightPanelVisible = true;
  bool _isMapInitialized = false;
  LatLng? _mapCenter;

  // HOME点相关（单独管理，不包含在任务列表中）
  // 默认位置：苏州市阳澄湖 (31.4°N, 120.7°E)
  LatLng _homePosition = const LatLng(31.4, 120.7);
  double _homeAltitude = 0.0;

  /// 新建/相对航点默认高度（相对 HOME，米）；「设为我的位置」时取自飞控相对高度。
  double _homeRelativeAltBaseline = 0.0;
  MissionAltMode _missionAltMode = MissionAltMode.relative;
  double _missionDefaultAltM = 50.0;
  final TextEditingController _missionDefaultAltController =
      TextEditingController(text: '50');
  bool _isHomeSelected = false; // HOME点是否被选中
  bool _isHomeDragging = false; // HOME点是否正在拖动
  LatLng? _draggingHomePosition; // 拖动中的临时位置
  /// 用户已手改规划 HOME；为 true 时忽略飞控 seq=0 / HOME_POSITION 自动覆盖
  bool _homeUserModified = false;
  _CustomMissionPointPickMode _customPointPickMode =
      _CustomMissionPointPickMode.none;

  // 区域绘制相关
  bool _isDrawingArea = false;
  final List<LatLng> _surveyPolygon = [];
  Timer? _drawToolbarTapTimer;

  // 电子围栏绘制
  GeofenceMapDrawMode _geofenceDrawMode = GeofenceMapDrawMode.none;
  final List<LatLng> _geofencePolygon = [];
  LatLng? _geofenceRectCornerA;
  Timer? _geofenceToolbarTapTimer;
  bool _geofenceDownloadSilent = false;
  bool _missionDownloadSilent = false;
  bool _planningAutoSyncPending = false;
  bool _wasConnectedForPlanningSync = false;
  bool _isAppInForeground = true;
  int? _lastPlanningSyncTargetKey;
  DateTime? _lastPlanningSyncRequest;

  /// 为 true 时本组件已接管 MISSION 协议回调；关闭任务规划后须交还给 TelemetryProvider。
  bool _planningTransferHandlersAttached = false;

  bool get _isDrawingGeofence => _geofenceDrawMode != GeofenceMapDrawMode.none;
  bool _isTemplateEditorVisible = false;
  MissionTemplateReferencePoint _templateReferencePoint =
      MissionTemplateReferencePoint.home;
  List<LatLng> _templatePreviewPoints = const [];
  bool _templatePreviewClosed = false;

  // 下载进度提示（用于按钮文案）
  int _downloadProgressCurrent = 0;
  int _downloadProgressTotal = 0;

  // 上传进度提示（用于按钮文案，与下载一致：当前/总数 + 百分比）
  int _uploadProgressCurrent = 0;
  int _uploadProgressTotal = 0;

  bool _sitlSuppressUploadSuccessToast = false;
  final TextEditingController _sitlArdupilotPathController =
      TextEditingController();
  SitlVehicleProfile _sitlVehicleProfile = SitlVehicleProfile.defaultProfile;
  String _sitlVehicleSearchQuery = '';
  bool _sitlLauncherSettingsLoaded = false;

  String _tm(String zh, String en) {
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    return isZh ? zh : en;
  }

  String _stripInsertPrefix(String text) {
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    return isZh
        ? text.replaceFirst(AppText.ui('插入'), '')
        : text.replaceFirst('Insert ', '');
  }

  Timer? _missionStorageDebounce;

  void _resetDownloadProgressUi() {
    _downloadProgressCurrent = 0;
    _downloadProgressTotal = 0;
  }

  void _resetUploadProgressUi() {
    _uploadProgressCurrent = 0;
    _uploadProgressTotal = 0;
  }

  /// 通知主界面刷新嵌入的任务规划地图层；必须延后到帧结束后，避免在子组件 [initState]/build 期间
  /// 触发父级刷新回调导致 “setState during build”。主界面仅做任务规划地图层的局部刷新。
  void _scheduleMapLayersInvalidated() {
    final cb = widget.onMapLayersInvalidated;
    if (cb == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      cb();
    });
  }

  void _mpSetState(VoidCallback fn) {
    // missionMapLayerDigest 已改为实时计算（见其文档），无需清缓存；
    // 此处仅刷新并通知主界面重建嵌入地图层。
    setState(fn);
    _scheduleMapLayersInvalidated();
  }

  /// 已配置循环或列表里已有跳转/返航时，把策略尾收成：航点 → 一个跳转 → 最后只有一个返航。
  Mission _missionWithPolicyTail(Mission mission) {
    final p = mission.metadata.executionPolicy;
    final hasTail = mission.items.any((e) =>
        isMissionPolicyJumpCommand(e.command) ||
        isMissionFinishActionCommand(e.command));
    if (!hasTail && p.loopBehavior == MissionLoopBehavior.none) {
      return mission;
    }
    return normalizeMissionPolicyTail(mission);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final inForeground = state == AppLifecycleState.resumed;
    if (_isAppInForeground == inForeground) return;
    _isAppInForeground = inForeground;
    if (!inForeground) {
      _planningAutoSyncPending = false;
      _missionDownloadSilent = true;
      _geofenceDownloadSilent = true;
    }
  }

  /// 主界面是否可把 [MissionMapEmbeddedLayers] 挂到 [FlutterMap]（与 [showPlanningChrome] 独立）。
  bool get hostReadyForMapLayers => _isMapInitialized;

  /// 供主地图 [Selector] 摘要：任务项/HOME/选中变化时必须刷新嵌入航点图层。
  /// 遥测 60Hz 会反复读此值。曾用缓存加速，但任何绕过 [_mpSetState] 的
  /// [_mission] 写入（如后台回填）都会让缓存过期不失效 → 航线不显示（工单#26/#24）。
  /// 本哈希仅 O(航点数)，直接实时计算，彻底消除缓存失效遗漏。
  String get missionMapLayerDigest {
    var hash = _mission.items.length;
    for (final item in _mission.items) {
      hash = Object.hash(hash, item.seq, item.command, item.x, item.y);
    }
    hash = Object.hash(
      hash,
      _homePosition.latitude,
      _homePosition.longitude,
      Object.hashAll(_selectedWaypointIndices),
    );
    return 'm:$hash';
  }

  /// [TelemetryProvider.missionFromFc] 在嵌入层外更新时（如 TelemetryProvider 后台下载）对齐内部 [_mission]。
  void syncMissionFromProvider() {
    if (!mounted) return;
    final m =
        Provider.of<TelemetryProvider>(context, listen: false).missionFromFc;
    _mpSetState(() {
      if (m == null || m.items.isEmpty) {
        _mission = Mission.empty();
        _selectedWaypointIndices.clear();
      } else {
        _mission = m;
      }
    });
  }

  /// 从飞控重新下载航点：有则显示，无则清空（手动「下载」或单独同步时调用）。
  Future<void> syncMissionFromFc({bool silent = true}) async {
    if (!mounted || !_isAppInForeground) return;

    final tp = Provider.of<TelemetryProvider>(context, listen: false);
    if (!tp.isConnected) return;

    if (tp.isLoadingParameters) {
      _planningAutoSyncPending = true;
      return;
    }

    _planningAutoSyncPending = false;
    _missionDownloadSilent = silent;
    _attachPlanningTransferHandlers(tp);

    debugPrint('📥 [MissionPlanning] 从飞控同步航点…');
    await _missionService.downloadMission();
  }

  /// 从飞控重新下载围栏：有则显示，无则清空（手动「下载」或单独同步时调用）。
  Future<void> syncGeofenceFromFc({bool silent = true}) async {
    if (!mounted || !_isAppInForeground) return;

    final tp = Provider.of<TelemetryProvider>(context, listen: false);
    if (!tp.isConnected) return;

    if (tp.isLoadingParameters) {
      _planningAutoSyncPending = true;
      return;
    }

    _planningAutoSyncPending = false;
    _geofenceDownloadSilent = silent;
    _attachPlanningTransferHandlers(tp);

    debugPrint('📥 [MissionPlanning] 从飞控同步围栏…');
    await _geofenceService.downloadGeofence();
  }

  /// 新连接或手动同步：依次从飞控同步航点与围栏（避免并发占用任务协议）。
  /// 进入航点界面不再自动调用，以免覆盖本地草稿。
  Future<void> syncPlanningFromFc({bool silent = true}) async {
    if (!mounted || !_isAppInForeground) return;

    final now = DateTime.now();
    if (_lastPlanningSyncRequest != null &&
        now.difference(_lastPlanningSyncRequest!) <
            const Duration(milliseconds: 400)) {
      return;
    }
    _lastPlanningSyncRequest = now;

    final tp = Provider.of<TelemetryProvider>(context, listen: false);
    if (!tp.isConnected) return;

    if (tp.isLoadingParameters) {
      _planningAutoSyncPending = true;
      return;
    }

    _planningAutoSyncPending = false;
    _missionDownloadSilent = silent;
    _geofenceDownloadSilent = silent;
    _attachPlanningTransferHandlers(tp);

    debugPrint('📥 [MissionPlanning] 从飞控同步航点与围栏…');
    await _missionService.downloadMission();
    if (!mounted) return;
    await _geofenceService.downloadGeofence();
  }

  void _preparePlanningServicesForTransfer(TelemetryProvider tp) {
    _missionService.setTarget(
      tp.missionTargetSystemId,
      tp.missionTargetComponentId,
      connectionId: tp.missionTargetConnectionId,
    );
    _geofenceService.setTarget(
      tp.missionTargetSystemId,
      tp.missionTargetComponentId,
    );
  }

  /// 打开任务规划时接管 MISSION 回调；关闭后须 [_detachPlanningTransferHandlers] 交还主界面。
  void _attachPlanningTransferHandlers(TelemetryProvider tp) {
    _preparePlanningServicesForTransfer(tp);
    if (_planningTransferHandlersAttached) return;
    _missionService.connectToAdapterListener(tp.mavlinkAdapterListener);
    _geofenceService.reattachToAdapter(
      tp.mavlinkAdapterListener,
      _missionService,
    );
    _planningTransferHandlersAttached = true;
  }

  void _detachPlanningTransferHandlers(TelemetryProvider tp) {
    if (!_planningTransferHandlersAttached) return;
    _planningTransferHandlersAttached = false;
    tp.connectMissionService();
  }

  void _onTelemetryForPlanningSync(TelemetryProvider tp) {
    if (!mounted) return;

    final connected = tp.isConnected;
    final targetKey = connected
        ? tp.missionTargetSystemId * 256 + tp.missionTargetComponentId
        : null;

    if (_planningAutoSyncPending && connected && !tp.isLoadingParameters) {
      if (widget.showPlanningChrome) {
        unawaited(syncPlanningFromFc(silent: true));
      }
    }

    if (widget.showPlanningChrome && connected) {
      final targetChanged = _lastPlanningSyncTargetKey != targetKey;
      final justConnected = connected && !_wasConnectedForPlanningSync;
      if (justConnected || targetChanged) {
        unawaited(syncPlanningFromFc(silent: true));
      }
    }

    _wasConnectedForPlanningSync = connected;
    _lastPlanningSyncTargetKey = targetKey;
  }

  /// 关闭任务规划前将草稿同步到 [TelemetryProvider]，保证主地图与 [missionFromFc] 一致。
  void syncMissionDraftToProvider() {
    if (!mounted) return;
    final tp = context.read<TelemetryProvider>();
    if (_mission.items.isEmpty) {
      tp.setMissionFromFc(null, notify: true);
    } else {
      tp.setMissionFromFc(_mission, notify: true);
    }
  }

  /// 供主界面右侧竖条等切换「航点列表」展开/收起（与顶栏 chevron 行为一致）。
  void toggleMissionRightWaypointPanel() {
    _mpSetState(() {
      _isRightPanelVisible = !_isRightPanelVisible;
    });
    widget.onWaypointSidePanelVisibilityChanged?.call(_isRightPanelVisible);
  }

  void setMissionRightWaypointPanelVisible(bool visible) {
    if (_isRightPanelVisible == visible) return;
    _mpSetState(() {
      _isRightPanelVisible = visible;
    });
    widget.onWaypointSidePanelVisibilityChanged?.call(visible);
  }

  @override
  void initState() {
    super.initState();
    _telemetry = context.read<TelemetryProvider>();
    WidgetsBinding.instance.addObserver(this);
    _missionService = MissionService(ConnectionService());
    _geofenceService = GeofenceService(ConnectionService());
    _setupMissionService();
    // 任务目标默认“自动”（由 HeartbeatWindow/遥测选择），不再根据经典蓝牙自动设为 57/1
    _hydrateMissionFromSharedState();
    _initializeMap();
    _initializeHomePosition();
    unawaited(_loadMissionPlanningAltSettings());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scheduleMapLayersInvalidated();
    });
  }

  @override
  void didUpdateWidget(MissionPlanningEmbedded oldWidget) {
    super.didUpdateWidget(oldWidget);
    final tp = Provider.of<TelemetryProvider>(context, listen: false);
    if (!oldWidget.showPlanningChrome && widget.showPlanningChrome) {
      _attachPlanningTransferHandlers(tp);
      // 进入航点界面不自动从飞控下载；仅在本地任务为空时用共享缓存填充
      if (_mission.items.isEmpty) {
        final cached = tp.missionFromFc;
        if (cached != null && cached.items.isNotEmpty) {
          syncMissionFromProvider();
        }
      }
      _maybeShowPostFlightSyncHint();
    } else if (oldWidget.showPlanningChrome && !widget.showPlanningChrome) {
      _detachPlanningTransferHandlers(tp);
      if (_isAppInForeground) {
        tp.downloadMissionFromFc();
      }
    }
  }

  void _maybeShowPostFlightSyncHint() {
    if (!_showPostFlightSyncHint || !widget.showPlanningChrome) return;
    if (_mission.items.where((e) => e.seq != 0).isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tm(
              AppText.ui('任务执行后请先点「下载」同步飞控任务再编辑，避免 HOME/航点序号错乱。'),
              'After a mission, tap Download to sync from the FC before editing waypoints.',
            ),
          ),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: _tm(AppText.ui('不再提示'), 'Dismiss'),
            onPressed: () => _showPostFlightSyncHint = false,
          ),
        ),
      );
    });
  }

  /// 与主界面地图共用同一任务数据源（TelemetryProvider / 本地缓存），避免“关界面后航点消失”。
  /// 进入界面时只回填缓存，不自动向飞控请求下载。
  void _hydrateMissionFromSharedState() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final telemetryProvider =
          Provider.of<TelemetryProvider>(context, listen: false);

      final fromTelemetry = telemetryProvider.missionFromFc;
      if (fromTelemetry != null && fromTelemetry.items.isNotEmpty) {
        final telemetry = telemetryProvider.telemetryData;
        final vehicleType = VehicleTypeDetector.detectVehicleType(
          telemetryProvider.parameters,
          telemetry.mavType,
          firmwareVersion: telemetry.firmwareVersion,
          firmwareName: telemetry.firmwareName,
        );
        final storageService = StorageService();
        if (!storageService.isInitialized) {
          await storageService.init();
        }
        final localMeta = storageService.loadCurrentMission()?.metadata;
        final merged = MissionSync.mergeDownloaded(
          fromTelemetry,
          previousMetadata: localMeta ?? fromTelemetry.metadata,
          vehicleType: vehicleType,
        );
        // 必须走 _mpSetState：普通 setState 不会清 missionMapLayerDigest 缓存，
        // 导致主地图 Selector 认为无变化、任务图层一直持有空任务（航线不显示，
        // 点击航点后才闪现，工单#26/#24）。
        _mpSetState(() {
          _mission = merged;
        });
        if (merged != fromTelemetry) {
          telemetryProvider.setMissionFromFc(merged, notify: false);
        }
      } else {
        final storageService = StorageService();
        await storageService.init();
        if (!mounted) return;
        final loaded = storageService.loadCurrentMission();
        if (loaded != null && loaded.items.isNotEmpty) {
          _mpSetState(() {
            _mission = loaded;
          });
          telemetryProvider.setMissionFromFc(loaded);
        }
        final geofence = storageService.loadGeofencePlan();
        if (geofence != null && geofence.primaryInclusionPoints.isNotEmpty) {
          _mpSetState(() {
            _geofencePolygon
              ..clear()
              ..addAll(geofence.primaryInclusionPoints);
          });
        }
      }
    });
  }

  /// 初始化 HOME 点：优先飞控当前坐标（含 SITL），再回退到本地保存值和设备 GPS。
  Future<void> _initializeHomePosition() async {
    try {
      final telemetryProvider =
          Provider.of<TelemetryProvider>(context, listen: false);
      final telemetry = telemetryProvider.telemetryData;
      final storage = StorageService();
      _homeUserModified = storage.loadMissionPlanningHomeUserModified();

      // 1) 飞控当前坐标。SITL 同样使用其当前坐标；不依赖卫星数量，避免
      //    模拟器位置已就绪但 satellitesVisible 尚未更新时错误回退到旧 HOME。
      if (_telemetryHasUsablePositionForHome(telemetry)) {
        if (mounted) {
          _mpSetState(() {
            _homePosition = LatLng(telemetry.latitude, telemetry.longitude);
            _homeAltitude =
                telemetry.altitudeM.isFinite ? telemetry.altitudeM : 0.0;
            _homeRelativeAltBaseline =
                _relativeAltBaselineFromTelemetry(telemetry);
          });
          _syncHomeToProvider();
        }
        debugPrint(
            '📋 [MissionPlanning] 使用飞控当前GPS作为HOME: 纬度=${_homePosition.latitude}, 经度=${_homePosition.longitude}');
        return;
      }

      // 2) 上次保存的 HOME（用户家 / 上次任务规划点）
      final saved = storage.loadMissionPlanningHome();
      if (saved.$1 != null && saved.$2 != null) {
        if (mounted) {
          _mpSetState(() {
            _homePosition = LatLng(saved.$1!, saved.$2!);
            _homeAltitude = saved.$3 ?? 0.0;
          });
          _syncHomeToProvider();
        }
        debugPrint(
            '📋 [MissionPlanning] 使用上次保存的HOME点: 纬度=${saved.$1}, 经度=${saved.$2}, 高度=${saved.$3}m');
        return;
      }

      // 3) 异步尝试设备 GPS
      _tryDeviceGpsForHomeInitial();
    } catch (e) {
      debugPrint('⚠️ [MissionPlanning] 初始化HOME点位置失败: $e');
    }
  }

  /// 异步尝试用设备 GPS 更新 HOME（不阻塞页面）；失败时静默，保留当前 HOME 或默认
  Future<void> _tryDeviceGpsForHomeInitial() async {
    final position = await _getDevicePositionForHome();
    if (!mounted || position == null) return;
    final telemetry =
        Provider.of<TelemetryProvider>(context, listen: false).telemetryData;
    _mpSetState(() {
      _homePosition = LatLng(position.latitude, position.longitude);
      _homeAltitude = position.altitude;
      _homeRelativeAltBaseline = _relativeAltBaselineFromTelemetry(telemetry);
    });
    _saveHomeToStorage();
    _syncHomeToProvider();
    debugPrint(
        '📋 [MissionPlanning] 使用地面站设备位置作为HOME: 纬度=${position.latitude.toStringAsFixed(6)}, 经度=${position.longitude.toStringAsFixed(6)}, 高度=${position.altitude}m');
  }

  /// 获取设备当前位置（用于 HOME）；处理权限与超时，失败返回 null
  Future<Position?> _getDevicePositionForHome() async {
    if (kIsWeb) return null;
    try {
      if (Platform.isAndroid ||
          Platform.isIOS ||
          Platform.isWindows ||
          Platform.isMacOS ||
          Platform.isLinux) {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!serviceEnabled) return null;
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
          if (permission == LocationPermission.denied ||
              permission == LocationPermission.deniedForever) return null;
        }
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 5),
        ).timeout(const Duration(seconds: 5));
        return position;
      }
    } catch (_) {}
    return null;
  }

  bool _telemetryHasValidFix(dynamic telemetry) {
    return telemetry.satellitesVisible > 0 &&
        telemetry.latitude != 0 &&
        telemetry.longitude != 0;
  }

  /// HOME 初始化使用的飞控坐标校验。与普通 GPS fix 判定不同，SITL 的
  /// satellitesVisible 可能晚于位置数据到达，因此只校验坐标本身。
  /// 接近原点（纬度、经度均在 ±0.001° 内）的值视为未初始化坐标。
  bool _telemetryHasUsablePositionForHome(dynamic telemetry) {
    final latitude = telemetry.latitude as double;
    final longitude = telemetry.longitude as double;
    return latitude.isFinite &&
        longitude.isFinite &&
        latitude >= -90.0 &&
        latitude <= 90.0 &&
        longitude >= -180.0 &&
        longitude <= 180.0 &&
        (latitude.abs() > 0.001 || longitude.abs() > 0.001);
  }

  double _relativeAltBaselineFromTelemetry(dynamic telemetry) {
    final rel = telemetry.relativeAltitudeM as double;
    return rel.isFinite ? rel : 0.0;
  }

  double _defaultNewWaypointAltitudeM() => _missionDefaultAltM;

  Future<void> _loadMissionPlanningAltSettings() async {
    final storage = StorageService();
    await storage.init();
    if (!mounted) return;
    final defaultAlt = storage.getMissionDefaultAltM();
    _mpSetState(() {
      _missionAltMode =
          MissionAltModeX.fromIndex(storage.getMissionAltModeIndex());
      _missionDefaultAltM = defaultAlt;
      _missionDefaultAltController.text = defaultAlt.toStringAsFixed(0);
    });
  }

  Future<void> _updateHomeAltitudeFromSrtm(double lat, double lon) async {
    final msl = await SrtmElevationService().getAltitudeMsl(lat, lon);
    if (!mounted || msl == null) return;
    _mpSetState(() => _homeAltitude = msl);
    _saveHomeToStorage();
    _syncHomeToProvider();
  }

  Widget _buildAltModeToolbarControls(AppLocalizations l10n,
      {bool ultra = false}) {
    final glass = FrostedGlassTheme.of(context);
    final radius = ultra ? 5.0 : 6.0;
    final hPad = ultra ? 5.0 : 6.0;
    final vPad = ultra ? 3.0 : 4.0;
    final fontSize = ultra ? 9.5 : 10.5;
    final iconSize = ultra ? 13.0 : 15.0;
    final menuFg = Theme.of(context).colorScheme.onSurface;
    String labelOf(MissionAltMode m) => switch (m) {
          MissionAltMode.relative => l10n.missionAltModeRelative,
          MissionAltMode.absolute => l10n.missionAltModeAbsolute,
          MissionAltMode.terrain => l10n.missionAltModeTerrain,
        };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FrostedGlassButtonBackground(
          radius: radius,
          padding: EdgeInsets.fromLTRB(hPad, vPad, ultra ? 2 : 4, vPad),
          child: SizedBox(
            width: ultra ? 86 : 98,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<MissionAltMode>(
                isDense: true,
                isExpanded: true,
                value: _missionAltMode,
                dropdownColor: AppTheme.dropdownMenuBackground(context),
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                icon: Icon(
                  Icons.arrow_drop_down,
                  color: glass.iconColor,
                  size: iconSize + 4,
                ),
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: fontSize,
                  height: 1.1,
                ),
                items: MissionAltMode.values
                    .map(
                      (m) => DropdownMenuItem(
                        value: m,
                        child: Text(
                          labelOf(m),
                          style: TextStyle(
                            color: menuFg,
                            fontSize: fontSize,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) async {
                  if (v == null) return;
                  _mpSetState(() => _missionAltMode = v);
                  await StorageService().saveMissionAltModeIndex(v.index);
                },
              ),
            ),
          ),
        ),
        SizedBox(width: ultra ? 3 : 4),
        FrostedGlassButtonBackground(
          radius: radius,
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: ultra ? 28 : 34,
                child: TextField(
                  controller: _missionDefaultAltController,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: fontSize,
                    height: 1.1,
                  ),
                  cursorColor: glass.textPrimary,
                  decoration: const InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: Colors.transparent,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                  onSubmitted: (v) async {
                    final parsed = double.tryParse(v.trim());
                    if (parsed == null || parsed <= 0) return;
                    _mpSetState(() => _missionDefaultAltM = parsed);
                    await StorageService().saveMissionDefaultAltM(parsed);
                  },
                ),
              ),
              Text(
                'm',
                style: TextStyle(
                  color: glass.textSecondary,
                  fontSize: fontSize,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 「设为我的位置」：优先地面站 GPS，失败则飞控当前 GPS，仍无则超时报错。
  Future<
      ({
        double lat,
        double lon,
        double altMsl,
        double relBaseline,
        String source
      })?> _resolveMyLocationForHome() async {
    final telemetryProvider =
        Provider.of<TelemetryProvider>(context, listen: false);
    final telemetry = telemetryProvider.telemetryData;
    final relBaseline = _relativeAltBaselineFromTelemetry(telemetry);

    final device = await _getDevicePositionForHome();
    if (device != null) {
      return (
        lat: device.latitude,
        lon: device.longitude,
        altMsl: device.altitude,
        relBaseline: relBaseline,
        source: 'device',
      );
    }

    if (_telemetryHasValidFix(telemetry)) {
      return (
        lat: telemetry.latitude,
        lon: telemetry.longitude,
        altMsl: telemetry.altitudeM > 0 ? telemetry.altitudeM : 0.0,
        relBaseline: relBaseline,
        source: 'fc',
      );
    }

    return null;
  }

  /// 将当前 HOME 保存到本地（供下次进入时 fallback）
  Future<void> _saveHomeToStorage() async {
    try {
      await StorageService().saveMissionPlanningHome(
        _homePosition.latitude,
        _homePosition.longitude,
        _homeAltitude,
      );
    } catch (_) {}
  }

  void _markHomeUserModified() {
    if (_homeUserModified) return;
    _homeUserModified = true;
    unawaited(StorageService().saveMissionPlanningHomeUserModified(true));
  }

  void _clearHomeUserModified() {
    if (!_homeUserModified) return;
    _homeUserModified = false;
    unawaited(StorageService().saveMissionPlanningHomeUserModified(false));
  }

  /// 从飞控/任务下载更新规划 HOME；用户已手改时跳过，避免退出规划后跳回旧位置。
  void _applyHomeFromFcIfAllowed(
    double latitude,
    double longitude,
    double altitude, {
    required String source,
  }) {
    if (_homeUserModified) {
      debugPrint(
          '🏠 [MissionPlanning] 跳过 $source 覆盖：用户已手改规划 HOME');
      return;
    }
    _mpSetState(() {
      _homePosition = LatLng(latitude, longitude);
      _homeAltitude = altitude;
    });
    _saveHomeToStorage();
    _syncHomeToProvider();
    debugPrint(
        '🏠 [MissionPlanning] 从 $source 更新HOME点: 纬度=${latitude.toStringAsFixed(6)}, 经度=${longitude.toStringAsFixed(6)}, 高度=${altitude.toStringAsFixed(1)}m');
  }

  /// 将当前 HOME 同步到 TelemetryProvider，供主界面地图/RTL 显示
  void _syncHomeToProvider() {
    // 一律延后到帧结束：initState 往往处于父级 build 栈内，此时 schedulerPhase 仍为 idle，
    // 若直接 notifyListeners 会触发「setState/markNeedsBuild called during build」。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        Provider.of<TelemetryProvider>(context, listen: false)
            .setMissionPlanningHome(
          _homePosition.latitude,
          _homePosition.longitude,
          _homeAltitude,
        );
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _drawToolbarTapTimer?.cancel();
    _drawToolbarTapTimer = null;
    _geofenceToolbarTapTimer?.cancel();
    _geofenceToolbarTapTimer = null;
    _sitlArdupilotPathController.dispose();
    _missionDefaultAltController.dispose();
    _missionStorageDebounce?.cancel();
    _missionStorageDebounce = null;
    // 先摘掉遥测监听，避免 dispose 期间 notify 打到已释放的 service。
    final tp = _telemetry;
    if (tp != null) {
      if (_missionTargetListener != null) {
        tp.removeListener(_missionTargetListener!);
        _missionTargetListener = null;
      }
      if (_geofenceTargetListener != null) {
        tp.removeListener(_geofenceTargetListener!);
        _geofenceTargetListener = null;
      }
    }
    // 任务规划关闭后，恢复主界面的任务服务连接并重新下载航点
    if (tp != null) {
      _detachPlanningTransferHandlers(tp);
      if (_isAppInForeground) {
        tp.reconnectMissionServiceAndDownload();
      } else {
        tp.connectMissionService();
      }
    }
    _missionPlanningFocusNode.dispose();
    _missionService.dispose();
    // 清理自定义弹窗
    // 不在这里设置edgeToEdge，让主菜单界面自己管理全屏状态
    // SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  /// 地图单击：自定义起降点、测区描点（由主界面 [MapOptions.onTap] 延迟触发）。
  void onMissionMapSingleTap(LatLng p) => _onMapSingleTap(p);

  /// 地图双击：添加航点（由主界面 [MapOptions.onTap] 识别双次轻触）。
  void onMissionMapDoubleTap(LatLng p) => _onMapDoubleTap(p);

  /// 嵌入主地图的航点/HOME/测区图层（无独立 [FlutterMap]）。
  MissionMapEmbeddedLayers buildMissionMapEmbeddedLayers(
    TelemetryProvider telemetry, {
    ValueChanged<MissionMapEmbeddedLayersState?>? onLayerStateAttached,
    Key? layerHostKey,
    bool? markerInteractionEnabled,
  }) {
    final vehicleLoiterM = MissionLoiterPreviewGeometry
        .resolveVehicleDefaultLoiterRadiusMetersFromMap(
      telemetry.parameters,
    );
    final mapEditEnabled =
        markerInteractionEnabled ?? widget.showPlanningChrome;
    return MissionMapEmbeddedLayers(
      key: layerHostKey,
      onLayerStateAttached: onLayerStateAttached,
      mapController: widget.mapController,
      mission: _mission,
      vehicleLoiterRadiusMeters: vehicleLoiterM,
      selectedWaypointIndices: Set<int>.from(_selectedWaypointIndices),
      onInsertWaypointOnSegment:
          mapEditEnabled ? _insertWaypointAtMissionIndex : null,
      onWaypointTap: _onWaypointTap,
      onWaypointLongPress: _onWaypointLongPress,
      onWaypointDragUpdate: _onWaypointDragUpdate,
      onWaypointDragEnd: _onWaypointDragEnd,
      onMultiWaypointDragUpdate: _onMultiWaypointDragUpdate,
      onMultiWaypointDragEnd: _onMultiWaypointDragEnd,
      surveyPolygon: _surveyPolygon,
      isDrawingArea: _isDrawingArea,
      geofencePolygon: _geofencePolygon,
      isDrawingGeofence: _isDrawingGeofence,
      geofenceRectFirstCorner:
          _geofenceDrawMode == GeofenceMapDrawMode.rectangle
              ? _geofenceRectCornerA
              : null,
      homePosition: _isHomeDragging
          ? _draggingHomePosition
          : _smartConvertWgs84ForMap(
              _homePosition.latitude, _homePosition.longitude),
      isHomeSelected: _isHomeSelected,
      isHomeDragging: _isHomeDragging,
      draggingHomePosition: _draggingHomePosition,
      onHomeTap: _onHomeTap,
      onHomeLongPress: _onHomeLongPress,
      onHomeDragUpdate: _onHomeDragUpdate,
      onHomeDragEnd: _onHomeDragEnd,
      mapSource: widget.mapSource,
      // SITL 已连接时飞机位置由主地图 MapMarkerTypeIcon 显示，勿叠加仿真图标。
      simulationActive: false,
      simulationPosition: null,
      simulationHeadingDeg: null,
      simulationVehicleKind: null,
      simulationTrailMapPoints: const [],
      executionPolicyPreview: _mission.metadata.executionPolicy,
      templatePreviewPoints: _templatePreviewPoints,
      templatePreviewClosed: _templatePreviewClosed,
      onMapGesturesLockChanged: widget.onMapGesturesLockChanged,
      markerInteractionEnabled: mapEditEnabled,
    );
  }

  /// 与列表一致：`_mission.items` 中 `seq != 0` 的下标。
  Iterable<int> _selectableWaypointMissionIndices() sync* {
    for (var i = 0; i < _mission.items.length; i++) {
      final item = _mission.items[i];
      if (item.seq == 0) continue;
      if (!missionItemHasMovableGeoPosition(item)) continue;
      yield i;
    }
  }

  bool _isControlOrMetaPressed() {
    return HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
  }

  void _selectAllMissionWaypoints() {
    _mpSetState(() {
      _selectedWaypointIndices
        ..clear()
        ..addAll(_selectableWaypointMissionIndices());
      // 全选时默认包含 HOME 点，便于旋转/平移一次性作用于全部点位。
      _isHomeSelected = true;
    });
  }

  void _clearMissionWaypointSelection() {
    _mpSetState(() {
      _selectedWaypointIndices.clear();
      _isHomeSelected = false;
    });
  }

  LatLng? _templateReferenceCenterMap() {
    switch (_templateReferencePoint) {
      case MissionTemplateReferencePoint.home:
        return _smartConvertWgs84ForMap(
            _homePosition.latitude, _homePosition.longitude);
      case MissionTemplateReferencePoint.mapCenter:
        return widget.mapController.camera.center;
      case MissionTemplateReferencePoint.selectedWaypoint:
        if (_selectedWaypointIndices.isEmpty) {
          return null;
        }
        final sorted = _selectedWaypointIndices.toList()..sort();
        for (final i in sorted) {
          if (i < 0 || i >= _mission.items.length) continue;
          final item = _mission.items[i];
          if (!missionItemHasMovableGeoPosition(item)) continue;
          return _smartConvertWgs84ForMap(item.latitude, item.longitude);
        }
        return null;
    }
  }

  void _toggleTemplateEditor() {
    if (_isDrawingArea) {
      CustomAlert.showWarning(context,
          _tm(AppText.ui('请先完成或取消区域绘制'), 'Please finish or cancel the area drawing first'));
      return;
    }
    if (_isDrawingGeofence) {
      CustomAlert.showWarning(
          context,
          _tm(AppText.ui('请先完成或取消电子围栏绘制'),
              'Please finish or cancel geofence drawing first'));
      return;
    }
    _mpSetState(() {
      final next = !_isTemplateEditorVisible;
      _isTemplateEditorVisible = next;
      if (!next) {
        _templatePreviewPoints = const [];
        _templatePreviewClosed = false;
      }
    });
  }

  void _onTemplatePreviewChanged(MissionTemplatePreviewPayload payload) {
    final unchanged = _templatePreviewClosed == payload.closed &&
        _templatePreviewPoints.length == payload.points.length &&
        _templatePreviewPoints.isNotEmpty &&
        payload.points.isNotEmpty &&
        _templatePreviewPoints.first == payload.points.first &&
        _templatePreviewPoints.last == payload.points.last;
    if (unchanged) return;
    _mpSetState(() {
      _templatePreviewPoints = payload.points;
      _templatePreviewClosed = payload.closed;
    });
  }

  Future<void> _onTemplateGeneratePressed(
    MissionTemplatePreviewPayload payload,
  ) async {
    if (payload.points.length < 2) {
      CustomAlert.showWarning(
          context,
          _tm(AppText.ui('模板参数无效，请先调整'),
              'Template parameters are invalid. Please adjust first'));
      return;
    }
    final generated = <MissionItem>[];
    var nextSeq = (_mission.items.map((e) => e.seq).fold<int>(0, math.max)) + 1;

    if (payload.basic.horizontalSpeedMs > 0) {
      generated.add(
        MissionItem.changeSpeed(
          seq: nextSeq++,
          speed: payload.basic.horizontalSpeedMs,
          speedType: 1, // 地速
        ),
      );
    }
    // 垂直速度只插入一条（爬升类型）；模板里只有一个「垂直速度」，原先再插一条下降会造成列表里出现两条完全相同的「改变速度」，易误解。
    // 若飞控需单独设置下降速率，可在航点编辑中再添加 DO_CHANGE_SPEED（类型 3）。
    if (payload.basic.verticalSpeedMs > 0) {
      generated.add(
        MissionItem.changeSpeed(
          seq: nextSeq++,
          speed: payload.basic.verticalSpeedMs,
          speedType: 2, // 爬升速度（飞控支持时生效）
        ),
      );
    }

    for (final p in payload.points) {
      final wgs84 = _smartConvertToWgs84ForStorage(p.latitude, p.longitude);
      generated.add(
        MissionItem.waypoint(
          seq: nextSeq++,
          latitude: wgs84.latitude,
          longitude: wgs84.longitude,
          altitude: payload.basic.altitudeMeters,
        ),
      );
    }

    _mpSetState(() {
      _mission = _missionWithPolicyTail(
        _mission.addItems(generated).normalizePlanningSequences(),
      );
      _templatePreviewPoints = const [];
      _templatePreviewClosed = false;
      _isTemplateEditorVisible = false;
    });
    await _saveMissionToStorage();
    if (!mounted) return;
    CustomAlert.showSuccess(
        context,
        _tm('${AppText.ui('已生成 ')}${payload.points.length}${AppText.ui(' 个模板航点')}',
            '${payload.points.length} template waypoints generated'));
  }

  /// 删除 `removedIndex` 后，将多选下标平移并去掉被删项（在已有 `setState` 内调用）。
  void _remapWaypointSelectionAfterRemoveSync(int removedIndex) {
    _selectedWaypointIndices.remove(removedIndex);
    final next = <int>{};
    for (final i in _selectedWaypointIndices) {
      if (i > removedIndex) {
        next.add(i - 1);
      } else {
        next.add(i);
      }
    }
    _selectedWaypointIndices
      ..clear()
      ..addAll(next);
  }

  /// 多选拖动预览由地图图层本地完成；此处不再每帧写回任务，避免整页卡顿。
  void _onMultiWaypointDragUpdate(Map<int, LatLng> _) {}

  void _onMultiWaypointDragEnd(Map<int, LatLng> positionsGcj) {
    if (positionsGcj.isEmpty) return;

    LatLng? homeWgs84ToSet;
    if (_isHomeSelected) {
      final anchor = positionsGcj.entries.first;
      final anchorIndex = anchor.key;
      if (anchorIndex >= 0 && anchorIndex < _mission.items.length) {
        final anchorItem = _mission.items[anchorIndex];
        final anchorOldGcj = _smartConvertWgs84ForMap(
          anchorItem.latitude,
          anchorItem.longitude,
        );
        final dLat = anchor.value.latitude - anchorOldGcj.latitude;
        final dLng = anchor.value.longitude - anchorOldGcj.longitude;
        final homeBaseGcj = _smartConvertWgs84ForMap(
          _homePosition.latitude,
          _homePosition.longitude,
        );
        final finalHomeGcj = LatLng(
          homeBaseGcj.latitude + dLat,
          homeBaseGcj.longitude + dLng,
        );
        homeWgs84ToSet = _smartConvertToWgs84ForStorage(
          finalHomeGcj.latitude,
          finalHomeGcj.longitude,
        );
      }
    }

    _mpSetState(() {
      for (final e in positionsGcj.entries) {
        final index = e.key;
        if (index < 0 || index >= _mission.items.length) continue;
        final item = _mission.items[index];
        final wgs84 =
            _smartConvertToWgs84ForStorage(e.value.latitude, e.value.longitude);
        _mission = _mission.updateItem(
          index,
          item.copyWith(
            x: (wgs84.latitude * 1e7).round(),
            y: (wgs84.longitude * 1e7).round(),
          ),
        );
      }
      if (homeWgs84ToSet != null) {
        _homePosition = homeWgs84ToSet;
      }
      _isHomeDragging = false;
      _draggingHomePosition = null;
    });

    if (homeWgs84ToSet != null) {
      _markHomeUserModified();
      _saveHomeToStorage();
      _syncHomeToProvider();
    }
    _saveMissionToStorage(debounced: true);
  }

  /// 与右侧列表、地图一致：在 `seq != 0` 的航点中的 1-based 显示序号。
  int _waypointDisplaySeqForMissionIndex(int missionIndex) {
    if (missionIndex < 0 || missionIndex >= _mission.items.length) {
      return missionIndex + 1;
    }
    var n = 0;
    for (var j = 0; j < _mission.items.length; j++) {
      if (_mission.items[j].seq != 0) {
        n++;
        if (j == missionIndex) return n;
      }
    }
    return missionIndex + 1;
  }

  /// HOME + 任务内可移动项，供航线旋转基线两端下拉使用。
  List<RotationBaselineCandidate> _buildRotationBaselineCandidates(
      AppLocalizations l10n) {
    final list = <RotationBaselineCandidate>[];
    list.add(
      RotationBaselineCandidate(
        id: 'home',
        label:
            '${l10n.relativeWaypointRefHome} (${_homePosition.latitude.toStringAsFixed(5)}, ${_homePosition.longitude.toStringAsFixed(5)})',
        latLng: _homePosition,
        missionIndex: null,
      ),
    );
    for (var i = 0; i < _mission.items.length; i++) {
      final it = _mission.items[i];
      if (it.seq == 0) continue;
      if (!missionItemHasMovableGeoPosition(it)) continue;
      final displaySeq = _waypointDisplaySeqForMissionIndex(i);
      final prefix = it.command == 22 ? l10n.takeoff : '#$displaySeq';
      final label =
          '$prefix (${it.latitude.toStringAsFixed(5)}, ${it.longitude.toStringAsFixed(5)})';
      list.add(
        RotationBaselineCandidate(
          id: 'mi_$i',
          label: label,
          latLng: LatLng(it.latitude, it.longitude),
          missionIndex: i,
        ),
      );
    }
    return list;
  }

  Future<void> _rotateSelectedWaypoints() async {
    final l10n = AppLocalizations.of(context)!;
    final hasWaypointSelection = _selectedWaypointIndices.isNotEmpty;
    final includeHome = _isHomeSelected;
    if (!hasWaypointSelection && !includeHome) {
      CustomAlert.showWarning(context, l10n.missionNoWaypointsSelected);
      return;
    }
    final baselineCandidates = _buildRotationBaselineCandidates(l10n);
    if (baselineCandidates.length < 2) {
      CustomAlert.showWarning(context, l10n.missionRotateBaselineTooFewPoints);
      return;
    }
    final result = await showAgcCenterSheet<RotateWaypointsResult>(
      context: context,
      backgroundTransparent: true,
      builder: (ctx) => RotateWaypointsDialog(
        candidates: baselineCandidates,
        l10n: l10n,
      ),
    );
    if (result == null || !mounted) return;

    final p1 = result.p1;
    final p1MissionIndex = p1.missionIndex;
    if (p1MissionIndex != null &&
        !_selectedWaypointIndices.contains(p1MissionIndex)) {
      CustomAlert.showWarning(context, l10n.missionRotatePivotNotSelected);
      return;
    }
    if (p1MissionIndex == null && !_isHomeSelected) {
      CustomAlert.showWarning(context, l10n.missionRotatePivotNotSelected);
      return;
    }

    const d = Distance();
    final baselineBearing = d.bearing(result.p1.latLng, result.p2.latLng);
    final delta = normalizeRotationDeltaDegrees(
        result.targetNorthDegrees - baselineBearing);

    final oldHome = _homePosition;
    final shouldRotateHome = _isHomeSelected;
    _mpSetState(() {
      _mission = rotateWaypointsAroundPivotLatLng(
        _mission,
        Set<int>.from(_selectedWaypointIndices),
        result.p1.latLng,
        p1MissionIndex,
        delta,
      );
      if (shouldRotateHome) {
        final bear = d.bearing(result.p1.latLng, oldHome);
        final dist = d.distance(result.p1.latLng, oldHome);
        final rotatedHome = d.offset(result.p1.latLng, dist, bear + delta);
        _homePosition = LatLng(rotatedHome.latitude, rotatedHome.longitude);
      }
    });
    if (shouldRotateHome) {
      _markHomeUserModified();
      _saveHomeToStorage();
      _syncHomeToProvider();
    }
    _saveMissionToStorage();
  }

  Future<void> _translateSelectedWaypoints() async {
    final l10n = AppLocalizations.of(context)!;
    final hasWaypointSelection = _selectedWaypointIndices.isNotEmpty;
    final includeHome = _isHomeSelected;
    if (!hasWaypointSelection && !includeHome) {
      CustomAlert.showWarning(context, l10n.missionNoWaypointsSelected);
      return;
    }
    final refCandidates = _buildRotationBaselineCandidates(l10n);
    final result = await showAgcCenterSheet<TranslateWaypointsResult>(
      context: context,
      backgroundTransparent: true,
      builder: (ctx) => TranslateWaypointsDialog(
        candidates: refCandidates,
        l10n: l10n,
      ),
    );
    if (result == null || !mounted) return;

    double dLat = 0.0;
    double dLon = 0.0;
    switch (result.mode) {
      case MissionTranslateMode.precise:
        const d = Distance();
        final refPrime = d.offset(
          result.reference.latLng,
          result.distanceMeters,
          result.bearingTrueNorthDegrees,
        );
        dLat = refPrime.latitude - result.reference.latLng.latitude;
        dLon = refPrime.longitude - result.reference.latLng.longitude;
        break;
      case MissionTranslateMode.coordinate:
        final targetLat = result.targetLatitude;
        final targetLon = result.targetLongitude;
        if (targetLat != null && targetLon != null) {
          dLat = targetLat - result.reference.latLng.latitude;
          dLon = targetLon - result.reference.latLng.longitude;
        }
        break;
    }

    final shouldMoveHome = _isHomeSelected;
    _mpSetState(() {
      switch (result.mode) {
        case MissionTranslateMode.precise:
          _mission = translateWaypointsByReferencePolar(
            _mission,
            Set<int>.from(_selectedWaypointIndices),
            result.reference.latLng,
            result.distanceMeters,
            result.bearingTrueNorthDegrees,
          );
          break;
        case MissionTranslateMode.coordinate:
          final targetLat = result.targetLatitude;
          final targetLon = result.targetLongitude;
          if (targetLat != null && targetLon != null) {
            _mission = translateWaypointsByReferenceTarget(
              _mission,
              Set<int>.from(_selectedWaypointIndices),
              result.reference.latLng,
              LatLng(targetLat, targetLon),
            );
          }
          break;
      }
      if (shouldMoveHome && (dLat.abs() > 1e-12 || dLon.abs() > 1e-12)) {
        _homePosition = LatLng(
            _homePosition.latitude + dLat, _homePosition.longitude + dLon);
      }
    });
    if (shouldMoveHome && (dLat.abs() > 1e-12 || dLon.abs() > 1e-12)) {
      _markHomeUserModified();
      _saveHomeToStorage();
      _syncHomeToProvider();
    }
    _saveMissionToStorage();
  }

  /// 设置任务服务
  void _setupMissionService() {
    final telemetryProvider =
        Provider.of<TelemetryProvider>(context, listen: false);

    // 使用“任务用目标”getter（解析器优先），不依赖 telemetryData 同步，避免 MLRS 等仍用 1/1
    _missionService.setTarget(
      telemetryProvider.missionTargetSystemId,
      telemetryProvider.missionTargetComponentId,
      connectionId: telemetryProvider.missionTargetConnectionId,
    );
    // 监听遥测变化，用任务用目标更新 MissionService
    _missionTargetListener = () {
      if (!mounted) return;
      _missionService.setTarget(
        telemetryProvider.missionTargetSystemId,
        telemetryProvider.missionTargetComponentId,
        connectionId: telemetryProvider.missionTargetConnectionId,
      );
      _onTelemetryForPlanningSync(telemetryProvider);
    };
    telemetryProvider.addListener(_missionTargetListener!);

    // MISSION 回调仅在任务规划界面打开时接管，避免阻塞主界面自动下载航点
    if (widget.showPlanningChrome) {
      _attachPlanningTransferHandlers(telemetryProvider);
    }
    _geofenceService.setTarget(
      telemetryProvider.missionTargetSystemId,
      telemetryProvider.missionTargetComponentId,
    );
    _geofenceTargetListener = () {
      if (!mounted) return;
      _geofenceService.setTarget(
        telemetryProvider.missionTargetSystemId,
        telemetryProvider.missionTargetComponentId,
      );
    };
    telemetryProvider.addListener(_geofenceTargetListener!);
    _geofenceService.onUploadStateChanged = (state) {
      if (!mounted || !_isAppInForeground) return;
      _mpSetState(() {});
      if (state == MissionTransferState.completed) {
        _saveGeofenceToStorage();
      }
    };
    _geofenceService.onDownloadStateChanged = (state) {
      if (!mounted || !_isAppInForeground) return;
      _mpSetState(() {});
    };
    _geofenceService.onGeofenceDownloaded = (plan) {
      if (!mounted || !_isAppInForeground) {
        _geofenceDownloadSilent = true;
        return;
      }
      _mpSetState(() {
        _geofencePolygon
          ..clear()
          ..addAll(plan.primaryInclusionPoints);
        _geofenceDrawMode = GeofenceMapDrawMode.none;
        _geofenceRectCornerA = null;
      });
      _saveGeofenceToStorage();
      _scheduleMapLayersInvalidated();
      final silent = _geofenceDownloadSilent;
      _geofenceDownloadSilent = false;
      if (!silent && mounted) {
        if (_geofencePolygon.isEmpty) {
          CustomAlert.showInfo(
            context,
            _tm(AppText.ui('飞控无围栏数据'), 'No geofence on flight controller'),
            duration: const Duration(seconds: 2),
          );
        } else {
          CustomAlert.showSuccess(
            context,
            _tm(
              '${AppText.ui('围栏已下载: ')}${_geofencePolygon.length}${AppText.ui(' 个顶点')}',
              'Geofence downloaded: ${_geofencePolygon.length} vertices',
            ),
          );
        }
      }
    };
    _geofenceService.onError = (msg) {
      _geofenceDownloadSilent = false;
      if (!mounted || !_isAppInForeground) return;
      if (mounted) CustomAlert.showError(context, msg);
    };
    _missionService.terrainProtocolService =
        telemetryProvider.terrainProtocolService;

    // 设置HOME_POSITION回调，从飞控读取HOME点
    // 注意：从飞控接收的坐标是WGS84，存储为WGS84（用于发送），显示时转换为GCJ-02
    telemetryProvider.mavlinkAdapterListener.onHomePositionCallback =
        (latitude, longitude, altitude) {
      if (mounted && _isAppInForeground) {
        _applyHomeFromFcIfAllowed(
          latitude,
          longitude,
          altitude,
          source: AppText.ui('HOME_POSITION 遥测'),
        );
      }
    };

    _missionService.onUploadStateChanged = (state) {
      if (!mounted || !_isAppInForeground) return;
      _mpSetState(() {
        if (state != MissionTransferState.sending) {
          _resetUploadProgressUi();
        }
      });
      if (state == MissionTransferState.completed) {
        _clearHomeUserModified();
        if (!_sitlSuppressUploadSuccessToast) {
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showSuccess(context, localizations.missionUploadSuccess);
        }
      } else if (state == MissionTransferState.failed) {
        // 错误信息会通过onError回调显示，这里只更新状态
      }
    };

    _missionService.onDownloadStateChanged = (state) {
      if (!mounted || !_isAppInForeground) return;
      _mpSetState(() {
        if (state != MissionTransferState.requesting &&
            state != MissionTransferState.receiving) {
          _resetDownloadProgressUi();
        }
      });
      // 不再在这里显示成功提示，改为在onMissionDownloaded中显示完成提示（包含航点数量）
      // 失败提示通过onError回调显示
    };

    _missionService.onMissionDownloaded = (mission,
        {double? homeLatitude, double? homeLongitude, double? homeAltitude}) {
      if (!mounted || !_isAppInForeground) {
        _missionDownloadSilent = true;
        return;
      }
      debugPrint('📋 [MissionPlanning] onMissionDownloaded回调被调用');
      debugPrint(
          '   homeLatitude=$homeLatitude, homeLongitude=$homeLongitude, homeAltitude=$homeAltitude');
      debugPrint(
          '   当前HOME点: 纬度=${_homePosition.latitude.toStringAsFixed(6)}, 经度=${_homePosition.longitude.toStringAsFixed(6)}, 高度=${_homeAltitude.toStringAsFixed(1)}m');

      // 同步到 TelemetryProvider，供主界面地图显示
      final telemetry = telemetryProvider.telemetryData;
      final vehicleType = VehicleTypeDetector.detectVehicleType(
        telemetryProvider.parameters,
        telemetry.mavType,
        firmwareVersion: telemetry.firmwareVersion,
        firmwareName: telemetry.firmwareName,
      );
      final mergedMission = MissionSync.mergeDownloaded(
        mission,
        previousMetadata: _mission.metadata,
        vehicleType: vehicleType,
      );
      if (mergedMission.metadata.executionPolicy.turnMode !=
          _mission.metadata.executionPolicy.turnMode) {
        debugPrint(
          '📋 [MissionPlanning] 已从下载航点反推转弯模式: '
          '${mergedMission.metadata.executionPolicy.turnMode.name}',
        );
      }
      telemetryProvider.setMissionFromFc(mergedMission);

      _mpSetState(() {
        _mission = mergedMission;
        _selectedWaypointIndices.clear();
        // 如果任务列表中包含HOME点（seq=0），且坐标有效（非0,0），才更新界面HOME点
        // 飞控常将 seq=0 存为 (0,0)，若也更新会覆盖已有有效 HOME，导致右上角显示 0,0,0
        // 注意：从任务列表下载的坐标是WGS84，存储为WGS84（用于发送），显示时转换为GCJ-02
        // 用户已手改规划 HOME 时，仍更新航点列表但不覆盖 HOME，避免退出规划后跳回旧位置
        final fcHomeLat = homeLatitude;
        final fcHomeLon = homeLongitude;
        final homeFromFcValid = fcHomeLat != null &&
            fcHomeLon != null &&
            !(fcHomeLat == 0.0 && fcHomeLon == 0.0);
        if (homeFromFcValid && !_homeUserModified) {
          final oldPosition = _homePosition;
          final oldAltitude = _homeAltitude;
          _homePosition = LatLng(fcHomeLat, fcHomeLon);
          _homeAltitude = homeAltitude ?? 0.0;
          debugPrint('📋 [MissionPlanning] 任务已下载: ${mission.items.length}个航点');
          debugPrint(
              '   ✅ 已从任务列表更新HOME点（起始位置）: 纬度=${fcHomeLat.toStringAsFixed(6)}, 经度=${fcHomeLon.toStringAsFixed(6)}, 高度=${_homeAltitude.toStringAsFixed(1)}m');
          debugPrint(
              '   📍 HOME点已更新: 旧坐标(${oldPosition.latitude.toStringAsFixed(6)}, ${oldPosition.longitude.toStringAsFixed(6)}) -> 新坐标(${_homePosition.latitude.toStringAsFixed(6)}, ${_homePosition.longitude.toStringAsFixed(6)})');
          debugPrint(
              '   📍 HOME点高度已更新: ${oldAltitude.toStringAsFixed(1)}m -> ${_homeAltitude.toStringAsFixed(1)}m');
        } else if (homeFromFcValid && _homeUserModified) {
          debugPrint('📋 [MissionPlanning] 任务已下载: ${mission.items.length}个航点');
          debugPrint(
              '   ℹ️ 用户已手改规划 HOME，保留当前坐标，跳过飞控 seq=0 覆盖');
        } else if (homeLatitude != null &&
            homeLongitude != null &&
            homeLatitude == 0.0 &&
            homeLongitude == 0.0) {
          debugPrint('📋 [MissionPlanning] 任务已下载: ${mission.items.length}个航点');
          debugPrint('   ⚠️ 任务 seq=0 坐标为 (0,0)，已忽略，保留当前HOME点不变');
        } else {
          debugPrint('📋 [MissionPlanning] 任务已下载: ${mission.items.length}个航点');
          debugPrint(
              '   ⚠️ HOME点坐标为null: homeLatitude=$homeLatitude, homeLongitude=$homeLongitude');
          debugPrint('   ⚠️ 任务列表中未包含HOME点（seq=0），保持当前HOME点不变');
        }
      });
      // 仅当本次更新了 HOME 时才保存到本地并同步到主界面
      if (homeLatitude != null &&
          homeLongitude != null &&
          !(homeLatitude == 0.0 && homeLongitude == 0.0) &&
          !_homeUserModified) {
        _saveHomeToStorage();
        _syncHomeToProvider();
      }

      // 显示完成提示，包含航点数量（排除 seq=0 的 HOME，只统计实际航点）
      final waypointCount = mission.items.where((item) => item.seq != 0).length;
      final silent = _missionDownloadSilent;
      _missionDownloadSilent = false;
      if (!silent && mounted) {
        final localizations = AppLocalizations.of(context)!;
        if (waypointCount == 0) {
          CustomAlert.showInfo(
            context,
            _tm(AppText.ui('飞控无航点任务'), 'No mission on flight controller'),
            duration: const Duration(seconds: 2),
          );
        } else {
          CustomAlert.showSuccess(
            context,
            localizations.missionDownloadComplete(waypointCount),
          );
          _centerOnDownloadedMission(mission);
        }
      }

      // 保存到StorageService，用于在航点列表中显示
      _saveMissionToStorage();
    };

    _missionService.onError = (message) {
      _missionDownloadSilent = false;
      if (!mounted || !_isAppInForeground) return;
      // 显示详细的错误信息，持续时间稍长以便用户阅读
      CustomAlert.showError(context, message,
          duration: const Duration(seconds: 5));
    };

    // 不再每个航点都提示，只在下载完成或失败时提示
    _missionService.onDownloadProgress = (current, total) {
      if (!mounted || !_isAppInForeground) return;
      _mpSetState(() {
        _downloadProgressCurrent = current;
        _downloadProgressTotal = total;
      });
    };

    _missionService.onUploadProgress = (current, total) {
      if (!mounted || !_isAppInForeground) return;
      _mpSetState(() {
        _uploadProgressCurrent = current;
        _uploadProgressTotal = total;
      });
    };
  }

  /// 初始化地图
  /// 安全地移动地图：FlutterMap 首帧尚未完成时其内部 MapController 未附着，
  /// 直接调用 move 会抛 LateInitializationError。此处兜底忽略，由后续状态变化再定位。
  void _safeMapMove(LatLng center, double zoom) {
    try {
      widget.mapController.move(center, zoom);
    } catch (e) {
      debugPrint('⚠️ [任务地图] move 跳过（地图控制器未就绪）: $e');
    }
  }

  Future<void> _initializeMap() async {
    final telemetry =
        Provider.of<TelemetryProvider>(context, listen: false).telemetryData;

    LatLng targetLocation;

    // 优先使用飞控GPS位置（需要转换为地图坐标系显示）
    if (telemetry.satellitesVisible > 0 &&
        telemetry.latitude != 0 &&
        telemetry.longitude != 0) {
      targetLocation =
          _smartConvertWgs84ForMap(telemetry.latitude, telemetry.longitude);
      // 有飞控GPS数据，立即显示地图
      _mpSetState(() {
        _mapCenter = targetLocation;
        _isMapInitialized = true;
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _safeMapMove(targetLocation, 15.0);
        }
      });
      return;
    }

    // 没有飞控GPS数据，先显示默认位置，然后在后台尝试获取手机定位
    targetLocation = const LatLng(39.9042, 116.4074); // 默认北京
    _mpSetState(() {
      _mapCenter = targetLocation;
      _isMapInitialized = true; // 先显示地图，避免长时间等待
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _safeMapMove(targetLocation, 15.0);
      }
    });

    // 在后台尝试获取手机定位（带超时）
    try {
      bool isMobile = false;
      try {
        isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
      } catch (e) {
        isMobile = false;
      }

      if (isMobile) {
        // 使用超时机制，避免长时间等待
        try {
          Future<void> restoreOrientationAfterGeolocator() async {
            if (widget.lockGroundStationLandscape) {
              await MobileOrientationHelper.lockLandscapeForGroundStation();
              return;
            }
            final view = WidgetsBinding.instance.platformDispatcher.views.first;
            final logicalShortestSide =
                view.physicalSize.shortestSide / view.devicePixelRatio;
            final storage = StorageService();
            if (!storage.isInitialized) {
              await storage.init();
            }
            final orientationMode = storage.getInterfaceOrientationMode();
            await OrientationPolicy.restoreDefaultForCurrentDevice(
              logicalShortestSide: logicalShortestSide,
              orientationMode: orientationMode,
            );
          }

          final locationTimeoutMessage =
              AppLocalizations.of(context)!.getLocationTimeout;
          await restoreOrientationAfterGeolocator();

          final position = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.medium, // 降低精度要求，加快获取速度
            timeLimit: const Duration(seconds: 3), // 3秒超时
          ).timeout(
            const Duration(seconds: 3),
            onTimeout: () {
              // 超时抛出异常，在catch中处理
              throw TimeoutException(
                  locationTimeoutMessage, const Duration(seconds: 3));
            },
          );

          await restoreOrientationAfterGeolocator();

          if (mounted) {
            // TODO: 暂时注释掉坐标转换代码，因为定位偏差太大
            // // 手机定位：Android返回WGS84，iOS在中国返回GCJ-02
            // // 为了统一处理，统一转换为GCJ-02（天地图、高德地图使用）
            // final converted = CoordinateConverter.wgs84ToGcj02(position.longitude, position.latitude);
            // final newLocation = LatLng(converted.latitude, converted.longitude);

            // 暂时直接使用原始坐标，不进行转换
            final newLocation = LatLng(position.latitude, position.longitude);
            _mpSetState(() {
              _mapCenter = newLocation;
            });
            widget.mapController.move(newLocation, 15.0);
          }
        } on TimeoutException {
          // 超时，继续使用默认位置
        } catch (e) {
          // 其他错误，继续使用默认位置
        }
      }
    } catch (e) {
      // 获取手机定位失败，继续使用默认位置
      // 不显示错误，因为已经显示了默认位置
    }
  }

  /// 智能坐标转换：根据地图源和坐标位置决定是否转换（显示时）
  ///
  /// [latitude] 纬度（WGS84，来自飞控/航点）
  /// [longitude] 经度（WGS84，来自飞控/航点）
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

    switch (widget.mapSource) {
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

    switch (widget.mapSource) {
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

  @override
  Widget build(BuildContext context) {
    final layout = MissionPlanningLayoutSpec.of(context);
    final rightPanelWidth = layout.rightPanelWidth();
    final rightInset = (_isRightPanelVisible && !layout.useOverlayRightDrawer)
        ? rightPanelWidth
        : 0.0;
    // 底部工具栏在 Stack 中绘于右侧面板之上：若此处 right 与 top 栏一样在 overlay 模式下为 0，
    // 会把左下角按键叠在航点列表上。右栏展开时始终为列表让出宽度（仅影响底部条，不改动顶栏全宽行为）。
    final bottomToolbarRightClearance =
        _isRightPanelVisible ? rightPanelWidth : 0.0;
    final showBottomToolbar = _isRightPanelVisible;
    if (!_isMapInitialized) {
      return const SizedBox.shrink();
    }
    if (!widget.showPlanningChrome) {
      return const SizedBox.shrink();
    }

    return PopScope(
      onPopInvoked: (didPop) {},
      child: Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.keyA, control: true):
              MissionSelectAllWaypointsIntent(),
          SingleActivator(LogicalKeyboardKey.keyA, meta: true):
              MissionSelectAllWaypointsIntent(),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            MissionSelectAllWaypointsIntent:
                CallbackAction<MissionSelectAllWaypointsIntent>(
              onInvoke: (_) {
                _selectAllMissionWaypoints();
                return null;
              },
            ),
          },
          child: Focus(
            focusNode: _missionPlanningFocusNode,
            autofocus: true,
            child: SizedBox.expand(
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  // 右侧面板：贴窗口底缘铺满高度（底部 HUD 多在左侧，右侧不留地图缝隙）
                  if (_isRightPanelVisible)
                    Positioned(
                      right: 0,
                      top: widget.topOverlayInset,
                      bottom: 0,
                      width: rightPanelWidth,
                      child: _buildRightPanel(),
                    ),

                  // 顶部工具栏（HUD 模式由遥测顶栏 + 右栏头承担，不再叠第二层白条）
                  if (!widget.useTelemetryHudChrome)
                    Positioned(
                      top: widget.topOverlayInset,
                      left: 0,
                      right: rightInset,
                      child: _buildTopToolbar(),
                    ),

                  if (_isTemplateEditorVisible)
                    Positioned(
                      top: widget.topOverlayInset +
                          (widget.useTelemetryHudChrome ? 8 : 58),
                      right: rightInset > 0 ? rightInset + 8 : 8,
                      child: MissionTemplateEditorPanel(
                        referenceCenter: _templateReferenceCenterMap(),
                        referencePoint: _templateReferencePoint,
                        onReferencePointChanged: (v) {
                          _mpSetState(() {
                            _templateReferencePoint = v;
                          });
                        },
                        onPreviewChanged: _onTemplatePreviewChanged,
                        onGeneratePressed: _onTemplateGeneratePressed,
                        onCancelPressed: _toggleTemplateEditor,
                      ),
                    ),

                  // 底部任务工具栏：仅在与右侧航点列表展开时显示（收起列表时隐藏，避免遮挡地图）
                  if (showBottomToolbar)
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: bottomToolbarRightClearance,
                      child: Padding(
                        padding: EdgeInsets.only(
                          bottom: MediaQuery.viewPaddingOf(context).bottom,
                        ),
                        child: _buildBottomToolbar(),
                      ),
                    ),

                  if (_isDrawingArea && _surveyPolygon.isNotEmpty)
                    Positioned(
                      bottom: MediaQuery.viewPaddingOf(context).bottom + 76,
                      left: 12,
                      child: _buildDrawingAreaControls(),
                    ),

                  if (_isDrawingGeofence && _geofencePolygon.length >= 3)
                    Positioned(
                      bottom: MediaQuery.viewPaddingOf(context).bottom + 76,
                      left: 12,
                      child: IgnorePointer(
                        child: _buildGeofenceFinishBubble(),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 构建顶部工具栏
  Widget _buildTopToolbar() {
    final hudChrome = widget.useTelemetryHudChrome;
    if (hudChrome) {
      TelemetryHudTheme.applyBrightness(Theme.of(context).brightness);
    }
    final glass = FrostedGlassTheme.of(context);
    final toolbarBody = Row(
      children: [
        if (hudChrome) ...[
          Text(
            AppLocalizations.of(context)!.missionPlanning,
            style: TextStyle(
              color: TelemetryHudTheme.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
        ] else
          const Spacer(),
        _buildMissionToolbarIconButton(
          hudChrome: hudChrome,
          glass: glass,
          icon: Icons.map,
          tooltip: AppLocalizations.of(context)!.mapSettings,
          onPressed: _showMapSettings,
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: _isRightPanelVisible
              ? _tm(AppText.ui('收回任务规划面板'), 'Collapse mission planning panel')
              : _tm(AppText.ui('弹出任务规划面板'), 'Expand mission planning panel'),
          child: _buildMissionToolbarIconButton(
            hudChrome: hudChrome,
            glass: glass,
            icon:
                _isRightPanelVisible ? Icons.chevron_right : Icons.chevron_left,
            onPressed: () {
              final newVisibility = !_isRightPanelVisible;
              _mpSetState(() {
                _isRightPanelVisible = newVisibility;
              });
              widget.onWaypointSidePanelVisibilityChanged?.call(newVisibility);
              if (!newVisibility) {
                widget.onBack?.call();
              }
            },
          ),
        ),
      ],
    );

    if (!hudChrome) {
      return FrostedGlassContainer(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        showBorder: true,
        borderColor: glass.panelBorder.withValues(alpha: 0.8),
        backgroundColor: glass.buttonBackground,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: toolbarBody,
      );
    }

    return FrostedGlassContainer(
      borderRadius: BorderRadius.zero,
      backgroundColor: glass.panelBackground,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: TelemetryHudTheme.chipBorder.withValues(alpha: 0.65),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: toolbarBody,
        ),
      ),
    );
  }

  Widget _buildMissionToolbarIconButton({
    required bool hudChrome,
    required FrostedGlassTheme glass,
    required IconData icon,
    required VoidCallback onPressed,
    String? tooltip,
  }) {
    if (hudChrome) {
      final button = Material(
        color: glass.buttonBackground,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: TelemetryHudTheme.chipBorder.withValues(alpha: 0.75),
              ),
            ),
            child: Icon(icon, color: TelemetryHudTheme.textPrimary, size: 22),
          ),
        ),
      );
      if (tooltip != null && tooltip.isNotEmpty) {
        return Tooltip(message: tooltip, child: button);
      }
      return button;
    }
    return _buildIconButtonWithBackground(
      icon: icon,
      tooltip: tooltip,
      onPressed: onPressed,
    );
  }

  /// 构建带透明黑背景的图标按钮
  Widget _buildIconButtonWithBackground({
    required IconData icon,
    required VoidCallback onPressed,
    String? tooltip,
  }) {
    final glass = FrostedGlassTheme.of(context);
    final button = FrostedGlassButtonBackground(
      radius: AgcRadius.sm,
      padding: const EdgeInsets.all(8),
      onTap: onPressed,
      child: Icon(icon, color: glass.iconColor, size: 24),
    );

    if (tooltip != null && tooltip.isNotEmpty) {
      return Tooltip(
        message: tooltip,
        child: button,
      );
    }
    return button;
  }

  /// 主界面关闭「跟随飞机」时同步（SITL 任务面板已移除，保留 API 兼容）。
  void setSitlMapFollow(bool follow) {}

  Future<void> _ensureSitlLauncherSettingsLoaded() async {
    if (_sitlLauncherSettingsLoaded) return;
    final s = await SitlLauncherService.instance.loadSettings();
    if (!mounted) return;
    _sitlArdupilotPathController.text = s['ardupilotRoot'] as String? ?? '';
    final profileName =
        s['profile'] as String? ?? SitlVehicleProfile.defaultProfile.id;
    _sitlVehicleProfile = SitlVehicleProfile.resolveForUi(profileName);
    _sitlLauncherSettingsLoaded = true;
  }

  Future<bool> _prepareDisconnectForSitl() async {
    final cs = ConnectionService();
    if (!cs.isConnected) return true;

    if (isPhysicalFcConnection(cs.currentType)) {
      final l10n = AppLocalizations.of(context)!;
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(_tm(AppText.tr('断开真机连接', 'Disconnect the real aircraft'), 'Disconnect real vehicle')),
          content: Text(
            _tm(
              AppText.ui('启动 SITL 前需断开当前物理链路（USB/蓝牙/4G 等），避免遥测与命令发到真机。是否继续？'),
              'SITL requires disconnecting the physical link (USB/BT/4G) so commands go to the simulator. Continue?',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.confirm),
            ),
          ],
        ),
      );
      if (proceed != true) return false;
    }

    await SitlLauncherService.instance.disconnectForSitl(cs);
    return true;
  }

  Future<void> _startLocalSitl({required bool connectAfter}) async {
    if (!await _prepareDisconnectForSitl()) return;
    await _ensureSitlLauncherSettingsLoaded();
    final launcher = SitlLauncherService.instance;
    final path = _sitlArdupilotPathController.text.trim();
    if (path.isNotEmpty) {
      await launcher.saveSettings(ardupilotRoot: path);
    }
    final ok = connectAfter
        ? await launcher.startAndConnect(
            ConnectionService(),
            ardupilotRootOverride: path.isEmpty ? null : path,
            profile: _sitlVehicleProfile,
            home: SitlHomeLocation(
              latitude: _homePosition.latitude,
              longitude: _homePosition.longitude,
              altitudeM: _homeAltitude,
            ),
          )
        : await launcher.start(
            ardupilotRootOverride: path.isEmpty ? null : path,
            profile: _sitlVehicleProfile,
          );
    if (!mounted) return;
    if (ok) {
      CustomAlert.showSuccess(
        context,
        connectAfter
            ? _tm(AppText.ui('SITL 已启动并连接 TCP 5760'), 'SITL started; connected TCP 5760')
            : _tm(AppText.ui('SITL 进程已启动'), 'SITL process started'),
      );
    } else {
      CustomAlert.showError(
        context,
        launcher.lastError ?? _tm(AppText.ui('SITL 启动失败'), 'Failed to start SITL'),
      );
    }
  }

  Future<void> _stopLocalSitl() async {
    await SitlLauncherService.instance.stop();
    if (!mounted) return;
    CustomAlert.showInfo(
      context,
      _tm(AppText.ui('SITL 已停止'), 'SITL stopped'),
      duration: const Duration(seconds: 2),
    );
  }

  /// 打开 SITL 任务仿真配置面板（供 Hub「模拟飞行」深链等入口调用）。
  void showSitlMissionSheet() {
    unawaited(_ensureSitlLauncherSettingsLoaded());
    showAgcCenterSheet<void>(
      context: context,
      backgroundTransparent: true,
      builder: (ctx) {
        final glass = FrostedGlassTheme.of(ctx);
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final launcher = SitlLauncherService.instance;
        return ListenableBuilder(
          listenable: launcher,
          builder: (ctx, _) {
            final localLaunch = SitlLauncherService.supportsLocalLaunch;
            return StatefulBuilder(
              builder: (ctx, setModal) {
                return Material(
                  color: isDark ? const Color(0xFF2A2A2A) : Colors.white,
                  borderRadius: BorderRadius.circular(AgcRadius.md),
                  clipBehavior: Clip.antiAlias,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _tm(AppText.ui('SITL 任务仿真'), 'SITL Mission'),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: glass.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (localLaunch) ...[
                          Text(
                            launcher.isRunning
                                ? _tm(AppText.ui('SITL 进程：运行中'), 'SITL process: running')
                                : _tm(AppText.ui('SITL 进程：未启动'), 'SITL process: stopped'),
                            style: TextStyle(
                              color: launcher.isRunning
                                  ? Colors.green
                                  : glass.textSecondary,
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _sitlArdupilotPathController,
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: _tm(
                                AppText.ui('SITL 目录（可选，留空自动检测）'),
                                'SITL folder (optional, auto-detect)',
                              ),
                              hintText: _tm(
                                AppText.ui('留空或 D:\\ardupilot；Mission Planner 用户无需填安装目录'),
                                'Empty or D:\\ardupilot; MP users: leave blank',
                              ),
                              filled: true,
                              fillColor: isDark
                                  ? const Color(0xFF1E1E1E)
                                  : Colors.grey.shade100,
                            ),
                            onChanged: (_) => setModal(() {}),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            decoration: InputDecoration(
                              isDense: true,
                              prefixIcon: const Icon(Icons.search, size: 20),
                              labelText: _tm(AppText.tr('搜索机型', 'Search frame type'), 'Search vehicle'),
                              hintText: _tm(
                                '${AppText.ui('按名称或 frame 过滤（共 ')}${SitlVehicleProfile.uiOrder.length}${AppText.ui(' 种）')}',
                                'Filter by name or frame (${SitlVehicleProfile.uiOrder.length} total)',
                              ),
                              filled: true,
                              fillColor: isDark
                                  ? const Color(0xFF1E1E1E)
                                  : Colors.grey.shade100,
                            ),
                            onChanged: (q) => setModal(
                              () => _sitlVehicleSearchQuery =
                                  q.trim().toLowerCase(),
                            ),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<SitlVehicleProfile>(
                            value: _sitlVehicleProfile,
                            isExpanded: true,
                            dropdownColor:
                                AppTheme.dropdownMenuBackground(context),
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: _tm(AppText.tr('仿真机型', 'Simulated frame'), 'Sim vehicle'),
                              filled: true,
                              fillColor: isDark
                                  ? const Color(0xFF1E1E1E)
                                  : Colors.grey.shade100,
                            ),
                            items: SitlVehicleProfile.uiOrder
                                .where((p) {
                                  if (_sitlVehicleSearchQuery.isEmpty) {
                                    return true;
                                  }
                                  final locale = Localizations.localeOf(context)
                                      .toString();
                                  final label = p.label(locale).toLowerCase();
                                  final q = _sitlVehicleSearchQuery;
                                  return label.contains(q) ||
                                      p.frame.toLowerCase().contains(q) ||
                                      p.vehicle.toLowerCase().contains(q) ||
                                      p.id.toLowerCase().contains(q);
                                })
                                .map(
                                  (p) => DropdownMenuItem(
                                    value: p,
                                    child: Text(
                                      p.label(Localizations.localeOf(context)
                                          .toString()),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: launcher.isRunning
                                ? null
                                : (v) {
                                    if (v == null) return;
                                    _mpSetState(() => _sitlVehicleProfile = v);
                                    setModal(() {});
                                  },
                          ),
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            onPressed: launcher.isStarting || launcher.isRunning
                                ? null
                                : () async {
                                    await _startLocalSitl(connectAfter: true);
                                    setModal(() {});
                                  },
                            icon: launcher.isStarting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.rocket_launch, size: 20),
                            label: Text(
                              _tm(AppText.ui('启动 SITL 并连接'), 'Start SITL & connect'),
                            ),
                          ),
                          const SizedBox(height: 6),
                          OutlinedButton.icon(
                            onPressed: launcher.isRunning
                                ? () async {
                                    await _stopLocalSitl();
                                    setModal(() {});
                                  }
                                : null,
                            icon:
                                const Icon(Icons.power_settings_new, size: 18),
                            label: Text(_tm(AppText.tr('停止 SITL', 'Stop SITL'), 'Stop SITL')),
                          ),
                          if (launcher.lastError != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              launcher.lastError!,
                              style: TextStyle(
                                color: Colors.orange.shade800,
                                fontSize: 11,
                              ),
                            ),
                          ],
                          const Divider(height: 20),
                        ] else
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              _tm(
                                AppText.ui('当前平台请在 PC 上使用 SITL；移动端请外部启动后连接。'),
                                'Use desktop for local SITL; on mobile connect to an external SITL.',
                              ),
                              style: TextStyle(
                                color: glass.textSecondary,
                                fontSize: 11,
                              ),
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
      },
    );
  }

  /// 显示地图设置对话框
  void _showMapSettings() async {
    final layout = MissionPlanningLayoutSpec.of(context);
    final size = MediaQuery.sizeOf(context);
    MapSourceType? newMapSource;
    int? newMapLayerType;

    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            width: layout.mapSettingsDialogWidth(),
            constraints: BoxConstraints(maxHeight: size.height * 0.9),
            child: MapSettingsScreen(
              initialMapSource: widget.mapSource,
              initialMapLayerType: widget.mapLayerType,
              onMapSourceChanged: (MapSourceType source) {
                newMapSource = source;
              },
              onMapLayerTypeChanged: (int layerType) {
                newMapLayerType = layerType;
              },
              onBack: () {
                Navigator.of(dialogContext).pop();
              },
            ),
          ),
        );
      },
    );

    // 对话框关闭后同步主界面瓦片与存储（图源/图层由主界面持有）
    if (mounted && (newMapSource != null || newMapLayerType != null)) {
      final src = newMapSource ?? widget.mapSource;
      final lt = newMapLayerType != null
          ? (newMapLayerType! == 2 ? 1 : newMapLayerType!)
          : widget.mapLayerType;
      if (src != widget.mapSource || lt != widget.mapLayerType) {
        widget.onMainMapDisplayChanged?.call(src, lt);
      }
    }
  }

  /// 构建右侧面板
  Widget _buildRightPanel() {
    final glass = FrostedGlassTheme.of(context);
    final hudChrome = widget.useTelemetryHudChrome;
    if (hudChrome) {
      TelemetryHudTheme.applyBrightness(Theme.of(context).brightness);
    }
    return SizedBox.expand(
      child: MissionPlanningGlassPanel(
        margin: EdgeInsets.fromLTRB(4, hudChrome ? 0 : 4, 4, 0),
        borderRadius: AgcRadius.md,
        backgroundColor: glass.buttonBackground,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _missionPlanningFocusNode.requestFocus(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hudChrome) _buildHudMissionPanelHeader(),
              // 任务目标 ID（MLRS 等可手动设为 57/1，0=自动）
              _buildMissionTargetIdRow(),
              Divider(color: glass.dividerColor, height: 1),
              // 选择操作（放在 HOME 行上方）
              _buildMissionSelectionActionsRow(),
              Divider(color: glass.dividerColor, height: 1),
              // HOME点信息（固定在顶部）
              _buildHomePointInfo(),
              Divider(color: glass.dividerColor, height: 1),
              // 航点列表（占据剩余空间）
              Expanded(
                child: _buildWaypointList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// HUD 模式：控制项并入航点列表面板顶栏，避免遥测顶栏下再叠一条。
  Widget _buildHudMissionPanelHeader() {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: TelemetryHudTheme.chipBorder.withValues(alpha: 0.55),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Text(
                    AppLocalizations.of(context)!.missionPlanning,
                    style: TextStyle(
                      color: TelemetryHudTheme.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      _tm(AppText.ui('双击加点，长按拖动'), 'Double-tap to add, long-press to drag'),
                      style: TextStyle(
                        color: Color.lerp(
                            TelemetryHudTheme.textPrimary,
                            TelemetryHudTheme.labelMuted,
                            0.28),
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            _buildMissionToolbarIconButton(
              hudChrome: true,
              glass: FrostedGlassTheme.of(context),
              icon: Icons.map_outlined,
              tooltip: AppLocalizations.of(context)!.mapSettings,
              onPressed: _showMapSettings,
            ),
            const SizedBox(width: 4),
            Tooltip(
              message: _tm(AppText.ui('退出任务规划'), 'Exit mission planning'),
              child: _buildMissionToolbarIconButton(
                hudChrome: true,
                glass: FrostedGlassTheme.of(context),
                icon: Icons.chevron_right,
                onPressed: () {
                  _mpSetState(() => _isRightPanelVisible = false);
                  widget.onWaypointSidePanelVisibilityChanged?.call(false);
                  widget.onBack?.call();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 上传/下载按钮文案与状态（右栏选择行与底部工具栏共用）
  ({
    bool isUploading,
    bool isDownloading,
    String uploadingLabel,
    String downloadingLabel,
  }) _missionTransferUiState() {
    final l10n = AppLocalizations.of(context)!;
    final uploadState = _missionService.uploadState;
    final downloadState = _missionService.downloadState;
    final isUploading = uploadState == MissionTransferState.sending;
    final isDownloading = downloadState == MissionTransferState.requesting ||
        downloadState == MissionTransferState.receiving;
    final hasDownloadTotal = _downloadProgressTotal > 0;
    final downloadPercent = hasDownloadTotal
        ? ((_downloadProgressCurrent * 100) / _downloadProgressTotal)
            .clamp(0, 100)
            .round()
        : 0;
    final downloadingLabel = hasDownloadTotal
        ? '${l10n.downloading} '
            '$_downloadProgressCurrent/$_downloadProgressTotal ($downloadPercent%)'
        : '${l10n.downloading}...';
    final hasUploadTotal = _uploadProgressTotal > 0;
    final uploadPercent = hasUploadTotal
        ? ((_uploadProgressCurrent * 100) / _uploadProgressTotal)
            .clamp(0, 100)
            .round()
        : 0;
    final uploadingLabel = hasUploadTotal
        ? '${l10n.uploading} '
            '$_uploadProgressCurrent/$_uploadProgressTotal ($uploadPercent%)'
        : l10n.uploading;
    return (
      isUploading: isUploading,
      isDownloading: isDownloading,
      uploadingLabel: uploadingLabel,
      downloadingLabel: downloadingLabel,
    );
  }

  /// 构建选择操作行（全选/取消选择/上传/下载/清除）
  Widget _buildMissionSelectionActionsRow() {
    final glass = FrostedGlassTheme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final transfer = _missionTransferUiState();
    final textBtnStyle = TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      minimumSize: Size.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            TextButton(
              onPressed: _selectAllMissionWaypoints,
              style: textBtnStyle,
              child: Text(
                l10n.missionSelectAll,
                style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
              ),
            ),
            TextButton(
              onPressed: (_selectedWaypointIndices.isEmpty && !_isHomeSelected)
                  ? null
                  : _clearMissionWaypointSelection,
              style: textBtnStyle,
              child: Text(
                l10n.missionClearSelection,
                style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
              ),
            ),
            if (_selectedWaypointIndices.isNotEmpty)
              TextButton(
                onPressed: _showBatchEditSelectedWaypoints,
                style: textBtnStyle,
                child: Text(
                  _tm(AppText.ui('批量编辑'), 'Batch edit'),
                  style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
                ),
              ),
            GestureDetector(
              onLongPress: transfer.isUploading ? null : _testUploadMission,
              child: TextButton(
                onPressed: transfer.isUploading ? null : _uploadMission,
                style: textBtnStyle,
                child: Text(
                  transfer.isUploading ? transfer.uploadingLabel : l10n.upload,
                  style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
                ),
              ),
            ),
            TextButton(
              onPressed: transfer.isDownloading ? null : _downloadMission,
              style: textBtnStyle,
              child: Text(
                transfer.isDownloading
                    ? transfer.downloadingLabel
                    : l10n.download,
                style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
              ),
            ),
            TextButton(
              onPressed: _clearMission,
              style: textBtnStyle,
              child: Text(
                l10n.clear,
                style: const TextStyle(color: Colors.red, fontSize: AgcType.bodySmall),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建任务目标 ID 行（MLRS 等可手动指定 57/1，否则上传/下载可能无响应）
  Widget _buildMissionTargetIdRow() {
    final glass = FrostedGlassTheme.of(context);
    final storage = StorageService();
    final (ovSys, ovComp) = storage.getMissionTargetOverrides();
    final hasOverride = ovSys > 0 || ovComp > 0;
    final label = hasOverride
        ? _tm('${AppText.ui('任务目标: ')}${ovSys}${' / '}${ovComp}', 'Mission target: $ovSys / $ovComp')
        : _tm(AppText.ui('任务目标: 自动'), 'Mission target: Auto');
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showMissionTargetIdDialog(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.gps_fixed, color: glass.iconColor, size: 18),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
              ),
              if (hasOverride)
                Text(_tm('（MLRS）', ' (MLRS)'),
                    style: TextStyle(color: glass.textSecondary, fontSize: AgcType.micro)),
              const Spacer(),
              Icon(Icons.settings, color: glass.iconColor, size: 16),
            ],
          ),
        ),
      ),
    );
  }

  /// 弹出任务目标 ID 设置对话框（0=自动，MLRS 常用 57/1）；阶段三：支持从已见设备下拉选择
  Future<void> _showMissionTargetIdDialog(BuildContext context) async {
    final storage = StorageService();
    final (ovSys, ovComp) = storage.getMissionTargetOverrides();
    int sys = ovSys;
    int comp = ovComp;
    final glass = FrostedGlassTheme.of(context);
    final tp = Provider.of<TelemetryProvider>(context, listen: false);
    final known = tp.knownDeviceIds;
    String dropdownValue = sys > 0 || comp > 0 ? '${sys}_$comp' : '0_0';
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final options = <String>['0_0'];
            for (final e in known) {
              if (e.$1 > 0 || e.$2 > 0) options.add('${e.$1}_${e.$2}');
            }
            if (sys > 0 || comp > 0) {
              final key = '${sys}_$comp';
              if (!options.contains(key)) options.add(key);
            }
            if (!options.contains(dropdownValue)) dropdownValue = options.first;
            return AlertDialog(
              title: Text(_tm(AppText.tr('任务目标 ID', 'Mission target ID'), 'Mission Target ID')),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tm(
                          AppText.ui('上传/下载航点时使用的飞控系统 ID / 组件 ID。') +
                              AppText.ui('使用 MLRS 等设备时若一直无响应，请设为 57 / 1。0 表示自动从遥测获取。'),
                          'System ID / Component ID used for waypoint upload and download. '
                              'If devices such as MLRS keep timing out, set it to 57 / 1. '
                              'Use 0 to auto-detect from telemetry.'),
                      style:
                          TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                    ),
                    if (options.length > 1) ...[
                      const SizedBox(height: 12),
                      Text(_tm(AppText.tr('已发现设备', 'Devices found'), 'Seen Devices'),
                          style: TextStyle(
                              fontSize: AgcType.bodySmall, fontWeight: FontWeight.w500)),
                      const SizedBox(height: 4),
                      DropdownButtonFormField<String>(
                        value: dropdownValue,
                        dropdownColor: AppTheme.dropdownMenuBackground(context),
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        ),
                        items: options.map((key) {
                          final label = key == '0_0'
                              ? _tm(AppText.ui('自动（从遥测）'), 'Auto (from telemetry)')
                              : key.replaceFirst('_', ' / ');
                          return DropdownMenuItem(
                              value: key,
                              child: Text(label,
                                  style: const TextStyle(fontSize: 13)));
                        }).toList(),
                        onChanged: (v) {
                          if (v == null) return;
                          dropdownValue = v;
                          final parts = v.split('_');
                          if (parts.length == 2) {
                            sys = int.tryParse(parts[0]) ?? 0;
                            comp = int.tryParse(parts[1]) ?? 0;
                          }
                          setDialogState(() {});
                        },
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        SizedBox(
                            width: 80, child: Text(_tm(AppText.tr('系统 ID', 'System ID'), 'System ID'))),
                        SizedBox(
                          width: 80,
                          child: TextFormField(
                            key: ValueKey('sys$sys'),
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                                hintText: _tm(AppText.tr('0=自动', '0 = Auto'), '0=auto')),
                            initialValue: sys > 0 ? '$sys' : '',
                            onChanged: (v) => sys = int.tryParse(v) ?? 0,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                            width: 80,
                            child: Text(_tm(AppText.tr('组件 ID', 'Component ID'), 'Component ID'))),
                        SizedBox(
                          width: 80,
                          child: TextFormField(
                            key: ValueKey('comp$comp'),
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                                hintText: _tm(AppText.tr('0=自动', '0 = Auto'), '0=auto')),
                            initialValue: comp > 0 ? '$comp' : '',
                            onChanged: (v) => comp = int.tryParse(v) ?? 0,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () {
                            setDialogState(() {
                              sys = 57;
                              comp = 1;
                            });
                          },
                          child:
                              Text(_tm(AppText.tr('使用 57/1（MLRS）', 'Use 57/1 (MLRS)'), 'Use 57/1 for MLRS')),
                        ),
                        TextButton(
                          onPressed: () {
                            setDialogState(() {
                              sys = 0;
                              comp = 0;
                            });
                          },
                          child: Text(_tm(AppText.tr('重置为自动', 'Reset to auto'), 'Reset to Auto')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(_tm(AppText.tr('取消', 'Cancel'), 'Cancel')),
                ),
                FilledButton(
                  onPressed: () async {
                    final tp =
                        Provider.of<TelemetryProvider>(context, listen: false);
                    await tp.setMissionTargetOverride(sys, comp);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: Text(_tm(AppText.tr('确认', 'Confirm'), 'Confirm')),
                ),
              ],
            );
          },
        );
      },
    );
    if (mounted) setState(() {});
  }

  /// 构建工具栏按钮（透明黑高斯模糊背景）
  Widget _buildToolbarButton({
    required IconData? icon,
    required String label,
    required Color color,
    VoidCallback? onPressed,
    bool isLoading = false,
    bool compact = false,
  }) {
    final glass = FrostedGlassTheme.of(context);
    final ultra = MissionPlanningLayoutSpec.of(context).isCompactLandscape;
    final hPad = ultra ? 5.0 : (compact ? 6.0 : 10.0);
    final vPad = ultra ? 3.0 : (compact ? 4.0 : 8.0);
    final iconSize = ultra ? 13.0 : (compact ? 15.0 : 18.0);
    final fontSize = ultra ? 9.5 : (compact ? 10.5 : 12.0);
    final gap = ultra ? 3.0 : (compact ? 4.0 : 6.0);
    final indSize = ultra ? 11.0 : (compact ? 12.0 : 14.0);
    return FrostedGlassButtonBackground(
      radius: ultra ? 5 : (compact ? 6 : 8),
      padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
      onTap: onPressed,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLoading)
            SizedBox(
              width: indSize,
              height: indSize,
              child: CircularProgressIndicator(
                strokeWidth: ultra ? 1.5 : (compact ? 1.5 : 2),
                valueColor: AlwaysStoppedAnimation<Color>(glass.iconColor),
              ),
            )
          else if (icon != null)
            Icon(icon, color: glass.iconColor, size: iconSize),
          if (icon != null || isLoading) SizedBox(width: gap),
          Text(
            label,
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: fontSize,
              height: (compact || ultra) ? 1.1 : null,
            ),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ],
      ),
    );
  }

  /// 构建底部工具栏（整个屏幕底部）
  Widget _buildBottomToolbar() {
    final ultra = MissionPlanningLayoutSpec.of(context).isCompactLandscape;
    return Container(
      margin:
          EdgeInsets.fromLTRB(ultra ? 4 : 6, ultra ? 2 : 4, ultra ? 4 : 6, 0),
      child: _buildToolbar(),
    );
  }

  /// 构建工具栏（底部两行紧凑布局，过宽时整块横向滚动）
  Widget _buildToolbar() {
    final toolbarUltraCompact =
        MissionPlanningLayoutSpec.of(context).isCompactLandscape;
    return Container(
      padding: EdgeInsets.fromLTRB(
        toolbarUltraCompact ? 2 : 4,
        toolbarUltraCompact ? 2 : 4,
        toolbarUltraCompact ? 2 : 4,
        0,
      ),
      child: Builder(
        builder: (context) {
          final localizations = AppLocalizations.of(context)!;
          final ultra = toolbarUltraCompact;
          final gap = SizedBox(width: ultra ? 3 : 4);
          final rowGap = SizedBox(height: ultra ? 2 : 3);

          // 第一行：航点插入与几何变换（8）；第二行：绘制/测区/模板 + 传输与工具（8），避免首行过满。
          // 每行独立横向滚动，窄屏或与右侧列表并存时可滑动，不与列表抢宽度。
          final row1Children = <Widget>[
            _buildToolbarButton(
              icon: Icons.add_location,
              label: localizations.add,
              color: Colors.blue,
              compact: true,
              onPressed: () {
                final center = widget.mapController.camera.center;
                _addWaypointAt(center);
              },
            ),
            gap,
            _buildToolbarButton(
              icon: Icons.navigation,
              label: localizations.relativeWaypointTitle,
              color: Colors.cyan,
              compact: true,
              onPressed: _relativeWaypointFromToolbar,
            ),
            gap,
            _buildToolbarButton(
              icon: Icons.flight_takeoff,
              label:
                  _stripInsertPrefix(localizations.missionInsertTakeoffLoiter),
              color: Colors.green,
              compact: true,
              onPressed: widget.showPlanningChrome
                  ? () => _onInsertTakeoffLoiterFromToolbar()
                  : null,
            ),
            gap,
            _buildToolbarButton(
              icon: Icons.flight_land,
              label:
                  _stripInsertPrefix(localizations.missionInsertLandingLoiter),
              color: Colors.deepOrange,
              compact: true,
              onPressed: widget.showPlanningChrome
                  ? () => _onInsertLandingLoiterFromToolbar()
                  : null,
            ),
            gap,
            _buildToolbarButton(
              icon: Icons.alt_route,
              label: _stripInsertPrefix(
                  localizations.missionInsertFixedWingLandingPattern),
              color: Colors.brown,
              compact: true,
              onPressed: widget.showPlanningChrome
                  ? () => _onInsertFixedWingLandingPatternFromToolbar()
                  : null,
            ),
            gap,
            _buildToolbarButton(
              icon: Icons.rotate_right,
              label: localizations.missionRotateBaselineTitle,
              color: Colors.deepPurple,
              compact: true,
              onPressed: _rotateSelectedWaypoints,
            ),
            gap,
            _buildToolbarButton(
              icon: Icons.open_with,
              label: localizations.missionTranslateTitle,
              color: Colors.indigo,
              compact: true,
              onPressed: _translateSelectedWaypoints,
            ),
          ];

          final row2Children = <Widget>[
            _buildAltModeToolbarControls(localizations, ultra: ultra),
            gap,
            _buildToolbarButton(
              icon: _isDrawingArea ? Icons.check_circle : Icons.draw,
              label:
                  _isDrawingArea ? localizations.complete : localizations.draw,
              color: _isDrawingArea ? Colors.green : Colors.orange,
              compact: true,
              onPressed: _onDrawToolbarTap,
            ),
            gap,
            GestureDetector(
              onLongPress: (!_isDrawingGeofence && _geofencePolygon.isNotEmpty)
                  ? _clearGeofence
                  : null,
              child: _buildToolbarButton(
                icon: _isDrawingGeofence ? Icons.check_circle : Icons.security,
                label: _isDrawingGeofence
                    ? localizations.complete
                    : _tm(AppText.ui('电子围栏'), 'Geofence'),
                color: _isDrawingGeofence ? Colors.green : Colors.redAccent,
                compact: true,
                onPressed: _onGeofenceToolbarTap,
              ),
            ),
            gap,
            _buildToolbarButton(
              icon: Icons.grid_view_rounded,
              label: _tm(AppText.ui('模板'), 'Template'),
              color: Colors.lightBlue,
              compact: true,
              onPressed: _toggleTemplateEditor,
            ),
            gap,
            _buildToolbarButton(
              icon: Icons.save,
              label: localizations.save,
              color: Colors.teal,
              compact: true,
              onPressed: _saveMission,
            ),
            gap,
            _buildToolbarButton(
              icon: Icons.folder_open,
              label: localizations.load,
              color: Colors.indigo,
              compact: true,
              onPressed: _loadMission,
            ),
            gap,
            _buildToolbarButton(
              icon: Icons.tune,
              label: localizations.missionAdvancedSettings,
              color: Colors.blueGrey,
              compact: true,
              onPressed: _showMissionAdvancedSettings,
            ),
            gap,
            _buildToolbarButton(
              icon: Icons.hub_outlined,
              label: _tm(AppText.ui('任务仿真'), 'Mission Sim'),
              color: Colors.pinkAccent,
              compact: true,
              onPressed: showSitlMissionSheet,
            ),
          ];

          Widget scrollRow(List<Widget> children) {
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.hardEdge,
              physics: const ClampingScrollPhysics(),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: children,
              ),
            );
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              scrollRow(row1Children),
              rowGap,
              scrollRow(row2Children),
            ],
          );
        },
      ),
    );
  }

  /// 航点列表次要文字：毛玻璃浅底上 [textSecondary] 偏浅，向主色靠拢。
  Color _missionListDetailColor(FrostedGlassTheme glass) {
    return Color.lerp(glass.textPrimary, glass.textSecondary, 0.22)!;
  }

  /// 构建HOME点信息
  Widget _buildHomePointInfo() {
    final glass = FrostedGlassTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: 12, vertical: 8), // 降低垂直内边距：从12改为8
      decoration: BoxDecoration(
        color: _isHomeSelected
            ? Colors.orange.withOpacity(0.2)
            : Colors.transparent,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min, // Minimize高度
        children: [
          Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: Checkbox(
                  value: _isHomeSelected,
                  onChanged: (v) {
                    _mpSetState(() {
                      _isHomeSelected = v ?? false;
                    });
                  },
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.home,
                color: Colors.orange,
                size: 18, // 减小图标大小：从20改为18
              ),
              const SizedBox(width: 6), // 减小间距：从8改为6
              Text(
                _tm(AppText.ui('HOME点'), 'HOME'),
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 14, // 减小字体大小：从16改为14
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: Icon(Icons.edit,
                    color: glass.iconColor, size: 16), // 减小图标大小：从18改为16
                onPressed: _editHome,
                tooltip: AppLocalizations.of(context)!.editHomePoint,
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: Icon(Icons.center_focus_strong,
                    color: glass.iconColor, size: 16), // 减小图标大小：从18改为16
                onPressed: _centerOnHome,
                tooltip: AppLocalizations.of(context)!.centerDisplay,
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: Icon(Icons.my_location, color: glass.iconColor, size: 16),
                onPressed: _setHomeToMyLocation,
                tooltip: AppLocalizations.of(context)!.setHomeToMyLocation,
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: Icon(Icons.navigation, color: glass.iconColor, size: 16),
                onPressed: _relativeWaypointFromHome,
                tooltip:
                    AppLocalizations.of(context)!.relativeWaypointAddTooltip,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(
                '${localizations.latitude}: ${_homePosition.latitude.toStringAsFixed(6)}'
                '  |  ${localizations.longitude}: ${_homePosition.longitude.toStringAsFixed(6)}'
                '  |  ${localizations.absoluteAltitude}: ${_homeAltitude.toStringAsFixed(1)}m',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: _missionListDetailColor(glass), fontSize: 11),
              );
            },
          ),
        ],
      ),
    );
  }

  static const double _waypointRowActionExtent = 24.0;
  static const double _waypointRowActionIconSize = 13.0;

  /// 航点行右侧轻量操作区（避免 IconButton 在部分主题下仍占 ~48dp 导致窄面板溢出）。
  Widget _waypointRowActionCell({
    required FrostedGlassTheme glass,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    required String tooltip,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AgcRadius.xs),
          child: SizedBox(
            width: _waypointRowActionExtent,
            height: _waypointRowActionExtent,
            child: Center(
              child: Icon(icon, size: _waypointRowActionIconSize, color: color),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWaypointListItemTrailing({
    required MissionItem item,
    required int originalIndex,
    required FrostedGlassTheme glass,
    required AppLocalizations l10n,
    required bool compactPanel,
  }) {
    if (compactPanel) {
      return PopupMenuButton<String>(
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          padding: const EdgeInsets.all(2),
          minimumSize: const Size(28, 28),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        ),
        icon: Icon(Icons.more_vert, size: 17, color: glass.iconColor),
        onSelected: (value) {
          switch (value) {
            case 'rel':
              _relativeWaypointFromMissionItem(item);
            case 'edit':
              _editWaypoint(originalIndex);
            case 'del':
              _deleteWaypoint(originalIndex);
          }
        },
        itemBuilder: (ctx) => [
          PopupMenuItem<String>(
            value: 'rel',
            child: Row(
              children: [
                Icon(Icons.navigation, size: 18, color: glass.iconColor),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.relativeWaypointTitle)),
              ],
            ),
          ),
          PopupMenuItem<String>(
            value: 'edit',
            child: Row(
              children: [
                Icon(Icons.edit, size: 18, color: glass.iconColor),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.edit)),
              ],
            ),
          ),
          PopupMenuItem<String>(
            value: 'del',
            child: Row(
              children: [
                const Icon(Icons.delete, size: 18, color: Colors.red),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.delete)),
              ],
            ),
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _waypointRowActionCell(
          glass: glass,
          icon: Icons.navigation,
          color: glass.iconColor,
          onTap: () => _relativeWaypointFromMissionItem(item),
          tooltip: l10n.relativeWaypointAddTooltip,
        ),
        _waypointRowActionCell(
          glass: glass,
          icon: Icons.edit,
          color: glass.iconColor,
          onTap: () => _editWaypoint(originalIndex),
          tooltip: l10n.edit,
        ),
        _waypointRowActionCell(
          glass: glass,
          icon: Icons.delete,
          color: Colors.red,
          onTap: () => _deleteWaypoint(originalIndex),
          tooltip: l10n.delete,
        ),
      ],
    );
  }

  /// 航点排序手柄：触摸设备用 [ReorderableDragStartListener] 需可点区域；略收窄以省出列表宽度。
  Widget _buildWaypointDragHandle(FrostedGlassTheme glass) {
    final hint = _tm(AppText.ui('拖动排序'), 'Drag to reorder');
    final child = SizedBox(
      width: 30,
      height: 40,
      child: Center(
        child: Icon(
          Icons.drag_handle,
          size: 20,
          color: glass.textSecondary,
        ),
      ),
    );
    if (kIsWeb) {
      return Tooltip(message: hint, child: child);
    }
    return Semantics(
      button: true,
      label: hint,
      child: child,
    );
  }

  /// 构建航点列表
  Widget _buildWaypointList() {
    final glass = FrostedGlassTheme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final layoutSpec = MissionPlanningLayoutSpec.of(context);
    // 窄右栏时三枚 IconButton 易触发 ListTile 横向溢出，与 compact 相同策略用 ⋮ 菜单。
    final compactWaypointPanel =
        layoutSpec.isCompactLandscape || layoutSpec.rightPanelWidth() < 272.0;
    // 机载盘旋相关参数变化时刷新列表副标题（隐式半径 R=*）
    context.select<TelemetryProvider, int>((p) {
      final m = p.parameters;
      return Object.hash(
        m['LOITER_RADIUS'],
        m['WP_LOITER_RAD'],
        m['WPNAV_RADIUS'],
        m['Q_WP_RADIUS'],
      );
    });
    // 过滤掉HOME点（seq=0），只显示航点（从1开始）
    final waypointItems =
        _mission.items.where((item) => item.seq != 0).toList();

    if (waypointItems.isEmpty) {
      return Center(
        child: Text(
          l10n.noWaypoints,
          textAlign: TextAlign.center,
          style: TextStyle(color: glass.textSecondary),
        ),
      );
    }

    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(2, 4, 4, 4),
      buildDefaultDragHandles: false,
      itemCount: waypointItems.length,
      onReorder: _onWaypointListReorder,
      itemBuilder: (context, index) {
        final item = waypointItems[index];
        final originalIndex =
            missionItemIndexForNonHomeListPosition(_mission.items, index);
        if (originalIndex < 0) {
          return SizedBox.shrink(key: ValueKey<String>('wp-bad-$index'));
        }
        final isSelected = _selectedWaypointIndices.contains(originalIndex);

        return Material(
          key: ValueKey<String>('wp-$originalIndex-${item.seq}'),
          color: Colors.transparent,
          child: RepaintBoundary(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 使用即时拖拽手柄：Delayed+长按 在触摸屏上易与 Tooltip、列表滚动抢手势导致「拖不动」。
                  ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 0, top: 4, right: 2),
                      child: _buildWaypointDragHandle(glass),
                    ),
                  ),
                  Expanded(
                    child: Builder(
                      builder: (rowContext) {
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onSecondaryTapDown: (details) {
                            _showWaypointRowContextMenu(
                              rowContext,
                              details.globalPosition,
                              originalIndex,
                              item,
                            );
                          },
                          onLongPress: () {
                            final box =
                                rowContext.findRenderObject() as RenderBox?;
                            final pos = box != null
                                ? box.localToGlobal(Offset(
                                    box.size.width * 0.45,
                                    box.size.height * 0.5,
                                  ))
                                : Offset.zero;
                            _showWaypointRowContextMenu(
                                rowContext, pos, originalIndex, item);
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: glass.panelBorder,
                                width: 1,
                              ),
                            ),
                            child: ListTile(
                              dense: true,
                              visualDensity: const VisualDensity(
                                  horizontal: -2, vertical: -3),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 2, vertical: 0),
                              horizontalTitleGap: 4,
                              minLeadingWidth: 0,
                              leading: SizedBox(
                                width: 50,
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 18,
                                      child: Checkbox(
                                        value: isSelected,
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        visualDensity: VisualDensity.compact,
                                        onChanged: (v) {
                                          _mpSetState(() {
                                            if (v ?? false) {
                                              _selectedWaypointIndices
                                                  .add(originalIndex);
                                            } else {
                                              _selectedWaypointIndices
                                                  .remove(originalIndex);
                                            }
                                          });
                                        },
                                      ),
                                    ),
                                    CircleAvatar(
                                      radius: 11,
                                      backgroundColor: _isHomePoint(item)
                                          ? Colors.orange
                                          : (isSelected
                                              ? Colors.blue
                                              : Colors.cyan),
                                      child: Text(
                                        '${index + 1}', // 显示序号从1开始（不显示HOME点）
                                        style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onPrimary,
                                          fontSize: AgcType.micro,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              // 勿对指令名用默认 flex:1 的 Flexible，否则会与海拔各占 50% 宽，窄栏下「海拔高度」易被截成「…」。
                              title: Row(
                                children: [
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      _getCommandDisplayName(item, context),
                      style: TextStyle(
                          color: glass.textPrimary,
                          fontSize: AgcType.bodySmall,
                          fontWeight: FontWeight.w600),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      item.command == 178
                                          ? _changeSpeedListSummary(item, l10n)
                                          : MissionItemAltitudeDisplay
                                              .listRowText(
                                              item,
                                              l10n,
                                              homeAltitudeMsl: _homeAltitude,
                                            ),
                                      style: TextStyle(
                                          color: _missionListDetailColor(glass),
                                          fontSize: AgcType.micro,
                                          fontWeight: FontWeight.w500),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.start,
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Text(
                                _missionItemSubtitle(context, item, l10n),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: _missionListDetailColor(glass),
                                    fontSize: AgcType.micro,
                                    fontWeight: FontWeight.w500),
                              ),
                              trailing: _buildWaypointListItemTrailing(
                                item: item,
                                originalIndex: originalIndex,
                                glass: glass,
                                l10n: l10n,
                                compactPanel: compactWaypointPanel,
                              ),
                              onTap: () {
                                _mpSetState(() {
                                  if (_isControlOrMetaPressed()) {
                                    if (_selectedWaypointIndices
                                        .contains(originalIndex)) {
                                      _selectedWaypointIndices
                                          .remove(originalIndex);
                                    } else {
                                      _selectedWaypointIndices
                                          .add(originalIndex);
                                    }
                                  } else {
                                    _selectedWaypointIndices
                                      ..clear()
                                      ..add(originalIndex);
                                  }
                                });
                                _centerOnWaypoint(item);
                              },
                            ),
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
    );
  }

  /// DO_CHANGE_SPEED：无经纬度，[MissionItem.changeSpeed] 中 x/y/z 恒为 0。
  String _changeSpeedListSummary(MissionItem item, AppLocalizations l10n) {
    final type = item.param1.toInt();
    final speed = item.param2;
    final typeLabel = switch (type) {
      0 => l10n.airspeed,
      1 => l10n.groundSpeed,
      2 => l10n.climbSpeed,
      3 => l10n.descentSpeed,
      _ => '${l10n.changeSpeed} ($type)',
    };
    return '$typeLabel ${speed.toStringAsFixed(1)} m/s';
  }

  /// 航点列表副标题（返航无存储坐标，列表中显示为当前 HOME）
  String _missionItemSubtitle(
    BuildContext context,
    MissionItem item,
    AppLocalizations l10n,
  ) {
    if (item.command == 20) {
      return '${l10n.returnToLaunch} · ${_homePosition.latitude.toStringAsFixed(5)}, ${_homePosition.longitude.toStringAsFixed(5)}';
    }
    if (item.command == 177) {
      final t = item.param1.round();
      final r = item.param2.round();
      return '${l10n.jump} → #$t · ×$r';
    }
    if (item.command == 178) {
      return l10n.missionDoChangeSpeedNoGeoSubtitle;
    }
    return '${item.latitude.toStringAsFixed(5)}, ${item.longitude.toStringAsFixed(5)}';
  }

  /// 与 [WaypointEditDialog] / [MavlinkMissionCommandCatalog] 使用同一套中文名；
  /// 盘旋类额外展示半径，便于区分模板参数。
  String _getCommandDisplayName(MissionItem item, BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final baseName =
        MavlinkMissionCommandCatalog.labelFor(item.command, l10n.localeName);
    if (MissionLoiterPreviewGeometry.isLoiterCommand(item.command)) {
      final normalized = item.normalizeLegacyLoiterParams();
      final vehicleDefault = MissionLoiterPreviewGeometry
          .resolveVehicleDefaultLoiterRadiusMetersFromMap(
        Provider.of<TelemetryProvider>(context, listen: false).parameters,
      );
      final radius = MissionLoiterPreviewGeometry.radiusMeters(
        normalized,
        vehicleDefaultLoiterM: vehicleDefault,
      );
      final clockwise =
          MissionLoiterPreviewGeometry.loiterClockwise(normalized);
      final direction = clockwise
          ? l10n.missionLoiterClockwise
          : l10n.missionTemplateCounterClockwise;
      return '$baseName (R=${radius.toStringAsFixed(0)}m · $direction)';
    }
    return baseName;
  }

  /// 判断是否为HOME点
  bool _isHomePoint(MissionItem item) {
    return item.seq == 0;
  }

  void _onMapSingleTap(LatLng point) {
    if (_customPointPickMode != _CustomMissionPointPickMode.none) {
      final wgs84 =
          _smartConvertToWgs84ForStorage(point.latitude, point.longitude);
      final oldMeta = _mission.metadata;
      final newMetadata = switch (_customPointPickMode) {
        _CustomMissionPointPickMode.returnPoint => oldMeta.copyWith(
            customReturnLatitude: wgs84.latitude,
            customReturnLongitude: wgs84.longitude,
          ),
        _CustomMissionPointPickMode.startPoint => oldMeta.copyWith(
            customStartLatitude: wgs84.latitude,
            customStartLongitude: wgs84.longitude,
          ),
        _CustomMissionPointPickMode.none => oldMeta,
      };
      final pickedMode = _customPointPickMode;
      _mpSetState(() {
        _mission = Mission(
          items: _mission.items,
          currentSeq: _mission.currentSeq,
          metadata: newMetadata,
        );
        _customPointPickMode = _CustomMissionPointPickMode.none;
      });
      _saveMissionToStorage();
      final localizations = AppLocalizations.of(context)!;
      final label = pickedMode == _CustomMissionPointPickMode.returnPoint
          ? localizations.missionAdvancedReturnPoint
          : localizations.missionAdvancedStartPoint;
      CustomAlert.showSuccess(
        context,
        _tm('${label}${AppText.ui(' 已设置: ')}${wgs84.latitude.toStringAsFixed(6)}${', '}${wgs84.longitude.toStringAsFixed(6)}',
            '$label set: ${wgs84.latitude.toStringAsFixed(6)}, ${wgs84.longitude.toStringAsFixed(6)}'),
      );
      return;
    }

    if (_isDrawingArea) {
      _mpSetState(() {
        _surveyPolygon.add(point);
      });
      return;
    }

    if (_isDrawingGeofence) {
      _onGeofenceMapTap(point);
    }
  }

  /// 右侧列表拖拽排序（仅 seq≠0 航点；HOME 块保持在列表前部逻辑由 [Mission._updateSequences] 保证）。
  void _onWaypointListReorder(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex -= 1;
    _reorderWaypointNonHome(oldIndex, newIndex);
  }

  /// 重排右侧列表中的非 HOME 航点（支持拖拽与按钮上移/下移复用同一逻辑）。
  void _reorderWaypointNonHome(int fromIndex, int toIndex) {
    final list = List<MissionItem>.from(_mission.items);
    final homes = <MissionItem>[];
    final wps = <MissionItem>[];
    for (final e in list) {
      if (e.seq == 0) {
        homes.add(e);
      } else {
        wps.add(e);
      }
    }
    if (fromIndex < 0 || fromIndex >= wps.length) return;
    if (toIndex < 0 || toIndex >= wps.length) return;
    if (fromIndex == toIndex) return;

    final selectedSnapshots = _selectedWaypointIndices
        .where((i) => i >= 0 && i < list.length)
        .map((i) => list[i])
        .toList();

    final moved = wps.removeAt(fromIndex);
    wps.insert(toIndex, moved);
    final merged = [...homes, ...wps];

    _mpSetState(() {
      _mission = _missionWithPolicyTail(
        Mission(
          items: merged,
          currentSeq: _mission.currentSeq,
          metadata: _mission.metadata,
        ).normalizePlanningSequences(),
      );
      final next = _mission.items;
      _selectedWaypointIndices
        ..clear()
        ..addAll(
          selectedSnapshots.map((it) {
            for (var i = 0; i < next.length; i++) {
              final e = next[i];
              if (e.x == it.x &&
                  e.y == it.y &&
                  e.z == it.z &&
                  e.command == it.command &&
                  e.param1 == it.param1 &&
                  e.param2 == it.param2 &&
                  e.param3 == it.param3 &&
                  e.param4 == it.param4) {
                return i;
              }
            }
            return -1;
          }).where((i) => i >= 0),
        );
    });
    _saveMissionToStorage();
  }

  void _onMapDoubleTap(LatLng point) {
    if (!widget.showPlanningChrome || !_isRightPanelVisible) return;
    if (_customPointPickMode != _CustomMissionPointPickMode.none) return;
    if (_isTemplateEditorVisible) return;
    if (_isDrawingArea) {
      final localizations = AppLocalizations.of(context)!;
      if (_surveyPolygon.length < 3) {
        CustomAlert.showWarning(context, localizations.needAtLeast3Points);
        return;
      }
      _showSurveyPlanning();
      return;
    }
    if (_isDrawingGeofence) {
      _showGeofencePlanning();
      return;
    }
    _addWaypointAt(point);
  }

  MissionItem? _lastNavItemWithPosition() {
    for (var i = _mission.items.length - 1; i >= 0; i--) {
      final e = _mission.items[i];
      if (e.seq == 0) continue;
      if (e.x == 0 && e.y == 0) continue;
      final c = e.command;
      if (c == 16 ||
          c == 82 ||
          c == 22 ||
          c == 17 ||
          c == 18 ||
          c == 19 ||
          c == 31 ||
          c == 21) {
        return e;
      }
    }
    return null;
  }

  /// 最后一个带非零 x/y 的任务项（任意命令），用于新建 DO/条件项时的示意坐标。
  MissionItem? _lastMissionItemWithNonzeroXY() {
    for (var i = _mission.items.length - 1; i >= 0; i--) {
      final e = _mission.items[i];
      if (e.seq == 0) continue;
      if (e.x == 0 && e.y == 0) continue;
      return e;
    }
    return null;
  }

  double _storageReferenceAltitudeForNewMissionItem() {
    final last = _lastMissionItemWithNonzeroXY();
    return MissionAltitudePolicy.storageReferenceAltitudeM(
      defaultAltM: _missionDefaultAltM,
      lastWaypointAltM: last?.altitude,
    );
  }

  Future<void> _onInsertTakeoffLoiterFromToolbar() async {
    if (!widget.showPlanningChrome) return;
    final res = await showAgcCenterSheet<MissionTakeoffLandingSettings>(
      context: context,
      builder: (ctx) => MissionTakeoffLandingSettingsSheet(
        initial: _mission.metadata.takeoffLandingSettings,
        scope: MissionTakeoffLandingSheetScope.takeoff,
      ),
    );
    if (res == null || !mounted) return;
    final home = LatLng(_homePosition.latitude, _homePosition.longitude);
    final block = MissionLoiterTemplates.takeoffLoiterAtMissionStart(
      homeWgs84: home,
      settings: res,
    );
    _mpSetState(() {
      _mission = Mission(
        items: [...block, ..._mission.items],
        currentSeq: _mission.currentSeq,
        metadata: _mission.metadata.copyWith(takeoffLandingSettings: res),
      ).normalizePlanningSequences();
    });
    await _saveMissionToStorage();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    CustomAlert.showSuccess(
      context,
      l10n.missionLoiterTemplateInserted(l10n.missionInsertTakeoffLoiter),
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _onInsertLandingLoiterFromToolbar() async {
    if (!widget.showPlanningChrome) return;
    final res = await showAgcCenterSheet<MissionTakeoffLandingSettings>(
      context: context,
      builder: (ctx) => MissionTakeoffLandingSettingsSheet(
        initial: _mission.metadata.takeoffLandingSettings,
        scope: MissionTakeoffLandingSheetScope.landing,
      ),
    );
    if (res == null || !mounted) return;
    final ref = _lastNavItemWithPosition();
    final refLat = ref?.latitude ?? _homePosition.latitude;
    final refLon = ref?.longitude ?? _homePosition.longitude;
    final landHome = LatLng(_homePosition.latitude, _homePosition.longitude);
    final block = MissionLoiterTemplates.landingLoiterThenLand(
      referenceNavWgs84: LatLng(refLat, refLon),
      landWgs84: landHome,
      settings: res,
    );
    _mpSetState(() {
      final m = _mission.addItems(block).normalizePlanningSequences();
      _mission = Mission(
        items: m.items,
        currentSeq: m.currentSeq,
        metadata: m.metadata.copyWith(takeoffLandingSettings: res),
      );
    });
    await _saveMissionToStorage();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    CustomAlert.showSuccess(
      context,
      l10n.missionLoiterTemplateInserted(l10n.missionInsertLandingLoiter),
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _onInsertFixedWingLandingPatternFromToolbar() async {
    if (!widget.showPlanningChrome) return;
    final tl = _mission.metadata.takeoffLandingSettings;
    final ref = _lastNavItemWithPosition();
    final refLat = ref?.latitude ?? _homePosition.latitude;
    final refLon = ref?.longitude ?? _homePosition.longitude;
    final referenceNav = LatLng(refLat, refLon);
    final landHome = LatLng(_homePosition.latitude, _homePosition.longitude);
    final initialLand =
        (tl.landingLatitude != null && tl.landingLongitude != null)
            ? LatLng(tl.landingLatitude!, tl.landingLongitude!)
            : MissionFixedWingLandingPattern.defaultLandFromLoiter(
                referenceNav,
                landHome,
              );
    const dBearing = Distance();
    final initialBearing =
        dBearing.as(LengthUnit.Meter, referenceNav, initialLand) < 5.0
            ? 0.0
            : dBearing.bearing(referenceNav, initialLand);

    final res = await showAgcCenterSheet<FixedWingLandingPatternSheetResult>(
      context: context,
      builder: (ctx) => FixedWingLandingPatternSheet(
        initialLandWgs84: initialLand,
        initialFinalApproachBearingDeg: initialBearing,
        settings: tl,
      ),
    );
    if (res == null || !mounted) return;
    final block = MissionFixedWingLandingPattern.buildSequence(
      landWgs84: res.landWgs84,
      finalApproachBearingDeg: res.finalApproachBearingDeg,
      distanceLandToApproachM: res.distanceLandToApproachM,
      distanceApproachToPreApproachM: res.distanceApproachToPreApproachM,
      loiterAltitudeM: res.loiterAltitudeM,
      loiterRadiusM: res.loiterRadiusM,
      loiterClockwise: res.loiterClockwise,
      landAbortAltitudeM: res.landAbortAltitudeM,
      headingRequired: res.headingRequired,
      xtrack: res.xtrack,
      addPreApproachLoiter: res.addPreApproachLoiter,
      distancePreApproachToHoldM: res.distancePreApproachToHoldM,
      preLoiterTurns: res.preLoiterTurns,
      preLoiterAltitudeM: res.preLoiterAltitudeM,
    );
    _mpSetState(() {
      _mission = _mission.addItems(block).normalizePlanningSequences();
      final preIdx = _mission.items.indexWhere(
        (it) =>
            it.seq != 0 &&
            it.command == 16 &&
            MapGeometryLimits.isValidCoordinate(it.latitude, it.longitude),
      );
      if (preIdx >= 0) {
        _selectedWaypointIndices
          ..clear()
          ..add(preIdx);
      }
    });
    _scheduleMapLayersInvalidated();
    await _saveMissionToStorage();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    CustomAlert.showSuccess(
      context,
      l10n.missionLoiterTemplateInserted(
          l10n.missionInsertFixedWingLandingPattern),
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _insertWaypointAtMissionIndex(
      int insertMissionIndex, LatLng mapPoint) async {
    if (!widget.showPlanningChrome) return;
    if (insertMissionIndex < 0 || insertMissionIndex > _mission.items.length)
      return;
    final wgs84Point =
        _smartConvertToWgs84ForStorage(mapPoint.latitude, mapPoint.longitude);
    final item = await showDialog<MissionItem>(
      context: context,
      builder: (context) => WaypointEditDialog(
        initialPosition: wgs84Point,
        storageReferenceWgs84: wgs84Point,
        storageReferenceAltitudeMeters:
            _storageReferenceAltitudeForNewMissionItem(),
        missionAltMode: _missionAltMode,
        defaultWaypointAltitudeM: _missionDefaultAltM,
      ),
    );
    if (item != null) {
      _mpSetState(() {
        _mission = _missionWithPolicyTail(
          _mission.insertItem(insertMissionIndex, item),
        );
      });
      _saveMissionToStorage();
    }
  }

  /// 在指定位置添加航点
  /// 注意：从地图获取的坐标是GCJ-02，但航点需要存储WGS84坐标（用于发送给飞控）
  /// 所以在保存航点之前，需要将坐标从GCJ-02转换为WGS84
  Future<void> _addWaypointAt(LatLng point) async {
    if (_isDrawingArea || _isDrawingGeofence) return;
    // 注意：point是从地图获取的坐标，可能是GCJ-02（中国境内）或WGS84（中国境外）
    // 需要转换为WGS84后传递给WaypointEditDialog
    final wgs84Point =
        _smartConvertToWgs84ForStorage(point.latitude, point.longitude);

    final item = await showDialog<MissionItem>(
      context: context,
      builder: (context) => WaypointEditDialog(
        initialPosition: wgs84Point,
        storageReferenceWgs84: wgs84Point,
        storageReferenceAltitudeMeters:
            _storageReferenceAltitudeForNewMissionItem(),
        missionAltMode: _missionAltMode,
        defaultWaypointAltitudeM: _missionDefaultAltM,
      ),
    );

    if (item != null) {
      _mpSetState(() {
        // 航点从1开始编号（HOME点占用seq=0，不在列表中显示）
        // 过滤掉HOME点（seq=0），计算实际航点数量
        final waypointItems =
            _mission.items.where((item) => item.seq != 0).toList();
        final newSeq = waypointItems.isEmpty ? 1 : waypointItems.length + 1;
        // 注意：item中的坐标应该是WGS84（从WaypointEditDialog返回的）
        // 但WaypointEditDialog可能直接使用initialPosition，所以需要确保是WGS84
        _mission = _missionWithPolicyTail(
          _mission.addItem(item.copyWith(seq: newSeq)),
        );
        debugPrint(
            '📋 [MissionPlanning] 添加航点: 新序号=$newSeq, 总航点数=${waypointItems.length + 1}');
      });
      _saveMissionToStorage();
    }
  }

  /// 从 HOME 为参考，按真北方位角与水平距离添加下一航点
  Future<void> _relativeWaypointFromHome() async {
    final l10n = AppLocalizations.of(context)!;
    final res = await showDialog<RelativeWaypointInputResult>(
      context: context,
      builder: (ctx) => RelativeWaypointInputDialog(
        fixedOriginWgs84: _homePosition,
        fixedDefaultAltitude: _defaultNewWaypointAltitudeM(),
        l10n: l10n,
      ),
    );
    if (res != null && mounted) await _completeRelativeWaypointFlow(res);
  }

  /// 以某一任务项为参考，按方位与距离添加航点
  Future<void> _relativeWaypointFromMissionItem(MissionItem refItem) async {
    final l10n = AppLocalizations.of(context)!;
    final res = await showDialog<RelativeWaypointInputResult>(
      context: context,
      builder: (ctx) => RelativeWaypointInputDialog(
        fixedOriginWgs84: LatLng(refItem.latitude, refItem.longitude),
        fixedDefaultAltitude: _defaultNewWaypointAltitudeM(),
        l10n: l10n,
      ),
    );
    if (res != null && mounted) await _completeRelativeWaypointFlow(res);
  }

  /// 底部工具栏：可选参考点（HOME / 当前选中 / 最后一个航点）
  Future<void> _relativeWaypointFromToolbar() async {
    final l10n = AppLocalizations.of(context)!;
    final res = await showDialog<RelativeWaypointInputResult>(
      context: context,
      builder: (ctx) => RelativeWaypointInputDialog(
        homeWgs84: _homePosition,
        homeAltitude: _homeAltitude,
        missionItems: _mission.items,
        selectedMissionIndex: _selectedWaypointIndices.length == 1
            ? _selectedWaypointIndices.first
            : null,
        missionDefaultAltM: _missionDefaultAltM,
        l10n: l10n,
      ),
    );
    if (res != null && mounted) await _completeRelativeWaypointFlow(res);
  }

  Future<void> _completeRelativeWaypointFlow(
      RelativeWaypointInputResult r) async {
    if (!mounted) return;
    final dest = GeoBearingOffset.offsetWgs84(
      r.originWgs84,
      r.bearingDegrees,
      r.distanceMeters,
    );
    final item = await showDialog<MissionItem>(
      context: context,
      builder: (context) => WaypointEditDialog(
        initialPosition: dest,
        storageReferenceWgs84: dest,
        storageReferenceAltitudeMeters: _defaultNewWaypointAltitudeM(),
        missionAltMode: _missionAltMode,
        defaultWaypointAltitudeM: _missionDefaultAltM,
      ),
    );
    if (item != null && mounted) {
      _mpSetState(() {
        final waypointItems = _mission.items.where((i) => i.seq != 0).toList();
        final newSeq = waypointItems.isEmpty ? 1 : waypointItems.length + 1;
        _mission = _missionWithPolicyTail(
          _mission.addItem(item.copyWith(seq: newSeq)),
        );
      });
      _saveMissionToStorage();
    }
  }

  /// 航点单击：与列表一致，更新多选/单选（拖动由长按或拖动手势开始）。
  void _onWaypointTap(int index) {
    _mpSetState(() {
      if (_isControlOrMetaPressed()) {
        if (_selectedWaypointIndices.contains(index)) {
          _selectedWaypointIndices.remove(index);
        } else {
          _selectedWaypointIndices.add(index);
        }
      } else {
        _selectedWaypointIndices
          ..clear()
          ..add(index);
      }
      _isHomeSelected = false;
    });
  }

  /// 航点长按：由图层 [MissionMapEmbeddedLayers._beginWaypointDrag] 处理拖动。
  void _onWaypointLongPress(int _) {}

  /// 拖动预览由地图图层本地维护；松手时由 [_onWaypointDragEnd] 写回任务。
  void _onWaypointDragUpdate(
    int index, // ignore: unused_parameter
    LatLng newPosition, // ignore: unused_parameter
  ) {}

  /// 航点拖动结束事件
  /// 注意：从地图拖动获取的坐标是GCJ-02，需要转换为WGS84后存储
  void _onWaypointDragEnd(int index, LatLng newPosition) {
    _mpSetState(() {
      final item = _mission.items[index];
      // 将地图坐标（GCJ-02）转换为WGS84存储
      final wgs84Position = _smartConvertToWgs84ForStorage(
          newPosition.latitude, newPosition.longitude);
      // 注意：x是纬度，y是经度（MAVLink MISSION_ITEM_INT的约定）
      final newX = (wgs84Position.latitude * 1e7).round(); // x是纬度
      final newY = (wgs84Position.longitude * 1e7).round(); // y是经度

      _mission = _mission.updateItem(
        index,
        item.copyWith(
          x: newX,
          y: newY,
        ),
      );
    });
    // 保存到StorageService，用于在航点列表中显示
    _saveMissionToStorage(debounced: true);
  }

  /// HOME 单击：仅选中；拖动由长按或拖动手势开始。
  void _onHomeTap() {
    _mpSetState(() {
      _isHomeSelected = true;
      _selectedWaypointIndices.clear();
      _isHomeDragging = false;
      _draggingHomePosition = null;
    });
  }

  /// HOME点长按事件（开始拖动）
  /// 注意：_homePosition存储WGS84，但_draggingHomePosition用于地图显示需要GCJ-02
  void _onHomeLongPress() {
    // 长按也用于开始拖动（与点击行为一致）
    _mpSetState(() {
      _isHomeDragging = true;
      // 将WGS84坐标转换为GCJ-02用于地图显示
      _draggingHomePosition = _smartConvertWgs84ForMap(
          _homePosition.latitude, _homePosition.longitude);
      _isHomeSelected = true;
      _selectedWaypointIndices.clear(); // 取消航点选择
    });
    debugPrint(
        '🎯 [HOME拖动开始] 长按HOME点开始拖动: 初始位置: 纬度=${_homePosition.latitude.toStringAsFixed(6)}, 经度=${_homePosition.longitude.toStringAsFixed(6)}');
  }

  /// HOME 拖动预览由地图图层本地维护，避免每帧父级 rebuild。
  void _onHomeDragUpdate(LatLng _) {}

  /// HOME点拖动结束
  /// 注意：从地图拖动获取的坐标是GCJ-02，需要转换为WGS84后存储到_homePosition
  void _onHomeDragEnd(LatLng newPosition) {
    // 将地图坐标（GCJ-02）转换为WGS84存储
    final wgs84Position = _smartConvertToWgs84ForStorage(
        newPosition.latitude, newPosition.longitude);

    // 检查位置是否真正改变（用户是否真正拖动）
    final positionChanged =
        (wgs84Position.latitude - _homePosition.latitude).abs() > 0.000001 ||
            (wgs84Position.longitude - _homePosition.longitude).abs() >
                0.000001;

    if (positionChanged || _draggingHomePosition != null) {
      // 用户真正拖动过，更新位置（存储WGS84坐标）
      _mpSetState(() {
        _homePosition = wgs84Position;
        _isHomeDragging = false;
        _draggingHomePosition = null;
      });
      _markHomeUserModified();
      _saveHomeToStorage();
      _syncHomeToProvider();
      unawaited(_updateHomeAltitudeFromSrtm(
        wgs84Position.latitude,
        wgs84Position.longitude,
      ));
      if (mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showInfo(
          context,
          localizations.missionHomePlanningHint,
          duration: const Duration(seconds: 4),
        );
      }
      debugPrint(
          '✅ [HOME拖动完成] 最终位置: 纬度=${newPosition.latitude.toStringAsFixed(6)}, 经度=${newPosition.longitude.toStringAsFixed(6)}');
    } else {
      // 用户只是点击而没有拖动，取消拖动状态
      _mpSetState(() {
        _isHomeDragging = false;
        _draggingHomePosition = null;
      });
      debugPrint('ℹ️ [HOME拖动取消] 用户只是点击而没有拖动，HOME点位置未改变');
    }
  }

  /// Center viewHOME点
  void _centerOnHome() {
    widget.mapController.move(_homePosition, widget.mapController.camera.zoom);
  }

  /// 将 HOME 设为「我的位置」：优先地面站 GPS，否则飞控当前 GPS；相对高度基准取飞控当前高度。
  Future<void> _setHomeToMyLocation() async {
    final resolved = await _resolveMyLocationForHome();
    if (!mounted) return;
    if (resolved == null) {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showError(context, localizations.getLocationTimeout);
      return;
    }
    _mpSetState(() {
      _homePosition = LatLng(resolved.lat, resolved.lon);
      _homeAltitude = resolved.altMsl;
      _homeRelativeAltBaseline = resolved.relBaseline;
    });
    _markHomeUserModified();
    _saveHomeToStorage();
    _syncHomeToProvider();
    _centerOnHome();
    final sourceLabel = resolved.source == 'device' ? '地面站GPS' : AppText.ui('飞控GPS');
    debugPrint(
        '📋 [MissionPlanning] 已设为我的位置($sourceLabel): 纬度=${resolved.lat.toStringAsFixed(6)}, 经度=${resolved.lon.toStringAsFixed(6)}, 绝对高度=${resolved.altMsl.toStringAsFixed(1)}m, 相对基准=${resolved.relBaseline.toStringAsFixed(1)}m');
  }

  /// 编辑HOME点
  Future<void> _editHome() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _HomeEditDialog(
        initialLatitude: _homePosition.latitude,
        initialLongitude: _homePosition.longitude,
        initialAltitude: _homeAltitude,
      ),
    );

    if (result != null) {
      _mpSetState(() {
        _homePosition = LatLng(result['latitude'], result['longitude']);
        _homeAltitude = result['altitude'];
      });
      _markHomeUserModified();
      _saveHomeToStorage();
      _syncHomeToProvider();
      _centerOnHome();
    }
  }

  /// 右键（桌面）或长按（触摸）：在参考航点上方/下方插入普通航点
  void _showWaypointRowContextMenu(
    BuildContext context,
    Offset globalPosition,
    int originalIndex,
    MissionItem refItem,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final overlay =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final position = RelativeRect.fromRect(
      Rect.fromPoints(globalPosition, globalPosition),
      Offset.zero & overlay.size,
    );
    showMenu<String>(
      context: context,
      position: position,
      items: [
        PopupMenuItem<String>(
          value: 'above',
          child: Text(l10n.waypointInsertAbove),
        ),
        PopupMenuItem<String>(
          value: 'below',
          child: Text(l10n.waypointInsertBelow),
        ),
        if (refItem.seq > 0)
          PopupMenuItem<String>(
            value: 'jump',
            child: Text(_tm(AppText.tr('跳转航点', 'Go to waypoint'), 'Jump to waypoint')),
          ),
        PopupMenuItem<String>(
          value: 'batch_altitude',
          child: Text(_tm(AppText.tr('批量更新高度', 'Bulk update altitude'), 'Batch Update Altitude')),
        ),
      ],
    ).then((value) {
      if (!mounted || value == null) return;
      if (value == 'above') {
        _insertWaypointRelativeTo(originalIndex, refItem, insertAbove: true);
      } else if (value == 'below') {
        _insertWaypointRelativeTo(originalIndex, refItem, insertAbove: false);
      } else if (value == 'jump') {
        unawaited(_jumpToWaypoint(refItem));
      } else if (value == 'batch_altitude') {
        _showBatchUpdateAltitudeDialog(originalIndex, refItem);
      }
    });
  }

  /// 任务执行中跳转到指定航点序号（MISSION_SET_CURRENT）。
  Future<void> _jumpToWaypoint(MissionItem item) async {
    final l10n = AppLocalizations.of(context)!;
    final cs = ConnectionService();
    if (!cs.isConnected) {
      CustomAlert.showWarning(context, l10n.communicationNotConnected);
      return;
    }
    final seq = item.seq;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_tm(AppText.tr('跳转航点', 'Go to waypoint'), 'Jump to waypoint')),
        content: Text(
          _tm(
            '${AppText.ui('将当前任务指针设为航点 #')}${seq}${'（'}${_getCommandDisplayName(item, context)}${AppText.ui('），飞控将从该航点继续执行。是否继续？')}',
            'Set mission current index to WP #$seq (${_getCommandDisplayName(item, context)}). Continue?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final tp = Provider.of<TelemetryProvider>(context, listen: false);
    final fcT = tp.resolveMavlinkAutopilotCommandTarget();
    final ok = await MavlinkCommandBuilder.setMissionCurrent(
      cs,
      fcT.$1,
      fcT.$2,
      seq,
    );
    if (!mounted) return;
    if (ok) {
      CustomAlert.showSuccess(
        context,
        _tm('${AppText.ui('已发送跳转至航点 #')}${seq}', 'Jump to waypoint #$seq sent'),
        duration: const Duration(seconds: 2),
      );
    } else {
      CustomAlert.showError(
        context,
        _tm(AppText.ui('跳转航点失败'), 'Failed to jump to waypoint'),
        duration: const Duration(seconds: 3),
      );
    }
  }

  Future<void> _showBatchUpdateAltitudeDialog(
      int originalIndex, MissionItem refItem) async {
    final l10n = AppLocalizations.of(context)!;
    final controller =
        TextEditingController(text: refItem.altitude.toStringAsFixed(1));
    final newAltitude = await showDialog<double>(
      context: context,
      builder: (ctx) {
        final glass = FrostedGlassTheme.of(ctx);
        return AlertDialog(
          title: Text(_tm(AppText.tr('批量更新高度', 'Bulk update altitude'), 'Batch Update Altitude')),
          content: TextField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(
                decimal: true, signed: true),
            style: TextStyle(color: glass.textPrimary),
            decoration: glass.fieldDecoration(
              context: ctx,
              labelText: l10n.relativeAltitudeM,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () {
                final v = double.tryParse(controller.text.trim());
                if (v == null) return;
                Navigator.of(ctx).pop(v);
              },
              child: Text(l10n.confirm),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (!mounted || newAltitude == null) return;

    // 仅批量修改“已勾选”的航点（不包含HOME点）。
    final selectedMovable = _selectedWaypointIndices
        .where((i) =>
            i >= 0 && i < _mission.items.length && _mission.items[i].seq != 0)
        .toSet();
    if (selectedMovable.isEmpty) {
      CustomAlert.showWarning(
          context,
          _tm(AppText.ui('请先选择要批量更新高度的航点'),
              'Please select waypoints for batch altitude update first'));
      return;
    }

    _mpSetState(() {
      var updatedMission = _mission;
      for (final idx in selectedMovable) {
        final item = updatedMission.items[idx];
        updatedMission =
            updatedMission.updateItem(idx, item.copyWith(z: newAltitude));
      }
      _mission = updatedMission;
    });
    _saveMissionToStorage();
  }

  /// 多选航点：统一改高度；对 LOITER 类命令可选改半径（param2/param3）。
  Future<void> _showBatchEditSelectedWaypoints() async {
    final selectedMovable = _selectedWaypointIndices
        .where((i) =>
            i >= 0 && i < _mission.items.length && _mission.items[i].seq != 0)
        .toSet();
    if (selectedMovable.isEmpty) {
      CustomAlert.showWarning(
        context,
        _tm(AppText.ui('请先选择要批量编辑的航点'), 'Select waypoints to batch edit first'),
      );
      return;
    }
    final refIdx = selectedMovable.first;
    final refItem = _mission.items[refIdx];
    final altCtrl =
        TextEditingController(text: refItem.altitude.toStringAsFixed(1));
    final radiusCtrl = TextEditingController(
      text: refItem.param2.abs() > 1
          ? refItem.param2.abs().toStringAsFixed(0)
          : refItem.param3.abs().toStringAsFixed(0),
    );
    final applyRadius = ValueNotifier(false);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final glass = FrostedGlassTheme.of(ctx);
        return AlertDialog(
          title: Text(_tm(AppText.tr('批量编辑航点', 'Bulk edit waypoints'), 'Batch edit waypoints')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: altCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                    decimal: true, signed: true),
                decoration: glass.fieldDecoration(
                  context: ctx,
                  labelText: AppLocalizations.of(ctx)!.relativeAltitudeM,
                ),
              ),
              const SizedBox(height: 12),
              ValueListenableBuilder<bool>(
                valueListenable: applyRadius,
                builder: (context, on, _) {
                  return Column(
                    children: [
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(_tm(AppText.tr('同时改盘旋/接受半径 (m)', 'Also set loiter / accept radius (m)'),
                            'Also update loiter/accept radius (m)')),
                        value: on,
                        onChanged: (v) => applyRadius.value = v ?? false,
                      ),
                      if (on)
                        TextField(
                          controller: radiusCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: glass.fieldDecoration(
                            context: ctx,
                            labelText: _tm(AppText.tr('半径 (m)', 'Radius (m)'), 'Radius (m)'),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(AppLocalizations.of(ctx)!.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(AppLocalizations.of(ctx)!.confirm),
            ),
          ],
        );
      },
    );
    if (!mounted || ok != true) {
      altCtrl.dispose();
      radiusCtrl.dispose();
      applyRadius.dispose();
      return;
    }

    final newAlt = double.tryParse(altCtrl.text.trim());
    final newRadius = double.tryParse(radiusCtrl.text.trim());
    final doRadius = applyRadius.value && newRadius != null && newRadius > 0;
    altCtrl.dispose();
    radiusCtrl.dispose();
    applyRadius.dispose();

    _mpSetState(() {
      var updatedMission = _mission;
      for (final idx in selectedMovable) {
        var item = updatedMission.items[idx];
        if (newAlt != null) {
          item = item.copyWith(z: newAlt);
        }
        if (doRadius) {
          final cmd = item.command;
          if (cmd == 16 || cmd == 82) {
            item = item.copyWith(param2: newRadius);
          } else if (cmd == 17 ||
              cmd == 18 ||
              cmd == 19 ||
              cmd == 31) {
            final signed = item.param2 != 0
                ? (item.param2.sign * newRadius)
                : (item.param3.sign * newRadius);
            item = item.copyWith(param2: signed, param3: signed.abs());
          }
        }
        updatedMission = updatedMission.updateItem(idx, item);
      }
      _mission = updatedMission;
    });
    _saveMissionToStorage();
    _scheduleMapLayersInvalidated();
  }

  /// 自 [index] 起向前查找首个带非零经纬的任务项（含 HOME）。
  MissionItem? _missionItemWithGeoAtOrAfter(int index) {
    for (var i = index; i < _mission.items.length; i++) {
      final it = _mission.items[i];
      if (it.x != 0 || it.y != 0) return it;
    }
    return null;
  }

  /// 自 [index] 向前（不含 index）查找带非零经纬的任务项。
  MissionItem? _missionItemWithGeoBefore(int index) {
    for (var i = index - 1; i >= 0; i--) {
      final it = _mission.items[i];
      if (it.x != 0 || it.y != 0) return it;
    }
    return null;
  }

  /// 右键「在上方/下方插入」默认坐标：相邻两航点（有经纬）的中点；否则退化为单侧或家点。
  (LatLng, double) _wgs84MidpointForListInsert({
    required int originalIndex,
    required MissionItem refItem,
    required bool insertAbove,
  }) {
    if (insertAbove) {
      final prev = _missionItemWithGeoBefore(originalIndex);
      final next = (refItem.x != 0 || refItem.y != 0)
          ? refItem
          : _missionItemWithGeoAtOrAfter(originalIndex + 1);
      if (prev != null && next != null) {
        final la = (prev.latitude + next.latitude) / 2;
        final lo = (prev.longitude + next.longitude) / 2;
        return (LatLng(la, lo), _missionDefaultAltM);
      }
      if (prev != null) {
        return (LatLng(prev.latitude, prev.longitude), _missionDefaultAltM);
      }
      if (next != null) {
        return (LatLng(next.latitude, next.longitude), _missionDefaultAltM);
      }
    } else {
      final prev = (refItem.x != 0 || refItem.y != 0)
          ? refItem
          : _missionItemWithGeoBefore(originalIndex);
      final next = _missionItemWithGeoAtOrAfter(originalIndex + 1);
      if (prev != null && next != null) {
        final la = (prev.latitude + next.latitude) / 2;
        final lo = (prev.longitude + next.longitude) / 2;
        return (LatLng(la, lo), _missionDefaultAltM);
      }
      if (prev != null) {
        return (LatLng(prev.latitude, prev.longitude), _missionDefaultAltM);
      }
      if (next != null) {
        return (LatLng(next.latitude, next.longitude), _missionDefaultAltM);
      }
    }
    if (refItem.x != 0 || refItem.y != 0) {
      return (LatLng(refItem.latitude, refItem.longitude), _missionDefaultAltM);
    }
    return (
      LatLng(_homePosition.latitude, _homePosition.longitude),
      _defaultNewWaypointAltitudeM(),
    );
  }

  /// 在 [originalIndex] 对应航点的上/下插入：先选航点类型，默认坐标为相邻有经纬项的中点。
  Future<void> _insertWaypointRelativeTo(
    int originalIndex,
    MissionItem refItem, {
    required bool insertAbove,
  }) async {
    if (originalIndex < 0 || originalIndex >= _mission.items.length) return;
    if (!mounted) return;

    final cmd = await showMissionWaypointCommandPickerDialog(context);
    if (!mounted || cmd == null) return;

    final mid = _wgs84MidpointForListInsert(
      originalIndex: originalIndex,
      refItem: refItem,
      insertAbove: insertAbove,
    );
    final wgs = mid.$1;

    final newItem = await showDialog<MissionItem>(
      context: context,
      builder: (context) => WaypointEditDialog(
        initialPosition: wgs,
        initialCommand: cmd,
        storageReferenceWgs84: wgs,
        storageReferenceAltitudeMeters: _defaultNewWaypointAltitudeM(),
        missionAltMode: _missionAltMode,
        defaultWaypointAltitudeM: _missionDefaultAltM,
      ),
    );
    if (!mounted || newItem == null) return;

    final insertAt = insertAbove ? originalIndex : originalIndex + 1;
    _mpSetState(() {
      _mission = _missionWithPolicyTail(
        _mission.insertItem(insertAt, newItem),
      );
      _selectedWaypointIndices
        ..clear()
        ..add(insertAt.clamp(0, _mission.items.length - 1));
    });
    _saveMissionToStorage();
  }

  /// 编辑航点
  Future<void> _editWaypoint(int index) async {
    final item = _mission.items[index];
    final editedItem = await showDialog<MissionItem>(
      context: context,
      builder: (context) => WaypointEditDialog(item: item),
    );

    if (editedItem != null) {
      _mpSetState(() {
        _mission = _mission.updateItem(index, editedItem);
      });
      // 保存到StorageService，用于在航点列表中显示
      _saveMissionToStorage();
    }
  }

  /// 删除航点
  void _deleteWaypoint(int index) {
    // 检查索引是否有效
    if (index < 0 || index >= _mission.items.length) {
      debugPrint(
          '⚠️ [MissionPlanning] 删除航点failed: 索引无效 index=$index, 总航点数=${_mission.items.length}');
      return;
    }

    // 保存被删除的航点信息（用于日志）
    final deletedItem = _mission.items[index];
    final prevPolicy = _mission.metadata.executionPolicy;
    var newPolicy = prevPolicy;
    if (isMissionPolicyJumpCommand(deletedItem.command)) {
      newPolicy = newPolicy.copyWith(loopBehavior: MissionLoopBehavior.none);
    } else if (isMissionFinishActionCommand(deletedItem.command)) {
      newPolicy = newPolicy.copyWith(finishAction: MissionFinishAction.none);
    }

    final clearCustomReturn = missionItemMatchesCustomReturnCoordinates(
      deletedItem,
      _mission.metadata,
    );
    if (clearCustomReturn &&
        newPolicy.returnPoint == MissionReferencePoint.custom) {
      newPolicy = newPolicy.copyWith(returnPoint: MissionReferencePoint.home);
    }

    _mpSetState(() {
      final afterRemove = _mission.removeItem(index);
      final updatedMeta = afterRemove.metadata.copyWith(
        executionPolicy: newPolicy,
        clearCustomReturnCoordinates: clearCustomReturn,
      );
      _mission = syncEditorMissionEndWithPolicy(
        mission: Mission(
          items: afterRemove.items,
          currentSeq: afterRemove.currentSeq,
          metadata: updatedMeta,
        ),
        previousPolicy: prevPolicy,
        updatedMetadata: updatedMeta,
      );
      _remapWaypointSelectionAfterRemoveSync(index);
    });

    // 保存到StorageService，用于在航点列表中显示
    _saveMissionToStorage();

    debugPrint(
        '✅ [MissionPlanning] 已删除航点: seq=${deletedItem.seq}, 剩余航点数=${_mission.items.length}');
  }

  /// 清除任务（本地 + 飞控，并同步主界面地图）
  void _clearMission() {
    final screenContext = context;
    final telemetryProvider =
        Provider.of<TelemetryProvider>(context, listen: false);
    showDialog(
      context: context,
      builder: (dialogContext) {
        final glass = FrostedGlassTheme.of(dialogContext);
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? glass.controlBackground : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.confirmClear,
                  style: TextStyle(color: glass.textPrimary));
            },
          ),
          content: Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              return Text(localizations.confirmClearAllWaypoints,
                  style: TextStyle(color: glass.textSecondary));
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.cancel);
                },
              ),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                bool fcCleared = false;
                if (telemetryProvider.isConnected) {
                  fcCleared = await _missionService.clearMissionOnFc();
                }
                if (!screenContext.mounted) return;
                _mpSetState(() {
                  _mission = Mission.empty();
                  _selectedWaypointIndices.clear();
                });
                telemetryProvider.setMissionFromFc(null);
                _saveMissionToStorage();
                if (!screenContext.mounted) return;
                if (!telemetryProvider.isConnected) {
                  CustomAlert.showSuccess(
                      screenContext,
                      _tm(AppText.ui('本地任务已清空（飞控未连接）'),
                          'Local mission cleared (flight controller not connected)'),
                      duration: const Duration(seconds: 2));
                } else if (fcCleared) {
                  CustomAlert.showSuccess(
                      screenContext,
                      _tm(AppText.ui('本地与飞控任务均已清空'),
                          'Local and flight-controller missions cleared'),
                      duration: const Duration(seconds: 2));
                } else {
                  CustomAlert.showWarning(
                      screenContext,
                      _tm(AppText.ui('本地任务已清空，但飞控清空失败（请检查连接）'),
                          'Local mission cleared, but flight-controller mission clear failed (check connection)'),
                      duration: const Duration(seconds: 3));
                }
              },
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Text(localizations.confirm,
                      style: const TextStyle(color: Colors.red));
                },
              ),
            ),
          ],
        );
      },
    );
  }

  /// 测试上传（长按上传按钮触发）
  Future<void> _testUploadMission() async {
    // 显示确认对话框
    final shouldTest = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('🧪 ${AppLocalizations.of(context)!.testUpload}'),
        content: Text(
          AppLocalizations.of(context)!.testUploadDescription,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Builder(
              builder: (context) {
                final localizations = AppLocalizations.of(context)!;
                return Text(localizations.startTest);
              },
            ),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (shouldTest != true) {
      return;
    }

    CustomAlert.showInfo(
        context,
        _tm(AppText.ui('测试上传已开始，正在等待飞控响应（无超时限制）...'),
            'Test upload started, waiting for flight controller response (no timeout limit)...'),
        duration: const Duration(seconds: 5));

    final success = await _missionService.testUploadMission(
      homeLatitude: _homePosition.latitude,
      homeLongitude: _homePosition.longitude,
      homeAltitude: _homeAltitude,
    );
    if (!mounted) return;

    if (success) {
      CustomAlert.showSuccess(
          context,
          _tm(AppText.ui('测试上传成功：已收到飞控响应'),
              'Test upload succeeded: flight-controller response received'));
    } else {
      CustomAlert.showError(
          context, _tm(AppText.ui('测试上传失败：请检查日志'), 'Test upload failed: please check logs'),
          duration: const Duration(seconds: 5));
    }
  }

  /// 上传任务
  Future<void> _uploadMission() async {
    await _uploadMissionToConnectedFc(skipAltitudeConfirm: false);
  }

  /// 上传当前任务到已连接飞控/SITL；[skipAltitudeConfirm] 供 SITL 一键执行跳过高度确认。
  Future<bool> _uploadMissionToConnectedFc({
    bool skipAltitudeConfirm = false,
  }) async {
    final localizations = AppLocalizations.of(context)!;
    if (_mission.items.isEmpty) {
      CustomAlert.showWarning(context, localizations.missionEmptyCannotUpload);
      return false;
    }
    if (!_missionService.validateMission(_mission)) {
      CustomAlert.showError(context, localizations.missionValidationFailed);
      return false;
    }

    if (!skipAltitudeConfirm) {
      bool confirmUpload = false;
      try {
        confirmUpload = await showDialog<bool>(
              context: context,
              barrierDismissible: true,
              builder: (context) => MissionAltitudeConfirmDialog(
                mission: _mission,
                homeAltitude: _homeAltitude,
              ),
            ) ??
            false;
      } catch (e, stackTrace) {
        debugPrint('❌ [MissionPlanning] 显示高度确认对话框异常: $e');
        debugPrint('堆栈跟踪: $stackTrace');
        if (mounted) {
          CustomAlert.showError(context, localizations.showDialogError,
              duration: const Duration(seconds: 3));
        }
        return false;
      }

      if (confirmUpload != true) {
        return false;
      }
    }

    if (!mounted) return false;
    final telemetry =
        Provider.of<TelemetryProvider>(context, listen: false).telemetryData;
    final systemStatus = telemetry.systemStatus;

    if (!skipAltitudeConfirm && systemStatus == 0) {
      final shouldContinue = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('⚠️ ${AppLocalizations.of(context)!.fcUninitialized}'),
          content: Text(
            AppLocalizations.of(context)!.fcUninitializedDescription,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(AppLocalizations.of(context)!.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(localizations.continueUpload),
            ),
          ],
        ),
      );

      if (shouldContinue != true) {
        return false;
      }
    }

    if (!mounted) return false;
    final telemetryProvider =
        Provider.of<TelemetryProvider>(context, listen: false);
    // 确保 MISSION 回调挂在本面板 MissionService 上（避免主界面实例抢回调）
    _missionService
        .connectToAdapterListener(telemetryProvider.mavlinkAdapterListener);
    telemetryProvider.abortBackgroundMissionDownload();

    final sysId = telemetryProvider.missionTargetSystemId;
    final compId = telemetryProvider.missionTargetComponentId;
    debugPrint(
        '📡 [MissionPlanning] 上传前目标: systemId=$sysId, componentId=$compId');
    _missionService.setTarget(
      sysId,
      compId,
      connectionId: telemetryProvider.missionTargetConnectionId,
    );

    debugPrint(
        '📋 [MissionPlanning] 使用设置的HOME点坐标: 纬度=${_homePosition.latitude}, 经度=${_homePosition.longitude}, 高度=${_homeAltitude}m');

    _sitlSuppressUploadSuccessToast = skipAltitudeConfirm;
    try {
      final telemetry = telemetryProvider.telemetryData;
      final vehicleType = VehicleTypeDetector.detectVehicleType(
        telemetryProvider.parameters,
        telemetry.mavType,
        firmwareVersion: telemetry.firmwareVersion,
        firmwareName: telemetry.firmwareName,
      );
      final isPx4 = telemetry.autopilotType ==
          MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;
      final missionToUpload = applyExecutionPolicyForUpload(
        _mission,
        vehicleType: vehicleType,
        expandCopterWaypointYaw: !isPx4,
      );
      return await _missionService.uploadMission(
        missionToUpload,
        homeLatitude: _homePosition.latitude,
        homeLongitude: _homePosition.longitude,
        homeAltitude: _homeAltitude,
        systemStatus: systemStatus,
        autopilotType: telemetryProvider.telemetryData.autopilotType,
      );
    } catch (e, stackTrace) {
      debugPrint('❌ [MissionPlanning] 上传任务异常: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      if (mounted) {
        CustomAlert.showError(
            context, localizations.uploadMissionError(e.toString()),
            duration: const Duration(seconds: 5));
      }
      return false;
    } finally {
      _sitlSuppressUploadSuccessToast = false;
    }
  }

  /// 下载任务
  Future<void> _downloadMission() async {
    // 下载前用“任务用目标”再设一次 target（解析器优先），兼容 MLRS 等 system_id 非 1 的链路
    final telemetryProvider =
        Provider.of<TelemetryProvider>(context, listen: false);
    _attachPlanningTransferHandlers(telemetryProvider);
    _missionService.setTarget(
      telemetryProvider.missionTargetSystemId,
      telemetryProvider.missionTargetComponentId,
      connectionId: telemetryProvider.missionTargetConnectionId,
    );
    telemetryProvider.requestParametersByNames(
        ['LOITER_RADIUS', 'WP_LOITER_RAD', 'WPNAV_RADIUS', 'Q_WP_RADIUS']);
    _missionDownloadSilent = false;
    await _missionService.downloadMission();
  }

  /// 绘制工具栏：单击开始绘制；双击结束并打开测区规划（原「区域」按钮逻辑）。
  void _onDrawToolbarTap() {
    if (_drawToolbarTapTimer != null && _drawToolbarTapTimer!.isActive) {
      _drawToolbarTapTimer?.cancel();
      _drawToolbarTapTimer = null;
      _onDrawToolbarDoubleTap();
      return;
    }
    _drawToolbarTapTimer = Timer(const Duration(milliseconds: 280), () {
      _drawToolbarTapTimer = null;
      _onDrawToolbarSingleTap();
    });
  }

  void _onDrawToolbarSingleTap() {
    if (_isDrawingArea) return;
    _startDrawingArea();
  }

  void _onDrawToolbarDoubleTap() {
    final localizations = AppLocalizations.of(context)!;
    if (_isDrawingArea || _surveyPolygon.isNotEmpty) {
      _showSurveyPlanning();
      return;
    }
    CustomAlert.showWarning(context, localizations.pleaseDrawAreaFirst);
  }

  void _startDrawingArea() {
    final localizations = AppLocalizations.of(context)!;
    _mpSetState(() {
      _isDrawingArea = true;
      _surveyPolygon.clear();
      _geofenceDrawMode = GeofenceMapDrawMode.none;
      _geofencePolygon.clear();
      _geofenceRectCornerA = null;
      _selectedWaypointIndices.clear();
    });
    CustomAlert.showInfo(
      context,
      localizations.clickMapToDrawArea,
      duration: const Duration(seconds: 5),
    );
  }

  Widget _buildDrawingAreaControls() {
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    return Material(
      color: Colors.transparent,
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(AgcRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(AgcRadius.md),
          border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.touch_app_outlined, size: 16, color: onPrimary),
            const SizedBox(width: 6),
            Text(
              _surveyPolygon.length >= 3
                  ? _tm(AppText.ui('双击结束绘制'), 'Double-tap to finish drawing')
                  : _tm(AppText.ui('点击地图添加顶点'), 'Tap map to add vertices'),
              style: TextStyle(
                color: onPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: _undoLastSurveyPoint,
              style: TextButton.styleFrom(
                foregroundColor: onPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(_tm(AppText.tr('撤销', 'Undo'), 'Undo')),
            ),
            TextButton(
              onPressed: _cancelSurveyDrawing,
              style: TextButton.styleFrom(
                foregroundColor: onPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(_tm(AppText.tr('取消', 'Cancel'), 'Cancel')),
            ),
          ],
        ),
      ),
    );
  }

  void _undoLastSurveyPoint() {
    if (!_isDrawingArea || _surveyPolygon.isEmpty) return;
    _mpSetState(() {
      _surveyPolygon.removeLast();
      if (_surveyPolygon.isEmpty) {
        _isDrawingArea = false;
      }
    });
  }

  void _cancelSurveyDrawing() {
    _mpSetState(() {
      _isDrawingArea = false;
      _surveyPolygon.clear();
    });
  }

  /// 显示区域规划对话框
  Future<void> _showSurveyPlanning() async {
    // 如果正在绘制区域，先自动完成绘制
    final localizations = AppLocalizations.of(context)!;
    if (_isDrawingArea) {
      if (_surveyPolygon.length < 3) {
        CustomAlert.showWarning(context, localizations.needAtLeast3Points);
        return;
      }
      _mpSetState(() {
        _isDrawingArea = false;
      });
      CustomAlert.showSuccess(
          context, localizations.areaDrawingComplete(_surveyPolygon.length));
    }

    if (_surveyPolygon.isEmpty) {
      CustomAlert.showWarning(context, localizations.pleaseDrawAreaFirst);
      return;
    }

    // 计算绘制区域的中心点
    double sumLat = 0.0;
    double sumLon = 0.0;
    for (final point in _surveyPolygon) {
      sumLat += point.latitude;
      sumLon += point.longitude;
    }
    final polygonCenter = LatLng(
      sumLat / _surveyPolygon.length,
      sumLon / _surveyPolygon.length,
    );

    final waypoints = await showDialog<List<MissionItem>>(
      context: context,
      builder: (context) => SurveyPlanningDialog(
        polygon: _surveyPolygon,
        center: polygonCenter, // 使用绘制区域的中心点，而不是地图中心
      ),
    );
    if (!mounted) return;

    if (waypoints == null) {
      _mpSetState(() {
        _isDrawingArea = false;
        _surveyPolygon.clear();
      });
      return;
    }

    if (waypoints.isEmpty) {
      _mpSetState(() {
        _isDrawingArea = false;
        _surveyPolygon.clear();
      });
      return;
    }

    _mpSetState(() {
      // 将生成的航点添加到任务中
      // 过滤掉HOME点（seq=0），计算实际航点数量
      final waypointItems =
          _mission.items.where((item) => item.seq != 0).toList();
      int startSeq = waypointItems.isEmpty ? 1 : waypointItems.length + 1;

      // 批量添加航点（性能优化：避免循环调用addItem导致内存问题）
      final newWaypoints = waypoints.asMap().entries.map((entry) {
        return entry.value.copyWith(seq: startSeq + entry.key);
      }).toList();
      _mission = _missionWithPolicyTail(_mission.addItems(newWaypoints));

      // 清除区域绘制
      _surveyPolygon.clear();
      _isDrawingArea = false;
    });
    CustomAlert.showSuccess(
        context, localizations.generatedWaypoints(waypoints.length));
    // 保存到StorageService，用于在航点列表中显示
    _saveMissionToStorage();
  }

  Future<void> _saveGeofenceToStorage() async {
    final storage = StorageService();
    await storage.init();
    if (_geofencePolygon.length >= 3) {
      await storage.saveGeofencePlan(GeofencePlan.fromPoints(_geofencePolygon));
    } else {
      await storage.clearGeofencePlan();
    }
  }

  /// 清除围栏（本地地图 + 持久化 + 飞控围栏任务 + 关闭围栏参数）。
  Future<bool> _performGeofenceClear() async {
    final tp = Provider.of<TelemetryProvider>(context, listen: false);
    _geofenceService.setTarget(
      tp.missionTargetSystemId,
      tp.missionTargetComponentId,
    );

    var fcCleared = false;
    var paramsDisabled = false;
    if (tp.isConnected) {
      fcCleared = await _geofenceService.clearGeofenceOnFc();
      final fcT = tp.resolveMavlinkAutopilotCommandTarget();
      paramsDisabled = await GeofenceService.disableArduPilotGeofenceParams(
        ConnectionService(),
        fcT.$1,
        fcT.$2,
        fenceEnableParamType: tp.getParameterType('FENCE_ENABLE'),
        fenceTypeParamType: tp.getParameterType('FENCE_TYPE'),
      );
      if (paramsDisabled) {
        tp.updateParameter(
          'FENCE_ENABLE',
          0,
          tp.getParameterType('FENCE_ENABLE'),
        );
        tp.updateParameter(
          'FENCE_TYPE',
          0,
          tp.getParameterType('FENCE_TYPE'),
        );
      }
    }

    if (!mounted) return fcCleared || paramsDisabled;
    _mpSetState(() {
      _geofencePolygon.clear();
      _geofenceDrawMode = GeofenceMapDrawMode.none;
      _geofenceRectCornerA = null;
    });
    await _saveGeofenceToStorage();
    return fcCleared || paramsDisabled;
  }

  void _clearGeofence() {
    final screenContext = context;
    final tp = Provider.of<TelemetryProvider>(context, listen: false);
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final glass = FrostedGlassTheme.of(dialogContext);
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? glass.controlBackground : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(
            _tm(AppText.ui('确认清除围栏'), 'Clear geofence?'),
            style: TextStyle(color: glass.textPrimary),
          ),
          content: Text(
            _tm(
              AppText.ui('将清除地图上的围栏；若已连接飞控，同时清除飞控围栏任务并关闭 FENCE_ENABLE。'),
              'This clears the map geofence; if connected, also clears the FC fence and sets FENCE_ENABLE=0.',
            ),
            style: TextStyle(color: glass.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(AppLocalizations.of(dialogContext)!.cancel),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                final fcCleared = await _performGeofenceClear();
                if (!screenContext.mounted) return;
                if (!tp.isConnected) {
                  CustomAlert.showSuccess(
                    screenContext,
                    _tm(AppText.ui('本地围栏已清除（飞控未连接）'),
                        'Local geofence cleared (flight controller not connected)'),
                    duration: const Duration(seconds: 2),
                  );
                } else if (fcCleared) {
                  CustomAlert.showSuccess(
                    screenContext,
                    _tm(AppText.ui('本地与飞控围栏均已清除，并已关闭 FENCE_ENABLE'),
                        'Local and FC geofences cleared; FENCE_ENABLE disabled'),
                    duration: const Duration(seconds: 2),
                  );
                } else {
                  CustomAlert.showWarning(
                    screenContext,
                    _tm(AppText.ui('本地围栏已清除，但飞控清除失败（请检查连接）'),
                        'Local geofence cleared, but flight-controller clear failed (check connection)'),
                    duration: const Duration(seconds: 3),
                  );
                }
              },
              child: Text(
                AppLocalizations.of(dialogContext)!.confirm,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );
  }

  void _onGeofenceToolbarTap() {
    if (_geofenceToolbarTapTimer != null &&
        _geofenceToolbarTapTimer!.isActive) {
      _geofenceToolbarTapTimer?.cancel();
      _geofenceToolbarTapTimer = null;
      _onGeofenceToolbarDoubleTap();
      return;
    }
    _geofenceToolbarTapTimer = Timer(const Duration(milliseconds: 280), () {
      _geofenceToolbarTapTimer = null;
      _onGeofenceToolbarSingleTap();
    });
  }

  void _onGeofenceToolbarSingleTap() {
    if (_isDrawingGeofence) {
      unawaited(_showGeofencePlanning());
      return;
    }
    _showGeofenceDrawModePicker();
  }

  void _onGeofenceToolbarDoubleTap() {
    if (_isDrawingGeofence || _geofencePolygon.isNotEmpty) {
      _showGeofencePlanning();
      return;
    }
    CustomAlert.showWarning(
      context,
      _tm(AppText.ui('请先在地图上绘制围栏区域'), 'Please draw a geofence on the map first'),
    );
  }

  Future<void> _showGeofenceDrawModePicker() async {
    if (_isDrawingArea) {
      CustomAlert.showWarning(
        context,
        _tm(AppText.ui('请先完成或取消测区绘制'), 'Please finish or cancel survey drawing first'),
      );
      return;
    }
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.polyline),
              title: Text(_tm(AppText.tr('多边形描点', 'Polygon points'), 'Polygon')),
              subtitle: Text(_tm(AppText.tr('逐点点击围合区域', 'Click points to enclose an area'), 'Tap vertices on the map')),
              onTap: () => Navigator.pop(ctx, 'polygon'),
            ),
            ListTile(
              leading: const Icon(Icons.crop_square),
              title: Text(_tm(AppText.tr('矩形框选', 'Rectangle selection'), 'Rectangle')),
              subtitle: Text(_tm(AppText.tr('点击对角两点生成矩形', 'Click two opposite corners to create a rectangle'), 'Tap two opposite corners')),
              onTap: () => Navigator.pop(ctx, 'rectangle'),
            ),
            if (_geofencePolygon.isNotEmpty) ...[
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: Text(
                  _tm(AppText.ui('清除围栏'), 'Clear geofence'),
                  style: const TextStyle(color: Colors.red),
                ),
                subtitle: Text(
                  _tm(AppText.ui('清除地图围栏并关闭 FENCE_ENABLE'),
                      'Clear map geofence and disable FENCE_ENABLE'),
                ),
                onTap: () => Navigator.pop(ctx, 'clear'),
              ),
            ],
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'clear') {
      _clearGeofence();
      return;
    }
    _startGeofenceDrawing(
      action == 'rectangle'
          ? GeofenceMapDrawMode.rectangle
          : GeofenceMapDrawMode.polygon,
    );
  }

  void _startGeofenceDrawing(GeofenceMapDrawMode mode) {
    _mpSetState(() {
      _isDrawingArea = false;
      _surveyPolygon.clear();
      _geofenceDrawMode = mode;
      _geofencePolygon.clear();
      _geofenceRectCornerA = null;
      _selectedWaypointIndices.clear();
    });
    CustomAlert.showInfo(
      context,
      mode == GeofenceMapDrawMode.rectangle
          ? _tm(AppText.ui('矩形：点击第一个角，再点击对角'),
              'Rectangle: tap first corner, then opposite corner')
          : _tm(AppText.ui('多边形：逐点点击，双击「电子围栏」完成'),
              'Polygon: tap vertices, double-tap Geofence to finish'),
      duration: const Duration(seconds: 5),
    );
  }

  void _onGeofenceMapTap(LatLng point) {
    if (_geofenceDrawMode == GeofenceMapDrawMode.polygon) {
      _mpSetState(() => _geofencePolygon.add(point));
      return;
    }
    if (_geofenceDrawMode == GeofenceMapDrawMode.rectangle) {
      if (_geofenceRectCornerA == null) {
        _mpSetState(() => _geofenceRectCornerA = point);
        return;
      }
      final corners =
          rectangleCornersFromDiagonal(_geofenceRectCornerA!, point);
      _mpSetState(() {
        _geofencePolygon
          ..clear()
          ..addAll(corners);
        _geofenceRectCornerA = null;
        _geofenceDrawMode = GeofenceMapDrawMode.none;
      });
      unawaited(_showGeofencePlanning());
    }
  }

  Widget _buildGeofenceFinishBubble() {
    return Material(
      color: Colors.transparent,
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(AgcRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.redAccent.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(AgcRadius.md),
          border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.touch_app_outlined, size: 16, color: Colors.white),
            const SizedBox(width: 6),
            Text(
              _tm(AppText.ui('双击地图完成围栏'), 'Double-tap map to finish fence'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showGeofencePlanning() async {
    if (_isDrawingGeofence) {
      if (_geofenceDrawMode == GeofenceMapDrawMode.polygon &&
          _geofencePolygon.length < 3) {
        CustomAlert.showWarning(
          context,
          AppLocalizations.of(context)!.needAtLeast3Points,
        );
        return;
      }
      _mpSetState(() {
        _geofenceDrawMode = GeofenceMapDrawMode.none;
        _geofenceRectCornerA = null;
      });
    }
    if (_geofencePolygon.length < 3) {
      CustomAlert.showWarning(
        context,
        AppLocalizations.of(context)!.needAtLeast3Points,
      );
      return;
    }

    final tp = Provider.of<TelemetryProvider>(context, listen: false);
    _missionService.setTarget(
      tp.missionTargetSystemId,
      tp.missionTargetComponentId,
      connectionId: tp.missionTargetConnectionId,
    );
    _geofenceService.setTarget(
      tp.missionTargetSystemId,
      tp.missionTargetComponentId,
    );
    _missionService.connectToAdapterListener(tp.mavlinkAdapterListener);
    _geofenceService.reattachToAdapter(
      tp.mavlinkAdapterListener,
      _missionService,
    );

    final screenContext = context;
    final result = await showDialog<dynamic>(
      context: context,
      builder: (context) => GeofencePlanningDialog(
        polygon: List<LatLng>.from(_geofencePolygon),
        geofenceService: _geofenceService,
        onEnableParams: () => GeofenceService.enableArduPilotGeofenceParams(
          ConnectionService(),
          tp.missionTargetSystemId,
          tp.missionTargetComponentId,
        ),
        onClear: () async {
          final fcCleared = await _performGeofenceClear();
          if (!screenContext.mounted) return;
          if (!tp.isConnected) {
            CustomAlert.showSuccess(
              screenContext,
              _tm(AppText.ui('本地围栏已清除（飞控未连接）'),
                  'Local geofence cleared (flight controller not connected)'),
              duration: const Duration(seconds: 2),
            );
          } else if (fcCleared) {
            CustomAlert.showSuccess(
              screenContext,
              _tm(AppText.ui('本地与飞控围栏均已清除，并已关闭 FENCE_ENABLE'),
                  'Local and FC geofences cleared; FENCE_ENABLE disabled'),
              duration: const Duration(seconds: 2),
            );
          } else {
            CustomAlert.showWarning(
              screenContext,
              _tm(AppText.ui('本地围栏已清除，但飞控清除失败（请检查连接）'),
                  'Local geofence cleared, but flight-controller clear failed (check connection)'),
              duration: const Duration(seconds: 3),
            );
          }
        },
      ),
    );
    if (result == true) {
      await _saveGeofenceToStorage();
    }
  }

  /// 保存任务
  Future<void> _saveMission() async {
    if (_mission.items.isEmpty) {
      CustomAlert.showWarning(
          context, AppLocalizations.of(context)!.missionEmptyCannotSave);
      return;
    }

    // 保存到文件
    final localizations = AppLocalizations.of(context)!;
    final success = await _fileService.saveMissionToFile(_mission);
    if (!mounted) return;
    if (success) {
      CustomAlert.showSuccess(context, localizations.missionSaveSuccess);
    } else {
      CustomAlert.showError(context, localizations.missionSaveFailed);
    }

    // 同时保存到StorageService，用于在航点列表中显示
    final storageService = StorageService();
    await storageService.init();
    await storageService.saveCurrentMission(_mission);
  }

  /// 保存任务并同步到主界面地图（[TelemetryProvider.missionFromFc]），与底图航点/航线同一数据源。
  ///
  /// [debounced]: 为 true 时合并短时间多次写入（如连续拖航点），减轻磁盘与 [notifyListeners] 压力。
  Future<void> _saveMissionToStorage({bool debounced = false}) async {
    if (debounced) {
      _missionStorageDebounce?.cancel();
      _missionStorageDebounce = Timer(const Duration(milliseconds: 300), () {
        _missionStorageDebounce = null;
        unawaited(_flushMissionToStorage(awaitCompletion: false));
      });
      return;
    }
    _missionStorageDebounce?.cancel();
    _missionStorageDebounce = null;
    await _flushMissionToStorage();
  }

  Future<void> _flushMissionToStorage({bool awaitCompletion = true}) async {
    final Completer<void>? done = awaitCompletion ? Completer<void>() : null;
    StorageWriteQueue.instance.enqueue(() async {
      try {
        // 让指针抬起 / setState 先处理完，再跑序列化与磁盘写入。
        await Future<void>.delayed(Duration.zero);
        if (!mounted) return;
        final storageService = StorageService();
        await storageService.init();
        if (!mounted) return;
        final telemetryProvider =
            Provider.of<TelemetryProvider>(context, listen: false);
        final bool planningChromeOpen = widget.showPlanningChrome;
        if (_mission.items.isEmpty) {
          await storageService.saveCurrentMission(Mission.empty());
          telemetryProvider.setMissionFromFc(null, notify: !planningChromeOpen);
        } else {
          final mission = _mission;
          final map = mission.toJson();
          final jsonString = await compute(jsonEncode, map);
          if (!mounted) return;
          await storageService.saveCurrentMissionJson(jsonString);
          telemetryProvider.setMissionFromFc(
            mission,
            notify: !planningChromeOpen,
          );
        }
        if (mounted) {
          _scheduleMapLayersInvalidated();
          try {
            context.read<MissionEditorController>().absorbDraft(_mission);
          } catch (_) {}
        }
      } finally {
        if (done != null && !done.isCompleted) done.complete();
      }
    });
    if (done != null) await done.future;
  }

  /// 加载任务
  Future<void> _loadMission() async {
    final mission = await _fileService.loadMissionFromFile();
    if (!mounted) return;
    if (mission != null) {
      _mpSetState(() {
        _mission = mission;
        _selectedWaypointIndices.clear();
        // 若文件中含 seq=0 且坐标有效，同步为当前 HOME
        if (mission.items.isNotEmpty &&
            mission.items[0].seq == 0 &&
            (mission.items[0].latitude != 0.0 ||
                mission.items[0].longitude != 0.0)) {
          _homePosition =
              LatLng(mission.items[0].latitude, mission.items[0].longitude);
          _homeAltitude = mission.items[0].altitude;
        }
      });
      if (mission.items.isNotEmpty &&
          mission.items[0].seq == 0 &&
          (mission.items[0].latitude != 0.0 ||
              mission.items[0].longitude != 0.0)) {
        _markHomeUserModified();
        _saveHomeToStorage();
        _syncHomeToProvider();
      }
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showSuccess(context, localizations.missionLoadSuccess);
      // 保存到StorageService，用于在航点列表中显示
      _saveMissionToStorage();
    } else {
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showWarning(context, localizations.missionLoadFailed);
    }
  }

  int _nonHomeWaypointCount() {
    return _mission.items.where((e) => e.seq > 0).length;
  }

  /// 任务级「高级设置」：写入 [Mission.metadata.executionPolicy] 并同步当前任务缓存
  Future<void> _showMissionAdvancedSettings() async {
    final policy = await showAgcCenterSheet<MissionExecutionPolicy>(
      context: context,
      builder: (ctx) => MissionAdvancedSettingsSheet(
        initialPolicy: _mission.metadata.executionPolicy,
        waypointCount: _nonHomeWaypointCount(),
        customReturnLatitude: _mission.metadata.customReturnLatitude,
        customReturnLongitude: _mission.metadata.customReturnLongitude,
        customStartLatitude: _mission.metadata.customStartLatitude,
        customStartLongitude: _mission.metadata.customStartLongitude,
      ),
    );
    if (policy == null || !mounted) return;
    final oldMeta = _mission.metadata;
    final prevPolicy = oldMeta.executionPolicy;
    final switchedToCustomReturn =
        prevPolicy.returnPoint != MissionReferencePoint.custom &&
            policy.returnPoint == MissionReferencePoint.custom;
    final switchedToCustomStart =
        prevPolicy.startPoint != MissionStartPointMode.custom &&
            policy.startPoint == MissionStartPointMode.custom;
    final requiresReturnPick =
        policy.returnPoint == MissionReferencePoint.custom &&
            (switchedToCustomReturn ||
                oldMeta.customReturnLatitude == null ||
                oldMeta.customReturnLongitude == null);
    final requiresStartPick =
        policy.startPoint == MissionStartPointMode.custom &&
            (switchedToCustomStart ||
                oldMeta.customStartLatitude == null ||
                oldMeta.customStartLongitude == null);
    final updatedMeta = _mission.metadata.copyWith(
      executionPolicy: policy,
    );
    _mpSetState(() {
      _mission = syncEditorMissionEndWithPolicy(
        mission: _mission,
        previousPolicy: prevPolicy,
        updatedMetadata: updatedMeta,
      );
      _selectedWaypointIndices.removeWhere((i) => i >= _mission.items.length);
      if (requiresReturnPick) {
        _customPointPickMode = _CustomMissionPointPickMode.returnPoint;
      } else if (requiresStartPick) {
        _customPointPickMode = _CustomMissionPointPickMode.startPoint;
      } else {
        _customPointPickMode = _CustomMissionPointPickMode.none;
      }
    });
    await _saveMissionToStorage();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    if (requiresReturnPick || requiresStartPick) {
      final pickLabel = requiresReturnPick
          ? l10n.missionAdvancedReturnPoint
          : l10n.missionAdvancedStartPoint;
      CustomAlert.showInfo(
        context,
        _tm('${pickLabel}${AppText.ui('=自定义：请在地图单击选择点位')}',
            '$pickLabel = Custom: click on map to choose a point'),
        duration: const Duration(seconds: 3),
      );
    }
  }

  /// Center view航点
  /// 注意：航点坐标是WGS84，需要转换为地图坐标系（GCJ-02或WGS84）显示
  void _centerOnWaypoint(MissionItem item) {
    if (item.command == 20 || item.command == 177) {
      widget.mapController.move(
        _smartConvertWgs84ForMap(
            _homePosition.latitude, _homePosition.longitude),
        widget.mapController.camera.zoom,
      );
      return;
    }
    final displayPoint =
        _smartConvertWgs84ForMap(item.latitude, item.longitude);
    widget.mapController.move(
      displayPoint,
      widget.mapController.camera.zoom,
    );
  }

  /// 下载完成后默认定位到任务航点位置。
  /// 优先使用第一个有效非 HOME 航点；若无有效航点则回退到 HOME。
  void _centerOnDownloadedMission(Mission mission) {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final MissionItem? firstWaypoint =
          mission.items.cast<MissionItem?>().firstWhere(
                (item) =>
                    item != null &&
                    item.seq != 0 &&
                    item.latitude != 0 &&
                    item.longitude != 0,
                orElse: () => null,
              );
      if (firstWaypoint != null) {
        final target = _smartConvertWgs84ForMap(
            firstWaypoint.latitude, firstWaypoint.longitude);
        widget.mapController.move(target, widget.mapController.camera.zoom);
        return;
      }
      widget.mapController.move(
          _smartConvertWgs84ForMap(
              _homePosition.latitude, _homePosition.longitude),
          widget.mapController.camera.zoom);
    });
  }
}

/// HOME点编辑对话框
class _HomeEditDialog extends StatefulWidget {
  final double initialLatitude;
  final double initialLongitude;
  final double initialAltitude;

  const _HomeEditDialog({
    required this.initialLatitude,
    required this.initialLongitude,
    required this.initialAltitude,
  });

  @override
  State<_HomeEditDialog> createState() => _HomeEditDialogState();
}

class _HomeEditDialogState extends State<_HomeEditDialog> {
  late TextEditingController _latitudeController;
  late TextEditingController _longitudeController;
  late TextEditingController _altitudeController;

  @override
  void initState() {
    super.initState();
    _latitudeController =
        TextEditingController(text: widget.initialLatitude.toStringAsFixed(6));
    _longitudeController =
        TextEditingController(text: widget.initialLongitude.toStringAsFixed(6));
    _altitudeController =
        TextEditingController(text: widget.initialAltitude.toStringAsFixed(1));
  }

  @override
  void dispose() {
    _latitudeController.dispose();
    _longitudeController.dispose();
    _altitudeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AlertDialog(
      backgroundColor: isDark ? glass.controlBackground : Colors.white,
      surfaceTintColor: Colors.transparent,
      title: Text(
        AppLocalizations.of(context)!.editHomePoint,
        style: TextStyle(color: glass.textPrimary),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _latitudeController,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.latitude,
                labelStyle: TextStyle(color: glass.textSecondary),
                filled: true,
                fillColor: Colors.transparent,
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(
                      color: glass.panelBorder.withValues(alpha: 0.3)),
                ),
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.orange),
                ),
              ),
              style: TextStyle(color: glass.textPrimary),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _longitudeController,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.longitude,
                labelStyle: TextStyle(color: glass.textSecondary),
                filled: true,
                fillColor: Colors.transparent,
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(
                      color: glass.panelBorder.withValues(alpha: 0.3)),
                ),
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.orange),
                ),
              ),
              style: TextStyle(color: glass.textPrimary),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _altitudeController,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.absoluteAltitudeM,
                labelStyle: TextStyle(color: glass.textSecondary),
                filled: true,
                fillColor: Colors.transparent,
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(
                      color: glass.panelBorder.withValues(alpha: 0.3)),
                ),
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.orange),
                ),
              ),
              style: TextStyle(color: glass.textPrimary),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context)!.cancel),
        ),
        TextButton(
          onPressed: () {
            final latitude = double.tryParse(_latitudeController.text);
            final longitude = double.tryParse(_longitudeController.text);
            final altitude = double.tryParse(_altitudeController.text) ?? 0.0;

            final localizations = AppLocalizations.of(context)!;
            if (latitude == null || longitude == null) {
              CustomAlert.showError(context, localizations.enterValidLatLon);
              return;
            }

            if (latitude < -90 || latitude > 90) {
              CustomAlert.showError(context, localizations.latitudeRangeError);
              return;
            }

            if (longitude < -180 || longitude > 180) {
              CustomAlert.showError(context, localizations.longitudeRangeError);
              return;
            }

            Navigator.of(context).pop({
              'latitude': latitude,
              'longitude': longitude,
              'altitude': altitude,
            });
          },
          child: Text(AppLocalizations.of(context)!.confirm,
              style: const TextStyle(color: Colors.orange)),
        ),
      ],
    );
  }
}
