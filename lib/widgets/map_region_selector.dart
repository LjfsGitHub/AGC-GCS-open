import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../providers/cached_tile_provider.dart';
import '../screens/map_settings_screen.dart';
import '../config/app_config.dart';
import '../theme/agc_tokens.dart';

class MapRegionBounds {
  final double minLat;
  final double maxLat;
  final double minLon;
  final double maxLon;

  const MapRegionBounds({
    required this.minLat,
    required this.maxLat,
    required this.minLon,
    required this.maxLon,
  });

  LatLng get center => LatLng((minLat + maxLat) / 2, (minLon + maxLon) / 2);
}

/// 通用地图区域选择器（多点多边形绘制）
class MapRegionSelector extends StatefulWidget {
  final MapSourceType mapSource;
  final int mapLayerType; // 0=影像，1=矢量
  final bool isCacheEnabled;
  final MapController? mapController;
  final bool selectionMode; // true=绘制模式，false=浏览模式
  final List<LatLng> points; // 多边形顶点（按顺序）
  final void Function(LatLng point)? onAddPoint;

  const MapRegionSelector({
    super.key,
    required this.mapSource,
    required this.mapLayerType,
    required this.isCacheEnabled,
    this.mapController,
    required this.points,
    this.selectionMode = false,
    this.onAddPoint,
  });

  @override
  State<MapRegionSelector> createState() => _MapRegionSelectorState();
}

class _MapRegionSelectorState extends State<MapRegionSelector> {
  late MapController _mapController;

  /// 控制器是自己 new 的还是外面传进来的 —— 只释放自己创建的那个，
  /// 否则会把调用方仍在用的控制器提前 dispose（再 move 就崩）。
  bool _ownsController = false;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.mapController == null;
    _mapController = widget.mapController ?? MapController();
  }

  @override
  void dispose() {
    if (_ownsController) _mapController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MapRegionSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mapController != null &&
        widget.mapController != oldWidget.mapController) {
      _mapController = widget.mapController!;
    }
    // mapSource/mapLayerType 变化仅影响底图
  }

  List<TileLayer> _buildMapLayers() {
    final source = _mapSourceString(widget.mapSource);
    final layerType = widget.mapLayerType == 0 ? 'img' : 'vec';

    TileProvider getTileProvider(String source, String layerType) {
      return CachedTileProvider(source: source, layerType: layerType);
    }

    switch (widget.mapSource) {
      case MapSourceType.tianditu:
        return [
          TileLayer(
            urlTemplate: _tiandituBaseUrl(widget.mapLayerType),
            subdomains: const ['0', '1', '2', '3', '4', '5', '6', '7'],
            userAgentPackageName: 'com.agc.groundcontrol',
            maxZoom: 18,
            minZoom: 3,
            tileProvider: getTileProvider(source, layerType),
          ),
          TileLayer(
            urlTemplate: _tiandituLabelUrl(widget.mapLayerType),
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
            urlTemplate: _googleUrl(widget.mapLayerType),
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
            urlTemplate: _gaodeUrl(widget.mapLayerType),
            subdomains: const ['01', '02', '03', '04'],
            userAgentPackageName: 'com.agc.groundcontrol',
            maxZoom: 18,
            minZoom: 3,
            tileProvider: getTileProvider(source, layerType),
          ),
        ];
    }
  }

  String _mapSourceString(MapSourceType t) {
    switch (t) {
      case MapSourceType.tianditu:
        return 'tianditu';
      case MapSourceType.google:
        return 'google';
      case MapSourceType.gaode:
        return 'gaode';
    }
  }

  String _googleUrl(int layerType) {
    final lyrs = layerType == 0 ? 's' : 'm';
    return 'https://mt{s}.google.com/vt/lyrs=$lyrs&x={x}&y={y}&z={z}';
  }

  String _gaodeUrl(int layerType) {
    if (layerType == 0) {
      return 'https://webst{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=6&x={x}&y={y}&z={z}';
    }
    return 'https://webrd{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=8&x={x}&y={y}&z={z}';
  }

  String _tiandituBaseUrl(int layerType) {
    const key = AppConfig.tiandituKey;
    final t = layerType == 0 ? 'img' : 'vec';
    return 'https://t{s}.tianditu.gov.cn/${t}_w/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=$t&STYLE=default&TILEMATRIXSET=w&FORMAT=tiles&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&tk=$key';
  }

  String _tiandituLabelUrl(int layerType) {
    const key = AppConfig.tiandituKey;
    final labelType = layerType == 0 ? 'cia' : 'cva';
    return 'https://t{s}.tianditu.gov.cn/${labelType}_w/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=$labelType&STYLE=default&TILEMATRIXSET=w&FORMAT=tiles&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&tk=$key';
  }

  List<Marker> _buildPointMarkers() {
    if (widget.points.isEmpty) return [];
    return widget.points.asMap().entries.map((e) {
      final idx = e.key;
      final p = e.value;
      return Marker(
        point: p,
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
              '${idx + 1}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final hasPolygon = widget.points.length >= 3;

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: const LatLng(39.9042, 116.4074),
        initialZoom: 10.0,
        interactionOptions: const InteractionOptions(
          // 允许拖拽/滚轮缩放；绘制模式下只是在 onTap 时追加点
          flags: InteractiveFlag.pinchZoom |
              InteractiveFlag.scrollWheelZoom |
              InteractiveFlag.drag,
        ),
        onTap: (tapPosition, point) {
          if (!widget.selectionMode) return;
          widget.onAddPoint?.call(point);
        },
      ),
      children: [
        ..._buildMapLayers(),
        if (hasPolygon)
          PolygonLayer(
            polygons: [
              Polygon(
                points: widget.points,
                color: Colors.blue.withValues(alpha: 0.3),
                borderColor: Colors.blue,
                borderStrokeWidth: 2.0,
                isFilled: true,
              ),
            ],
          ),
        if (widget.points.isNotEmpty)
          MarkerLayer(
            markers: _buildPointMarkers(),
          ),
      ],
    );
  }
}
