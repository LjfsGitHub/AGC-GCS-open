import '../../protocol/mavlink_command_builder.dart';
import '../../protocol/mavlink_data_decoder.dart';
import '../../services/fc_settings_param_manifest.dart';
import '../../utils/vehicle_type_detector.dart';
import '../../widgets/flight_mode_dialog.dart';
import '../fc_screen_ui_kind.dart';
import '../firmware_capabilities.dart';
import '../firmware_plugin.dart';
import '../../services/fc_settings_param_manifest.dart';

class ApmFirmwarePlugin extends FirmwarePlugin {
  static final ApmFirmwarePlugin instance = ApmFirmwarePlugin._();
  ApmFirmwarePlugin._();

  @override
  int get autopilotType => MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA;

  @override
  String get displayName => 'ArduPilot';

  @override
  bool supports(FirmwareCapability cap) {
    switch (cap) {
      case FirmwareCapability.setFlightModeDoSetMode:
      case FirmwareCapability.insertMissionHomePoint:
      case FirmwareCapability.forceArmMagicNumber:
      case FirmwareCapability.apMagCalExtended:
      case FirmwareCapability.motorTestBoardOrder:
      case FirmwareCapability.osdParameters:
      case FirmwareCapability.quickSettingsFramePreset:
        return true;
      case FirmwareCapability.setFlightModeSetModeMessage:
        return false;
    }
  }

  @override
  FlyMode? decodeFlyMode(int mavType, int customMode,
      {bool isFailsafe = false}) {
    return null;
  }

  @override
  String? flightModeLabel(int customMode) => null;

  @override
  List<({String label, int customMode})> settableFlightModes({
    int mavType = 0,
    String? firmwareName,
  }) {
    final items = FlightModeItem.getModesForAutopilot(
      autopilotType,
      mavType: mavType,
      firmwareName: firmwareName,
    );
    return items
        .map((m) => (label: m.label, customMode: m.value))
        .toList();
  }

  @override
  int rtlModeValue({int mavType = 0, String? firmwareName}) {
    final vt = _vehicleTypeFromMav(mavType, firmwareName);
    if (vt == VehicleType.copter || vt == VehicleType.helicopter) {
      return MAVLinkDataDecoder.COPTER_MODE_RTL;
    }
    if (vt == VehicleType.rover || vt == VehicleType.boat) {
      return MAVLinkDataDecoder.ROVER_MODE_RTL;
    }
    return MAVLinkDataDecoder.PLANE_MODE_RTL;
  }

  @override
  int autoModeValue({int mavType = 0, String? firmwareName}) {
    final vt = _vehicleTypeFromMav(mavType, firmwareName);
    if (vt == VehicleType.copter) {
      return MAVLinkDataDecoder.COPTER_MODE_AUTO;
    }
    if (vt == VehicleType.helicopter) {
      return MAVLinkDataDecoder.HELI_MODE_AUTO;
    }
    if (vt == VehicleType.rover || vt == VehicleType.boat) {
      return MAVLinkDataDecoder.ROVER_MODE_AUTO;
    }
    return MAVLinkDataDecoder.PLANE_MODE_AUTO;
  }

  @override
  int landModeValue({int mavType = 0, String? firmwareName}) {
    final vt = _vehicleTypeFromMav(mavType, firmwareName);
    if (vt == VehicleType.plane) {
      return MAVLinkDataDecoder.PLANE_MODE_QLAND;
    }
    if (vt == VehicleType.rover || vt == VehicleType.boat) {
      return MAVLinkDataDecoder.ROVER_MODE_HOLD;
    }
    return MAVLinkDataDecoder.COPTER_MODE_LAND;
  }

  VehicleType _vehicleTypeFromMav(int mavType, String? firmwareName) {
    final fw = (firmwareName ?? '').toLowerCase();
    if (fw.contains('ardurover') || fw.contains('arduboat')) {
      return VehicleType.rover;
    }
    if (fw.contains('arducopter') || fw.contains('ardublimp')) {
      return VehicleType.copter;
    }
    if (fw.contains('arduplane')) return VehicleType.plane;
    if (mavType == 1) return VehicleType.plane;
    if (mavType == 2) return VehicleType.copter;
    if (mavType == 5 || mavType == 10 || mavType == 11) {
      return VehicleType.rover;
    }
    if (mavType == 3 || mavType == 4) return VehicleType.helicopter;
    return VehicleType.plane;
  }

  @override
  String? metadataVehicleType(int mavType) {
    switch (mavType) {
      case 1:
        return 'ArduPlane';
      case 2:
        return 'ArduCopter2';
      case 5:
      case 10:
      case 11:
        return 'ArduRover';
      case 3:
      case 4:
        return 'ArduHeli';
      default:
        return 'ArduCopter2';
    }
  }

  @override
  bool supportsSettingsScreen(String screenId) {
    if (screenId == FcSettingsScreenId.osd) return true;
    if (screenId == FcSettingsScreenId.droneId) return true;
    return true;
  }

  @override
  FcScreenUiKind screenUiKind(String screenId) {
    switch (screenId) {
      case FcSettingsScreenId.armingCheck:
      case FcSettingsScreenId.failsafe:
      case FcSettingsScreenId.quickSettings:
        return FcScreenUiKind.shared;
      case FcSettingsScreenId.osd:
      case FcSettingsScreenId.droneId:
        return FcScreenUiKind.shared;
      default:
        return FcScreenUiKind.shared;
    }
  }

  @override
  List<String> paramNamesForScreen(String screenId, int mavType) =>
      FcSettingsScreenId.forScreen(screenId, mavType);
}
