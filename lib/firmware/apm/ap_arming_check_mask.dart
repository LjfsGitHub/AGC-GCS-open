/// ArduPilot pre-arm check bit masks shared by [ARMING_CHECK] (4.6−) and
/// [ARMING_SKIPCHK] (4.7+). Bit *values* align between both parameters; only
/// polarity differs (run vs skip).
abstract final class ApArmingCheckMask {
  static const int all = 1;
  static const int baro = 2;
  static const int compass = 4;
  static const int gps = 8;
  static const int ins = 16;
  static const int parameters = 32;
  static const int rc = 64;
  static const int voltage = 128;
  static const int battery = 256;
  static const int airspeed = 512;
  static const int logging = 1024;
  static const int hardwareSwitch = 2048;
  static const int gpsConfig = 4096;
  static const int system = 8192;
  static const int mission = 16384;
  static const int rangefinder = 32768;
  static const int camera = 65536;
  static const int auxAuth = 131072;
  static const int fft = 262144;

  /// All standard item bits (excludes [all]).
  static const int standardItemsMask = baro |
      compass |
      gps |
      ins |
      parameters |
      rc |
      voltage |
      battery |
      airspeed |
      logging |
      hardwareSwitch |
      gpsConfig |
      system |
      mission |
      rangefinder |
      camera |
      auxAuth |
      fft;

  /// FC value: skip every non-mandatory check (bench only).
  static const int skipAllNonMandatory = -1;

  /// UI / [ARMING_CHECK] semantics: check enabled for [bitMask]?
  static bool isCheckEnabled(int enableView, int bitMask) {
    if (bitMask == all) {
      return (enableView & all) != 0 ||
          (enableView & standardItemsMask) == standardItemsMask;
    }
    if ((enableView & all) != 0) return true;
    if (enableView == 0) return false;
    return (enableView & bitMask) != 0;
  }

  /// Converts [ARMING_SKIPCHK] from the FC into 4.6-style enable view for UI.
  static int enableViewFromSkipMask(int skipMask) {
    if (skipMask == skipAllNonMandatory) return 0;
    if (skipMask == 0) return all;
    var enabled = 0;
    for (final bit in _standardBits) {
      if ((skipMask & bit) == 0) enabled |= bit;
    }
    if ((enabled & standardItemsMask) == standardItemsMask) return all;
    return enabled;
  }

  /// Converts UI enable view to [ARMING_SKIPCHK], preserving unknown skip bits.
  static int skipMaskFromEnableView(
    int enableView, {
    required int currentSkipMask,
  }) {
    if ((enableView & all) != 0 ||
        (enableView & standardItemsMask) == standardItemsMask) {
      return _preserveUnknownOnly(currentSkipMask);
    }
    if (enableView == 0) return skipAllNonMandatory;

    var baseSkip = currentSkipMask;
    if (baseSkip == skipAllNonMandatory) {
      baseSkip = standardItemsMask;
    }
    final unknown = baseSkip & ~standardItemsMask;
    final enabledKnown = enableView & standardItemsMask;
    return unknown | (standardItemsMask & ~enabledKnown);
  }

  static int _preserveUnknownOnly(int skipMask) {
    if (skipMask == skipAllNonMandatory) return 0;
    return skipMask & ~standardItemsMask;
  }

  /// Resolves 4.6-style enable view from connected FC parameters.
  static int? enableViewFromParameters(Map<String, dynamic> parameters) {
    int? read(String name) {
      try {
        final key = parameters.keys.firstWhere(
          (k) => k.toString().toUpperCase() == name.toUpperCase(),
        );
        return parameters[key]?.toInt();
      } catch (_) {
        return null;
      }
    }

    final check = read('ARMING_CHECK');
    if (check != null) return check;
    final skip = read('ARMING_SKIPCHK');
    if (skip != null) return enableViewFromSkipMask(skip);
    return null;
  }

  /// Preset / legacy [ARMING_CHECK] → 4.7 [ARMING_SKIPCHK] write pair.
  static MapEntry<String, double>? legacyArmingCheckToSkip(double armingCheck) {
    final v = armingCheck.toInt();
    if (v == 1 || (v & all) != 0) {
      return const MapEntry('ARMING_SKIPCHK', 0);
    }
    if (v == 0) {
      return MapEntry('ARMING_SKIPCHK', skipAllNonMandatory.toDouble());
    }
    final enabled = v & standardItemsMask;
    final skip = standardItemsMask & ~enabled;
    return MapEntry('ARMING_SKIPCHK', skip.toDouble());
  }

  static const List<int> _standardBits = [
    baro,
    compass,
    gps,
    ins,
    parameters,
    rc,
    voltage,
    battery,
    airspeed,
    logging,
    hardwareSwitch,
    gpsConfig,
    system,
    mission,
    rangefinder,
    camera,
    auxAuth,
    fft,
  ];
}
