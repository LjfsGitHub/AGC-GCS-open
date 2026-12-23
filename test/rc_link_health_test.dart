import 'package:agc_flutter/models/telemetry_data.dart';
import 'package:agc_flutter/utils/rc_link_health.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('valid RC channels => link ok', () {
    final t = TelemetryData()
      ..rcChannelCount = 8
      ..rcChannels = [1500, 1500, 1000, 1500, 1500, 1500, 1500, 1500];
    expect(RcLinkHealth.isGcsRcLinkOk(t), isTrue);
  });

  test('SYS_STATUS RC healthy without RC_CHANNELS => link ok', () {
    const mask = RcLinkHealth.rcReceiverMask;
    final t = TelemetryData()
      ..sensorsPresent = mask
      ..sensorsEnabled = mask
      ..sensorsHealth = mask;
    expect(RcLinkHealth.isGcsRcLinkOk(t), isTrue);
  });

  test('no channels and SYS_STATUS RC unhealthy => link lost', () {
    const mask = RcLinkHealth.rcReceiverMask;
    final t = TelemetryData()
      ..sensorsPresent = mask
      ..sensorsEnabled = mask
      ..sensorsHealth = 0;
    expect(RcLinkHealth.isGcsRcLinkOk(t), isFalse);
  });
}
