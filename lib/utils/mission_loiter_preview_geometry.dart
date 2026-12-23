import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/mission_item.dart';

/// 地图上盘旋预览：半径解析、圆环折线、航段经盘旋中心的圆弧近似（仅地面站示意）。
///
/// **为何定时盘旋等从飞控「下载」看不到真实半径米数？**
/// ArduPilot 在 MISSION 回读里对 [MAV_CMD_NAV_LOITER_TIME]（19）等常把 **param3 写成 ±1**（仅顺/逆时针），
/// 或 **0**（用机载默认）；机上执行仍可能按上传时的半径，但 **GCS 从 MISSION_ITEM 里读不到米数**。
/// 本Apply因此：① 用 `WP_LOITER_RAD` / `LOITER_RADIUS` 等参数做显示回退（与 Mission Planner 思路一致）；
/// ② 在本软件内上传成功后再下载时，用 `MissionService` 的上传快照恢复 param3。
class MissionLoiterPreviewGeometry {
  MissionLoiterPreviewGeometry._();

  static const Distance _dist = Distance();

  /// ArduPilot 回读 MISSION 时 param3 常为 +1 / -1（浮点略有误差），不代表 1m 半径。
  static bool _param3NearPlusOrMinusOne(double p3) {
    return (p3 - 1.0).abs() <= 0.05 || (p3 + 1.0).abs() <= 0.05;
  }

  /// 飞控（尤其 ArduPilot）常以半径 **0** 表示「使用机载默认盘旋半径」；MISSION 回读时仍为 0，
  /// 地面站地图预览用本值作回退，故会出现「图上有一圈、编辑里半径为 0」。
  static const double kDefaultLoiterRadiusM = 80.0;

  /// MAVLink：LOITER_* 的半径在 **param3**（正负表顺/逆时针）。兼容旧任务：半径曾在 17 的 param1、在 18/19 的 param2。
  /// ArduPilot 部分固件对 LOITER_TIME 回传 param3=±1 仅表示转向，非米数，此时按「无显式半径」用
  /// [vehicleDefaultLoiterM]（若已解析机载参数）或 [fallbackM]。
  static double radiusMeters(
    MissionItem item, {
    double fallbackM = kDefaultLoiterRadiusM,
    double? vehicleDefaultLoiterM,
  }) {
    final implicitM = vehicleDefaultLoiterM ?? fallbackM;
    switch (item.command) {
      case 17:
        if (item.param3.abs() > 1.0 + 1e-6) return item.param3.abs();
        if (item.param1.abs() >= 1) return item.param1.abs();
        return implicitM;
      case 18:
      case 19:
        if (_isArduPilotLoiterTimeDirectionOnly(item) ||
            _isArduPilotLoiterTurnsDirectionOnly(item)) {
          return implicitM;
        }
        if (item.param3.abs() > 1.0 + 1e-6) return item.param3.abs();
        if (item.param2 > 1 || item.param2 < -1) {
          return item.param2.abs();
        }
        return implicitM;
      case 31:
        // MAVLink：半径在 param2。旧 AGC 误写在 param3。
        if (item.param2.abs() > 1.0 + 1e-6) return item.param2.abs();
        if (item.param3.abs() > 1.0 + 1e-6) return item.param3.abs();
        return implicitM;
      default:
        return fallbackM;
    }
  }

  /// 任务项未给出米级半径时是否与地图/列表使用同一套「隐式」判定（用于遥测刷新编辑框）。
  static bool usesImplicitLoiterRadiusMeters(MissionItem item) {
    if (!isLoiterCommand(item.command)) return false;
    final it = item.normalizeLegacyLoiterParams();
    if (it.command == 19) {
      return it.param3.abs() < 1.0 - 1e-9 ||
          isArduPilotLoiterTimeDirectionFlagOnly(it);
    }
    if (it.command == 18) {
      return it.param3.abs() < 1.0 - 1e-9 ||
          isArduPilotLoiterTurnsDirectionFlagOnly(it);
    }
    if (it.command == 31) {
      return it.param2.abs() < 1.0 - 1e-9 && it.param3.abs() < 1.0 - 1e-9;
    }
    return it.param3.abs() < 1.0 - 1e-9;
  }

