import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import '../screens/map_settings_screen.dart';
import '../config/app_config.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../config/app_breakpoints.dart';
import 'package:flutter_map/flutter_map.dart';
import '../services/storage_service.dart';
import '../services/map_tile_prefetch_service.dart';
import '../services/map_tile_cache_service.dart';
import '../widgets/map_region_selector.dart';
import '../utils/custom_alert.dart';
import '../utils/offline_map_package_ui.dart';
import '../utils/quick_i18n.dart';
import '../utils/app_text.dart';

class OfflineMapDownloadScreen extends StatefulWidget {
  const OfflineMapDownloadScreen({super.key});

  @override
  State<OfflineMapDownloadScreen> createState() =>
      _OfflineMapDownloadScreenState();
}

class _OfflineMapDownloadScreenState extends State<OfflineMapDownloadScreen> {
  final StorageService _storage = StorageService();
  final MapTilePrefetchService _prefetchService = MapTilePrefetchService();
  final MapTileCacheService _cacheService = MapTileCacheService();
  final MapController _mapController = MapController();

  // 已下载区域的实际占用大小（字节），key=区域 id；懒加载计算。
  final Map<String, int> _regionSizes = {};
  // 上次下载是否存在失败/被取消（用于显示“继续下载”入口）
  bool _lastDownloadIncomplete = false;

  MapSourceType _mapSource = MapSourceType.tianditu;
  int _mapLayerType = 1; // 0=影像,1=矢量
  bool _isCacheEnabled = false;

  final List<LatLng> _polygonPoints = [];
  MapRegionBounds? _selected;
  RangeValues _zoomRange = const RangeValues(12, 18);

  MapTilePrefetchEstimate? _estimate;
  List<Map<String, dynamic>> _savedRegions = [];

  bool _isDownloading = false;
  double _progress = 0.0;
  String? _status;
  CancelToken? _cancelToken;
  bool _isRightPanelVisible = true;
  bool _selectionMode = false; // 默认浏览模式，避免电脑端误触
  int _resetSignal = 0;

