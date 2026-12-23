import 'dart:typed_data';

class InavPidRow {
  final int p; // u8
  final int i; // u8
  final int d; // u8
  final int ff; // u8

  const InavPidRow(
      {required this.p, required this.i, required this.d, required this.ff});

  InavPidRow copyWith({int? p, int? i, int? d, int? ff}) => InavPidRow(
      p: p ?? this.p, i: i ?? this.i, d: d ?? this.d, ff: ff ?? this.ff);
}

/// Matches INAV Configurator `FC.getPidNames()` ordering (MSP2_PID banks).
const List<String> inavPidBankNames = <String>[
  'Roll', // 0
  'Pitch', // 1
  'Yaw', // 2
  'Position Z', // 3
  'Position XY', // 4
  'Velocity XY', // 5
  'Surface', // 6
  'Level', // 7
  'Heading Hold', // 8
  'Velocity Z', // 9
  'Nav Heading', // 10
];

class InavPidData {
  final List<InavPidRow> banks; // length == 11 typically
  const InavPidData({required this.banks});

  static InavPidData decode(Uint8List payload) {
    final banks = <InavPidRow>[];
    for (var o = 0; o + 3 < payload.length; o += 4) {
      banks.add(InavPidRow(
          p: payload[o],
          i: payload[o + 1],
          d: payload[o + 2],
          ff: payload[o + 3]));
    }
    return InavPidData(banks: banks);
  }

  Uint8List encode() {
    final bytes = Uint8List(banks.length * 4);
    for (var i = 0; i < banks.length; i++) {
      final b = banks[i];
      final o = i * 4;
      bytes[o] = b.p & 0xFF;
      bytes[o + 1] = b.i & 0xFF;
      bytes[o + 2] = b.d & 0xFF;
      bytes[o + 3] = b.ff & 0xFF;
    }
    return bytes;
  }
}

class InavRateProfile {
  // Values/units aligned with INAV UI inputs.
  final int stabilizedRollRateDps; // e.g. 400..1000
  final int stabilizedPitchRateDps;
  final int stabilizedYawRateDps;
  final int stabilizedRollPitchExpoPercent; // 0..100
  final int stabilizedYawExpoPercent; // 0..100

  final int manualRollRate; // 0..100 (INAV UI)
  final int manualPitchRate;
  final int manualYawRate;
  final int manualRollPitchExpoPercent; // 0..100
  final int manualYawExpoPercent; // 0..100

  final int tpaRatePercent; // dynamic_THR_PID
  final int tpaBreakpoint; // us

  final int throttleMidPercent;
  final int throttleExpoPercent;

  const InavRateProfile({
    required this.stabilizedRollRateDps,
    required this.stabilizedPitchRateDps,
    required this.stabilizedYawRateDps,
    required this.stabilizedRollPitchExpoPercent,
    required this.stabilizedYawExpoPercent,
    required this.manualRollRate,
    required this.manualPitchRate,
    required this.manualYawRate,
    required this.manualRollPitchExpoPercent,
    required this.manualYawExpoPercent,
    required this.tpaRatePercent,
    required this.tpaBreakpoint,
    required this.throttleMidPercent,
    required this.throttleExpoPercent,
  });

  InavRateProfile copyWith({
    int? stabilizedRollRateDps,
    int? stabilizedPitchRateDps,
    int? stabilizedYawRateDps,
    int? stabilizedRollPitchExpoPercent,
    int? stabilizedYawExpoPercent,
    int? manualRollRate,
    int? manualPitchRate,
    int? manualYawRate,
    int? manualRollPitchExpoPercent,
    int? manualYawExpoPercent,
    int? tpaRatePercent,
    int? tpaBreakpoint,
    int? throttleMidPercent,
    int? throttleExpoPercent,
  }) {
    return InavRateProfile(
      stabilizedRollRateDps:
          stabilizedRollRateDps ?? this.stabilizedRollRateDps,
      stabilizedPitchRateDps:
          stabilizedPitchRateDps ?? this.stabilizedPitchRateDps,
      stabilizedYawRateDps: stabilizedYawRateDps ?? this.stabilizedYawRateDps,
      stabilizedRollPitchExpoPercent:
          stabilizedRollPitchExpoPercent ?? this.stabilizedRollPitchExpoPercent,
      stabilizedYawExpoPercent:
          stabilizedYawExpoPercent ?? this.stabilizedYawExpoPercent,
      manualRollRate: manualRollRate ?? this.manualRollRate,
      manualPitchRate: manualPitchRate ?? this.manualPitchRate,
      manualYawRate: manualYawRate ?? this.manualYawRate,
      manualRollPitchExpoPercent:
          manualRollPitchExpoPercent ?? this.manualRollPitchExpoPercent,
      manualYawExpoPercent: manualYawExpoPercent ?? this.manualYawExpoPercent,
      tpaRatePercent: tpaRatePercent ?? this.tpaRatePercent,
      tpaBreakpoint: tpaBreakpoint ?? this.tpaBreakpoint,
      throttleMidPercent: throttleMidPercent ?? this.throttleMidPercent,
      throttleExpoPercent: throttleExpoPercent ?? this.throttleExpoPercent,
    );
  }

