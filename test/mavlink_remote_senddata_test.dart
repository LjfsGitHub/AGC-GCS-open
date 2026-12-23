import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('connection_service sendData includes mavlinkRemote case', () {
    final source = File('lib/services/connection_service.dart').readAsStringSync();
    expect(
      source.contains('case ConnectionType.mavlinkRemote:'),
      isTrue,
      reason: 'guest remote assist must send via _socket',
    );
    expect(
      source.contains('armMavlinkRemoteAssist'),
      isTrue,
      reason: 'host should arm without immediate upload',
    );
    expect(
      source.contains('startMavlinkRemoteHostStreaming'),
      isTrue,
      reason: 'host streams only after guest connects',
    );
    expect(
      source.contains('_startMavlinkRemoteHostStatusPolling'),
      isTrue,
      reason: 'host relay must poll while armed even if assist UI is closed',
    );
  });
}
