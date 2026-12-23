import 'package:latlong2/latlong.dart';

/// WGS84 下按方位角与水平距离推算终点（椭球大地线近似，与 [Distance.offset] 一致）。
///
/// [bearingDegrees]：真北为 0°，顺时针增大（0°=北，90°=东，180°=南，270°=西）。
class GeoBearingOffset {
  GeoBearingOffset._();

  static const Distance _distance = Distance();

  static LatLng offsetWgs84(
    LatLng originWgs84,
    double bearingDegrees,
    double distanceMeters,
  ) {
    return _distance.offset(originWgs84, distanceMeters, bearingDegrees);
  }
}
