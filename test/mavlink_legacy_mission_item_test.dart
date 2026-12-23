import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:agc_flutter/protocol/mavlink_adapter_listener.dart';

void main() {
  test('forwards legacy MISSION_ITEM payload to mission listeners', () {
    final payload = ByteData(37);
    payload.setFloat32(0, 1.0, Endian.little);
    payload.setFloat32(4, 2.0, Endian.little);
    payload.setFloat32(8, 3.0, Endian.little);
    payload.setFloat32(12, 4.0, Endian.little);
    payload.setFloat32(16, 31.1234567, Endian.little);
    payload.setFloat32(20, 121.1234567, Endian.little);
    payload.setFloat32(24, 80.0, Endian.little);
    payload.setUint16(28, 2, Endian.little);
    payload.setUint16(30, 16, Endian.little);
    payload.setUint8(32, 1);
    payload.setUint8(33, 1);
    payload.setUint8(34, 3);
    payload.setUint8(35, 0);
    payload.setUint8(36, 1);

    final normalizedPayload =
        MavlinkAdapterListener.normalizeLegacyMissionItemPayload(
      payload.buffer.asUint8List().toList(),
    );
    expect(normalizedPayload, isNotNull);
    final normalized =
        ByteData.sublistView(Uint8List.fromList(normalizedPayload!));
    expect(normalized.getUint16(0, Endian.little), 2);
    expect(normalized.getUint16(3, Endian.little), 16);
    expect(normalized.getInt32(23, Endian.little), closeTo(311234567, 5));
    expect(normalized.getInt32(27, Endian.little), closeTo(1211234567, 30));
  });
}
