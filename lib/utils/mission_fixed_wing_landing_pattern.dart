import 'package:latlong2/latlong.dart';

import '../models/mission_item.dart';
import '../models/mission_takeoff_landing_settings.dart';
import 'geo_bearing_offset.dart';

/// 固定翼进场：着陆点 / 进近点 / 预进近点共线（与跑道延长线一致），可选在预进近点前增加高空盘旋。
///
/// 任务顺序（航迹顺序，工单#29：先下高、再直线进场，不得先飞到跑道口再盘旋）：
/// 预进近前高空盘旋（可选）→ **LOITER_TO_ALT**（预进近点上空盘旋下高至进场高度）→
/// **DO_LAND_START**（降落段标记）→ **NAV_WAYPOINT**（进近点，直线进场）→ **LAND**（着陆点）。
class MissionFixedWingLandingPattern {
  MissionFixedWingLandingPattern._();

  /// 最终进近航向：飞机朝接地点飞行时的真北方位角 [0,360)。
  static double normalizeBearingDeg(double degrees) {
    var b = degrees % 360.0;
    if (b < 0) b += 360.0;
    return b;
  }

  /// 背向跑道、沿延长线向外侧方向的真北方位角（着陆点向进近/预进近一侧）。
  static double upstreamBearingDeg(double finalApproachBearingDeg) =>
      normalizeBearingDeg(finalApproachBearingDeg + 180.0);

  /// 由着陆点、[finalApproachBearingDeg] 与距离生成共线点：先进近点后预进近点。
  static ({LatLng approach, LatLng preApproach}) computeApproachAndPreApproach({
    required LatLng landWgs84,
    required double finalApproachBearingDeg,
    required double distanceLandToApproachM,
    required double distanceApproachToPreApproachM,
  }) {
    final up = upstreamBearingDeg(finalApproachBearingDeg);
    final approach = GeoBearingOffset.offsetWgs84(
      landWgs84,
      up,
      distanceLandToApproachM.clamp(30.0, 50000.0),
    );
    final preApproach = GeoBearingOffset.offsetWgs84(
      approach,
      up,
      distanceApproachToPreApproachM.clamp(30.0, 50000.0),
    );
    return (approach: approach, preApproach: preApproach);
  }

  /// 预进近点再向外延伸 [distanceM] 的盘旋下高点（仍在同一直线上）。
  static LatLng computePreApproachHoldPoint({
    required LatLng preApproachWgs84,
    required double finalApproachBearingDeg,
    required double distanceM,
  }) {
    final up = upstreamBearingDeg(finalApproachBearingDeg);
    return GeoBearingOffset.offsetWgs84(
      preApproachWgs84,
      up,
      distanceM.clamp(50.0, 50000.0),
    );
  }

  /// [preLoiterAltitudeM] 若与 [loiterAltitudeM] 相同或更低，则自动抬高 40m 以保证下高空间。
  static List<MissionItem> buildSequence({
    required LatLng landWgs84,
    required double finalApproachBearingDeg,
    required double distanceLandToApproachM,
    required double distanceApproachToPreApproachM,
    required double loiterAltitudeM,
    required double loiterRadiusM,
    required bool loiterClockwise,
    double landAbortAltitudeM = 0,
    double headingRequired = 1.0,
    double xtrack = 0.0,
    bool addPreApproachLoiter = false,
    double distancePreApproachToHoldM = 300,
    double preLoiterTurns = 2,
    double? preLoiterAltitudeM,
  }) {
    final bearing = normalizeBearingDeg(finalApproachBearingDeg);
    final col = computeApproachAndPreApproach(
      landWgs84: landWgs84,
      finalApproachBearingDeg: bearing,
      distanceLandToApproachM: distanceLandToApproachM,
      distanceApproachToPreApproachM: distanceApproachToPreApproachM,
    );
    final approach = col.approach;
    final preApproach = col.preApproach;

    final r = MissionTakeoffLandingSettings.signedLoiterRadiusM(
      loiterRadiusM,
      loiterClockwise,
    );

    var holdAlt = preLoiterAltitudeM ?? (loiterAltitudeM + 40.0);
    if (holdAlt <= loiterAltitudeM + 5.0) {
      holdAlt = loiterAltitudeM + 40.0;
    }

    final out = <MissionItem>[];
    var seq = 1;

    if (addPreApproachLoiter) {
      final hold = computePreApproachHoldPoint(
        preApproachWgs84: preApproach,
        finalApproachBearingDeg: bearing,
        distanceM: distancePreApproachToHoldM,
      );
      out.add(
        MissionItem.loiterTurns(
          seq: seq++,
          latitude: hold.latitude,
          longitude: hold.longitude,
          altitude: holdAlt,
          turns: preLoiterTurns.clamp(0.5, 99.0),
          headingRequired: 1.0,
          radiusM: r,
          xtrack: 0.0,
        ),
      );
    }

    // 工单#29：下高盘旋必须在预进近点上空完成（远离跑道口），到位后直线进场。
    // 此前 LOITER_TO_ALT 放在离接地点仅数百米的进近点且 headingRequired=1，
    // 表现为「先飞到跑道口再盘旋下高」。
    out.add(
      MissionItem.loiterToAlt(
        seq: seq++,
        latitude: preApproach.latitude,
        longitude: preApproach.longitude,
        altitudeM: loiterAltitudeM,
        headingRequired: headingRequired,
        radiusM: r,
        xtrack: xtrack,
      ),
    );
    // DO_LAND_START 仅为降落段标记、不会导航到该坐标（与 ArduPilot 语义一致）。
    out.add(
      MissionItem.doLandStart(
        seq: seq++,
        latitude: preApproach.latitude,
        longitude: preApproach.longitude,
        altitude: loiterAltitudeM,
      ),
    );
    // 进近点改为普通 NAV 航点：从下高点起保持进场高度直线下滑，不再盘旋。
    final approachAcceptM = loiterRadiusM.abs().clamp(45.0, 150.0);
    out.add(
      MissionItem.waypoint(
        seq: seq++,
        latitude: approach.latitude,
        longitude: approach.longitude,
        altitude: loiterAltitudeM,
        param2: approachAcceptM,
        param4: bearing,
      ),
    );
    out.add(
      MissionItem.land(
        seq: seq++,
        latitude: landWgs84.latitude,
        longitude: landWgs84.longitude,
        param1: landAbortAltitudeM > 0 ? landAbortAltitudeM : 0.0,
        // MAVLink NAV_LAND：param2=precision land mode（0=普通），偏航角在 param4。
        // 此前把进场方位角写进 param2 会被 ArduPilot 当成非法的 precision land mode。
        param4: bearing,
      ),
    );
    return out;
  }

  /// 默认接地点：沿参考点向 HOME 方向约 280 m（用于初次打开向导）。
  static LatLng defaultLandFromLoiter(
    LatLng loiterWgs84,
    LatLng homeRefWgs84,
  ) {
    const d = Distance();
    final dist = d.as(LengthUnit.Meter, loiterWgs84, homeRefWgs84);
    if (dist < 10) {
      return GeoBearingOffset.offsetWgs84(loiterWgs84, 180, 280);
    }
    final bearing = d.bearing(loiterWgs84, homeRefWgs84);
    return GeoBearingOffset.offsetWgs84(loiterWgs84, bearing, 280);
  }
}
