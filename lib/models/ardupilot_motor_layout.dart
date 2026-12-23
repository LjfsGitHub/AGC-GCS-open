import 'frame_parameter_config.dart';

/// 电机测试 UI 单槽：按 TestOrder 排序后的一个可测电机。
class MotorTestSlot {
  const MotorTestSlot({
    required this.servoChannel,
    required this.motorNumber,
    required this.testOrder,
  });

  final int servoChannel;
  final int motorNumber;
  final int testOrder;
}

/// 从飞控参数解析出的机架类型（Copter 或 QuadPlane）。
typedef MotorTestFrameParams = ({
  int? frameClass,
  int? frameType,
  bool isQuadPlane,
});

/// 超出当前机架布局、无法在 DO_MOTOR_TEST 中测试的电机输出。
typedef ExcludedMotorOutput = ({
  int servoChannel,
  int motorNumber,
});

/// 与 ArduPilot `libraries/AP_Motors/AP_MotorsMatrix.cpp`（及 connect-escs-and-motors
/// 图示）对齐的多旋翼电机：极角图示、CW/CCW、`DO_MOTOR_TEST` 的 TestOrder。
///
/// 约定：`angleDeg` 0°=机头前方（图上向上），顺时针递增；`isCw==true` 为顺时针桨（官网绿色）。

typedef ApCopterMotorDiagramSlot = ({
  double angleDeg,
  int motorNum,
  bool isCw,
  double radiusScale,
});