  /// 从已缓存的飞控参数表推断「机载默认盘旋半径」（米）。MISSION 常为 0 或 ±1 时不回传真实米数，此处与 ArduPilot 行为对齐。
  ///
  /// 顺序：`LOITER_RADIUS`（固定翼/Plane 常见，米）→ `WP_LOITER_RAD` → `WPNAV_RADIUS`（厘米）→ `Q_WP_RADIUS`（厘米）。
  /// 与 Mission Planner 读取盘旋默认半径的顺序对齐。
  /// PX4 额外支持 `NAV_LOITER_RAD` / `MC_CIRCLE_RADIUS` 等。
  static double? resolveVehicleDefaultLoiterRadiusMetersFromMap(
    Map<String, double> params,
  ) {
    final loiterPlane = params['LOITER_RADIUS'];
    if (loiterPlane != null && loiterPlane.abs() >= 0.5) {
      return loiterPlane.abs();
    }
    final loiter = params['WP_LOITER_RAD'];
    if (loiter != null && loiter.abs() >= 0.5) {
      return loiter.abs();
    }
    final wpNav = params['WPNAV_RADIUS'];
    if (wpNav != null && wpNav > 0.5) {
      return wpNav / 100.0;
    }
    final qWp = params['Q_WP_RADIUS'];
    if (qWp != null && qWp > 0.5) {
      return qWp / 100.0;
    }
    // PX4 常见
    final navLoiter = params['NAV_LOITER_RAD'];
    if (navLoiter != null && navLoiter.abs() >= 0.5) {
      return navLoiter.abs();
    }
    final mcCircle = params['MC_CIRCLE_RADIUS'];
    if (mcCircle != null && mcCircle > 0.5) {
      return mcCircle;
    }
    return null;
  }

  static bool _isArduPilotLoiterTimeDirectionOnly(MissionItem item) {
    if (item.command != 19) return false;
    // param2 非零时常为「离场前对准航向」开关，此时 param3 仍可能是 ±1 方向标志
    if (item.param2.abs() > 1.0 + 1e-5) return false;
    return _param3NearPlusOrMinusOne(item.param3);
  }

  /// ArduPilot 对 **LOITER_TURNS**（18）回读也可能仅给 param3=±1（与 LOITER_TIME 类似）。
  static bool _isArduPilotLoiterTurnsDirectionOnly(MissionItem item) {
    if (item.command != 18) return false;
    // param2 明显大于 1 时更可能为旧版「半径在 param2」布局，避免误判
    if (item.param2.abs() > 1.0 + 1e-5) return false;
    return _param3NearPlusOrMinusOne(item.param3);
  }

  /// ArduPilot 对 **LOITER_TIME** 回读 MISSION 时常把 **param3 写成 ±1** 只表示顺/逆时针，**不是**半径米数（半径用机载 WP_LOITER_RAD 等）。
  /// 与 [radiusMeters] 内判定一致，供编辑框与列表展示使用。
  static bool isArduPilotLoiterTimeDirectionFlagOnly(MissionItem item) =>
      _isArduPilotLoiterTimeDirectionOnly(item);

  /// [MAV_CMD_NAV_LOITER_TURNS] 回读时 param3 仅为顺逆标志的情形。
  static bool isArduPilotLoiterTurnsDirectionFlagOnly(MissionItem item) =>
      _isArduPilotLoiterTurnsDirectionOnly(item);

  /// 任一类「param3 仅为方向、米数需看机载参数」的 ArduPilot 回读。
  static bool isArduPilotLoiterMissionDirectionFlagOnly(MissionItem item) =>
      _isArduPilotLoiterTimeDirectionOnly(item) ||
      _isArduPilotLoiterTurnsDirectionOnly(item);

  static bool isLoiterCommand(int command) =>
      command == 17 || command == 18 || command == 19 || command == 31;

  /// 与 MAVLink 一致：顺/逆看 **param3** 符号；兼容旧 param1(17) / param2(18/19)。
  static bool loiterClockwise(MissionItem item) {
    switch (item.command) {
      case 17:
        if (item.param3.abs() > 1e-6) return item.param3 >= 0;
        return item.param1 >= 0;
      case 18:
      case 19:
        if (_isArduPilotLoiterTimeDirectionOnly(item) ||
            _isArduPilotLoiterTurnsDirectionOnly(item)) {
          return item.param3 > 0;
        }
        if (item.param3.abs() > 1.0 + 1e-6) return item.param3 >= 0;
        return item.param2 >= 0;
      case 31:
        if (item.param2.abs() > 1.0 + 1e-6) return item.param2 >= 0;
        if (item.param3.abs() > 1.0 + 1e-6) return item.param3 >= 0;
        return true;
      default:
        return true;
    }
  }

