import '../../services/fc_settings_param_manifest.dart';
import 'px4_safety_params.dart';

/// PX4 飞控设置各子页按需拉参（对齐 QGC PX4 AutoPilotPlugin 组件）。
abstract final class Px4ParamManifest {
  static bool supportsScreen(String screenId) {
    switch (screenId) {
      case FcSettingsScreenId.osd:
      case FcSettingsScreenId.droneId:
        return false;
      default:
        return true;
    }
  }

  static List<String> forScreen(String screenId, int mavType) {
    switch (screenId) {
      case FcSettingsScreenId.overview:
        return _overviewNames(mavType);
      case FcSettingsScreenId.calibration:
        return _calibrationNames;
      case FcSettingsScreenId.quickSettings:
        return _quickSettingsNames(mavType);
      case FcSettingsScreenId.gps:
        return _gpsNames;
      case FcSettingsScreenId.serialPort:
        return _serialPortNames;
      case FcSettingsScreenId.output:
        return _outputNames(mavType);
      case FcSettingsScreenId.mode:
        return _modeNames;
      case FcSettingsScreenId.failsafe:
        return _failsafeNames;
      case FcSettingsScreenId.armingCheck:
        return _armingNames;
      case FcSettingsScreenId.power:
        return _powerNames;
      case FcSettingsScreenId.pid:
        return _pidNames(mavType);
      case FcSettingsScreenId.osd:
        return const [];
      case FcSettingsScreenId.droneId:
        return const [];
      case FcSettingsScreenId.droneCan:
        return _droneCanNames;
      case FcSettingsScreenId.allParameters:
      case FcSettingsScreenId.hwid:
        return const [];
      default:
        return const [];
    }
  }

  static List<String> _overviewNames(int mavType) {
    return [
      'SYS_AUTOSTART',
      'SYS_AUTOCONFIG',
      'COM_FLTMODE1',
      'COM_FLTMODE2',
      'COM_FLTMODE3',
      'COM_FLTMODE4',
      'COM_FLTMODE5',
      'COM_FLTMODE6',
      'COM_ARM_WO_GPS',
      'COM_ARM_SWISBTN',
      'COM_ARM_AUTH_REQ',
      'CAL_MAG0_ID',
      'CAL_MAG1_ID',
      'CAL_GYRO0_ID',
      'CAL_ACC0_ID',
      'CAL_ACC1_ID',
      'CAL_ACC2_ID',
      'CAL_ACC_PRIME',
      'EKF2_MAG_TYPE',
      'SENS_BOARD_ROT',
      'BAT1_N_CELLS',
      'BAT1_V_DIV',
      'BAT1_A_PER_V',
      'BAT1_SOURCE',
      'COM_LOW_BAT_ACT',
      'COM_FAIL_ACT_T',
      'RTL_RETURN_ALT',
      'RTL_DESCEND_ALT',
      'NAV_RCL_ACT',
      ..._rcNames(),
    ];
  }

  static const List<String> _calibrationNames = [
    'CAL_MAG0_ID',
    'CAL_MAG1_ID',
    'CAL_MAG0_XOFF',
    'CAL_MAG0_YOFF',
    'CAL_MAG0_ZOFF',
    'CAL_GYRO0_ID',
    'CAL_ACC0_ID',
    'CAL_ACC1_ID',
    'CAL_ACC2_ID',
    'CAL_ACC_PRIME',
    'CAL_GYRO0_XOFF',
    'CAL_GYRO0_YOFF',
    'CAL_GYRO0_ZOFF',
    'CAL_ACC0_XOFF',
    'CAL_ACC0_YOFF',
    'CAL_ACC0_ZOFF',
    'SENS_BOARD_ROT',
    'SENS_DPRES_OFF',
  ];

  static List<String> _quickSettingsNames(int mavType) {
    return [
      'SYS_AUTOSTART',
      'SYS_AUTOCONFIG',
      'SYS_MC_EST_GROUP',
      'PWM_MAIN_MIN',
      'PWM_MAIN_MAX',
      'PWM_AUX_MIN',
      'PWM_AUX_MAX',
      'MC_AIRMODE',
      'MC_ROLL_P',
      'MC_PITCH_P',
      'MC_YAW_P',
      if (mavType == 1) ...[
        'FW_AIRSPD_MIN',
        'FW_AIRSPD_TRIM',
        'FW_AIRSPD_MAX',
        'FW_T_CLMB_MAX',
        'FW_T_SINK_MAX',
      ],
      ..._serialPortNames,
    ];
  }

