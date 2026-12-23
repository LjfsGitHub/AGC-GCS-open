import 'dart:async';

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
import '../utils/mission_loiter_preview_geometry.dart';
import '../utils/mission_map_policy_preview.dart';
import '../utils/mission_map_render_policy.dart';
import '../utils/map_geometry_limits.dart';
import '../config/app_performance_hints.dart';
import '../utils/platform_desktop.dart';
import '../screens/map_settings_screen.dart'; // 地图源类型
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

class _NavKnot {
  final MissionItem item;
  final LatLng mapPoint;

  const _NavKnot(this.item, this.mapPoint);
}

/// 任务地图组件
class MissionMapWidget extends StatefulWidget {
  final MapController mapController;
  final List<TileLayer> tileLayers;
  final Mission? mission;
  final LatLng? center;
  final double? zoom;
  final Set<int> selectedWaypointIndices;
  final Function(LatLng)? onMapTap; // 单击
  final Function(LatLng)? onMapDoubleTap; // 双击
  final Function(int)? onWaypointTap;
  final Function(int)? onWaypointLongPress;
  final Function(int, LatLng)? onWaypointDragUpdate; // 拖动过程中实时更新
  final Function(int, LatLng)? onWaypointDragEnd;
  final void Function(Map<int, LatLng>)? onMultiWaypointDragUpdate;
  final void Function(Map<int, LatLng>)? onMultiWaypointDragEnd;
  final List<LatLng>? surveyPolygon; // 区域绘制多边形
  final bool isDrawingArea; // 是否正在绘制区域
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
  final double? vehicleLoiterRadiusMeters;
  final MissionExecutionPolicy? executionPolicyPreview;

  const MissionMapWidget({
    super.key,
    required this.mapController,
    required this.tileLayers,
    this.mission,
    this.center,
    this.zoom,
    this.selectedWaypointIndices = const <int>{},
    this.onMapTap,
    this.onMapDoubleTap,
    this.onWaypointTap,
    this.onWaypointLongPress,
    this.onWaypointDragUpdate,
    this.onWaypointDragEnd,
    this.onMultiWaypointDragUpdate,
    this.onMultiWaypointDragEnd,
    this.surveyPolygon,
    this.isDrawingArea = false,
    this.homePosition,
    this.isHomeSelected = false,
    this.isHomeDragging = false,
    this.draggingHomePosition,
    this.onHomeTap,
    this.onHomeLongPress,
    this.onHomeDragUpdate,
    this.onHomeDragEnd,
    this.mapSource, // 地图源类型（用于坐标转换）
    this.vehicleLoiterRadiusMeters,
    this.executionPolicyPreview,
  });

  @override
  State<MissionMapWidget> createState() => _MissionMapWidgetState();
}

