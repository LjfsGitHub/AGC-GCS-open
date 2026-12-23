import 'dart:typed_data';

/// Programming PID controller (INAV programmable PID)
class InavProgrammingPid {
  final bool enabled;
  final int setpointType;
  final int setpointValue;
  final int measurementType;
  final int measurementValue;
  final int gainP;
  final int gainI;
  final int gainD;
  final int gainFF;

  const InavProgrammingPid({
    this.enabled = false,
    this.setpointType = 0,
    this.setpointValue = 0,
    this.measurementType = 0,
    this.measurementValue = 0,
    this.gainP = 0,
    this.gainI = 0,
    this.gainD = 0,
    this.gainFF = 0,
  });

  InavProgrammingPid copyWith({
    bool? enabled,
    int? setpointType,
    int? setpointValue,
    int? measurementType,
    int? measurementValue,
    int? gainP,
    int? gainI,
    int? gainD,
    int? gainFF,
  }) =>
      InavProgrammingPid(
        enabled: enabled ?? this.enabled,
        setpointType: setpointType ?? this.setpointType,
        setpointValue: setpointValue ?? this.setpointValue,
        measurementType: measurementType ?? this.measurementType,
        measurementValue: measurementValue ?? this.measurementValue,
        gainP: gainP ?? this.gainP,
        gainI: gainI ?? this.gainI,
        gainD: gainD ?? this.gainD,
        gainFF: gainFF ?? this.gainFF,
      );

  static InavProgrammingPid decode(ByteData bd, int offset) {
    return InavProgrammingPid(
      enabled: bd.getInt8(offset) != 0,
      setpointType: bd.getInt8(offset + 1),
      setpointValue: bd.getInt32(offset + 2, Endian.little),
      measurementType: bd.getInt8(offset + 6),
      measurementValue: bd.getInt32(offset + 7, Endian.little),
      gainP: bd.getInt16(offset + 11, Endian.little),
      gainI: bd.getInt16(offset + 13, Endian.little),
      gainD: bd.getInt16(offset + 15, Endian.little),
      gainFF: bd.getInt16(offset + 17, Endian.little),
    );
  }

  void encodeTo(ByteData bd, int offset) {
    bd.setInt8(offset, enabled ? 1 : 0);
    bd.setInt8(offset + 1, setpointType);
    bd.setInt32(offset + 2, setpointValue, Endian.little);
    bd.setInt8(offset + 6, measurementType);
    bd.setInt32(offset + 7, measurementValue, Endian.little);
    bd.setInt16(offset + 11, gainP, Endian.little);
    bd.setInt16(offset + 13, gainI, Endian.little);
    bd.setInt16(offset + 15, gainD, Endian.little);
    bd.setInt16(offset + 17, gainFF, Endian.little);
  }
}

/// GVAR status (read-only, 4 bytes per value)
class InavGvarStatus {
  final List<int> values;

  const InavGvarStatus(this.values);

  static InavGvarStatus decode(Uint8List payload) {
    final list = <int>[];
    for (var i = 0; i + 4 <= payload.length; i += 4) {
      list.add(ByteData.sublistView(payload).getInt32(i, Endian.little));
    }
    return InavGvarStatus(list);
  }
}
