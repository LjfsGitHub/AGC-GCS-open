class InavSerialPort {
  final int identifier;
  final int functionMask; // u32 bitmask
  final int mspBaud;
  final int sensorsBaud;
  final int telemetryBaud;
  final int peripheralsBaud;

  const InavSerialPort({
    required this.identifier,
    required this.functionMask,
    required this.mspBaud,
    required this.sensorsBaud,
    required this.telemetryBaud,
    required this.peripheralsBaud,
  });

  InavSerialPort copyWith({
    int? identifier,
    int? functionMask,
    int? mspBaud,
    int? sensorsBaud,
    int? telemetryBaud,
    int? peripheralsBaud,
  }) {
    return InavSerialPort(
      identifier: identifier ?? this.identifier,
      functionMask: functionMask ?? this.functionMask,
      mspBaud: mspBaud ?? this.mspBaud,
      sensorsBaud: sensorsBaud ?? this.sensorsBaud,
      telemetryBaud: telemetryBaud ?? this.telemetryBaud,
      peripheralsBaud: peripheralsBaud ?? this.peripheralsBaud,
    );
  }
}
