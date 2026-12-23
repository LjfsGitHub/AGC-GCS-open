import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/firmware/px4/px4_custom_mode.dart';
import 'package:agc_flutter/firmware/px4/px4_flight_mode_codec.dart';
import 'package:agc_flutter/protocol/mavlink_data_decoder.dart';

void main() {
  group('Px4CustomMode constants (QGC alignment)', () {
    test('MANUAL is main_mode 1 << 16', () {
      expect(Px4CustomMode.manual, 65536);
      expect(Px4CustomMode.mainModeFromCustom(Px4CustomMode.manual), 1);
    });

    test('STABILIZED is main_mode 7 << 16', () {
      expect(Px4CustomMode.stabilized, 7 << 16);
    });

    test('AUTO_MISSION encodes main+sub', () {
      expect(Px4CustomMode.autoMission, (4 << 16) | (4 << 24));
    });

    test('AUTO_RTL', () {
      expect(Px4CustomMode.autoRtl, (4 << 16) | (5 << 24));
    });
  });

  group('Px4FlightModeCodec', () {
    test('decode MANUAL', () {
      expect(
        Px4FlightModeCodec.flyModeFromCustomMode(Px4CustomMode.manual),
        FlyMode.MANUAL,
      );
      expect(
        Px4FlightModeCodec.labelForCustomMode(Px4CustomMode.manual),
        'MANUAL',
      );
    });

    test('decode AUTO_MISSION', () {
      expect(
        Px4FlightModeCodec.flyModeFromCustomMode(Px4CustomMode.autoMission),
        FlyMode.MISSION,
      );
      expect(
        Px4FlightModeCodec.labelForCustomMode(Px4CustomMode.autoMission),
        'MISSION',
      );
    });

    test('settable modes use full uint32 values', () {
      for (final e in Px4FlightModeCodec.settableModes) {
        expect(e.key, greaterThan(0xffff),
            reason: '${e.value} must not be AP low-16 encoding');
      }
    });

    test('rtl and land modes', () {
      expect(Px4FlightModeCodec.rtlCustomMode(), Px4CustomMode.autoRtl);
      expect(Px4FlightModeCodec.landCustomMode(), Px4CustomMode.autoLand);
    });
  });
}
