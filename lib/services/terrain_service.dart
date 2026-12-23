import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/terrain_data.dart';
import 'package:latlong2/latlong.dart';

/// 地形数据服务
/// 参考Mission Planner的SRTM数据实现
/// 支持多种数据源：SRTM、OpenElevation API、Mapbox、离线缓存
class TerrainService {
  static TerrainService? _instance;
  static TerrainService get instance {
    _instance ??= TerrainService._();
    return _instance!;
  }

  TerrainService._();

  // 缓存：经纬度 -> 高程
  final Map<String, double> _elevationCache = {};

  // 缓存文件路径
  String? _cacheFilePath;

  // 是否已加载缓存
  bool _cacheLoaded = false;

  /// 初始化服务（加载缓存）
  Future<void> initialize() async {
    if (_cacheLoaded) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheDir = await getApplicationCacheDirectory();
      _cacheFilePath = '${cacheDir.path}/terrain_cache.json';

      // 加载缓存文件
      final cacheFile = File(_cacheFilePath!);
      if (await cacheFile.exists()) {
        final content = await cacheFile.readAsString();
        final Map<String, dynamic> cache = jsonDecode(content);
        _elevationCache.addAll(
          cache.map((key, value) => MapEntry(key, (value as num).toDouble())),
        );
        print('✅ [TerrainService] 已加载 ${_elevationCache.length} 个缓存的高程点');
      }
    } catch (e) {
      print('⚠️ [TerrainService] 加载缓存失败: $e');
    }

