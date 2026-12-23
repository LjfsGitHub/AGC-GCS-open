/// 飞控设置各子页按需拉参：稳定 screenId + 参数名清单（不依赖全量缓存前缀扫描）。
library;

import '../firmware/firmware_plugin_registry.dart';
import '../firmware/apm/ap_copter_47_parameter_profile.dart';
import '../firmware/apm/ap_plane_47_parameter_profile.dart';
import '../firmware/px4/px4_param_manifest.dart';
import '../protocol/mavlink_command_builder.dart';

/// 与 [FlightControlSettingsScreen] 分类一一对应的稳定 ID（不受本地化影响）。
abstract final class FcSettingsScreenId {
  static const overview = 'overview';
  static const calibration = 'calibration';
  static const quickSettings = 'quick_settings';
  static const gps = 'gps';
  static const serialPort = 'serial_port';
  static const output = 'output';
  static const mode = 'mode';
  static const failsafe = 'failsafe';
  static const armingCheck = 'arming_check';
  static const power = 'power';
  static const rtkNtrip = 'rtk_ntrip';
  static const pid = 'pid';
  static const osd = 'osd';
  static const droneId = 'drone_id';
  static const droneCan = 'drone_can';
  static const allParameters = 'all_parameters';
  static const hwid = 'hwid';

  /// MAV_TYPE: 1=固定翼, 2=多旋翼, 10=地面, 等
  static List<String> forScreen(String screenId, int mavType) {
    switch (screenId) {
      case overview:
        return _overviewNames(mavType);
      case calibration:
        return _calibrationNames;
      case quickSettings:
        return _quickSettingsNames(mavType);
      case gps:
        return _gpsNames;
      case serialPort:
        return _serialPortNames;
      case output:
        return _outputNames(mavType);
      case mode:
        return _modeNames(mavType);
      case failsafe:
        return _failsafeNames;
      case armingCheck:
        return _armingCheckNames;
      case power:
        return _powerNames;
      case rtkNtrip:
        return const [];
      case pid:
        return _pidNames(mavType);
      case osd:
        return _osdNames;
      case droneId:
        return _droneIdNames;
      case droneCan:
        return _droneCanNames;
      case allParameters:
      case hwid:
        return const [];
      default:
        return const [];
    }
  }

  static bool shouldAutoLoadOnVisit(String screenId) =>
      screenId != allParameters &&
      screenId != hwid &&
      screenId != rtkNtrip;

  // --- Overview ---
  static List<String> _overviewNames(int mavType) {
    final names = <String>[
      'FRAME_CLASS',
      'FRAME_TYPE',
      'ARMING_CHECK',
      'FLTMODE_CH',
      'MODE_CH',
      ..._flightModeSlotNames(mavType),
      'COMPASS_ENABLE',
      'COMPASS_DEC',
      'COMPASS_LEARN',
      'COMPASS_USE',
      'COMPASS_OFS_X',
      'COMPASS_OFS_Y',
      'COMPASS_OFS_Z',
      'INS_GYRO_FILTER',
      'INS_ACCEL_FILTER',
      'INS_ACC_BODYFIX',
      'BARO_ALT_OFFSET',
      'ARSPD_TYPE',
      'ARSPD_USE',
      'BATT_MONITOR',
      'BATT_CAPACITY',
      'BATT_VOLT_MULT',
      'BATT_AMP_PERVLT',
      'BATT2_MONITOR',
      'BATT2_CAPACITY',
      'FS_THR_ENABLE',
      'FS_GCS_ENABLE',
      'FS_GCS_ENABL',
      'FS_SHORT_ACTN',
      'FS_LONG_ACTN',
      'RTL_ALT',
      'RTL_ALTITUDE',
      'RTL_OPTIONS',
    ];
    for (int ch = 1; ch <= 8; ch++) {
      names.addAll([
        'RC${ch}_MIN',
        'RC${ch}_MAX',
        'RC${ch}_TRIM',
        'RC${ch}_REV',
        'RC${ch}_DZ',
      ]);
    }
    return names;
  }

  static List<String> _flightModeSlotNames(int mavType) {
    if (mavType == 10) {
      return List.generate(6, (i) => 'MODE${i + 1}');
    }
    return List.generate(6, (i) => 'FLTMODE${i + 1}');
  }