  static const int _maxRequestsSoftLimit = 200000;
  static const int _avgBytesPerTile = 25 * 1024; // 粗略估算
  static const int _maxEstimatedBytesSoftLimit = 2 * 1024 * 1024 * 1024; // 2GB
  static const LatLng _defaultLocation = LatLng(31.4, 120.7); // 阳澄湖
  static const String _storageKeyRegions = 'offline_map_regions_v1';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadSettings());
    });
  }

  Future<void> _loadSettings() async {
    await _storage.init();
    final idx = _storage.getMapSourceIndex();
    final layer = _storage.getMapLayerType();
    if (!mounted) return;
    setState(() {
      if (idx != null && idx >= 0 && idx < MapSourceType.values.length) {
        _mapSource = MapSourceType.values[idx];
      }
      _mapLayerType = layer == 0 ? 0 : 1;
      _isCacheEnabled = _storage.isMapCacheEnabled();
    });
    await _loadSavedRegions();
  }

  Future<void> _loadSavedRegions() async {
    try {
      final raw = _storage.getString(_storageKeyRegions);
      if (raw == null || raw.trim().isEmpty) {
        if (!mounted) return;
        setState(() => _savedRegions = []);
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final list = decoded
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
        if (!mounted) return;
        setState(() => _savedRegions = list);
        unawaited(_computeRegionSizes());
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _savedRegions = []);
    }
  }

  Future<void> _persistSavedRegions() async {
    try {
      final raw = jsonEncode(_savedRegions);
      await _storage.setString(_storageKeyRegions, raw);
    } catch (_) {}
  }

  Map<String, dynamic> _createRegionRecord({
    required List<LatLng> points,
    required MapSourceType mapSource,
    required int mapLayerType,
    required int zoomMin,
    required int zoomMax,
    required int totalRequests,
  }) {
    final now = DateTime.now();
    final bounds = _boundsFromPoints(points);
    return <String, dynamic>{
      'id': now.millisecondsSinceEpoch.toString(),
      'createdAt': now.toIso8601String(),
      'mapSource': mapSource.index,
      'mapLayerType': mapLayerType,
      'zoomMin': zoomMin,
      'zoomMax': zoomMax,
      'totalRequests': totalRequests,
      'bounds': {
        'minLat': bounds.minLat,
        'maxLat': bounds.maxLat,
        'minLon': bounds.minLon,
        'maxLon': bounds.maxLon,
      },
      'points':
          points.map((p) => {'lat': p.latitude, 'lon': p.longitude}).toList(),
    };
  }

  Future<void> _saveCurrentRegionRecordIfNeeded() async {
    if (_polygonPoints.length < 3 || _selected == null) return;
    final est = _estimate;
    if (est == null) return;
    final record = _createRegionRecord(
      points: List<LatLng>.from(_polygonPoints),
      mapSource: _mapSource,
      mapLayerType: _mapLayerType,
      zoomMin: _zoomRange.start.round(),
      zoomMax: _zoomRange.end.round(),
      totalRequests: est.totalRequests,
    );
    // 去重：相同图源/图层/缩放/范围视为同一区域，更新而非新增（续传不产生重复记录）
    bool sameRegion(Map<String, dynamic> a, Map<String, dynamic> b) {
      final ba = (a['bounds'] as Map?) ?? const {};
      final bb = (b['bounds'] as Map?) ?? const {};
      bool closeEq(Object? x, Object? y) {
        final dx = (x as num?)?.toDouble();
        final dy = (y as num?)?.toDouble();
        if (dx == null || dy == null) return false;
        return (dx - dy).abs() < 1e-6;
      }

      return a['mapSource'] == b['mapSource'] &&
          a['mapLayerType'] == b['mapLayerType'] &&
          a['zoomMin'] == b['zoomMin'] &&
          a['zoomMax'] == b['zoomMax'] &&
          closeEq(ba['minLat'], bb['minLat']) &&
          closeEq(ba['maxLat'], bb['maxLat']) &&
          closeEq(ba['minLon'], bb['minLon']) &&
          closeEq(ba['maxLon'], bb['maxLon']);
    }

    _savedRegions.removeWhere((e) => sameRegion(e, record));
    _savedRegions.insert(0, record);
    // 保留最近 30 条
    if (_savedRegions.length > 30) {
      _savedRegions = _savedRegions.take(30).toList();
    }
    if (!mounted) return;
    setState(() {});
    await _persistSavedRegions();
    // 重新计算该区域占用大小
    final id = (record['id'] ?? '').toString();
    _regionSizes.remove(id);
    unawaited(_computeRegionSizes());
  }

  /// 删除区域记录，可选同时删除对应离线瓦片文件。
  Future<void> _deleteRegionRecord(Map<String, dynamic> record) async {
    final id = (record['id'] ?? '').toString();
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(tr(ctx, AppText.tr('删除已下载区域', 'Delete downloaded areas'), 'Delete downloaded region')),
          content: Text(tr(ctx, AppText.ui('是否同时删除该区域已下载的离线瓦片文件？\n仅删除记录不会释放磁盘空间。'),
              'Also delete the offline tile files of this region?\nDeleting the record only will not free disk space.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('cancel'),
              child: Text(tr(ctx, AppText.tr('取消', 'Cancel'), 'Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('record'),
              child: Text(tr(ctx, AppText.tr('仅删记录', 'Records only'), 'Record only')),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('tiles'),
              child: Text(
                tr(ctx, AppText.ui('删记录+瓦片'), 'Record + tiles'),
                style: const TextStyle(color: AgcStatus.danger),
              ),
            ),
          ],
        );
      },
    );
    if (choice == null || choice == 'cancel') return;

    if (choice == 'tiles') {
      final freed = await _deleteRegionTiles(record);
      if (mounted && freed > 0) {
        CustomAlert.showSuccess(
          context,
          tr(context, '${AppText.ui('已释放 ')}${_formatBytes(freed)}${AppText.ui(' 离线瓦片')}',
              'Freed ${_formatBytes(freed)} of offline tiles'),
          duration: const Duration(seconds: 2),
        );
      }
    }

    _savedRegions.removeWhere((e) => e['id'] == id);
    _regionSizes.remove(id);
    if (!mounted) return;
    setState(() {});
    await _persistSavedRegions();
  }

  Future<int> _deleteRegionTiles(Map<String, dynamic> r) async {
    try {
      final bounds = (r['bounds'] as Map?) ?? const {};
      final minLat = (bounds['minLat'] as num?)?.toDouble();
      final maxLat = (bounds['maxLat'] as num?)?.toDouble();
      final minLon = (bounds['minLon'] as num?)?.toDouble();
      final maxLon = (bounds['maxLon'] as num?)?.toDouble();
      if (minLat == null ||
          maxLat == null ||
          minLon == null ||
          maxLon == null) {
        return 0;
      }
      final sourceIndex = (r['mapSource'] as num?)?.toInt() ?? 0;
      final src =
          (sourceIndex >= 0 && sourceIndex < MapSourceType.values.length)
              ? MapSourceType.values[sourceIndex]
              : MapSourceType.tianditu;
      final layerType = (r['mapLayerType'] as num?)?.toInt() ?? 1;
      final zoomMin = (r['zoomMin'] as num?)?.toInt() ?? 12;
      final zoomMax = (r['zoomMax'] as num?)?.toInt() ?? 18;
      return await _cacheService.deleteOfflineRegionTiles(
        layerTypes: _layerTypesFor(src, layerType),
        source: _sourceString(src),
        minLat: minLat,
        maxLat: maxLat,
        minLon: minLon,
        maxLon: maxLon,
        zoomMin: zoomMin,
        zoomMax: zoomMax,
      );
    } catch (_) {
      return 0;
    }
  }

  MapRegionBounds _boundsFromPoints(List<LatLng> pts) {
    double minLat = pts.first.latitude;
    double maxLat = pts.first.latitude;
    double minLon = pts.first.longitude;
    double maxLon = pts.first.longitude;
    for (final p in pts) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLon) minLon = p.longitude;
      if (p.longitude > maxLon) maxLon = p.longitude;
    }
    return MapRegionBounds(
        minLat: minLat, maxLat: maxLat, minLon: minLon, maxLon: maxLon);
  }

  double _zoomForBounds(MapRegionBounds b) {
    final latDiff = (b.maxLat - b.minLat).abs();
    final lonDiff = (b.maxLon - b.minLon).abs();
    final maxDiff = latDiff > lonDiff ? latDiff : lonDiff;
    double zoom = 17.0;
    if (maxDiff > 0.001) zoom = 16.0;
    if (maxDiff > 0.005) zoom = 15.0;
    if (maxDiff > 0.01) zoom = 14.0;
    if (maxDiff > 0.05) zoom = 13.0;
    if (maxDiff > 0.1) zoom = 12.0;
    if (maxDiff > 0.5) zoom = 11.0;
    if (maxDiff > 1.0) zoom = 10.0;
    if (maxDiff > 5.0) zoom = 9.0;
    return zoom;
  }

  Future<void> _applyRegionRecord(Map<String, dynamic> r,
      {bool startDownload = false}) async {
    try {
      final sourceIndex = (r['mapSource'] as num?)?.toInt();
      final layerType = (r['mapLayerType'] as num?)?.toInt() ?? 1;
      final zoomMin = (r['zoomMin'] as num?)?.toDouble() ?? 12.0;
      final zoomMax = (r['zoomMax'] as num?)?.toDouble() ?? 18.0;
      final pointsRaw = (r['points'] as List?) ?? const [];
      final points = <LatLng>[];
      for (final item in pointsRaw) {
        if (item is Map) {
          final lat = (item['lat'] as num?)?.toDouble();
          final lon = (item['lon'] as num?)?.toDouble();
          if (lat != null && lon != null) points.add(LatLng(lat, lon));
        }
      }
      if (points.length < 3) return;

      final newSource = (sourceIndex != null &&
              sourceIndex >= 0 &&
              sourceIndex < MapSourceType.values.length)
          ? MapSourceType.values[sourceIndex]
          : _mapSource;

      setState(() {
        _mapSource = newSource;
        _mapLayerType = layerType == 0 ? 0 : 1;
        _zoomRange =
            RangeValues(math.min(zoomMin, zoomMax), math.max(zoomMin, zoomMax));
        _polygonPoints
          ..clear()
          ..addAll(points);
        _selectionMode = false;
      });

      // 同步保存到设置（与现有设置保持一致）
      await _storage.saveMapSource(_mapSource.index);
      await _storage.saveMapLayerType(_mapLayerType);

      _recomputeBoundsAndEstimate();

      // 定位到该区域中心：若 MapRegionSelector 的 ValueKey 因图源/图层变化而重建 FlutterMap，
      // 同步 move 会在新地图挂载前执行，相机仍停留在默认 initialCenter（无离线瓦片）。
      // 帧后再次 move，确保相机落在已下载区域。
      final bounds = _boundsFromPoints(points);
      final center = bounds.center;
      final zoom = _zoomForBounds(bounds);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _mapController.move(center, zoom);
      });

      if (startDownload) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _startDownload();
        });
      }
    } catch (_) {}
  }

  void _updateEstimate() {
    if (_selected == null) {
      setState(() => _estimate = null);
      return;
    }
    final bounds = MapTileDownloadBounds(
      minLat: _selected!.minLat,
      maxLat: _selected!.maxLat,
      minLon: _selected!.minLon,
      maxLon: _selected!.maxLon,
    );
    final zoomMin = _zoomRange.start.round();
    final zoomMax = _zoomRange.end.round();
    final layers = _buildLayerConfigs().length;
    final e = _prefetchService.estimate(
        bounds: bounds, zoomMin: zoomMin, zoomMax: zoomMax, layers: layers);
    setState(() => _estimate = e);
  }

  Future<void> _setMapSource(MapSourceType t) async {
    setState(() => _mapSource = t);
    await _storage.saveMapSource(t.index);
    _updateEstimate();
  }

  Future<void> _setMapLayerType(int t) async {
    setState(() => _mapLayerType = t == 0 ? 0 : 1);
    await _storage.saveMapLayerType(_mapLayerType);
    _updateEstimate();
  }

  String _sourceString(MapSourceType t) {
    switch (t) {
      case MapSourceType.tianditu:
        return 'tianditu';
      case MapSourceType.google:
        return 'google';
      case MapSourceType.gaode:
        return 'gaode';
    }
  }

  List<MapTileLayerConfig> _buildLayerConfigs() {
    final source = _sourceString(_mapSource);
    final layerType = _mapLayerType == 0 ? 'img' : 'vec';

    switch (_mapSource) {
      case MapSourceType.tianditu:
        // 天地图：底图+注记
        final base =
            'https://t{s}.tianditu.gov.cn/${layerType}_w/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=$layerType&STYLE=default&TILEMATRIXSET=w&FORMAT=tiles&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&tk=${AppConfig.tiandituKey}';
        final labelType = _mapLayerType == 0 ? 'cia' : 'cva';
        final label =
            'https://t{s}.tianditu.gov.cn/${labelType}_w/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=$labelType&STYLE=default&TILEMATRIXSET=w&FORMAT=tiles&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&tk=${AppConfig.tiandituKey}';
        return [
          MapTileLayerConfig(
            source: source,
            layerType: layerType,
            urlTemplate: base,
            subdomains: const ['0', '1', '2', '3', '4', '5', '6', '7'],
          ),
          MapTileLayerConfig(
            source: source,
            layerType: '${layerType}_label',
            urlTemplate: label,
            subdomains: const ['0', '1', '2', '3', '4', '5', '6', '7'],
          ),
        ];
      case MapSourceType.google:
        final lyrs = _mapLayerType == 0 ? 's' : 'm';
        final url = 'https://mt{s}.google.com/vt/lyrs=$lyrs&x={x}&y={y}&z={z}';
        return [
          MapTileLayerConfig(
            source: source,
            layerType: layerType,
            urlTemplate: url,
            subdomains: const ['0', '1', '2', '3'],
          ),
        ];
      case MapSourceType.gaode:
        final url = _mapLayerType == 0
            ? 'https://webst{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=6&x={x}&y={y}&z={z}'
            : 'https://webrd{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=8&x={x}&y={y}&z={z}';
        return [
          MapTileLayerConfig(
            source: source,
            layerType: layerType,
            urlTemplate: url,
            subdomains: const ['01', '02', '03', '04'],
          ),
        ];
    }
  }

  /// 某图源+图层对应的缓存子目录（天地图含底图+注记两层）。
  List<String> _layerTypesFor(MapSourceType src, int mapLayerType) {
    final lt = mapLayerType == 0 ? 'img' : 'vec';
    if (src == MapSourceType.tianditu) {
      return [lt, '${lt}_label'];
    }
    return [lt];
  }

  /// 异步计算所有已下载区域占用大小并刷新 UI。
  Future<void> _computeRegionSizes() async {
    for (final r in _savedRegions) {
      final id = (r['id'] ?? '').toString();
      if (id.isEmpty || _regionSizes.containsKey(id)) continue;
      final size = await _regionSizeOf(r);
      if (!mounted) return;
      setState(() => _regionSizes[id] = size);
    }
  }

  Future<int> _regionSizeOf(Map<String, dynamic> r) async {
    try {
      final bounds = (r['bounds'] as Map?) ?? const {};
      final minLat = (bounds['minLat'] as num?)?.toDouble();
      final maxLat = (bounds['maxLat'] as num?)?.toDouble();
      final minLon = (bounds['minLon'] as num?)?.toDouble();
      final maxLon = (bounds['maxLon'] as num?)?.toDouble();
      if (minLat == null ||
          maxLat == null ||
          minLon == null ||
          maxLon == null) {
        return 0;
      }
      final sourceIndex = (r['mapSource'] as num?)?.toInt() ?? 0;
      final src =
          (sourceIndex >= 0 && sourceIndex < MapSourceType.values.length)
              ? MapSourceType.values[sourceIndex]
              : MapSourceType.tianditu;
      final layerType = (r['mapLayerType'] as num?)?.toInt() ?? 1;
      final zoomMin = (r['zoomMin'] as num?)?.toInt() ?? 12;
      final zoomMax = (r['zoomMax'] as num?)?.toInt() ?? 18;
      return await _cacheService.getOfflineRegionSize(
        layerTypes: _layerTypesFor(src, layerType),
        source: _sourceString(src),
        minLat: minLat,
        maxLat: maxLat,
        minLon: minLon,
        maxLon: maxLon,
        zoomMin: zoomMin,
        zoomMax: zoomMax,
      );
    } catch (_) {
      return 0;
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(2)} KB';
    if (bytes < 1024 * 1024 * 1024)
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  int _estimatedBytes() {
    final req = _estimate?.totalRequests ?? 0;
    return req * _avgBytesPerTile;
  }

  Future<void> _startDownload() async {
    final l10n = AppLocalizations.of(context)!;
    if (_selected == null) {
      CustomAlert.showInfo(context, l10n.pleaseSelectDownloadArea,
          duration: const Duration(seconds: 2));
      return;
    }

    // 确保缓存开关开启
    if (!_storage.isMapCacheEnabled()) {
      await _storage.setMapCacheEnabled(true);
      if (!mounted) return;
      setState(() => _isCacheEnabled = true);
      CustomAlert.showInfo(context, l10n.offlineMapCacheAutoEnabled,
          duration: const Duration(seconds: 2));
    }
    if (!mounted) return;

    _updateEstimate();
    final est = _estimate;
    if (est == null) return;

    final estBytes = _estimatedBytes();
    if (est.totalRequests > _maxRequestsSoftLimit ||
        estBytes > _maxEstimatedBytesSoftLimit) {
      CustomAlert.showError(
        context,
        l10n.offlineMapTooLarge(
          est.totalRequests.toString(),
          _formatBytes(estBytes),
        ),
        duration: const Duration(seconds: 4),
      );
      return;
    }

    final token = CancelToken();
    setState(() {
      _isDownloading = true;
      _lastDownloadIncomplete = false;
      _progress = 0.0;
      _status = l10n.offlineMapDownloading;
      _cancelToken = token;
    });

    final bounds = MapTileDownloadBounds(
      minLat: _selected!.minLat,
      maxLat: _selected!.maxLat,
      minLon: _selected!.minLon,
      maxLon: _selected!.maxLon,
    );
    final layers = _buildLayerConfigs();

    try {
      final result = await _prefetchService.prefetchRegion(
        bounds: bounds,
        zoomMin: _zoomRange.start.round(),
        zoomMax: _zoomRange.end.round(),
        layers: layers,
        cancelToken: token,
        onProgress: (p) {
          if (!mounted) return;
          setState(() {
            _progress = p.ratio.clamp(0.0, 1.0);
            _status = l10n.offlineMapProgress(
              p.completed.toString(),
              p.total.toString(),
              p.skipped.toString(),
              p.failed.toString(),
            );
          });
        },
      );

      if (!mounted) return;
      setState(() {
        _isDownloading = false;
        _cancelToken = null;
      });

      if (result.cancelled) {
        setState(() => _lastDownloadIncomplete = true);
        CustomAlert.showInfo(
            context,
            tr(context, AppText.ui('已暂停，可点“继续下载”续传（跳过已下载）'),
                'Paused. Tap "Resume" to continue (skips downloaded tiles)'),
            duration: const Duration(seconds: 3));
        // 取消也保存区域记录，便于稍后“继续下载”（跳过已下载瓦片续传）
        await _saveCurrentRegionRecordIfNeeded();
      } else {
        setState(() => _lastDownloadIncomplete = result.failed > 0);
        if (result.failed > 0) {
          CustomAlert.showInfo(
              context,
              tr(context, '${AppText.ui('完成，但有 ')}${result.failed}${AppText.ui(' 块失败，可点“继续下载”重试')}',
                  'Done, but ${result.failed} tiles failed. Tap "Resume" to retry'),
              duration: const Duration(seconds: 3));
        } else {
          CustomAlert.showSuccess(
              context,
              tr(context, AppText.ui('离线地图下载完成，现在可离线使用'),
                  'Offline map ready. You can now use it offline'),
              duration: const Duration(seconds: 2));
        }
        await _saveCurrentRegionRecordIfNeeded();
        if (_polygonPoints.length >= 3) {
          final b = _boundsFromPoints(_polygonPoints);
          final c = b.center;
          final z = _zoomForBounds(b);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _mapController.move(c, z);
          });
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isDownloading = false;
        _cancelToken = null;
      });
      CustomAlert.showError(context, '${l10n.offlineMapDownloadFailed}: $e',
          duration: const Duration(seconds: 3));
    }
  }

  void _cancelDownload() {
    _cancelToken?.cancel('cancelled');
  }

  Future<void> _locateToCurrentPosition() async {
    final l10n = AppLocalizations.of(context)!;

    void moveToDefaultWithHint() {
      final currentZoom = _mapController.camera.zoom;
      final targetZoom = currentZoom < 12.0 ? 12.0 : currentZoom;
      _mapController.move(_defaultLocation, targetZoom);
      CustomAlert.showInfo(context, l10n.offlineMapLocationFallbackToDefault,
          duration: const Duration(seconds: 3));
    }

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        moveToDefaultWithHint();
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        if (!mounted) return;
        moveToDefaultWithHint();
        return;
      }

      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        moveToDefaultWithHint();
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 10));

      if (!mounted) return;
      final currentZoom = _mapController.camera.zoom;
      final targetZoom = currentZoom < 15.0 ? 15.0 : currentZoom;
      _mapController.move(LatLng(pos.latitude, pos.longitude), targetZoom);
    } catch (e) {
      if (!mounted) return;
      // 定位失败也回落到默认位置，避免“无响应”
      moveToDefaultWithHint();
    }
  }

  void _recomputeBoundsAndEstimate() {
    if (_polygonPoints.length < 3) {
      setState(() {
        _selected = null;
        _estimate = null;
      });
      return;
    }

    double minLat = _polygonPoints.first.latitude;
    double maxLat = _polygonPoints.first.latitude;
    double minLon = _polygonPoints.first.longitude;
    double maxLon = _polygonPoints.first.longitude;

    for (final p in _polygonPoints) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLon) minLon = p.longitude;
      if (p.longitude > maxLon) maxLon = p.longitude;
    }

    _selected = MapRegionBounds(
        minLat: minLat, maxLat: maxLat, minLon: minLon, maxLon: maxLon);
    _updateEstimate();
  }

  Widget _buildMapSourceChips(AppLocalizations l10n) {
    Widget chip(MapSourceType t, String label) {
      final selected = _mapSource == t;
      return ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: _isDownloading ? null : (v) => v ? _setMapSource(t) : null,
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip(MapSourceType.tianditu, l10n.tiandituMap),
        chip(MapSourceType.google, l10n.googleMap),
        chip(MapSourceType.gaode, l10n.gaodeMap),
      ],
    );
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final ColorScheme glass = Theme.of(context).colorScheme;
    final isPhoneLayout = AppBreakpoints.isPhone(context);
    final panelWidth = isPhoneLayout ? MediaQuery.sizeOf(context).width : 300.0;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // 地图背景
          Positioned.fill(
            child: MapRegionSelector(
              // 不要把 selectionMode 放进 key，否则切换模式会重建导致选区丢失
              key: ValueKey(
                  '${_mapSource.index}-$_mapLayerType-${_isCacheEnabled ? 1 : 0}-$_resetSignal'),
              mapSource: _mapSource,
              mapLayerType: _mapLayerType,
              isCacheEnabled: _isCacheEnabled,
              mapController: _mapController,
              selectionMode: _selectionMode && !_isDownloading,
              points: _polygonPoints,
              onAddPoint: (p) {
                if (_isDownloading) return;
                setState(() {
                  _polygonPoints.add(p);
                });
                _recomputeBoundsAndEstimate();
              },
            ),
          ),

          // 顶部工具栏（参考任务规划）
          Positioned(
            top: 0,
            left: 0,
            right: _isRightPanelVisible ? panelWidth : 0,
            child: SafeArea(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    AgcFlatButton(
                      onTap: () => Navigator.of(context).pop(),
                      padding: const EdgeInsets.all(8),
                      child: Icon(Icons.arrow_back, color: glass.onSurface),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      l10n.offlineMapDownload,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    AgcFlatButton(
                      onTap: _isDownloading ? null : _locateToCurrentPosition,
                      padding: const EdgeInsets.all(8),
                      child: Icon(Icons.my_location, color: glass.onSurface),
                    ),
                    const SizedBox(width: 6),
                    if (_isDownloading)
                      AgcFlatButton(
                        onTap: _cancelDownload,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        child: Text(
                          l10n.cancel,
                          style: const TextStyle(
                              color: AgcStatus.danger, fontSize: AgcType.bodySmall),
                        ),
                      ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: Icon(
                        _isRightPanelVisible
                            ? Icons.chevron_right
                            : Icons.chevron_left,
                        color: glass.onSurface,
                      ),
                      onPressed: () {
                        setState(
                            () => _isRightPanelVisible = !_isRightPanelVisible);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 右侧面板
          if (_isRightPanelVisible)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: panelWidth,
              child: _buildRightPanel(context, l10n),
            ),

          // 选区提示（仅在框选模式且未选中时）
          if (_selectionMode && !_isDownloading && _polygonPoints.length < 3)
            Positioned(
              bottom: 16,
              left: 16,
              right: _isRightPanelVisible ? (panelWidth + 16) : 16,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: AgcFlatContainer(
                  borderRadius: BorderRadius.circular(10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  backgroundColor: glass.surface,
                  showBorder: true,
                  borderColor: glass.outlineVariant.withValues(alpha: 0.6),
                  child: Text(
                    l10n.pleaseSelectDownloadAreaHint,
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEstimatePanel(AppLocalizations l10n) {
    final e = _estimate;
    if (_selected == null) {
      return Text(l10n.pleaseSelectDownloadAreaHint);
    }
    if (e == null) {
      return Text(l10n.offlineMapEstimateUnavailable);
    }
    final estBytes = _estimatedBytes();
    final tooLarge = e.totalRequests > _maxRequestsSoftLimit ||
        estBytes > _maxEstimatedBytesSoftLimit;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
            color: tooLarge
                ? AgcStatus.danger
                : AgcSpaceColors.textTertiary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.offlineMapEstimateTitle,
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: tooLarge ? AgcStatus.danger : null),
          ),
          const SizedBox(height: 6),
          Text(l10n.offlineMapEstimateTiles(e.totalTiles.toString())),
          Text(l10n.offlineMapEstimateRequests(
              e.totalRequests.toString(), e.layers.toString())),
          Text(l10n.offlineMapEstimateSize(_formatBytes(estBytes))),
          if (tooLarge) ...[
            const SizedBox(height: 6),
            Text(
              l10n.offlineMapTooLargeHint,
              style: const TextStyle(color: AgcStatus.danger),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRightPanel(BuildContext context, AppLocalizations l10n) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final base = Theme.of(context).brightness == Brightness.dark
        ? Colors.black
        : Colors.white;

    return Container(
      margin: const EdgeInsets.all(4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        child: Stack(
          children: [
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.1, 0.9, 1.0],
                    colors: [
                      base.withValues(alpha: 0.3),
                      Colors.transparent,
                      Colors.transparent,
                      base.withValues(alpha: 0.2),
                    ],
                  ),
                ),
              ),
            ),
            AgcFlatContainer(
              borderRadius: BorderRadius.circular(AgcRadius.md),
              backgroundColor: glass.surface,
              showBorder: true,
              borderColor: glass.outlineVariant,
              child: Column(
                children: [
                  _buildPanelHeader(l10n),
                  Divider(color: glass.outlineVariant, height: 1),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Text(l10n.mapSource,
                            style: TextStyle(
                                color: glass.onSurface,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        _buildMapSourceChips(l10n),
                        const SizedBox(height: 16),
                        Text(l10n.layerType,
                            style: TextStyle(
                                color: glass.onSurface,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: ChoiceChip(
                                label: Text(l10n.satelliteImage),
                                selected: _mapLayerType == 0,
                                onSelected: _isDownloading
                                    ? null
                                    : (v) => v ? _setMapLayerType(0) : null,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ChoiceChip(
                                label: Text(l10n.vectorMap),
                                selected: _mapLayerType == 1,
                                onSelected: _isDownloading
                                    ? null
                                    : (v) => v ? _setMapLayerType(1) : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(l10n.zoomRange,
                            style: TextStyle(
                                color: glass.onSurface,
                                fontWeight: FontWeight.bold)),
                        RangeSlider(
                          values: _zoomRange,
                          min: 3,
                          max: 18,
                          divisions: 15,
                          labels: RangeLabels(
                            _zoomRange.start.round().toString(),
                            _zoomRange.end.round().toString(),
                          ),
                          onChanged: _isDownloading
                              ? null
                              : (v) {
                                  setState(() => _zoomRange = v);
                                  _updateEstimate();
                                },
                        ),
                        const SizedBox(height: 8),
                        _buildEstimatePanel(l10n),
                        const SizedBox(height: 12),
                        if (_isDownloading) ...[
                          if (_status != null)
                            Text(_status!,
                                style:
                                    TextStyle(color: glass.onSurfaceVariant)),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(value: _progress),
                          const SizedBox(height: 12),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _isDownloading
                                    ? null
                                    : () {
                                        setState(() =>
                                            _selectionMode = !_selectionMode);
                                      },
                                icon: Icon(_selectionMode
                                    ? Icons.explore
                                    : Icons.crop_free),
                                label: Text(_selectionMode
                                    ? l10n.offlineMapBrowseMode
                                    : l10n.offlineMapSelectArea),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor:
                                      glass.surfaceContainerHighest,
                                  foregroundColor: glass.onSurface,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 12),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: l10n.offlineMapLocateCurrentPosition,
                              onPressed: _isDownloading
                                  ? null
                                  : _locateToCurrentPosition,
                              icon: const Icon(Icons.my_location),
                              color: glass.onSurface,
                            ),
                            IconButton(
                              tooltip: l10n.offlineMapUndoLastPoint,
                              onPressed:
                                  _isDownloading || _polygonPoints.isEmpty
                                      ? null
                                      : () {
                                          setState(() {
                                            _polygonPoints.removeLast();
                                          });
                                          _recomputeBoundsAndEstimate();
                                        },
                              icon: const Icon(Icons.undo),
                              color: glass.onSurface,
                            ),
                            IconButton(
                              tooltip: l10n.finish,
                              onPressed:
                                  _isDownloading || _polygonPoints.length < 3
                                      ? null
                                      : () {
                                          setState(() {
                                            _selectionMode = false;
                                          });
                                        },
                              icon: const Icon(Icons.check),
                              color: glass.onSurface,
                            ),
                            IconButton(
                              tooltip: l10n.clear,
                              onPressed: _isDownloading
                                  ? null
                                  : () {
                                      setState(() {
                                        _polygonPoints.clear();
                                        _selected = null;
                                        _estimate = null;
                                        _resetSignal++;
                                      });
                                    },
                              icon: const Icon(Icons.clear),
                              color: glass.onSurface,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _isDownloading ? null : _startDownload,
                            icon: const Icon(Icons.download),
                            label: Text(l10n.startOfflineMapDownload),
                          ),
                        ),
                        if (!_isDownloading &&
                            _lastDownloadIncomplete &&
                            _selected != null) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _startDownload,
                              icon: const Icon(Icons.refresh),
                              label: Text(tr(context, AppText.tr('继续下载（跳过已下载）', 'Continue download (skip downloaded)'),
                                  'Resume (skip downloaded)')),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _isDownloading ? null : _importOfflineMapPackage,
                            icon: const Icon(Icons.folder_zip),
                            label: Text(l10n.offlineMapImportFromFile),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildSavedRegionsSection(l10n),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPanelHeader(AppLocalizations l10n) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(Icons.download_for_offline, color: glass.onSurface),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.offlineMapDownload,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _importOfflineMapPackage() async {
    await OfflineMapPackageUi.importPackage(
      context,
      onCompleted: _loadSavedRegions,
    );
  }

  Future<void> _exportRegionPackage(Map<String, dynamic> region) async {
    await OfflineMapPackageUi.exportRegion(context, region);
  }

  Widget _buildSavedRegionsSection(AppLocalizations l10n) {
    final ColorScheme glass = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.offlineMapDownloadedRegions,
          style: TextStyle(color: glass.onSurface, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (_savedRegions.isEmpty)
          Text(
            l10n.offlineMapNoDownloadedRegions,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          )
        else
          Column(
            children: _savedRegions.take(8).map((r) {
              final id = (r['id'] ?? '').toString();
              final createdAt = (r['createdAt'] ?? '').toString();
              final totalRequests = (r['totalRequests'] ?? '').toString();
              final zoomMin = (r['zoomMin'] ?? '').toString();
              final zoomMax = (r['zoomMax'] ?? '').toString();
              final sourceIndex = (r['mapSource'] as num?)?.toInt();
              final sourceName = (sourceIndex != null &&
                      sourceIndex >= 0 &&
                      sourceIndex < MapSourceType.values.length)
                  ? MapSourceType.values[sourceIndex].toString().split('.').last
                  : '-';
              final regionLayerType = (r['mapLayerType'] as num?)?.toInt() ?? 1;
              final isCurrentSource = sourceIndex == _mapSource.index &&
                  regionLayerType == _mapLayerType;
              final size = _regionSizes[id];

              return Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  border: Border.all(
                      color: glass.outlineVariant.withValues(alpha: 0.35)),
                  color: Colors.transparent,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$sourceName  z$zoomMin-$zoomMax',
                            style: TextStyle(
                                color: glass.onSurface,
                                fontSize: AgcType.bodySmall,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (isCurrentSource)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AgcStatus.success.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(AgcRadius.xs),
                            ),
                            child: Text(
                              tr(context, AppText.ui('当前图源'), 'Current'),
                              style: const TextStyle(
                                  color: AgcStatus.success, fontSize: AgcType.micro),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      size == null
                          ? '${tr(context, '占用', 'Size')}${': …'}'
                          : '${tr(context, '占用', 'Size')}${': '}${_formatBytes(size)}',
                      style: TextStyle(
                          color: glass.onSurfaceVariant, fontSize: 11),
                    ),
                    Text(
                      '${l10n.offlineMapRegionTime}: $createdAt',
                      style: TextStyle(
                          color: glass.onSurfaceVariant, fontSize: 11),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${l10n.offlineMapRegionRequests}: $totalRequests',
                      style: TextStyle(
                          color: glass.onSurfaceVariant, fontSize: 11),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _isDownloading
                                ? null
                                : () =>
                                    _applyRegionRecord(r, startDownload: false),
                            child: Text(l10n.load),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _isDownloading
                                ? null
                                : () =>
                                    _applyRegionRecord(r, startDownload: true),
                            child: Text(l10n.redownload),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _isDownloading
                            ? null
                            : () => _exportRegionPackage(r),
                        icon: const Icon(Icons.upload_file, size: 18),
                        label: Text(l10n.offlineMapExportPackage),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Spacer(),
                        IconButton(
                          tooltip: l10n.offlineMapDeleteRegionRecordHint,
                          onPressed: _isDownloading
                              ? null
                              : () => _deleteRegionRecord(r),
                          icon:
                              const Icon(Icons.delete, color: AgcStatus.danger),
                        ),
                      ],
                    ),
                    Text(
                      l10n.offlineMapDeleteRegionRecordNote,
                      style: TextStyle(
                          color: glass.onSurfaceVariant, fontSize: AgcType.micro),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
      ],
    );
  }
}
