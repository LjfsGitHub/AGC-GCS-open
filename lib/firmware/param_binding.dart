import '../protocol/mavlink_command_builder.dart';

/// 语义键 → 当前固件实际参数名（共享飞控设置页用）。
abstract final class ParamBinding {
  static bool isPx4(int autopilotType) =>
      autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;

  /// [semanticKey] 见 [_bindings]；未知键原样返回。
  static String resolve(String semanticKey, {required int autopilotType}) {
    final map = isPx4(autopilotType) ? _px4 : _apm;
    return map[semanticKey] ?? semanticKey;
  }

  /// 串口序号 n（1-based）→ 协议参数前缀（不含后缀如 _BAUD）。
  static String serialPortPrefix(int portIndex, {required int autopilotType}) {
    if (isPx4(autopilotType)) {
      switch (portIndex) {
        case 1:
          return 'SER_TEL1';
        case 2:
          return 'SER_TEL2';
        case 3:
          return 'SER_GPS1';
        case 4:
          return 'SER_GPS2';
        case 5:
          return 'SER_RC';
        default:
          return 'SER_TEL1';
      }
    }
    return 'SERIAL$portIndex';
  }

  static String serialBaudParam(int portIndex, {required int autopilotType}) =>
      '${serialPortPrefix(portIndex, autopilotType: autopilotType)}_BAUD';

  /// ArduPilot：端口协议；PX4 请用 [mavlinkConfigParam]（实例 0–2，非物理口序号）。
  static String serialProtocolParam(int portIndex,
          {required int autopilotType}) =>
      isPx4(autopilotType)
          ? mavlinkConfigParam(portIndex.clamp(0, 2), autopilotType: autopilotType)
          : '${serialPortPrefix(portIndex, autopilotType: autopilotType)}_PROTOCOL';

  /// PX4 MAVLink 实例 n（0/1/2）→ `MAV_n_CONFIG`。
  static String mavlinkConfigParam(int instanceIndex,
          {required int autopilotType}) =>
      'MAV_${instanceIndex.clamp(0, 2)}_CONFIG';

  static String mavlinkModeParam(int instanceIndex,
          {required int autopilotType}) =>
      'MAV_${instanceIndex.clamp(0, 2)}_MODE';

  static String mavlinkRateParam(int instanceIndex,
          {required int autopilotType}) =>
      'MAV_${instanceIndex.clamp(0, 2)}_RATE';

  static String powerPrefix(int batteryIndex, {required int autopilotType}) {
    if (isPx4(autopilotType)) {
      return batteryIndex <= 1 ? 'BAT1' : 'BAT2';
    }
    return batteryIndex <= 1 ? 'BATT' : 'BATT2';
  }

  static String pwmServoPrefix(bool isMain, {required int autopilotType}) {
    if (isPx4(autopilotType)) {
      return isMain ? 'PWM_MAIN' : 'PWM_AUX';
    }
    return 'SERVO';
  }

  static const Map<String, String> _apm = {
    'batt_monitor': 'BATT_MONITOR',
    'batt_capacity': 'BATT_CAPACITY',
    'batt_low_volt': 'BATT_LOW_VOLT',
    'batt_crt_volt': 'BATT_CRIT_VOLT',
    'batt_low_mah': 'BATT_LOW_MAH',
    'batt_crt_mah': 'BATT_CRIT_MAH',
    'batt_arm_volt': 'BATT_ARM_VOLT',
    'batt_fs_low_act': 'BATT_FS_LOW_ACT',
    'batt_fs_crt_act': 'BATT_FS_CRT_ACT',
    'arming_check': 'ARMING_CHECK',
    'frame_class': 'FRAME_CLASS',
    'frame_type': 'FRAME_TYPE',
    'sys_autostart': 'FRAME_CLASS',
  };

  static const Map<String, String> _px4 = {
    'batt_monitor': 'BAT1_SOURCE',
    'batt_capacity': 'BAT1_CAPACITY',
    'batt_low_volt': 'BAT1_V_EMPTY',
    'batt_crt_volt': 'BAT1_V_EMPTY',
    'batt_low_mah': 'BAT1_CAPACITY',
    'batt_crt_mah': 'BAT1_CAPACITY',
    'batt_arm_volt': 'BAT1_V_CHARGED',
    'batt_fs_low_act': 'COM_LOW_BAT_ACT',
    'batt_fs_crt_act': 'COM_LOW_BAT_ACT',
    'arming_check': 'COM_ARM_WO_GPS',
    'frame_class': 'SYS_AUTOSTART',
    'frame_type': 'SYS_AUTOCONFIG',
    'sys_autostart': 'SYS_AUTOSTART',
  };
}
