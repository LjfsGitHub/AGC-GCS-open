import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/utils/map_geometry_limits.dart';

void main() {
  test('keeps endpoints and caps long geometry deterministically', () {
    final input = List<int>.generate(10, (i) => i);

    final result = MapGeometryLimits.sample(input, maxPoints: 4);

    expect(result, [0, 3, 6, 9]);
  });

  test('returns a copy for geometry already within the cap', () {
    final input = <int>[1, 2, 3];

    final result = MapGeometryLimits.sample(input, maxPoints: 4);

    expect(result, input);
    expect(identical(result, input), isFalse);
  });

  test('handles empty and non-positive caps without throwing', () {
    expect(MapGeometryLimits.sample<int>(const [], maxPoints: 4), isEmpty);
    expect(MapGeometryLimits.sample([1, 2, 3], maxPoints: 0), isEmpty);
  });

  test('tail keeps the newest entries for live flight paths', () {
    final input = List<int>.generate(10, (i) => i);

    expect(MapGeometryLimits.tail(input, maxPoints: 4), [6, 7, 8, 9]);
    expect(input, List<int>.generate(10, (i) => i));
  });

  test('rejects non-finite and out-of-range map coordinates', () {
    expect(MapGeometryLimits.isValidCoordinate(39.9, 116.4), isTrue);
    expect(MapGeometryLimits.isValidCoordinate(double.nan, 116.4), isFalse);
    expect(MapGeometryLimits.isValidCoordinate(39.9, double.infinity), isFalse);
    expect(MapGeometryLimits.isValidCoordinate(90.1, 116.4), isFalse);
    expect(MapGeometryLimits.isValidCoordinate(39.9, -180.1), isFalse);
  });
}
