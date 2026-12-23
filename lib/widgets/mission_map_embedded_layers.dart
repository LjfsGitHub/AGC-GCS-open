import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/mission.dart';
import '../models/mission_execution_policy.dart';
import '../models/mission_item.dart';
import 'waypoint_marker.dart';
import '../utils/coordinate_converter.dart'; // 坐标转换工具
import '../utils/mavlink_mission_command_catalog.dart';
import '../utils/mission_geometric_transform.dart';
import '../utils/mission_map_policy_preview.dart';
import '../utils/mission_loiter_preview_geometry.dart';
import '../utils/mission_map_render_policy.dart';
import '../utils/map_geometry_limits.dart';
import '../config/app_performance_hints.dart';
import '../utils/mission_sim_vehicle_model.dart';
import '../utils/platform_desktop.dart';
import '../screens/map_settings_screen.dart'; // 地图源类型
import '../theme/agc_tokens.dart';

class _NavKnot {
  final MissionItem item;
  final LatLng mapPoint;

  const _NavKnot(this.item, this.mapPoint);
}

class _RouteSegEdge {
  final LatLng start;
  final LatLng end;
  final int insertMissionIndex;

  const _RouteSegEdge(this.start, this.end, this.insertMissionIndex);
}

class _WaypointRenderBatch {
  final List<Marker> markers;
  final List<CircleMarker> circles;

  const _WaypointRenderBatch({
    required this.markers,
    required this.circles,
  });
}

/// 嵌入主界面 [FlutterMap] 的任务规划图层（无瓦片、无外层 [FlutterMap]）。
/// 指针点选/拖动由 [MissionMapEmbeddedLayersState.handlePointerDown] /
/// [handlePointerMove] / [handlePointerUp] 处理（命中区大于视觉圆点）；
/// 航线中点插入悬停由 [handlePointerMove]（鼠标且未按键）与 [handlePointerHover] 更新，
/// 主界面在地图外包一层 [Listener] 并转发事件。
class MissionMapEmbeddedLayers extends StatefulWidget {
  final MapController mapController;
  final Mission? mission;
  final Set<int> selectedWaypointIndices;
  final Function(LatLng)? onMapTap;
  final Function(int)? onWaypointTap;
  final Function(int)? onWaypointLongPress;
  final Function(int, LatLng)? onWaypointDragUpdate; // 拖动过程中实时更新
  final Function(int, LatLng)? onWaypointDragEnd;
  final void Function(Map<int, LatLng>)? onMultiWaypointDragUpdate;
  final void Function(Map<int, LatLng>)? onMultiWaypointDragEnd;
  final List<LatLng>? surveyPolygon; // 区域绘制多边形
  final bool isDrawingArea; // 是否正在绘制区域
  final List<LatLng>? geofencePolygon; // 电子围栏多边形
  final bool isDrawingGeofence; // 是否正在绘制围栏
  final LatLng? geofenceRectFirstCorner; // 矩形框选已点的第一个角
  // HOME点相关
  final LatLng? homePosition; // HOME点位置
  final bool isHomeSelected; // HOME点是否被选中
  final bool isHomeDragging; // HOME点是否正在拖动
  final LatLng? draggingHomePosition; // 拖动中的HOME点位置
  final VoidCallback? onHomeTap; // HOME点点击事件
  final VoidCallback? onHomeLongPress; // HOME点长按事件（开始拖动）
  final Function(LatLng)? onHomeDragUpdate; // HOME点拖动更新
  final Function(LatLng)? onHomeDragEnd; // HOME点拖动结束
  final MapSourceType? mapSource; // 地图源类型（用于坐标转换）
  /// 在两条航点连线中点插入航点（规划模式且非测区绘制时由父级提供）。
  final void Function(int insertMissionIndex, LatLng mapPoint)?
      onInsertWaypointOnSegment;

  /// 机载默认盘旋半径（米）；MISSION 隐式半径时与 [MissionLoiterPreviewGeometry.radiusMeters] 一致。
  final double? vehicleLoiterRadiusMeters;

  /// 任务模拟飞行：是否在地图上绘制模拟机（地图坐标，与航线一致）。
  final bool simulationActive;
  final LatLng? simulationPosition;
  final double? simulationHeadingDeg;
  final MissionSimVehicleKind? simulationVehicleKind;

  /// 任务模拟尾迹（地图显示坐标，与 [simulationPosition] 同源转换）。
  final List<LatLng> simulationTrailMapPoints;

  /// 规划模式：按高级设置叠加闭合航线、循环回跳等预览折线（不改变任务列表）。
  final MissionExecutionPolicy? executionPolicyPreview;

  /// 模板编辑器预览点（地图坐标）。
  final List<LatLng> templatePreviewPoints;

  /// 模板预览是否闭合。
  final bool templatePreviewClosed;

  /// 航点/HOME 拖动开始时通知主界面锁定 [FlutterMap] 平移缩放（与 [MissionMapWidget] 一致）。
  final ValueChanged<bool>? onMapGesturesLockChanged;

  /// 任务规划面板展开时为 true：由地图层统一处理点选/拖动。
  final bool markerInteractionEnabled;

  /// 图层 [State] 挂载/卸载时回调（替代 [GlobalKey]，避免多地图实例冲突）。
  final ValueChanged<MissionMapEmbeddedLayersState?>? onLayerStateAttached;

  const MissionMapEmbeddedLayers({
    super.key,
    required this.mapController,
    this.mission,
    this.selectedWaypointIndices = const <int>{},
    this.onMapTap,
    this.onWaypointTap,
    this.onWaypointLongPress,
    this.onWaypointDragUpdate,
    this.onWaypointDragEnd,
    this.onMultiWaypointDragUpdate,
    this.onMultiWaypointDragEnd,
    this.surveyPolygon,
    this.isDrawingArea = false,
    this.geofencePolygon,
    this.isDrawingGeofence = false,
    this.geofenceRectFirstCorner,
    this.homePosition,
    this.isHomeSelected = false,
    this.isHomeDragging = false,
    this.draggingHomePosition,
    this.onHomeTap,
    this.onHomeLongPress,
    this.onHomeDragUpdate,
    this.onHomeDragEnd,
    this.mapSource, // 地图源类型（用于坐标转换）
    this.onInsertWaypointOnSegment,
    this.vehicleLoiterRadiusMeters,
    this.simulationActive = false,
    this.simulationPosition,
    this.simulationHeadingDeg,
    this.simulationVehicleKind,
    this.simulationTrailMapPoints = const [],
    this.executionPolicyPreview,
    this.templatePreviewPoints = const [],
    this.templatePreviewClosed = false,
    this.onMapGesturesLockChanged,
    this.markerInteractionEnabled = false,
    this.onLayerStateAttached,
  });

  @override
  State<MissionMapEmbeddedLayers> createState() =>
      MissionMapEmbeddedLayersState();
}

class MissionMapEmbeddedLayersState extends State<MissionMapEmbeddedLayers> {
  int? _draggingWaypointIndex;
  LatLng? _draggingWaypointPosition; // 拖动中的临时位置
  bool _multiDragging = false;
  Map<int, LatLng>? _multiDragStartGcj;
  LatLng? _pointerStartGcj;
  Map<int, LatLng>? _liveMultiGcj;
  int? _hoverEdgeIndex;

  /// HOME 指针拖动：在图层内更新，避免每帧触发父级 [MissionPlanningEmbedded] / 主界面 rebuild。
  LatLng? _pointerHomeDragGcj;

  /// 多选拖动且包含 HOME：记录开始时的 HOME 地图坐标，用于在图层内计算平移后的 HOME。
  LatLng? _multiDragHomeBaseGcj;

  /// 指针按下时是否落在 HOME/航点上（用于 slop 后启动拖动，不依赖子 Marker 手势）。
  Offset? _pointerDownLocal;
  int? _pointerDownWaypointMissionIndex;
  bool _pointerDownOnHome = false;
  bool _localHomeDragActive = false;
  bool _mapGesturesLockNotifyScheduled = false;
  bool _waypointDragMoved = false;

  StreamSubscription<MapEvent>? _mapLodSub;
  int _lodBucket = -1;
  String _lodCell = '';
  List<_RouteSegEdge>? _cachedRouteEdges;
  Mission? _cachedRouteEdgesMission;
  LatLng? _cachedRouteEdgesHome;

