import 'package:agc_flutter/services/video/video_capability_matrix.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('VideoCapabilityMatrix.supports', () {
    test('android recording capability is enabled', () {
      expect(VideoCapabilityMatrix.supports('android', 'recording'), isTrue);
    });

    test('unknown platform returns false', () {
      expect(
          VideoCapabilityMatrix.supports('unknown-os', 'recording'), isFalse);
    });

    test('unknown capability returns false', () {
      expect(VideoCapabilityMatrix.supports('android', 'not_exists'), isFalse);
    });

    test('openipc is android and windows only', () {
      expect(VideoCapabilityMatrix.supports('android', 'openipc'), isTrue);
      expect(VideoCapabilityMatrix.supports('windows', 'openipc'), isTrue);
      expect(VideoCapabilityMatrix.supports('ios', 'openipc'), isFalse);
      expect(VideoCapabilityMatrix.supports('macos', 'openipc'), isFalse);
    });
  });
}
