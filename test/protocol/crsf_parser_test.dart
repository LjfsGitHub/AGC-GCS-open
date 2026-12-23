import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/models/telemetry_data.dart';
import 'package:agc_flutter/protocol/crsf_parser.dart';

/// 构造完整 CRSF 帧：[sync][len][type][payload...][crc]
List<int> _buildCrsfFrame(int type, List<int> payload) {
  final body = <int>[type, ...payload];
  var crc = 0;
  for (final b in body) {
    crc ^= b;
    for (var j = 0; j < 8; j++) {
      if ((crc & 0x80) != 0) {
        crc = ((crc << 1) ^ 0xD5) & 0xFF;
      } else {
        crc = (crc << 1) & 0xFF;
      }
    }
  }
  // len = type + payload + crc
  return [0xC8, body.length + 1, ...body, crc];
}

void main() {
  group('CrsfParser altitude', () {
    test('GPS altitude stored in mm for HUD', () {
      final telem = TelemetryData();
      final parser = CrsfParser(telem);

      // lat=0, lon=0, speed=0, heading=0, alt=1050m+1000 offset, sats=8
      final gpsPayload = <int>[
        0, 0, 0, 0, // lat
        0, 0, 0, 0, // lon
        0, 0, // speed
        0, 0, // heading
        0x04, 0x1A, // 1050 = 50m + 1000
        8, // sats
      ];
      parser.parseData(_buildCrsfFrame(0x02, gpsPayload));

      expect(telem.altitudeM, closeTo(50.0, 0.01));
      expect(telem.relativeAltitudeM, closeTo(0.0, 0.01));
    });

    test('baro altitude overrides GPS and updates relative', () {
      final telem = TelemetryData();
      final parser = CrsfParser(telem);

      final gpsPayload = <int>[
        0, 0, 0, 0,
        0, 0, 0, 0,
        0, 0,
        0, 0,
        0x04, 0x1A, // 50m ASL
        8,
      ];
      parser.parseData(_buildCrsfFrame(0x02, gpsPayload));

      // high bit set: 55 meters
      final baroPayload = <int>[0x80, 0x37]; // 0x8037 & 0x7FFF = 55
      parser.parseData(_buildCrsfFrame(0x09, baroPayload));

      expect(telem.altitudeM, closeTo(55.0, 0.01));
      expect(telem.relativeAltitudeM, closeTo(5.0, 0.01));
    });
  });

  group('CrsfParser passthrough armed', () {
    test('AP_STATUS 0x5001 sets baseMode armed bit', () {
      final telem = TelemetryData();
      final parser = CrsfParser(telem);

      // sub_type=0xF0, appid=0x5001 LE, data=armed bit 8 set LE
      final payload = <int>[
        0xF0,
        0x01, 0x50, // appid 0x5001
        0x00, 0x01, 0x00, 0x00, // data with bit 8
      ];
      parser.parseData(_buildCrsfFrame(0x80, payload));

      expect(telem.isArmed, isTrue);
    });
  });

  group('CrsfParser airspeed', () {
    test('0x0A converts hecto-km/h to m/s', () {
      final telem = TelemetryData();
      final parser = CrsfParser(telem);

      // 360 = 36.0 km/h = 10 m/s
      final payload = <int>[0x01, 0x68];
      parser.parseData(_buildCrsfFrame(0x0A, payload));

      expect(telem.airSpeed, closeTo(10.0, 0.01));
    });
  });
}
