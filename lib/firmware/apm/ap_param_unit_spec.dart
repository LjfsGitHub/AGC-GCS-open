import '../../utils/ap_firmware_version.dart';
import 'ap_copter_47_parameter_profile.dart';
import 'ap_plane_47_parameter_profile.dart';
import 'ap_parameter_read_aliases.dart';

/// Version-aware UI ↔ firmware unit helpers for ArduPilot quick/failsafe inputs.
///
/// Internal canonical values for centi-class parameters use **4.6 firmware
/// units** (cm/s, cm, centideg) — same as server presets and
/// [ApCopterPresetAdapter].
abstract final class ApParamUnitSpec {
  /// UI shows m/s; 4.6 firmware stores cm/s.
  static const Set<String> legacyCentiSpeedParams = {
    'LAND_SPEED',
    'LAND_SPEED_HIGH',
    'PILOT_SPEED',
    'PILOT_SPEED_UP',
    'PILOT_SPEED_DN',
    'WPNAV_SPEED',
    'WPNAV_SPEED_UP',
    'WPNAV_SPEED_DN',
    'WPNAV_LOIT_SPEED',
    'LOIT_SPEED',
    'RTL_SPEED',
    'Q_LAND_SPEED',
    'Q_LOIT_SPEED',
    'Q_WP_SPEED',
    'Q_WP_SPEED_UP',
    'Q_WP_SPEED_DN',
  };

  /// UI shows m/s²; 4.6 firmware stores cm/s².
  static const Set<String> legacyCentiAccelParams = {
    'PILOT_ACCEL_Z',
    'WPNAV_ACCEL',
    'LOIT_ACC_MAX',
    'LOIT_BRK_ACCEL',
    'Q_WP_ACCEL',
    'Q_WP_ACCEL_Z',
    'Q_LOIT_ACC_MAX',
    'Q_LOIT_BRK_ACCEL',
  };

  /// UI shows m; 4.6 firmware stores cm.
  static const Set<String> legacyCentiLengthParams = {
    'RTL_ALT',
    'RTL_ALT_FINAL',
    'RTL_CLIMB_MIN',
    'RTL_LOITER_RAD',
    'WPNAV_RADIUS',
    'CIRCLE_RADIUS',
    'LAND_ALT_LOW',
    'WP_LOITER_RAD',
    'Q_WP_RADIUS',
  };

  static const Set<String> legacyCentidegreeParams = {
    'ANGLE_MAX',
    'LOIT_ANG_MAX',
    'AVOID_ANGLE_MAX',
    'PHLD_BRAKE_ANGLE',
    'Q_ANGLE_MAX',
  };

  static const Set<String> thrustNormalizedFractionParams = {
    'MOT_SPIN_ARM',
    'MOT_SPIN_MIN',
    'MOT_SPIN_MAX',
    'Q_M_SPIN_ARM',
    'Q_M_SPIN_MIN',
    'Q_M_SPIN_MAX',
  };

  /// Recommended UI range for land descent speed (m/s), AP 30–200 cm/s.
  static const double landSpeedUiMinMs = 0.3;
  static const double landSpeedUiMaxMs = 2.0;
  static const double landSpeedDefaultUiMs = 0.5;

  static const double qLandSpeedDefaultLegacyCmS = 50.0;
  static const double qWpSpeedUpDefaultLegacyCmS = 250.0;
  static const double qWpSpeedDnDefaultLegacyCmS = 150.0;

  static bool copterUses47({
    ApFirmwareVersion? version,
    Map<String, dynamic>? parameters,
  }) =>
      ApCopter47ParameterProfile.uses47(
        version: version,
        parameters: parameters,
      );

  static bool planeUses47({
    ApFirmwareVersion? version,
    Map<String, dynamic>? parameters,
  }) =>
      ApPlane47ParameterProfile.uses47(
        version: version,
        parameters: parameters,
      );

  /// Read raw firmware value（4.5 legacy 与 4.7+ 新名互查）。
  static double? readFirmwareRaw(
    String legacyName,
    Map<String, dynamic> parameters, {
    required bool isPlaneContext,
    ApFirmwareVersion? version,
  }) {
    final resolved = ApParameterReadAliases.resolvePresent(
      legacyName,
      parameters,
      isPlaneContext
          ? [
              ApPlane47ParameterProfile.renameTable,
              ApCopter47ParameterProfile.renameTable,
            ]
          : [
              ApCopter47ParameterProfile.renameTable,
              ApPlane47ParameterProfile.renameTable,
            ],
    );
    if (parameters.containsKey(resolved)) {
      return parameters[resolved]?.toDouble();
    }
    for (final table in isPlaneContext
        ? [
            ApPlane47ParameterProfile.renameTable,
            ApCopter47ParameterProfile.renameTable,
          ]
        : [
            ApCopter47ParameterProfile.renameTable,
            ApPlane47ParameterProfile.renameTable,
          ]) {
      for (final name
          in ApParameterReadAliases.expandBidirectional([legacyName], table)) {
        final v = parameters[name]?.toDouble();
        if (v != null) return v;
      }
    }
    return null;
  }

