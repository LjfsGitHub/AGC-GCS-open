import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/terrain_grid_math.dart';

void main() {
  group('TerrainGridMath', () {
    test('setBitsFromMask extracts set bits in order', () {
      expect(TerrainGridMath.setBitsFromMask(0), isEmpty);
      expect(TerrainGridMath.setBitsFromMask(1), [0]);
      expect(TerrainGridMath.setBitsFromMask(0x101), [0, 8]);
    });

    test('blockSamplePoints returns 16 points', () {
      final points = TerrainGridMath.blockSamplePoints(
        refLatDeg: 31.0,
        refLonDeg: 120.0,
        gridBit: 0,
        gridSpacingM: 100,
      );
      expect(points.length, 16);
      expect(points.first.lat, closeTo(31.0, 0.001));
      expect(points.first.lon, closeTo(120.0, 0.001));
    });

    test('blockSamplePoints offset for gridBit 1 is east of bit 0', () {
      final p0 = TerrainGridMath.blockSamplePoints(
        refLatDeg: 31.0,
        refLonDeg: 120.0,
        gridBit: 0,
        gridSpacingM: 100,
      );
      final p1 = TerrainGridMath.blockSamplePoints(
        refLatDeg: 31.0,
        refLonDeg: 120.0,
        gridBit: 1,
        gridSpacingM: 100,
      );
      expect(p1.first.lon, greaterThan(p0.first.lon));
      expect(p1.first.lat, closeTo(p0.first.lat, 0.0001));
    });

    test('missionCheckPoints includes terrain-alt waypoints', () {
      final points = TerrainGridMath.missionCheckPoints(
        waypoints: [
          (lat: 31.2, lon: 120.5, frame: 10),
          (lat: 31.3, lon: 120.6, frame: 3),
        ],
        fullMissionBounds: false,
      );
      expect(points.length, 1);
      expect(points.first.lat, 31.2);
    });

    test('degE7 roundtrip', () {
      const deg = 31.2345678;
      final e7 = TerrainGridMath.degToDegE7(deg);
      expect(TerrainGridMath.degE7ToDeg(e7), closeTo(deg, 1e-5));
    });
  });
}