  // --- Calibration (enter page: compass/ins/accel related) ---
  // 罗盘校准页需要读取/刷新完整 3 槽数据（ID/启用/内外置/朝向/优先级/校准矩阵/缩放）。
  static const List<String> _calibrationNames = [
    'COMPASS_ENABLE',
    'COMPASS_DEV_ID',
    'COMPASS_DEV_ID2',
    'COMPASS_DEV_ID3',
    'COMPASS_DEV_ID4',
    'COMPASS_DEV_ID5',
    'COMPASS_DEV_ID6',
    'COMPASS_DEV_ID7',
    'COMPASS_DEV_ID8',
    'COMPASS_PRIO1_ID',
    'COMPASS_PRIO2_ID',
    'COMPASS_PRIO3_ID',
    'COMPASS_USE',
    'COMPASS_USE2',
    'COMPASS_USE3',
    'COMPASS_EXTERNAL',
    'COMPASS_EXTERN2',
    'COMPASS_EXTERN3',
    'COMPASS_ORIENT',
    'COMPASS_ORIENT2',
    'COMPASS_ORIENT3',
    'COMPASS_OFS_X',
    'COMPASS_OFS_Y',
    'COMPASS_OFS_Z',
    'COMPASS_OFS2_X',
    'COMPASS_OFS2_Y',
    'COMPASS_OFS2_Z',
    'COMPASS_OFS3_X',
    'COMPASS_OFS3_Y',
    'COMPASS_OFS3_Z',
    'COMPASS_DIA_X',
    'COMPASS_DIA_Y',
    'COMPASS_DIA_Z',
    'COMPASS_DIA2_X',
    'COMPASS_DIA2_Y',
    'COMPASS_DIA2_Z',
    'COMPASS_DIA3_X',
    'COMPASS_DIA3_Y',
    'COMPASS_DIA3_Z',
    'COMPASS_ODI_X',
    'COMPASS_ODI_Y',
    'COMPASS_ODI_Z',
    'COMPASS_ODI2_X',
    'COMPASS_ODI2_Y',
    'COMPASS_ODI2_Z',
    'COMPASS_ODI3_X',
    'COMPASS_ODI3_Y',
    'COMPASS_ODI3_Z',
    'COMPASS_SCALE',
    'COMPASS_SCALE2',
    'COMPASS_SCALE3',
    'COMPASS_DEC',
    'COMPASS_AUTODEC',
    'COMPASS_LEARN',
    'COMPASS_OFFS_X',
    'COMPASS_OFFS_Y',
    'COMPASS_OFFS_Z',
    'COMPASS_MOTCT',
    'COMPASS_MOT_X',
    'COMPASS_MOT_Y',
    'COMPASS_MOT_Z',
    'COMPASS_CAL_FIT',
    'INS_ACC_BODYFIX',
    'INS_GYRO_FILTER',
    'INS_ACCEL_FILTER',
    'AHRS_ORIENTATION',
    'AHRS_TRIM_X',
    'AHRS_TRIM_Y',
    'AHRS_TRIM_Z',
  ];

  // --- Quick settings (frame / video / receiver / copter / vtol / launch) ---
  static List<String> _quickSettingsNames(int mavType) {
    final names = <String>{
      'FRAME_CLASS',
      'FRAME_TYPE',
      'Q_ENABLE',
      'Q_FRAME_CLASS',
      'Q_FRAME_TYPE',
      'RC_PROTOCOLS',
      'RC_PROTOCOL',
      'OSD_TYPE',
      'OSD1_ENABLE',
      'OSD1_TXT_RES',
      'VTX_ENABLE',
      'VTX_BAND',
      'VTX_CHANNEL',
      'VTX_FREQ',
      'VTX_POWER',
      'VTX_MAX_POWER',
      'BRD_RTC_TYPES',
      ..._copterParamNames,
      ..._vtolParamNames,
      ..._launchParamNamesPlane,
      ..._launchParamNamesCopter,
    };
    for (int port = 1; port <= 8; port++) {
      names.addAll([
        'SERIAL${port}_BAUD',
        'SERIAL${port}_BAUDRTE',
        'SERIAL${port}_PROTOCOL',
        'SERIAL${port}_OPTIONS',
      ]);
    }
    if (mavType == 10) {
      names.addAll(_roverParamNames);
    }
    return names.toList()..sort();
  }

