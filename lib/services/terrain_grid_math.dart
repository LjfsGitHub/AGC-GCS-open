import 'dart:math' as math;

/// MAVLink Terrain Protocol 网格坐标换算。
/// 参考 https://mavlink.io/en/services/terrain.html 与 ArduPilot AP_Terrain。
class TerrainGridMath {
  static const int gridColumns = 8;
  static const int gridRows = 7;
  static const int maxGridBits = gridColumns * gridRows; // 56
  static const int pointsPerBlock = 16; // 4x4
  static const int pointsPerBlockSide = 4;

  /// 从 mask 中提取置位的 grid bit 索引（0..55，row-major：先西→东，再南→北）。
  static List<int> setBitsFromMask(int mask) {
    final bits = <int>[];
    for (var i = 0; i < maxGridBits; i++) {
      if ((mask & (1 << i)) != 0) {
        bits.add(i);
      }
    }
    return bits;
  }

  /// 将 degE7 转为度。
  static double degE7ToDeg(int degE7) => degE7 / 1e7;

  /// 将度转为 degE7。
  static int degToDegE7(double deg) => (deg * 1e7).round();

  /// 计算 4×4 块内 16 个采样点的 WGS84 坐标（南→北、西→东，row-major）。
  static List<({double lat, double lon})> blockSamplePoints({
    required double refLatDeg,
    required double refLonDeg,
    required int gridBit,
    required int gridSpacingM,
  }) {
    final col = gridBit % gridColumns;
    final row = gridBit ~/ gridColumns;
    final blockEastM = col * (pointsPerBlockSide - 1) * gridSpacingM.toDouble();
    final blockNorthM = row * (pointsPerBlockSide - 1) * gridSpacingM.toDouble();

    final points = <({double lat, double lon})>[];
    for (var py = 0; py < pointsPerBlockSide; py++) {
      for (var px = 0; px < pointsPerBlockSide; px++) {
        final eastM = blockEastM + px * gridSpacingM;
        final northM = blockNorthM + py * gridSpacingM;
        points.add((
          lat: offsetLat(refLatDeg, northM),
          lon: offsetLon(refLatDeg, refLonDeg, eastM),
        ));
      }
    }
    return points;
  }

  /// 北向偏移（米）→ 纬度。
  static double offsetLat(double refLatDeg, double northM) {
    return refLatDeg + northM / 111319.492;
  }

  /// 东向偏移（米）→ 经度。
  static double offsetLon(double refLatDeg, double refLonDeg, double eastM) {
    final cosLat = math.cos(refLatDeg * math.pi / 180.0);
    if (cosLat.abs() < 1e-6) return refLonDeg;
    return refLonDeg + eastM / (111319.492 * cosLat);
  }

  /// 任务区域需校验的采样点（terrain-alt 航点 + 包围盒角点）。
  static List<({double lat, double lon})> missionCheckPoints({
    required List<({double lat, double lon, int frame})> waypoints,
    required bool fullMissionBounds,
    int gridSpacingM = 100,
  }) {
    final points = <({double lat, double lon})>[];
    final seen = <String>{};

    void add(double lat, double lon) {
      final key =
          '${lat.toStringAsFixed(5)},${lon.toStringAsFixed(5)}';
      if (seen.add(key)) {
        points.add((lat: lat, lon: lon));
      }
    }

    for (final wp in waypoints) {
      if (wp.frame == 10) {
        // MAV_FRAME_GLOBAL_TERRAIN_ALT
        add(wp.lat, wp.lon);
      }
    }

    if (fullMissionBounds && waypoints.isNotEmpty) {
      var minLat = waypoints.first.lat;
      var maxLat = waypoints.first.lat;
      var minLon = waypoints.first.lon;
      var maxLon = waypoints.first.lon;
      for (final wp in waypoints) {
        if (wp.lat < minLat) minLat = wp.lat;
        if (wp.lat > maxLat) maxLat = wp.lat;
        if (wp.lon < minLon) minLon = wp.lon;
        if (wp.lon > maxLon) maxLon = wp.lon;
      }
      add(minLat, minLon);
      add(minLat, maxLon);
      add(maxLat, minLon);
      add(maxLat, maxLon);
      add((minLat + maxLat) / 2, (minLon + maxLon) / 2);
    }

    return points;
  }
}
