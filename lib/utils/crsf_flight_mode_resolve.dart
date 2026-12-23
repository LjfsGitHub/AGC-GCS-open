import '../protocol/mavlink_data_decoder.dart';

/// ArduPilot CRSF 0x21 飞行模式为短字符串（常见 4 字符，如 STAB/ALTH/LOIT）。
/// 参考 ArduPilot `Mode::name4()` 与 OpenTX 16 字节字段。

const Map<String, String> _crsfFlightModeAliases = {
  'STAB': 'STABILIZE',
  'STABILIZE': 'STABILIZE',
  'MANU': 'MANUAL',
  'MANUAL': 'MANUAL',
  'ACRO': 'ACRO',
  'ALTH': 'ALT_HOLD',
  'ALT HOLD': 'ALT_HOLD',
  'ALT_HOLD': 'ALT_HOLD',
  'AUTO': 'AUTO',
  'ARTL': 'RTL',
  'GUID': 'GUIDED',
  'GNGP': 'GUIDED_NOGPS',
  'LOIT': 'LOITER',
  'PHLD': 'POSHOLD',
  'POSH': 'POSHOLD',
  'FHLD': 'POSHOLD',
  'RTL': 'RTL',
  'SRTL': 'SMART_RTL',
  'TRTL': 'SMART_RTL',
  'CIRC': 'CIRCLE',
  'LAND': 'LAND',
  'ATUN': 'AUTOTUNE',
  'BRAK': 'BRAKE',
  'DRIF': 'DRIFT',
  'FLIP': 'FLIP',
  'SPRT': 'SPORT',
  'THRW': 'THROW',
  'SYSI': 'INITIALIZING',
  'AVOI': 'AVOID_ADSB',
  'FOLL': 'FOLLOW',
  'ZIGZ': 'ZIGZAG',
  'AROT': 'AUTOROTATE',
  'FBWA': 'FBWA',
  'FBWB': 'FBWB',
  'CRUI': 'CRUISE',
  'CRSE': 'CRUISE',
  'CRUISE': 'CRUISE',
  'TKOF': 'TAKEOFF',
  'TRNG': 'TRAINING',
  'TRAIN': 'TRAINING',
  'QSTB': 'QSTABILIZE',
  'QHOV': 'QHOVER',
  'QLOI': 'QLOITER',
  'QLND': 'QLAND',
  'QRTL': 'QRTL',
  'QACO': 'QACRO',
  'QATN': 'QAUTOTUNE',
  'THRM': 'THERMAL',
  'HOLD': 'HOLD',
  'STEE': 'STEERING',
  'STEER': 'STEERING',
  'DOCK': 'DOCK',
  'SIMP': 'SIMPLE',
  // Betaflight / iNav 等可能出现的字符串
  'AIR': 'ANGLE',
  'ANGL': 'ANGLE',
  'HOR': 'HORIZON',
  'HORI': 'HORIZON',
  'HORIZON': 'HORIZON',
};

String normalizeCrsfFlightModeRaw(String raw) {
  return raw.replaceAll('\u0000', '').trim();
}

/// 将 CRSF 飞行模式字符串规范化为 UI 使用的模式名（大写英文）。
String resolveCrsfFlightModeLabel(String raw) {
  final trimmed = normalizeCrsfFlightModeRaw(raw);
  if (trimmed.isEmpty) return '';
  final upper = trimmed.toUpperCase();
  return _crsfFlightModeAliases[upper] ?? upper;
}

FlyMode? resolveCrsfFlyMode(String raw) {
  final label = resolveCrsfFlightModeLabel(raw);
  if (label.isEmpty) return null;
  switch (label) {
    case 'MANUAL':
      return FlyMode.MANUAL;
    case 'CIRCLE':
      return FlyMode.CIRCLE;
    case 'STABILIZE':
      return FlyMode.STABILIZE;
    case 'TRAINING':
      return FlyMode.TRAINING;
    case 'ACRO':
      return FlyMode.ACRO;
    case 'FBWA':
      return FlyMode.FBWA;
    case 'FBWB':
      return FlyMode.FBWB;
    case 'CRUISE':
      return FlyMode.CRUISE;
    case 'AUTOTUNE':
      return FlyMode.AUTOTUNE;
    case 'AUTO':
    case 'MISSION':
      return FlyMode.MISSION;
    case 'RTL':
    case 'SMART_RTL':
    case 'RTH':
      return FlyMode.RTH;
    case 'LOITER':
      return FlyMode.LOITER;
    case 'GUIDED':
    case 'GUIDED_NOGPS':
      return FlyMode.GUIDED;
    case 'INITIALIZING':
      return FlyMode.INITIALIZING;
    case 'QSTABILIZE':
      return FlyMode.QSTABILIZE;
    case 'QHOVER':
      return FlyMode.QHOVER;
    case 'QLOITER':
      return FlyMode.QLOITER;
    case 'QLAND':
      return FlyMode.QLAND;
    case 'QRTL':
      return FlyMode.QRTL;
    case 'QAUTOTUNE':
      return FlyMode.QAUTOTUNE;
    case 'QACRO':
      return FlyMode.QACRO;
    case 'THERMAL':
      return FlyMode.THERMAL;
    case 'ANGLE':
      return FlyMode.ANGLE;
    case 'HORIZON':
      return FlyMode.HORIZON;
    case 'ALT_HOLD':
    case 'ALTHOLD':
      return FlyMode.ALTHOLD;
    case 'POSHOLD':
    case 'HOLD':
      return FlyMode.HOLD;
    case 'TAKEOFF':
      return FlyMode.TAKEOFF;
    case 'LAND':
      return FlyMode.LAND;
    case 'AVOID_ADSB':
    case 'AUTONOMOUS':
      return FlyMode.AUTONOMOUS;
    case 'BRAKE':
      return null;
    case 'FAILSAFE':
      return FlyMode.FAILSAFE;
    default:
      return null;
  }
}
