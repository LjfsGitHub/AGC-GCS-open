class MspCodes {
  // Basic info (MSPv1 codes, but can be sent over MSPv2 framing)
  static const int mspApiVersion = 1;
  static const int mspFcVariant = 2;
  static const int mspFcVersion = 3;
  static const int mspBoardInfo = 4;
  static const int mspBuildInfo = 5;

  // Common MSPv1
  static const int mspFeature = 36;
  static const int mspSetFeature = 37;

  // Alignment / meters / VTX (MSPv1 codes used by INAV Configurator)
  static const int mspBoardAlignment = 38;
  static const int mspSetBoardAlignment = 39;
  static const int mspCurrentMeterConfig = 40;
  static const int mspSetCurrentMeterConfig = 41;
  static const int mspVtxConfig = 88;
  static const int mspSetVtxConfig = 89;
  static const int mspSensorAlignment = 126;
  static const int mspSetSensorAlignment = 220;
  static const int mspAccTrim = 240;
  static const int mspSetAccTrim = 239;

  static const int mspStatus = 101;
  static const int mspActiveBoxes = 113;
  static const int mspRawImu = 102;
  static const int msp3d = 124;
  static const int mspServo = 103;
  static const int mspMotor = 104;
  static const int mspSetMotor = 214;
  static const int mspSet3d = 217;
  static const int mspRc = 105;
  static const int mspRawGps = 106;
  static const int mspCompGps = 107;
  static const int mspAttitude = 108;
  // 官方 js/msp/MSPCodes.js:96 MSP_SENSOR_STATUS = 151。
  // 每格 0=未装 / 1=正常 / 2=故障，故障格官方显示红色
  // （js/serial_backend.js:564-582、src/css/main.css:335-337）。
  static const int mspSensorStatus = 151;
  static const int mspGpsStatistics = 166;

  // 官方 inav-configurator/js/msp/MSPCodes.js:48 MSP_SONAR = 58
  // 与 :82 MSP_ALTITUDE = 109（sensors 页的声呐/气压高度曲线用）
  static const int mspSonar = 58;
  static const int mspAltitude = 109;

  static const int mspBoxIds = 119;
  static const int mspModeRanges = 34;
  static const int mspSetModeRange = 35;

  static const int mspRxMap = 64;
  static const int mspSetRxMap = 65;
  static const int mspRxConfig = 44;
  static const int mspSetRxConfig = 45;
  static const int mspRcDeadband = 125;
  static const int mspSetRcDeadband = 218;

  /// 官方 MSPCodes.js:98 `MSP_SET_RAW_RC: 200`。
  /// 虚拟摇杆（tabs/receiver_msp.js:53-70）以 20Hz 连续下发，飞控不回 ACK，
  /// 因此必须走 MspClient.sendNoReply，不能进请求队列。
  static const int mspSetRawRc = 200;

  // PID tuning helpers (MSPv1 codes)
  static const int mspSetResetCurrPid = 219;

  /// 切换**配置档**（Control Profile）。
  ///
  /// 官方 `js/configurator_main.js:643`：`MSP.send_message(MSPCodes.MSP_SELECT_SETTING, [profile])`，
  /// 命令码 210（`MSPCodes.js`）。
  ///
  /// 注意：这里**不能**去写设置名 —— `control_profile_index` / `profile` /
  /// `mixer_profile` / `battery_profile` 在固件 `fc/settings.yaml` 里一个都不存在
  /// （已 grep 确认）。之前那样写会抛「Setting 不存在」，档位切换必然失败。
  static const int mspSelectSetting = 210;

  static const int mspWpMissionLoad = 18;
  static const int mspWpMissionSave = 19;
  static const int mspWpGetInfo = 20;
  static const int mspWp = 118;
  static const int mspSetWp = 209;

  static const int mspCalibrationData = 14;
  static const int mspSetCalibrationData = 15;
  static const int mspAccCalibration = 205;
  static const int mspMagCalibration = 206;

  static const int mspFailsafeConfig = 75;
  static const int mspSetFailsafeConfig = 76;

  static const int mspDataflashSummary = 70;
  static const int mspDataflashRead = 71;
  static const int mspDataflashErase = 72;
  static const int mspSdcardSummary = 79;

  static const int mspOsdCharRead = 86;
  static const int mspOsdCharWrite = 87;

  /// OSD 配置（INAV `MSP_OSD_CONFIG`）。首字节是 OSD 驱动：
  /// 0 = 固件没编 OSD（`OSD_DRIVER_NONE`），1 = MAX7456。
  static const int mspOsdConfig = 84;

  static const int mspAdvancedConfig = 90;
  static const int mspSetAdvancedConfig = 91;

  static const int mspResetConf = 208;

  static const int mspSetReboot = 68;
  static const int mspEepromWrite = 250;

  // INAV specific (MSPv2)
  static const int mspv2Setting = 0x1003;
  static const int mspv2SetSetting = 0x1004;
  static const int msp2CommonMotorMixer = 0x1005;
  static const int msp2CommonSetMotorMixer = 0x1006;
  static const int msp2CommonSettingInfo = 0x1007;
  static const int msp2CommonPgList = 0x1008;

  static const int msp2CfSerialConfig = 0x1009;
  static const int msp2SetCfSerialConfig = 0x100A;

  // INAV status/misc/analog
  static const int mspv2InavStatus = 0x2000;
  static const int mspv2InavAnalog = 0x2002;
  static const int mspv2InavMisc = 0x2003;
  static const int mspv2InavSetMisc = 0x2004;

  // Rate profile (INAV)
  static const int mspv2InavRateProfile = 0x2007;
  static const int mspv2InavSetRateProfile = 0x2008;

  // Output mapping / timer output mode
  static const int mspv2InavOutputMapping = 0x200A;
  static const int mspv2InavOutputMappingExt = 0x200D;
  static const int mspv2InavOutputMappingExt2 = 0x210D;
  static const int msp2InavTimerOutputMode = 0x200E;
  static const int msp2InavSetTimerOutputMode = 0x200F;

  // Mixer / servo mixer
  static const int msp2InavMixer = 0x2010;
  static const int msp2InavSetMixer = 0x2011;
  static const int msp2InavServoMixer = 0x2020;
  static const int msp2InavSetServoMixer = 0x2021;

  // Logic conditions (INAV)
  static const int msp2InavLogicConditions = 0x2022;
  static const int msp2InavSetLogicConditions = 0x2023;
  static const int msp2InavLogicConditionsStatus = 0x2026;
  static const int msp2InavGvarStatus = 0x2027;
  static const int msp2InavProgrammingPid = 0x2028;
  static const int msp2InavSetProgrammingPid = 0x2029;
  static const int msp2InavProgrammingPidStatus = 0x202A;
  static const int msp2InavLogicConditionsSingle = 0x203B;
  static const int msp2InavLogicConditionsConfigured = 0x203C;

  // PID (new API)
  static const int msp2Pid = 0x2030;
  static const int msp2SetPid = 0x2031;

  // Rate dynamics / EZ tune (INAV)
  static const int msp2InavRateDynamics = 0x2060;
  static const int msp2InavSetRateDynamics = 0x2061;
  static const int msp2InavEzTune = 0x2070;
  static const int msp2InavEzTuneSet = 0x2071;

  // OSD layouts / alarms / preferences / custom elements
  static const int msp2InavOsdLayouts = 0x2012;
  static const int msp2InavOsdSetLayoutItem = 0x2013;
  static const int msp2InavOsdAlarms = 0x2014;
  static const int msp2InavOsdSetAlarms = 0x2015;
  static const int msp2InavOsdPreferences = 0x2016;
  static const int msp2InavOsdSetPreferences = 0x2017;
  /// 一次问出「有几个自定义元素 / 每个元素几段 / 文本多长」。
  static const int msp2InavCustomOsdElements = 0x2100;

  /// 逐个读自定义元素（payload = [index]），官方 `MSP2_INAV_CUSTOM_OSD_ELEMENT`。
  static const int msp2InavCustomOsdElement = 0x2101;

  static const int msp2InavSetCustomOsdElements = 0x2102;

  // Blackbox config (MSPv2)
  static const int msp2BlackboxConfig = 0x201A;
  static const int msp2SetBlackboxConfig = 0x201B;

  // Optical flow calibration (INAV)
  static const int msp2InavOpflowCalibration = 0x2032;

  // 传感器原始数据流：官方 MSPCodes.js:163/184/191。
  //   MSPV2_INAV_AIR_SPEED(0x2009) → int32 空速
  //   MSP2_INAV_DEBUG(0x2019)      → 8 × int32 调试通道
  //   MSP2_INAV_TEMPERATURES(0x201E) → 8 × int16 0.1℃
  static const int mspv2InavAirSpeed = 0x2009;
  static const int msp2InavDebug = 0x2019;
  static const int msp2InavTemperatures = 0x201E;

  // LED strip config ex (INAV)
  static const int msp2InavLedStripConfigEx = 0x2048;
  static const int msp2InavSetLedStripConfigEx = 0x2049;

  /// 切换**混控档**。官方 `MSPCodes.js` / `configurator_main.js:626`。
  /// 切换后必须 `MSP_SET_REBOOT` 重启飞控才生效（官方有确认框）。
  static const int msp2InavSelectMixerProfile = 0x2080;

  /// 切换**电池档**。官方 `configurator_main.js:647`。
  static const int msp2InavSelectBatteryProfile = 0x2018;
  // 官方 js/msp/MSPCodes.js:229，AssistNow 的 UBX-MGA 帧透传命令。
  static const int msp2InavGpsUbxCommand = 0x2050;

  // LED 调色板 / 模式颜色（V1 长帧命令，见 inav/src/main/msp/msp_protocol.h）。
  //   46  MSP_LED_COLORS               16 × (h u16, s u8, v u8)
  //   47  MSP_SET_LED_COLORS           同上，整表一次写
  //   127 MSP_LED_STRIP_MODECOLOR      n × (mode u8, dir u8, color u8)
  //   221 MSP_SET_LED_STRIP_MODECOLOR  每次 3 字节（注意不是 128）
  static const int mspLedColors = 46;
  static const int mspSetLedColors = 47;
  static const int mspLedStripModeColor = 127;
  static const int mspSetLedStripModeColor = 221;

  // ADSB（INAV，0x2090~0x2094 段）。
  //   MSP2_ADSB_VEHICLE_LIST(0x2090) → 官方 msp_protocol_v2_inav.h:119 / MSPCodes.js:239，
  //   序列化见 fc_msp.c:1093 `case MSP2_ADSB_VEHICLE_LIST`。
  static const int msp2AdsbVehicleList = 0x2090;

  // Servo config (INAV)
  static const int msp2InavServoConfig = 0x2200;
  static const int msp2InavSetServoConfig = 0x2201;

  // INAV 9.1 / 10.x 新增命令（对照 iNavFlight/inav 10.0.0-rc2
  // src/main/msp/msp_protocol_v2_inav.h 补齐；当前仅登记常量，功能页按需实现）。
  static const int msp2InavGetLinkStats = 0x2103;
  static const int msp2InavOsdUpdatePosition = 0x2118;
  static const int msp2InavSetGvar = 0x2214;
  static const int msp2InavSetWpIndex = 0x2221;
  static const int msp2InavSetCruiseHeading = 0x2223;
  static const int msp2InavSetAuxRc = 0x2230;
  static const int msp2InavWind = 0x2231;
  /// 固定翼自动进场（自 7.1.2 起就是 0x204A/0x204B，之前 mission_service
  /// 私有常量误写成 0x203A/0x203B）。此处登记官方值供统一引用。
  static const int msp2InavFwApproach = 0x204A;
  static const int msp2InavSetFwApproach = 0x204B;
}