  static InavRateProfile decode(Uint8List payload) {
    final bd = ByteData.sublistView(payload);
    var o = 0;
    int u8() => bd.getUint8(o++);
    int u16() {
      final v = bd.getUint16(o, Endian.little);
      o += 2;
      return v;
    }

    // Mirrors MSPHelper.processData(MSPV2_INAV_RATE_PROFILE)
    final throttleMid = u8(); // percent
    final throttleExpo = u8(); // percent
    final tpaRate = u8();
    final tpaBp = u16();

    final stabExpoRp = u8();
    final stabExpoYaw = u8();
    final rollRate = u8() * 10;
    final pitchRate = u8() * 10;
    final yawRate = u8() * 10;

    final manualExpoRp = u8();
    final manualExpoYaw = u8();
    final manualRoll = u8();
    final manualPitch = u8();
    final manualYaw = u8();

    return InavRateProfile(
      stabilizedRollRateDps: rollRate,
      stabilizedPitchRateDps: pitchRate,
      stabilizedYawRateDps: yawRate,
      stabilizedRollPitchExpoPercent: stabExpoRp,
      stabilizedYawExpoPercent: stabExpoYaw,
      manualRollRate: manualRoll,
      manualPitchRate: manualPitch,
      manualYawRate: manualYaw,
      manualRollPitchExpoPercent: manualExpoRp,
      manualYawExpoPercent: manualExpoYaw,
      tpaRatePercent: tpaRate,
      tpaBreakpoint: tpaBp,
      throttleMidPercent: throttleMid,
      throttleExpoPercent: throttleExpo,
    );
  }

  Uint8List encode() {
    // Mirrors MSPHelper.crunch(MSPV2_INAV_SET_RATE_PROFILE)
    final payload = Uint8List(15);
    final bd = ByteData.sublistView(payload);
    var o = 0;
    void w8(int v) => bd.setUint8(o++, v.clamp(0, 255));
    void w16(int v) {
      bd.setUint16(o, v & 0xFFFF, Endian.little);
      o += 2;
    }

    w8(throttleMidPercent);
    w8(throttleExpoPercent);
    w8(tpaRatePercent);
    w16(tpaBreakpoint);

    w8(stabilizedRollPitchExpoPercent);
    w8(stabilizedYawExpoPercent);
    w8((stabilizedRollRateDps / 10).round());
    w8((stabilizedPitchRateDps / 10).round());
    w8((stabilizedYawRateDps / 10).round());

    w8(manualRollPitchExpoPercent);
    w8(manualYawExpoPercent);
    w8(manualRollRate);
    w8(manualPitchRate);
    w8(manualYawRate);

    return payload;
  }
}

class InavRateDynamics {
  final int sensitivityCenter;
  final int sensitivityEnd;
  final int correctionCenter;
  final int correctionEnd;
  final int weightCenter;
  final int weightEnd;

  const InavRateDynamics({
    required this.sensitivityCenter,
    required this.sensitivityEnd,
    required this.correctionCenter,
    required this.correctionEnd,
    required this.weightCenter,
    required this.weightEnd,
  });

