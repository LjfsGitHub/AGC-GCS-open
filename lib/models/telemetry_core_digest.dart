import 'telemetry_data.dart';

/// Small immutable telemetry snapshot for high-frequency UI.
///
/// Widgets that only need attitude, position, power, and link state can depend
/// on this digest instead of watching the full TelemetryProvider.
class TelemetryCoreDigest {
  const TelemetryCoreDigest({
    required this.roll,
    required this.pitch,
    required this.yaw,
    required this.latitude,
    required this.longitude,
    required this.relativeAltitudeM,
    required this.speedKmh,
    required this.voltage,
    required this.current,
    required this.batteryRemaining,
    required this.rssi,
    required this.lq,
    required this.linkQualityGcs,
    required this.flightMode,
    required this.isArmed,
  });

  factory TelemetryCoreDigest.fromTelemetryData(TelemetryData data) {
    return TelemetryCoreDigest(
      roll: data.roll,
      pitch: data.pitch,
      yaw: data.yaw,
      latitude: data.latitude,
      longitude: data.longitude,
      relativeAltitudeM: data.relativeAltitudeM,
      speedKmh: data.speedKmh,
      voltage: data.voltage,
      current: data.current,
      batteryRemaining: data.batteryRemaining,
      rssi: data.rssi,
      lq: data.lq,
      linkQualityGcs: data.linkQualityGcs,
      flightMode: data.flightMode,
      isArmed: data.isArmed,
    );
  }

  final double roll;
  final double pitch;
  final double yaw;
  final double latitude;
  final double longitude;
  final double relativeAltitudeM;
  final double speedKmh;
  final double voltage;
  final double current;
  final int batteryRemaining;
  final int rssi;
  final int lq;
  final int linkQualityGcs;
  final String flightMode;
  final bool isArmed;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is TelemetryCoreDigest &&
            other.roll == roll &&
            other.pitch == pitch &&
            other.yaw == yaw &&
            other.latitude == latitude &&
            other.longitude == longitude &&
            other.relativeAltitudeM == relativeAltitudeM &&
            other.speedKmh == speedKmh &&
            other.voltage == voltage &&
            other.current == current &&
            other.batteryRemaining == batteryRemaining &&
            other.rssi == rssi &&
            other.lq == lq &&
            other.linkQualityGcs == linkQualityGcs &&
            other.flightMode == flightMode &&
            other.isArmed == isArmed;
  }

  @override
  int get hashCode => Object.hash(
        roll,
        pitch,
        yaw,
        latitude,
        longitude,
        relativeAltitudeM,
        speedKmh,
        voltage,
        current,
        batteryRemaining,
        rssi,
        lq,
        linkQualityGcs,
        flightMode,
        isArmed,
      );
}
