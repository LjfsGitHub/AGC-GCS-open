// Generated from INAV Configurator `js/model.js` (enabled mixerList).
//
// Source:
// - d:/inav-configurator-master/inav-configurator-master/js/model.js
//
// Note:
// - `imageOutputsNumbers` is intentionally omitted (used only for fancy overlay in Web UI).

import 'inav_mixer_models.dart';

class InavMixerPreset {
  final int id;
  final String name;
  final int platformType;
  final String image;
  final bool hasFlaps;
  final bool motorStopOnLow;
  final List<InavMotorMixRule> motorMixer;
  final List<InavServoMixRule> servoMixer;

  const InavMixerPreset({
    required this.id,
    required this.name,
    required this.platformType,
    required this.image,
    required this.hasFlaps,
    required this.motorStopOnLow,
    required this.motorMixer,
    required this.servoMixer,
  });
}

class InavMixerPlatforms {
  static const int multirotor = 0;
  static const int airplane = 1;
  static const int helicopter = 2;
  static const int tricopter = 3;
  static const int rover = 4;
  static const int boat = 5;

  /// `(id, displayName)` list aligned with INAV platform selector.
  ///
  /// 官方 `js/model.js:665-669` 里 Helicopter 是 `enabled: false`，`getList()`
  /// 只返回 enabled 的项（`:707-720`）—— 下拉里根本没有直升机。
  /// 保留 id 2 的话用户能选中一个官方不给选的平台，混控规则也不全。
  static const List<(int, String)> list = [
    (0, 'Multirotor'),
    (1, 'Airplane'),
    (3, 'Tricopter'),
    (4, 'Rover'),
    (5, 'Boat'),
  ];
}

/// 官方 `tabs/mixer.js:624-636` `WIZARD_MOTOR_POSITIONS` 的机型集合与坐标。
///
/// key 是 preset 的 `image`（`mixer.js:929-930` 用
/// `hasOwnProperty(WIZARD_MOTOR_POSITIONS, currentMixerPreset.image)` 决定向导显隐），
/// value 长度即该机型的电机数（`mixer.js:823` 的 `numMotors`），
/// 坐标是 `resources/motor_order/*.svg` 的 200×200 viewBox 内的 arm-tip 位置。
/// 官方刻意省略了共轴机型（octo_x8 / y4 / y6）：多个电机同一物理位置无法辨识。
class InavMixerWizardPosition {
  final double x;
  final double y;

  const InavMixerWizardPosition(this.x, this.y);
}

class InavMixerWizard {
  static const Map<String, List<InavMixerWizardPosition>> positionsByImage = {
    'quad_x': [
      InavMixerWizardPosition(160, 160),
      InavMixerWizardPosition(160, 40),
      InavMixerWizardPosition(40, 160),
      InavMixerWizardPosition(40, 40),
    ],
    'quad_p': [
      InavMixerWizardPosition(100, 160),
      InavMixerWizardPosition(160, 100),
      InavMixerWizardPosition(40, 100),
      InavMixerWizardPosition(100, 40),
    ],
    'vtail_quad': [
      InavMixerWizardPosition(140, 160),
      InavMixerWizardPosition(160, 40),
      InavMixerWizardPosition(60, 160),
      InavMixerWizardPosition(40, 40),
    ],
    'atail_quad': [
      InavMixerWizardPosition(60, 160),
      InavMixerWizardPosition(160, 40),
      InavMixerWizardPosition(140, 160),
      InavMixerWizardPosition(40, 40),
    ],
    'hex_x': [
      InavMixerWizardPosition(130, 48),
      InavMixerWizardPosition(160, 100),
      InavMixerWizardPosition(130, 152),
      InavMixerWizardPosition(70, 152),
      InavMixerWizardPosition(40, 100),
      InavMixerWizardPosition(70, 48),
    ],
    'hex_p': [
      InavMixerWizardPosition(100, 40),
      InavMixerWizardPosition(152, 70),
      InavMixerWizardPosition(152, 130),
      InavMixerWizardPosition(100, 160),
      InavMixerWizardPosition(48, 130),
      InavMixerWizardPosition(48, 70),
    ],
    'octo_flat_x': [
      InavMixerWizardPosition(127, 35),
      InavMixerWizardPosition(165, 73),
      InavMixerWizardPosition(165, 127),
      InavMixerWizardPosition(127, 165),
      InavMixerWizardPosition(73, 165),
      InavMixerWizardPosition(35, 127),
      InavMixerWizardPosition(35, 73),
      InavMixerWizardPosition(73, 35),
    ],
    'octo_flat_p': [
      InavMixerWizardPosition(100, 30),
      InavMixerWizardPosition(150, 51),
      InavMixerWizardPosition(170, 100),
      InavMixerWizardPosition(150, 150),
      InavMixerWizardPosition(100, 170),
      InavMixerWizardPosition(51, 150),
      InavMixerWizardPosition(30, 100),
      InavMixerWizardPosition(51, 51),
    ],
    'tri': [
      InavMixerWizardPosition(100, 160),
      InavMixerWizardPosition(160, 40),
      InavMixerWizardPosition(40, 40),
    ],
  };

