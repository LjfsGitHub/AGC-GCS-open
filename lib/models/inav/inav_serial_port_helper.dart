/// Ported from INAV Configurator `js/serialPortHelper.js`.
///
/// This helper provides:
/// - function name <-> bit index mapping (serial function mask)
/// - rules grouped by UI column (data/rx/sensors/telemetry/peripherals)
/// - per-group baud lists + default baud selection
library;

import '../../utils/app_text.dart';
import 'inav_serial_port.dart';

class InavSerialPortRule {
  final String name;
  final List<String> groups;
  final int? defaultBaud; // null => use group default
  final bool isUnique;

  const InavSerialPortRule({
    required this.name,
    required this.groups,
    this.defaultBaud,
    this.isUnique = false,
  });
}

/// INAV serialPortHelper.rules (names only; displayName is i18n-driven in web UI).
const List<InavSerialPortRule> inavSerialPortRules = <InavSerialPortRule>[
  InavSerialPortRule(name: 'MSP', groups: ['data']),
  InavSerialPortRule(
      name: 'GPS', groups: ['sensors'], defaultBaud: 115200, isUnique: true),
  InavSerialPortRule(name: 'TELEMETRY_FRSKY', groups: ['telemetry']),
  InavSerialPortRule(name: 'TELEMETRY_HOTT', groups: ['telemetry']),
  InavSerialPortRule(name: 'TELEMETRY_SMARTPORT', groups: ['telemetry']),
  InavSerialPortRule(name: 'TELEMETRY_LTM', groups: ['telemetry']),
  InavSerialPortRule(name: 'RX_SERIAL', groups: ['rx'], isUnique: true),
  InavSerialPortRule(name: 'BLACKBOX', groups: ['peripherals']),
  InavSerialPortRule(name: 'TELEMETRY_MAVLINK', groups: ['telemetry']),
  InavSerialPortRule(name: 'TELEMETRY_IBUS', groups: ['telemetry']),
  InavSerialPortRule(name: 'RANGEFINDER', groups: ['sensors'], isUnique: true),
  InavSerialPortRule(name: 'GSM_SMS', groups: ['telemetry']),
  InavSerialPortRule(name: 'RUNCAM_DEVICE_CONTROL', groups: ['peripherals']),
  InavSerialPortRule(
      name: 'TBS_SMARTAUDIO', groups: ['peripherals'], isUnique: true),
  InavSerialPortRule(
      name: 'IRC_TRAMP', groups: ['peripherals'], isUnique: true),
  InavSerialPortRule(name: 'VTX_FFPV', groups: ['peripherals'], isUnique: true),
  InavSerialPortRule(
      name: 'ESC',
      groups: ['peripherals'],
      defaultBaud: 115200,
      isUnique: true),
  InavSerialPortRule(name: 'OPFLOW', groups: ['sensors'], isUnique: true),
  InavSerialPortRule(
      name: 'FRSKY_OSD',
      groups: ['peripherals'],
      defaultBaud: 250000,
      isUnique: true),
  InavSerialPortRule(
      name: 'DJI_FPV',
      groups: ['peripherals'],
      defaultBaud: 115200,
      isUnique: true),
  InavSerialPortRule(
      name: 'MSP_DISPLAYPORT', groups: ['peripherals'], isUnique: true),
  InavSerialPortRule(
      name: 'SMARTPORT_MASTER', groups: ['peripherals'], defaultBaud: 57600),
  InavSerialPortRule(
      name: 'SBUS_OUTPUT', groups: ['peripherals'], defaultBaud: 115200),
  InavSerialPortRule(
      name: 'GIMBAL', groups: ['peripherals'], defaultBaud: 115200),
  InavSerialPortRule(
      name: 'HEADTRACKER', groups: ['peripherals'], defaultBaud: 115200),
];

