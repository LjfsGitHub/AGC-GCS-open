import 'package:agc_flutter/physical_joystick/haptic/haptic_config.dart';
import 'package:agc_flutter/physical_joystick/haptic/haptic_pattern_engine.dart';
import 'package:agc_flutter/physical_joystick/playstation_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HapticPatternEngine PS', () {
    final engine = HapticPatternEngine();

    test('emergency alert is asymmetric on PS', () {
      final generic = engine.alertFromStatustext(
        severity: 1,
        gain: 1.0,
        psKind: PlayStationProfileKind.generic,
      );
      final ps = engine.alertFromStatustext(
        severity: 1,
        gain: 1.0,
        psKind: PlayStationProfileKind.ds4,
      );
      expect(generic!.left, equals(generic.right));
      expect(ps!.left, greaterThan(ps.right));
    });

    test('RC loss PS keeps left only', () {
      final ps = engine.rcLoss(
        gain: 1.0,
        psKind: PlayStationProfileKind.dualsense,
      );
      expect(ps.left, greaterThan(0.8));
      expect(ps.right, 0);
    });

    test('armed PS emphasizes right motor', () {
      final ps = engine.armed(
        gain: 1.0,
        psKind: PlayStationProfileKind.ds4,
      );
      expect(ps.right, greaterThan(ps.left));
    });
  });
}
