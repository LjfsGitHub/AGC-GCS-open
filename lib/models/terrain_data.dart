import 'package:latlong2/latlong.dart';

/// 地形数据模型
/// 参考Mission Planner的SRTM数据实现
class TerrainData {
  /// 高程数据结果
  final double elevation;

  /// 数据来源类型
  final TerrainDataSource source;

  /// 数据精度（米）
  final double accuracy;

  /// 是否有效
  final bool isValid;

  TerrainData({
    required this.elevation,
    required this.source,
    this.accuracy = 30.0,
    this.isValid = true,
  });

  /// 创建无效数据
  factory TerrainData.invalid() {
    return TerrainData(
      elevation: 0.0,
      source: TerrainDataSource.none,
      isValid: false,
    );
  }
}

/// 地形数据来源
enum TerrainDataSource {
  /// 无数据
  none,

  /// SRTM数据（参考Mission Planner）
  srtm,

  /// OpenElevation API
  openElevation,

  /// Mapbox Terrain-DEM
  mapbox,

  /// 离线缓存
  cache,

  /// 离线DEM文件
  demFile,
}

/// 地形区域数据
class TerrainRegion {
  /// 最小纬度
  final double minLat;

  /// 最大纬度
  final double maxLat;

  /// 最小经度
  final double maxLon;

  /// 最大经度
  final double minLon;

  /// 高程数据网格（行x列）
  final List<List<double>> elevationGrid;

  /// 网格分辨率（行数x列数）
  final int resolutionX;
  final int resolutionY;

  /// 数据来源
  final TerrainDataSource source;

  TerrainRegion({
    required this.minLat,
    required this.maxLat,
    required this.minLon,
    required this.maxLon,
    required this.elevationGrid,
    required this.resolutionX,
    required this.resolutionY,
    required this.source,
  });

  /// 获取指定位置的高程（使用双线性插值）
  double getElevation(double lat, double lon) {
    if (lat < minLat || lat > maxLat || lon < minLon || lon > maxLon) {
      return 0.0;
    }

    // 计算在网格中的位置
    final latRatio = (lat - minLat) / (maxLat - minLat);
    final lonRatio = (lon - minLon) / (maxLon - minLon);

    final x = lonRatio * (resolutionX - 1);
    final y = latRatio * (resolutionY - 1);

    final x1 = x.floor();
    final x2 = (x1 + 1).clamp(0, resolutionX - 1);
    final y1 = y.floor();
    final y2 = (y1 + 1).clamp(0, resolutionY - 1);

    final fx = x - x1;
    final fy = y - y1;

    // 双线性插值
    final z11 = elevationGrid[y1][x1];
    final z12 = elevationGrid[y1][x2];
    final z21 = elevationGrid[y2][x1];
    final z22 = elevationGrid[y2][x2];

    final z1 = z11 * (1 - fx) + z12 * fx;
    final z2 = z21 * (1 - fx) + z22 * fx;

    return z1 * (1 - fy) + z2 * fy;
  }

  /// 获取区域中心点
  LatLng get center {
    return LatLng(
      (minLat + maxLat) / 2,
      (minLon + maxLon) / 2,
    );
  }

  /// 获取区域大小（度）
  double get latRange => maxLat - minLat;
  double get lonRange => maxLon - minLon;
}

/// UTM坐标点（参考Mission Planner的UTM坐标系统）
class PointUTM {
  final double easting;
  final double northing;
  final double altitude;
  final int zone;

  PointUTM({
    required this.easting,
    required this.northing,
    required this.altitude,
    required this.zone,
  });

  @override
  String toString() => 'PointUTM($easting, $northing, $altitude, zone=$zone)';
}
