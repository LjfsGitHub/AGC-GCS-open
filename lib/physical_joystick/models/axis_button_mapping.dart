import 'axis_calibration.dart';
import 'rc_function.dart';
import '../../utils/app_text.dart';

/// 物理轴 → RC 功能映射（支持多设备合成）。
class AxisSourceMapping {
  const AxisSourceMapping({
    required this.deviceId,
    required this.axisIndex,
    this.calibration = const AxisCalibration(),
    this.rcOutputStyle = AxisRcOutputStyle.proportional,
    this.pwmLow = kPhysicalButtonPwmOffDefault,
    this.pwmMid = kPhysicalButtonPwmMidDefault,
    this.pwmHigh = kPhysicalButtonPwmOnDefault,
  });

  final String deviceId;
  final int axisIndex;
  final AxisCalibration calibration;
  /// 映射到 CH5–16 时的 PWM 输出模式。
  final AxisRcOutputStyle rcOutputStyle;
  final int pwmLow;
  final int pwmMid;
  final int pwmHigh;

  AxisSourceMapping copyWith({
    String? deviceId,
    int? axisIndex,
    AxisCalibration? calibration,
    AxisRcOutputStyle? rcOutputStyle,
    int? pwmLow,
    int? pwmMid,
    int? pwmHigh,
  }) {
    return AxisSourceMapping(
      deviceId: deviceId ?? this.deviceId,
      axisIndex: axisIndex ?? this.axisIndex,
      calibration: calibration ?? this.calibration,
      rcOutputStyle: rcOutputStyle ?? this.rcOutputStyle,
      pwmLow: pwmLow ?? this.pwmLow,
      pwmMid: pwmMid ?? this.pwmMid,
      pwmHigh: pwmHigh ?? this.pwmHigh,
    );
  }

  factory AxisSourceMapping.fromJson(Map<String, dynamic> json) {
    final styleName = json['rcOutputStyle'] as String?;
    return AxisSourceMapping(
      deviceId: json['deviceId'] as String? ?? '',
      axisIndex: (json['axisIndex'] as num?)?.toInt() ?? 0,
      calibration: json['calibration'] is Map<String, dynamic>
          ? AxisCalibration.fromJson(
              json['calibration'] as Map<String, dynamic>,
            )
          : const AxisCalibration(),
      rcOutputStyle: AxisRcOutputStyle.values.firstWhere(
        (e) => e.name == styleName,
        orElse: () => AxisRcOutputStyle.proportional,
      ),
      pwmLow: (json['pwmLow'] as num?)?.toInt() ?? kPhysicalButtonPwmOffDefault,
      pwmMid: (json['pwmMid'] as num?)?.toInt() ?? kPhysicalButtonPwmMidDefault,
      pwmHigh: (json['pwmHigh'] as num?)?.toInt() ?? kPhysicalButtonPwmOnDefault,
    );
  }

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'axisIndex': axisIndex,
        'calibration': calibration.toJson(),
        'rcOutputStyle': rcOutputStyle.name,
        'pwmLow': pwmLow,
        'pwmMid': pwmMid,
        'pwmHigh': pwmHigh,
      };
}

/// RC 通道按钮映射范围（MAVLink CH5–CH16）。
const int kPhysicalButtonRcChannelMin = 5;
const int kPhysicalButtonRcChannelMax = 16;
const int kPhysicalButtonPwmOnDefault = 1900;
const int kPhysicalButtonPwmOffDefault = 1100;
const int kPhysicalButtonPwmMidDefault = 1500;

/// 辅助轴输出到 RC 通道时的 PWM 模式。
enum AxisRcOutputStyle {
  proportional,
  threePosition,
}

extension AxisRcOutputStyleX on AxisRcOutputStyle {
  String labelZh() {
    switch (this) {
      case AxisRcOutputStyle.proportional:
        return AppText.ui('比例');
      case AxisRcOutputStyle.threePosition:
        return AppText.ui('三档');
    }
  }

