/// 遥测侧记录的飞行轨迹采样点（WGS84）。
class FlightTrailSample {
  const FlightTrailSample({
    required this.latitude,
    required this.longitude,
    required this.relativeAltitudeM,
  });

  final double latitude;
  final double longitude;
  final double relativeAltitudeM;
}
