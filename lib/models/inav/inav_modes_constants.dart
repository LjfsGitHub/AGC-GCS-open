/// INAV mode names and categories, ported from flightModes.js and auxiliary.js

const Map<int, String> _idToName = {
  0: 'ARM',
  1: 'ANGLE',
  2: 'HORIZON',
  3: 'NAV ALTHOLD',
  5: 'HEADING HOLD',
  6: 'HEADFREE',
  7: 'HEADADJ',
  8: 'CAMSTAB',
  10: 'NAV RTH',
  11: 'NAV POSHOLD',
  12: 'MANUAL',
  13: 'BEEPER',
  15: 'LEDS OFF',
  16: 'LIGHTS',
  19: 'OSD OFF',
  20: 'TELEMETRY',
  21: 'AUTO TUNE',
  26: 'BLACKBOX',
  27: 'FAILSAFE',
  28: 'NAV WP',
  29: 'AIR MODE',
  30: 'HOME RESET',
  31: 'GCS NAV',
  32: 'FPV ANGLE MIX',
  33: 'SURFACE',
  34: 'FLAPERON',
  35: 'TURN ASSIST',
  36: 'NAV LAUNCH',
  37: 'SERVO AUTOTRIM',
  38: 'KILLSWITCH',
  39: 'CAMERA CONTROL 1',
  40: 'CAMERA CONTROL 2',
  41: 'CAMERA CONTROL 3',
  42: 'OSD ALT 1',
  43: 'OSD ALT 2',
  44: 'OSD ALT 3',
  45: 'NAV COURSE HOLD',
  46: 'MC BRAKING',
  47: 'USER1',
  48: 'USER2',
  49: 'LOITER CHANGE',
  50: 'MSP RC OVERRIDE',
  51: 'PREARM',
  52: 'TURTLE',
  53: 'NAV CRUISE',
  54: 'AUTO LEVEL TRIM',
  55: 'WP PLANNER',
  56: 'SOARING',
  57: 'USER3',
  58: 'USER4',
  59: 'MISSION CHANGE',
  60: 'BEEPER MUTE',
  61: 'MULTI FUNCTION',
  62: 'MIXER PROFILE 2',
  63: 'MIXER TRANSITION',
  64: 'ANGLE HOLD',
  65: 'GIMBAL LEVEL TILT',
  66: 'GIMBAL LEVEL ROLL',
  67: 'GIMBAL CENTER',
  68: 'GIMBAL HEADTRACKER',
};

/// Category name -> list of mode names (boxName) in display order
const Map<String, List<String>> modeSections = {
  'Arming': ['ARM', 'PREARM'],
  'Flight Modes': ['ANGLE', 'HORIZON', 'MANUAL', 'ANGLE HOLD'],
  'Navigation Modes': [
    'NAV COURSE HOLD',
    'NAV CRUISE',
    'NAV POSHOLD',
    'NAV RTH',
    'NAV WP',
    'GCS NAV'
  ],
  'Flight Mode Modifiers': [
    'NAV ALTHOLD',
    'HEADING HOLD',
    'AIR MODE',
    'SOARING',
    'SURFACE',
    'TURN ASSIST'
  ],
  'Fixed Wing': [
    'AUTO TUNE',
    'SERVO AUTOTRIM',
    'AUTO LEVEL TRIM',
    'NAV LAUNCH',
    'LOITER CHANGE',
    'FLAPERON'
  ],
  'Multi-rotor': [
    'FPV ANGLE MIX',
    'TURTLE',
    'MC BRAKING',
    'HEADFREE',
    'HEADADJ'
  ],
  'OSD Modes': ['OSD OFF', 'OSD ALT 1', 'OSD ALT 2', 'OSD ALT 3'],
  'FPV Camera Modes': [
    'CAMSTAB',
    'CAMERA CONTROL 1',
    'CAMERA CONTROL 2',
    'CAMERA CONTROL 3'
  ],
  'VTOL': ['MIXER PROFILE 2', 'MIXER TRANSITION'],
  'Beeper': ['BEEPER', 'BEEPER MUTE'],
  'Gimbal': [
    'GIMBAL LEVEL TILT',
    'GIMBAL LEVEL ROLL',
    'GIMBAL HEADTRACKER',
    'GIMBAL CENTER'
  ],
  'Misc Modes': [
    'LEDS OFF',
    'LIGHTS',
    'HOME RESET',
    'WP PLANNER',
    'MISSION CHANGE',
    'BLACKBOX',
    'FAILSAFE',
    'KILLSWITCH',
    'TELEMETRY',
    'MSP RC OVERRIDE',
    'USER1',
    'USER2',
    'USER3',
    'USER4',
  ],
};

String inavModeName(int id) => _idToName[id] ?? 'ID$id';

/// Reverse: mode name -> id (first match)
int? inavModeIdFromName(String name) {
  for (final e in _idToName.entries) {
    if (e.value == name) return e.key;
  }
  return null;
}
