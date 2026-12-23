import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:agc_flutter/protocol/msp/msp_frame.dart';

void main() {
  test('MSPv2 encode -> parse roundtrip', () {
    final parser = MspFrameParser();
    final payload = Uint8List.fromList([0, 0x34, 0x12]);
    final bytes = MspFrame.encodeRequest(code: 0x1003, payload: payload, version: MspProtocolVersion.v2);

    final frames = parser.feed(bytes);
    expect(frames.length, 1);
    final f = frames.single;
    expect(f.version, MspProtocolVersion.v2);
    expect(f.direction, MspDirection.toFc);
    expect(f.code, 0x1003);
    expect(f.payload, payload);
  });

  test('MSPv1 encode -> parse roundtrip', () {
    final parser = MspFrameParser();
    final bytes = MspFrame.encodeRequest(code: 1, payload: Uint8List(0), version: MspProtocolVersion.v1);
    final frames = parser.feed(bytes);
    expect(frames.length, 1);
    final f = frames.single;
    expect(f.version, MspProtocolVersion.v1);
    expect(f.direction, MspDirection.toFc);
    expect(f.code, 1);
    expect(f.payload, Uint8List(0));
  });

  test('Bad checksum should not produce frame', () {
    final parser = MspFrameParser();
    final bytes = MspFrame.encodeRequest(code: 1, payload: Uint8List(0), version: MspProtocolVersion.v1);
    final corrupted = Uint8List.fromList(bytes);
    corrupted[corrupted.length - 1] ^= 0xFF;
    final frames = parser.feed(corrupted);
    expect(frames, isEmpty);
  });
}

