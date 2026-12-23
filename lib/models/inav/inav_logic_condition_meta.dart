/// INAV 逻辑条件（编程页）的操作符与操作数元数据。
///
/// **机械生成，勿手改。** 来源：官方配置器
/// `js/logicConditionOperators.js`（57 个操作符 / 7 个分组）与
/// `js/logicConditionOperantTypes.js`（8 种操作数类型，含飞行状态 50 项、
/// 飞行模式 17 项、航点 14 项字典）。
///
/// 重新生成：`node tool/gen_inav_logic_meta.js`
library;

/// 操作符的取值类型（官方 `output` 字段）。
enum InavLogicOutput { boolean, raw, none }

class InavLogicOperator {
  final int id;
  final String name;
  /// 官方 UI 的下拉分组名（Active / Comparison / RC Switch Check / ...）。
  final String group;
  final bool hasOperandA;
  final bool hasOperandB;
  final InavLogicOutput output;

  const InavLogicOperator({
    required this.id,
    required this.name,
    required this.group,
    required this.hasOperandA,
    required this.hasOperandB,
    required this.output,
  });

  bool get isBoolean => output == InavLogicOutput.boolean;
}

/// 操作数类型（官方 `OPERAND_TYPES`）。
class InavOperandType {
  final int id;
  final String name;
  /// value / range / dictionary
  final String kind;
  final int min;
  final int max;
  final int defaultValue;
  /// dictionary 类型的候选值（id -> 名称），其它类型为空。
  final Map<int, String> values;

  const InavOperandType({
    required this.id,
    required this.name,
    required this.kind,
    this.min = 0,
    this.max = 0,
    this.defaultValue = 0,
    this.values = const <int, String>{},
  });

  bool get isDictionary => kind == 'dictionary';
  bool get isRange => kind == 'range';
  bool get isPlainValue => kind == 'value';
}

/// 57 个操作符，顺序与官方下拉一致（分组小写升序，组内名称升序）。
const List<InavLogicOperator> inavLogicOperators = <InavLogicOperator>[
  InavLogicOperator(id: 0, name: 'True', group: 'Active', hasOperandA: false, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 51, name: 'Approx Equals (A ~ B)', group: 'Comparison', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 50, name: 'Delta (|A| >= B)', group: 'Comparison', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 1, name: 'Equal (A = B)', group: 'Comparison', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 2, name: 'Greater Than (A > B)', group: 'Comparison', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 3, name: 'Lower Than (A < B)', group: 'Comparison', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 44, name: 'Use Highest Value', group: 'Comparison', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.raw),
  InavLogicOperator(id: 43, name: 'Use Lowest Value', group: 'Comparison', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.raw),
  InavLogicOperator(id: 7, name: 'AND', group: 'Logic Switches', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 48, name: 'Delay', group: 'Logic Switches', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 47, name: 'Edge', group: 'Logic Switches', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 10, name: 'NAND', group: 'Logic Switches', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 11, name: 'NOR', group: 'Logic Switches', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 12, name: 'NOT', group: 'Logic Switches', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 8, name: 'OR', group: 'Logic Switches', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 13, name: 'Sticky', group: 'Logic Switches', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 49, name: 'Timer', group: 'Logic Switches', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 9, name: 'XOR', group: 'Logic Switches', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 14, name: 'Basic: Add', group: 'Maths', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.raw),
  InavLogicOperator(id: 17, name: 'Basic: Divide', group: 'Maths', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.raw),
  InavLogicOperator(id: 16, name: 'Basic: Multiply', group: 'Maths', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.raw),
  InavLogicOperator(id: 15, name: 'Basic: Subtract', group: 'Maths', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.raw),
  InavLogicOperator(id: 36, name: 'Map Input', group: 'Maths', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.raw),
  InavLogicOperator(id: 37, name: 'Map Output', group: 'Maths', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.raw),
  InavLogicOperator(id: 40, name: 'Modulo', group: 'Maths', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.raw),
  InavLogicOperator(id: 34, name: 'Trigonometry: Cosine', group: 'Maths', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.raw),
  InavLogicOperator(id: 33, name: 'Trigonometry: Sine', group: 'Maths', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.raw),
  InavLogicOperator(id: 35, name: 'Trigonometry: Tangent', group: 'Maths', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.raw),
  InavLogicOperator(id: 6, name: 'High', group: 'RC Switch Check', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 4, name: 'Low', group: 'RC Switch Check', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 5, name: 'Mid', group: 'RC Switch Check', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 53, name: 'Disable GPS Sensor Fix', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 45, name: 'Flight Axis Angle Override', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 46, name: 'Flight Axis Rate Override', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 55, name: 'Gimbal sensitivity', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 27, name: 'Invert Pitch', group: 'Set Flight Parameter', hasOperandA: false, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 26, name: 'Invert Roll', group: 'Set Flight Parameter', hasOperandA: false, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 28, name: 'Invert Yaw', group: 'Set Flight Parameter', hasOperandA: false, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 52, name: 'LED Pin PWM', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.raw),
  InavLogicOperator(id: 54, name: 'Mag calibration', group: 'Set Flight Parameter', hasOperandA: false, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 22, name: 'Override Arming Safety', group: 'Set Flight Parameter', hasOperandA: false, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 41, name: 'Override Loiter Radius', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 56, name: 'Override Minimum Ground Speed', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 38, name: 'Override RC Channel', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 29, name: 'Override Throttle', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 23, name: 'Override Throttle Scale', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 42, name: 'Set Control Profile', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 39, name: 'Set Heading Target', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.raw),
  InavLogicOperator(id: 21, name: 'Set IO Port', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.none),
  InavLogicOperator(id: 32, name: 'Set OSD Layout', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 30, name: 'Set VTx Band', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 31, name: 'Set VTx Channel', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 25, name: 'Set VTx Power Level', group: 'Set Flight Parameter', hasOperandA: true, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 24, name: 'Swap Roll & Yaw', group: 'Set Flight Parameter', hasOperandA: false, hasOperandB: false, output: InavLogicOutput.boolean),
  InavLogicOperator(id: 20, name: 'Decrease GVAR', group: 'Variables', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.none),
  InavLogicOperator(id: 19, name: 'Increase GVAR', group: 'Variables', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.none),
  InavLogicOperator(id: 18, name: 'Set GVAR', group: 'Variables', hasOperandA: true, hasOperandB: true, output: InavLogicOutput.none),
];

