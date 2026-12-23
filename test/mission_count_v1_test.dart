import 'package:agc_flutter/protocol/mavlink_command_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('MAVLink1 MISSION_COUNT uses classic 4-byte payload', () {
    final bytes = MavlinkCommandBuilder.serializeMissionCountV1(
      count: 3,
      targetSystem: 1,
      targetComponent: 1,
      sequence: 6,
      systemId: 255,
      componentId: 0,
    );

    expect(bytes.length, 12);
    expect(bytes[0], 0xFE);
    expect(bytes[1], 4);
    expect(bytes[2], 6);
    expect(bytes[3], 255);
    expect(bytes[4], 0);
    expect(bytes[5], 44);
    expect(bytes[6], 3);
    expect(bytes[7], 0);
    expect(bytes[8], 1);
    expect(bytes[9], 1);
    expect(bytes, [0xFE, 0x04, 0x06, 0xFF, 0x00, 0x2C, 0x03, 0x00, 0x01, 0x01, 0x19, 0x9D]);
  });
}
