import 'package:dart_mavlink/dialects/common.dart' as m;

import 'vehicle_type_detector.dart';

/// 航点命令/参数与机型相关的辅助逻辑。
abstract final class MavlinkMissionVehicleSupport {
  MavlinkMissionVehicleSupport._();

  static bool isMulticopterLike(VehicleType vt) =>
      vt == VehicleType.copter || vt == VehicleType.helicopter;

  static bool isFixedWingLike(VehicleType vt) => vt == VehicleType.plane;

  static bool isVtol(VehicleType vt) => vt == VehicleType.vtol;

  static bool isGround(VehicleType vt) =>
      vt == VehicleType.rover || vt == VehicleType.boat;

  /// 默认盘旋/接受半径（米）。
  static double defaultLoiterRadiusM(VehicleType vt) {
    if (isFixedWingLike(vt)) return 80;
    if (isGround(vt)) return 3;
    return 50;
  }

  static double defaultAcceptRadiusM(VehicleType vt) {
    if (isFixedWingLike(vt)) return 3;
    if (isGround(vt)) return 2;
    return 2;
  }

  /// 任务命令下拉是否应对当前机型显示。
  static bool supportsCommand(int command, VehicleType vehicleType) {
    if (vehicleType == VehicleType.unknown) return true;

    if (isGround(vehicleType)) {
      const hiddenForGround = {
        m.mavCmdNavTakeoff,
        m.mavCmdNavTakeoffLocal,
        m.mavCmdNavLoiterUnlim,
        m.mavCmdNavLoiterTurns,
        m.mavCmdNavLoiterTime,
        m.mavCmdNavLoiterToAlt,
        m.mavCmdNavSplineWaypoint,
        m.mavCmdDoOrbit,
        m.mavCmdNavPayloadPlace,
        83, // ALTITUDE_WAIT (AP plane)
        m.mavCmdNavContinueAndChangeAlt,
      };
      if (hiddenForGround.contains(command)) return false;
    }

    if (isFixedWingLike(vehicleType)) {
      const copterPrimary = {
        m.mavCmdNavSplineWaypoint,
        m.mavCmdDoOrbit,
        m.mavCmdNavPayloadPlace,
      };
      if (copterPrimary.contains(command)) return false;
    }

    if (isMulticopterLike(vehicleType)) {
      if (command == 83 || command == m.mavCmdNavContinueAndChangeAlt) {
        return false;
      }
    }

    return true;
  }
}
