import '../utils/mission_sim_vehicle_model.dart';
import 'sitl_frame_params.dart';
import 'sitl_vehicle_profile.dart';

/// SITL 连接后通过 MAVLink 写入的「可飞」参数（弥补 --defaults 未生效的情况）。
class SitlFlyReadyParams {
  const SitlFlyReadyParams._();

  /// 标准 `-M quadplane` 机架；其它垂起变体（firefly/tilttri 等）勿强写 Q_ENABLE/ARSPD。
  static bool isStandardQuadplaneFrame(String frame) => frame == 'quadplane';

  /// 所有机型通用：跳过 PreArm、标记 IMU 已校准、RC 已校准。
  static const Map<String, double> common = {
    'ARMING_CHECK': 0,
    'ARMING_SKIPCHK': -1,
    'BRD_SAFETYENABLE': 0,
    'TERRAIN_ENABLE': 0,
    'RTL_AUTOLAND': 3,
    'INS_GYR_CAL': 0,
    'INS_ACCOFFS_X': 0.001,
    'INS_ACCOFFS_Y': 0.001,
    'INS_ACCOFFS_Z': 0.001,
    'INS_ACCSCAL_X': 1.001,
    'INS_ACCSCAL_Y': 1.001,
    'INS_ACCSCAL_Z': 1.001,
    'INS_ACC2OFFS_X': 0.001,
    'INS_ACC2OFFS_Y': 0.001,
    'INS_ACC2OFFS_Z': 0.001,
    'INS_ACC2SCAL_X': 1.001,
    'INS_ACC2SCAL_Y': 1.001,
    'INS_ACC2SCAL_Z': 1.001,
    'INS_ACC3OFFS_X': 0.001,
    'INS_ACC3OFFS_Y': 0.001,
    'INS_ACC3OFFS_Z': 0.001,
    'INS_ACC3SCAL_X': 1.001,
    'INS_ACC3SCAL_Y': 1.001,
    'INS_ACC3SCAL_Z': 1.001,
    'COMPASS_OFS_X': -0.454,
    'COMPASS_OFS_Y': -0.586,
    'COMPASS_OFS_Z': 6.816,
    'RC1_MIN': 1087,
    'RC1_MAX': 1886,
    'RC1_TRIM': 1500,
    'RC2_MIN': 1000,
    'RC2_MAX': 2000,
    'RC2_TRIM': 1500,
    'RC3_MIN': 1000,
    'RC3_MAX': 2000,
    'RC3_TRIM': 1500,
    'RC4_MIN': 1000,
    'RC4_MAX': 2000,
    'RC4_TRIM': 1500,
    'RC5_MIN': 1000,
    'RC5_MAX': 2000,
    'RC5_TRIM': 1500,
    'RC6_MIN': 1000,
    'RC6_MAX': 2000,
    'RC6_TRIM': 1500,
    'RC7_MIN': 1000,
    'RC7_MAX': 2000,
    'RC7_TRIM': 1500,
    'RC8_MIN': 1000,
    'RC8_MAX': 2000,
    'RC8_TRIM': 1500,
    'RC_OPTIONS': 0,
    'RC_OVERRIDE_TIME': 3,
    'BATT_MONITOR': 4,
    'SIM_BATT_VOLTAGE': 12.6,
    'FS_THR_ENABLE': 0,
    'THR_FAILSAFE': 0,
    'FS_GCS_ENABL': 0,
    'SIM_WIND_SPD': 0,
    'SIM_WIND_TURB': 0,
  };

  /// 垂起 SITL：勿覆盖 Q_FRAME_*（由 -M 机架与 .parm 决定，强写会导致电机映射错乱翻滚）。
  static const Map<String, double> vtol = {
    'Q_ENABLE': 1,
    'Q_TRIM_PITCH': 0,
    'Q_TRIM_ROLL': 0,
    'ARSPD_USE': 0,
    'Q_TKOFF_ALT': 20,
    'TKOFF_ALT': 20,
    'Q_TKOFF_RPM_MIN': 0,
    'Q_TKOFF_ARSP_LIM': 0,
    'SIM_WIND_SPD': 0,
  };