    _cacheLoaded = true;
  }

  /// 保存缓存到文件
  Future<void> _saveCache() async {
    if (_cacheFilePath == null) return;

    try {
      final cacheFile = File(_cacheFilePath!);
      await cacheFile.writeAsString(jsonEncode(_elevationCache));
    } catch (e) {
      print('⚠️ [TerrainService] 保存缓存失败: $e');
    }
  }

  /// 获取缓存键
  String _getCacheKey(double lat, double lon) {
    // 四舍五入到0.0001度（约11米精度）
    final latRounded = (lat * 10000).round() / 10000;
    final lonRounded = (lon * 10000).round() / 10000;
    return '${latRounded.toStringAsFixed(4)},${lonRounded.toStringAsFixed(4)}';
  }

  /// 获取单个点的高程（参考MP的srtm.getAltitude方法）
  /// 优先使用SRTM数据，失败则使用在线API
  Future<TerrainData> getElevation(double lat, double lon) async {
    await initialize();

    // 检查缓存
    final cacheKey = _getCacheKey(lat, lon);
    if (_elevationCache.containsKey(cacheKey)) {
      return TerrainData(
        elevation: _elevationCache[cacheKey]!,
        source: TerrainDataSource.cache,
        accuracy: 30.0,
      );
    }

    // 尝试从OpenElevation API获取
    try {
      final elevation = await _fetchFromOpenElevation(lat, lon);
      if (elevation != null) {
        _elevationCache[cacheKey] = elevation;
        _saveCache();
        return TerrainData(
          elevation: elevation,
          source: TerrainDataSource.openElevation,
          accuracy: 30.0,
        );
      }
    } catch (e) {
      print('⚠️ [TerrainService] OpenElevation API失败: $e');
    }

    // 所有数据源失败，返回默认值
    return TerrainData.invalid();
  }

  /// 批量获取高程数据（参考MP的地形网格生成）
  Future<List<double>> getElevations(List<LatLng> points) async {
    await initialize();

    // 检查缓存，找出需要请求的点
    final results = <double>[];
    final pointsToFetch = <LatLng>[];
    final indicesToFetch = <int>[];

    for (int i = 0; i < points.length; i++) {
      final cacheKey = _getCacheKey(points[i].latitude, points[i].longitude);
      if (_elevationCache.containsKey(cacheKey)) {
        results.add(_elevationCache[cacheKey]!);
      } else {
        results.add(0.0); // 占位
        pointsToFetch.add(points[i]);
        indicesToFetch.add(i);
      }
    }

    // 批量请求缺失的点
    if (pointsToFetch.isNotEmpty) {
      try {
        // 缩短超时时间，避免长时间等待
        final elevations =
            await _fetchBatchFromOpenElevation(pointsToFetch).timeout(
          const Duration(seconds: 5), // 从15秒缩短到5秒
          onTimeout: () {
            print('⚠️ [TerrainService] 批量请求超时（5秒），使用默认高程');
            // 返回默认高程列表（0米）
            return List.filled(pointsToFetch.length, 0.0);
          },
        );
        for (int i = 0; i < elevations.length; i++) {
          final idx = indicesToFetch[i];
          final point = pointsToFetch[i];
          final elevation = elevations[i];

          results[idx] = elevation;

          // 缓存结果（即使是默认值也缓存，避免重复请求）
          final cacheKey = _getCacheKey(point.latitude, point.longitude);
          _elevationCache[cacheKey] = elevation;
        }

        // 保存缓存
        _saveCache();
      } catch (e) {
        print('⚠️ [TerrainService] 批量获取高程失败: $e');
        // 失败时使用默认高程（0米）
        for (int i = 0; i < indicesToFetch.length; i++) {
          final idx = indicesToFetch[i];
          results[idx] = 0.0;
        }
      }
    }

    return results;
  }

  /// 从OpenElevation API获取单个点的高程
  Future<double?> _fetchFromOpenElevation(double lat, double lon) async {
    try {
      final response = await http
          .post(
            Uri.parse('https://api.open-elevation.com/api/v1/lookup'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'locations': [
                {'latitude': lat, 'longitude': lon}
              ]
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['results'] != null && data['results'].isNotEmpty) {
          return (data['results'][0]['elevation'] as num).toDouble();
        }
      }
    } catch (e) {
      print('⚠️ [TerrainService] OpenElevation请求失败: $e');
    }

    return null;
  }

  /// 批量从OpenElevation API获取高程
  Future<List<double>> _fetchBatchFromOpenElevation(List<LatLng> points) async {
    // 限制批量请求的点数（避免请求过大）
    const maxBatchSize = 100;
    final results = <double>[];

    for (int i = 0; i < points.length; i += maxBatchSize) {
      final batch = points.sublist(
        i,
        math.min(i + maxBatchSize, points.length),
      );

      try {
        // 缩短超时时间到5秒
        final response = await http
            .post(
              Uri.parse('https://api.open-elevation.com/api/v1/lookup'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'locations': batch
                    .map((p) => {
                          'latitude': p.latitude,
                          'longitude': p.longitude,
                        })
                    .toList(),
              }),
            )
            .timeout(const Duration(seconds: 5)); // 从15秒缩短到5秒

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data['results'] != null) {
            final elevations = (data['results'] as List)
                .map((r) => (r['elevation'] as num).toDouble())
                .toList();
            results.addAll(elevations);
            continue;
          }
        }
      } catch (e) {
        // 超时或其他错误，使用默认值
        print('⚠️ [TerrainService] 批量请求失败: $e');
      }

      // 请求失败，填充默认值（0米高程）
      results.addAll(List.filled(batch.length, 0.0));
    }

    return results;
  }

  /// 获取地形区域数据（参考MP的地形网格生成）
  /// 根据缩放级别和区域大小自适应调整分辨率
  Future<TerrainRegion> getTerrainRegion({
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
    double zoomLevel = 15.0,
  }) async {
    await initialize();

    // 计算自适应分辨率（参考MP的zoom级别计算）
    final latRange = maxLat - minLat;
    final lonRange = maxLon - minLon;
    final resolution = calculateResolution(latRange, lonRange, zoomLevel);

    // 生成采样点网格
    final points = <LatLng>[];
    for (int i = 0; i <= resolution; i++) {
      for (int j = 0; j <= resolution; j++) {
        final lat = minLat + (i / resolution) * latRange;
        final lon = minLon + (j / resolution) * lonRange;
        points.add(LatLng(lat, lon));
      }
    }

    // 批量获取高程（即使API失败也会返回默认高程0）
    List<double> elevations;
    try {
      elevations = await getElevations(points);
    } catch (e) {
      print('⚠️ [TerrainService] 获取高程失败，使用默认高程: $e');
      // 如果获取失败，使用默认高程（0米）
      elevations = List.filled(points.length, 0.0);
    }

    // 构建高程网格
    final grid = <List<double>>[];
    int idx = 0;
    for (int i = 0; i <= resolution; i++) {
      final row = <double>[];
      for (int j = 0; j <= resolution; j++) {
        row.add(elevations[idx++]);
      }
      grid.add(row);
    }

    // 判断数据源（如果所有高程都是0，可能是默认值）
    final hasRealData = elevations.any((e) => e != 0.0);
    final source = hasRealData
        ? TerrainDataSource.openElevation
        : TerrainDataSource.cache; // 使用cache表示可能是默认值

    return TerrainRegion(
      minLat: minLat,
      maxLat: maxLat,
      minLon: minLon,
      maxLon: maxLon,
      elevationGrid: grid,
      resolutionX: resolution + 1,
      resolutionY: resolution + 1,
      source: source,
    );
  }

  /// 计算自适应分辨率（参考MP的zoom级别计算）
  /// 缩放级别越高，分辨率越高；区域越小，分辨率越高
  int calculateResolution(double latRange, double lonRange, double zoomLevel) {
    // 基础分辨率（zoom 15时）
    const baseResolution = 30;
    const baseZoom = 15.0;

    // 根据zoom级别调整
    var resolution =
        (baseResolution * math.pow(2, zoomLevel - baseZoom)).round();

    // 根据区域大小调整（区域越小，分辨率越高）
    final maxRange = math.max(latRange, lonRange);
    if (maxRange < 0.01) {
      // 小于0.01度（约1km），提高分辨率
      resolution = (resolution * 1.5).round();
    } else if (maxRange < 0.1) {
      // 0.01-0.1度（1-10km），正常分辨率
    } else {
      // 大于0.1度（>10km），降低分辨率
      resolution = (resolution * 0.7).round();
    }

    // 限制范围：最小10，最大100（性能考虑）
    resolution = resolution.clamp(10, 100);

    return resolution;
  }

  /// 清除缓存
  Future<void> clearCache() async {
    _elevationCache.clear();
    if (_cacheFilePath != null) {
      final cacheFile = File(_cacheFilePath!);
      if (await cacheFile.exists()) {
        await cacheFile.delete();
      }
    }
  }
}