  String labelEn() {
    switch (this) {
      case AxisRcOutputStyle.proportional:
        return 'Proportional';
      case AxisRcOutputStyle.threePosition:
        return '3-position';
    }
  }
}

/// 按钮映射到 RC 通道时的输出模式。
enum ButtonRcOutputStyle {
  momentary,
  toggle,
  threeWayCycle,
}

extension ButtonRcOutputStyleX on ButtonRcOutputStyle {
  String labelZh() {
    switch (this) {
      case ButtonRcOutputStyle.momentary:
        return AppText.ui('按住');
      case ButtonRcOutputStyle.toggle:
        return AppText.ui('开关切换');
      case ButtonRcOutputStyle.threeWayCycle:
        return AppText.ui('三档循环');
    }
  }

  String labelEn() {
    switch (this) {
      case ButtonRcOutputStyle.momentary:
        return 'Momentary';
      case ButtonRcOutputStyle.toggle:
        return 'Toggle';
      case ButtonRcOutputStyle.threeWayCycle:
        return '3-way cycle';
    }
  }
}

/// 按钮映射类型：无 / 飞控动作 / RC 通道。
enum PhysicalButtonMappingKind {
  none,
  action,
  rcChannel,
}

extension PhysicalButtonMappingKindX on PhysicalButtonMappingKind {
  String labelZh() {
    switch (this) {
      case PhysicalButtonMappingKind.none:
        return AppText.ui('无');
      case PhysicalButtonMappingKind.action:
        return AppText.ui('飞控动作');
      case PhysicalButtonMappingKind.rcChannel:
        return AppText.ui('RC 通道');
    }
  }

  String labelEn() {
    switch (this) {
      case PhysicalButtonMappingKind.none:
        return 'None';
      case PhysicalButtonMappingKind.action:
        return 'FC action';
      case PhysicalButtonMappingKind.rcChannel:
        return 'RC channel';
    }
  }
}

/// 按钮动作类型。
enum PhysicalButtonAction {
  none,
  arm,
  disarm,
  toggleArm,
  returnToLaunch,
  modeSwitch,
  gimbalCenter,
}

extension PhysicalButtonActionX on PhysicalButtonAction {
  String labelZh() {
    switch (this) {
      case PhysicalButtonAction.none:
        return AppText.ui('无');
      case PhysicalButtonAction.arm:
        return AppText.ui('解锁');
      case PhysicalButtonAction.disarm:
        return AppText.ui('上锁');
      case PhysicalButtonAction.toggleArm:
        return AppText.ui('切换解锁');
      case PhysicalButtonAction.returnToLaunch:
        return AppText.ui('返航');
      case PhysicalButtonAction.modeSwitch:
        return AppText.ui('模式切换');
      case PhysicalButtonAction.gimbalCenter:
        return AppText.ui('云台回中');
    }
  }

  String labelEn() {
    switch (this) {
      case PhysicalButtonAction.none:
        return 'None';
      case PhysicalButtonAction.arm:
        return 'Arm';
      case PhysicalButtonAction.disarm:
        return 'Disarm';
      case PhysicalButtonAction.toggleArm:
        return 'Toggle arm';
      case PhysicalButtonAction.returnToLaunch:
        return 'RTL';
      case PhysicalButtonAction.modeSwitch:
        return 'Mode switch';
      case PhysicalButtonAction.gimbalCenter:
        return 'Gimbal center';
    }
  }
}

class ButtonSourceMapping {
  const ButtonSourceMapping({
    required this.deviceId,
    required this.buttonIndex,
    this.kind = PhysicalButtonMappingKind.none,
    this.action = PhysicalButtonAction.none,
    this.rcChannel = 5,
    this.outputStyle = ButtonRcOutputStyle.momentary,
    this.pwmPressed = kPhysicalButtonPwmOnDefault,
    this.pwmReleased = kPhysicalButtonPwmOffDefault,
    this.pwmMid = kPhysicalButtonPwmMidDefault,
  });