  static const Map<String, double> vtolExoticSafe = {
    'Q_TRIM_PITCH': 0,
    'Q_TRIM_ROLL': 0,
    'SIM_WIND_SPD': 0,
  };

  static const Map<String, double> fixedWing = {
    'AIRSPEED_MIN': 10,
    'ARSPD_USE': 1,
  };

  /// 传统直升机 SITL（与 ArduPilot copter-heli.parm 对齐）。
  /// RC8 默认联锁：PWM < 1200 才能解锁；勿将 H_COL_MIN 写成多旋翼油门 1000。
  static const Map<String, double> helicopter = {
    'H_COL_MAX': 1740,
    'H_COL_MIN': 1460,
    'H_COL_ANG_MAX': 12,
    'H_COL_ANG_MIN': -2,
    'H_RSC_MODE': 2,
    'H_RSC_SETPOINT': 66,
    'RC8_TRIM': 1000,
  };

  /// 连接后优先写入的参数（避免用户过早解锁时 PreArm 仍失败）。
  static const List<String> connectPriorityKeys = [
    'ARMING_SKIPCHK',
    'ARMING_CHECK',
    'FRAME_CLASS',
    'FRAME_TYPE',
    'BRD_SAFETYENABLE',
    'FS_THR_ENABLE',
    'THR_FAILSAFE',
  ];

  static Map<String, double> forVehicleProfile(
    SitlVehicleProfile profile, {
    String? sitlRoot,
  }) {
    final out = Map<String, double>.from(common);
    switch (profile.simVehicleKind) {
      case MissionSimVehicleKind.vtolFixedWing:
        if (isStandardQuadplaneFrame(profile.frame)) {
          out.addAll(vtol);
        } else {
          out.addAll(vtolExoticSafe);
        }
      case MissionSimVehicleKind.fixedWing:
        out.addAll(fixedWing);
      case MissionSimVehicleKind.helicopter:
        out.addAll(helicopter);
      case MissionSimVehicleKind.multirotor:
        out.addAll(
          SitlFrameParams.frameParamMapForProfile(
                profile,
                sitlRoot: sitlRoot,
              ) ??
              {},
        );
      default:
        break;
    }
    return out;
  }

  static Map<String, double> forVehicleKind(MissionSimVehicleKind kind) =>
      forVehicleProfile(
        SitlVehicleProfile.all.firstWhere(
          (p) => p.simVehicleKind == kind,
          orElse: () => SitlVehicleProfile.defaultProfile,
        ),
      );

  /// 按 [connectPriorityKeys] 优先，便于 SITL 连接后尽快可解锁。
  static List<MapEntry<String, double>> orderedEntries(
    Map<String, double> params,
  ) {
    final seen = <String>{};
    final ordered = <MapEntry<String, double>>[];
    for (final key in connectPriorityKeys) {
      final value = params[key];
      if (value != null) {
        ordered.add(MapEntry(key, value));
        seen.add(key);
      }
    }
    for (final entry in params.entries) {
      if (!seen.contains(entry.key)) {
        ordered.add(entry);
      }
    }
    return ordered;
  }

  /// SITL 连接后默认飞行模式（便于虚拟摇杆手控）。
  static int? defaultFlightMode(MissionSimVehicleKind kind) {
    switch (kind) {
      case MissionSimVehicleKind.vtolFixedWing:
        return 19; // QLOITER
      case MissionSimVehicleKind.multirotor:
        return 5; // LOITER
      case MissionSimVehicleKind.helicopter:
        return 5; // LOITER
      case MissionSimVehicleKind.fixedWing:
        return 5; // FBWA
      case MissionSimVehicleKind.rover:
      case MissionSimVehicleKind.boat:
        return 0; // MANUAL
      case MissionSimVehicleKind.sub:
        return 0; // MANUAL
      default:
        return null;
    }
  }
}