  static bool isSupported(String? image) =>
      image != null && positionsByImage.containsKey(image);

  static List<InavMixerWizardPosition> positionsFor(String? image) =>
      (image == null) ? const [] : (positionsByImage[image] ?? const []);
}

class InavMixerPresets {
  static const List<InavMixerPreset> all = [
    InavMixerPreset(
      id: 1,
      name: 'Tricopter',
      platformType: 3,
      image: 'tri',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 1.333333, yaw: 0.0),
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: -0.666667, yaw: 0.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: -0.666667, yaw: 0.0),
      ],
      servoMixer: [
        InavServoMixRule(
            target: 4, input: 2, rate: 100, speed: 0, conditionId: -1),
      ],
    ),
    InavMixerPreset(
      id: 2,
      name: 'Quad +',
      platformType: 0,
      image: 'quad_p',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 1.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: 0.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: 0.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: -1.0, yaw: -1.0),
      ],
      servoMixer: [],
    ),
    InavMixerPreset(
      id: 3,
      name: 'Quad X',
      platformType: 0,
      image: 'quad_x',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: 1.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: -1.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: 1.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: -1.0, yaw: -1.0),
      ],
      servoMixer: [],
    ),
    InavMixerPreset(
      id: 6,
      name: 'Y6',
      platformType: 0,
      image: 'y6',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 1.333333, yaw: 1.0),
        InavMotorMixRule(
            throttle: 1.0, roll: -1.0, pitch: -0.666667, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: -0.666667, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 1.333333, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: -0.666667, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: -0.666667, yaw: 1.0),
      ],
      servoMixer: [],
    ),
    InavMixerPreset(
      id: 7,
      name: 'Hex +',
      platformType: 0,
      image: 'hex_p',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: -0.866025, pitch: 0.5, yaw: 1.0),
        InavMotorMixRule(
            throttle: 1.0, roll: -0.866025, pitch: -0.5, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.866025, pitch: 0.5, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.866025, pitch: -0.5, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: -1.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 1.0, yaw: -1.0),
      ],
      servoMixer: [],
    ),
    InavMixerPreset(
      id: 8,
      name: 'Flying Wing',
      platformType: 1,
      image: 'flying_wing',
      hasFlaps: false,
      motorStopOnLow: true,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: 0.0),
      ],
      servoMixer: [
        InavServoMixRule(
            target: 1, input: 0, rate: 50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 1, input: 1, rate: 50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 2, input: 0, rate: -50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 2, input: 1, rate: 50, speed: 0, conditionId: -1),
      ],
    ),
    InavMixerPreset(
      id: 9,
      name: 'Y4',
      platformType: 0,
      image: 'y4',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 1.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: -1.0, yaw: 0.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 1.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: -1.0, yaw: 0.0),
      ],
      servoMixer: [],
    ),
    InavMixerPreset(
      id: 10,
      name: 'Hex X',
      platformType: 0,
      image: 'hex_x',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: -0.5, pitch: 0.866025, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: -0.5, pitch: -0.866025, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.5, pitch: 0.866025, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.5, pitch: -0.866025, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: 0.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: 0.0, yaw: 1.0),
      ],
      servoMixer: [],
    ),
    InavMixerPreset(
      id: 11,
      name: 'Octo X8',
      platformType: 0,
      image: 'octo_x8',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: 1.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: -1.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: 1.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: -1.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: 1.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: -1.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: 1.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: -1.0, yaw: 1.0),
      ],
      servoMixer: [],
    ),
    InavMixerPreset(
      id: 12,
      name: 'Octo Flat +',
      platformType: 0,
      image: 'octo_flat_p',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(
            throttle: 1.0, roll: 0.707107, pitch: -0.707107, yaw: 1.0),
        InavMotorMixRule(
            throttle: 1.0, roll: -0.707107, pitch: -0.707107, yaw: 1.0),
        InavMotorMixRule(
            throttle: 1.0, roll: -0.707107, pitch: 0.707107, yaw: 1.0),
        InavMotorMixRule(
            throttle: 1.0, roll: 0.707107, pitch: 0.707107, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: -1.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: 0.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 1.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: 0.0, yaw: -1.0),
      ],
      servoMixer: [],
    ),
    InavMixerPreset(
      id: 13,
      name: 'Octo Flat X',
      platformType: 0,
      image: 'octo_flat_x',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: -0.414178, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: -0.414178, pitch: -1.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: 0.414178, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.414178, pitch: 1.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.414178, pitch: -1.0, yaw: -1.0),
        InavMotorMixRule(
            throttle: 1.0, roll: -1.0, pitch: -0.414178, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: -0.414178, pitch: 1.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: 0.414178, yaw: -1.0),
      ],
      servoMixer: [],
    ),
    InavMixerPreset(
      id: 14,
      name: 'Airplane',
      platformType: 1,
      image: 'airplane',
      hasFlaps: true,
      motorStopOnLow: true,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: 0.0),
      ],
      servoMixer: [
        InavServoMixRule(
            target: 1, input: 1, rate: 100, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 2, input: 0, rate: 100, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 3, input: 0, rate: 100, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 4, input: 2, rate: 100, speed: 0, conditionId: -1),
      ],
    ),
    InavMixerPreset(
      id: 17,
      name: 'V-tail Quad',
      platformType: 0,
      image: 'vtail_quad',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: -0.58, pitch: 0.58, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: -0.46, pitch: -0.39, yaw: -0.5),
        InavMotorMixRule(throttle: 1.0, roll: 0.58, pitch: 0.58, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.46, pitch: -0.39, yaw: 0.5),
      ],
      servoMixer: [],
    ),
    InavMixerPreset(
      id: 18,
      name: 'Hex H',
      platformType: 0,
      image: 'custom',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: 1.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: -1.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: 1.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: -1.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: 0.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: 0.0),
      ],
      servoMixer: [],
    ),
    InavMixerPreset(
      id: 22,
      name: 'A-tail Quad',
      platformType: 0,
      image: 'atail_quad',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 1.0, yaw: 1.0),
        InavMotorMixRule(throttle: 1.0, roll: -1.0, pitch: -1.0, yaw: 0.0),
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 1.0, yaw: -1.0),
        InavMotorMixRule(throttle: 1.0, roll: 1.0, pitch: -1.0, yaw: -0.0),
      ],
      servoMixer: [],
    ),
    InavMixerPreset(
      id: 26,
      name: 'Airplane with differential thrust',
      platformType: 1,
      image: 'airplane',
      hasFlaps: true,
      motorStopOnLow: true,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: 0.3),
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: -0.3),
      ],
      servoMixer: [
        InavServoMixRule(
            target: 1, input: 1, rate: 100, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 2, input: 0, rate: 100, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 3, input: 0, rate: 100, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 4, input: 2, rate: 100, speed: 0, conditionId: -1),
      ],
    ),
    InavMixerPreset(
      id: 27,
      name: 'Flying Wing with differential thrust',
      platformType: 1,
      image: 'flying_wing',
      hasFlaps: false,
      motorStopOnLow: true,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: 0.1),
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: -0.1),
      ],
      servoMixer: [
        InavServoMixRule(
            target: 1, input: 0, rate: 50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 1, input: 1, rate: 50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 2, input: 0, rate: -50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 2, input: 1, rate: 50, speed: 0, conditionId: -1),
      ],
    ),
    InavMixerPreset(
      id: 28,
      name: 'Airplane V-tail',
      platformType: 1,
      image: 'airplane_vtail',
      hasFlaps: true,
      motorStopOnLow: true,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: 0.0),
      ],
      servoMixer: [
        InavServoMixRule(
            target: 1, input: 0, rate: 100, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 2, input: 0, rate: 100, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 3, input: 1, rate: 50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 3, input: 2, rate: -50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 4, input: 1, rate: -50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 4, input: 2, rate: -50, speed: 0, conditionId: -1),
      ],
    ),
    InavMixerPreset(
      id: 29,
      name: 'Airplane V-tail (single aileron servo)',
      platformType: 1,
      image: 'airplane_vtail_single',
      hasFlaps: false,
      motorStopOnLow: true,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: 0.0),
      ],
      servoMixer: [
        InavServoMixRule(
            target: 1, input: 0, rate: 100, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 2, input: 1, rate: 50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 2, input: 2, rate: -50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 3, input: 1, rate: -50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 3, input: 2, rate: -50, speed: 0, conditionId: -1),
      ],
    ),
    InavMixerPreset(
      id: 30,
      name: 'Airplane without rudder',
      platformType: 1,
      image: 'airplane_norudder',
      hasFlaps: true,
      motorStopOnLow: true,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: 0.0),
      ],
      servoMixer: [
        InavServoMixRule(
            target: 1, input: 1, rate: 100, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 2, input: 0, rate: 100, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 3, input: 0, rate: 100, speed: 0, conditionId: -1),
      ],
    ),
    InavMixerPreset(
      id: 31,
      name: 'Rover',
      platformType: 4,
      image: 'custom',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: 0.0),
      ],
      servoMixer: [
        InavServoMixRule(
            target: 3, input: 2, rate: 100, speed: 0, conditionId: -1),
      ],
    ),
    InavMixerPreset(
      id: 32,
      name: 'Boat',
      platformType: 5,
      image: 'custom',
      hasFlaps: false,
      motorStopOnLow: false,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: 0.0),
      ],
      servoMixer: [
        InavServoMixRule(
            target: 3, input: 2, rate: 100, speed: 0, conditionId: -1),
      ],
    ),
    InavMixerPreset(
      id: 34,
      name: 'Airplane V-tail with differential thrust',
      platformType: 1,
      image: 'airplane_vtail',
      hasFlaps: true,
      motorStopOnLow: true,
      motorMixer: [
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: 0.3),
        InavMotorMixRule(throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: -0.3),
      ],
      servoMixer: [
        InavServoMixRule(
            target: 1, input: 0, rate: 100, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 2, input: 0, rate: 100, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 3, input: 1, rate: 50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 3, input: 2, rate: -50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 4, input: 1, rate: -50, speed: 0, conditionId: -1),
        InavServoMixRule(
            target: 4, input: 2, rate: -50, speed: 0, conditionId: -1),
      ],
    ),
  ];

  static InavMixerPreset? byId(int id) {
    for (final p in all) {
      if (p.id == id) return p;
    }
    return null;
  }

  static List<InavMixerPreset> byPlatform(int platformType) {
    return all
        .where((p) => p.platformType == platformType)
        .toList(growable: false);
  }
}