  final String deviceId;
  final int buttonIndex;
  final PhysicalButtonMappingKind kind;
  final PhysicalButtonAction action;
  /// MAVLink RC 通道号 5–16（kind == rcChannel 时有效）。
  final int rcChannel;
  final ButtonRcOutputStyle outputStyle;
  final int pwmPressed;
  final int pwmReleased;
  final int pwmMid;

  ButtonSourceMapping copyWith({
    String? deviceId,
    int? buttonIndex,
    PhysicalButtonMappingKind? kind,
    PhysicalButtonAction? action,
    int? rcChannel,
    ButtonRcOutputStyle? outputStyle,
    int? pwmPressed,
    int? pwmReleased,
    int? pwmMid,
  }) {
    return ButtonSourceMapping(
      deviceId: deviceId ?? this.deviceId,
      buttonIndex: buttonIndex ?? this.buttonIndex,
      kind: kind ?? this.kind,
      action: action ?? this.action,
      rcChannel: rcChannel ?? this.rcChannel,
      outputStyle: outputStyle ?? this.outputStyle,
      pwmPressed: pwmPressed ?? this.pwmPressed,
      pwmReleased: pwmReleased ?? this.pwmReleased,
      pwmMid: pwmMid ?? this.pwmMid,
    );
  }

  factory ButtonSourceMapping.fromJson(Map<String, dynamic> json) {
    final actionName = json['action'] as String? ?? 'none';
    final action = PhysicalButtonAction.values.firstWhere(
      (e) => e.name == actionName,
      orElse: () => PhysicalButtonAction.none,
    );
    final rcCh = (json['rcChannel'] as num?)?.toInt();
    final kindName = json['kind'] as String?;
    PhysicalButtonMappingKind kind;
    if (kindName != null) {
      kind = PhysicalButtonMappingKind.values.firstWhere(
        (e) => e.name == kindName,
        orElse: () => PhysicalButtonMappingKind.none,
      );
    } else if (rcCh != null &&
        rcCh >= kPhysicalButtonRcChannelMin &&
        rcCh <= kPhysicalButtonRcChannelMax) {
      kind = PhysicalButtonMappingKind.rcChannel;
    } else if (action != PhysicalButtonAction.none) {
      kind = PhysicalButtonMappingKind.action;
    } else {
      kind = PhysicalButtonMappingKind.none;
    }
    return ButtonSourceMapping(
      deviceId: json['deviceId'] as String? ?? '',
      buttonIndex: (json['buttonIndex'] as num?)?.toInt() ?? 0,
      kind: kind,
      action: action,
      rcChannel: rcCh?.clamp(kPhysicalButtonRcChannelMin, kPhysicalButtonRcChannelMax) ??
          kPhysicalButtonRcChannelMin,
      outputStyle: ButtonRcOutputStyle.values.firstWhere(
        (e) => e.name == (json['outputStyle'] as String? ?? 'momentary'),
        orElse: () => ButtonRcOutputStyle.momentary,
      ),
      pwmPressed: (json['pwmPressed'] as num?)?.toInt() ?? kPhysicalButtonPwmOnDefault,
      pwmReleased: (json['pwmReleased'] as num?)?.toInt() ?? kPhysicalButtonPwmOffDefault,
      pwmMid: (json['pwmMid'] as num?)?.toInt() ?? kPhysicalButtonPwmMidDefault,
    );
  }

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'buttonIndex': buttonIndex,
        'kind': kind.name,
        'action': action.name,
        'rcChannel': rcChannel,
        'outputStyle': outputStyle.name,
        'pwmPressed': pwmPressed,
        'pwmReleased': pwmReleased,
        'pwmMid': pwmMid,
      };
}

/// 完整映射配置（多设备轴合成）。
class PhysicalJoystickMappingConfig {
  const PhysicalJoystickMappingConfig({
    this.axisMappings = const {},
    this.buttonMappings = const [],
    this.txMode = TxStickMode.mode2,
    this.throttleCenterZero = true,
    this.defaultPwmLow = kPhysicalButtonPwmOffDefault,
    this.defaultPwmMid = kPhysicalButtonPwmMidDefault,
    this.defaultPwmHigh = kPhysicalButtonPwmOnDefault,
    this.exponential = 0.0,
    this.throttleAccumulator = false,
    this.circleCorrection = false,
    this.deadbandEnabled = false,
    this.axisFrequencyHz = 25,
    this.buttonFrequencyHz = 5,
    this.enableManualControlExtensions = false,
  });