  static const List<String> _copterParamNames = [
    'MOT_PWM_MIN',
    'MOT_PWM_MAX',
    'MOT_THST_EXPO',
    'MOT_YAW_HEADROOM',
    'MOT_SPIN_ARM',
    'MOT_SPIN_MIN',
    'MOT_SPIN_MAX',
    'MOT_THST_HOVER',
    'PILOT_SPEED',
    'PILOT_SPEED_UP',
    'PILOT_SPEED_DN',
    'PILOT_ACCEL_Z',
    'ANGLE_MAX',
    'MC_ROLLRATE_MAX',
    'MC_PITCHRATE_MAX',
    'MC_YAWRATE_MAX',
    'MC_ACRO_R_RATE',
    'MC_ACRO_P_RATE',
    'MC_ACRO_Y_RATE',
    'WP_LOITER_RAD',
    'WPNAV_LOIT_SPEED',
    'LOIT_ACC_MAX',
    'LOIT_ANG_MAX',
    'LOIT_BRK_ACCEL',
    'LOIT_BRK_DELAY',
    'RTL_ALT',
    'RTL_SPEED',
    'WPNAV_SPEED',
    'WPNAV_SPEED_UP',
    'WPNAV_SPEED_DN',
    'WPNAV_RADIUS',
    'WPNAV_ACCEL',
    'WPNAV_JERK',
  ];

  static const List<String> _vtolParamNames = [
    'Q_TILT_ENABLE',
    'Q_TILT_MAX',
    'Q_TILT_RATE_UP',
    'Q_TILT_RATE_DN',
    'Q_TILT_YAW_ANGLE',
    'Q_TILT_FIX_ANGLE',
    'Q_TILT_FIX_GAIN',
    'Q_TILT_MASK',
    'Q_TILT_TYPE',
    'Q_TRANSITION_MS',
    'Q_BACKTRANS_MS',
    'Q_TRAN_PIT_MAX',
    'Q_TRANS_DECEL',
    'Q_VFWD_ALT',
    'Q_VFWD_GAIN',
    'Q_ASSIST_ANGLE',
    'Q_ASSIST_SPEED',
    'Q_ASSIST_ALT',
    'Q_ASSIST_DELAY',
    'Q_LAND_FINAL_ALT',
    'Q_LAND_SPEED',
    'Q_LAND_FINAL_SPD',
    'Q_LAND_ALTCHG',
    'Q_LAND_ICE_CUT',
    'Q_M_SPIN_ARM',
    'Q_M_SPIN_MIN',
    'Q_M_SPIN_MAX',
    'Q_M_THST_HOVER',
  ];

  static const List<String> _launchParamNamesPlane = [
    'LAUNCH_SPEED',
    'LAUNCH_ALT',
    'TKOFF_ALT',
    'TKOFF_DIST',
    'TKOFF_LVL_ALT',
    'TKOFF_LVL_PITCH',
    'TKOFF_THR_MAX',
    'TKOFF_THR_MINACC',
    'TKOFF_ROTATE_SPD',
    'TKOFF_THR_MINSPD',
    'RTL_ALTITUDE',
    'RTL_RADIUS',
    'RTL_AUTOLAND',
    'TECS_LAND_ARSPD',
    'TECS_LAND_THR',
    'LAND_PF_ARSPD',
    'WP_LOITER_RAD',
    'NAVL1_PERIOD',
    'PTCH_LIM_MAX_DEG',
    'PTCH_LIM_MIN_DEG',
    'ROLL_LIMIT_DEG',
    'STALL_PREVENTION',
    'AIRSPEED_STALL',
  ];

  static const List<String> _launchParamNamesCopter = [
    'TKOFF_ALT',
    'TKOFF_DIST',
    'TKOFF_LVL_ALT',
    'TKOFF_LVL_PITCH',
    'TKOFF_THR_MAX',
    'TKOFF_THR_MINACC',
    'RTL_ALT',
    'LAND_SPEED',
    'RTL_LOITER_RAD',
    'NAV_LOITER_RAD',
    'ANGLE_MAX',
    'WP_LOITER_RAD',
    'PTCH_LIM_MAX_DEG',
    'PTCH_LIM_MIN_DEG',
    'ROLL_LIMIT_DEG',
  ];