/// UTM坐标转换工具（参考Mission Planner的convertCoords方法）
class UTMConverter {
  /// 计算UTM Zone（参考MP的GetUTMZone方法）
  static int getUTMZone(double longitude) {
    return ((longitude + 180) / 6).floor() + 1;
  }

  /// WGS84经纬度转UTM坐标（简化实现）
  /// 参考Mission Planner的UTM转换逻辑
  static PointUTM latLonToUTM(double lat, double lon, {double altitude = 0.0}) {
    final zone = getUTMZone(lon);

    // 简化的UTM转换（使用近似公式）
    // 注意：完整的UTM转换需要复杂的椭球体计算
    // 这里使用简化版本，对于小范围区域足够精确

    const a = 6378137.0; // WGS84椭球长半轴
    const e2 = 0.00669438; // 第一偏心率平方

    final latRad = lat * math.pi / 180;
    final lonRad = lon * math.pi / 180;
    final lon0 = ((zone - 1) * 6 - 180 + 3) * math.pi / 180; // 中央经线

    final n = a / math.sqrt(1 - e2 * math.sin(latRad) * math.sin(latRad));
    final t = math.tan(latRad);
    final c = e2 * math.cos(latRad) * math.cos(latRad) / (1 - e2);
    final a0 = a * (1 - e2);
    final a1 = 1 - e2 / 4 - 3 * e2 * e2 / 64 - 5 * e2 * e2 * e2 / 256;
    final a2 = 3 * e2 / 8 + 3 * e2 * e2 / 32 + 45 * e2 * e2 * e2 / 1024;
    final a3 = 15 * e2 * e2 / 256 + 45 * e2 * e2 * e2 / 1024;
    final a4 = 35 * e2 * e2 * e2 / 3072;

    final m = a *
        (a1 * latRad -
            a2 * math.sin(2 * latRad) +
            a3 * math.sin(4 * latRad) -
            a4 * math.sin(6 * latRad));

    final dLon = lonRad - lon0;
    final x = 0.9996 *
            n *
            (dLon * math.cos(latRad) +
                dLon *
                    dLon *
                    dLon *
                    math.cos(latRad) *
                    math.cos(latRad) *
                    math.cos(latRad) *
                    (1 - t * t + c) /
                    6 +
                dLon *
                    dLon *
                    dLon *
                    dLon *
                    dLon *
                    math.cos(latRad) *
                    math.cos(latRad) *
                    math.cos(latRad) *
                    math.cos(latRad) *
                    math.cos(latRad) *
                    (5 - 18 * t * t + t * t * t * t + 72 * c - 58) /
                    120) +
        500000.0; // False Easting

    final y = 0.9996 *
        (m +
            n *
                t *
                (dLon * dLon / 2 +
                    dLon *
                        dLon *
                        dLon *
                        dLon *
                        (5 - t * t + 9 * c + 4 * c * c) /
                        24 +
                    dLon *
                        dLon *
                        dLon *
                        dLon *
                        dLon *
                        dLon *
                        (61 - 58 * t * t + t * t * t * t + 600 * c - 330) /
                        720));

    // 南半球需要加10000000
    final northing = lat < 0 ? y + 10000000 : y;

    return PointUTM(
      easting: x,
      northing: northing,
      altitude: altitude,
      zone: zone,
    );
  }

