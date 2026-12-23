/// 电调协议配置作用域（与 ArduPilot 参数模型对应）。
enum EscProtocolScope {
  /// VTOL 电机全局：Q_M_PWM_TYPE
  vtolMotors,

  /// 多旋翼/Rover 电机全局：MOT_PWM_TYPE
  copterMotors,

  /// 指定通道覆盖：SERVO_BLH_MASK + SERVO_BLH_OTYPE
  servoOverride,

  /// PX4 执行器 / PWM（按板型参数探测）
  px4Actuator,
}

/// 下拉选项（协议枚举值 + 展示标签）。
class EscProtocolOption {
  final int value;
  final String label;

  const EscProtocolOption({required this.value, required this.label});
}

/// 单条可编辑的电调协议配置项。
class EscProtocolProfile {
  final EscProtocolScope scope;
  final String paramName;
  final String title;
  final String? subtitle;
  final String? pwmMinParam;
  final String? pwmMaxParam;
  final int? pwmMin;
  final int? pwmMax;
  final int currentType;
  final List<EscProtocolOption> options;
  final bool requiresReboot;

  /// 尾推/巡航覆盖：SERVO_BLH_MASK 位（1-based 通道号列表）
  final List<int>? blhMaskChannels;
  final String? blhMaskParam;
  final String? blhOtypeParam;

  const EscProtocolProfile({
    required this.scope,
    required this.paramName,
    required this.title,
    this.subtitle,
    this.pwmMinParam,
    this.pwmMaxParam,
    this.pwmMin,
    this.pwmMax,
    required this.currentType,
    required this.options,
    this.requiresReboot = true,
    this.blhMaskChannels,
    this.blhMaskParam,
    this.blhOtypeParam,
  });

  bool get isDShot {
    final t = currentType;
    return t >= 4 && t <= 7;
  }
}

/// RCOut Banner 解析结果（STATUSTEXT `RCOut:...`）。
class RcOutBannerModel {
  final String raw;
  final bool initializing;
  final List<RcOutSegment> segments;

  const RcOutBannerModel({
    required this.raw,
    this.initializing = false,
    this.segments = const [],
  });

  static const empty = RcOutBannerModel(raw: '');

  /// RCOut Banner 可用作实际 timer 分组。
  bool get authoritative => !initializing && segments.isNotEmpty;
}

class RcOutSegment {
  final String protocolLabel;
  final int channelStart;
  final int channelEnd;

  const RcOutSegment({
    required this.protocolLabel,
    required this.channelStart,
    required this.channelEnd,
  });

  String get rangeLabel =>
      channelStart == channelEnd ? '$channelStart' : '$channelStart-$channelEnd';
}

/// 定时器分组视图（仅 RCOut）。
class PwmOutputGroupViewModel {
  final RcOutBannerModel rcOut;
  final List<String> warnings;

  bool get rcOutAuthoritative => rcOut.authoritative;

  const PwmOutputGroupViewModel({
    this.rcOut = RcOutBannerModel.empty,
    this.warnings = const [],
  });
}
