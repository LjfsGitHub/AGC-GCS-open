import 'package:agc_flutter/physical_joystick/haptic/haptic_effect.dart';
import 'package:agc_flutter/physical_joystick/haptic/haptic_pattern_engine.dart';
import 'package:agc_flutter/physical_joystick/haptic/telemetry_ffb_mapper.dart';
import 'package:agc_flutter/providers/vibration_provider.dart';
import 'package:agc_flutter/physical_joystick/haptic/haptic_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HapticPatternEngine', () {
    final engine = HapticPatternEngine();

    test('maps emergency STATUSTEXT to triple heavy', () {
      final req = engine.alertFromStatustext(severity: 0, gain: 1.0);
      expect(req, isNotNull);
      expect(req!.left, greaterThan(0.9));
    });

    test('detects RC loss SYSTEM alert', () {
      expect(engine.isRcLossAlert('RC信号丢失', 'SYSTEM'), isTrue);
      expect(engine.isRcLossAlert('hello', 'STATUSTEXT'), isFalse);
    });
  });

  group('TelemetryFfbMapper', () {
    const config = HapticConfig(
      intensityGain: 0.7,
      telemetryDeadband: 1.0,
      telemetryMaxMagnitude: 60,
      telemetrySmoothing: 0.5,
      continuousRumbleCap: 0.55,
      telemetryTriAxisMapping: true,
    );

    test('deadband suppresses at or below threshold', () {
      final mapper = TelemetryFfbMapper();
      final provider = VibrationProvider()
        ..updateFromMessage(x: 1, y: 0.5, z: 0.5, clip0: 0, clip1: 0, clip2: 0);
      mapper.ingestVibration(provider);
      final req = mapper.rumbleTick(config: config);
      expect(req.left, 0);
      expect(req.right, 0);
    });

    test('value above 1 produces rumble', () {
      final mapper = TelemetryFfbMapper();
      final provider = VibrationProvider()
        ..updateFromMessage(x: 3, y: 2, z: 2, clip0: 0, clip1: 0, clip2: 0);
      mapper.ingestVibration(provider);
      HapticContinuousRequest req = const HapticContinuousRequest(left: 0, right: 0);
      for (var i = 0; i < 6; i++) {
        req = mapper.rumbleTick(config: config);
      }
      expect(req.triAxis, isTrue);
      expect(req.axisX, greaterThan(0.04));
      expect(req.axisY, greaterThan(0.04));
    });

    test('smoothly ramps toward vibration level', () {
      final mapper = TelemetryFfbMapper();
      final provider = VibrationProvider()
        ..updateFromMessage(x: 40, y: 35, z: 20, clip0: 0, clip1: 0, clip2: 0);
      mapper.ingestVibration(provider);

      var last = 0.0;
      for (var i = 0; i < 8; i++) {
        final req = mapper.rumbleTick(config: config);
        expect(req.left, greaterThanOrEqualTo(last));
        last = req.left;
      }
      expect(last, greaterThan(0.1));
      expect(last, lessThanOrEqualTo(config.continuousRumbleCap));
    });

    test('high vibration maps below cap with curve', () {
      final mapper = TelemetryFfbMapper();
      final provider = VibrationProvider()
        ..updateFromMessage(x: 70, y: 65, z: 55, clip0: 0, clip1: 0, clip2: 0);
      mapper.ingestVibration(provider);
      HapticContinuousRequest req = const HapticContinuousRequest(left: 0, right: 0);
      for (var i = 0; i < 20; i++) {
        req = mapper.rumbleTick(config: config);
      }
      expect(req.left, greaterThan(0.15));
      expect(req.left, lessThanOrEqualTo(config.continuousRumbleCap));
    });

    test('tri-axis keeps X/Y/Z separate', () {
      final mapper = TelemetryFfbMapper();
      final provider = VibrationProvider()
        ..updateFromMessage(x: 30, y: 5, z: 50, clip0: 0, clip1: 0, clip2: 0);
      mapper.ingestVibration(provider);
      HapticContinuousRequest req = const HapticContinuousRequest(left: 0, right: 0);
      for (var i = 0; i < 12; i++) {
        req = mapper.rumbleTick(config: config);
      }
      expect(req.axisZ, greaterThan(req.axisY ?? 0));
      expect(req.axisX, greaterThan(req.axisY ?? 0));
    });

    test('clipping spike requires vibration above deadband', () {
      final mapper = TelemetryFfbMapper();
      final provider = VibrationProvider()
        ..updateFromMessage(x: 1, y: 1, z: 1, clip0: 2, clip1: 0, clip2: 0);
      expect(
        mapper.clippingSpike(
          provider: provider,
          prevClipSum: 0,
          config: config,
        ),
        isFalse,
      );
      provider.updateFromMessage(x: 25, y: 1, z: 1, clip0: 3, clip1: 0, clip2: 0);
      expect(
        mapper.clippingSpike(
          provider: provider,
          prevClipSum: 2,
          config: config,
        ),
        isTrue,
      );
    });
  });
}
