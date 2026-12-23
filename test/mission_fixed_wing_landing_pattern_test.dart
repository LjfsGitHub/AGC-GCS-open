import 'package:agc_flutter/utils/mission_fixed_wing_landing_pattern.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('MissionFixedWingLandingPattern.buildSequence', () {
    test('先在预进近点上空盘旋下高，再直线进场（工单#29）', () {
      const land = LatLng(31.0, 120.0);
      final items = MissionFixedWingLandingPattern.buildSequence(
        landWgs84: land,
        finalApproachBearingDeg: 90,
        distanceLandToApproachM: 300,
        distanceApproachToPreApproachM: 400,
        loiterAltitudeM: 60,
        loiterRadiusM: 80,
        loiterClockwise: true,
      );

      expect(items.length, 4);
      expect(items[0].command, 31); // LOITER_TO_ALT：预进近点上空盘旋下高
      expect(items[1].command, 189); // DO_LAND_START
      expect(items[2].command, 16); // NAV_WAYPOINT 进近点（直线进场）
      expect(items[3].command, 21); // LAND

      // 下高盘旋与降落段标记都在预进近点（远离跑道口）
      expect(items[0].latitude, closeTo(items[1].latitude, 1e-6));
      expect(items[0].longitude, closeTo(items[1].longitude, 1e-6));
      expect(items[0].altitude, 60);
      expect(items[0].param1, 1.0); // heading required
      expect(items[0].param2, 80.0); // radius
      expect(items[0].param3, 0);

      // 进近点为普通 NAV 航点，保持进场高度
      expect(items[2].altitude, 60);

      // LAND：偏航角在 param4，param2=precision land mode 必须为 0
      expect(items[3].param2, 0);
      expect(items[3].param4, 90.0);
    });

    test('含预进近前盘旋时顺序为 高空盘旋→下高→标记→直线进场', () {
      const land = LatLng(31.0, 120.0);
      final items = MissionFixedWingLandingPattern.buildSequence(
        landWgs84: land,
        finalApproachBearingDeg: 0,
        distanceLandToApproachM: 300,
        distanceApproachToPreApproachM: 400,
        loiterAltitudeM: 50,
        loiterRadiusM: 60,
        loiterClockwise: false,
        addPreApproachLoiter: true,
      );

      expect(items.length, 5);
      expect(items[0].command, 18); // LOITER_TURNS 高空盘旋
      expect(items[1].command, 31); // LOITER_TO_ALT 下高
      expect(items[2].command, 189);
      expect(items[3].command, 16);
      expect(items[4].command, 21);
      expect(items[1].altitude, 50);
      expect(items[1].param2.abs(), 60);
    });
  });
}
