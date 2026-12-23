import 'package:agc_flutter/features/uom/uom_packet_encoder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('packet encoder outputs type/version/length/flags', () {
    final encoder = UomPacketEncoder();
    final packet = encoder.encode(
      items: <int, List<int>>{
        1: List<int>.filled(20, 0x41),
        2: List<int>.filled(8, 0x42),
        8: List<int>.filled(8, 0x11),
        20: List<int>.filled(6, 0x22),
      },
      versionMinor: 2,
    );
    expect(packet.first, equals(0xFF));
    expect(packet[1], equals(0x22)); // 00100010 => V1.2
    expect(packet[2], equals(42)); // 内容项长度
    expect(packet.length, greaterThan(42));
  });
}
