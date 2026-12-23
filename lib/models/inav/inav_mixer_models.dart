import 'dart:math' as math;

/// Ported from INAV Configurator `motorMixRule.js` / `servoMixRule.js`.
///
/// MSP representation stores each axis as u16 in range [0..4000] where:
///   value = (u16 / 1000.0) - 2.0
class InavMotorMixRule {
  final double throttle;
  final double roll;
  final double pitch;
  final double yaw;

  const InavMotorMixRule({
    required this.throttle,
    required this.roll,
    required this.pitch,
    required this.yaw,
  });

  bool get isUsed => throttle != 0.0;

  InavMotorMixRule copyWith(
      {double? throttle, double? roll, double? pitch, double? yaw}) {
    return InavMotorMixRule(
      throttle: throttle ?? this.throttle,
      roll: roll ?? this.roll,
      pitch: pitch ?? this.pitch,
      yaw: yaw ?? this.yaw,
    );
  }

  static double _fromMspU16(int v) {
    // INAV: Math.round(((u16 / 1000) - 2) * 1000) / 1000
    final raw = (v / 1000.0) - 2.0;
    return (raw * 1000).roundToDouble() / 1000.0;
  }

  static int _toMspU16(double v) {
    final clamped = math.min(2.0, math.max(-2.0, v));
    return ((clamped + 2.0) * 1000.0).round().clamp(0, 0xFFFF);
  }

  factory InavMotorMixRule.fromMsp(
      {required int throttleU16,
      required int rollU16,
      required int pitchU16,
      required int yawU16}) {
    return InavMotorMixRule(
      throttle: _fromMspU16(throttleU16),
      roll: _fromMspU16(rollU16),
      pitch: _fromMspU16(pitchU16),
      yaw: _fromMspU16(yawU16),
    );
  }

  int get throttleU16 => _toMspU16(throttle);
  int get rollU16 => _toMspU16(roll);
  int get pitchU16 => _toMspU16(pitch);
  int get yawU16 => _toMspU16(yaw);
}

class InavServoMixRule {
  final int target; // u8
  final int input; // u8
  final int rate; // i16
  final int speed; // u8
  final int conditionId; // i8 (-1 means none)

  const InavServoMixRule({
    required this.target,
    required this.input,
    required this.rate,
    required this.speed,
    required this.conditionId,
  });

  bool get isUsed => rate != 0;

  InavServoMixRule copyWith(
      {int? target, int? input, int? rate, int? speed, int? conditionId}) {
    return InavServoMixRule(
      target: target ?? this.target,
      input: input ?? this.input,
      rate: rate ?? this.rate,
      speed: speed ?? this.speed,
      conditionId: conditionId ?? this.conditionId,
    );
  }
}

class InavLogicCondition {
  final bool enabled; // bool -> u8 on wire
  final int activatorId; // i8
  final int operation; // u8
  final int operandAType; // u8
  final int operandAValue; // i32
  final int operandBType; // u8
  final int operandBValue; // i32
  final int flags; // i8

  const InavLogicCondition({
    required this.enabled,
    required this.activatorId,
    required this.operation,
    required this.operandAType,
    required this.operandAValue,
    required this.operandBType,
    required this.operandBValue,
    required this.flags,
  });

  InavLogicCondition copyWith({
    bool? enabled,
    int? activatorId,
    int? operation,
    int? operandAType,
    int? operandAValue,
    int? operandBType,
    int? operandBValue,
    int? flags,
  }) {
    return InavLogicCondition(
      enabled: enabled ?? this.enabled,
      activatorId: activatorId ?? this.activatorId,
      operation: operation ?? this.operation,
      operandAType: operandAType ?? this.operandAType,
      operandAValue: operandAValue ?? this.operandAValue,
      operandBType: operandBType ?? this.operandBType,
      operandBValue: operandBValue ?? this.operandBValue,
      flags: flags ?? this.flags,
    );
  }
}

/// Ported from INAV Configurator `FC.getServoMixInputNames()` (`js/fc.js`).
const List<String> inavServoMixInputNames = <String>[
  'Stabilized Roll', // 0
  'Stabilized Pitch', // 1
  'Stabilized Yaw', // 2
  'Stabilized Throttle', // 3
  'RC Roll', // 4
  'RC Pitch', // 5
  'RC Yaw', // 6
  'RC Throttle', // 7
  'RC Channel 5', // 8
  'RC Channel 6', // 9
  'RC Channel 7', // 10
  'RC Channel 8', // 11
  'Gimbal Pitch', // 12
  'Gimbal Roll', // 13
  'Flaperon Mode', // 14
  'RC Channel 9', // 15
  'RC Channel 10', // 16
  'RC Channel 11', // 17
  'RC Channel 12', // 18
  'RC Channel 13', // 19
  'RC Channel 14', // 20
  'RC Channel 15', // 21
  'RC Channel 16', // 22
  'Stabilized Roll+', // 23
  'Stabilized Roll-', // 24
  'Stabilized Pitch+', // 25
  'Stabilized Pitch-', // 26
  'Stabilized Yaw+', // 27
  'Stabilized Yaw-', // 28
  'Fixed Value', // 29（官方 fc.js:950）
  'GVAR 0', // 30
  'GVAR 1', // 31
  'GVAR 2', // 32
  'GVAR 3', // 33
  'GVAR 4', // 34
  'GVAR 5', // 35
  'GVAR 6', // 36
  'GVAR 7', // 37
  'Mixer Transition', // 38
  'Head Tracker Pan', // 39
  'Head Tracker Tilt', // 40
  'Head Tracker Roll', // 41
  'RC Channel 17', // 42
  'RC Channel 18', // 43
  'RC Channel 19', // 44
  'RC Channel 20', // 45
  'RC Channel 21', // 46
  'RC Channel 22', // 47
  'RC Channel 23', // 48
  'RC Channel 24', // 49
  'RC Channel 25', // 50
  'RC Channel 26', // 51
  'RC Channel 27', // 52
  'RC Channel 28', // 53
  'RC Channel 29', // 54
  'RC Channel 30', // 55
  'RC Channel 31', // 56
  'RC Channel 32', // 57
  'RC Channel 33', // 58
  'RC Channel 34', // 59
];
