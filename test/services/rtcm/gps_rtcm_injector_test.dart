import 'dart:typed_data';

import 'package:agc_flutter/services/rtcm/gps_rtcm_injector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GpsRtcmInjector: length 180 matches MP extra zero-length fragment', () {
    final data = Uint8List(180);
    for (var i = 0; i < 180; i++) {
      data[i] = i % 256;
    }
    final (pkts, next) = GpsRtcmInjector.buildRtcmPackets(
      data: data,
      length: 180,
      injectSeqNo: 3,
    );
    expect(pkts.length, 2);
    expect(pkts[0].len, 180);
    expect(pkts[1].len, 0);
    expect(next, 4);
  });

  test('GpsRtcmInjector: short message single packet', () {
    final data = Uint8List.fromList([1, 2, 3, 4, 5]);
    final (pkts, next) = GpsRtcmInjector.buildRtcmPackets(
      data: data,
      length: 5,
      injectSeqNo: 0,
    );
    expect(pkts.length, 1);
    expect(pkts[0].len, 5);
    expect(next, 1);
  });
}
