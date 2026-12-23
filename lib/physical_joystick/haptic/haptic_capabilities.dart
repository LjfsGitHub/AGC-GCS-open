/// 物理手柄力反馈/震动输出能力。
class HapticCapabilities {
  const HapticCapabilities({
    required this.supportsRumble,
    required this.supportsForceFeedback,
    required this.motorCount,
    required this.backend,
    this.controllerProfile = 'generic',
  });

  const HapticCapabilities.none()
      : supportsRumble = false,
        supportsForceFeedback = false,
        motorCount = 0,
        backend = 'none',
        controllerProfile = 'generic';

  final bool supportsRumble;
  final bool supportsForceFeedback;
  final int motorCount;
  /// xinput | dinput | android | android_ps | ios | none
  final String backend;
  final String controllerProfile;

  /// 是否可将 MAVLink VIBRATION X/Y/Z 分到独立马达（≥2 马达）。
  bool get supportsTriAxisRumble => supportsRumble && motorCount >= 2;

  bool get isPlayStation =>
      controllerProfile == 'playstation_ds4' ||
      controllerProfile == 'playstation_dualsense';

  factory HapticCapabilities.fromJson(Map<String, dynamic> json) {
    return HapticCapabilities(
      supportsRumble: json['supportsRumble'] as bool? ?? false,
      supportsForceFeedback: json['supportsForceFeedback'] as bool? ?? false,
      motorCount: (json['motorCount'] as num?)?.toInt() ?? 0,
      backend: json['backend'] as String? ?? 'none',
      controllerProfile: json['controllerProfile'] as String? ?? 'generic',
    );
  }

  Map<String, dynamic> toJson() => {
        'supportsRumble': supportsRumble,
        'supportsForceFeedback': supportsForceFeedback,
        'motorCount': motorCount,
        'backend': backend,
        'controllerProfile': controllerProfile,
      };
}
