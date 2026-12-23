import 'dart:typed_data';

import 'package:agc_flutter/features/am32/protocol/four_way_codec.dart';
import 'package:agc_flutter/features/am32/protocol/msp_esc_codec.dart';
import 'package:agc_flutter/features/am32/service/settings_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FourWayCodec', () {
    test('makePackage CRC matches reference shape', () {
      final pkg = FourWayCodec.makePackage(
        FourWayCommand.interfaceTestAlive,
        [0],
        0,
      );
      expect(pkg[0], 0x2F);
      expect(pkg[1], FourWayCommand.interfaceTestAlive.code);
      expect(pkg.length, 8);
    });

    test('parseMessage roundtrip', () {
      final pkg = FourWayCodec.makePackage(
        FourWayCommand.deviceInitFlash,
        [0],
        0,
      );
      // Simulate response: prefix 0x2E with mirrored structure
      final resp = Uint8List.fromList([
        0x2E,
        FourWayCommand.deviceInitFlash.code,
        0,
        0,
        4,
        0x06,
        0x1F,
        0,
        0,
        FourWayAck.ok.code,
        0,
        0,
      ]);
      // Fix checksum on resp
      var crc = 0;
      for (var i = 0; i < 10; i++) {
        crc = FourWayCodec.crc16XmodemUpdate(crc, resp[i]);
      }
      resp[10] = (crc >> 8) & 0xFF;
      resp[11] = crc & 0xFF;
      final parsed = FourWayCodec.parseMessage(resp);
      expect(parsed.isOk, isTrue);
      expect(parsed.params.length, 4);
    });
  });

  group('Am32MspEscCodec', () {
    test('encode and parse MSP v1', () {
      const cmd = 245;
      final enc = Am32MspEscCodec.encodeV1(cmd, Uint8List(0));
      expect(enc[0], 0x24);
      final frame = Am32MspEscCodec.findFrame(enc);
      expect(frame, isNotNull);
      expect(frame!.command, cmd);
    });
  });

  group('Am32SettingsCodec', () {
    test('settings roundtrip', () {
      final settings = {
        'LAYOUT_REVISION': 3,
        'MAIN_REVISION': 2,
        'SUB_REVISION': 19,
        'MOTOR_POLES': 14,
        'STARTUP_MELODY': 'test',
      };
      final buf = Am32SettingsCodec.objectToSettingsArray(settings, 3);
      expect(buf.length, 0xB8);
      final back = Am32SettingsCodec.bufferToSettings(buf, 3);
      expect(back['MOTOR_POLES'], 14);
      expect(back['STARTUP_MELODY'], 'test');
    });
  });
}
