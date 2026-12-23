import 'package:flutter/foundation.dart';
import '../protocol/mavlink_command_builder.dart';
import '../utils/app_text.dart';

/// 车辆类型检测工具类
///
/// 用于统一检测ArduPilot固件的车辆类型
/// 支持Plane（固定翼）、Copter（多旋翼）、Rover（地面车辆）、Boat（水面船只）、Helicopter（直升机）、VTOL（垂直起降）

/// 车辆类型枚举
enum VehicleType {
  plane, // 固定翼
  copter, // 多旋翼
  rover, // 地面车辆（ROVER）
  boat, // 水面船只
  helicopter, // 直升机
  vtol, // 垂直起降（VTOL）
  unknown, // 未知类型
}

/// 车辆类型检测工具类
class VehicleTypeDetector {
  static const bool _enableVehicleTypeLogs = false;
  static final Map<String, DateTime> _lastLogAtByKey = {};
  static const Duration _logThrottleWindow = Duration(seconds: 8);

  static void _debugLog(String key, String message) {
    if (!kDebugMode || !_enableVehicleTypeLogs) return;
    final now = DateTime.now();
    final last = _lastLogAtByKey[key];
    if (last != null && now.difference(last) < _logThrottleWindow) {
      return;
    }
    _lastLogAtByKey[key] = now;
    debugPrint(message);
  }

  static bool _hasHelicopterHints(Map<String, dynamic> parameters) {
    for (final key in parameters.keys) {
      final k = key.toString().toUpperCase();
      if (k.startsWith('H_') || k.startsWith('HELI_') || k.contains('SWASH')) {
        return true;
      }
    }
    return false;
  }

  /// 检测车辆类型
  ///
  /// [parameters] 飞控参数列表
  /// [mavType] MAV_TYPE值（从HEARTBEAT消息获取）
  /// [firmwareVersion] 固件版本号等（如 V4.6.3），单独使用**无法**识别 ArduRover（名称在 [firmwareName]）
  /// [firmwareName] 固件名（如 ArduRover、ArduPlane）；与 [firmwareVersion] 会拼接后再做关键字匹配
  ///
  /// 返回：VehicleType枚举值
  ///
  /// 检测逻辑（优先级从高到低）：
  /// 1. **固件标识串**（最可靠）：`firmwareName`+`firmwareVersion` 拼接后匹配 ArduRover / ArduPlane 等
  /// 2. **HEARTBEAT mavType**：飞控上报机型，**优先于 FRAME_CLASS**
  ///    （避免「通用机架」下拉里无人车=4 与 Copter 语义下 FRAME_CLASS=4=直升机 冲突）
  /// 3. **FRAME_CLASS 回退**：仅当 mavType 未就绪时使用；语义存在固件差异
  ///    （4 在 ArduCopter 下可能是 OctaQuad，同时也可能被旧逻辑当作直升机）
  static int? _readFrameClass(Map<String, dynamic> parameters) {
    try {
      final frameClassKey = parameters.keys.firstWhere(
        (key) => key.toString().toUpperCase() == 'FRAME_CLASS',
        orElse: () => 'FRAME_CLASS',
      );
      final value = parameters[frameClassKey];
      if (value == null) return null;
      return value is int ? value : (value as num).toInt();
    } catch (_) {
      return null;
    }
  }

  static int? _readIntParam(Map<String, dynamic> parameters, String name) {
    try {
      final key = parameters.keys.firstWhere(
        (key) => key.toString().toUpperCase() == name,
        orElse: () => name,
      );
      final value = parameters[key];
      if (value == null) return null;
      if (value is int) return value;
      if (value is num) return value.toInt();
      return int.tryParse(value.toString());
    } catch (_) {
      return null;
    }
  }