  static const List<String> _roverParamNames = [
    'WP_SPEED',
    'CRUISE_SPEED',
    'WP_RADIUS',
    'WP_OVERSHOOT',
    'NAVL1_PERIOD',
    'STEER2SRV_P',
    'STEER2SRV_I',
    'STEER2SRV_D',
    'ATC_STR_RAT_P',
    'ATC_SPEED_P',
    'ATC_SPEED_I',
    'ATC_SPEED_D',
    'FS_THR_VALUE',
    'MOT_PWM_TYPE',
  ];

  // --- GPS（快速设置内 Tab）---
  static List<String> get _gpsNames {
    final names = <String>[
      'GPS1_TYPE',
      'GPS_TYPE',
      'GPS_AUTO_CONFIG',
      'GPS1_CAN_OVRIDE',
      'GPS1_POS_X',
      'GPS1_POS_Y',
      'GPS1_POS_Z',
      'COMPASS_OPTIONS',
    ];
    for (int port = 1; port <= 8; port++) {
      names.addAll([
        'SERIAL${port}_BAUD',
        'SERIAL${port}_BAUDRTE',
        'SERIAL${port}_PROTOCOL',
        'SERIAL${port}_OPTIONS',
      ]);
    }
    for (int bus = 1; bus <= 2; bus++) {
      names.addAll([
        'CAN_P${bus}_DRIVER',
        'CAN_P${bus}_PROTOCOL',
        'CAN_D${bus}_PROTOCOL',
        'CAN_D${bus}_DRIVER',
      ]);
    }
    return names;
  }

  // --- Serial ports ---
  static List<String> get _serialPortNames {
    final names = <String>[];
    // 覆盖常见 1–10；实际展示仍按已加载的 SERIALn_BAUD 检测（与 MP 一致）。
    for (int port = 1; port <= 10; port++) {
      names.addAll([
        'SERIAL${port}_BAUD',
        'SERIAL${port}_BAUDRTE',
        'SERIAL${port}_PROTOCOL',
        'SERIAL${port}_OPTIONS',
        'BRD_SER${port}_RTSCTS',
      ]);
    }
    return names;
  }

  // --- Output ---
  static List<String> _outputNames(int mavType) {
    final names = <String>[
      'FRAME_CLASS',
      'FRAME_TYPE',
      'MOT_PWM_TYPE',
      'MOT_PWM_MIN',
      'MOT_PWM_MAX',
      // AM32 / BLHeli 透传（Plane / Copter / Rover / QuadPlane）
      'SERVO_BLH_OTYPE',
      'SERVO_BLH_MASK',
      'SERVO_BLH_AUTO',
      'SERVO_BLH_PORT',
      'SERVO_BLH_BDMASK',
      'SERVO_BLH_3DMASK',
      'Q_ENABLE',
      'Q_ESC_CAL',
      'Q_M_PWM_TYPE',
      'Q_M_PWM_MIN',
      'Q_M_PWM_MAX',
    ];
    if (mavType == 1 || mavType == 2) {
      names.add('ESC_CALIBRATION');
    }
    for (int i = 1; i <= 16; i++) {
      names.addAll([
        'SERVO${i}_FUNCTION',
        'SERVO${i}_MIN',
        'SERVO${i}_MAX',
        'SERVO${i}_TRIM',
        'SERVO${i}_REVERSED',
      ]);
    }
    if (mavType == 1 || mavType == 2 || mavType == 19) {
      names.addAll([
        'Q_FRAME_CLASS',
        'Q_FRAME_TYPE',
        'Q_TILT_MASK',
      ]);
    }
    return names;
  }

  // --- Mode ---
  static List<String> _modeNames(int mavType) {
    final names = <String>[
      'FLTMODE_CH',
      'MODE_CH',
      ..._flightModeSlotNames(mavType),
    ];
    for (int ch = 1; ch <= 16; ch++) {
      names.add('RC${ch}_OPTION');
    }
    for (int i = 1; i <= 8; i++) {
      names.add('RC_MAP_${_rcMapSuffix(i)}');
    }
    return names;
  }

  static String _rcMapSuffix(int i) {
    const suffixes = [
      'ROLL',
      'PITCH',
      'THROTTLE',
      'YAW',
      'MODE',
      'AUX1',
      'AUX2',
      'AUX3',
    ];
    if (i >= 1 && i <= suffixes.length) return suffixes[i - 1];
    return 'AUX$i';
  }

