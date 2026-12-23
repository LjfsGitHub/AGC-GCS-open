import 'package:agc_flutter/screens/flight_control_settings/output_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('油门 PWM 缓慢变化时每次都触发输出值刷新', () {
    const throttleRamp = [1100, 1102, 1104, 1109];

    for (var i = 1; i < throttleRamp.length; i++) {
      expect(
        shouldRebuildServoOutputPwm(
          throttleRamp[i - 1],
          throttleRamp[i],
        ),
        isTrue,
      );
    }

    expect(shouldRebuildServoOutputPwm(1109, 1109), isFalse);
  });
}
