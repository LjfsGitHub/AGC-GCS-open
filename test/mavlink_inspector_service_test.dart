import 'dart:typed_data';

import 'package:agc_flutter/services/mavlink_inspector_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MavlinkInspectorService', () {
    test('frequency EMA matches QGC formula', () {
      final msg = InspectorMessageState(messageId: 30, name: 'ATTITUDE');
      msg.count = 10;
      msg.updateFreq();
      expect(msg.actualRateHz, closeTo(8.0, 0.001));

      msg.count = 20;
      msg.updateFreq();
      expect(msg.actualRateHz, closeTo(9.6, 0.001));
    });

    test('onMessage increments count when enabled', () {
      final service = MavlinkInspectorService();
      service.setEnabled(true);
      final payload = Uint8List(28);

      service.onMessage(
        systemId: 1,
        componentId: 1,
        messageId: 30,
        payload: payload,
        timestampMs: 1000,
      );

      final msg = service.activeComponent?.messages[30];
      expect(msg, isNotNull);
      expect(msg!.count, 1);
      service.dispose();
    });

    test('plot buffer caps at 3000 points', () {
      final field = InspectorFieldState(
        name: 'roll',
        type: 'float',
        displayValue: '0',
      );
      field.plot1 = true;
      for (var i = 0; i < kInspectorPlotBufferMax + 100; i++) {
        field.addPlotSample(i.toDouble(), i.toDouble(), chart1: true);
      }
      expect(field.plot1Data.length, kInspectorPlotBufferMax);
    });
  });
}
