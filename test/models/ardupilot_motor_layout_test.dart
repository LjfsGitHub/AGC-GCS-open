import 'package:agc_flutter/models/ardupilot_motor_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ArduPilotMotorLayout motor test', () {
    test('Quad-X maps Motor Number to TestOrder like MP', () {
      expect(
        ArduPilotMotorLayout.testOrderForMotor(
          frameClass: 1,
          frameType: 1,
          motorNumber: 1,
        ),
        1,
      );
      expect(
        ArduPilotMotorLayout.testOrderForMotor(
          frameClass: 1,
          frameType: 1,
          motorNumber: 2,
        ),
        3,
      );
      expect(
        ArduPilotMotorLayout.testOrderForMotor(
          frameClass: 1,
          frameType: 1,
          motorNumber: 4,
        ),
        2,
      );
    });

    test('buildMotorTestSlots excludes Motor5 on Quad-X and sorts by TestOrder',
        () {
      final built = ArduPilotMotorLayout.buildMotorTestSlots({
        'FRAME_CLASS': 1,
        'FRAME_TYPE': 1,
        'SERVO1_FUNCTION': 33,
        'SERVO2_FUNCTION': 34,
        'SERVO3_FUNCTION': 35,
        'SERVO4_FUNCTION': 36,
        'SERVO11_FUNCTION': 37,
      });

      expect(built.expectedCount, 4);
      expect(built.slots.length, 4);
      expect(built.excluded.length, 1);
      expect(built.excluded.first.motorNumber, 5);
      expect(built.excluded.first.servoChannel, 11);

      expect(built.slots.first.testOrder, 1);
      expect(built.slots.map((s) => s.testOrder).toList(), [1, 2, 3, 4]);
    });

    test('non-sequential SERVO wiring keeps Motor Number for param mapping', () {
      final built = ArduPilotMotorLayout.buildMotorTestSlots({
        'FRAME_CLASS': 1,
        'FRAME_TYPE': 1,
        'SERVO5_FUNCTION': 33,
        'SERVO6_FUNCTION': 34,
        'SERVO7_FUNCTION': 35,
        'SERVO8_FUNCTION': 36,
      });

      expect(built.slots.length, 4);
      // 按 TestOrder A→D 排序，非顺序 SERVO 接线
      expect(built.slots.map((s) => s.servoChannel).toList(), [5, 8, 6, 7]);
      expect(
        built.slots.map((s) => s.testOrder).toList(),
        [1, 2, 3, 4],
      );
    });

    test('QuadPlane TRI: 3 thrust motors only; Motor7 on SERVO11 excluded', () {
      expect(
        ArduPilotMotorLayout.testOrderForMotor(
          frameClass: 7,
          frameType: 0,
          motorNumber: 4,
        ),
        2,
      );
      final built = ArduPilotMotorLayout.buildMotorTestSlots({
        'Q_FRAME_CLASS': 7,
        'Q_FRAME_TYPE': 1,
        'SERVO1_FUNCTION': 36,
        'SERVO2_FUNCTION': 34,
        'SERVO3_FUNCTION': 35,
        'SERVO11_FUNCTION': 39,
      });
      expect(built.expectedCount, 3);
      expect(built.slots.length, 2);
      expect(
        built.excluded.map((e) => e.motorNumber).toSet(),
        {3, 7},
      );
      expect(
        built.slots.map((s) => s.motorNumber).toList(),
        [4, 2],
      );
    });

    test('Copter TRI still includes Motor7 tail servo', () {
      final built = ArduPilotMotorLayout.buildMotorTestSlots({
        'FRAME_CLASS': 1,
        'FRAME_TYPE': 10,
        'SERVO1_FUNCTION': 33,
        'SERVO2_FUNCTION': 34,
        'SERVO4_FUNCTION': 36,
        'SERVO7_FUNCTION': 39,
      });
      expect(built.expectedCount, 4);
      expect(
        built.slots.map((s) => s.motorNumber).toList(),
        [1, 4, 7, 2],
      );
    });

    test('Copter TRI FRAME_CLASS=7 exposes three thrust motors plus tail', () {
      final built = ArduPilotMotorLayout.buildMotorTestSlots({
        'FRAME_CLASS': 7,
        'FRAME_TYPE': 0,
        'SERVO1_FUNCTION': 33,
        'SERVO2_FUNCTION': 34,
        'SERVO4_FUNCTION': 36,
        'SERVO7_FUNCTION': 39,
      });
      expect(built.expectedCount, 3);
      expect(built.excluded, isEmpty);
      expect(
        built.slots.map((s) => s.motorNumber).toList(),
        [1, 4, 7, 2],
      );
    });

    test('Hexa-X exposes six motor test slots in MP test order', () {
      final built = ArduPilotMotorLayout.buildMotorTestSlots({
        'FRAME_CLASS': 2,
        'FRAME_TYPE': 1,
        for (int i = 1; i <= 6; i++) 'SERVO${i}_FUNCTION': 32 + i,
      });
      expect(built.expectedCount, 6);
      expect(built.slots.length, 6);
      expect(built.excluded, isEmpty);
      expect(
        built.slots.map((s) => s.testOrder).toList(),
        [1, 2, 3, 4, 5, 6],
      );
      expect(
        built.slots.map((s) => s.motorNumber).toList(),
        [5, 1, 4, 6, 2, 3],
      );
    });

    test('Octa-X exposes eight motor test slots', () {
      final built = ArduPilotMotorLayout.buildMotorTestSlots({
        'FRAME_CLASS': 3,
        'FRAME_TYPE': 1,
        for (int i = 1; i <= 8; i++) 'SERVO${i}_FUNCTION': 32 + i,
      });
      expect(built.expectedCount, 8);
      expect(built.slots.length, 8);
      expect(built.excluded, isEmpty);
      expect(
        built.slots.map((s) => s.testOrder).toList(),
        [1, 2, 3, 4, 5, 6, 7, 8],
      );
    });

    test('Y6 exposes six motor test slots', () {
      final built = ArduPilotMotorLayout.buildMotorTestSlots({
        'FRAME_CLASS': 5,
        'FRAME_TYPE': 0,
        for (int i = 1; i <= 6; i++) 'SERVO${i}_FUNCTION': 32 + i,
      });
      expect(built.expectedCount, 6);
      expect(built.slots.length, 6);
      expect(built.excluded, isEmpty);
      expect(
        built.slots.map((s) => s.testOrder).toList(),
        [1, 2, 3, 4, 5, 6],
      );
    });

    test('standard TRI wiring Motor1-3 on SERVO1-3', () {
      final built = ArduPilotMotorLayout.buildMotorTestSlots({
        'Q_FRAME_CLASS': 7,
        'Q_FRAME_TYPE': 0,
        'SERVO1_FUNCTION': 33,
        'SERVO2_FUNCTION': 34,
        'SERVO3_FUNCTION': 35,
      });
      expect(built.slots.length, 2);
      expect(built.excluded.single.motorNumber, 3);
    });

    test('usesBoardMotorTestMode only for ArduSub', () {
      expect(
        ArduPilotMotorLayout.usesBoardMotorTestMode(
          autopilotType: 3,
          mavType: 12,
        ),
        isTrue,
      );
      expect(
        ArduPilotMotorLayout.usesBoardMotorTestMode(
          autopilotType: 3,
          mavType: 2,
        ),
        isFalse,
      );
    });
  });
}
