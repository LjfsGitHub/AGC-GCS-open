class InavMiscV2 {
  final int midrc; // i16
  final int minthrottle; // u16
  final int maxthrottle; // u16
  final int mincommand; // u16
  final int failsafeThrottle; // u16

  const InavMiscV2({
    required this.midrc,
    required this.minthrottle,
    required this.maxthrottle,
    required this.mincommand,
    required this.failsafeThrottle,
  });
}

class Inav3dConfig {
  final int deadbandLow; // u16
  final int deadbandHigh; // u16
  final int neutral; // u16

  const Inav3dConfig({
    required this.deadbandLow,
    required this.deadbandHigh,
    required this.neutral,
  });
}

class InavMixerConfigV2 {
  final int yawMotorDirection; // i8
  final int yawJumpPreventionLimit; // u8
  final int motorStopOnLow; // u8
  final int platformType; // i8 (see INAV PLATFORM enum)
  final int hasFlaps; // i8/bool
  final int appliedMixerPreset; // i16
  final int numberOfMotors; // i8
  final int numberOfServos; // i8

  const InavMixerConfigV2({
    required this.yawMotorDirection,
    required this.yawJumpPreventionLimit,
    required this.motorStopOnLow,
    required this.platformType,
    required this.hasFlaps,
    required this.appliedMixerPreset,
    required this.numberOfMotors,
    required this.numberOfServos,
  });
}

class InavServoConfigEntry {
  final int min; // i16 (range 500..2500 typical)
  final int max; // i16
  final int middle; // i16
  final int rate; // i8 (negative means reversed)

  const InavServoConfigEntry({
    required this.min,
    required this.max,
    required this.middle,
    required this.rate,
  });

  int get absRate => rate.abs();
  bool get reversed => rate < 0;

  InavServoConfigEntry copyWith({int? min, int? max, int? middle, int? rate}) {
    return InavServoConfigEntry(
      min: min ?? this.min,
      max: max ?? this.max,
      middle: middle ?? this.middle,
      rate: rate ?? this.rate,
    );
  }
}