  InavRateDynamics copyWith({
    int? sensitivityCenter,
    int? sensitivityEnd,
    int? correctionCenter,
    int? correctionEnd,
    int? weightCenter,
    int? weightEnd,
  }) {
    return InavRateDynamics(
      sensitivityCenter: sensitivityCenter ?? this.sensitivityCenter,
      sensitivityEnd: sensitivityEnd ?? this.sensitivityEnd,
      correctionCenter: correctionCenter ?? this.correctionCenter,
      correctionEnd: correctionEnd ?? this.correctionEnd,
      weightCenter: weightCenter ?? this.weightCenter,
      weightEnd: weightEnd ?? this.weightEnd,
    );
  }

  static InavRateDynamics decode(Uint8List payload) {
    return InavRateDynamics(
      sensitivityCenter: payload.isNotEmpty ? payload[0] : 100,
      sensitivityEnd: payload.length > 1 ? payload[1] : 100,
      correctionCenter: payload.length > 2 ? payload[2] : 50,
      correctionEnd: payload.length > 3 ? payload[3] : 50,
      weightCenter: payload.length > 4 ? payload[4] : 50,
      weightEnd: payload.length > 5 ? payload[5] : 50,
    );
  }

  Uint8List encode() => Uint8List.fromList([
        sensitivityCenter,
        sensitivityEnd,
        correctionCenter,
        correctionEnd,
        weightCenter,
        weightEnd
      ].map((e) => e & 0xFF).toList());
}

class InavEzTune {
  final bool enabled;
  final int filterHz; // u16
  final int axisRatio; // u8
  final int response; // u8
  final int damping; // u8
  final int stability; // u8
  final int aggressiveness; // u8
  final int rate; // u8
  final int expo; // u8
  final int snappiness; // u8

  const InavEzTune({
    required this.enabled,
    required this.filterHz,
    required this.axisRatio,
    required this.response,
    required this.damping,
    required this.stability,
    required this.aggressiveness,
    required this.rate,
    required this.expo,
    required this.snappiness,
  });

  InavEzTune copyWith({
    bool? enabled,
    int? filterHz,
    int? axisRatio,
    int? response,
    int? damping,
    int? stability,
    int? aggressiveness,
    int? rate,
    int? expo,
    int? snappiness,
  }) {
    return InavEzTune(
      enabled: enabled ?? this.enabled,
      filterHz: filterHz ?? this.filterHz,
      axisRatio: axisRatio ?? this.axisRatio,
      response: response ?? this.response,
      damping: damping ?? this.damping,
      stability: stability ?? this.stability,
      aggressiveness: aggressiveness ?? this.aggressiveness,
      rate: rate ?? this.rate,
      expo: expo ?? this.expo,
      snappiness: snappiness ?? this.snappiness,
    );
  }

  static InavEzTune decode(Uint8List payload) {
    if (payload.length < 11) {
      return const InavEzTune(
          enabled: false,
          filterHz: 80,
          axisRatio: 100,
          response: 100,
          damping: 100,
          stability: 100,
          aggressiveness: 100,
          rate: 100,
          expo: 60,
          snappiness: 50);
    }
    final bd = ByteData.sublistView(payload);
    return InavEzTune(
      enabled: bd.getUint8(0) != 0,
      filterHz: bd.getUint16(1, Endian.little),
      axisRatio: bd.getUint8(3),
      response: bd.getUint8(4),
      damping: bd.getUint8(5),
      stability: bd.getUint8(6),
      aggressiveness: bd.getUint8(7),
      rate: bd.getUint8(8),
      expo: bd.getUint8(9),
      snappiness: bd.getUint8(10),
    );
  }

  Uint8List encode() {
    final payload = Uint8List(11);
    final bd = ByteData.sublistView(payload);
    bd.setUint8(0, enabled ? 1 : 0);
    bd.setUint16(1, filterHz & 0xFFFF, Endian.little);
    bd.setUint8(3, axisRatio & 0xFF);
    bd.setUint8(4, response & 0xFF);
    bd.setUint8(5, damping & 0xFF);
    bd.setUint8(6, stability & 0xFF);
    bd.setUint8(7, aggressiveness & 0xFF);
    bd.setUint8(8, rate & 0xFF);
    bd.setUint8(9, expo & 0xFF);
    bd.setUint8(10, snappiness & 0xFF);
    return payload;
  }
}