/// 8 种操作数类型。
const Map<int, InavOperandType> inavOperandTypes = <int, InavOperandType>{
  0: InavOperandType(id: 0, name: 'Value', kind: 'value', min: -1000000, max: 1000000, defaultValue: 0, values: <int, String>{}),
  1: InavOperandType(id: 1, name: 'Get RC Channel', kind: 'range', min: 1, max: 34, defaultValue: 1, values: <int, String>{}),
  2: InavOperandType(id: 2, name: 'Flight', kind: 'dictionary', min: 0, max: 0, defaultValue: 0, values: <int, String>{0: 'ARM timer [s]', 1: 'Home distance [m]', 2: 'Trip distance [m]', 3: 'RSSI', 4: 'Vbat [centi-Volt] [1V = 100]', 5: 'Cell voltage [centi-Volt] [1V = 100]', 6: 'Current [centi-Amp] [1A = 100]', 7: 'Current drawn [mAh]', 8: 'GPS Sats', 9: 'Ground speed [cm/s]', 10: '3D speed [cm/s]', 11: 'Air speed [cm/s]', 12: 'Altitude [cm]', 13: 'Vertical speed [cm/s]', 14: 'Throttle position [%]', 15: 'Roll [deg]', 16: 'Pitch [deg]', 17: 'Is Armed', 18: 'Is Autolaunch', 19: 'Is Controlling Altitude', 20: 'Is Controlling Position', 21: 'Is Emergency Landing', 22: 'Is RTH', 23: 'Is Landing', 24: 'Is Failsafe', 25: 'Stabilized Roll', 26: 'Stabilized Pitch', 27: 'Stabilized Yaw', 28: '3D home distance [m]', 29: 'Uplink LQ', 30: 'SNR', 31: 'GPS Valid Fix', 32: 'Loiter Radius [cm]', 33: 'Active Control Profile', 34: 'Battery cells', 35: 'AGL status [0/1]', 36: 'AGL [cm]', 37: 'Rangefinder [cm]', 38: 'Active Mixer Profile', 39: 'Mixer Transition Active', 40: 'Yaw [deg]', 41: 'FW Land State', 42: 'Active Battery Profile', 43: 'Flown Loiter Radius [m]', 44: 'Downlink LQ', 45: 'Uplink RSSI dBm', 46: 'Minimum Ground Speed [m/s]', 47: 'Horizontal Wind Speed [cm/s]', 48: 'Wind Direction [deg]', 49: 'Relative Wind Offset [deg]'}),
  3: InavOperandType(id: 3, name: 'Flight Mode', kind: 'dictionary', min: 0, max: 0, defaultValue: 0, values: <int, String>{0: 'Failsafe', 1: 'Manual', 2: 'RTH', 3: 'Position Hold', 4: 'Cruise', 5: 'Altitude Hold', 6: 'Angle', 7: 'Horizon', 8: 'Air', 9: 'USER 1', 10: 'USER 2', 11: 'Course Hold', 12: 'USER 3', 13: 'USER 4', 14: 'Acro', 15: 'Waypoint Mission', 16: 'Angle Hold'}),
  4: InavOperandType(id: 4, name: 'Logic Condition', kind: 'range', min: 0, max: 63, defaultValue: 0, values: <int, String>{}),
  5: InavOperandType(id: 5, name: 'Get Global Variable', kind: 'range', min: 0, max: 7, defaultValue: 0, values: <int, String>{}),
  6: InavOperandType(id: 6, name: 'Programming PID', kind: 'range', min: 0, max: 3, defaultValue: 0, values: <int, String>{}),
  7: InavOperandType(id: 7, name: 'Waypoints', kind: 'dictionary', min: 0, max: 0, defaultValue: 0, values: <int, String>{0: 'Is WP', 1: 'Current Waypoint Index', 2: 'Current Waypoint Action', 3: 'Next Waypoint Action', 4: 'Distance to next Waypoint [m]', 5: 'Distance from last Waypoint [m]', 6: 'Current WP has User Action 1', 7: 'Current WP has User Action 2', 8: 'Current WP has User Action 3', 9: 'Current WP has User Action 4', 10: 'Next WP has User Action 1', 11: 'Next WP has User Action 2', 12: 'Next WP has User Action 3', 13: 'Next WP has User Action 4'}),
};

/// 按 id 取操作符；不存在返回 null。
InavLogicOperator? inavLogicOperatorById(int id) {
  for (final op in inavLogicOperators) {
    if (op.id == id) return op;
  }
  return null;
}

/// 按 id 取操作数类型；不存在返回 null。
InavOperandType? inavOperandTypeById(int id) => inavOperandTypes[id];
