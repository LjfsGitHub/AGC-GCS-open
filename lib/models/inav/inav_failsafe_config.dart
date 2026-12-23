class InavFailsafeConfig {
  final int failsafeDelay;
  final int failsafeOffDelay;
  final int failsafeThrottle;
  final int failsafeKillSwitch;
  final int failsafeThrottleLowDelay;
  final int failsafeProcedure; // 0 land,1 drop,2 rth,3 nothing (INAV)
  final int failsafeRecoveryDelay;
  final int failsafeFwRollAngle;
  final int failsafeFwPitchAngle;
  final int failsafeFwYawRate;
  final int failsafeStickMotionThreshold;
  final int failsafeMinDistance;
  final int failsafeMinDistanceProcedure;

  const InavFailsafeConfig({
    required this.failsafeDelay,
    required this.failsafeOffDelay,
    required this.failsafeThrottle,
    required this.failsafeKillSwitch,
    required this.failsafeThrottleLowDelay,
    required this.failsafeProcedure,
    required this.failsafeRecoveryDelay,
    required this.failsafeFwRollAngle,
    required this.failsafeFwPitchAngle,
    required this.failsafeFwYawRate,
    required this.failsafeStickMotionThreshold,
    required this.failsafeMinDistance,
    required this.failsafeMinDistanceProcedure,
  });

  InavFailsafeConfig copyWith({
    int? failsafeDelay,
    int? failsafeOffDelay,
    int? failsafeThrottle,
    int? failsafeKillSwitch,
    int? failsafeThrottleLowDelay,
    int? failsafeProcedure,
    int? failsafeRecoveryDelay,
    int? failsafeFwRollAngle,
    int? failsafeFwPitchAngle,
    int? failsafeFwYawRate,
    int? failsafeStickMotionThreshold,
    int? failsafeMinDistance,
    int? failsafeMinDistanceProcedure,
  }) {
    return InavFailsafeConfig(
      failsafeDelay: failsafeDelay ?? this.failsafeDelay,
      failsafeOffDelay: failsafeOffDelay ?? this.failsafeOffDelay,
      failsafeThrottle: failsafeThrottle ?? this.failsafeThrottle,
      failsafeKillSwitch: failsafeKillSwitch ?? this.failsafeKillSwitch,
      failsafeThrottleLowDelay:
          failsafeThrottleLowDelay ?? this.failsafeThrottleLowDelay,
      failsafeProcedure: failsafeProcedure ?? this.failsafeProcedure,
      failsafeRecoveryDelay:
          failsafeRecoveryDelay ?? this.failsafeRecoveryDelay,
      failsafeFwRollAngle: failsafeFwRollAngle ?? this.failsafeFwRollAngle,
      failsafeFwPitchAngle: failsafeFwPitchAngle ?? this.failsafeFwPitchAngle,
      failsafeFwYawRate: failsafeFwYawRate ?? this.failsafeFwYawRate,
      failsafeStickMotionThreshold:
          failsafeStickMotionThreshold ?? this.failsafeStickMotionThreshold,
      failsafeMinDistance: failsafeMinDistance ?? this.failsafeMinDistance,
      failsafeMinDistanceProcedure:
          failsafeMinDistanceProcedure ?? this.failsafeMinDistanceProcedure,
    );
  }
}
