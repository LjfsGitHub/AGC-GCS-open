/// Hard bounds for geometry passed to the map renderer.
class MapGeometryLimits {
  const MapGeometryLimits._();

  /// Valid coordinate range accepted by the map projection.
  static bool isValidCoordinate(double latitude, double longitude) {
    return latitude.isFinite &&
        longitude.isFinite &&
        latitude >= -90.0 &&
        latitude <= 90.0 &&
        longitude >= -180.0 &&
        longitude <= 180.0;
  }

  static const int maxTrackPoints = 4000;
  static const int maxLowPerformanceTrackPoints = 800;
  static const int maxPreviewPoints = 2000;
  static const int maxLowPerformancePreviewPoints = 400;
  static const int maxPolygonPoints = 4000;
  static const int maxLowPerformancePolygonPoints = 600;

  /// Returns a new list with deterministic stride sampling and preserved ends.
  static List<T> sample<T>(List<T> input, {required int maxPoints}) {
    if (maxPoints <= 0 || input.isEmpty) return <T>[];
    if (input.length <= maxPoints) return List<T>.from(input);
    if (maxPoints == 1) return <T>[input.first];

    final out = <T>[];
    final last = input.length - 1;
    for (var i = 0; i < maxPoints; i++) {
      final index = ((i * last) / (maxPoints - 1)).round();
      out.add(input[index]);
    }
    return out;
  }

  /// Returns the newest [maxPoints] entries without mutating [input].
  static List<T> tail<T>(List<T> input, {required int maxPoints}) {
    if (maxPoints <= 0 || input.isEmpty) return <T>[];
    if (input.length <= maxPoints) return List<T>.from(input);
    return List<T>.from(input.sublist(input.length - maxPoints));
  }
}
