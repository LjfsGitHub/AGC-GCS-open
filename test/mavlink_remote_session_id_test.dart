import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/dtu_cloud_api_service.dart';

void main() {
  group('Mavlink remote session id', () {
    test('accepts 9-digit numeric ids', () {
      expect(DtuCloudApiService.isValidMavlinkRemoteSessionId('123456789'), isTrue);
      expect(DtuCloudApiService.isValidMavlinkRemoteSessionId('000000001'), isTrue);
      expect(DtuCloudApiService.isValidMavlinkRemoteSessionId(' 384729105 '), isTrue);
    });

    test('rejects legacy long hex ids', () {
      final legacy = 'a' * 64;
      expect(DtuCloudApiService.isValidMavlinkRemoteSessionId(legacy), isFalse);
    });

    test('rejects wrong lengths and non-digits', () {
      expect(DtuCloudApiService.isValidMavlinkRemoteSessionId('12345678'), isFalse);
      expect(DtuCloudApiService.isValidMavlinkRemoteSessionId('1234567890'), isFalse);
      expect(DtuCloudApiService.isValidMavlinkRemoteSessionId('12345678a'), isFalse);
      expect(DtuCloudApiService.isValidMavlinkRemoteSessionId(''), isFalse);
    });
  });
}