  // --- Failsafe ---
  static List<String> get _failsafeNames {
    final names = <String>[
      'FRAME_CLASS',
      'FS_THR_ENABLE',
      'FS_THR_VALUE',
      'THR_FAILSAFE',
      'THR_FS_VALUE',
      'THR_FS_ACTION',
      'FS_GCS_ENABLE',
      'FS_GCS_ENABL',
      'FS_GCSENABL',
      'FS_GCS_TIMEOUT',
      'FS_EKF_THRESH',
      'FS_SHORT_ACTN',
      'FS_LONG_ACTN',
      'FS_SHORT_TIMEOUT',
      'FS_LONG_TIMEOUT',
      'FS_BATT_ENABLE',
      'FS_BATT_MAH',
      'FS_BATT_VOLTAGE',
      'FS_OPTIONS',
      'FS_VIBE_ENABLE',
      'FS_TEMP_ENABLE',
      'FS_TEMP_MAX',
      'FS_DR_ENABLE',
      'FS_DR_TIMEOUT',
      'AFS_ENABLE',
      'AFS_TERMINATE',
      'AFS_OPTIONS',
      'AFS_MAX_GPS_DRIFT',
      'AFS_RC_FAIL_TIME',
      'AFS_MAN_BU_MAN',
      'RTL_ALT',
      'RTL_ALTITUDE',
      'RTL_OPTIONS',
      'RTL_LOIT_TIME',
      'RTL_ALT_FINAL',
      'ARMING_CHECK',
    ];
    for (var i = 1; i <= 2; i++) {
      final p = i == 1 ? 'BATT_' : 'BATT${i}_';
      names.addAll([
        '${p}MONITOR',
        '${p}CAPACITY',
        '${p}FS_LOW_ACT',
        '${p}FS_CRT_ACT',
        '${p}LOW_VOLT',
        '${p}CRT_VOLT',
        '${p}LOW_MAH',
        '${p}CRT_MAH',
      ]);
    }
    return names;
  }

  static const List<String> _armingCheckNames = [
    'ARMING_CHECK',
    'ARMING_LOG',
    'LOG_DISARMED',
    'LOG_BITMASK',
    'LOG_BACKEND_TYPE',
  ];

  // --- Power ---
  static List<String> get _powerNames {
    final names = <String>[];
    for (int i = 1; i <= 2; i++) {
      final p = i == 1 ? 'BATT_' : 'BATT${i}_';
      names.addAll([
        '${p}MONITOR',
        '${p}CAPACITY',
        '${p}VOLT_MULT',
        '${p}AMP_PERVLT',
        '${p}FS_LOW_ACT',
        '${p}FS_CRT_ACT',
        '${p}VOLT_MIN',
        '${p}VOLT_MAX',
        '${p}MAH',
      ]);
    }
    return names;
  }

  // --- PID ---
  static List<String> _pidNames(int mavType) {
    if (mavType == 1) {
      return _pidPlaneNames;
    }
    if (mavType == 10) {
      return _pidRoverNames;
    }
    return _pidCopterNames;
  }

  static const List<String> _pidCopterNames = [
    'ATC_RAT_RLL_P',
    'ATC_RAT_RLL_I',
    'ATC_RAT_RLL_D',
    'ATC_RAT_PIT_P',
    'ATC_RAT_PIT_I',
    'ATC_RAT_PIT_D',
    'ATC_RAT_YAW_P',
    'ATC_RAT_YAW_I',
    'ATC_RAT_YAW_D',
    'ATC_ANG_RLL_P',
    'ATC_ANG_PIT_P',
    'ATC_ANG_YAW_P',
    'ATC_ACCEL_R_MAX',
    'ATC_ACCEL_P_MAX',
    'ATC_ACCEL_Y_MAX',
    'ATC_INPUT_TC',
    'ATC_SLEW_YAW',
    'Q_ENABLE',
    'Q_A_RAT_RLL_P',
    'Q_A_RAT_PIT_P',
    'Q_A_RAT_YAW_P',
    'Q_A_RAT_RLL_I',
    'Q_A_RAT_PIT_I',
    'Q_A_RAT_YAW_I',
    'Q_A_RAT_RLL_D',
    'Q_A_RAT_PIT_D',
    'Q_A_RAT_YAW_D',
    'Q_P_VELXY_P',
    'Q_P_VELXY_I',
    'Q_P_VELXY_D',
    'Q_P_VELZ_P',
    'Q_P_VELZ_I',
    'Q_P_VELZ_D',
    'Q_P_POSZ_P',
    'Q_P_POSXY_P',
    'PSC_POSXY_P',
    'PSC_POSXY_I',
    'PSC_POSXY_D',
    'PSC_VELXY_P',
    'PSC_VELXY_I',
    'PSC_VELXY_D',
    'WPNAV_SPEED',
    'WPNAV_SPEED_UP',
    'WPNAV_SPEED_DN',
    'WPNAV_ACCEL',
    'LOIT_ANG_MAX',
    'ANGLE_MAX',
  ];

