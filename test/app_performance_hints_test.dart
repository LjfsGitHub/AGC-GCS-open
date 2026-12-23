import 'package:agc_flutter/config/app_performance_hints.dart';
import 'package:agc_flutter/services/map_tile_cache_service.dart';
import 'package:agc_flutter/utils/mission_map_render_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    AppPerformanceHints.syncFromPreferences(
      lowPerformanceMode: false,
      reduceTelemetryRebuilds: false,
      scrollThrottleMs: 16,
    );
  });

  group('AppPerformanceHints low performance knobs', () {
    test('默认档位与当前配置一致', () {
      AppPerformanceHints.syncFromPreferences(
        lowPerformanceMode: false,
        reduceTelemetryRebuilds: false,
        scrollThrottleMs: 16,
      );
      expect(AppPerformanceHints.imageCacheMaxBytes, 100 * 1024 * 1024);
      // 3.0.36 起默认瓦片内存档位由 100 / 32MB 上调到 140 / 48MB。
      expect(AppPerformanceHints.tileMemoryLruMax, 140);
      expect(AppPerformanceHints.tileMemoryMaxBytes, 48 * 1024 * 1024);
      expect(MapTileCacheService.memoryCacheMaxBytes, 48 * 1024 * 1024);
      expect(AppPerformanceHints.tileMaxConcurrentDownloads, 8);
      expect(AppPerformanceHints.tiandituLabelLayerEnabled, isTrue);
      expect(AppPerformanceHints.maxFlightPathMapPoints, 500);
    });

    test('低性能档位降内存与地图负载', () {
      AppPerformanceHints.syncFromPreferences(
        lowPerformanceMode: true,
        reduceTelemetryRebuilds: true,
        scrollThrottleMs: 32,
      );
      expect(AppPerformanceHints.imageCacheMaxBytes, 32 * 1024 * 1024);
      expect(AppPerformanceHints.tileMemoryLruMax, 40);
      expect(AppPerformanceHints.tileMemoryMaxBytes, 8 * 1024 * 1024);
      expect(MapTileCacheService.memoryCacheMaxBytes, 8 * 1024 * 1024);
      expect(AppPerformanceHints.tileMaxConcurrentDownloads, 3);
      expect(AppPerformanceHints.tilePanBuffer, 1);
      expect(AppPerformanceHints.tiandituLabelLayerEnabled, isFalse);
      expect(AppPerformanceHints.flightPathPollArmed.inMilliseconds, 500);
      expect(AppPerformanceHints.maxFlightPathMapPoints, 200);
      expect(AppPerformanceHints.missionLoiterMapDecorationsEnabled, isTrue);
    });
  });

  group('MissionMapRenderPolicy low performance', () {
    test('低性能关闭线段标签并更早走圆点', () {
      expect(
        MissionMapRenderPolicy.showSegmentLabels(
          waypointCount: 10,
          zoom: 16,
          lowPerformanceMode: true,
        ),
        isFalse,
      );
      expect(
        MissionMapRenderPolicy.showSegmentLabels(
          waypointCount: 80,
          zoom: 16,
          lowPerformanceMode: false,
        ),
        isTrue,
      );
      expect(
        MissionMapRenderPolicy.denseCircleThreshold(
          isMobile: true,
          lowPerformanceMode: true,
        ),
        30,
      );
      expect(
        MissionMapRenderPolicy.useCircleDots(
          waypointCount: 35,
          isMobile: true,
          lowPerformanceMode: true,
        ),
        isTrue,
      );
      expect(
        MissionMapRenderPolicy.useCircleDots(
          waypointCount: 500,
          isMobile: true,
          lowPerformanceMode: false,
        ),
        isTrue,
      );
    });
  });
}