/// ArduPilot 电机布局与电机测试顺序查询。
abstract final class ArduPilotMotorLayout {
  /// 机架Parameter configuration对话框叠加层使用的电机盘位与旋向。
  static List<ApCopterMotorDiagramSlot> diagramSlotsForCopterFrame(
    CopterFrameType type,
  ) {
    switch (type) {
      case CopterFrameType.quadPlus:
        return [
          (angleDeg: 0, motorNum: 3, isCw: true, radiusScale: 1.0),
          (angleDeg: 90, motorNum: 1, isCw: false, radiusScale: 1.0),
          (angleDeg: 180, motorNum: 4, isCw: true, radiusScale: 1.0),
          (angleDeg: 270, motorNum: 2, isCw: false, radiusScale: 1.0),
        ];
      case CopterFrameType.quadX:
        return [
          (angleDeg: 45, motorNum: 1, isCw: false, radiusScale: 1.0),
          (angleDeg: 135, motorNum: 4, isCw: true, radiusScale: 1.0),
          (angleDeg: 225, motorNum: 2, isCw: false, radiusScale: 1.0),
          (angleDeg: 315, motorNum: 3, isCw: true, radiusScale: 1.0),
        ];
      case CopterFrameType.quadWide:
        return [
          (angleDeg: 40, motorNum: 1, isCw: false, radiusScale: 1.0),
          (angleDeg: 220, motorNum: 2, isCw: false, radiusScale: 1.0),
          (angleDeg: 320, motorNum: 3, isCw: true, radiusScale: 1.0),
          (angleDeg: 140, motorNum: 4, isCw: true, radiusScale: 1.0),
        ];
      case CopterFrameType.quadHTail:
        // MOTOR_FRAME_TYPE_H：角位同 X，仅旋向与 X 相反；Motor3@前左(-45°)、Motor4@后右(135°)。
        return [
          (angleDeg: 46, motorNum: 1, isCw: true, radiusScale: 1.0),
          (angleDeg: 224, motorNum: 2, isCw: true, radiusScale: 1.0),
          (angleDeg: 314, motorNum: 3, isCw: false, radiusScale: 1.0),
          (angleDeg: 136, motorNum: 4, isCw: false, radiusScale: 1.0),
        ];
      case CopterFrameType.quadVTail:
        // MOTOR_FRAME_TYPE_VTAIL：几何贴近 vtail.svg；后机 M2 CW、M4 CCW（AP 源码）。
        return [
          (angleDeg: 50, motorNum: 1, isCw: false, radiusScale: 1.0),
          (angleDeg: 130, motorNum: 3, isCw: true, radiusScale: 1.0),
          (angleDeg: 230, motorNum: 2, isCw: true, radiusScale: 1.0),
          (angleDeg: 310, motorNum: 4, isCw: false, radiusScale: 1.0),
        ];
      case CopterFrameType.quadATail:
        // MOTOR_FRAME_TYPE_ATAIL：与 V 尾同几何示意，后机 yaw 与 V 尾相反 → M2 CCW、M4 CW。
        return [
          (angleDeg: 50, motorNum: 1, isCw: false, radiusScale: 1.0),
          (angleDeg: 130, motorNum: 3, isCw: true, radiusScale: 1.0),
          (angleDeg: 230, motorNum: 2, isCw: false, radiusScale: 1.0),
          (angleDeg: 310, motorNum: 4, isCw: true, radiusScale: 1.0),
        ];
      case CopterFrameType.hexPlus:
        return [
          (angleDeg: 0, motorNum: 1, isCw: true, radiusScale: 1.0),
          (angleDeg: 180, motorNum: 2, isCw: false, radiusScale: 1.0),
          (angleDeg: 240, motorNum: 3, isCw: true, radiusScale: 1.0),
          (angleDeg: 60, motorNum: 4, isCw: false, radiusScale: 1.0),
          (angleDeg: 300, motorNum: 5, isCw: false, radiusScale: 1.0),
          (angleDeg: 120, motorNum: 6, isCw: true, radiusScale: 1.0),
        ];
      case CopterFrameType.hexX:
        // setup_hexa_matrix X：Motor1@90° … 与输出索引一致。
        return [
          (angleDeg: 90, motorNum: 1, isCw: true, radiusScale: 1.0),
          (angleDeg: 270, motorNum: 2, isCw: false, radiusScale: 1.0),
          (angleDeg: 330, motorNum: 3, isCw: true, radiusScale: 1.0),
          (angleDeg: 150, motorNum: 4, isCw: false, radiusScale: 1.0),
          (angleDeg: 30, motorNum: 5, isCw: false, radiusScale: 1.0),
          (angleDeg: 210, motorNum: 6, isCw: true, radiusScale: 1.0),
        ];
      case CopterFrameType.y6:
        return [
          (angleDeg: 60, motorNum: 1, isCw: false, radiusScale: 1.02),
          (angleDeg: 60, motorNum: 5, isCw: true, radiusScale: 0.78),
          (angleDeg: 300, motorNum: 2, isCw: true, radiusScale: 1.02),
          (angleDeg: 300, motorNum: 3, isCw: false, radiusScale: 0.78),
          (angleDeg: 180, motorNum: 4, isCw: true, radiusScale: 1.02),
          (angleDeg: 180, motorNum: 6, isCw: false, radiusScale: 0.78),
        ];
      case CopterFrameType.y6B:
        return [
          (angleDeg: 60, motorNum: 1, isCw: true, radiusScale: 1.02),
          (angleDeg: 60, motorNum: 2, isCw: false, radiusScale: 0.78),
          (angleDeg: 180, motorNum: 3, isCw: true, radiusScale: 1.02),
          (angleDeg: 180, motorNum: 4, isCw: false, radiusScale: 0.78),
          (angleDeg: 300, motorNum: 5, isCw: true, radiusScale: 1.02),
          (angleDeg: 300, motorNum: 6, isCw: false, radiusScale: 0.78),
        ];
      case CopterFrameType.y6F:
        return [
          (angleDeg: 60, motorNum: 1, isCw: false, radiusScale: 1.03),
          (angleDeg: 60, motorNum: 4, isCw: true, radiusScale: 0.77),
          (angleDeg: 300, motorNum: 2, isCw: false, radiusScale: 1.03),
          (angleDeg: 300, motorNum: 5, isCw: true, radiusScale: 0.77),
          (angleDeg: 180, motorNum: 3, isCw: false, radiusScale: 1.03),
          (angleDeg: 180, motorNum: 6, isCw: true, radiusScale: 0.77),
        ];
      case CopterFrameType.octa:
        return [
          (angleDeg: 0, motorNum: 1, isCw: true, radiusScale: 1.0),
          (angleDeg: 45, motorNum: 2, isCw: false, radiusScale: 1.0),
          (angleDeg: 90, motorNum: 3, isCw: true, radiusScale: 1.0),
          (angleDeg: 135, motorNum: 4, isCw: false, radiusScale: 1.0),
          (angleDeg: 180, motorNum: 5, isCw: true, radiusScale: 1.0),
          (angleDeg: 225, motorNum: 6, isCw: false, radiusScale: 1.0),
          (angleDeg: 270, motorNum: 7, isCw: true, radiusScale: 1.0),
          (angleDeg: 315, motorNum: 8, isCw: false, radiusScale: 1.0),
        ];
      case CopterFrameType.octaX:
        return [
          (angleDeg: 22.5, motorNum: 1, isCw: true, radiusScale: 1.0),
          (angleDeg: 67.5, motorNum: 2, isCw: false, radiusScale: 1.0),
          (angleDeg: 112.5, motorNum: 3, isCw: true, radiusScale: 1.0),
          (angleDeg: 157.5, motorNum: 4, isCw: false, radiusScale: 1.0),
          (angleDeg: 202.5, motorNum: 5, isCw: true, radiusScale: 1.0),
          (angleDeg: 247.5, motorNum: 6, isCw: false, radiusScale: 1.0),
          (angleDeg: 292.5, motorNum: 7, isCw: true, radiusScale: 1.0),
          (angleDeg: 337.5, motorNum: 8, isCw: false, radiusScale: 1.0),
        ];
      case CopterFrameType.octaQuad:
        return [
          (angleDeg: 0, motorNum: 1, isCw: false, radiusScale: 1.02),
          (angleDeg: 0, motorNum: 6, isCw: true, radiusScale: 0.78),
          (angleDeg: 90, motorNum: 4, isCw: true, radiusScale: 1.02),
          (angleDeg: 90, motorNum: 7, isCw: false, radiusScale: 0.78),
          (angleDeg: 180, motorNum: 3, isCw: false, radiusScale: 1.02),
          (angleDeg: 180, motorNum: 8, isCw: true, radiusScale: 0.78),
          (angleDeg: 270, motorNum: 2, isCw: true, radiusScale: 1.02),
          (angleDeg: 270, motorNum: 5, isCw: false, radiusScale: 0.78),
        ];
      case CopterFrameType.octaQuadX:
        return [
          (angleDeg: 45, motorNum: 1, isCw: false, radiusScale: 1.02),
          (angleDeg: 45, motorNum: 6, isCw: true, radiusScale: 0.78),
          (angleDeg: 135, motorNum: 4, isCw: true, radiusScale: 1.02),
          (angleDeg: 135, motorNum: 7, isCw: false, radiusScale: 0.78),
          (angleDeg: 225, motorNum: 3, isCw: false, radiusScale: 1.02),
          (angleDeg: 225, motorNum: 8, isCw: true, radiusScale: 0.78),
          (angleDeg: 315, motorNum: 2, isCw: true, radiusScale: 1.02),
          (angleDeg: 315, motorNum: 5, isCw: false, radiusScale: 0.78),
        ];
      case CopterFrameType.tri:
        return [
          (angleDeg: 54, motorNum: 1, isCw: true, radiusScale: 1.0),
          (angleDeg: 306, motorNum: 2, isCw: false, radiusScale: 1.0),
          (angleDeg: 182, motorNum: 3, isCw: true, radiusScale: 1.0),
        ];
    }
  }

