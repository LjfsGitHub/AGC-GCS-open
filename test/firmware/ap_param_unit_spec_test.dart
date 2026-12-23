import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/firmware/apm/ap_copter_47_parameter_profile.dart';
import 'package:agc_flutter/firmware/apm/ap_param_unit_spec.dart';
import 'package:agc_flutter/firmware/apm/ap_plane_47_parameter_profile.dart';
import 'package:agc_flutter/utils/ap_firmware_version.dart';

void main() {
  test('LAND_SPEED 4.6 cm/s ↔ UI m/s', () {
    const legacy = 'LAND_SPEED';
    expect(
      ApParamUnitSpec.firmwareToUi(
        legacy,
        50,
        isPlaneContext: false,
        uses47OnFc: false,
        readFrom47Name: false,
      ),
      0.5,
    );
    final write = ApParamUnitSpec.uiToFirmwareWrite(
      legacy,
      0.5,
      isPlaneContext: false,
      version: const ApFirmwareVersion(major: 4, minor: 6),
      parameters: const {},
    );
    expect(write?.key, 'LAND_SPEED');
    expect(write?.value, 50);
  });

  test('LAND_SPEED 4.7 → LAND_SPD_MS', () {
    const legacy = 'LAND_SPEED';
    final write = ApParamUnitSpec.uiToFirmwareWrite(
      legacy,
      0.5,
      isPlaneContext: false,
      version: const ApFirmwareVersion(major: 4, minor: 7),
      parameters: const {'ARMING_SKIPCHK': 0},
    );
    expect(write?.key, 'LAND_SPD_MS');
    expect(write?.value, 0.5);
  });

  test('Q_LAND_SPEED Plane 4.7 → Q_LAND_FINAL_SPD', () {
    final mapped = ApPlane47ParameterProfile.writeFromLegacy('Q_LAND_SPEED', 50);
    expect(mapped?.key, 'Q_LAND_FINAL_SPD');
    expect(mapped?.value, 0.5);
  });

  test('ANGLE_MAX centideg ↔ deg UI', () {
    expect(
      ApParamUnitSpec.uiToLegacyCanonical('ANGLE_MAX', 45),
      4500,
    );
    expect(
      ApParamUnitSpec.firmwareToUi(
        'ANGLE_MAX',
        4500,
        isPlaneContext: false,
        uses47OnFc: false,
        readFrom47Name: false,
      ),
      45,
    );
  });

  test('expand read names includes 4.7 aliases', () {
    final names = ApCopter47ParameterProfile.expandReadNames(['LAND_SPEED']);
    expect(names, contains('LAND_SPD_MS'));
  });
}
