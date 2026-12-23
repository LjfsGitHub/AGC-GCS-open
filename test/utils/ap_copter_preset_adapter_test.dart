import 'package:agc_flutter/utils/ap_copter_preset_adapter.dart';
import 'package:agc_flutter/utils/ap_firmware_version.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ApFirmwareVersion', () {
    test('parse V4.6.3', () {
      final v = ApFirmwareVersion.parse('V4.6.3');
      expect(v, isNotNull);
      expect(v!.major, 4);
      expect(v.minor, 6);
      expect(v.usesCopterSiUnits, isFalse);
      expect(v.usesCopterLegacyUnits, isTrue);
    });

    test('4.7 uses SI units flag', () {
      final v = ApFirmwareVersion.parse('V4.7.0-beta3');
      expect(v!.usesCopterSiUnits, isTrue);
    });
  });

  group('ApCopterPresetAdapter', () {
    test('4.6 keeps ANGLE_MAX centidegrees', () {
      final out = ApCopterPresetAdapter.adapt(
        canonical: {'ANGLE_MAX': 4500.0, 'ATC_RAT_RLL_P': 0.1},
        version: ApFirmwareVersion.parse('V4.6.3'),
        fcParameters: {'ANGLE_MAX': 3000, 'ATC_RAT_RLL_P': 0.08},
      );
      expect(out['ANGLE_MAX'], 4500.0);
      expect(out.containsKey('ATC_ANGLE_MAX'), isFalse);
    });

    test('4.7 maps ANGLE_MAX to ATC_ANGLE_MAX degrees', () {
      final out = ApCopterPresetAdapter.adapt(
        canonical: {'ANGLE_MAX': 4500.0, 'PILOT_SPEED_UP': 300.0},
        version: ApFirmwareVersion.parse('V4.7.0'),
        fcParameters: {
          'ATC_ANGLE_MAX': 30.0,
          'PILOT_SPD_UP': 2.0,
        },
      );
      expect(out['ATC_ANGLE_MAX'], 45.0);
      expect(out['PILOT_SPD_UP'], 3.0);
    });

    test('4.7 maps waypoint speed to the verified WP_SPD name', () {
      final out = ApCopterPresetAdapter.adapt(
        canonical: {'WPNAV_SPEED': 500.0, 'RTL_SPEED': 300.0},
        version: ApFirmwareVersion.parse('V4.7.1'),
        fcParameters: {'WP_SPD': 5.0, 'RTL_SPEED_MS': 3.0},
      );
      expect(out, {'WP_SPD': 5.0, 'RTL_SPEED_MS': 3.0});
    });

    test('does not convert an unsafe disabled ARMING_CHECK preset to -1', () {
      final out = ApCopterPresetAdapter.adapt(
        canonical: {'ARMING_CHECK': 0.0},
        version: ApFirmwareVersion.parse('V4.7.1'),
        fcParameters: {'ARMING_SKIPCHK': 0},
      );
      expect(out, isEmpty);
    });

    test('4.6 also drops the unsafe disabled ARMING_CHECK preset', () {
      final out = ApCopterPresetAdapter.adapt(
        canonical: {'ARMING_CHECK': 0.0, 'ANGLE_MAX': 4500.0},
        version: ApFirmwareVersion.parse('V4.6.3'),
        fcParameters: {'ARMING_CHECK': 1, 'ANGLE_MAX': 3000},
      );
      expect(out, {'ANGLE_MAX': 4500.0});
    });

    test('renames legacy filter param names', () {
      final out = ApCopterPresetAdapter.adapt(
        canonical: {
          'ATC_RAT_RLL_FILT': 20.0,
          'INS_GYRO_FILT': 30.0,
        },
        version: ApFirmwareVersion.parse('V4.5.7'),
        fcParameters: {
          'ATC_RAT_RLL_FLTT': 15.0,
          'INS_GYRO_FILTER': 20.0,
        },
      );
      expect(out['ATC_RAT_RLL_FLTT'], 20.0);
      expect(out['INS_GYRO_FILTER'], 30.0);
    });

    test('drops params not on FC', () {
      final out = ApCopterPresetAdapter.adapt(
        canonical: {'WPNAV_SPEED': 500.0, 'RTL_LOITER_RAD': 200.0},
        version: ApFirmwareVersion.parse('V4.5.4'),
        fcParameters: {'RTL_ALT': 1000},
      );
      expect(out.isEmpty, isTrue);
    });
  });
}