  /// UTM坐标转WGS84经纬度（简化实现）
  static LatLng utmToLatLon(PointUTM utm) {
    // 简化的反向转换
    // 注意：完整的UTM反向转换需要复杂的迭代计算
    // 这里使用简化版本

    const a = 6378137.0;
    const e2 = 0.00669438;
    const k0 = 0.9996;
    // 计算 e1 = (1 - sqrt(1 - e2)) / (1 + sqrt(1 - e2))
    // 使用 final 而不是 const，因为 math.sqrt() 不是编译时常量
    final e1 = (1 - math.sqrt(1 - e2)) / (1 + math.sqrt(1 - e2));

    final x = utm.easting - 500000.0; // 移除False Easting
    final y = utm.northing;
    final lon0 = ((utm.zone - 1) * 6 - 180 + 3) * math.pi / 180;

    final m = y / k0;
    final mu =
        m / (a * (1 - e2 / 4 - 3 * e2 * e2 / 64 - 5 * e2 * e2 * e2 / 256));

    final lat1 = mu +
        (3 * e1 / 2 - 27 * e1 * e1 * e1 / 32) * math.sin(2 * mu) +
        (21 * e1 * e1 / 16 - 55 * e1 * e1 * e1 * e1 / 32) * math.sin(4 * mu) +
        (151 * e1 * e1 * e1 / 96) * math.sin(6 * mu);

    final n1 = a / math.sqrt(1 - e2 * math.sin(lat1) * math.sin(lat1));
    final t1 = math.tan(lat1);
    final c1 = e2 * math.cos(lat1) * math.cos(lat1) / (1 - e2);
    final d = x / (n1 * k0);

    final lat = lat1 -
        (n1 * t1 / k0) *
            (d * d / 2 -
                d *
                    d *
                    d *
                    d *
                    (5 + 3 * t1 * t1 + 10 * c1 - 4 * c1 * c1 - 9 * e2) /
                    24 +
                d *
                    d *
                    d *
                    d *
                    d *
                    d *
                    (61 +
                        90 * t1 * t1 +
                        298 * c1 +
                        45 * t1 * t1 * t1 * t1 -
                        252 * e2 -
                        3 * c1 * c1) /
                    720);

    final lon = lon0 +
        (d -
                d * d * d * (1 + 2 * t1 * t1 + c1) / 6 +
                d *
                    d *
                    d *
                    d *
                    d *
                    (5 -
                        2 * c1 +
                        28 * t1 * t1 -
                        3 * c1 * c1 +
                        8 * e2 +
                        24 * t1 * t1 * t1 * t1) /
                    120) /
            math.cos(lat1);

    return LatLng(lat * 180 / math.pi, lon * 180 / math.pi);
  }
}
