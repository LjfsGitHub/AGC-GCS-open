import 'package:agc_flutter/models/telemetry_data.dart';
import 'package:agc_flutter/utils/fc_gps_validity.dart';
import 'package:agc_flutter/services/dtu_cloud_api_service.dart';
import 'package:agc_flutter/utils/dtu_track_merge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isFcGpsFixValid', () {
    test('requires fix type and satellites', () {
      final t = TelemetryData()
        ..latitude = 31.2
        ..longitude = 120.5
        ..gpsFixType = 3
        ..satellitesVisible = 10;
      expect(isFcGpsFixValid(t), isTrue);
    });

    test('rejects no fix', () {
      final t = TelemetryData()
        ..latitude = 31.2
        ..longitude = 120.5
        ..gpsFixType = 1
        ..satellitesVisible = 0;
      expect(isFcGpsFixValid(t), isFalse);
    });

    test('rejects zero coordinates', () {
      final t = TelemetryData()
        ..gpsFixType = 3
        ..satellitesVisible = 8;
      expect(isFcGpsFixValid(t), isFalse);
    });
  });

  group('mergeTrackPreferFc', () {
    test('drops dtu points near fc points', () {
      final base = DateTime.utc(2026, 3, 1, 12);
      final points = [
        DtuTrackPoint(
          lon: 120,
          lat: 30,
          recordedAt: base,
          source: 'fc_mavlink',
        ),
        DtuTrackPoint(
          lon: 120.001,
          lat: 30.001,
          recordedAt: base.add(const Duration(seconds: 30)),
          source: 'dtu_ch2',
        ),
        DtuTrackPoint(
          lon: 120.002,
          lat: 30.002,
          recordedAt: base.add(const Duration(minutes: 2)),
          source: 'dtu_ch2',
        ),
      ];
      final merged = mergeTrackPreferFc(points);
      expect(merged.length, 2);
      expect(merged.last.source, 'dtu_ch2');
    });
  });
}
