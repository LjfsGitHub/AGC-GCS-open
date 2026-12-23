/// 单轴校准（对齐 QGC Joystick::Calibration_t）。
class AxisCalibration {
  const AxisCalibration({
    this.min = -32767,
    this.max = 32767,
    this.center = 0,
    this.deadband = 0,
    this.reversed = false,
    this.expo = 0.0,
    this.deadzone = 0.05,
  });

  final int min;
  final int max;
  final int center;
  final int deadband;
  final bool reversed;
  final double expo;
  final double deadzone;

  AxisCalibration copyWith({
    int? min,
    int? max,
    int? center,
    int? deadband,
    bool? reversed,
    double? expo,
    double? deadzone,
  }) {
    return AxisCalibration(
      min: min ?? this.min,
      max: max ?? this.max,
      center: center ?? this.center,
      deadband: deadband ?? this.deadband,
      reversed: reversed ?? this.reversed,
      expo: expo ?? this.expo,
      deadzone: deadzone ?? this.deadzone,
    );
  }

  /// Gamepad 默认校准（SDL/QGC 风格）。
  factory AxisCalibration.gamepadDefault() => const AxisCalibration(
        min: -32767,
        max: 32767,
        center: 0,
        deadband: 0,
        reversed: false,
        expo: 0.0,
        deadzone: 0.05,
      );

  factory AxisCalibration.fromJson(Map<String, dynamic> json) {
    return AxisCalibration(
      min: (json['min'] as num?)?.toInt() ?? -32767,
      max: (json['max'] as num?)?.toInt() ?? 32767,
      center: (json['center'] as num?)?.toInt() ?? 0,
      deadband: (json['deadband'] as num?)?.toInt() ?? 0,
      reversed: json['reversed'] as bool? ?? false,
      expo: (json['expo'] as num?)?.toDouble() ?? 0.0,
      deadzone: (json['deadzone'] as num?)?.toDouble() ?? 0.05,
    );
  }

  Map<String, dynamic> toJson() => {
        'min': min,
        'max': max,
        'center': center,
        'deadband': deadband,
        'reversed': reversed,
        'expo': expo,
        'deadzone': deadzone,
      };
}
