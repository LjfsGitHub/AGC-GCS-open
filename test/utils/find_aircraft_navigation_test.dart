import 'package:agc_flutter/utils/find_aircraft_navigation.dart';
import 'package:agc_flutter/utils/map_navigation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseManualAircraftCoord', () {
    test('parses decimal degrees', () {
      expect(parseManualAircraftCoord('41.1'), 41.1);
      expect(parseManualAircraftCoord('122.2'), 122.2);
    });

    test('accepts fullwidth digits and Chinese decimal', () {
      expect(parseManualAircraftCoord('４１。１'), 41.1);
      expect(parseManualAircraftCoord('122，2'), 122.2);
    });

    test('rejects empty or non-numeric', () {
      expect(parseManualAircraftCoord(''), isNull);
      expect(parseManualAircraftCoord('abc'), isNull);
    });
  });

  group('isValidAircraftCoord', () {
    test('accepts Liaoning sample from customer video', () {
      expect(isValidAircraftCoord(41.1, 122.2), isTrue);
    });

    test('rejects zero and out-of-range', () {
      expect(isValidAircraftCoord(0, 0), isFalse);
      expect(isValidAircraftCoord(1, 2), isTrue);
      expect(isValidAircraftCoord(91, 122), isFalse);
    });
  });

  group('buildExternalMapUris', () {
    test('pins Amap viewMap/navi to the exact GCJ point', () {
      final uris = buildExternalMapUris(
        latitudeGcj02: 41.100000,
        longitudeGcj02: 122.200000,
        label: '飞机位置',
      );
      expect(uris.first.scheme, 'androidamap');
      expect(uris.first.host.toLowerCase(), 'viewmap');
      expect(uris.first.queryParameters['lat'], '41.100000');
      expect(uris.first.queryParameters['lon'], '122.200000');
      expect(uris.first.queryParameters['dev'], '0');
      expect(
        uris.any((u) => u.scheme == 'androidamap' && u.host.toLowerCase() == 'navi'),
        isTrue,
      );
      expect(
        uris.any((u) => u.host.toLowerCase() == 'viewregeo'),
        isFalse,
      );
    });
  });
}
