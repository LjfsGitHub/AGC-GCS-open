import '../firmware/param_binding.dart';
import '../protocol/mavlink_command_builder.dart';

/// PX4 参数前缀检测（共享子页空态 / 过滤）。
abstract final class Px4ParamDetect {
  static bool isPx4(int autopilotType) =>
      autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;

  static bool hasAnyPrefix(
    Map<String, dynamic> params,
    Iterable<String> prefixes,
  ) {
    for (final key in params.keys) {
      for (final p in prefixes) {
        if (key.startsWith(p)) return true;
      }
    }
    return false;
  }

  static bool hasSerialParams(Map<String, dynamic> params) =>
      hasAnyPrefix(params, const ['SER_', 'MAV_']);

  static bool hasOutputParams(Map<String, dynamic> params) =>
      hasAnyPrefix(params, const ['PWM_MAIN', 'PWM_AUX', 'DSHOT', 'COM_MOT']);

  static bool hasPowerParams(Map<String, dynamic> params) =>
      hasAnyPrefix(params, const ['BAT1_', 'BAT2_']);

  static bool hasPidParams(Map<String, dynamic> params, int mavType) {
    if (mavType == 1) {
      return hasAnyPrefix(params, const ['FW_RR_', 'FW_PR_', 'FW_YR_']);
    }
    return hasAnyPrefix(params, const ['MC_ROLL', 'MC_PITCH', 'MC_YAW', 'MC_ROLLRATE']);
  }

  static bool matchesOutputKey(String key) {
    return key.startsWith('PWM_MAIN') ||
        key.startsWith('PWM_AUX') ||
        key == 'DSHOT_CONFIG' ||
        key == 'COM_MOT_TEST_EN' ||
        key == 'SYS_USE_IO';
  }

  static String powerPrefix(int batteryIndex, {required int autopilotType}) {
    if (!ParamBinding.isPx4(autopilotType)) {
      return batteryIndex <= 1 ? 'BATT' : 'BATT2';
    }
    return batteryIndex <= 1 ? 'BAT1' : 'BAT2';
  }

  static String pwmServoPrefix(bool isMain, {required int autopilotType}) {
    if (!ParamBinding.isPx4(autopilotType)) {
      return 'SERVO';
    }
    return isMain ? 'PWM_MAIN' : 'PWM_AUX';
  }
}
