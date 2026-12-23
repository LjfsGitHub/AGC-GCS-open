class InavRxConfig {
  final int receiverType;
  final int serialRxProvider;
  final int maxCheck;
  final int midRc;
  final int minCheck;
  final int rxMinUsec;
  final int rxMaxUsec;

  const InavRxConfig({
    required this.receiverType,
    required this.serialRxProvider,
    required this.maxCheck,
    required this.midRc,
    required this.minCheck,
    required this.rxMinUsec,
    required this.rxMaxUsec,
  });
}

class InavRcMap {
  final List<int> map; // bytes, usually length 4 or 8
  const InavRcMap(this.map);
}

class InavRcChannels {
  final List<int> channels; // u16 values
  const InavRcChannels(this.channels);
}

/// MSP_RC_DEADBAND payload: deadband (u8), yaw_deadband (u8), alt_hold_deadband (u8), deadband_throttle (u16).
class InavRcDeadband {
  final int deadband;
  final int yawDeadband;
  final int altHoldDeadband;
  final int deadbandThrottle;

  const InavRcDeadband({
    required this.deadband,
    required this.yawDeadband,
    required this.altHoldDeadband,
    required this.deadbandThrottle,
  });

  InavRcDeadband copyWith(
      {int? deadband,
      int? yawDeadband,
      int? altHoldDeadband,
      int? deadbandThrottle}) {
    return InavRcDeadband(
      deadband: deadband ?? this.deadband,
      yawDeadband: yawDeadband ?? this.yawDeadband,
      altHoldDeadband: altHoldDeadband ?? this.altHoldDeadband,
      deadbandThrottle: deadbandThrottle ?? this.deadbandThrottle,
    );
  }
}
