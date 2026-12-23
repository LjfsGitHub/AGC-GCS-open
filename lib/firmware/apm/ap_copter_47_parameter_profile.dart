import '../../utils/ap_firmware_version.dart';
import 'ap_arming_check_mask.dart';
import 'ap_parameter_read_aliases.dart';

/// ArduCopter 4.7 parameter aliases and unit conversions.
///
/// The canonical input names are the 4.5/4.6 parameter names used by the
/// existing presets.  This class intentionally applies only to the Copter
/// family.  Plane/Rover must not inherit Copter's rename rules just because
/// they share an ArduPilot version number.
abstract final class ApCopter47ParameterProfile {
  /// Returns true when a version is known to be 4.7+, or when a received
  /// parameter unambiguously identifies the 4.7 parameter set.
  static bool uses47({
    ApFirmwareVersion? version,
    Map<String, dynamic>? parameters,
  }) {
    if (version?.usesCopterSiUnits ?? false) return true;
    if (parameters == null || parameters.isEmpty) return false;
    return parameters.containsKey('ARMING_SKIPCHK') ||
        parameters.containsKey('ATC_ANGLE_MAX') ||
        parameters.containsKey('WP_SPD') ||
        parameters.containsKey('RTL_ALT_M');
  }

  /// Adds both the legacy and 4.7 names for a page's named-parameter request.
  /// Requesting an unsupported name is harmless (the FC simply does not reply)
  /// and prevents a version banner arriving late from leaving a page empty.
  /// 4.6 legacy name → 4.7 name, if any.
  static String? renamedName(String legacyName) => _renames[legacyName];

  static List<String> expandReadNames(Iterable<String> names) =>
      ApParameterReadAliases.expandBidirectional(names, _renames);

  static Map<String, String> get renameTable => _renames;

  /// Converts a 4.5/4.6 canonical value into its 4.7 parameter/value pair.
  /// Returns null for a semantic conversion that is unsafe to guess.
  static MapEntry<String, double>? writeFromLegacy(
    String legacyName,
    double legacyValue,
  ) {
    final target = _renames[legacyName];
    if (target == null) return MapEntry(legacyName, legacyValue);

    switch (legacyName) {
      case 'ARMING_CHECK':
        return ApArmingCheckMask.legacyArmingCheckToSkip(legacyValue);
      case 'ANGLE_MAX':
      case 'AVOID_ANGLE_MAX':
      case 'PHLD_BRAKE_ANGLE':
        return MapEntry(target, legacyValue / 100.0);
      case 'PILOT_SPEED_UP':
      case 'PILOT_SPEED_DN':
      case 'PILOT_ACCEL_Z':
      case 'PILOT_TKOFF_ALT':
      case 'WPNAV_SPEED':
      case 'WPNAV_SPEED_UP':
      case 'WPNAV_SPEED_DN':
      case 'WPNAV_RADIUS':
      case 'WPNAV_ACCEL':
      case 'WPNAV_ACCEL_Z':
      case 'WPNAV_ACCEL_C':
      case 'CIRCLE_RADIUS':
      case 'LAND_SPEED':
      case 'LAND_SPEED_HIGH':
      case 'LAND_ALT_LOW':
      case 'LOIT_SPEED':
      case 'LOIT_ACC_MAX':
      case 'LOIT_BRK_ACCEL':
      case 'LOIT_BRK_JERK':
      case 'RTL_ALT':
      case 'RTL_SPEED':
      case 'RTL_ALT_FINAL':
      case 'RTL_CLIMB_MIN':
      case 'ATC_ACCEL_R_MAX':
      case 'ATC_ACCEL_P_MAX':
      case 'ATC_ACCEL_Y_MAX':
        return MapEntry(target, legacyValue / 100.0);
      default:
        return MapEntry(target, legacyValue);
    }
  }

  /// 4.6 -> 4.7 names. Keep this table to names verified by ArduPilot's
  /// parameter-name-change documentation; no guessed aliases belong here.
  static const Map<String, String> _renames = {
    'ARMING_CHECK': 'ARMING_SKIPCHK',
    'ANGLE_MAX': 'ATC_ANGLE_MAX',
    'ATC_ACCEL_R_MAX': 'ATC_ACC_R_MAX',
    'ATC_ACCEL_P_MAX': 'ATC_ACC_P_MAX',
    'ATC_ACCEL_Y_MAX': 'ATC_ACC_Y_MAX',
    'ATC_SLEW_YAW': 'ATC_RATE_WPY_MAX',
    'AVOID_ANGLE_MAX': 'AVOID_ANG_MAX',
    'CIRCLE_RADIUS': 'CIRCLE_RADIUS_M',
    'EK3_MAX_FLOW': 'EK3_FLOW_MAX',
    'LAND_SPEED': 'LAND_SPD_MS',
    'LAND_SPEED_HIGH': 'LAND_SPD_HIGH_MS',
    'LAND_ALT_LOW': 'LAND_ALT_LOW_M',
    'LOIT_SPEED': 'LOIT_SPEED_MS',
    'LOIT_ACC_MAX': 'LOIT_ACC_MAX_M',
    'LOIT_BRK_ACCEL': 'LOIT_BRK_ACC_M',
    'LOIT_BRK_JERK': 'LOIT_BRK_JRK_M',
    'PILOT_SPEED_UP': 'PILOT_SPD_UP',
    'PILOT_SPEED_DN': 'PILOT_SPD_DN',
    'PILOT_ACCEL_Z': 'PILOT_ACC_Z',
    'PILOT_TKOFF_ALT': 'PILOT_TKO_ALT_M',
    'PHLD_BRAKE_ANGLE': 'PHLD_BRK_ANGLE',
    'PHLD_BRAKE_RATE': 'PHLD_BRK_RATE',
    'RTL_ALT': 'RTL_ALT_M',
    'RTL_SPEED': 'RTL_SPEED_MS',
    'RTL_ALT_FINAL': 'RTL_ALT_FINAL_M',
    'RTL_CLIMB_MIN': 'RTL_CLIMB_MIN_M',
    'WPNAV_SPEED': 'WP_SPD',
    'WPNAV_RADIUS': 'WP_RADIUS_M',
    'WPNAV_SPEED_UP': 'WP_SPD_UP',
    'WPNAV_SPEED_DN': 'WP_SPD_DN',
    'WPNAV_ACCEL': 'WP_ACC',
    'WPNAV_ACCEL_Z': 'WP_ACC_Z',
    'WPNAV_ACCEL_C': 'WP_ACC_CNR',
    'PSC_JERK_NE': 'PSC_NE_JERK',
    'PSC_JERK_D': 'PSC_D_JERK',
    'MC_ROLLRATE_MAX': 'ATC_RATE_R_MAX',
    'MC_PITCHRATE_MAX': 'ATC_RATE_P_MAX',
    'MC_YAWRATE_MAX': 'ATC_RATE_Y_MAX',
    'MC_ACRO_R_RATE': 'ACRO_RP_RATE',
    'MC_ACRO_P_RATE': 'ACRO_RP_RATE',
    'MC_ACRO_Y_RATE': 'ACRO_Y_RATE',
    'WPNAV_LOIT_SPEED': 'LOIT_SPEED_MS',
    'WPNAV_JERK': 'WP_JERK',
    'COMPASS_OFFS_X': 'COMPASS_OFS_X',
    'COMPASS_OFFS_Y': 'COMPASS_OFS_Y',
    'COMPASS_OFFS_Z': 'COMPASS_OFS_Z',
  };
}