  final Map<RcFunction, AxisSourceMapping?> axisMappings;
  final List<ButtonSourceMapping> buttonMappings;
  final TxStickMode txMode;
  final bool throttleCenterZero;
  final int defaultPwmLow;
  final int defaultPwmMid;
  final int defaultPwmHigh;
  /// 油门指数 0..0.75（QGC Exponential）。
  final double exponential;
  /// 中位零油门时的弹簧油门平滑（QGC Accumulator）。
  final bool throttleAccumulator;
  /// 圆形校正（QGC Circle Correction）。
  final bool circleCorrection;
  /// 校准第一步自动采集死区。
  final bool deadbandEnabled;
  final int axisFrequencyHz;
  final int buttonFrequencyHz;
  final bool enableManualControlExtensions;

  PhysicalJoystickMappingConfig copyWith({
    Map<RcFunction, AxisSourceMapping?>? axisMappings,
    List<ButtonSourceMapping>? buttonMappings,
    TxStickMode? txMode,
    bool? throttleCenterZero,
    int? defaultPwmLow,
    int? defaultPwmMid,
    int? defaultPwmHigh,
    double? exponential,
    bool? throttleAccumulator,
    bool? circleCorrection,
    bool? deadbandEnabled,
    int? axisFrequencyHz,
    int? buttonFrequencyHz,
    bool? enableManualControlExtensions,
  }) {
    return PhysicalJoystickMappingConfig(
      axisMappings: axisMappings ?? this.axisMappings,
      buttonMappings: buttonMappings ?? this.buttonMappings,
      txMode: txMode ?? this.txMode,
      throttleCenterZero: throttleCenterZero ?? this.throttleCenterZero,
      defaultPwmLow: defaultPwmLow ?? this.defaultPwmLow,
      defaultPwmMid: defaultPwmMid ?? this.defaultPwmMid,
      defaultPwmHigh: defaultPwmHigh ?? this.defaultPwmHigh,
      exponential: exponential ?? this.exponential,
      throttleAccumulator: throttleAccumulator ?? this.throttleAccumulator,
      circleCorrection: circleCorrection ?? this.circleCorrection,
      deadbandEnabled: deadbandEnabled ?? this.deadbandEnabled,
      axisFrequencyHz: axisFrequencyHz ?? this.axisFrequencyHz,
      buttonFrequencyHz: buttonFrequencyHz ?? this.buttonFrequencyHz,
      enableManualControlExtensions:
          enableManualControlExtensions ?? this.enableManualControlExtensions,
    );
  }

  factory PhysicalJoystickMappingConfig.defaults() {
    return PhysicalJoystickMappingConfig(
      axisMappings: {
        for (final f in RcFunction.values) f: null,
      },
      buttonMappings: const [],
      txMode: TxStickMode.mode2,
      throttleCenterZero: true,
    );
  }

