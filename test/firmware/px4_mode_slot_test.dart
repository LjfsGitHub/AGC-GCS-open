import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/firmware/px4/px4_flight_mode_codec.dart';
import 'package:agc_flutter/firmware/px4/px4_custom_mode.dart';

void main() {
  test('COM_FLTMODE stores main_mode not full custom_mode', () {
    const custom = Px4CustomMode.stabilized;
    final main = Px4FlightModeCodec.comFltmodeParamValue(custom);
    expect(main, Px4CustomMode.mainModeFromCustom(custom));
    expect(
      Px4FlightModeCodec.paramMatchesCustomMode(main, custom),
      isTrue,
    );
  });

  test('customModeFromComFltmodeParam round-trip', () {
    const custom = Px4CustomMode.stabilized;
    final main = Px4FlightModeCodec.comFltmodeParamValue(custom);
    final restored = Px4FlightModeCodec.customModeFromComFltmodeParam(main);
    expect(restored, custom);
  });
}
