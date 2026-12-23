import '../protocol/mavlink_command_builder.dart';
import 'apm/apm_firmware_plugin.dart';
import 'firmware_plugin.dart';
import 'px4/px4_firmware_plugin.dart';

/// 按 MAV_AUTOPILOT 选择固件插件（对齐 QGC FirmwarePluginManager）。
class FirmwarePluginRegistry {
  FirmwarePluginRegistry._();

  static FirmwarePlugin _current = GenericFirmwarePlugin();
  static int _autopilotType = 0;
  static int _mavType = 0;

  static FirmwarePlugin get current => _current;

  static int get autopilotType => _autopilotType;

  static int get mavType => _mavType;

  static bool get isPx4 =>
      _autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;

  static bool get isApm =>
      _autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA;

  static void updateFromHeartbeat({
    required int autopilot,
    required int mavType,
  }) {
    if (autopilot == _autopilotType && mavType == _mavType) return;
    _autopilotType = autopilot;
    _mavType = mavType;
    _current = _pluginForAutopilot(autopilot);
  }

  static void reset() {
    _autopilotType = 0;
    _mavType = 0;
    _current = GenericFirmwarePlugin();
  }

  static FirmwarePlugin _pluginForAutopilot(int autopilot) {
    switch (autopilot) {
      case MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA:
        return ApmFirmwarePlugin.instance;
      case MavlinkCommandBuilder.MAV_AUTOPILOT_PX4:
        return Px4FirmwarePlugin.instance;
      default:
        return GenericFirmwarePlugin();
    }
  }

  static FirmwarePlugin pluginFor(int autopilot) => _pluginForAutopilot(autopilot);
}
