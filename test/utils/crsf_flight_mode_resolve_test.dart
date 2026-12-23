import 'package:agc_flutter/protocol/mavlink_data_decoder.dart';
import 'package:agc_flutter/utils/crsf_flight_mode_resolve.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps ArduPilot CRSF short mode names', () {
    expect(resolveCrsfFlightModeLabel('STAB'), 'STABILIZE');
    expect(resolveCrsfFlightModeLabel('ALTH'), 'ALT_HOLD');
    expect(resolveCrsfFlightModeLabel('LOIT'), 'LOITER');
    expect(resolveCrsfFlightModeLabel('RTL '), 'RTL');
    expect(resolveCrsfFlightModeLabel('SRTL'), 'SMART_RTL');
  });

  test('resolveCrsfFlyMode maps to FlyMode enum', () {
    expect(resolveCrsfFlyMode('STAB'), FlyMode.STABILIZE);
    expect(resolveCrsfFlyMode('GUID'), FlyMode.GUIDED);
    expect(resolveCrsfFlyMode('AUTO'), FlyMode.MISSION);
  });

  test('unknown CRSF mode keeps uppercase raw label', () {
    expect(resolveCrsfFlightModeLabel('CUST'), 'CUST');
  });
}
