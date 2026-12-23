import 'package:agc_flutter/utils/rtsp_validator.dart';
import 'package:flutter_test/flutter_test.dart';

/// 与 tools/rtsp_mock_server 默认地址保持一致。
const kMockRtspUrl = 'rtsp://127.0.0.1:8554/stream';

void main() {
  test('mock RTSP URL passes validator', () {
    expect(RtspValidator.isValid(kMockRtspUrl), isTrue);
    expect(RtspValidator.validate(kMockRtspUrl), isNull);
  });

  test('mock URL host and path', () {
    final uri = Uri.parse(kMockRtspUrl);
    expect(uri.host, '127.0.0.1');
    expect(uri.port, 8554);
    expect(uri.path, '/stream');
  });
}
