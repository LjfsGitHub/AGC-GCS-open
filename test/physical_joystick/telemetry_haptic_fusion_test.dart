import 'package:agc_flutter/models/telemetry_data.dart';
import 'package:agc_flutter/physical_joystick/haptic/haptic_config.dart';
import 'package:agc_flutter/physical_joystick/haptic/haptic_effect.dart';
import 'package:agc_flutter/physical_joystick/haptic/telemetry_haptic_fusion.dart';
import 'package:agc_flutter/providers/vibration_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TelemetryHapticFusion', () {
    const config = HapticConfig(
      attitudeRumbleEnabled: true,
      attitudeRumbleBlend: 0.2,
      continuousRumbleCap: 0.55,
    );
    final fusion = TelemetryHapticFusion();

    test('attitude blend increases directional motors', () {
      final telemetry = TelemetryData()
        ..roll = 0.5
        ..pitch = 0.2;
      final base = const HapticContinuousRequest(left: 0.1, right: 0.1);
      final out = fusion.fuse(
        base: base,
        config: config,
        telemetry: telemetry,
        vibration: VibrationProvider()
          ..updateFromMessage(
            x: 5,
            y: 5,
            z: 5,
            clip0: 0,
            clip1: 0,
            clip2: 0,
          ),
      );
      expect(out.left, greaterThan(out.right));
    });

    test('IMU fallback inactive when vibration fresh', () {
      final telemetry = TelemetryData()
        ..imuXacc = 20
        ..imuYacc = 5
        ..imuZacc = 12;
      final vib = VibrationProvider()
        ..updateFromMessage(x: 10, y: 10, z: 10, clip0: 0, clip1: 0, clip2: 0);
      final out = fusion.fuse(
        base: const HapticContinuousRequest(left: 0, right: 0),
        config: config.copyWith(
          attitudeRumbleEnabled: false,
          imuFallbackEnabled: true,
        ),
        telemetry: telemetry,
        vibration: vib,
      );
      expect(out.left, 0);
      expect(out.right, 0);
    });
  });
}
