class InavCalibrationData {
  /// Bitmask for accelerometer positions completed.
  /// INAV uses bits 0..5 for Pos0..Pos5.
  final int accPosMask;

  final int accZeroX;
  final int accZeroY;
  final int accZeroZ;

  final int accGainX;
  final int accGainY;
  final int accGainZ;

  final int magZeroX;
  final int magZeroY;
  final int magZeroZ;

  final int magGainX;
  final int magGainY;
  final int magGainZ;

  /// Optical flow scale (INAV stores int16, UI uses value/256.0).
  final double opflowScale;

  const InavCalibrationData({
    required this.accPosMask,
    required this.accZeroX,
    required this.accZeroY,
    required this.accZeroZ,
    required this.accGainX,
    required this.accGainY,
    required this.accGainZ,
    required this.magZeroX,
    required this.magZeroY,
    required this.magZeroZ,
    required this.opflowScale,
    required this.magGainX,
    required this.magGainY,
    required this.magGainZ,
  });

  bool isAccStepDone(int stepIndex0to5) =>
      ((accPosMask >> stepIndex0to5) & 1) != 0;

  InavCalibrationData copyWith({
    int? accPosMask,
    int? accZeroX,
    int? accZeroY,
    int? accZeroZ,
    int? accGainX,
    int? accGainY,
    int? accGainZ,
    int? magZeroX,
    int? magZeroY,
    int? magZeroZ,
    double? opflowScale,
    int? magGainX,
    int? magGainY,
    int? magGainZ,
  }) {
    return InavCalibrationData(
      accPosMask: accPosMask ?? this.accPosMask,
      accZeroX: accZeroX ?? this.accZeroX,
      accZeroY: accZeroY ?? this.accZeroY,
      accZeroZ: accZeroZ ?? this.accZeroZ,
      accGainX: accGainX ?? this.accGainX,
      accGainY: accGainY ?? this.accGainY,
      accGainZ: accGainZ ?? this.accGainZ,
      magZeroX: magZeroX ?? this.magZeroX,
      magZeroY: magZeroY ?? this.magZeroY,
      magZeroZ: magZeroZ ?? this.magZeroZ,
      opflowScale: opflowScale ?? this.opflowScale,
      magGainX: magGainX ?? this.magGainX,
      magGainY: magGainY ?? this.magGainY,
      magGainZ: magGainZ ?? this.magGainZ,
    );
  }
}
