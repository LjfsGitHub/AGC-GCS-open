import '../protocol/mavlink_data_decoder.dart';
import '../protocol/mavlink_command_builder.dart';
import 'fc_screen_ui_kind.dart';
import 'firmware_capabilities.dart';

/// 固件插件：集中 AP/PX4 差异（对齐 QGC FirmwarePlugin）。
abstract class FirmwarePlugin {
  int get autopilotType;

  String get displayName;

  bool supports(FirmwareCapability cap);

  /// 解码 HEARTBEAT custom_mode → 通用 [FlyMode]。
  FlyMode? decodeFlyMode(int mavType, int customMode, {bool isFailsafe = false});

  /// 模式显示名（顶栏/日志）；未知时返回 null。
  String? flightModeLabel(int customMode);

  /// 可切换模式：label → custom_mode 完整 uint32。
  List<({String label, int customMode})> settableFlightModes({
    int mavType = 0,
    String? firmwareName,
  });

  int rtlModeValue({int mavType = 0, String? firmwareName});

  int landModeValue({int mavType = 0, String? firmwareName});

  /// AUTO / MISSION 模式 custom_mode（SITL 任务执行用）。
  int autoModeValue({int mavType = 0, String? firmwareName});

  /// 参数元数据 vehicleType 键（MP XML 或 PX4）。
  String? metadataVehicleType(int mavType);

  /// 飞控设置子页是否应对当前固件显示。
  bool supportsSettingsScreen(String screenId);

  /// 子页 UI：共享 AP 布局、专属页或隐藏。
  FcScreenUiKind screenUiKind(String screenId);

  /// 按需拉参清单。
  List<String> paramNamesForScreen(String screenId, int mavType);
}

/// 未知/通用固件：按 ArduPilot 固定翼回退。
class GenericFirmwarePlugin extends FirmwarePlugin {
  @override
  int get autopilotType => 0;

  @override
  String get displayName => 'Generic';

  @override
  bool supports(FirmwareCapability cap) => false;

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
  }) =>
      [];

  @override
  int rtlModeValue({int mavType = 0, String? firmwareName}) => 0;

  @override
  int landModeValue({int mavType = 0, String? firmwareName}) => 0;

  @override
  int autoModeValue({int mavType = 0, String? firmwareName}) => 3;

  @override
  String? metadataVehicleType(int mavType) => null;

  @override
  bool supportsSettingsScreen(String screenId) => true;

  @override
  FcScreenUiKind screenUiKind(String screenId) => FcScreenUiKind.shared;

  @override
  List<String> paramNamesForScreen(String screenId, int mavType) => [];
}

bool isPx4Autopilot(int autopilot) =>
    autopilot == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;

bool isApmAutopilot(int autopilot) =>
    autopilot == MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA;
