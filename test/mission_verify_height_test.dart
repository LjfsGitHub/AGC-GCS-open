import 'package:agc_flutter/models/mission_alt_mode.dart';
import 'package:agc_flutter/utils/mission_verify_height.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MissionVerifyHeight', () {
    test('verify off returns default alt', () {
      expect(
        MissionVerifyHeight.computeStoredAltitudeM(
          altMode: MissionAltMode.relative,
          defaultAltM: 50,
          verifyHeight: false,
          srtmWpMsl: 100,
          srtmHomeMsl: 80,
        ),
        50,
      );
    });

    test('relative verify adjusts for terrain delta', () {
      // WP terrain 120m, home terrain 80m, default 50m relative -> 120+50-80=90
      expect(
        MissionVerifyHeight.computeStoredAltitudeM(
          altMode: MissionAltMode.relative,
          defaultAltM: 50,
          verifyHeight: true,
          srtmWpMsl: 120,
          srtmHomeMsl: 80,
        ),
        90,
      );
    });

    test('absolute verify adds default to wp terrain', () {
      expect(
        MissionVerifyHeight.computeStoredAltitudeM(
          altMode: MissionAltMode.absolute,
          defaultAltM: 30,
          verifyHeight: true,
          srtmWpMsl: 100,
          srtmHomeMsl: 80,
        ),
        130,
      );
    });

    test('terrain verify returns default AGL', () {
      expect(
        MissionVerifyHeight.computeStoredAltitudeM(
          altMode: MissionAltMode.terrain,
          defaultAltM: 40,
          verifyHeight: true,
          srtmWpMsl: 100,
          srtmHomeMsl: 80,
        ),
        40,
      );
    });

    test('missing SRTM falls back to default', () {
      expect(
        MissionVerifyHeight.computeStoredAltitudeM(
          altMode: MissionAltMode.relative,
          defaultAltM: 50,
          verifyHeight: true,
          srtmWpMsl: null,
          srtmHomeMsl: 80,
        ),
        50,
      );
    });
  });
}