  static const Distance _kGeoDistance = Distance();
  static const Color _kDenseWaypointDotFill = Color(0xD900BCD4);
  static const double _kWaypointHitRadiusPx = 30.0;
  static const double _kHomeHitRadiusPx = 32.0;
  static const double _kPointerDragSlopPx = 3.0;

  /// build 阶段缓存的当前地图相机（见 build 内注释）。手势回调不可 dependOnInheritedWidget，
  /// 故统一经 [_cam] 读取：优先用缓存的当前相机，未就绪时回退 mapController.camera。
  MapCamera? _cachedCamera;

  MapCamera get _cam => _cachedCamera ?? widget.mapController.camera;

  @override
  void initState() {
    super.initState();
    widget.onLayerStateAttached?.call(this);
    _attachMapLodListener();
  }

  @override
  void dispose() {
    _mapLodSub?.cancel();
    widget.onLayerStateAttached?.call(null);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MissionMapEmbeddedLayers oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.onLayerStateAttached != widget.onLayerStateAttached) {
      oldWidget.onLayerStateAttached?.call(null);
      widget.onLayerStateAttached?.call(this);
    }
    if (oldWidget.mapController != widget.mapController) {
      _attachMapLodListener();
    }
    if (!identical(oldWidget.mission, widget.mission) ||
        oldWidget.homePosition != widget.homePosition) {
      _cachedRouteEdges = null;
    }
    _invalidateStaleDragState();
    if (widget.isHomeDragging != oldWidget.isHomeDragging) {
      _notifyMapGesturesLock();
    }
  }

  /// 任务航点被删或重排后，[widget.mission.items] 变短，[_draggingWaypointIndex] 可能仍指向旧下标导致 RangeError。
  void _invalidateStaleDragState() {
    final len = widget.mission?.items.length ?? 0;
    final di = _draggingWaypointIndex;
    if (di != null && (len == 0 || di < 0 || di >= len)) {
      _draggingWaypointIndex = null;
      _draggingWaypointPosition = null;
      _multiDragging = false;
      _multiDragStartGcj = null;
      _pointerStartGcj = null;
      _liveMultiGcj = null;
      _pointerHomeDragGcj = null;
      _multiDragHomeBaseGcj = null;
      _notifyMapGesturesLock();
    }
  }

  void _attachMapLodListener() {
    _mapLodSub?.cancel();
    _mapLodSub = widget.mapController.mapEventStream.listen(_onMapLodEvent);
  }

  void _onMapLodEvent(MapEvent event) {
    final refresh = event is MapEventMoveEnd ||
        event is MapEventFlingAnimationEnd ||
        event is MapEventDoubleTapZoomEnd ||
        event is MapEventScrollWheelZoom;
    if (!refresh || !mounted) return;
    if (!_shouldRefreshLod()) return;
    setState(() {});
  }

  bool _shouldRefreshLod() {
    try {
      final cam = _cam;
      final bucket = MissionMapRenderPolicy.lodBucket(cam.zoom);
      final cell = MissionMapRenderPolicy.viewCellKey(
        latitude: cam.center.latitude,
        longitude: cam.center.longitude,
        zoom: cam.zoom,
      );
      if (bucket == _lodBucket && cell == _lodCell) return false;
      _lodBucket = bucket;
      _lodCell = cell;
      return true;
    } catch (_) {
      return false;
    }
  }

  bool get _isMobileMap => !isDesktopPlatform;

  bool get _lowPerfMap => AppPerformanceHints.lowPerformanceMode;

  int get _nonHomeWaypointCount {
    final items = widget.mission?.items;
    if (items == null || items.isEmpty) return 0;
    var n = 0;
    for (final item in items) {
      if (item.seq != 0) n++;
    }
    return n;
  }

  List<_RouteSegEdge> _routeSegEdges() {
    if (_cachedRouteEdges != null &&
        identical(_cachedRouteEdgesMission, widget.mission) &&
        _cachedRouteEdgesHome == widget.homePosition) {
      return _cachedRouteEdges!;
    }
    _cachedRouteEdgesMission = widget.mission;
    _cachedRouteEdgesHome = widget.homePosition;
    _cachedRouteEdges = _collectRouteSegEdges();
    return _cachedRouteEdges!;
  }

  /// 长按或拖动手势开始时进入航点拖动（单击仅选中，由父组件 [onWaypointTap] 处理）。
  void _beginWaypointDrag(
    int originalIndex,
    LatLng displayPoint,
    MissionItem item,
    int displaySeq,
  ) {
    if (_draggingWaypointIndex != null || widget.mission == null) return;
    debugPrint(
        '🎯 [拖动开始] 航点: seq=${item.seq}, displaySeq=$displaySeq, 原始索引=$originalIndex, '
        '初始位置: 纬度=${displayPoint.latitude.toStringAsFixed(6)}, 经度=${displayPoint.longitude.toStringAsFixed(6)}');
    final movableSelected = widget.selectedWaypointIndices
        .where((i) =>
            i >= 0 &&
            i < widget.mission!.items.length &&
            missionItemHasMovableGeoPosition(widget.mission!.items[i]))
        .toSet();
    final useMulti =
        movableSelected.length > 1 && movableSelected.contains(originalIndex);
    _waypointDragMoved = false;
    setState(() {
      _draggingWaypointIndex = originalIndex;
      if (useMulti) {
        _multiDragging = true;
        _multiDragStartGcj = {};
        for (final i in movableSelected) {
          final it = widget.mission!.items[i];
          _multiDragStartGcj![i] =
              _smartConvertWgs84ForMap(it.latitude, it.longitude);
        }
        _pointerStartGcj = null;
        _liveMultiGcj = Map<int, LatLng>.from(_multiDragStartGcj!);
        _draggingWaypointPosition = _liveMultiGcj![originalIndex];
        _multiDragHomeBaseGcj = widget.isHomeSelected
            ? (widget.draggingHomePosition ?? widget.homePosition)
            : null;
      } else {
        _multiDragging = false;
        _multiDragStartGcj = null;
        _pointerStartGcj = null;
        _liveMultiGcj = null;
        _multiDragHomeBaseGcj = null;
        _draggingWaypointPosition = displayPoint;
      }
    });
    widget.onWaypointLongPress?.call(originalIndex);
    widget.onWaypointTap?.call(originalIndex);
    _notifyMapGesturesLock(immediate: true);
  }

  /// 智能坐标转换：根据地图源和坐标位置决定是否转换
  ///
  /// [latitude] 纬度（WGS84，来自航点）
  /// [longitude] 经度（WGS84，来自航点）
  /// 返回：转换后的坐标（如果需要转换）或原始坐标（如果不需要转换）
  ///
  /// 坐标系说明：
  /// - 天地图：使用WGS84坐标系（URL中的_w表示WGS84），不需要转换
  /// - 高德地图：使用GCJ-02坐标系，需要从WGS84转换为GCJ-02
  /// - 谷歌地图：中国境内使用GCJ-02，境外使用WGS84
  LatLng _smartConvertWgs84ForMap(double latitude, double longitude) {
    // 如果没有指定地图源，默认使用天地图（WGS84，不转换）
    if (widget.mapSource == null) {
      return LatLng(latitude, longitude);
    }

    // 判断坐标是否在中国境内
    final isInChina = longitude >= 73.0 &&
        longitude <= 135.0 &&
        latitude >= 18.0 &&
        latitude <= 54.0;

    switch (widget.mapSource!) {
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

  /// 与 [MissionMapWidget] 一致：拖动航点/HOME 时锁定地图平移缩放。
  bool get mapGesturesLocked =>
      _draggingWaypointIndex != null ||
      widget.isHomeDragging ||
      _localHomeDragActive ||
      (_pointerDownLocal != null &&
          (_pointerDownOnHome || _pointerDownWaypointMissionIndex != null));

  void _notifyMapGesturesLock({bool immediate = false}) {
    final cb = widget.onMapGesturesLockChanged;
    if (cb == null) return;
    void deliver() {
      if (!mounted) return;
      cb(mapGesturesLocked);
    }

    if (immediate) {
      deliver();
      return;
    }
    // didUpdateWidget / layout 阶段不能同步触发父级 setState
    if (_mapGesturesLockNotifyScheduled) return;
    _mapGesturesLockNotifyScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _mapGesturesLockNotifyScheduled = false;
      deliver();
    });
  }

  void _clearPointerDownState() {
    _pointerDownLocal = null;
    _pointerDownWaypointMissionIndex = null;
    _pointerDownOnHome = false;
  }

  double _distToMapPointPx(Offset local, LatLng mapPoint) {
    if (!MapGeometryLimits.isValidCoordinate(
      mapPoint.latitude,
      mapPoint.longitude,
    )) {
      return double.infinity;
    }
    final sp = _cam.latLngToScreenPoint(mapPoint);
    return (local - Offset(sp.x, sp.y)).distance;
  }

  bool _hitTestHome(Offset local) {
    if (widget.homePosition == null) return false;
    return _distToMapPointPx(local, _resolvedHomeDisplayGcj()) <=
        _kHomeHitRadiusPx;
  }

  int? _hitTestWaypointMissionIndex(Offset local) {
    if (widget.mission == null) return null;
    final items = widget.mission!.items;
    int? bestIndex;
    var bestDist = double.infinity;
    for (var mi = 0; mi < items.length; mi++) {
      final item = items[mi];
      if (item.seq == 0) continue;
      final isRtl = item.command == 20;
      if (!isRtl &&
          !MavlinkMissionCommandCatalog.showsWaypointMarkerOnMissionMap(
            seq: item.seq,
            command: item.command,
            x: item.x,
            y: item.y,
          )) {
        continue;
      }
      final LatLng mapPoint;
      if (isRtl && widget.homePosition != null) {
        mapPoint = widget.homePosition!;
      } else {
        mapPoint = _smartConvertWgs84ForMap(item.latitude, item.longitude);
      }
      if (!MapGeometryLimits.isValidCoordinate(
        mapPoint.latitude,
        mapPoint.longitude,
      )) {
        continue;
      }
      final d = _distToMapPointPx(local, mapPoint);
      if (d <= _kWaypointHitRadiusPx && d < bestDist) {
        bestDist = d;
        bestIndex = mi;
      }
    }
    return bestIndex;
  }

  void _tryStartWaypointDragFromMissionIndex(int originalIndex) {
    final items = widget.mission?.items;
    if (items == null || originalIndex < 0 || originalIndex >= items.length) {
      return;
    }
    final item = items[originalIndex];
    final listIndex = nonHomeListIndexForMissionItemIndex(items, originalIndex);
    if (listIndex < 0) return;
    final displaySeq = listIndex + 1;
    final displayPoint =
        _smartConvertWgs84ForMap(item.latitude, item.longitude);
    if (!MapGeometryLimits.isValidCoordinate(
      displayPoint.latitude,
      displayPoint.longitude,
    )) {
      return;
    }
    _beginWaypointDrag(originalIndex, displayPoint, item, displaySeq);
  }

  void _maybeStartDragFromPointer(Offset local) {
    if (_pointerDownLocal == null || !widget.markerInteractionEnabled) return;
    if ((local - _pointerDownLocal!).distance < _kPointerDragSlopPx) return;

    if (_pointerDownOnHome &&
        !widget.isHomeDragging &&
        !_localHomeDragActive &&
        widget.onHomeLongPress != null) {
      _localHomeDragActive = true;
      _pointerHomeDragGcj = _resolvedHomeDisplayGcj();
      widget.onHomeLongPress!.call();
      _notifyMapGesturesLock(immediate: true);
    } else if (_pointerDownWaypointMissionIndex != null &&
        _draggingWaypointIndex == null) {
      _tryStartWaypointDragFromMissionIndex(_pointerDownWaypointMissionIndex!);
    }
  }

  void handlePointerDown(PointerDownEvent event) {
    if (!widget.markerInteractionEnabled) return;
    if (widget.isDrawingArea) return;

    _pointerDownLocal = event.localPosition;
    _pointerDownOnHome = _hitTestHome(event.localPosition);
    _pointerDownWaypointMissionIndex = _pointerDownOnHome
        ? null
        : _hitTestWaypointMissionIndex(event.localPosition);

    if (_pointerDownOnHome) {
      widget.onHomeTap?.call();
      _notifyMapGesturesLock(immediate: true);
    } else if (_pointerDownWaypointMissionIndex != null) {
      widget.onWaypointTap?.call(_pointerDownWaypointMissionIndex!);
      _tryStartWaypointDragFromMissionIndex(_pointerDownWaypointMissionIndex!);
      _notifyMapGesturesLock(immediate: true);
    }
  }

  void handlePointerMove(PointerMoveEvent event) {
    if (event.buttons != 0) {
      _maybeStartDragFromPointer(event.localPosition);
    }
    // 勿在「任意键按下」时立刻清空悬停：用户在「+」上按下鼠标时也会 buttons!=0，
    // 若此时卸掉中点标记，InkWell 无法收到 onTap，表现为无法插入航点。
    // 仅在明显拖地图（有位移）时清空中点悬停。
    if (event.buttons != 0 &&
        _hoverEdgeIndex != null &&
        event.delta.distanceSquared > 64.0) {
      setState(() => _hoverEdgeIndex = null);
    } else if (event.kind == PointerDeviceKind.mouse &&
        event.buttons == 0 &&
        widget.onInsertWaypointOnSegment != null) {
      _updateRouteHoverFromLocal(event.localPosition);
    }

    if (_draggingWaypointIndex != null &&
        _multiDragging &&
        _multiDragStartGcj != null &&
        _multiDragStartGcj!.isNotEmpty) {
      try {
        final cur = _cam.pointToLatLng(
          CustomPoint(event.localPosition.dx, event.localPosition.dy),
        );
        _pointerStartGcj ??= LatLng(cur.latitude, cur.longitude);
        final dLat = cur.latitude - _pointerStartGcj!.latitude;
        final dLng = cur.longitude - _pointerStartGcj!.longitude;
        final newMap = <int, LatLng>{};
        _multiDragStartGcj!.forEach((i, start) {
          newMap[i] = LatLng(start.latitude + dLat, start.longitude + dLng);
        });
        setState(() {
          _liveMultiGcj = newMap;
          _draggingWaypointPosition = newMap[_draggingWaypointIndex!];
          _waypointDragMoved = true;
        });
        // 不在此处回调父级：父级若每帧 _mpSetState + onMapLayersInvalidated 会导致整图与列表面卡顿。
      } catch (e) {
        debugPrint('❌ [多选拖动] 坐标转换失败: $e');
      }
    } else if (_draggingWaypointIndex != null && !_multiDragging) {
      try {
        final point = _cam.pointToLatLng(
          CustomPoint(event.localPosition.dx, event.localPosition.dy),
        );
        setState(() {
          _draggingWaypointPosition = point;
          _waypointDragMoved = true;
        });
        // 不回调 onWaypointDragUpdate：避免父级每帧 _mpSetState 导致整页卡顿。
      } catch (e) {
        debugPrint('❌ [拖动] 坐标转换失败: $e');
      }
    } else if (widget.isHomeDragging || _localHomeDragActive) {
      try {
        final point = _cam.pointToLatLng(
          CustomPoint(event.localPosition.dx, event.localPosition.dy),
        );
        setState(() => _pointerHomeDragGcj = point);
      } catch (e) {
        debugPrint('❌ [HOME拖动] 坐标转换失败: $e');
      }
    }
  }

  void handlePointerUp(PointerUpEvent event) {
    if (_draggingWaypointIndex != null) {
      if (!_waypointDragMoved) {
        debugPrint('ℹ️ [拖动取消] 用户只是点击而没有拖动，取消拖动状态');
        setState(() {
          _draggingWaypointIndex = null;
          _draggingWaypointPosition = null;
          _multiDragging = false;
          _multiDragStartGcj = null;
          _pointerStartGcj = null;
          _liveMultiGcj = null;
          _multiDragHomeBaseGcj = null;
        });
      } else if (_multiDragging &&
          _liveMultiGcj != null &&
          _liveMultiGcj!.isNotEmpty) {
        widget.onMultiWaypointDragEnd
            ?.call(Map<int, LatLng>.from(_liveMultiGcj!));
        setState(() {
          _draggingWaypointIndex = null;
          _draggingWaypointPosition = null;
          _multiDragging = false;
          _multiDragStartGcj = null;
          _pointerStartGcj = null;
          _liveMultiGcj = null;
          _multiDragHomeBaseGcj = null;
        });
      } else {
        if (_draggingWaypointPosition != null) {
          try {
            final point = _cam.pointToLatLng(
              CustomPoint(event.localPosition.dx, event.localPosition.dy),
            );
            final finalPosition = _draggingWaypointPosition ?? point;
            debugPrint(
                '🎯 [拖动结束] seq=${_draggingWaypointIndex}, 最终位置: 纬度=${finalPosition.latitude.toStringAsFixed(6)}, 经度=${finalPosition.longitude.toStringAsFixed(6)}');
            widget.onWaypointDragEnd
                ?.call(_draggingWaypointIndex!, finalPosition);
          } catch (e) {
            debugPrint('❌ [拖动结束] 坐标转换失败: $e');
            if (_draggingWaypointPosition != null) {
              debugPrint(
                  '🎯 [拖动结束] 使用最后已知位置: 纬度=${_draggingWaypointPosition!.latitude.toStringAsFixed(6)}, 经度=${_draggingWaypointPosition!.longitude.toStringAsFixed(6)}');
              widget.onWaypointDragEnd
                  ?.call(_draggingWaypointIndex!, _draggingWaypointPosition!);
            }
          }
        } else {
          debugPrint('ℹ️ [拖动取消] 用户只是点击而没有拖动，取消拖动状态');
        }
        setState(() {
          _draggingWaypointIndex = null;
          _draggingWaypointPosition = null;
          _multiDragging = false;
          _multiDragStartGcj = null;
          _pointerStartGcj = null;
          _liveMultiGcj = null;
          _multiDragHomeBaseGcj = null;
        });
      }
    } else if (widget.isHomeDragging || _localHomeDragActive) {
      try {
        final point = _cam.pointToLatLng(
          CustomPoint(event.localPosition.dx, event.localPosition.dy),
        );
        final finalPosition =
            _pointerHomeDragGcj ?? widget.draggingHomePosition ?? point;
        debugPrint(
            '🎯 [HOME拖动结束] 最终位置: 纬度=${finalPosition.latitude.toStringAsFixed(6)}, 经度=${finalPosition.longitude.toStringAsFixed(6)}');
        widget.onHomeDragEnd?.call(finalPosition);
      } catch (e) {
        debugPrint('❌ [HOME拖动结束] 坐标转换失败: $e');
        final fallback = _pointerHomeDragGcj ?? widget.draggingHomePosition;
        if (fallback != null) {
          widget.onHomeDragEnd?.call(fallback);
        } else {
          widget.onHomeDragEnd?.call(widget.homePosition ?? const LatLng(0, 0));
        }
      }
      setState(() {
        _pointerHomeDragGcj = null;
        _localHomeDragActive = false;
      });
    }
    _clearPointerDownState();
    _notifyMapGesturesLock(immediate: true);
  }

  void handlePointerHover(PointerHoverEvent event) {
    if (widget.onInsertWaypointOnSegment == null) return;
    if (widget.isDrawingArea || mapGesturesLocked) {
      if (_hoverEdgeIndex != null) setState(() => _hoverEdgeIndex = null);
      return;
    }
    _updateRouteHoverFromLocal(event.localPosition);
  }

  double _distPointToSegmentPx(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final ap = p - a;
    final ab2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (ab2 < 1e-6) return (p - a).distance;
    var t = (ap.dx * ab.dx + ap.dy * ab.dy) / ab2;
    t = t.clamp(0.0, 1.0);
    final cx = a.dx + t * ab.dx;
    final cy = a.dy + t * ab.dy;
    return (p - Offset(cx, cy)).distance;
  }

  void _updateRouteHoverFromLocal(Offset local) {
    final edges = _routeSegEdges();
    if (edges.isEmpty) {
      if (_hoverEdgeIndex != null) setState(() => _hoverEdgeIndex = null);
      return;
    }
    try {
      final cam = _cam;
      const maxPx = 26.0;
      const tMin = 0.1;
      const tMax = 0.9;
      int? bestI;
      double bestD = maxPx;
      double? bestT;
      for (var i = 0; i < edges.length; i++) {
        final e = edges[i];
        final pa = cam.latLngToScreenPoint(e.start);
        final pb = cam.latLngToScreenPoint(e.end);
        final a = Offset(pa.x, pa.y);
        final b = Offset(pb.x, pb.y);
        final ab = b - a;
        final ap = local - a;
        final ab2 = ab.dx * ab.dx + ab.dy * ab.dy;
        if (ab2 < 1e-6) continue;
        var t = (ap.dx * ab.dx + ap.dy * ab.dy) / ab2;
        t = t.clamp(0.0, 1.0);
        if (t < tMin || t > tMax) continue;
        final d = _distPointToSegmentPx(local, a, b);
        if (d < bestD) {
          bestD = d;
          bestI = i;
          bestT = t;
        }
      }
      if (bestI == null || bestT == null) {
        if (_hoverEdgeIndex != null) setState(() => _hoverEdgeIndex = null);
        return;
      }
      if (_hoverEdgeIndex != bestI) {
        setState(() => _hoverEdgeIndex = bestI);
      }
    } catch (_) {
      if (_hoverEdgeIndex != null) setState(() => _hoverEdgeIndex = null);
    }
  }

  LatLng _geoMidpoint(LatLng a, LatLng b) {
    final len = _kGeoDistance.as(LengthUnit.Meter, a, b);
    if (len < 0.5) return a;
    final br = _kGeoDistance.bearing(a, b);
    return _kGeoDistance.offset(a, len / 2, br);
  }

  List<_RouteSegEdge> _collectRouteSegEdges() {
    final edges = <_RouteSegEdge>[];
    if (widget.mission == null || widget.mission!.items.isEmpty) {
      return edges;
    }
    final rawHome = widget.homePosition;
    final home = _isValidMapPoint(rawHome) ? rawHome : null;
    final waypointItems = <LatLng>[];
    final waypointMissionIndices = <int>[];

    for (var mi = 0; mi < widget.mission!.items.length; mi++) {
      final item = widget.mission!.items[mi];
      if (item.seq == 0) continue;

      final command = item.command;
      if (command == 20) {
        if (home != null && waypointItems.isNotEmpty) {
          _appendMainRouteEdges(
            home,
            waypointItems,
            waypointMissionIndices,
            edges,
            widget.mission!.items,
          );
          edges.add(_RouteSegEdge(waypointItems.last, home, mi));
        }
        waypointItems.clear();
        waypointMissionIndices.clear();
      } else if (missionItemContributesToMapPathPolyline(item)) {
        final point = _smartConvertWgs84ForMap(item.latitude, item.longitude);
        if (!MapGeometryLimits.isValidCoordinate(
          point.latitude,
          point.longitude,
        )) {
          continue;
        }
        waypointItems.add(point);
        waypointMissionIndices.add(mi);

        if (missionItemRestartsMapPathSegmentAfterPoint(item)) {
          _appendMainRouteEdges(
            home,
            waypointItems,
            waypointMissionIndices,
            edges,
            widget.mission!.items,
          );
          waypointItems
            ..clear()
            ..add(point);
          waypointMissionIndices
            ..clear()
            ..add(mi);
        } else if (missionItemEndsMapPathSegmentAfterPoint(item)) {
          _appendMainRouteEdges(
            home,
            waypointItems,
            waypointMissionIndices,
            edges,
            widget.mission!.items,
          );
          waypointItems.clear();
          waypointMissionIndices.clear();
        }
      }
    }
    _appendMainRouteEdges(
      home,
      waypointItems,
      waypointMissionIndices,
      edges,
      widget.mission!.items,
    );
    return edges;
  }

  void _appendMainRouteEdges(
    LatLng? home,
    List<LatLng> path,
    List<int> indices,
    List<_RouteSegEdge> edges,
    List<MissionItem> missionItems,
  ) {
    if (path.isEmpty) return;
    if (home != null &&
        missionPathSegmentShouldAnchorToHome(missionItems, indices.first)) {
      edges.add(_RouteSegEdge(home, path.first, indices.first));
    }
    for (var i = 0; i < path.length - 1; i++) {
      edges.add(_RouteSegEdge(path[i], path[i + 1], indices[i + 1]));
    }
  }

  List<Marker> _buildSegmentLabelMarkers() {
    double zoom;
    try {
      zoom = _cam.zoom;
    } catch (_) {
      return const [];
    }
    if (!MissionMapRenderPolicy.showSegmentLabels(
      waypointCount: _nonHomeWaypointCount,
      zoom: zoom,
      lowPerformanceMode: _lowPerfMap,
    )) {
      return const [];
    }

    final edges = _routeSegEdges();
    if (edges.isEmpty) return const [];

    final cam = _cam;
    final out = <Marker>[];

    for (var i = 0; i < edges.length; i++) {
      final e = edges[i];
      final pa = cam.latLngToScreenPoint(e.start);
      final pb = cam.latLngToScreenPoint(e.end);
      final dx = pb.x - pa.x;
      final dy = pb.y - pa.y;
      final screenLen = math.sqrt(dx * dx + dy * dy);
      if (MissionMapRenderPolicy.skipSegmentLabelForScreenLength(
        screenLen,
        lowPerformanceMode: _lowPerfMap,
      )) {
        continue;
      }

      final lenM = _kGeoDistance.as(LengthUnit.Meter, e.start, e.end);
      final bear = _kGeoDistance.bearing(e.start, e.end);
      final mid = _geoMidpoint(e.start, e.end);
      final angleRad = math.atan2(pb.y - pa.y, pb.x - pa.x);
      final label = '${lenM.toStringAsFixed(1)}m ${bear.toStringAsFixed(1)}°';
      out.add(
        Marker(
          point: mid,
          width: 160,
          height: 28,
          alignment: Alignment.center,
          child: Transform.rotate(
            angle: angleRad,
            alignment: Alignment.center,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                shadows: const [
                  Shadow(color: Colors.black87, blurRadius: 4),
                  Shadow(color: Colors.black54, blurRadius: 8),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return out;
  }

  /// 线段中点插入「+」与已有任务项重合时不再显示，避免盖住航点序号（与 MP 上独立标号点区分）。
  bool _segmentInsertMidConflictsWithMissionItem(LatLng midMap) {
    final m = widget.mission;
    if (m == null) return false;
    const minM = 42.0;
    for (final item in m.items) {
      if (item.seq == 0) continue;
      if (item.x == 0 && item.y == 0) continue;
      final p = _smartConvertWgs84ForMap(item.latitude, item.longitude);
      if (_kGeoDistance.as(LengthUnit.Meter, midMap, p) < minM) {
        return true;
      }
    }
    return false;
  }

  List<Marker> _buildSegmentInsertMarkers() {
    if (widget.onInsertWaypointOnSegment == null ||
        widget.isDrawingArea ||
        mapGesturesLocked) {
      return [];
    }
    final edges = _routeSegEdges();
    final hi = _hoverEdgeIndex;
    if (hi == null || hi < 0 || hi >= edges.length) return [];

    final e = edges[hi];
    final mid = _geoMidpoint(e.start, e.end);
    if (_segmentInsertMidConflictsWithMissionItem(mid)) {
      return [];
    }
    return [
      Marker(
        point: mid,
        width: 36,
        height: 36,
        alignment: Alignment.center,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () =>
                widget.onInsertWaypointOnSegment!(e.insertMissionIndex, mid),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.35),
                    blurRadius: 4,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: const Icon(Icons.add, color: Colors.green, size: 20),
            ),
          ),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // 缓存当前地图相机：多地图共用 MapController 时（主地图/小窗/全屏切换），
    // mapController.camera 可能指向另一张地图，pointToLatLng 会整体偏移。
    // flutter_map 6 只允许在 build 阶段 dependOnInheritedWidget，故在 build 缓存。
    _cachedCamera = MapCamera.of(context);
    final lowPerformance = AppPerformanceHints.lowPerformanceMode;
    final previewPointLimit = lowPerformance
        ? MapGeometryLimits.maxLowPerformancePreviewPoints
        : MapGeometryLimits.maxPreviewPoints;
    final polygonPointLimit = lowPerformance
        ? MapGeometryLimits.maxLowPerformancePolygonPoints
        : MapGeometryLimits.maxPolygonPoints;
    final simulationTrailPoints = MapGeometryLimits.sample(
      widget.simulationTrailMapPoints,
      maxPoints: previewPointLimit,
    ).where((point) => _isValidMapPoint(point)).toList(growable: false);
    final templatePreviewPoints = _boundedValidMapPoints(
      widget.templatePreviewPoints,
      maxPoints: previewPointLimit,
    );
    final templateMarkerPoints = _boundedValidMapPoints(
      templatePreviewPoints,
      maxPoints: MissionMapRenderPolicy.maxWaypointMarkerWidgets,
    );
    final surveyPolygon = _boundedValidMapPoints(
      widget.surveyPolygon ?? const <LatLng>[],
      maxPoints: polygonPointLimit,
    );
    final surveyMarkerPoints = _boundedValidMapPoints(
      surveyPolygon,
      maxPoints: MissionMapRenderPolicy.maxWaypointMarkerWidgets,
    );
    final geofencePolygon = _boundedValidMapPoints(
      widget.geofencePolygon ?? const <LatLng>[],
      maxPoints: polygonPointLimit,
    );
    final geofenceMarkerPoints = _boundedValidMapPoints(
      geofencePolygon,
      maxPoints: MissionMapRenderPolicy.maxWaypointMarkerWidgets,
    );
    final waypointBatch = _buildWaypointMarkers();
    final homeMarker = _buildHomeMarker();
    final loiterPolygons = _buildLoiterHighlightPolygons();
    final loiterDirArrows = _buildLoiterDirectionArrowPolylines();
    final polylines = _buildPolylines();
    final segmentLabelMarkers = _buildSegmentLabelMarkers();
    final segmentInsertMarkers = _buildSegmentInsertMarkers();
    final simMarker = _buildSimulationAircraftMarker();
    final templatePreviewLinePoints = <LatLng>[
      ...templatePreviewPoints,
      if (widget.templatePreviewClosed && templatePreviewPoints.length >= 3)
        templatePreviewPoints.first,
    ];
    final mapMarkers = <Marker>[
      if (homeMarker != null) homeMarker,
      ...waypointBatch.markers,
      ...segmentLabelMarkers,
      ...segmentInsertMarkers,
      if (simMarker != null) simMarker,
    ];

    return Stack(
      fit: StackFit.expand,
      children: [
        if (loiterPolygons.isNotEmpty) PolygonLayer(polygons: loiterPolygons),
        if (loiterDirArrows.isNotEmpty)
          PolylineLayer(polylines: loiterDirArrows),
        if (polylines.isNotEmpty)
          PolylineLayer(
            polylines: polylines,
          ),
        if (simulationTrailPoints.length >= 2)
          PolylineLayer(
            polylines: [
              Polyline(
                points: simulationTrailPoints,
                strokeWidth: 3.0,
                color: Colors.purpleAccent.withOpacity(0.55),
                borderStrokeWidth: 1.0,
                borderColor: Colors.white.withOpacity(0.4),
              ),
            ],
          ),
        if (waypointBatch.circles.isNotEmpty)
          CircleLayer(circles: waypointBatch.circles),
        if (mapMarkers.isNotEmpty)
          MarkerLayer(
            markers: mapMarkers,
          ),
        if (templatePreviewLinePoints.length >= 2)
          PolylineLayer(
            polylines: [
              Polyline(
                points: templatePreviewLinePoints,
                strokeWidth: 3.0,
                color: Colors.lightBlueAccent.withOpacity(0.9),
              ),
            ],
          ),
        if (templateMarkerPoints.isNotEmpty)
          MarkerLayer(
            markers: templateMarkerPoints.asMap().entries.map((entry) {
              return Marker(
                point: entry.value,
                width: 24,
                height: 24,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.lightBlueAccent.withOpacity(0.95),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: Center(
                    child: Text(
                      '${entry.key + 1}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onPrimary,
                        fontSize: AgcType.micro,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        if (surveyPolygon.isNotEmpty)
          PolygonLayer(
            polygons: [
              Polygon(
                points: surveyPolygon,
                color: Colors.blue.withOpacity(0.3),
                borderColor: Colors.blue,
                borderStrokeWidth: 2.0,
                isFilled: true,
              ),
            ],
          ),
        if (geofencePolygon.isNotEmpty)
          PolygonLayer(
            polygons: [
              Polygon(
                points: geofencePolygon,
                color: Colors.red.withOpacity(0.22),
                borderColor: Colors.redAccent,
                borderStrokeWidth: 2.5,
                isFilled: true,
              ),
            ],
          ),
        if (surveyMarkerPoints.isNotEmpty)
          MarkerLayer(
            markers: surveyMarkerPoints.asMap().entries.map((entry) {
              final index = entry.key;
              final point = entry.value;
              return Marker(
                point: point,
                width: 30,
                height: 30,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.blue,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: Center(
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onPrimary,
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        if (geofenceMarkerPoints.isNotEmpty)
          MarkerLayer(
            markers: geofenceMarkerPoints.asMap().entries.map((entry) {
              final index = entry.key;
              final point = entry.value;
              return Marker(
                point: point,
                width: 28,
                height: 28,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.redAccent,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: Center(
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        if (_isValidMapPoint(widget.geofenceRectFirstCorner))
          MarkerLayer(
            markers: [
              Marker(
                point: widget.geofenceRectFirstCorner!,
                width: 32,
                height: 32,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.redAccent,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Text(
                      '1',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  /// 构建航点标记
  /// 密集测区：普通巡航点走 [CircleLayer]；缩放/平移结束后按视野裁剪并抽样。
  _WaypointRenderBatch _buildWaypointMarkers() {
    if (widget.mission == null || widget.mission!.items.isEmpty) {
      return const _WaypointRenderBatch(markers: [], circles: []);
    }
    _invalidateStaleDragState();

    // 过滤掉HOME点（seq=0），只显示航点（从1开始），与列表保持一致
    final waypointItems =
        widget.mission!.items.where((item) => item.seq != 0).toList();

    final waypointCount = waypointItems.length;
    var zoom = 15.0;
    try {
      zoom = _cam.zoom;
    } catch (_) {}
    final sampleInterval = MissionMapRenderPolicy.markerSampleInterval(
      waypointCount: waypointCount,
      zoom: zoom,
      isMobile: _isMobileMap,
      lowPerformanceMode: _lowPerfMap,
    );
    final useCircles = MissionMapRenderPolicy.useCircleDots(
      waypointCount: waypointCount,
      isMobile: _isMobileMap,
      lowPerformanceMode: _lowPerfMap,
    );
    final cullViewport = MissionMapRenderPolicy.shouldViewportCull(
      waypointCount,
      lowPerformanceMode: _lowPerfMap,
    );
    var viewSouth = 0.0;
    var viewNorth = 0.0;
    var viewWest = 0.0;
    var viewEast = 0.0;
    var haveView = false;
    if (cullViewport) {
      try {
        final b = _cam.visibleBounds;
        viewSouth = b.south;
        viewNorth = b.north;
        viewWest = b.west;
        viewEast = b.east;
        haveView = true;
      } catch (_) {
        haveView = false;
      }
    }

    // 获取需要始终显示的航点索引（选中的和正在拖动的）
    final items = widget.mission!.items;
    final alwaysShowIndices = <int>{};
    for (final idx in widget.selectedWaypointIndices) {
      if (idx < 0 || idx >= items.length) continue;
      final li = nonHomeListIndexForMissionItemIndex(items, idx);
      if (li >= 0) alwaysShowIndices.add(li);
    }
    if (_draggingWaypointIndex != null) {
      final di = _draggingWaypointIndex!;
      if (di >= 0 && di < items.length) {
        final li = nonHomeListIndexForMissionItemIndex(items, di);
        if (li >= 0) alwaysShowIndices.add(li);
      }
    }

    // 根据采样间隔过滤航点，但始终包含需要显示的航点
    final filteredIndices = <int>{};
    for (int i = 0; i < waypointItems.length; i++) {
      if (i % sampleInterval == 0 ||
          alwaysShowIndices.contains(i) ||
          MissionMapRenderPolicy.keepFullWaypointMarker(
            waypointItems[i].command,
          )) {
        filteredIndices.add(i);
      }
    }

    MissionMapRenderPolicy.applyMandatoryWaypointSampleIndices(
      filteredIndices,
      waypointItems.length,
    );

    final filteredWaypoints = filteredIndices.toList()..sort();
    final markers = <Marker>[];
    final circles = <CircleMarker>[];
    var fullMarkerCount = 0;
    final maxFullMarkerCount = MissionMapRenderPolicy.maxWaypointMarkerWidgets;

    for (final listIndex in filteredWaypoints) {
      final item = waypointItems[listIndex];
      final displaySeq = listIndex + 1;
      final originalIndex =
          missionItemIndexForNonHomeListPosition(items, listIndex);
      if (originalIndex < 0) continue;
      final isRtl = item.command == 20;
      final hasNavMarker = isRtl ||
          MavlinkMissionCommandCatalog.showsWaypointMarkerOnMissionMap(
            seq: item.seq,
            command: item.command,
            x: item.x,
            y: item.y,
          );
      if (!hasNavMarker) {
        if ((item.command == 16 || item.command == 82) &&
            !MapGeometryLimits.isValidCoordinate(
              item.latitude,
              item.longitude,
            )) {
          if (widget.homePosition == null) continue;
        } else {
          continue;
        }
      }
      if (isRtl && widget.homePosition == null) {
        continue;
      }
      final isSelected = widget.selectedWaypointIndices.contains(originalIndex);
      final isDragging = _draggingWaypointIndex == originalIndex;
      final liveGcj =
          _liveMultiGcj != null ? _liveMultiGcj![originalIndex] : null;

      final MissionItem displayItem;
      final LatLng displayPoint;
      if (liveGcj != null) {
        displayItem = item;
        displayPoint = liveGcj;
      } else if (isDragging &&
          _draggingWaypointPosition != null &&
          !_multiDragging) {
        // 单点拖动预览：_draggingWaypointPosition 来自 pointToLatLng，已是地图显示
        // 坐标（GCJ-02/WGS84），直接使用。此前误当 WGS84 再转一次 GCJ-02，造成
        // 拖动时光标与航点错位 300-600m（工单#26/#24）。
        displayItem = item;
        displayPoint = _draggingWaypointPosition!;
      } else if (isRtl && widget.homePosition != null) {
        displayItem = item;
        displayPoint = widget.homePosition!;
      } else if (!hasNavMarker && widget.homePosition != null) {
        displayItem = item;
        displayPoint = widget.homePosition!;
      } else {
        displayItem = item;
        displayPoint =
            _smartConvertWgs84ForMap(item.latitude, item.longitude);
      }
      if (!MapGeometryLimits.isValidCoordinate(
        displayPoint.latitude,
        displayPoint.longitude,
      )) {
        continue;
      }

      final keepFull = isSelected ||
          isDragging ||
          listIndex == 0 ||
          listIndex == waypointItems.length - 1 ||
          MissionMapRenderPolicy.keepFullWaypointMarker(item.command);

      if (haveView &&
          !keepFull &&
          !MissionMapRenderPolicy.pointInPaddedBounds(
            latitude: displayPoint.latitude,
            longitude: displayPoint.longitude,
            south: viewSouth,
            north: viewNorth,
            west: viewWest,
            east: viewEast,
          )) {
        continue;
      }

      // CircleLayer is paint-based and remains cheap for dense missions. Keep
      // a strict budget for widget markers even when every item requests a
      // full marker; selected/dragged points remain selectable through the
      // layer's pointer hit-test and do not bypass the crash-safety budget.
      if (useCircles && (!keepFull || fullMarkerCount >= maxFullMarkerCount)) {
        circles.add(
          CircleMarker(
            point: displayPoint,
            radius: 5,
            color: _kDenseWaypointDotFill,
            borderColor: Colors.white,
            borderStrokeWidth: 1.1,
          ),
        );
        continue;
      }

      markers.add(
        WaypointMarker(
          key: ValueKey<String>('mwp-$originalIndex-${item.seq}-$listIndex'),
          item: displayItem,
          displaySeq: displaySeq,
          isSelected: isSelected || isDragging,
          readOnly: true,
          customPoint: displayPoint,
          onTap: () {
            widget.onWaypointTap?.call(originalIndex);
          },
          onLongPress: () {
            _beginWaypointDrag(originalIndex, displayPoint, item, displaySeq);
          },
          onDragUpdate: (newPosition) {
            if (_draggingWaypointIndex == originalIndex) {
              setState(() {
                _draggingWaypointPosition = newPosition;
              });
            }
          },
          onDragEnd: (newPosition) {
            widget.onWaypointDragEnd?.call(originalIndex, newPosition);
            setState(() {
              _draggingWaypointIndex = null;
              _draggingWaypointPosition = null;
            });
          },
        ),
      );
      if (useCircles) fullMarkerCount++;
    }

    return _WaypointRenderBatch(markers: markers, circles: circles);
  }

  /// 构建HOME点标记
  Marker? _buildSimulationAircraftMarker() {
    final position = widget.simulationPosition;
    if (!widget.simulationActive || !_isValidMapPoint(position)) {
      return null;
    }
    final h = widget.simulationHeadingDeg ?? 0.0;
    final kind =
        widget.simulationVehicleKind ?? MissionSimVehicleKind.multirotor;
    final color = switch (kind) {
      MissionSimVehicleKind.multirotor => Colors.deepPurpleAccent,
      MissionSimVehicleKind.fixedWing => Colors.lightBlueAccent,
      MissionSimVehicleKind.vtolFixedWing => Colors.amber.shade700,
      MissionSimVehicleKind.helicopter => Colors.tealAccent,
      MissionSimVehicleKind.rover => Colors.green.shade600,
      MissionSimVehicleKind.boat => Colors.cyan.shade600,
      MissionSimVehicleKind.blimp => Colors.orange.shade400,
      MissionSimVehicleKind.sub => Colors.indigo.shade400,
      MissionSimVehicleKind.antennaTracker => Colors.blueGrey.shade400,
    };
    final icon = switch (kind) {
      MissionSimVehicleKind.multirotor => Icons.airplanemode_active,
      MissionSimVehicleKind.fixedWing => Icons.airplanemode_active,
      MissionSimVehicleKind.vtolFixedWing => Icons.flight_takeoff,
      MissionSimVehicleKind.helicopter => Icons.airplanemode_active,
      MissionSimVehicleKind.rover => Icons.directions_car_filled,
      MissionSimVehicleKind.boat => Icons.directions_boat_filled,
      MissionSimVehicleKind.blimp => Icons.cloud,
      MissionSimVehicleKind.sub => Icons.water,
      MissionSimVehicleKind.antennaTracker => Icons.settings_input_antenna,
    };
    return Marker(
      point: position!,
      width: 52,
      height: 52,
      alignment: Alignment.center,
      child: Transform.rotate(
        angle: h * math.pi / 180.0,
        child: Icon(
          icon,
          color: color,
          size: 44,
          shadows: const [
            Shadow(color: Colors.black87, blurRadius: 5),
            Shadow(color: Colors.white54, blurRadius: 2),
          ],
        ),
      ),
    );
  }

  /// 多选拖动且勾选 HOME：在图层内根据锚点平移计算 HOME 显示位置（不依赖父级每帧 setState）。
  LatLng? _multiDragHomeDisplayGcj() {
    if (!_multiDragging ||
        _liveMultiGcj == null ||
        _liveMultiGcj!.isEmpty ||
        !widget.isHomeSelected ||
        _multiDragHomeBaseGcj == null ||
        widget.mission == null) {
      return null;
    }
    final anchor = _liveMultiGcj!.entries.first;
    final anchorIndex = anchor.key;
    if (anchorIndex < 0 || anchorIndex >= widget.mission!.items.length)
      return null;
    final anchorItem = widget.mission!.items[anchorIndex];
    final anchorOldGcj =
        _smartConvertWgs84ForMap(anchorItem.latitude, anchorItem.longitude);
    final dLat = anchor.value.latitude - anchorOldGcj.latitude;
    final dLng = anchor.value.longitude - anchorOldGcj.longitude;
    final base = _multiDragHomeBaseGcj!;
    return LatLng(base.latitude + dLat, base.longitude + dLng);
  }

  LatLng _resolvedHomeDisplayGcj() {
    if (_pointerHomeDragGcj != null && widget.isHomeDragging) {
      return _pointerHomeDragGcj!;
    }
    final multi = _multiDragHomeDisplayGcj();
    if (multi != null) return multi;
    return widget.draggingHomePosition ?? widget.homePosition!;
  }

  Marker? _buildHomeMarker() {
    if (widget.homePosition == null) {
      debugPrint('⚠️ [MissionMapEmbeddedLayers] HOME点位置为null，不显示HOME点标记');
      return null;
    }

    final displayPosition = _resolvedHomeDisplayGcj();
    if (!_isValidMapPoint(displayPosition)) return null;

    return Marker(
      point: displayPosition,
      width: 56,
      height: 56,
      alignment: Alignment.center,
      child: IgnorePointer(
        child: SizedBox(
          width: 56,
          height: 56,
          child: Center(
            child: Container(
              width: widget.isHomeSelected || widget.isHomeDragging ? 40 : 36,
              height: widget.isHomeSelected || widget.isHomeDragging ? 40 : 36,
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.9),
                shape: BoxShape.circle,
                border: Border.all(
                  color: widget.isHomeSelected || widget.isHomeDragging
                      ? Colors.yellow
                      : Colors.white,
                  width: widget.isHomeSelected || widget.isHomeDragging ? 3 : 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.5),
                    blurRadius: 6,
                    spreadRadius: 3,
                  ),
                ],
              ),
              child: Icon(
                Icons.home,
                color: Colors.white,
                size: widget.isHomeSelected || widget.isHomeDragging ? 22 : 20,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _appendPathDedup(List<LatLng> path, List<LatLng> seg) {
    const eps = 1e-9;
    for (final p in seg) {
      if (path.isEmpty) {
        path.add(p);
        continue;
      }
      final q = path.last;
      if ((p.latitude - q.latitude).abs() < eps &&
          (p.longitude - q.longitude).abs() < eps) {
        continue;
      }
      path.add(p);
    }
  }

  bool _isValidMapPoint(LatLng? point) {
    return point != null &&
        MapGeometryLimits.isValidCoordinate(
          point.latitude,
          point.longitude,
        );
  }

  List<LatLng> _boundedValidMapPoints(
    List<LatLng> points, {
    required int maxPoints,
  }) {
    final sampled = MapGeometryLimits.sample(points, maxPoints: maxPoints);
    return sampled
        .where((point) => _isValidMapPoint(point))
        .toList(growable: false);
  }

  List<LatLng> _buildLoiterAwarePath(LatLng? home, List<_NavKnot> knots) {
    if (knots.isEmpty) return [];
    LatLng? anchor = home;
    final path = <LatLng>[];
    var i = 0;
    while (i < knots.length) {
      final k = knots[i];
      if (MissionLoiterPreviewGeometry.isLoiterCommand(k.item.command)) {
        final itLoiter = k.item.normalizeLegacyLoiterParams();
        final r = MissionLoiterPreviewGeometry.radiusMeters(
          itLoiter,
          vehicleDefaultLoiterM: widget.vehicleLoiterRadiusMeters,
        );
        final nextMap = i + 1 < knots.length ? knots[i + 1].mapPoint : null;
        final seg = MissionLoiterPreviewGeometry.polylineThroughLoiter(
          anchor,
          k.mapPoint,
          nextMap,
          r,
        );
        _appendPathDedup(path, seg);
        anchor = nextMap ?? (path.isNotEmpty ? path.last : k.mapPoint);
        i += 1;
        if (nextMap != null) {
          i += 1;
        }
        continue;
      }
      if (anchor != null) {
        _appendPathDedup(path, [anchor, k.mapPoint]);
      } else {
        _appendPathDedup(path, [k.mapPoint]);
      }
      anchor = k.mapPoint;
      i += 1;
    }
    return path;
  }

  List<Polygon> _buildLoiterHighlightPolygons() {
    final polys = <Polygon>[];
    if (widget.mission == null) return polys;

    final loiterMissionIndices = <int>[];
    for (var mi = 0; mi < widget.mission!.items.length; mi++) {
      final it = widget.mission!.items[mi];
      if (it.seq == 0) continue;
      if (!MissionLoiterPreviewGeometry.isLoiterCommand(it.command)) continue;
      if (it.x == 0 && it.y == 0) continue;
      loiterMissionIndices.add(mi);
    }

    for (var j = 0; j < loiterMissionIndices.length; j++) {
      final mi = loiterMissionIndices[j];
      final it = widget.mission!.items[mi].normalizeLegacyLoiterParams();
      final center = _smartConvertWgs84ForMap(it.latitude, it.longitude);
      final r = MissionLoiterPreviewGeometry.radiusMeters(
        it,
        vehicleDefaultLoiterM: widget.vehicleLoiterRadiusMeters,
      );
      if (!MapGeometryLimits.isValidCoordinate(
            center.latitude,
            center.longitude,
          ) ||
          !r.isFinite ||
          r <= 0) {
        continue;
      }
      final ring = MissionLoiterPreviewGeometry.circleRing(
        center,
        r,
        segments: _lowPerfMap ? 24 : 48,
      );
      final first = j == 0;
      final last = j == loiterMissionIndices.length - 1;
      late final Color fill;
      late final Color border;
      if (first && last) {
        fill = Colors.teal.withOpacity(0.14);
        border = Colors.teal.withOpacity(0.65);
      } else if (first) {
        fill = Colors.green.withOpacity(0.14);
        border = Colors.green.withOpacity(0.65);
      } else if (last) {
        fill = Colors.deepOrange.withOpacity(0.14);
        border = Colors.deepOrange.withOpacity(0.7);
      } else {
        fill = Colors.cyan.withOpacity(0.1);
        border = Colors.cyan.withOpacity(0.55);
      }
      polys.add(
        Polygon(
          points: ring,
          color: fill,
          borderColor: border,
          borderStrokeWidth: 2,
          isFilled: true,
        ),
      );
    }
    return polys;
  }

  /// 每个盘旋航点都标顺/逆时针方向。
  List<Polyline> _buildLoiterDirectionArrowPolylines() {
    final out = <Polyline>[];
    if (widget.mission == null) return out;

    final loiterMissionIndices = <int>[];
    for (var mi = 0; mi < widget.mission!.items.length; mi++) {
      final it = widget.mission!.items[mi];
      if (it.seq == 0) continue;
      if (!MissionLoiterPreviewGeometry.isLoiterCommand(it.command)) continue;
      if (it.x == 0 && it.y == 0) continue;
      loiterMissionIndices.add(mi);
    }

    for (var j = 0; j < loiterMissionIndices.length; j++) {
      final first = j == 0;
      final last = j == loiterMissionIndices.length - 1;
      final itRaw = widget.mission!.items[loiterMissionIndices[j]];

      final it = itRaw.normalizeLegacyLoiterParams();
      final center = _smartConvertWgs84ForMap(it.latitude, it.longitude);
      final r = MissionLoiterPreviewGeometry.radiusMeters(
        it,
        vehicleDefaultLoiterM: widget.vehicleLoiterRadiusMeters,
      );
      if (!MapGeometryLimits.isValidCoordinate(
            center.latitude,
            center.longitude,
          ) ||
          !r.isFinite ||
          r <= 0) {
        continue;
      }
      final cw = MissionLoiterPreviewGeometry.loiterClockwise(it);

      late final Color stroke;
      if (first && last) {
        stroke = Colors.teal.shade700;
      } else if (first) {
        stroke = Colors.green.shade800;
      } else if (last) {
        stroke = Colors.deepOrange.shade800;
      } else {
        stroke = Colors.cyan.shade800;
      }

      final arcStart =
          (first && last) ? 90.0 : (first ? 82.0 : (last ? 262.0 : 90.0));

      for (final path in MissionLoiterPreviewGeometry.loiterDirectionArrowPaths(
        center: center,
        radiusM: r,
        clockwise: cw,
        arcStartBearingDeg: arcStart,
      )) {
        if (path.length >= 2) {
          out.add(
            Polyline(
              points: path,
              strokeWidth: 3.2,
              color: stroke,
              borderStrokeWidth: 1.2,
              borderColor: Colors.white.withOpacity(0.9),
            ),
          );
        }
      }
    }
    return out;
  }

  /// 构建航线（含盘旋半径圆预览与近似圆弧航迹）
  List<Polyline> _buildPolylines() {
    if (widget.mission == null || widget.mission!.items.isEmpty) {
      return [];
    }

    final home = widget.homePosition;
    final polylines = <Polyline>[];
    final knots = <_NavKnot>[];
    final pathPointLimit = AppPerformanceHints.lowPerformanceMode
        ? MapGeometryLimits.maxLowPerformancePreviewPoints
        : MapGeometryLimits.maxPreviewPoints;
    List<LatLng> boundedPath(List<LatLng> path) => MapGeometryLimits.sample(
          path,
          maxPoints: pathPointLimit,
        );
    List<LatLng> buildMissionPath(LatLng? anchor, List<_NavKnot> pathKnots) {
      return boundedPath(_buildLoiterAwarePath(anchor, pathKnots));
    }

    int? segmentFirstKnotMissionIndex;
    const sw = 3.0;
    final densePath = _nonHomeWaypointCount >=
        MissionMapRenderPolicy.denseCircleThreshold(
          isMobile: _isMobileMap,
          lowPerformanceMode: _lowPerfMap,
        );
    final borderW = densePath ? 0.0 : 1.0;
    final blue = Colors.blue.withOpacity(0.7);
    final borderC = Colors.white.withOpacity(0.5);
    final missionItems = widget.mission!.items;

    LatLng? pathAnchorHome() {
      if (segmentFirstKnotMissionIndex == null) return home;
      return missionPathSegmentShouldAnchorToHome(
        missionItems,
        segmentFirstKnotMissionIndex!,
      )
          ? home
          : null;
    }

    void flushKnotsToBlue() {
      if (knots.isEmpty) return;
      final path = buildMissionPath(pathAnchorHome(), knots);
      if (path.length >= 2) {
        polylines.add(
          Polyline(
            points: path,
            strokeWidth: sw,
            color: blue,
            borderStrokeWidth: borderW,
            borderColor: borderC,
          ),
        );
      }
      knots.clear();
      segmentFirstKnotMissionIndex = null;
    }

    for (var mi = 0; mi < missionItems.length; mi++) {
      final item = missionItems[mi];
      if (item.seq == 0) continue;

      final command = item.command;
      if (command == 20) {
        if (home != null && knots.isNotEmpty) {
          final path = buildMissionPath(pathAnchorHome(), knots);
          if (path.length >= 2) {
            polylines.add(
              Polyline(
                points: path,
                strokeWidth: sw,
                color: blue,
                borderStrokeWidth: borderW,
                borderColor: borderC,
              ),
            );
            polylines.add(
              Polyline(
                points: [path.last, home],
                strokeWidth: sw,
                color: Colors.orange.withOpacity(0.7),
                borderStrokeWidth: borderW,
                borderColor: borderC,
              ),
            );
          } else if (path.length == 1) {
            polylines.add(
              Polyline(
                points: [path.first, home],
                strokeWidth: sw,
                color: Colors.orange.withOpacity(0.7),
                borderStrokeWidth: borderW,
                borderColor: borderC,
              ),
            );
          }
          knots.clear();
          segmentFirstKnotMissionIndex = null;
        }
      } else if (missionItemContributesToMapPathPolyline(item)) {
        final knot = _NavKnot(
          item,
          _smartConvertWgs84ForMap(item.latitude, item.longitude),
        );
        if (!MapGeometryLimits.isValidCoordinate(
          knot.mapPoint.latitude,
          knot.mapPoint.longitude,
        )) {
          continue;
        }
        segmentFirstKnotMissionIndex ??= mi;
        knots.add(knot);

        if (missionItemRestartsMapPathSegmentAfterPoint(item)) {
          flushKnotsToBlue();
          segmentFirstKnotMissionIndex = mi;
          knots.add(knot);
        } else if (missionItemEndsMapPathSegmentAfterPoint(item)) {
          flushKnotsToBlue();
        }
      }
    }

    flushKnotsToBlue();

    final policy = widget.executionPolicyPreview;
    if (policy != null) {
      polylines.addAll(
        buildMissionExecutionPolicyPreviewPolylines(
          mission: widget.mission!,
          policy: policy,
          toMap: _smartConvertWgs84ForMap,
        ),
      );
    }

    return polylines;
  }

}
