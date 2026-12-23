import 'dart:typed_data';

import 'package:agc_flutter/protocol/mavlink_payload_decoder.dart';
import 'package:dart_mavlink/dialects/common.dart' as common;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MavlinkPayloadDecoder', () {
    test('decodes ATTITUDE (30) fields', () {
      const roll = 0.12;
      const pitch = -0.05;
      const yaw = 1.57;
      final msg = common.Attitude(
        timeBootMs: 12345,
        roll: roll,
        pitch: pitch,
        yaw: yaw,
        rollspeed: 0.01,
        pitchspeed: 0.02,
        yawspeed: 0.03,
      );
      final payload = msg.serialize().buffer.asUint8List();
      final fields = MavlinkPayloadDecoder.decode(30, payload);
      final byName = {for (final f in fields) f.name: f.displayValue};

      expect(byName['roll'], roll.toStringAsFixed(6));
      expect(byName['pitch'], pitch.toStringAsFixed(6));
      expect(byName['yaw'], yaw.toStringAsFixed(6));
      expect(byName['timeBootMs'], '12345');
    });

    test('decodes VIBRATION (241) fields', () {
      final msg = common.Vibration(
        timeUsec: 999,
        vibrationX: 12.5,
        vibrationY: 8.0,
        vibrationZ: 3.2,
        clipping0: 1,
        clipping1: 2,
        clipping2: 3,
      );
      final payload = msg.serialize().buffer.asUint8List();
      final fields = MavlinkPayloadDecoder.decode(241, payload);
      final byName = {for (final f in fields) f.name: f.displayValue};

      expect(byName['vibrationX'], '12.500000');
      expect(byName['vibrationY'], '8.000000');
      expect(byName['vibrationZ'], '3.200000');
      expect(byName['clipping0'], '1');
      expect(byName['clipping1'], '2');
      expect(byName['clipping2'], '3');
    });

    test('unknown message falls back to hex', () {
      final payload = Uint8List.fromList([0x01, 0x02]);
      final fields = MavlinkPayloadDecoder.decode(99999, payload);
      expect(fields.length, 1);
      expect(fields.first.name, 'payload_hex');
      expect(fields.first.displayValue, '01 02');
    });
  });
}
