import '../models/telemetry_data.dart';
import '../protocol/mavlink_command_builder.dart';
import '../services/connection_service.dart';

/// 飞控 Autopilot 展示名（设备详情、概览等）。
String autopilotDisplayLabelFor({
  required TelemetryData telemetry,
  required ProtocolType protocol,
  String? mspFcVariant,
}) {
  if (protocol == ProtocolType.msp) {
    final variant = mspFcVariant?.trim().toUpperCase();
    if (variant == 'BTFL') return 'Betaflight';
    return 'INAV';
  }

  final fwBlob = [
    telemetry.firmwareName,
    telemetry.firmwareDisplay,
  ].whereType<String>().join(' ').toLowerCase();
  if (fwBlob.contains('inav')) return 'INAV';
  if (fwBlob.contains('betaflight') || fwBlob.contains('btfl')) {
    return 'Betaflight';
  }

  switch (telemetry.autopilotType) {
    case MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA:
      return 'ArduPilot';
    case MavlinkCommandBuilder.MAV_AUTOPILOT_PX4:
      return 'PX4';
    default:
      return '--';
  }
}