  /// 圆上盘旋方向示意：一段弧 + 箭头（折线），坐标系与 [circleRing] 相同。
  ///
  /// [arcStartBearingDeg] 为从圆心指向弧起点的方位角（真北顺时针，度）。
  static List<List<LatLng>> loiterDirectionArrowPaths({
    required LatLng center,
    required double radiusM,
    required bool clockwise,
    double arcStartBearingDeg = 88,
    double arcSweepDeg = 42,
    int arcSegments = 14,
    double tipAheadM = 11,
    double wingM = 7.5,
  }) {
    if (radiusM < 2 || arcSegments < 4) return const [];
    final arc = <LatLng>[];
    for (var i = 0; i <= arcSegments; i++) {
      final t = i / arcSegments;
      final b = clockwise
          ? arcStartBearingDeg + arcSweepDeg * t
          : arcStartBearingDeg - arcSweepDeg * t;
      arc.add(_dist.offset(center, radiusM, b));
    }
    final endB = clockwise
        ? arcStartBearingDeg + arcSweepDeg
        : arcStartBearingDeg - arcSweepDeg;
    final tangentB = clockwise ? endB + 90 : endB - 90;
    final last = arc.last;
    final tip = _dist.offset(last, tipAheadM, tangentB);
    final w1 = _dist.offset(tip, wingM, tangentB + 158);
    final w2 = _dist.offset(tip, wingM, tangentB - 158);
    return [
      arc,
      [w1, tip, w2],
    ];
  }

  static List<LatLng> circleRing(
    LatLng center,
    double radiusM, {
    int segments = 72,
  }) {
    if (radiusM < 2 || segments < 12) return [center];
    final out = <LatLng>[];
    for (var i = 0; i <= segments; i++) {
      final bearing = i * 360.0 / segments;
      out.add(_dist.offset(center, radiusM, bearing));
    }
    return out;
  }

  static double _normDeltaDeg(double d) {
    while (d > 180) {
      d -= 360;
    }
    while (d < -180) {
      d += 360;
    }
    return d;
  }

  /// prev → 盘旋 → next；坐标均为同一显示坐标系。
  static List<LatLng> polylineThroughLoiter(
    LatLng? prev,
    LatLng center,
    LatLng? next,
    double radiusM,
  ) {
    if (radiusM < 2) {
      return [
        if (prev != null) prev,
        center,
        if (next != null) next,
      ];
    }

    double bearingIntoCircle() {
      if (prev != null && _dist.as(LengthUnit.Meter, center, prev) > 3) {
        return _dist.bearing(center, prev);
      }
      if (next != null && _dist.as(LengthUnit.Meter, center, next) > 3) {
        return _normDeltaDeg(_dist.bearing(center, next) + 180);
      }
      return 0;
    }

    final bIn = bearingIntoCircle();
    final entry = _dist.offset(center, radiusM, bIn);

    if (next == null) {
      return [
        if (prev != null) prev,
        entry,
        center,
      ];
    }

    final bOut = _dist.bearing(center, next);
    var delta = _normDeltaDeg(bOut - bIn);
    final bMid = _normDeltaDeg(bIn + delta / 2);
    final probe = _dist.offset(center, radiusM * 1.05, bMid);
    if (prev != null) {
      final cross = _crossTrackSign(prev, center, next, probe);
      if (cross < 0) {
        if (delta > 0) delta -= 360;
      } else if (cross > 0) {
        if (delta < 0) delta += 360;
      }
    }

    final arcDeg = delta.abs();
    final steps = math.max(
      6,
      math.min(48, (arcDeg * radiusM / 120).round()),
    );

    final out = <LatLng>[];
    if (prev != null) {
      out.add(prev);
    }
    out.add(entry);
    for (var s = 1; s < steps; s++) {
      final b = bIn + delta * (s / steps);
      out.add(_dist.offset(center, radiusM, b));
    }
    out.add(_dist.offset(center, radiusM, bOut));
    out.add(next);
    return out;
  }

  static double _crossTrackSign(
    LatLng prev,
    LatLng center,
    LatLng next,
    LatLng probe,
  ) {
    final ax = center.longitude - prev.longitude;
    final ay = center.latitude - prev.latitude;
    final bx = next.longitude - center.longitude;
    final by = next.latitude - center.latitude;
    final px = probe.longitude - center.longitude;
    final py = probe.latitude - center.latitude;
    final z1 = ax * by - ay * bx;
    final z2 = ax * py - ay * px;
    return z1 * z2;
  }
}