/// INAV serialPortHelper.functionIDs (function name -> bit index).
const Map<String, int> inavSerialFunctionBit = <String, int>{
  'MSP': 0,
  'GPS': 1,
  'TELEMETRY_FRSKY': 2,
  'TELEMETRY_HOTT': 3,
  'TELEMETRY_LTM': 4,
  'TELEMETRY_SMARTPORT': 5,
  'RX_SERIAL': 6,
  'BLACKBOX': 7,
  'TELEMETRY_MAVLINK': 8,
  'TELEMETRY_IBUS': 9,
  'RUNCAM_DEVICE_CONTROL': 10,
  'TBS_SMARTAUDIO': 11,
  'IRC_TRAMP': 12,
  'OPFLOW': 14,
  'LOG': 15,
  'RANGEFINDER': 16,
  'VTX_FFPV': 17,
  'ESC': 18,
  'GSM_SMS': 19,
  'FRSKY_OSD': 20,
  'DJI_FPV': 21,
  'SBUS_OUTPUT': 22,
  'SMARTPORT_MASTER': 23,
  'MSP_DISPLAYPORT': 25,
  'GIMBAL': 26,
  'HEADTRACKER': 27,
};

bool inavMaskHas(int mask, String functionName) {
  final bit = inavSerialFunctionBit[functionName];
  if (bit == null) return false;
  return ((mask >> bit) & 1) != 0;
}

int inavMaskSet(int mask, String functionName, bool enabled) {
  final bit = inavSerialFunctionBit[functionName];
  if (bit == null) return mask;
  final flag = 1 << bit;
  return enabled ? (mask | flag) : (mask & ~flag);
}

List<String> inavFunctionsFromMask(int mask) {
  final out = <String>[];
  for (final e in inavSerialFunctionBit.entries) {
    if (inavMaskHas(mask, e.key)) out.add(e.key);
  }
  return out;
}

String? inavFirstFunctionInGroupFromMask(int mask, String group) {
  for (final r in inavSerialPortRules) {
    if (!r.groups.contains(group)) continue;
    if (inavMaskHas(mask, r.name)) return r.name;
  }
  return null;
}

InavSerialPortRule? inavRuleByName(String name) {
  for (final r in inavSerialPortRules) {
    if (r.name == name) return r;
  }
  return null;
}

List<InavSerialPortRule> inavRulesForGroup(String group) => inavSerialPortRules
    .where((r) => r.groups.contains(group))
    .toList(growable: false);

/// 官方 `serialPortHelper.js:223-233`：下拉/复选显示的不是枚举名，而是
/// i18n `portsFunction_<NAME>`（见 `locale/en/messages.json` 与
/// `locale/zh_CN/messages.json`）。这里按官方两张表逐条对齐。
String inavSerialFunctionLabel(String name) {
  const labels = <String, List<String>>{
    // name: [zh_CN, en]
    'MSP': ['MSP', 'MSP'],
    'GPS': ['GPS', 'GPS'],
    'RANGEFINDER': ['测距仪', 'Rangefinder'],
    'OPFLOW': ['光流计', 'Optic flow'],
    'ESC': ['ESC output/telemetry', 'ESC output/telemetry'],
    'TELEMETRY_FRSKY': ['FrSky', 'FrSky'],
    'TELEMETRY_HOTT': ['HoTT', 'HoTT'],
    'TELEMETRY_LTM': ['LTM', 'LTM'],
    'TELEMETRY_MAVLINK': ['MAVLink', 'MAVLink'],
    'TELEMETRY_IBUS': ['IBUS', 'IBUS'],
    'GSM_SMS': ['GSM SMS', 'GSM SMS'],
    'TELEMETRY_SMARTPORT': ['SmartPort', 'SmartPort'],
    'SMARTPORT_MASTER': ['SmartPort Master', 'SmartPort Master'],
    'RX_SERIAL': ['串行数字接收机', 'Serial RX'],
    'BLACKBOX': ['黑匣子', 'Blackbox'],
    'RUNCAM_DEVICE_CONTROL': ['RunCam Device', 'RunCam Device'],
    'TBS_SMARTAUDIO': ['TBS SmartAudio', 'TBS SmartAudio'],
    'IRC_TRAMP': ['IRC Tramp', 'IRC Tramp'],
    'VTX_FFPV': ['FuriousFPV Vtx', 'FuriousFPV Vtx'],
    'FRSKY_OSD': ['FrSky OSD', 'FrSky OSD'],
    'DJI_FPV': ['DJI FPV VTX', 'DJI FPV VTX'],
    'MSP_DISPLAYPORT': ['MSP DisplayPort', 'MSP DisplayPort'],
    'SBUS_OUTPUT': ['SBus Output', 'SBus Output'],
    'GIMBAL': ['Serial Gimbal', 'Serial Gimbal'],
    'HEADTRACKER': ['Serial Headtracker', 'Serial Headtracker'],
    'LOG': ['日志', 'Log'], // 无 rule，仅 1<<15 位；官方无 portsFunction_LOG
  };
  final pair = labels[name];
  if (pair == null) return name; // 未知功能位回落枚举名，避免空白
  return AppText.tr(pair[0], pair[1]);
}