  factory PhysicalJoystickMappingConfig.fromJson(Map<String, dynamic> json) {
    final axisRaw = json['axisMappings'] as Map<String, dynamic>? ?? {};
    final axisMap = <RcFunction, AxisSourceMapping?>{};
    for (final f in RcFunction.values) {
      final entry = axisRaw[f.name];
      if (entry == null) {
        axisMap[f] = null;
      } else if (entry is Map<String, dynamic>) {
        axisMap[f] = AxisSourceMapping.fromJson(entry);
      }
    }
    final btnList = json['buttonMappings'] as List<dynamic>? ?? [];
    return PhysicalJoystickMappingConfig(
      axisMappings: axisMap,
      buttonMappings: btnList
          .whereType<Map<String, dynamic>>()
          .map(ButtonSourceMapping.fromJson)
          .toList(),
      txMode: TxStickMode.values.firstWhere(
        (e) => e.name == (json['txMode'] as String? ?? 'mode2'),
        orElse: () => TxStickMode.mode2,
      ),
      throttleCenterZero: json['throttleCenterZero'] as bool? ?? true,
      defaultPwmLow:
          (json['defaultPwmLow'] as num?)?.toInt() ?? kPhysicalButtonPwmOffDefault,
      defaultPwmMid:
          (json['defaultPwmMid'] as num?)?.toInt() ?? kPhysicalButtonPwmMidDefault,
      defaultPwmHigh:
          (json['defaultPwmHigh'] as num?)?.toInt() ?? kPhysicalButtonPwmOnDefault,
      exponential:
          ((json['exponential'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 0.75),
      throttleAccumulator: json['throttleAccumulator'] as bool? ?? false,
      circleCorrection: json['circleCorrection'] as bool? ?? false,
      deadbandEnabled: json['deadbandEnabled'] as bool? ?? false,
      axisFrequencyHz:
          (json['axisFrequencyHz'] as num?)?.toInt().clamp(10, 50) ?? 25,
      buttonFrequencyHz:
          (json['buttonFrequencyHz'] as num?)?.toInt().clamp(1, 20) ?? 5,
      enableManualControlExtensions:
          json['enableManualControlExtensions'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'axisMappings': {
        for (final e in axisMappings.entries)
          e.key.name: e.value?.toJson(),
      },
      'buttonMappings': buttonMappings.map((e) => e.toJson()).toList(),
      'txMode': txMode.name,
      'throttleCenterZero': throttleCenterZero,
      'defaultPwmLow': defaultPwmLow,
      'defaultPwmMid': defaultPwmMid,
      'defaultPwmHigh': defaultPwmHigh,
      'exponential': exponential,
      'throttleAccumulator': throttleAccumulator,
      'circleCorrection': circleCorrection,
      'deadbandEnabled': deadbandEnabled,
      'axisFrequencyHz': axisFrequencyHz,
      'buttonFrequencyHz': buttonFrequencyHz,
      'enableManualControlExtensions': enableManualControlExtensions,
    };
  }
}

/// 合成后的逻辑 RC 轴（-1..1，throttle 为 signed -1..1）。
class ComposedRcAxes {
  const ComposedRcAxes({
    this.roll = 0,
    this.pitch = 0,
    this.yaw = 0,
    this.throttle = 0,
    this.gimbalPitch = 0,
    this.gimbalYaw = 0,
    this.aux = const {},
    this.buttonMask = 0,
    this.rcChannels = const {},
  });

  final double roll;
  final double pitch;
  final double yaw;
  final double throttle;
  final double gimbalPitch;
  final double gimbalYaw;
  final Map<int, double> aux;
  final int buttonMask;
  /// MAVLink RC 通道 5–16 → PWM 1000–2000（来自按钮映射）。
  final Map<int, int> rcChannels;

  double operator [](RcFunction fn) {
    switch (fn) {
      case RcFunction.roll:
        return roll;
      case RcFunction.pitch:
        return pitch;
      case RcFunction.yaw:
        return yaw;
      case RcFunction.throttle:
        return throttle;
      case RcFunction.gimbalPitch:
        return gimbalPitch;
      case RcFunction.gimbalYaw:
        return gimbalYaw;
      case RcFunction.aux5:
        return aux[5] ?? 0;
      case RcFunction.aux6:
        return aux[6] ?? 0;
      case RcFunction.aux7:
        return aux[7] ?? 0;
      case RcFunction.aux8:
        return aux[8] ?? 0;
      case RcFunction.aux9:
        return aux[9] ?? 0;
      case RcFunction.aux10:
        return aux[10] ?? 0;
      case RcFunction.aux11:
        return aux[11] ?? 0;
      case RcFunction.aux12:
        return aux[12] ?? 0;
      case RcFunction.aux13:
        return aux[13] ?? 0;
      case RcFunction.aux14:
        return aux[14] ?? 0;
      case RcFunction.aux15:
        return aux[15] ?? 0;
      case RcFunction.aux16:
        return aux[16] ?? 0;
    }
  }
}