  /// `Motor Number`（1-based，与 SERVO*_FUNCTION MotorN 一致）→ `DO_MOTOR_TEST` 的 TestOrder。
  /// QuadPlane 时传入已解析的 [frameClass]/[frameType]（与 Q_FRAME_* 相同数值约定）。
  static int? testOrderForMotor({
    required int frameClass,
    required int frameType,
    required int motorNumber,
  }) {
    if (motorNumber < 1) return null;

    switch (frameClass) {
      case 1: // QUAD（FRAME_TYPE=10 为三旋翼）
        if (frameType == 10) return _triTestOrder(motorNumber);
        return _quadTestOrder(frameType, motorNumber);
      case 2: // HEXA
        return _hexaTestOrder(frameType, motorNumber);
      case 3: // OCTA
        return _octaTestOrder(frameType, motorNumber);
      case 4: // OCTAQUAD
        return _octaQuadTestOrder(frameType, motorNumber);
      case 5: // Y6
        return _y6TestOrder(frameType, motorNumber);
      case 7: // TRI（ArduPilot 使用 Motor1/2/4 + Motor7 尾舵，非 1/2/3）
        return _triTestOrder(motorNumber);
      default:
        return null;
    }
  }

  /// 三旋翼/ Y3 TRI：与 Mission Planner `APMotorLayout.json` Class=7 一致。
  static int? _triTestOrder(int motorNumber) {
    const map = {1: 1, 2: 4, 4: 2, 7: 3};
    return map[motorNumber];
  }

  /// 标准三旋翼（含尾舵）：Motor1/2/4 推力 + Motor7 偏航舵机。
  static bool isTriMotorNumber(int motorNumber) {
    return motorNumber == 1 ||
        motorNumber == 2 ||
        motorNumber == 4 ||
        motorNumber == 7;
  }