  static const List<String> _pidPlaneNames = [
  // TECS（4.5+ 共有；旧版含 TECS_RLL_P 等，新版主要为阻尼 / 时间常数）
    'TECS_CLMB_MAX',
    'TECS_SINK_MAX',
    'TECS_SINK_MIN',
    'TECS_LAND_ARSPD',
    'TECS_LAND_THR',
    'TECS_PITCH_MAX',
    'TECS_PITCH_MIN',
    'TECS_RLL_P',
    'TECS_RLL_I',
    'TECS_RLL_D',
    'TECS_PTCH_P',
    'TECS_PTCH_I',
    'TECS_PTCH_D',
    'TECS_PTCH_DAMP',
    'TECS_THR_DAMP',
    'TECS_TIME_CONST',
    'TECS_SPDWEIGHT',
    'NAVL1_PERIOD',
    'NAVL1_DAMPING',
    'NAVL1_LIM_BANK',
    // 姿态：4.5～4.6 P/I/D；4.7+ 时间常数 / 角速率限制
    'RLL2SRV_P',
    'RLL2SRV_I',
    'RLL2SRV_D',
    'RLL2SRV_IMAX',
    'RLL2SRV_TCONST',
    'RLL2SRV_RMAX',
    'RLL2SRV_ACCEL',
    'PTCH2SRV_P',
    'PTCH2SRV_I',
    'PTCH2SRV_D',
    'PTCH2SRV_IMAX',
    'PTCH2SRV_TCONST',
    'PTCH2SRV_RMAX_UP',
    'PTCH2SRV_RMAX_DN',
    'PTCH2SRV_ACCEL',
    'PTCH2SRV_RLL',
    'YAW2SRV_P',
    'YAW2SRV_I',
    'YAW2SRV_D',
    'YAW2SRV_DAMP',
    'YAW2SRV_INT',
    'YAW2SRV_RLL',
    'YAW2SRV_IMAX',
    'YAW2SRV_SLIP',
    'KFF_RDDRMIX',
    'KFF_THR2PTCH',
    'TRIM_THROTTLE',
    'TRIM_PITCH',
    'TRIM_ROLL',
    'PTCH_TRIM_DEG',
    'THR_MIN',
    'THR_MAX',
    'THR_SLEWRATE',
    'TRIM_ARSPD_CM',
    'AIRSPEED_CRUISE',
    'ARSPD_FBW_MIN',
    'ARSPD_FBW_MAX',
    'AIRSPEED_MIN',
    'AIRSPEED_MAX',
    'ARSPD_RATIO',
    'ROLL_LIMIT_DEG',
    'PTCH_LIM_MAX_DEG',
    'PTCH_LIM_MIN_DEG',
    'INS_GYRO_FILTER',
    'INS_ACCEL_FILTER',
    'Q_ENABLE',
    'Q_A_RAT_RLL_P',
    'Q_A_RAT_PIT_P',
    'Q_A_RAT_YAW_P',
  ];

  static const List<String> _pidRoverNames = [
    'STEER2SRV_P',
    'STEER2SRV_I',
    'STEER2SRV_D',
    'STEER2SRV_FF',
    'ATC_STR_RAT_P',
    'ATC_STR_RAT_I',
    'ATC_STR_RAT_D',
    'ATC_SPEED_P',
    'ATC_SPEED_I',
    'ATC_SPEED_D',
    'ATC_ACCEL_MAX',
    'ATC_DECEL_MAX',
    'NAVL1_PERIOD',
    'NAVL1_DAMPING',
  ];

