/// Betaflight 专用 MSP 命令码（与 [MspCodes] 通用码配合使用）。
///
/// 完整定义见 Betaflight 固件源码：
/// - https://github.com/betaflight/betaflight/blob/master/src/main/msp/msp_protocol.h
/// 或本地参考：D:\\betaflight-configurator（若已下载）及 BF 配置器内 msp 相关模块。
class MspCodesBf {
  MspCodesBf._();

  // ---------- 与 MspCodes 共用（此处仅作 BF 侧引用说明）--------------
  // MSP_API_VERSION=1, MSP_FC_VARIANT=2, MSP_FC_VERSION=3, MSP_BOARD_INFO=4, MSP_BUILD_INFO=5
  // MSP_MODE_RANGES=34, MSP_SET_MODE_RANGE=35, MSP_FEATURE_CONFIG=36, MSP_SET_FEATURE_CONFIG=37
  // MSP_RX_MAP=64, MSP_SET_RX_MAP=65, MSP_RX_CONFIG=44, MSP_SET_RX_CONFIG=45
  // MSP_FAILSAFE_CONFIG=75, MSP_SET_FAILSAFE_CONFIG=76, MSP_REBOOT=68, MSP_EEPROM_WRITE=250
  // MSP_STATUS=101, MSP_RC=105, MSP_PID=112(读), MSP_SET_PID=202(写), MSP_BOXIDS=119
  // MSP_RC_DEADBAND=125, MSP_SET_RC_DEADBAND=218, MSP_SET_RESET_CURR_PID=219
  // MSP_ACC_TRIM=240, MSP_SET_ACC_TRIM=239, MSP_ACC_CALIBRATION=205, MSP_MAG_CALIBRATION=206

  /// 板名（BF）
  static const int mspName = 10;
  static const int mspSetName = 11;

  /// 电池配置
  static const int mspBatteryConfig = 32;
  static const int mspSetBatteryConfig = 33;

  /// Cleanflight/BF 串口配置（BF 用 54/55，INAV 用 MSP2_CF_SERIAL）
  static const int mspCfSerialConfig = 54;
  static const int mspSetCfSerialConfig = 55;

  /// PID 控制器类型 / 高级 PID
  static const int mspPidController = 59;
  static const int mspSetPidController = 60;
  static const int mspPidAdvanced = 94;
  static const int mspSetPidAdvanced = 95;

  /// 滤波器配置
  static const int mspFilterConfig = 92;
  static const int mspSetFilterConfig = 93;

  /// RC 调参
  static const int mspRcTuning = 111;
  static const int mspSetRcTuning = 204;

  /// 模式名称 / PID 名称（BF 用 BOXNAMES/PIDNAMES）
  static const int mspBoxNames = 116;
  static const int mspPidNames = 117;

  /// 扩展状态
  static const int mspStatusEx = 150;

  /// 简化调参（BF 4.4+）
  static const int mspSimplifiedTuning = 140;
  static const int mspSetSimplifiedTuning = 141;
  static const int mspCalculateSimplifiedPid = 142;
  static const int mspCalculateSimplifiedGyro = 143;
  static const int mspCalculateSimplifiedDterm = 144;
  static const int mspValidateSimplifiedTuning = 145;

  /// 扩展模式范围（每个模式的 logic/linkedTo 等）
  static const int mspModeRangesExtra = 238;

  /// 当前配置 profile 选择（0-2）
  static const int mspSelectSetting = 210;

  /// 一次请求多个 MSP（BF）
  static const int mspMultipleMsp = 230;

  /// OSD 视频 / 画布（BF）
  static const int mspOsdVideoConfig = 180;
  static const int mspSetOsdVideoConfig = 181;
  static const int mspOsdConfig = 84;
  static const int mspSetOsdConfig = 85;
  static const int mspOsdCanvas = 189;
  static const int mspSetOsdCanvas = 188;

  /// Blackbox（BF 用 80/81）
  static const int mspBlackboxConfig = 80;
  static const int mspSetBlackboxConfig = 81;

  /// 蜂鸣器
  static const int mspBeeperConfig = 184;
  static const int mspSetBeeperConfig = 185;

  /// 电压/电流表、高度、模拟量
  static const int mspAltitude = 109;
  static const int mspAnalog = 110;
  static const int mspVoltageMeters = 128;
  static const int mspCurrentMeters = 129;
  static const int mspBatteryState = 130;
}
