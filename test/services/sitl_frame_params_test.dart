import 'package:agc_flutter/services/sitl_frame_params.dart';
import 'package:agc_flutter/services/sitl_vehicle_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SitlFrameParams', () {
    test('fallbackForFrame maps common multirotor frames', () {
      expect(SitlFrameParams.fallbackForFrame('quad'), (1, 0));
      expect(SitlFrameParams.fallbackForFrame('X'), (1, 1));
      expect(SitlFrameParams.fallbackForFrame('hexa'), (2, 0));
      expect(SitlFrameParams.fallbackForFrame('hexax'), (2, 1));
      expect(SitlFrameParams.fallbackForFrame('tri'), (7, 0));
      expect(SitlFrameParams.fallbackForFrame('y6'), (5, 0));
      expect(SitlFrameParams.fallbackForFrame('wide'), (1, 2));
      expect(SitlFrameParams.fallbackForFrame('octax'), (3, 1));
      expect(SitlFrameParams.fallbackForFrame('y6b'), (5, 10));
    });

    test('resolveForVehicle uses fallback when parm chain incomplete', () {
      final resolved = SitlFrameParams.resolveForVehicle(SitlVehicleProfile.copterHexa);
      expect(resolved, (2, 0));
    });

    test('frameParamMapForProfile returns FRAME keys for multirotor', () {
      final map = SitlFrameParams.frameParamMapForProfile(SitlVehicleProfile.copterX);
      expect(map, isNotNull);
      expect(map!['FRAME_CLASS'], 1);
      expect(map['FRAME_TYPE'], 1);
    });

    test('frameParamMapForProfile is null for fixed wing', () {
      expect(
        SitlFrameParams.frameParamMapForProfile(SitlVehicleProfile.plane),
        isNull,
      );
    });
  });
}
