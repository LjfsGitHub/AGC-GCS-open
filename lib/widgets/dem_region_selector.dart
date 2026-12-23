import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../screens/map_settings_screen.dart';
import '../providers/cached_tile_provider.dart';
import '../services/storage_service.dart';
import '../services/dem_download_service.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import 'dart:math' as math;
import 'package:flutter_map/src/map/camera/camera.dart';
import 'package:flutter_map/src/map/camera/camera.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// DEM区域选择器
/// 允许用户在地图上选择区域并下载DEM数据
class DemRegionSelector extends StatefulWidget {
  final Function(DemBounds)? onRegionSelected;
  final Function(DemBounds)? onRegionChanged;

  const DemRegionSelector({
    super.key,
    this.onRegionSelected,
    this.onRegionChanged,
  });

  @override
  State<DemRegionSelector> createState() => _DemRegionSelectorState();
}

class _DemRegionSelectorState extends State<DemRegionSelector> {
  final MapController _mapController = MapController();
  LatLng? _startPoint;
  LatLng? _endPoint;
  DemBounds? _selectedBounds;
  bool _isDrawing = false;
  bool _isSelectionMode = true; // true=选择模式（绘制选择框），false=浏览模式（移动地图）
  Offset? _panStartPosition; // 记录拖拽开始位置，用于区分是绘制还是移动地图

