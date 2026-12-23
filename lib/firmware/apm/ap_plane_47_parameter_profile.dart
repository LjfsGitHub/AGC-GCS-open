import '../../utils/ap_firmware_version.dart';
import 'ap_parameter_read_aliases.dart';

/// ArduPlane / QuadPlane 4.7 parameter aliases and unit conversions.
///
/// Copter rename rules must not be applied to Plane merely because the version
/// number matches — only entries verified for Plane belong here.
abstract final class ApPlane47ParameterProfile {
  static bool uses47({
    ApFirmwareVersion? version,
    Map<String, dynamic>? parameters,
  }) {
    if (version != null &&
        version.compareTo(const ApFirmwareVersion(major: 4, minor: 7)) >= 0) {
      return true;
    }
    if (parameters == null || parameters.isEmpty) return false;
    return parameters.containsKey('Q_LAND_FINAL_SPD') ||
        parameters.containsKey('LAND_FINAL_SPD') ||
        parameters.containsKey('AIRSPEED_MIN') ||
        parameters.containsKey('RLL2SRV_TCONST') ||
        parameters.containsKey('COMPASS_OFS_X');
  }

  static String? renamedName(String legacyName) => _renames[legacyName];

  static List<String> expandReadNames(Iterable<String> names) =>
      ApParameterReadAliases.expandBidirectional(names, _renames);

  /// 与 [_renames] 同步，供 UI 解析飞控中实际参数名。
  static Map<String, String> get renameTable => _renames;

  /// [legacyName] / [legacyValue] use 4.6 storage (e.g. Q_LAND_SPEED in cm/s).
  static MapEntry<String, double>? writeFromLegacy(
    String legacyName,
    double legacyValue,
  ) {
    final target = _renames[legacyName];
    if (target == null) return MapEntry(legacyName, legacyValue);

    switch (legacyName) {
      case 'Q_LAND_SPEED':
        return MapEntry(target, legacyValue / 100.0);
      case 'RTL_LOITER_RAD':
      case 'NAV_LOITER_RAD':
        return MapEntry(target, legacyValue);
      default:
        return MapEntry(target, legacyValue);
    }
  }

  /// 4.6 / MP 遗留名 → 当前 ArduPlane 参数名（拉参时双发；写参时由 [writeFromLegacy] 处理）。
  static const Map<String, String> _renames = {
    'Q_LAND_SPEED': 'Q_LAND_FINAL_SPD',
    'Q_P_JERK_NE': 'Q_P_NE_JERK',
    'Q_P_JERK_D': 'Q_P_D_JERK',
    'COMPASS_OFFS_X': 'COMPASS_OFS_X',
    'COMPASS_OFFS_Y': 'COMPASS_OFS_Y',
    'COMPASS_OFFS_Z': 'COMPASS_OFS_Z',
    'ARSPD_FBW_MIN': 'AIRSPEED_MIN',
    'ARSPD_FBW_MAX': 'AIRSPEED_MAX',
    'TRIM_PITCH': 'PTCH_TRIM_DEG',
    'LAUNCH_SPEED': 'TKOFF_ROTATE_SPD',
    'LAUNCH_ALT': 'TKOFF_ALT',
    'RTL_LOITER_RAD': 'RTL_RADIUS',
    'NAV_LOITER_RAD': 'WP_LOITER_RAD',
  };
}