/// 官方 `ports.js:193-213`：某个功能被勾选/选中后，如果它的 rule 带
/// `isUnique`，就**清掉同一行其它所有列**的功能（复选与下拉都清）。
///
/// 注意官方连 `MSP` 一起清 —— 它遍历的是本行全部 `input[type=checkbox]`
/// 与 `.function-select`，只保留当前 `functionName`。
int inavMaskWithOnlyUnique(int mask, String functionName) {
  var next = mask;
  for (final r in inavSerialPortRules) {
    if (r.name == functionName) continue;
    next = inavMaskSet(next, r.name, false);
  }
  return inavMaskSet(next, functionName, true);
}

/// 该功能是否为「本行互斥」项（官方 rule.isUnique）。
bool inavSerialFunctionIsUnique(String name) =>
    inavRuleByName(name)?.isUnique ?? false;

/// INAV serialPortHelper.bauds
const List<int> inavBaudsSensor = <int>[
  9600,
  19200,
  38400,
  57600,
  115200,
  230400
];
const List<int> inavBaudsMsp = <int>[
  2400,
  4800,
  9600,
  19200,
  38400,
  57600,
  115200,
  230400
];
const List<int> inavBaudsTelemetry = <int>[
  0,
  1200,
  2400,
  4800,
  9600,
  19200,
  38400,
  57600,
  115200,
  230400,
  460800
];
const List<int> inavBaudsPeripheral = <int>[
  19200,
  38400,
  57600,
  115200,
  230400,
  250000
];

String inavSerialPortName(int identifier) {
  // INAV serialPortHelper.identifierToName (+ fallback)
  const map = <int, String>{
    0: 'UART1',
    1: 'UART2',
    2: 'UART3',
    3: 'UART4',
    4: 'UART5',
    5: 'UART6',
    6: 'UART7',
    7: 'UART8',
    20: 'USB VCP',
    30: 'SOFTSERIAL1',
    31: 'SOFTSERIAL2',
  };
  return map[identifier] ?? 'UART${identifier + 1}';
}

/// 官方 `serialPortHelper.set(port, 'GPS', baud)`（`js/serialPortHelper.js:348-367`）
/// 的纯函数版本：
/// * 先 `clearByFunction('GPS')` —— **所有**端口的 GPS 位清零；
/// * 目标端口 `functions = ['GPS']` —— 整组替换（会清掉它原有的其它功能）；
/// * 目标端口 `sensors_baudrate = baud`。
List<InavSerialPort> inavPortsWithGps(
  List<InavSerialPort> ports, {
  required int portId,
  required int baud,
}) {
  return [
    for (final p in ports)
      if (p.identifier == portId)
        p.copyWith(
          functionMask: inavMaskSet(0, 'GPS', true),
          sensorsBaud: baud,
        )
      else if (inavMaskHas(p.functionMask, 'GPS'))
        p.copyWith(functionMask: inavMaskSet(p.functionMask, 'GPS', false))
      else
        p,
  ];
}

int inavDefaultBaudForGroup(
    {required String group, InavSerialPortRule? selectedRule}) {
  if (selectedRule?.defaultBaud != null) return selectedRule!.defaultBaud!;
  // INAV ports.js: telemetry defaults to AUTO, others to 115200
  if (group == 'telemetry') return 0;
  return 115200;
}
