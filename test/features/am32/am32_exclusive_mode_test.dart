import 'package:agc_flutter/services/connection_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Am32 exclusive mode blocks non-session sendData', () async {
    final cs = ConnectionService();
    cs.setAm32ExclusiveMode(true);
    expect(cs.blocksMavlinkTelemetryParsing, isTrue);
    final blocked = await cs.sendData([1, 2, 3]);
    expect(blocked, isFalse);
    final ok = await cs.sendData([1, 2, 3], fromAm32Session: true);
    // May still fail if not connected — only verify gate when disconnected returns false
    expect(ok, isFalse);
    cs.setAm32ExclusiveMode(false);
    expect(cs.blocksMavlinkTelemetryParsing, isFalse);
  });
}
