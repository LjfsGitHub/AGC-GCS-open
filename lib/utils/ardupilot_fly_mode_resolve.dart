import '../protocol/mavlink_data_decoder.dart';

/// 从 HEARTBEAT 字段解析 ArduPilot 飞行模式（与 [MAVLinkDataDecoder._processFlyMode] 对齐）。
FlyMode? resolveArduPilotFlyMode({
  required int type,
  required int autopilot,
  required int baseMode,
  required int customMode,
  int systemStatus = 4,
}) {
  const int mavAutopilotArdupilot = 3;
  const int mavStateCritical = 5;
  const int mavTypeFixedWing = 1;
  const int mavTypeQuad = 2;
  const int mavTypeCoaxial = 3;
  const int mavTypeHelicopter = 4;
  const int mavTypeRover = 5;
  const int mavTypeGroundRover = 10;
  const int mavTypeSurfaceBoat = 11;

  if (autopilot != mavAutopilotArdupilot) {
    return null;
  }

  final isFailsafe = systemStatus == mavStateCritical;
  final hasCustomMode = (baseMode & 0x01) != 0;
  if (!hasCustomMode && customMode == 0) {
    return null;
  }

  final modeValue = customMode & 0xFFFF;
  final usesPlaneModes = type == mavTypeFixedWing ||
      type == 21 ||
      type == 22 ||
      type == 23;

  if (usesPlaneModes) {
    switch (modeValue) {
      case MAVLinkDataDecoder.PLANE_MODE_MANUAL:
        return FlyMode.MANUAL;
      case MAVLinkDataDecoder.PLANE_MODE_CIRCLE:
        return FlyMode.CIRCLE;
      case MAVLinkDataDecoder.PLANE_MODE_STABILIZE:
        return FlyMode.STABILIZE;
      case MAVLinkDataDecoder.PLANE_MODE_TRAINING:
        return FlyMode.TRAINING;
      case MAVLinkDataDecoder.PLANE_MODE_ACRO:
        return FlyMode.ACRO;
      case MAVLinkDataDecoder.PLANE_MODE_FLY_BY_WIRE_A:
        return FlyMode.FBWA;
      case MAVLinkDataDecoder.PLANE_MODE_FLY_BY_WIRE_B:
        return FlyMode.FBWB;
      case MAVLinkDataDecoder.PLANE_MODE_LOITER:
        return FlyMode.LOITER;
      case MAVLinkDataDecoder.PLANE_MODE_RTL:
        return FlyMode.RTH;
      case MAVLinkDataDecoder.PLANE_MODE_AUTO:
        return isFailsafe ? null : FlyMode.MISSION;
      case MAVLinkDataDecoder.PLANE_MODE_CRUISE:
        return FlyMode.CRUISE;
      case MAVLinkDataDecoder.PLANE_MODE_TAKEOFF:
        return FlyMode.TAKEOFF;
      case MAVLinkDataDecoder.PLANE_MODE_AVOID_ADSB:
        return isFailsafe ? null : FlyMode.AUTONOMOUS;
      case MAVLinkDataDecoder.PLANE_MODE_GUIDED:
        return FlyMode.GUIDED;
      case MAVLinkDataDecoder.PLANE_MODE_INITIALIZING:
        return FlyMode.INITIALIZING;
      case MAVLinkDataDecoder.PLANE_MODE_QSTABILIZE:
        return FlyMode.QSTABILIZE;
      case MAVLinkDataDecoder.PLANE_MODE_QHOVER:
        return FlyMode.QHOVER;
      case MAVLinkDataDecoder.PLANE_MODE_QLOITER:
        return FlyMode.QLOITER;
      case MAVLinkDataDecoder.PLANE_MODE_QLAND:
        return FlyMode.QLAND;
      case MAVLinkDataDecoder.PLANE_MODE_QRTL:
        return FlyMode.QRTL;
      case MAVLinkDataDecoder.PLANE_MODE_QAUTOTUNE:
        return FlyMode.QAUTOTUNE;
      case MAVLinkDataDecoder.PLANE_MODE_AUTOTUNE:
        return FlyMode.AUTOTUNE;
      case MAVLinkDataDecoder.PLANE_MODE_QACRO:
        return FlyMode.QACRO;
      case MAVLinkDataDecoder.PLANE_MODE_THERMAL:
        return FlyMode.THERMAL;
      case MAVLinkDataDecoder.PLANE_MODE_LOITER_ALT_QLAND:
        return FlyMode.loiterAltQland;
      case MAVLinkDataDecoder.PLANE_MODE_AUTOLAND:
        return FlyMode.autoland;
      default:
        return null;
    }
  }

  if (type == mavTypeQuad ||
      type == 13 ||
      type == 14 ||
      type == 15 ||
      type == 29 ||
      type == 35 ||
      type == 43 ||
      (type == 0 && autopilot == mavAutopilotArdupilot)) {
    switch (modeValue) {
      case MAVLinkDataDecoder.COPTER_MODE_ACRO:
        return FlyMode.ACRO;
      case MAVLinkDataDecoder.COPTER_MODE_STABILIZE:
        return FlyMode.STABILIZE;
      case MAVLinkDataDecoder.COPTER_MODE_ALT_HOLD:
        return FlyMode.ALTHOLD;
      case MAVLinkDataDecoder.COPTER_MODE_POSHOLD:
        return FlyMode.HOLD;
      case MAVLinkDataDecoder.COPTER_MODE_RTL:
        return FlyMode.RTH;
      case MAVLinkDataDecoder.COPTER_MODE_AUTO:
        return isFailsafe ? null : FlyMode.MISSION;
      case MAVLinkDataDecoder.COPTER_MODE_THROW:
        return FlyMode.TAKEOFF;
      case MAVLinkDataDecoder.COPTER_MODE_GUIDED:
        return FlyMode.GUIDED;
      case MAVLinkDataDecoder.COPTER_MODE_LOITER:
        return FlyMode.LOITER;
      case MAVLinkDataDecoder.COPTER_MODE_CIRCLE:
        return FlyMode.CIRCLE;
      case MAVLinkDataDecoder.COPTER_MODE_LAND:
        return FlyMode.LAND;
      case MAVLinkDataDecoder.COPTER_MODE_AUTOTUNE:
        return FlyMode.AUTOTUNE;
      case MAVLinkDataDecoder.COPTER_MODE_SMART_RTL:
        return FlyMode.RTH;
      default:
        return null;
    }
  }

  if (type == mavTypeRover ||
      type == mavTypeGroundRover ||
      type == mavTypeSurfaceBoat) {
    switch (modeValue) {
      case 0:
        return FlyMode.MANUAL;
      case 1:
        return FlyMode.ACRO;
      case 3:
        return FlyMode.HOLD;
      case 10:
        return isFailsafe ? null : FlyMode.MISSION;
      case 11:
        return FlyMode.RTH;
      case 12:
        return FlyMode.RTH;
      case 15:
        return FlyMode.GUIDED;
      default:
        return null;
    }
  }

  if (type == mavTypeCoaxial || type == mavTypeHelicopter) {
    switch (modeValue) {
      case 0:
        return FlyMode.STABILIZE;
      case 4:
        return FlyMode.GUIDED;
      case 5:
        return FlyMode.LOITER;
      case 6:
        return FlyMode.RTH;
      default:
        return null;
    }
  }

  return null;
}
