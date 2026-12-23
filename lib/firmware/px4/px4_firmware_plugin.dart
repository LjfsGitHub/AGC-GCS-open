import '../../protocol/mavlink_command_builder.dart';
import '../../protocol/mavlink_data_decoder.dart';
import '../fc_screen_ui_kind.dart';
import '../firmware_capabilities.dart';
import '../firmware_plugin.dart';
import '../../services/fc_settings_param_manifest.dart';
import 'px4_flight_mode_codec.dart';
import 'px4_param_manifest.dart';

class Px4FirmwarePlugin extends FirmwarePlugin {
  static final Px4FirmwarePlugin instance = Px4FirmwarePlugin._();
  Px4FirmwarePlugin._();

  @override
  int get autopilotType => MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;

  @override
  String get displayName => 'PX4';

  @override
  bool supports(FirmwareCapability cap) {
    switch (cap) {
      case FirmwareCapability.setFlightModeSetModeMessage:
      case FirmwareCapability.insertMissionHomePoint:
      case FirmwareCapability.forceArmMagicNumber:
      case FirmwareCapability.apMagCalExtended:
      case FirmwareCapability.motorTestBoardOrder:
      case FirmwareCapability.osdParameters:
      case FirmwareCapability.quickSettingsFramePreset:
        return false;
      case FirmwareCapability.setFlightModeDoSetMode:
        return false;
    }
  }

  @override
  FlyMode? decodeFlyMode(int mavType, int customMode,
      {bool isFailsafe = false}) {
    if (isFailsafe) return FlyMode.FAILSAFE;
    return Px4FlightModeCodec.flyModeFromCustomMode(customMode);
  }

  @override
  String? flightModeLabel(int customMode) =>
      Px4FlightModeCodec.labelForCustomMode(customMode);

  @override
  List<({String label, int customMode})> settableFlightModes({
    int mavType = 0,
    String? firmwareName,
  }) {
    return Px4FlightModeCodec.settableModes
        .map((e) => (label: e.value, customMode: e.key))
        .toList();
  }

  @override
  int rtlModeValue({int mavType = 0, String? firmwareName}) =>
      Px4FlightModeCodec.rtlCustomMode();

  @override
  int landModeValue({int mavType = 0, String? firmwareName}) =>
      Px4FlightModeCodec.landCustomMode();

  @override
  int autoModeValue({int mavType = 0, String? firmwareName}) =>
      Px4FlightModeCodec.missionCustomMode();

  @override
  String? metadataVehicleType(int mavType) => 'PX4';

  @override
  bool supportsSettingsScreen(String screenId) =>
      screenUiKind(screenId) != FcScreenUiKind.hidden;

  @override
  FcScreenUiKind screenUiKind(String screenId) {
    switch (screenId) {
      // PX4 无对应参数体系，侧栏直接隐藏
      case FcSettingsScreenId.osd:
      case FcSettingsScreenId.droneId:
      case FcSettingsScreenId.hwid:
        return FcScreenUiKind.hidden;

      // 已完成的 PX4 专属页
      case FcSettingsScreenId.armingCheck:
      case FcSettingsScreenId.failsafe:
      case FcSettingsScreenId.quickSettings:
      case FcSettingsScreenId.serialPort:
        return FcScreenUiKind.dedicated;

      // PX4 参数体系与 AP 完全不同（BAT1 vs BATT、PWM_MAIN vs SERVO、
      // CAL_MAG0_XOFF vs COMPASS_OFS_X），必须走独立页面，不得复用 AP 布局。
      case FcSettingsScreenId.overview:
      case FcSettingsScreenId.calibration:
      case FcSettingsScreenId.output:
      case FcSettingsScreenId.mode:
      case FcSettingsScreenId.power:
      case FcSettingsScreenId.pid:
      case FcSettingsScreenId.gps:
      case FcSettingsScreenId.droneCan:
      case FcSettingsScreenId.allParameters:
        return FcScreenUiKind.dedicated;

      default:
        return FcScreenUiKind.shared;
    }
  }

  @override
  List<String> paramNamesForScreen(String screenId, int mavType) =>
      Px4ParamManifest.forScreen(screenId, mavType);

  /// 已登记为 [FcScreenUiKind.dedicated] 的全部页面 ID。
  ///
  /// 供测试断言：新增页面时若忘记在 [screenUiKind] 与
  /// `FlightControlSettingsScreen._buildContentForCategory` 两处登记，
  /// 测试会失败，避免该页静默落回 ArduPilot 布局。
  static const List<String> dedicatedScreenIds = <String>[
    FcSettingsScreenId.armingCheck,
    FcSettingsScreenId.failsafe,
    FcSettingsScreenId.quickSettings,
    FcSettingsScreenId.serialPort,
    FcSettingsScreenId.overview,
    FcSettingsScreenId.calibration,
    FcSettingsScreenId.output,
    FcSettingsScreenId.mode,
    FcSettingsScreenId.power,
    FcSettingsScreenId.pid,
    FcSettingsScreenId.gps,
    FcSettingsScreenId.droneCan,
    FcSettingsScreenId.allParameters,
  ];
}
