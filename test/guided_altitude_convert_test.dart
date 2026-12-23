import 'package:agc_flutter/models/mission_alt_mode.dart';
import 'package:agc_flutter/utils/guided_altitude_convert.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GuidedAltitudeConvert', () {
    test('relative frame unchanged', () {
      expect(
        GuidedAltitudeConvert.toRelativeHomeM(
          altM: 50,
          frame: GuidedAltFrame.relative,
          homeMslM: 100,
        ),
        50,
      );
    });

    test('absolute frame subtracts home MSL', () {
      expect(
        GuidedAltitudeConvert.toRelativeHomeM(
          altM: 150,
          frame: GuidedAltFrame.absolute,
          homeMslM: 100,
        ),
        50,
      );
    });

    test('terrain frame uses terrain at target', () {
      expect(
        GuidedAltitudeConvert.toRelativeHomeM(
          altM: 30,
          frame: GuidedAltFrame.terrain,
          homeMslM: 100,
          terrainMslAtTargetM: 120,
        ),
        50,
      );
    });
  });
}