class _MissionMapWidgetState extends State<MissionMapWidget> {
  int? _draggingWaypointIndex;
  LatLng? _draggingWaypointPosition; // 拖动中的临时位置
  bool _multiDragging = false;
  Map<int, LatLng>? _multiDragStartGcj;
  LatLng? _pointerStartGcj;
  Map<int, LatLng>? _liveMultiGcj;
  Timer? _singleTapTimer;
  LatLng? _pendingSingleTapPoint;
  @override
  void dispose() {
    _singleTapTimer?.cancel();
    _singleTapTimer = null;
    super.dispose();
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
      } else {
        _multiDragging = false;
        _multiDragStartGcj = null;
        _pointerStartGcj = null;
        _liveMultiGcj = null;
        _draggingWaypointPosition = displayPoint;
      }
    });
    widget.onWaypointLongPress?.call(originalIndex);
  }

  @override
  Widget build(BuildContext context) {
    // 构建航点标记
    final markers = _buildWaypointMarkers();

    // 构建HOME点标记
    final homeMarker = _buildHomeMarker();

    // 构建航线
    final loiterPolygons = _buildLoiterHighlightPolygons();
    final loiterDirArrows = _buildLoiterDirectionArrowPolylines();
    final polylines = _buildPolylines();

    return Listener(
      onPointerMove: (event) {
        // 拖动过程中实时更新位置
        if (_draggingWaypointIndex != null &&
            _multiDragging &&
            _multiDragStartGcj != null &&
            _multiDragStartGcj!.isNotEmpty) {
          try {
            final cur = widget.mapController.camera.pointToLatLng(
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
            });
            widget.onMultiWaypointDragUpdate?.call(newMap);
          } catch (e) {
            debugPrint('❌ [多选拖动] 坐标转换失败: $e');
          }
        } else if (_draggingWaypointIndex != null && !_multiDragging) {
          // 将屏幕坐标转换为地图坐标
          try {
            final point = widget.mapController.camera.pointToLatLng(
              CustomPoint(event.localPosition.dx, event.localPosition.dy),
            );
            setState(() {
              _draggingWaypointPosition = point;
            });
            widget.onWaypointDragUpdate?.call(_draggingWaypointIndex!, point);
          } catch (e) {
            debugPrint('❌ [拖动] 坐标转换失败: $e');
          }
        } else if (widget.isHomeDragging) {
          // HOME点拖动
          try {
            final point = widget.mapController.camera.pointToLatLng(
              CustomPoint(event.localPosition.dx, event.localPosition.dy),
            );
            widget.onHomeDragUpdate?.call(point);
          } catch (e) {
            debugPrint('❌ [HOME拖动] 坐标转换失败: $e');
          }
        }
      },
      onPointerUp: (event) {
        // 拖动结束
        if (_draggingWaypointIndex != null) {
          if (_multiDragging &&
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
            });
          } else {
            // 检查是否真正拖动（位置是否改变）
            if (_draggingWaypointPosition != null) {
              // 用户真正拖动过，更新位置
              try {
                final point = widget.mapController.camera.pointToLatLng(
                  CustomPoint(event.localPosition.dx, event.localPosition.dy),
                );
                final finalPosition = _draggingWaypointPosition ?? point;
                debugPrint(
                    '🎯 [拖动结束] seq=${_draggingWaypointIndex}, 最终位置: 纬度=${finalPosition.latitude.toStringAsFixed(6)}, 经度=${finalPosition.longitude.toStringAsFixed(6)}');
                widget.onWaypointDragEnd
                    ?.call(_draggingWaypointIndex!, finalPosition);
              } catch (e) {
                debugPrint('❌ [拖动结束] 坐标转换失败: $e');
                // 转换失败，使用最后已知位置
                if (_draggingWaypointPosition != null) {
                  debugPrint(
                      '🎯 [拖动结束] 使用最后已知位置: 纬度=${_draggingWaypointPosition!.latitude.toStringAsFixed(6)}, 经度=${_draggingWaypointPosition!.longitude.toStringAsFixed(6)}');
                  widget.onWaypointDragEnd?.call(
                      _draggingWaypointIndex!, _draggingWaypointPosition!);
                }
              }
            } else {
              // 用户只是点击而没有拖动，取消拖动状态
              debugPrint('ℹ️ [拖动取消] 用户只是点击而没有拖动，取消拖动状态');
            }
            setState(() {
              _draggingWaypointIndex = null;
              _draggingWaypointPosition = null;
              _multiDragging = false;
              _multiDragStartGcj = null;
              _pointerStartGcj = null;
              _liveMultiGcj = null;
            });
          }
        } else if (widget.isHomeDragging) {
          // HOME点拖动结束
          // 检查是否真正拖动（位置是否改变）
          if (widget.draggingHomePosition != null) {
            // 用户真正拖动过，更新位置
            try {
              final point = widget.mapController.camera.pointToLatLng(
                CustomPoint(event.localPosition.dx, event.localPosition.dy),
              );
              final finalPosition = widget.draggingHomePosition ?? point;
              debugPrint(
                  '🎯 [HOME拖动结束] 最终位置: 纬度=${finalPosition.latitude.toStringAsFixed(6)}, 经度=${finalPosition.longitude.toStringAsFixed(6)}');
              widget.onHomeDragEnd?.call(finalPosition);
            } catch (e) {
              debugPrint('❌ [HOME拖动结束] 坐标转换失败: $e');
              // 转换失败，使用最后已知位置
              if (widget.draggingHomePosition != null) {
                debugPrint(
                    '🎯 [HOME拖动结束] 使用最后已知位置: 纬度=${widget.draggingHomePosition!.latitude.toStringAsFixed(6)}, 经度=${widget.draggingHomePosition!.longitude.toStringAsFixed(6)}');
                widget.onHomeDragEnd?.call(widget.draggingHomePosition!);
              }
            }
          } else {
            // 用户只是点击而没有拖动，取消拖动状态
            debugPrint('ℹ️ [HOME拖动取消] 用户只是点击而没有拖动，取消拖动状态');
            // 调用onHomeDragEnd但不更新位置（传递当前位置）
            widget.onHomeDragEnd
                ?.call(widget.homePosition ?? const LatLng(0, 0));
          }
        }
      },
      child: Stack(
        children: [
          FlutterMap(
            mapController: widget.mapController,
            options: MapOptions(
              initialCenter:
                  widget.center ?? const LatLng(39.9042, 116.4074), // 默认北京
              initialZoom: widget.zoom ?? 15.0,
              onTap: (tapPosition, point) {
                if (_draggingWaypointIndex == null && !widget.isHomeDragging) {
                  if (_singleTapTimer != null && _singleTapTimer!.isActive) {
                    _singleTapTimer?.cancel();
                    _singleTapTimer = null;
                    _pendingSingleTapPoint = null;
                    widget.onMapDoubleTap?.call(point);
                  } else {
                    _pendingSingleTapPoint = point;
                    _singleTapTimer =
                        Timer(const Duration(milliseconds: 240), () {
                      final p = _pendingSingleTapPoint;
                      _pendingSingleTapPoint = null;
                      if (p != null) {
                        widget.onMapTap?.call(p);
                      }
                    });
                  }
                }
              },
              interactionOptions: InteractionOptions(
                flags: (_draggingWaypointIndex != null || widget.isHomeDragging)
                    ? InteractiveFlag.none // 拖动时禁用地图交互
                    : InteractiveFlag.all &
                        ~InteractiveFlag.rotate &
                        ~InteractiveFlag.doubleTapZoom, // 禁用旋转与双击放大
              ),
            ),
            children: [
              // 地图图层
              ...widget.tileLayers,

              // 盘旋半径高亮圆
              if (loiterPolygons.isNotEmpty)
                PolygonLayer(polygons: loiterPolygons),

              // 盘旋方向箭头
              if (loiterDirArrows.isNotEmpty)
                PolylineLayer(polylines: loiterDirArrows),

              // 航线图层
              if (polylines.isNotEmpty)
                PolylineLayer(
                  polylines: polylines,
                ),

              // HOME点标记图层（优先显示，在航点下方）
              if (homeMarker != null)
                MarkerLayer(
                  markers: [homeMarker],
                ),

              // 航点标记图层
              if (markers.isNotEmpty)
                MarkerLayer(
                  markers: markers,
                ),

              // 区域绘制多边形图层
              if (widget.surveyPolygon != null &&
                  widget.surveyPolygon!.isNotEmpty)
                PolygonLayer(
                  polygons: [
                    Polygon(
                      points: widget.surveyPolygon!,
                      color: Colors.blue.withOpacity(0.3),
                      borderColor: Colors.blue,
                      borderStrokeWidth: 2.0,
                      isFilled: true,
                    ),
                  ],
                ),

              // 区域绘制点标记
              if (widget.surveyPolygon != null &&
                  widget.surveyPolygon!.isNotEmpty)
                MarkerLayer(
                  markers: widget.surveyPolygon!.asMap().entries.map((entry) {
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
            ],
          ),
          // 区域绘制提示（放在最顶部）
          if (widget.isDrawingArea)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.9),
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(8),
                    bottomRight: Radius.circular(8),
                  ),
                ),
                child: Center(
                  child: Text(
                    widget.surveyPolygon != null &&
                            widget.surveyPolygon!.isNotEmpty
                        ? '${AppText.ui('已绘制 ')}${widget.surveyPolygon!.length}${AppText.ui(' 个点，继续点击添加')}'
                        : AppText.ui('点击地图开始绘制区域（至少需要3个点）'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 构建航点标记
  /// 性能优化：当航点数量很多时，根据缩放级别进行采样以减少渲染负担
  List<Marker> _buildWaypointMarkers() {
    if (widget.mission == null || widget.mission!.items.isEmpty) {
      return [];
    }

    // 过滤掉HOME点（seq=0），只显示航点（从1开始），与列表保持一致
    final waypointItems =
        widget.mission!.items.where((item) => item.seq != 0).toList();

    final waypointCount = waypointItems.length;
    var zoom = 15.0;
    try {
      zoom = widget.mapController.camera.zoom;
    } catch (_) {}
    final sampleInterval = MissionMapRenderPolicy.markerSampleInterval(
      waypointCount: waypointCount,
      zoom: zoom,
      isMobile: !isDesktopPlatform,
      lowPerformanceMode: AppPerformanceHints.lowPerformanceMode,
    );

    final items = widget.mission!.items;
    // 获取需要始终显示的航点索引（选中的和正在拖动的）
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
      if (i % sampleInterval == 0 || alwaysShowIndices.contains(i)) {
        filteredIndices.add(i);
      }
    }

    MissionMapRenderPolicy.applyMandatoryWaypointSampleIndices(
      filteredIndices,
      waypointItems.length,
    );

    final filteredWaypoints = filteredIndices.toList()..sort();

    return filteredWaypoints.expand((listIndex) {
      final item = waypointItems[listIndex];
      final displaySeq = listIndex + 1; // 显示序号（从1开始）
      final originalIndex =
          missionItemIndexForNonHomeListPosition(items, listIndex);
      if (originalIndex < 0) return const <Marker>[];
      if (!MavlinkMissionCommandCatalog.showsWaypointMarkerOnMissionMap(
        seq: item.seq,
        command: item.command,
        x: item.x,
        y: item.y,
      )) {
        return const <Marker>[];
      }
      final isSelected = widget.selectedWaypointIndices.contains(originalIndex);
      final isDragging = _draggingWaypointIndex == originalIndex;
      final liveGcj =
          _liveMultiGcj != null ? _liveMultiGcj![originalIndex] : null;

      // 如果正在拖动，使用拖动中的临时位置
      // 注意：x是纬度，y是经度
      final MissionItem displayItem;
      final LatLng displayPoint;
      if (liveGcj != null) {
        displayItem = item;
        displayPoint = liveGcj;
      } else {
        displayItem = isDragging &&
                _draggingWaypointPosition != null &&
                !_multiDragging
            ? item.copyWith(
                x: (_draggingWaypointPosition!.latitude * 1e7).round(), // x是纬度
                y: (_draggingWaypointPosition!.longitude * 1e7).round(), // y是经度
              )
            : item;
        displayPoint = _smartConvertWgs84ForMap(
            displayItem.latitude, displayItem.longitude);
      }
      if (!MapGeometryLimits.isValidCoordinate(
        displayPoint.latitude,
        displayPoint.longitude,
      )) {
        return const <Marker>[];
      }

      return [
        WaypointMarker(
          key: ValueKey<String>('mwp-$originalIndex-${item.seq}-$listIndex'),
          item: displayItem,
          displaySeq: displaySeq, // 传递显示序号（从1开始）
          isSelected: isSelected || isDragging,
          customPoint: displayPoint, // 传递转换后的坐标用于显示
          onTap: () {
            widget.onWaypointTap?.call(originalIndex);
          },
          onLongPress: () {
            _beginWaypointDrag(originalIndex, displayPoint, item, displaySeq);
          },
          onDragUpdate: (newPosition) {
            // 拖动过程中实时更新
            if (_draggingWaypointIndex == originalIndex) {
              setState(() {
                _draggingWaypointPosition = newPosition;
              });
              widget.onWaypointDragUpdate
                  ?.call(originalIndex, newPosition); // 使用原始索引
            }
          },
          onDragEnd: (newPosition) {
            // 拖动结束
            widget.onWaypointDragEnd
                ?.call(originalIndex, newPosition); // 使用原始索引
            setState(() {
              _draggingWaypointIndex = null;
              _draggingWaypointPosition = null;
            });
          },
        ),
      ];
    }).toList();
  }

  /// 构建HOME点标记
  Marker? _buildHomeMarker() {
    if (widget.homePosition == null) {
      debugPrint('⚠️ [MissionMapWidget] HOME点位置为null，不显示HOME点标记');
      return null;
    }

    // 使用拖动中的位置或实际位置
    final displayPosition = widget.draggingHomePosition ?? widget.homePosition!;
    if (!MapGeometryLimits.isValidCoordinate(
      displayPosition.latitude,
      displayPosition.longitude,
    )) {
      return null;
    }

    return Marker(
      point: displayPosition,
      width: 50,
      height: 50,
      alignment: Alignment.center,
      child: GestureDetector(
        onTap: () {
          if (!widget.isHomeDragging) {
            widget.onHomeTap?.call();
          }
        },
        onLongPress: () {
          // 长按也用于开始拖动（与点击行为一致）
          widget.onHomeLongPress?.call();
        },
        onPanStart: (details) {
          // 开始拖动（通过拖动手势，这是主要的拖动方式）
          widget.onHomeLongPress?.call();
        },
        child: Container(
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
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.home,
                  color: Colors.white,
                  size:
                      widget.isHomeSelected || widget.isHomeDragging ? 28 : 24,
                ),
                if (widget.isHomeSelected || widget.isHomeDragging)
                  Text(
                    'HOME',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimary,
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                      shadows: const [
                        Shadow(
                          color: Colors.black,
                          blurRadius: 2,
                        ),
                      ],
                    ),
                  ),
              ],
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
      final ring = MissionLoiterPreviewGeometry.circleRing(center, r);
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

    final rawHome = widget.homePosition;
    final home = rawHome != null &&
            MapGeometryLimits.isValidCoordinate(
              rawHome.latitude,
              rawHome.longitude,
            )
        ? rawHome
        : null;
    final polylines = <Polyline>[];
    final knots = <_NavKnot>[];
    final pathPointLimit = AppPerformanceHints.lowPerformanceMode
        ? MapGeometryLimits.maxLowPerformancePreviewPoints
        : MapGeometryLimits.maxPreviewPoints;
    List<LatLng> boundedPath(List<LatLng> path) => MapGeometryLimits.sample(
          path,
          maxPoints: pathPointLimit,
        );
    int? segmentFirstKnotMissionIndex;
    const sw = 3.0;
    const borderW = 1.0;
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
      final path = boundedPath(_buildLoiterAwarePath(pathAnchorHome(), knots));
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
      if (item.seq == 0) continue; // 跳过HOME点

      final command = item.command;

      if (command == 20) {
        // MAV_CMD_NAV_RETURN_TO_LAUNCH (返航)
        if (home != null && knots.isNotEmpty) {
          final path =
              boundedPath(_buildLoiterAwarePath(pathAnchorHome(), knots));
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
    if (policy != null && widget.mission != null) {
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
