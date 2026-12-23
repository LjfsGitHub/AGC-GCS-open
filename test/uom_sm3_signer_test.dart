import 'dart:convert';
import 'dart:typed_data';

import 'package:agc_flutter/features/uom/uom_sm3_signer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('SM3 digest known vector abc', () {
    final signer = UomSm3Signer();
    final digest = signer.digestHex(Uint8List.fromList(utf8.encode('abc')));
    expect(
      digest,
      equals(
          '66c7f0f462eeedd9d1f2d46bdc10e4e24167c4875cf2f7a2297da02b8f4ba8e0'),
    );
  });

  test('HMAC-SM3 is deterministic', () {
    final signer = UomSm3Signer();
    final s1 = signer.hmacHex(
      appKey: 'test_key',
      requestBodyHexStringNoSpace: 'FF2048FFFF',
    );
    final s2 = signer.hmacHex(
      appKey: 'test_key',
      requestBodyHexStringNoSpace: 'FF2048FFFF',
    );
    expect(s1, equals(s2));
    expect(s1.length, equals(64));
  });
}