  static bool _hasQuadPlaneHints(Map<String, dynamic> parameters) {
    final qEnable = _readIntParam(parameters, 'Q_ENABLE');
    if (qEnable != null) return qEnable == 1;

    for (final key in parameters.keys) {
      final k = key.toString().toUpperCase();
      if (k == 'Q_FRAME_CLASS' ||
          k == 'Q_FRAME_TYPE' ||
          k == 'Q_TILT_ENABLE' ||
          k == 'Q_TILT_TYPE' ||
          k == 'Q_TILT_MASK' ||
          k.startsWith('Q_M_') ||
          k.startsWith('Q_A_') ||
          k.startsWith('Q_P_') ||
          k.startsWith('Q_R_')) {
        return true;
      }
    }
    return false;
  }

  static VehicleType detectVehicleType(
    Map<String, dynamic> parameters,
    int mavType, {
    String? firmwareVersion,
    String? firmwareName,
    int? autopilotType,
  }) {
    if (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      // PX4 优先用 mavType 判断，避免 firmwareName 误匹配 AP 字符串
      switch (mavType) {
        case 1:
          return VehicleType.plane;
        case 2:
          return VehicleType.copter;
        case 3:
          return VehicleType.helicopter;
        case 10:
          return VehicleType.vtol;
        case 11:
          return VehicleType.vtol;
        case 13:
          return VehicleType.rover; // or boat
        default:
          return VehicleType.unknown;
      }
    }

    final frameClass = _readFrameClass(parameters);

    final fwHint = [
      if (firmwareName != null && firmwareName.trim().isNotEmpty)
        firmwareName.trim(),
      if (firmwareVersion != null && firmwareVersion.trim().isNotEmpty)
        firmwareVersion.trim(),
    ].join(' ');

    // 1) 固件标识串（须含 ArduRover 等名称；TelemetryData 中名称与版本分字段存储）
    if (fwHint.isNotEmpty) {
      final versionLower = fwHint.toLowerCase();
      if (versionLower.contains('ardurover')) {
        if (frameClass == 2) {
          _debugLog('fw_rover_boat',
              '[VehicleTypeDetector] ArduRover+FRAME_CLASS=2 → Boat (hint=$fwHint)');
          return VehicleType.boat;
        }
        _debugLog(
            'fw_rover', '[VehicleTypeDetector] 从固件标识检测到: Rover (hint=$fwHint)');
        return VehicleType.rover;
      }
      if (versionLower.contains('arduplane')) {
        if (_hasQuadPlaneHints(parameters)) {
          _debugLog(
              'fw_quadplane',
              '[VehicleTypeDetector] ArduPlane with Q parameters: VTOL/QuadPlane '
                  '(hint=$fwHint)');
          return VehicleType.vtol;
        }
        _debugLog(
            'fw_plane', '[VehicleTypeDetector] 从固件标识检测到: Plane (hint=$fwHint)');
        return VehicleType.plane;
      }
      // ArduCopter 固件可能是多旋翼或直升机，需要进一步判断
      if (versionLower.contains('arducopter') ||
          versionLower.contains('ardublimp') ||
          versionLower.contains('blimp')) {
        // 检查 mavType 来区分多旋翼和直升机（优先级更高）
        // mavType=3(同轴)在 ArduCopter 下可能对应同轴多旋翼，不直接归入直升机。
        if (mavType == 4 || (mavType == 3 && _hasHelicopterHints(parameters))) {
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] ArduCopter + mavType=$mavType → Helicopter (hint=$fwHint)');
          }
          return VehicleType.helicopter;
        }
        // 某些版本下 FRAME_CLASS=4 可能是 OctaQuad，不能直接判定直升机。
        // 仅在出现明显直升机参数特征时，才回退为直升机。
        if (_hasHelicopterHints(parameters)) {
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] ArduCopter + HelicopterHints → Helicopter (hint=$fwHint)');
          }
          return VehicleType.helicopter;
        }
        // 默认为多旋翼
        _debugLog('fw_copter',
            '[VehicleTypeDetector] 从固件标识检测到: Copter (hint=$fwHint, mavType=$mavType, frameClass=$frameClass)');
        return VehicleType.copter;
      }
      if (versionLower.contains('ardusub')) {
        if (kDebugMode && _enableVehicleTypeLogs) {
          debugPrint('[VehicleTypeDetector] 从固件标识检测到: Boat/Sub (hint=$fwHint)');
        }
        return VehicleType.boat;
      }
      if (versionLower.contains('antennatracker')) {
        if (kDebugMode && _enableVehicleTypeLogs) {
          debugPrint(
              '[VehicleTypeDetector] 从固件标识检测到: Plane(Tracker) (hint=$fwHint)');
        }
        return VehicleType.plane;
      }
    }

    // 2) mavType（优先于 FRAME_CLASS）
    if (mavType != 0) {
      switch (mavType) {
        case 1:
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] 从mavType检测到: Plane (mavType=$mavType)');
          }
          return VehicleType.plane;
        case 2: // QUADROTOR
        case 13: // HEXAROTOR
        case 14: // OCTOROTOR
        case 15: // TRICOPTER
        case 29: // DODECAROTOR
        case 35: // DECAROTOR
        case 43: // GENERIC_MULTIROTOR
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] 从mavType检测到: Copter (mavType=$mavType)');
          }
          return VehicleType.copter;
        case 3:
          if (_hasHelicopterHints(parameters)) {
            if (kDebugMode && _enableVehicleTypeLogs) {
              debugPrint(
                  '[VehicleTypeDetector] 从mavType检测到: Helicopter (mavType=$mavType, with hints)');
            }
            return VehicleType.helicopter;
          }
          if (frameClass != null && {1, 2, 3, 4, 5, 7}.contains(frameClass)) {
            if (kDebugMode && _enableVehicleTypeLogs) {
              debugPrint(
                  '[VehicleTypeDetector] 从mavType检测到: Copter (mavType=$mavType, frameClass=$frameClass)');
            }
            return VehicleType.copter;
          }
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] 从mavType检测到: Helicopter (mavType=$mavType, fallback)');
          }
          return VehicleType.helicopter;
        case 4:
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] 从mavType检测到: Helicopter (mavType=$mavType)');
          }
          return VehicleType.helicopter;
        case 19: // VTOL_TAILSITTER_DUOROTOR
        case 20: // VTOL_TAILSITTER_QUADROTOR
        case 21: // VTOL_TILTROTOR
        case 22: // VTOL_FIXEDROTOR
        case 23: // VTOL_TAILSITTER
        case 24: // VTOL_TILTWING
        case 25: // VTOL_RESERVED5
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] 从mavType检测到: VTOL (mavType=$mavType)');
          }
          return VehicleType.vtol;
        case 11:
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] 从mavType检测到: Boat (mavType=$mavType)');
          }
          return VehicleType.boat;
        case 5:
        case 10:
          if (frameClass == 2) {
            if (kDebugMode && _enableVehicleTypeLogs) {
              debugPrint(
                  '[VehicleTypeDetector] mavType=$mavType + FRAME_CLASS=2 → Boat');
            }
            return VehicleType.boat;
          }
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] 从mavType检测到: Rover (mavType=$mavType)');
          }
          return VehicleType.rover;
      }
    }

    // 3) FRAME_CLASS 回退（ArduCopter/Plane 语义）
    if (frameClass != null && frameClass >= 1 && frameClass <= 20) {
      switch (frameClass) {
        case 1:
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] 从FRAME_CLASS回退: Copter (frameClass=$frameClass)');
          }
          return VehicleType.copter;
        case 2:
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] 从FRAME_CLASS回退: Plane (frameClass=$frameClass)');
          }
          return VehicleType.plane;
        case 3:
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] 从FRAME_CLASS回退: VTOL (frameClass=$frameClass)');
          }
          return VehicleType.vtol;
        case 4:
          if (_hasHelicopterHints(parameters)) {
            if (kDebugMode && _enableVehicleTypeLogs) {
              debugPrint(
                  '[VehicleTypeDetector] 从FRAME_CLASS回退: Helicopter (frameClass=$frameClass, with hints)');
            }
            return VehicleType.helicopter;
          }
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] 从FRAME_CLASS回退: Copter (frameClass=$frameClass, no helicopter hints)');
          }
          return VehicleType.copter;
        case 6:
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] 从FRAME_CLASS回退: Boat (frameClass=$frameClass)');
          }
          return VehicleType.boat;
        case 8:
          if (kDebugMode && _enableVehicleTypeLogs) {
            debugPrint(
                '[VehicleTypeDetector] 从FRAME_CLASS回退: Rover (frameClass=$frameClass)');
          }
          return VehicleType.rover;
      }
    }

    _debugLog('unknown_vehicle_type',
        '[VehicleTypeDetector] 无法确定车辆类型 (frameClass=$frameClass, mavType=$mavType, fwHint=$fwHint)');
    return VehicleType.unknown;
  }

  /// 是否为固定翼
  static bool isFixedWing(
    Map<String, dynamic> parameters,
    int mavType,
  ) {
    return detectVehicleType(parameters, mavType) == VehicleType.plane;
  }

  /// 是否为多旋翼
  static bool isMultirotor(
    Map<String, dynamic> parameters,
    int mavType,
  ) {
    return detectVehicleType(parameters, mavType) == VehicleType.copter;
  }

  /// 是否为ROVER（地面车辆）
  static bool isRover(
    Map<String, dynamic> parameters,
    int mavType,
  ) {
    return detectVehicleType(parameters, mavType) == VehicleType.rover;
  }

  /// 是否为Boat（水面船只）
  static bool isBoat(
    Map<String, dynamic> parameters,
    int mavType,
  ) {
    return detectVehicleType(parameters, mavType) == VehicleType.boat;
  }

  /// 是否为直升机
  static bool isHelicopter(
    Map<String, dynamic> parameters,
    int mavType,
  ) {
    return detectVehicleType(parameters, mavType) == VehicleType.helicopter;
  }

  /// 是否为垂直起降（VTOL）
  static bool isVTOL(
    Map<String, dynamic> parameters,
    int mavType,
  ) {
    return detectVehicleType(parameters, mavType) == VehicleType.vtol;
  }

  /// 是否为地面车辆（ROVER或Boat）
  static bool isGroundVehicle(
    Map<String, dynamic> parameters,
    int mavType,
  ) {
    final type = detectVehicleType(parameters, mavType);
    return type == VehicleType.rover || type == VehicleType.boat;
  }

  /// 获取车辆类型的中文名称
  static String getVehicleTypeName(VehicleType type) {
    switch (type) {
      case VehicleType.plane:
        return AppText.ui('固定翼');
      case VehicleType.copter:
        return AppText.ui('多旋翼');
      case VehicleType.rover:
        return AppText.ui('地面车辆');
      case VehicleType.boat:
        return AppText.ui('水面船只');
      case VehicleType.helicopter:
        return AppText.ui('直升机');
      case VehicleType.vtol:
        return AppText.ui('垂直起降');
      case VehicleType.unknown:
        return AppText.ui('未知类型');
    }
  }

  /// 获取车辆类型的英文名称
  static String getVehicleTypeNameEn(VehicleType type) {
    switch (type) {
      case VehicleType.plane:
        return 'Plane';
      case VehicleType.copter:
        return 'Copter';
      case VehicleType.rover:
        return 'Rover';
      case VehicleType.boat:
        return 'Boat';
      case VehicleType.helicopter:
        return 'Helicopter';
      case VehicleType.vtol:
        return 'VTOL';
      case VehicleType.unknown:
        return 'Unknown';
    }
  }
}
