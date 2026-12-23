import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/srtm_elevation_service.dart';

void main() {
  group('SrtmElevationService.tileIndex', () {
    test('names positive lat/lon correctly', () {
      final idx = SrtmElevationService.tileIndex(47.5, 11.7);
      expect(idx.swLat, 47);
      expect(idx.swLon, 11);
      expect(idx.name, 'N47E011.hgt');
    });

    test('names southern/western hemispheres', () {
      final idx = SrtmElevationService.tileIndex(-33.2, -70.8);
      expect(idx.swLat, -34);
      expect(idx.swLon, -71);
      expect(idx.name, 'S34W071.hgt');
    });
  });
}

/// SITL 手动联调步骤（需 ArduPilot SITL + TERRAIN_ENABLE=1）：
/// 1. 在 AGC 地形管理 → SRTM 页预下载任务区域瓦片
/// 2. 连接 SITL，确认 TERRAIN_ENABLE=1、TERRAIN_SPACING=100
/// 3. 上传含 terrain-alt 航点任务，观察右上角「地形负载进度」→「完成」
/// 4. 确认 STATUSTEXT 不再出现 waiting for terrain data
/// 5. 可选：与 QGC 并行抓包对比 TERRAIN_DATA 的 lat/lon/grid_spacing 一致
