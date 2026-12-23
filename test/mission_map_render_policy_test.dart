import 'package:agc_flutter/utils/mission_map_render_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MissionMapRenderPolicy', () {
    test('高性能：安全阈值以内保留完整 Marker', () {
      expect(
        MissionMapRenderPolicy.markerSampleInterval(
          waypointCount: 80,
          zoom: 16,
          isMobile: true,
          lowPerformanceMode: false,
        ),
        1,
      );
    });

    test('低性能：138 航点低缩放会采样', () {
      final interval = MissionMapRenderPolicy.markerSampleInterval(
        waypointCount: 138,
        zoom: 12,
        isMobile: true,
        lowPerformanceMode: true,
      );
      expect(interval, greaterThan(1));
      expect(
        MissionMapRenderPolicy.useCircleDots(
          waypointCount: 138,
          isMobile: true,
          lowPerformanceMode: true,
        ),
        isTrue,
      );
    });

    test('applyMandatoryWaypointSampleIndices keeps user wp 2', () {
      final indices = <int>{0, 2};
      MissionMapRenderPolicy.applyMandatoryWaypointSampleIndices(indices, 5);
      expect(indices, contains(1));
      expect(indices, contains(0));
      expect(indices, contains(4));
    });

    test('高性能小任务显示线段标签，低性能关闭', () {
      expect(
        MissionMapRenderPolicy.showSegmentLabels(
          waypointCount: 80,
          zoom: 16,
          lowPerformanceMode: false,
        ),
        isTrue,
      );
      expect(
        MissionMapRenderPolicy.showSegmentLabels(
          waypointCount: 12,
          zoom: 15,
          lowPerformanceMode: true,
        ),
        isFalse,
      );
    });

    test('普通档低数量仍使用完整 Marker', () {
      expect(
        MissionMapRenderPolicy.useCircleDots(
          waypointCount: 80,
          isMobile: true,
          lowPerformanceMode: false,
        ),
        isFalse,
      );
      expect(
        MissionMapRenderPolicy.shouldViewportCull(
          500,
          lowPerformanceMode: false,
        ),
        isFalse,
      );
    });

    test('200 个航点进入跨设备安全渲染预算', () {
      final interval = MissionMapRenderPolicy.markerSampleInterval(
        waypointCount: 200,
        zoom: 15,
        isMobile: true,
        lowPerformanceMode: false,
      );
      expect(interval, 4);
      expect((200 / interval).ceil(), lessThanOrEqualTo(64));
      expect(
        MissionMapRenderPolicy.useCircleDots(
          waypointCount: 200,
          isMobile: true,
          lowPerformanceMode: false,
        ),
        isTrue,
      );
      expect(
        MissionMapRenderPolicy.showSegmentLabels(
          waypointCount: 200,
          zoom: 15,
          lowPerformanceMode: false,
        ),
        isFalse,
      );
      expect(
        MissionMapRenderPolicy.maxWaypointMarkerWidgets,
        lessThan(200),
      );
      expect(
        MissionMapRenderPolicy.showLoiterDecorations(
          waypointCount: 95,
          lowPerformanceMode: false,
        ),
        isTrue,
      );
      expect(
        MissionMapRenderPolicy.showLoiterDecorations(
          waypointCount: 96,
          lowPerformanceMode: true,
        ),
        isTrue,
      );
    });

    test('低性能 35 航点走圆点', () {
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
          waypointCount: 20,
          isMobile: true,
          lowPerformanceMode: true,
        ),
        isFalse,
      );
    });

    test('起飞降落返航保留完整 Marker', () {
      expect(MissionMapRenderPolicy.keepFullWaypointMarker(16), isFalse);
      expect(MissionMapRenderPolicy.keepFullWaypointMarker(22), isTrue);
    });
  });
}
