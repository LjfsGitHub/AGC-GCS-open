/// AGC 离线地图包（`.agcmap.zip`）格式规范。
///
/// 包结构：
/// ```
/// manifest.json
/// offline_prefetch/{source}/{layerType}/{z}/{x}/{y}.png
/// ```
///
/// - [source]: `tianditu` | `google` | `gaode`
/// - [layerType]: `img` | `vec`；天地图额外含 `img_label` | `vec_label`
/// - 瓦片坐标系：Web 墨卡托 XYZ，PNG 原始字节
class OfflineMapPackageManifest {
  static const String formatId = 'agc-offline-map';
  static const int formatVersion = 1;
  static const String manifestFileName = 'manifest.json';
  static const String tilesRootDir = 'offline_prefetch';
  static const List<String> allowedSources = ['tianditu', 'google', 'gaode'];
  static const List<String> allowedLayerTypes = [
    'img',
    'vec',
    'img_label',
    'vec_label',
  ];

  final String mapSource;
  final int mapLayerType;
  final int zoomMin;
  final int zoomMax;
  final Map<String, double> bounds;
  final List<Map<String, double>> points;
  final List<String> layerTypes;
  final int tileCount;
  final int totalBytes;
  final String createdAt;
  final String? appVersion;

  const OfflineMapPackageManifest({
    required this.mapSource,
    required this.mapLayerType,
    required this.zoomMin,
    required this.zoomMax,
    required this.bounds,
    required this.points,
    required this.layerTypes,
    required this.tileCount,
    required this.totalBytes,
    required this.createdAt,
    this.appVersion,
  });

  Map<String, dynamic> toJson() => {
        'format': formatId,
        'version': formatVersion,
        'createdAt': createdAt,
        if (appVersion != null) 'appVersion': appVersion,
        'mapSource': mapSource,
        'mapLayerType': mapLayerType,
        'zoomMin': zoomMin,
        'zoomMax': zoomMax,
        'bounds': bounds,
        'points': points,
        'layerTypes': layerTypes,
        'tileCount': tileCount,
        'totalBytes': totalBytes,
      };

  factory OfflineMapPackageManifest.fromJson(Map<String, dynamic> json) {
    final boundsRaw = json['bounds'];
    final pointsRaw = json['points'];
    final layerTypesRaw = json['layerTypes'];

    return OfflineMapPackageManifest(
      mapSource: (json['mapSource'] ?? '').toString(),
      mapLayerType: (json['mapLayerType'] as num?)?.toInt() ?? 1,
      zoomMin: (json['zoomMin'] as num?)?.toInt() ?? 0,
      zoomMax: (json['zoomMax'] as num?)?.toInt() ?? 18,
      bounds: _parseBounds(boundsRaw),
      points: _parsePoints(pointsRaw),
      layerTypes: layerTypesRaw is List
          ? layerTypesRaw.map((e) => e.toString()).toList()
          : const [],
      tileCount: (json['tileCount'] as num?)?.toInt() ?? 0,
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      createdAt: (json['createdAt'] ?? '').toString(),
      appVersion: json['appVersion']?.toString(),
    );
  }

  static Map<String, double> _parseBounds(Object? raw) {
    if (raw is! Map) return const {};
    double read(String key) => (raw[key] as num?)?.toDouble() ?? 0;
    return {
      'minLat': read('minLat'),
      'maxLat': read('maxLat'),
      'minLon': read('minLon'),
      'maxLon': read('maxLon'),
    };
  }

  static List<Map<String, double>> _parsePoints(Object? raw) {
    if (raw is! List) return const [];
    final out = <Map<String, double>>[];
    for (final item in raw) {
      if (item is! Map) continue;
      out.add({
        'lat': (item['lat'] as num?)?.toDouble() ?? 0,
        'lon': (item['lon'] as num?)?.toDouble() ?? 0,
      });
    }
    return out;
  }

  /// 校验 manifest 字段合法性；失败时返回错误描述。
  static String? validate(Map<String, dynamic> json) {
    if (json['format'] != formatId) {
      return 'invalid format';
    }
    final version = (json['version'] as num?)?.toInt();
    if (version == null || version > formatVersion) {
      return 'unsupported version';
    }
    final source = (json['mapSource'] ?? '').toString();
    if (!allowedSources.contains(source)) {
      return 'invalid mapSource';
    }
    final layerTypes = json['layerTypes'];
    if (layerTypes is! List || layerTypes.isEmpty) {
      return 'missing layerTypes';
    }
    for (final lt in layerTypes) {
      if (!allowedLayerTypes.contains(lt.toString())) {
        return 'invalid layerType: $lt';
      }
    }
    final bounds = json['bounds'];
    if (bounds is! Map) return 'missing bounds';
    for (final key in ['minLat', 'maxLat', 'minLon', 'maxLon']) {
      if (bounds[key] is! num) return 'invalid bounds';
    }
    return null;
  }

  /// 将 manifest 转为离线区域记录（写入 SharedPreferences）。
  Map<String, dynamic> toRegionRecord({String? id}) {
    final now = DateTime.now();
    return {
      'id': id ?? now.millisecondsSinceEpoch.toString(),
      'createdAt': createdAt.isNotEmpty ? createdAt : now.toIso8601String(),
      'mapSource': _mapSourceIndex(mapSource),
      'mapLayerType': mapLayerType,
      'zoomMin': zoomMin,
      'zoomMax': zoomMax,
      'totalRequests': tileCount,
      'bounds': bounds,
      'points': points,
    };
  }

  static int _mapSourceIndex(String source) {
    switch (source) {
      case 'tianditu':
        return 0;
      case 'google':
        return 1;
      case 'gaode':
        return 2;
      default:
        return 0;
    }
  }

  static String mapSourceFromIndex(int index) {
    switch (index) {
      case 1:
        return 'google';
      case 2:
        return 'gaode';
      default:
        return 'tianditu';
    }
  }

  static List<String> layerTypesForSource(String source, int mapLayerType) {
    final lt = mapLayerType == 0 ? 'img' : 'vec';
    if (source == 'tianditu') {
      return [lt, '${lt}_label'];
    }
    return [lt];
  }
}
