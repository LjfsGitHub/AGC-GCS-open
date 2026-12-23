import 'package:agc_flutter/physical_joystick/models/physical_input_device.dart';
import 'package:agc_flutter/physical_joystick/models/rc_function.dart';
import 'package:agc_flutter/physical_joystick/playstation_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlayStationProfile', () {
    test('detects DualSense by name and Sony VID', () {
      expect(
        PlayStationProfile.detect(
          name: 'DualSense Wireless Controller',
          vendorId: 0x054C,
        ),
        PlayStationProfileKind.dualsense,
      );
    });

    test('detects DS4 from wireless controller name', () {
      expect(
        PlayStationProfile.detect(name: 'Wireless Controller'),
        PlayStationProfileKind.ds4,
      );
    });

    test('applies configured haptic boost for PS only', () {
      expect(
        PlayStationProfile.effectiveGain(
          PlayStationProfileKind.generic,
          optimizeEnabled: true,
          configuredBoost: 1.5,
        ),
        1.0,
      );
      final ds4 = PlayStationProfile.effectiveGain(
        PlayStationProfileKind.ds4,
        optimizeEnabled: true,
        configuredBoost: 1.35,
      );
      expect(ds4, closeTo(1.35, 0.001));
      final dualsense = PlayStationProfile.effectiveGain(
        PlayStationProfileKind.dualsense,
        optimizeEnabled: true,
        configuredBoost: 1.35,
      );
      expect(dualsense, closeTo(1.35 * 1.08, 0.001));
    });

    test('shaping curve boosts low PS intensity', () {
      final generic = PlayStationProfile.shapingCurve(0.2, PlayStationProfileKind.generic);
      final ps = PlayStationProfile.shapingCurve(0.2, PlayStationProfileKind.ds4);
      expect(ps, greaterThan(generic));
    });

    test('minFeel differs by profile', () {
      expect(
        PlayStationProfile.minFeelForProfile(PlayStationProfileKind.dualsense),
        lessThan(
          PlayStationProfile.minFeelForProfile(PlayStationProfileKind.generic),
        ),
      );
    });

    test('mode2 preset maps PS stick axes', () {
      const device = PhysicalInputDevice(
        id: 'android:grp:wireless_controller',
        name: 'Wireless Controller',
        axisCount: 4,
        buttonCount: 12,
        isGamepad: true,
        vendorId: 0x054C,
        controllerProfile: 'playstation_ds4',
      );
      final preset = PlayStationProfile.mode2PresetForDevice(device);
      expect(preset.txMode.number, 2);
      expect(preset.axisMappings[RcFunction.yaw]?.axisIndex, 0);
      expect(preset.axisMappings[RcFunction.throttle]?.axisIndex, 1);
      expect(preset.axisMappings[RcFunction.roll]?.axisIndex, 2);
      expect(preset.axisMappings[RcFunction.pitch]?.axisIndex, 3);
    });
  });
}