  /// 垂起 Y3（QuadPlane `Q_FRAME_CLASS`=7）：仅三桨推力，无尾舵要求（见 AP_MotorsTri Plane 分支）。
  static bool isQuadPlaneTriThrustMotorNumber(int motorNumber) {
    return motorNumber == 1 || motorNumber == 2 || motorNumber == 4;
  }

  static bool _isTriFrame(MotorTestFrameParams frame) {
    if (frame.isQuadPlane && frame.frameClass == 7) return true;
    if (!frame.isQuadPlane && frame.frameClass == 7) return true;
    if (!frame.isQuadPlane && frame.frameType == 10) return true;
    return false;
  }

  static bool _isQuadPlaneTriFrame(MotorTestFrameParams frame) {
    return frame.isQuadPlane && frame.frameClass == 7;
  }

  /// 当前机架下该 Motor 编号是否应出现在电机测试 UI。
  static bool isMotorInTestLayout(
    MotorTestFrameParams frame,
    int motorNumber,
  ) {
    if (_isTriFrame(frame)) {
      if (_isQuadPlaneTriFrame(frame)) {
        return isQuadPlaneTriThrustMotorNumber(motorNumber);
      }
      return isTriMotorNumber(motorNumber);
    }
    final expected = expectedMotorCount(frame);
    if (expected == null) return motorNumber >= 1;
    return motorNumber >= 1 && motorNumber <= expected;
  }

  static int? _quadTestOrder(int frameType, int m) {
    switch (frameType) {
      case 0: // PLUS
        const map = {1: 2, 2: 4, 3: 1, 4: 3};
        return map[m];
      case 1: // X
      case 2: // V
      case 3: // H
      case 4: // VTAIL
      case 5: // ATAIL
        const map = {1: 1, 2: 3, 3: 4, 4: 2};
        return map[m];
      default:
        return null;
    }
  }

  static int? _hexaTestOrder(int frameType, int m) {
    switch (frameType) {
      case 0: // PLUS
        const map = {1: 1, 2: 4, 3: 5, 4: 2, 5: 6, 6: 3};
        return map[m];
      case 1: // X
        const map = {1: 2, 2: 5, 3: 6, 4: 3, 5: 1, 6: 4};
        return map[m];
      default:
        return null;
    }
  }

  static int? _octaTestOrder(int frameType, int m) {
    switch (frameType) {
      case 0: // PLUS
      case 1: // X
        const map = {1: 1, 2: 5, 3: 2, 4: 4, 5: 8, 6: 6, 7: 7, 8: 3};
        return map[m];
      default:
        return null;
    }
  }

  static int? _octaQuadTestOrder(int frameType, int m) {
    switch (frameType) {
      case 0: // PLUS
      case 1: // X
        const map = {1: 1, 2: 7, 3: 5, 4: 3, 5: 8, 6: 2, 7: 4, 8: 6};
        return map[m];
      default:
        return null;
    }
  }

  static int? _y6TestOrder(int frameType, int m) {
    switch (frameType) {
      case 0: // Y6A default
        const map = {1: 2, 2: 5, 3: 6, 4: 4, 5: 1, 6: 3};
        return map[m];
      case 10: // Y6B
        if (m >= 1 && m <= 6) return m;
        return null;
      case 11: // Y6F
        const mapF = {1: 3, 2: 1, 3: 5, 4: 4, 5: 2, 6: 6};
        return mapF[m];
      default:
        return null;
    }
  }

  /// SERVO*_FUNCTION 33–40 → Motor Number 1–8；非电机返回 0。
  static int motorNumberFromServoFunction(int function) {
    if (function >= 33 && function <= 40) {
      return function - 32;
    }
    return 0;
  }

  /// TestOrder 1 → 'A'（与 Mission Planner 按钮标签一致）。
  static String testOrderLetter(int testOrder) {
    if (testOrder < 1 || testOrder > 26) return '$testOrder';
    return String.fromCharCode(64 + testOrder);
  }

  /// 从参数解析机架 Class/Type；QuadPlane 优先 Q_FRAME_*。
  static MotorTestFrameParams resolveFrameParams(
    Map<String, dynamic> parameters,
  ) {
    final qFrameClass = parameters['Q_FRAME_CLASS']?.toInt();
    final qFrameType = parameters['Q_FRAME_TYPE']?.toInt();
    final frameClass = parameters['FRAME_CLASS']?.toInt();
    final frameType = parameters['FRAME_TYPE']?.toInt();

    final isQuadPlane = qFrameClass != null &&
        qFrameClass > 0 &&
        qFrameType != null &&
        qFrameType >= 0;
    if (isQuadPlane) {
      return (
        frameClass: qFrameClass,
        frameType: qFrameType,
        isQuadPlane: true,
      );
    }
    if (frameClass != null && frameClass > 0 && frameType != null) {
      return (
        frameClass: frameClass,
        frameType: frameType,
        isQuadPlane: false,
      );
    }
    return (frameClass: null, frameType: null, isQuadPlane: false);
  }

