import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/protocol_parse_isolate_probe.dart';

void main() {
  test('ProtocolParseIsolateProbe counts MAVLink, MSP and CRSF frames',
      () async {
    final bytes = Uint8List.fromList([
      // MAVLink2 HEARTBEAT-like frame with zero payload, msg id 0.
      0xFD, 0x00, 0x00, 0x00, 0x01, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00,
      // MAVLink2 ATTITUDE-like frame with zero payload, msg id 30.
      0xFD, 0x00, 0x00, 0x00, 0x02, 0x01, 0x01, 0x1E, 0x00, 0x00, 0x00, 0x00,
      // MSP v1 header.
      0x24, 0x4D, 0x3C, 0x00, 0x01,
      // CRSF RC_CHANNELS_PACKED-like frame.
      0xC8, 0x02, 0x16, 0x00,
    ]);

    final result = await ProtocolParseIsolateProbe.analyze(bytes);

    expect(result.bytes, bytes.length);
    expect(result.mavlinkFrames, 2);
    expect(result.mavlinkMessageCounts[0], 1);
    expect(result.mavlinkMessageCounts[30], 1);
    expect(result.mspFrames, 1);
    expect(result.crsfFrames, 1);
    expect(result.elapsedMicroseconds, greaterThanOrEqualTo(0));
  });
}