  static const List<String> _gpsNames = [
    'EKF2_GPS_CHECK',
    'EKF2_GPS_P_GATE',
    'EKF2_GPS_V_GATE',
    'GPS_1_CONFIG',
    'GPS_1_GNSS',
    'GPS_1_PROTOCOL',
    'GPS_2_CONFIG',
    'SER_GPS1_BAUD',
    'SER_TEL1_BAUD',
  ];

  static List<String> get _serialPortNames => Px4SerialParams.all();

  static List<String> _outputNames(int mavType) {
    return [
      'PWM_MAIN_MIN',
      'PWM_MAIN_MAX',
      'PWM_MAIN_DIS',
      'PWM_AUX_MIN',
      'PWM_AUX_MAX',
      'COM_MOT_TEST_EN',
      'SYS_USE_IO',
      'UAVCAN_ENABLE',
      'DSHOT_CONFIG',
      if (mavType == 2) ...[
        'MC_ROLL_P',
        'MC_PITCH_P',
        'MC_YAW_P',
      ],
    ];
  }

  static const List<String> _modeNames = [
    'COM_FLTMODE1',
    'COM_FLTMODE2',
    'COM_FLTMODE3',
    'COM_FLTMODE4',
    'COM_FLTMODE5',
    'COM_FLTMODE6',
    'RC_MAP_FLTMODE',
    'RC_MAP_ROLL',
    'RC_MAP_PITCH',
    'RC_MAP_THROTTLE',
    'RC_MAP_YAW',
    'RC_MAP_AUX1',
    'RC_MAP_AUX2',
  ];

  static List<String> get _failsafeNames => Px4SafetyParams.all();

  static List<String> get _armingNames => [
    'COM_ARM_WO_GPS',
    'COM_ARM_SWISBTN',
    'COM_ARM_AUTH_REQ',
    'COM_ARM_MAG_ANG',
    'COM_ARM_MAG_STR',
    'COM_ARM_CHK_ESCS',
    ...Px4CircuitBreakerCatalog.defaults.map((e) => e.paramName),
  ];

  static const List<String> _powerNames = [
    'BAT1_N_CELLS',
    'BAT1_V_DIV',
    'BAT1_A_PER_V',
    'BAT1_SOURCE',
    'BAT1_V_EMPTY',
    'BAT1_V_CHARGED',
    'BAT1_R_INTERNAL',
    'BAT2_N_CELLS',
    'BAT2_V_DIV',
    'BAT2_A_PER_V',
    'BAT2_SOURCE',
  ];

  static List<String> _pidNames(int mavType) {
    if (mavType == 1) {
      return const [
        'FW_RR_P',
        'FW_RR_I',
        'FW_RR_D',
        'FW_RR_FF',
        'FW_PR_P',
        'FW_PR_I',
        'FW_PR_D',
        'FW_YR_P',
        'FW_YR_I',
        'FW_YR_D',
        'FW_PR_FF',
        'FW_R_TC',
        'FW_P_TC',
      ];
    }
    return const [
      'MC_ROLL_P',
      'MC_ROLL_I',
      'MC_ROLL_D',
      'MC_PITCH_P',
      'MC_PITCH_I',
      'MC_PITCH_D',
      'MC_YAW_P',
      'MC_YAW_I',
      'MC_YAW_D',
      'MC_ROLLRATE_P',
      'MC_ROLLRATE_I',
      'MC_ROLLRATE_D',
      'MC_ROLLRATE_K',
      'MC_PITCHRATE_P',
      'MC_PITCHRATE_I',
      'MC_PITCHRATE_D',
      'MC_PITCHRATE_K',
      'MC_YAWRATE_P',
      'MC_YAWRATE_I',
      'MC_YAWRATE_D',
      'MC_YAWRATE_K',
      'MC_AIRMODE',
      'MPC_XY_P',
      'MPC_XY_VEL_P',
      'MPC_Z_P',
      'MPC_Z_VEL_P',
      'MPC_XY_VEL_ALL',
      'MPC_Z_VEL_ALL',
      'SYS_VEHICLE_RESP',
    ];
  }

  static const List<String> _droneCanNames = [
    'UAVCAN_ENABLE',
    'UAVCAN_ESC_IDLT',
    'UAVCAN_FD_MODE',
    'CANNODE_TERM',
  ];

  static List<String> _rcNames() {
    final names = <String>[];
    for (int ch = 1; ch <= 8; ch++) {
      names.addAll([
        'RC${ch}_MIN',
        'RC${ch}_MAX',
        'RC${ch}_TRIM',
        'RC${ch}_DZ',
        'RC${ch}_REV',
      ]);
    }
    return names;
  }
}