  MapSourceType _currentMapSource = MapSourceType.tianditu;
  int _currentMapLayerType = 1; // 默认矢量图

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    _loadMapSource();
  }

  void _loadMapSource() {
    final storageService = StorageService();
    final savedIndex = storageService.getMapSourceIndex();
    if (savedIndex != null &&
        savedIndex >= 0 &&
        savedIndex < MapSourceType.values.length) {
      setState(() {
        _currentMapSource = MapSourceType.values[savedIndex];
      });
    }
  }

  List<Widget> _buildMapLayers() {
    final source = _getMapSourceString();
    final layerType = _getLayerTypeString();
    TileProvider getTileProvider(String source, String layerType) {
      return CachedTileProvider(
        source: source,
        layerType: layerType,
      );
    }

    switch (_currentMapSource) {
      case MapSourceType.tianditu:
        return [
          TileLayer(
            key: ValueKey('base_${_currentMapLayerType}'),
            urlTemplate: _getTiandituBaseLayerUrl(),
            subdomains: const ['0', '1', '2', '3', '4', '5', '6', '7'],
            userAgentPackageName: 'com.agc.groundcontrol',
            maxZoom: 18,
            minZoom: 3,
            tileProvider: getTileProvider(source, layerType),
          ),
          TileLayer(
            key: ValueKey('label_${_currentMapLayerType}'),
            urlTemplate: _getTiandituLabelLayerUrl(),
            subdomains: const ['0', '1', '2', '3', '4', '5', '6', '7'],
            userAgentPackageName: 'com.agc.groundcontrol',
            maxZoom: 18,
            minZoom: 3,
            tileProvider: getTileProvider(source, '${layerType}_label'),
          ),
        ];
      case MapSourceType.google:
        return [
          TileLayer(
            key: ValueKey('google_${_currentMapLayerType}'),
            urlTemplate: _getGoogleTileUrl(),
            subdomains: const ['0', '1', '2', '3'],
            userAgentPackageName: 'com.agc.groundcontrol',
            maxZoom: 18,
            minZoom: 3,
            tileProvider: getTileProvider(source, layerType),
          ),
        ];
      case MapSourceType.gaode:
        return [
          TileLayer(
            key: ValueKey('gaode_${_currentMapLayerType}'),
            urlTemplate: _getGaodeTileUrl(),
            subdomains: const ['01', '02', '03', '04'],
            userAgentPackageName: 'com.agc.groundcontrol',
            maxZoom: 18,
            minZoom: 3,
            tileProvider: getTileProvider(source, layerType),
          ),
        ];
    }
  }

  String _getMapSourceString() {
    switch (_currentMapSource) {
      case MapSourceType.tianditu:
        return 'tianditu';
      case MapSourceType.google:
        return 'google';
      case MapSourceType.gaode:
        return 'gaode';
    }
  }

  String _getLayerTypeString() {
    switch (_currentMapLayerType) {
      case 0:
        return 'img';
      case 1:
        return 'vec';
      default:
        return 'vec';
    }
  }

  String _getGoogleTileUrl() {
    final lyrs = _currentMapLayerType == 0 ? 's' : 'm';
    return 'https://mt{s}.google.com/vt/lyrs=$lyrs&x={x}&y={y}&z={z}';
  }

  String _getGaodeTileUrl() {
    if (_currentMapLayerType == 0) {
      return 'https://webst{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=6&x={x}&y={y}&z={z}';
    }
    return 'https://webrd{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=8&x={x}&y={y}&z={z}';
  }

  String _getTiandituBaseLayerUrl() {
    const key = AppConfig.tiandituKey;
    final layerType = _currentMapLayerType == 0 ? 'img' : 'vec';
    return 'https://t{s}.tianditu.gov.cn/${layerType}_w/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=$layerType&STYLE=default&TILEMATRIXSET=w&FORMAT=tiles&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&tk=$key';
  }

  String _getTiandituLabelLayerUrl() {
    const key = AppConfig.tiandituKey;
    final labelType = _currentMapLayerType == 0 ? 'cia' : 'cva';
    return 'https://t{s}.tianditu.gov.cn/${labelType}_w/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=$labelType&STYLE=default&TILEMATRIXSET=w&FORMAT=tiles&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&tk=$key';
  }

  void _onMapPanStart(dynamic position, LatLng point) {
    setState(() {
      _isDrawing = true;
      _startPoint = point;
      _endPoint = point; // 初始时终点等于起点
      _selectedBounds = null;
    });
  }

  void _onMapPanUpdate(dynamic position, LatLng point) {
    if (_isDrawing && _startPoint != null) {
      setState(() {
        _endPoint = point;
        _updateBounds();
      });
    }
  }

  void _onMapPanEnd(dynamic position, LatLng point) {
    if (_isDrawing && _startPoint != null) {
      setState(() {
        _isDrawing = false;
        _endPoint = point ?? _startPoint;
        _updateBounds();
      });
      if (_selectedBounds != null) {
        widget.onRegionSelected?.call(_selectedBounds!);
      }
    }
  }

  void _updateBounds() {
    if (_startPoint != null && _endPoint != null) {
      final minLat = math.min(_startPoint!.latitude, _endPoint!.latitude);
      final maxLat = math.max(_startPoint!.latitude, _endPoint!.latitude);
      final minLon = math.min(_startPoint!.longitude, _endPoint!.longitude);
      final maxLon = math.max(_startPoint!.longitude, _endPoint!.longitude);

      _selectedBounds = DemBounds(
        minLat: minLat,
        maxLat: maxLat,
        minLon: minLon,
        maxLon: maxLon,
      );

      widget.onRegionChanged?.call(_selectedBounds!);
    }
  }

  List<LatLng>? _getSelectedPolygon() {
    if (_startPoint == null || _endPoint == null || _selectedBounds == null)
      return null;

    return [
      LatLng(_selectedBounds!.minLat, _selectedBounds!.minLon),
      LatLng(_selectedBounds!.maxLat, _selectedBounds!.minLon),
      LatLng(_selectedBounds!.maxLat, _selectedBounds!.maxLon),
      LatLng(_selectedBounds!.minLat, _selectedBounds!.maxLon),
    ];
  }

  @override
  void dispose() {
    // MapController 自己创建、自己释放（flutter_map 的控制器持有 StreamController）。
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        GestureDetector(
          onTapDown: (details) {
            // 在选择模式下，点击开始绘制
            if (_isSelectionMode && !_isDrawing) {
              try {
                final point = _mapController.camera.pointToLatLng(
                  CustomPoint(
                      details.localPosition.dx, details.localPosition.dy),
                );
                _onMapPanStart(null, point);
                _panStartPosition = details.localPosition;
              } catch (e) {
                debugPrint('❌ [DEM选择] 坐标转换失败: $e');
              }
            }
          },
          onPanStart: (details) {
            if (_isSelectionMode && !_isDrawing) {
              // 选择模式：开始绘制选择框
              try {
                final point = _mapController.camera.pointToLatLng(
                  CustomPoint(
                      details.localPosition.dx, details.localPosition.dy),
                );
                _onMapPanStart(null, point);
                _panStartPosition = details.localPosition;
              } catch (e) {
                debugPrint('❌ [DEM选择] 坐标转换失败: $e');
              }
            }
            // 浏览模式下，不处理，让地图正常拖拽
          },
          onPanUpdate: (details) {
            if (_isSelectionMode && _isDrawing) {
              // 选择模式：更新选择框
              try {
                final point = _mapController.camera.pointToLatLng(
                  CustomPoint(
                      details.localPosition.dx, details.localPosition.dy),
                );
                _onMapPanUpdate(null, point);
              } catch (e) {
                debugPrint('❌ [DEM选择] 坐标转换失败: $e');
              }
            }
            // 浏览模式下，不处理，让地图正常拖拽
          },
          onPanEnd: (details) {
            if (_isSelectionMode && _isDrawing) {
              // 选择模式：结束绘制
              try {
                final point = _mapController.camera.pointToLatLng(
                  CustomPoint(
                      details.localPosition.dx, details.localPosition.dy),
                );
                _onMapPanEnd(null, point);
              } catch (e) {
                debugPrint('❌ [DEM选择] 坐标转换失败: $e');
              }
              _panStartPosition = null;
            }
          },
          onLongPressStart: (details) {
            // 长按：Switch to browse mode（如果当前在选择模式）
            if (_isSelectionMode && _isDrawing) {
              // 取消当前绘制
              setState(() {
                _isDrawing = false;
                _startPoint = null;
                _endPoint = null;
                _selectedBounds = null;
              });
            }
          },
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: const LatLng(39.9042, 116.4074), // 默认北京
              initialZoom: 10.0,
              interactionOptions: InteractionOptions(
                flags: _isSelectionMode && _isDrawing
                    ? InteractiveFlag.pinchZoom // 选择模式且正在绘制时，只允许缩放
                    : InteractiveFlag.pinchZoom |
                        InteractiveFlag.drag, // 其他情况允许拖拽和缩放
              ),
            ),
            children: [
              ..._buildMapLayers(),
              // 显示选中的区域
              if (_getSelectedPolygon() != null)
                PolygonLayer(
                  polygons: [
                    Polygon(
                      points: _getSelectedPolygon()!,
                      color: Colors.blue.withOpacity(0.3),
                      borderColor: Colors.blue,
                      borderStrokeWidth: 2.0,
                      isFilled: true,
                    ),
                  ],
                ),
            ],
          ),
        ),
        // 信息面板
        if (_selectedBounds != null)
          Positioned(
            top: 16,
            left: 16,
            child: _buildInfoPanel(),
          ),
        // 控制按钮
        Positioned(
          bottom: 16,
          right: 16,
          child: _buildControlButtons(),
        ),
        // 操作提示（底部中央）
        if (!_isDrawing && _selectedBounds == null)
          Positioned(
            bottom: 80,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: FrostedGlassTheme.of(context).panelBackground,
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isSelectionMode ? Icons.edit : Icons.explore,
                      color: FrostedGlassTheme.of(context)
                          .iconColor
                          .withValues(alpha: 0.8),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _isSelectionMode
                          ? _t(
                              zh: AppText.ui('选择模式：点击并拖拽绘制选择框'),
                              en: 'Selection mode: tap and drag to draw a selection box')
                          : _t(
                              zh: AppText.ui('浏览模式：拖拽移动地图，双指缩放'),
                              en: 'Browse mode: drag to move map, pinch to zoom'),
                      style: TextStyle(
                          color: FrostedGlassTheme.of(context).textSecondary,
                          fontSize: 14),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildInfoPanel() {
    final glass = FrostedGlassTheme.of(context);
    final width = _selectedBounds!.width;
    final height = _selectedBounds!.height;
    final area = width * height; // 平方度

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.panelBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _t(zh: '选中区域', en: 'Selected region'),
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${_t(zh: '纬度', en: 'Latitude')}: ${_selectedBounds!.minLat.toStringAsFixed(4)} ~ ${_selectedBounds!.maxLat.toStringAsFixed(4)}',
            style: TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
          ),
          Text(
            '${_t(zh: '经度', en: 'Longitude')}: ${_selectedBounds!.minLon.toStringAsFixed(4)} ~ ${_selectedBounds!.maxLon.toStringAsFixed(4)}',
            style: TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
          ),
          Text(
            '${_t(zh: '宽度', en: 'Width')}: ${width.toStringAsFixed(4)}°',
            style: TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
          ),
          Text(
            '${_t(zh: '高度', en: 'Height')}: ${height.toStringAsFixed(4)}°',
            style: TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
          ),
          Text(
            '${_t(zh: '面积', en: 'Area')}: ${area.toStringAsFixed(6)} ${_t(zh: '平方度', en: 'deg²')}',
            style: TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 8),
          Text(
            _isDrawing
                ? _t(
                    zh: AppText.ui('正在选择区域...（拖拽调整大小，双指缩放地图）'),
                    en: 'Selecting region... (drag to resize, pinch to zoom)')
                : _isSelectionMode
                    ? _t(
                        zh: AppText.ui('提示：点击并拖拽绘制选择框，或切换到浏览模式移动地图'),
                        en:
                            'Tip: tap and drag to draw a selection box, or switch to browse mode to move the map')
                    : _t(
                        zh: AppText.ui('浏览模式：拖拽移动地图，双指缩放'),
                        en: 'Browse mode: drag to move map, pinch to zoom'),
            style: TextStyle(color: glass.textSecondary, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildControlButtons() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 模式切换按钮
        FloatingActionButton(
          mini: true,
          onPressed: () {
            setState(() {
              _isSelectionMode = !_isSelectionMode;
              // 切换模式时，如果正在绘制，取消绘制
              if (!_isSelectionMode && _isDrawing) {
                _isDrawing = false;
                _startPoint = null;
                _endPoint = null;
                _selectedBounds = null;
              }
            });
          },
          backgroundColor: _isSelectionMode ? Colors.blue : Colors.grey,
          child: Icon(_isSelectionMode ? Icons.edit : Icons.explore),
          tooltip: _isSelectionMode
              ? _t(zh: '切换到浏览模式', en: 'Switch to browse mode')
              : _t(zh: '切换到选择模式', en: 'Switch to selection mode'),
        ),
        const SizedBox(height: 8),
        // Clear selection按钮（仅在选择模式下显示）
        if (_isSelectionMode)
          FloatingActionButton(
            mini: true,
            onPressed: () {
              setState(() {
                _startPoint = null;
                _endPoint = null;
                _selectedBounds = null;
                _isDrawing = false;
              });
            },
            child: const Icon(Icons.clear),
            tooltip: _t(zh: '清除选择', en: 'Clear selection'),
          ),
        if (_isSelectionMode) const SizedBox(height: 8),
        // Center view按钮
        FloatingActionButton(
          mini: true,
          onPressed: () {
            _mapController.move(
              _selectedBounds?.center ?? const LatLng(39.9042, 116.4074),
              _mapController.camera.zoom,
            );
          },
          child: const Icon(Icons.center_focus_strong),
          tooltip: _t(zh: '居中视图', en: 'Center view'),
        ),
      ],
    );
  }
}