  // --- OSD (common OSD1_*; items without response are ignored by UI) ---
  static List<String> get _osdNames {
    final names = <String>[
      'OSD_TYPE',
      'OSD1_ENABLE',
      'OSD1_FORMAT',
      'OSD1_TXT_RES',
      'OSD1_CHAN',
    ];
    const items = [
      'ALTITUDE',
      'BAT_VOLT',
      'CURRENT',
      'FLTMODE',
      'GPSALT',
      'GPSLONG',
      'GPSLAT',
      'GSPEED',
      'HEADING',
      'HOME',
      'HOME_DIST',
      'HORIZON',
      'PITCH',
      'ROLL',
      'RSSI',
      'THROTTLE',
      'VSPEED',
      'WPNO',
      'WPDIST',
      'MESSAGE',
      'CLK',
      'PLUSCODE',
    ];
    for (final item in items) {
      names.add('OSD1_${item}_X');
      names.add('OSD1_${item}_Y');
      names.add('OSD1_${item}_EN');
    }
    return names;
  }

  static const List<String> _droneIdNames = [
    'DID_ENABLE',
    'DID_MAVPORT',
    'DID_CANDRIVER',
    'DID_OPTIONS',
    'DID_BARO_ACC',
    'DID_GPS_LAT',
    'DID_GPS_LON',
    'DID_GPS_ALT',
    'DID_OPERATOR_ID',
    'DID_UAS_ID',
  ];

  // --- DroneCAN (buses 1-2 + global) ---
  static List<String> get _droneCanNames {
    final names = <String>[
      'CAN_LOGLEVEL',
      'CAN_SLCAN_TIMOUT',
      'CAN_SLCAN_SDELAY',
      'CAN_SLCAN_SERNUM',
      'CAN_SLCAN_CPORT',
    ];
    for (int bus = 1; bus <= 2; bus++) {
      names.addAll([
        'CAN_P${bus}_DRIVER',
        'CAN_P${bus}_PROTOCOL',
        'CAN_P${bus}_BITRATE',
        'CAN_P${bus}_FDBITRATE',
        'CAN_D${bus}_PROTOCOL',
        'CAN_D${bus}_DRIVER',
        'CAN_D${bus}_BITRATE',
        'CAN_D${bus}_UC_NODE',
        'CAN_D${bus}_UC_ESC_BM',
        'CAN_D${bus}_UC_SRV_BM',
      ]);
    }
    return names;
  }

  /// 供子页「刷新」：按 screenId 拉参（与 [forScreen] 相同清单）。
  static List<String> namesForRefresh(String screenId, int mavType) =>
      forScreen(screenId, mavType);
}

/// 飞控设置页面入口动作，用于跨页面跳转后触发一次性流程。
abstract final class FcSettingsEntryAction {
  static const downloadConfig = 'download_config';
}

/// 与 [FcSettingsScreenId] 同义，供调用方按「manifest」命名引用。
abstract final class FcSettingsParamManifest {
  static List<String> forScreen(String screenId, int mavType) {
    final autopilot = FirmwarePluginRegistry.autopilotType;
    if (autopilot == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      return Px4ParamManifest.forScreen(screenId, mavType);
    }
    final names = FcSettingsScreenId.forScreen(screenId, mavType);
    return ApPlane47ParameterProfile.expandReadNames(
      ApCopter47ParameterProfile.expandReadNames(names),
    );
  }

  static bool supportsScreen(String screenId) =>
      FirmwarePluginRegistry.current.supportsSettingsScreen(screenId);

  static bool shouldAutoLoadOnVisit(String screenId) =>
      FcSettingsScreenId.shouldAutoLoadOnVisit(screenId);

  static List<String> namesForRefresh(String screenId, int mavType) {
    final autopilot = FirmwarePluginRegistry.autopilotType;
    if (autopilot == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      return Px4ParamManifest.forScreen(screenId, mavType);
    }
    final names = FcSettingsScreenId.namesForRefresh(screenId, mavType);
    return ApPlane47ParameterProfile.expandReadNames(
      ApCopter47ParameterProfile.expandReadNames(names),
    );
  }
}