  /// Convert firmware storage → UI display (m/s, m, deg, or 0–1 thrust).
  static double firmwareToUi(
    String legacyName,
    double firmwareValue, {
    required bool isPlaneContext,
    required bool uses47OnFc,
    required bool readFrom47Name,
  }) {
    if (legacyCentidegreeParams.contains(legacyName)) {
      if (uses47OnFc && readFrom47Name) return firmwareValue;
      return firmwareValue / 100.0;
    }
    if (thrustNormalizedFractionParams.contains(legacyName)) {
      return _spinFirmwareToUi(firmwareValue);
    }
    if (legacyCentiSpeedParams.contains(legacyName) ||
        legacyCentiLengthParams.contains(legacyName) ||
        legacyCentiAccelParams.contains(legacyName)) {
      if (uses47OnFc && readFrom47Name) return firmwareValue;
      return firmwareValue / 100.0;
    }
    return firmwareValue;
  }

  /// UI display → legacy canonical (4.6 firmware units).
  static double uiToLegacyCanonical(String legacyName, double uiValue) {
    if (legacyCentidegreeParams.contains(legacyName)) {
      return uiValue * 100.0;
    }
    if (legacyCentiSpeedParams.contains(legacyName) ||
        legacyCentiLengthParams.contains(legacyName) ||
        legacyCentiAccelParams.contains(legacyName)) {
      return uiValue * 100.0;
    }
    if (thrustNormalizedFractionParams.contains(legacyName)) {
      return _spinUiToFirmware(uiValue);
    }
    return uiValue;
  }

  /// UI value → parameter name/value to send to the FC (version-aware).
  static MapEntry<String, double>? uiToFirmwareWrite(
    String legacyName,
    double uiValue, {
    required bool isPlaneContext,
    ApFirmwareVersion? version,
    Map<String, dynamic>? parameters,
  }) {
    final legacyCanonical = uiToLegacyCanonical(legacyName, uiValue);
    final uses47 = isPlaneContext
        ? planeUses47(version: version, parameters: parameters)
        : copterUses47(version: version, parameters: parameters);

    if (isPlaneContext && uses47) {
      return ApPlane47ParameterProfile.writeFromLegacy(
        legacyName,
        legacyCanonical,
      );
    }
    if (!isPlaneContext && uses47) {
      return ApCopter47ParameterProfile.writeFromLegacy(
        legacyName,
        legacyCanonical,
      );
    }
    return MapEntry(legacyName, legacyCanonical);
  }

  /// Pending map stores 4.6 canonical values; convert to FC name/value on save.
  static MapEntry<String, double> legacyCanonicalToFirmwareWrite(
    String legacyName,
    double legacyCanonical, {
    required bool isPlaneContext,
    ApFirmwareVersion? version,
    Map<String, dynamic>? parameters,
  }) {
    final uses47 = isPlaneContext
        ? planeUses47(version: version, parameters: parameters)
        : copterUses47(version: version, parameters: parameters);

    if (isPlaneContext && uses47) {
      return ApPlane47ParameterProfile.writeFromLegacy(
            legacyName,
            legacyCanonical,
          ) ??
          MapEntry(legacyName, legacyCanonical);
    }
    if (!isPlaneContext && uses47) {
      return ApCopter47ParameterProfile.writeFromLegacy(
            legacyName,
            legacyCanonical,
          ) ??
          MapEntry(legacyName, legacyCanonical);
    }
    return MapEntry(legacyName, legacyCanonical);
  }

  static double clampLandSpeedUi(double uiMs) =>
      uiMs.clamp(landSpeedUiMinMs, landSpeedUiMaxMs);

  static double _spinFirmwareToUi(double firmware) {
    if (firmware > 1.0 && firmware <= 100.0) return firmware / 100.0;
    return firmware;
  }

  static double _spinUiToFirmware(double ui) {
    if (ui > 1.0 && ui <= 100.0) return ui / 100.0;
    if (ui > 1.0) return ui / 100.0;
    return ui;
  }
}