  /// 机架定义的电机数量（motormax），与 Mission Planner get_motormax 对齐。
  static int? expectedMotorCount(MotorTestFrameParams frame) {
    if (frame.isQuadPlane && frame.frameClass != null) {
      switch (frame.frameClass) {
        case 1:
          return 4;
        case 2:
          return 6;
        case 3:
          return 8;
        case 4:
          return 8;
        case 5:
          return 6;
        case 7:
          return 3;
        case 10:
          return 4;
        default:
          break;
      }
    }
    // Copter：与 Mission Planner get_motormax 一致，按 FRAME_CLASS 而非 FRAME_TYPE。
    final fc = frame.frameClass;
    if (fc == null) return null;
    switch (fc) {
      case 1: // QUAD（含 FRAME_TYPE=10 的传统 Tri 标识，实际布局由 _isTriFrame 处理）
        return 4;
      case 2: // HEXA
        return 6;
      case 3: // OCTA
        return 8;
      case 4: // OCTAQUAD
        return 8;
      case 5: // Y6
        return 6;
      case 7: // TRI
        return 3;
      case 8: // SINGLE
        return 1;
      case 9: // COAX
        return 2;
      case 12: // DODECAHEXA
        return 12;
      default:
        return null;
    }
  }

  /// 当前机架是否已配置 FRAME/Q_FRAME，可用于电机测试 UI。
  static bool hasMotorTestFrameConfig(Map<String, dynamic> parameters) {
    return resolveFrameParams(parameters).frameClass != null;
  }

  /// ArduSub 固件要求 BOARD 模式；其余 ArduPilot 多旋翼/垂起用 DEFAULT+TestOrder。
  static bool usesBoardMotorTestMode({
    required int autopilotType,
    required int mavType,
  }) {
    const mavAutopilotArdupilot = 3;
    const mavTypeSubmarine = 12;
    return autopilotType == mavAutopilotArdupilot &&
        mavType == mavTypeSubmarine;
  }

  /// 构建可测试电机列表（按 TestOrder 排序）及超出机架范围的输出。
  static ({
    List<MotorTestSlot> slots,
    List<ExcludedMotorOutput> excluded,
    MotorTestFrameParams frame,
    int? expectedCount,
  }) buildMotorTestSlots(Map<String, dynamic> parameters) {
    final frame = resolveFrameParams(parameters);
    final expected = expectedMotorCount(frame);

    final assignments = <({int servo, int motorNum})>[];
    for (int i = 1; i <= 16; i++) {
      final fn = parameters['SERVO${i}_FUNCTION']?.toInt();
      if (fn == null) continue;
      final motorNum = motorNumberFromServoFunction(fn);
      if (motorNum > 0) {
        assignments.add((servo: i, motorNum: motorNum));
      }
    }

    final excluded = <ExcludedMotorOutput>[];
    final inLayout = <({int servo, int motorNum})>[];
    final isTri = _isTriFrame(frame);
    for (final a in assignments) {
      if (isTri) {
        if (!isMotorInTestLayout(frame, a.motorNum)) {
          excluded.add((servoChannel: a.servo, motorNumber: a.motorNum));
        } else {
          inLayout.add(a);
        }
      } else if (expected != null && a.motorNum > expected) {
        excluded.add((servoChannel: a.servo, motorNumber: a.motorNum));
      } else {
        inLayout.add(a);
      }
    }
    inLayout.sort((a, b) => a.motorNum.compareTo(b.motorNum));

    final slots = <MotorTestSlot>[];
    final fc = frame.frameClass;
    final ft = frame.frameType;
    for (final a in inLayout) {
      int testOrder;
      if (fc != null && ft != null) {
        testOrder = testOrderForMotor(
              frameClass: fc,
              frameType: ft,
              motorNumber: a.motorNum,
            ) ??
            a.motorNum;
      } else {
        testOrder = a.motorNum;
      }
      slots.add(MotorTestSlot(
        servoChannel: a.servo,
        motorNumber: a.motorNum,
        testOrder: testOrder,
      ));
    }
    slots.sort((a, b) => a.testOrder.compareTo(b.testOrder));

    return (
      slots: slots,
      excluded: excluded,
      frame: frame,
      expectedCount: expected,
    );
  }
}
