import '../utils/app_text.dart';
/// OSD全局配置数据模型
/// 对应ArduPilot的OSD全局参数
class OsdGlobalConfig {
  /// OSD硬件类型
  /// 0=None, 1=MAX7456, 2=SITL, 3=TXONLY, 4=FrSky Osd, 5=MSP DisplayPort, 6=DisplayPort
  final int osdType;
  final int osdType2;

  /// 字体选择
  final int osdFont;

  /// 单位制
  /// 0=Metric, 1=Imperial, 2=Swedish, 3=Aviation
  final int osdUnits;

  /// 显示选项位掩码
  /// Bit0=UseDecimalPack, Bit1=InvertedWindArrow, Bit2=InvertedAHRoll,
  /// Bit3=FeetToMiles@5280ft, Bit4=DisableCrosshair, Bit5=TranslateArrows,
  /// Bit6=AviationStyleAH, Bit7=Prefix LQ with RF Mode
  final int osdOptions;

  /// 垂直/水平偏移
  final int osdVOffset;
  final int osdHOffset;

  /// 消息显示时间（秒）
  final int osdMsgTime;

  /// 电池节数
  /// -1=禁用, 0=自动检测, 1-N=手动设置
  final int osdCellCount;

  /// 屏幕切换通道
  /// 0=Disable, 5-16=Chan5-Chan16
  final int osdChan;

  /// 切换方法
  /// 0=改变时切屏, 1=PWM范围选择, 2=低高跳变+持续1s切换
  final int osdSwMethod;

  /// 事件触发屏幕
  /// 0=禁用, 1-4=对应屏幕
  final int osdArmScr;
  final int osdDsarmScr;
  final int osdFsScr;

  /// 按钮延迟（ms）
  final int osdBtnDelay;

  /// 侧边栏偏移/扩展
  final int osdSbHOfs;
  final int osdSbVExt;

  /// ESC索引
  final int osdEscIdx;

  const OsdGlobalConfig({
    this.osdType = 1,
    this.osdType2 = 0,
    this.osdFont = 0,
    this.osdUnits = 0,
    this.osdOptions = 0,
    this.osdVOffset = 16,
    this.osdHOffset = 32,
    this.osdMsgTime = 10,
    this.osdCellCount = 0,
    this.osdChan = 0,
    this.osdSwMethod = 0,
    this.osdArmScr = 0,
    this.osdDsarmScr = 0,
    this.osdFsScr = 0,
    this.osdBtnDelay = 300,
    this.osdSbHOfs = 0,
    this.osdSbVExt = 0,
    this.osdEscIdx = 0,
  });

  /// 从飞控参数映射创建配置
  factory OsdGlobalConfig.fromParameters(Map<String, dynamic> parameters) {
    return OsdGlobalConfig(
      osdType: _getIntParam(parameters, 'OSD_TYPE', 1),
      osdType2: _getIntParam(parameters, 'OSD_TYPE2', 0),
      osdFont: _getIntParam(parameters, 'OSD_FONT', 0),
      osdUnits: _getIntParam(parameters, 'OSD_UNITS', 0),
      osdOptions: _getIntParam(parameters, 'OSD_OPTIONS', 0),
      osdVOffset: _getIntParam(parameters, 'OSD_V_OFFSET', 16),
      osdHOffset: _getIntParam(parameters, 'OSD_H_OFFSET', 32),
      osdMsgTime: _getIntParam(parameters, 'OSD_MSG_TIME', 10),
      osdCellCount: _getIntParam(parameters, 'OSD_CELL_COUNT', 0),
      osdChan: _getIntParam(parameters, 'OSD_CHAN', 0),
      osdSwMethod: _getIntParam(parameters, 'OSD_SW_METHOD', 0),
      osdArmScr: _getIntParam(parameters, 'OSD_ARM_SCR', 0),
      osdDsarmScr: _getIntParam(parameters, 'OSD_DSARM_SCR', 0),
      osdFsScr: _getIntParam(parameters, 'OSD_FS_SCR', 0),
      osdBtnDelay: _getIntParam(parameters, 'OSD_BTN_DELAY', 300),
      osdSbHOfs: _getIntParam(parameters, 'OSD_SB_H_OFS', 0),
      osdSbVExt: _getIntParam(parameters, 'OSD_SB_V_EXT', 0),
      osdEscIdx: _getIntParam(parameters, 'OSD_ESC_IDX', 0),
    );
  }

  static int _getIntParam(
      Map<String, dynamic> params, String key, int defaultValue) {
    final value = params[key];
    if (value == null) return defaultValue;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is num) return value.toInt();
    return defaultValue;
  }

  /// 转换为飞控参数字典
  Map<String, double> toParameters() {
    return {
      'OSD_TYPE': osdType.toDouble(),
      'OSD_TYPE2': osdType2.toDouble(),
      'OSD_FONT': osdFont.toDouble(),
      'OSD_UNITS': osdUnits.toDouble(),
      'OSD_OPTIONS': osdOptions.toDouble(),
      'OSD_V_OFFSET': osdVOffset.toDouble(),
      'OSD_H_OFFSET': osdHOffset.toDouble(),
      'OSD_MSG_TIME': osdMsgTime.toDouble(),
      'OSD_CELL_COUNT': osdCellCount.toDouble(),
      'OSD_CHAN': osdChan.toDouble(),
      'OSD_SW_METHOD': osdSwMethod.toDouble(),
      'OSD_ARM_SCR': osdArmScr.toDouble(),
      'OSD_DSARM_SCR': osdDsarmScr.toDouble(),
      'OSD_FS_SCR': osdFsScr.toDouble(),
      'OSD_BTN_DELAY': osdBtnDelay.toDouble(),
      'OSD_SB_H_OFS': osdSbHOfs.toDouble(),
      'OSD_SB_V_EXT': osdSbVExt.toDouble(),
      'OSD_ESC_IDX': osdEscIdx.toDouble(),
    };
  }
}

/// OSD警告级别配置
class OsdWarningConfig {
  final int osdWRssi; // RSSI警告阈值 (%或dBm)
  final int osdWNsat; // 卫星数警告
  final double osdWBatvolt; // 电池电压警告
  final int osdWTerr; // 地形高度警告 (米)
  final double osdWAvgcellv; // 平均电芯电压警告
  final double osdWRestvolt; // 静置电压警告
  final double osdWAcrvolt; // 平均电芯静置电压警告
  final int osdWLq; // RC链路质量警告 (%)
  final int osdWSnr; // RC信噪比警告 (dB)

  const OsdWarningConfig({
    this.osdWRssi = 30,
    this.osdWNsat = 9,
    this.osdWBatvolt = 10.0,
    this.osdWTerr = -1,
    this.osdWAvgcellv = 3.6,
    this.osdWRestvolt = 10.0,
    this.osdWAcrvolt = 3.6,
    this.osdWLq = 30,
    this.osdWSnr = -10,
  });

  factory OsdWarningConfig.fromParameters(Map<String, dynamic> parameters) {
    return OsdWarningConfig(
      osdWRssi: _getIntParam(parameters, 'OSD_W_RSSI', 30),
      osdWNsat: _getIntParam(parameters, 'OSD_W_NSAT', 9),
      osdWBatvolt: _getDoubleParam(parameters, 'OSD_W_BATVOLT', 10.0),
      osdWTerr: _getIntParam(parameters, 'OSD_W_TERR', -1),
      osdWAvgcellv: _getDoubleParam(parameters, 'OSD_W_AVGCELLV', 3.6),
      osdWRestvolt: _getDoubleParam(parameters, 'OSD_W_RESTVOLT', 10.0),
      osdWAcrvolt: _getDoubleParam(parameters, 'OSD_W_ACRVOLT', 3.6),
      osdWLq: _getIntParam(parameters, 'OSD_W_LQ', 30),
      osdWSnr: _getIntParam(parameters, 'OSD_W_SNR', -10),
    );
  }

  static int _getIntParam(
      Map<String, dynamic> params, String key, int defaultValue) {
    final value = params[key];
    if (value == null) return defaultValue;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return defaultValue;
  }

  static double _getDoubleParam(
      Map<String, dynamic> params, String key, double defaultValue) {
    final value = params[key];
    if (value == null) return defaultValue;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is num) return value.toDouble();
    return defaultValue;
  }

  Map<String, double> toParameters() {
    return {
      'OSD_W_RSSI': osdWRssi.toDouble(),
      'OSD_W_NSAT': osdWNsat.toDouble(),
      'OSD_W_BATVOLT': osdWBatvolt,
      'OSD_W_TERR': osdWTerr.toDouble(),
      'OSD_W_AVGCELLV': osdWAvgcellv,
      'OSD_W_RESTVOLT': osdWRestvolt,
      'OSD_W_ACRVOLT': osdWAcrvolt,
      'OSD_W_LQ': osdWLq.toDouble(),
      'OSD_W_SNR': osdWSnr.toDouble(),
    };
  }
}

/// OSD屏幕配置（OSD1-OSD4）
class OsdScreenConfig {
  final int screenNumber; // 1-4
  final bool enabled;
  final int chanMin; // PWM范围最小值
  final int chanMax; // PWM范围最大值

  const OsdScreenConfig({
    required this.screenNumber,
    this.enabled = true,
    this.chanMin = 0,
    this.chanMax = 0,
  });

  factory OsdScreenConfig.fromParameters(
      int screenNum, Map<String, dynamic> parameters) {
    final prefix = 'OSD${screenNum}';
    return OsdScreenConfig(
      screenNumber: screenNum,
      enabled: _getIntParam(parameters, '${prefix}_ENABLE', 1) != 0,
      chanMin: _getIntParam(parameters, '${prefix}_CHAN_MIN', 0),
      chanMax: _getIntParam(parameters, '${prefix}_CHAN_MAX', 0),
    );
  }

  static int _getIntParam(
      Map<String, dynamic> params, String key, int defaultValue) {
    final value = params[key];
    if (value == null) return defaultValue;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return defaultValue;
  }

  Map<String, double> toParameters() {
    final prefix = 'OSD${screenNumber}';
    return {
      '${prefix}_ENABLE': enabled ? 1.0 : 0.0,
      '${prefix}_CHAN_MIN': chanMin.toDouble(),
      '${prefix}_CHAN_MAX': chanMax.toDouble(),
    };
  }
}

/// OSD选项位掩码工具类
class OsdOptionsHelper {
  static int useDecimalPack = 1 << 0;
  static int invertedWindArrow = 1 << 1;
  static int invertedAhRoll = 1 << 2;
  static int feetToMiles = 1 << 3;
  static int disableCrosshair = 1 << 4;
  static int translateArrows = 1 << 5;
  static int aviationStyleAh = 1 << 6;
  static int prefixLqWithRfMode = 1 << 7;

  static bool hasOption(int options, int option) {
    return (options & option) != 0;
  }

  static int setOption(int options, int option, bool enabled) {
    if (enabled) {
      return options | option;
    } else {
      return options & ~option;
    }
  }
}

/// OSD类型选项
class OsdTypeOption {
  final int value;
  final String label;
  final String description;

  OsdTypeOption({
    required this.value,
    required this.label,
    required this.description,
  });

  static final List<OsdTypeOption> options = [
    OsdTypeOption(value: 0, label: '无', description: AppText.tr('禁用OSD', 'Disable OSD')),
    OsdTypeOption(value: 1, label: 'MAX7456', description: AppText.tr('模拟图传OSD芯片', 'Analog VTX OSD chip')),
    OsdTypeOption(value: 2, label: 'SITL', description: AppText.tr('仿真模式', 'Simulation mode')),
    OsdTypeOption(value: 3, label: 'TXONLY', description: AppText.tr('仅发送端', 'Transmitter only')),
    OsdTypeOption(value: 4, label: 'FrSky OSD', description: AppText.tr('FrSky图传OSD', 'FrSky VTX OSD')),
    OsdTypeOption(value: 5, label: 'MSP DisplayPort', description: AppText.tr('MSP显示Port', 'MSP display port')),
    OsdTypeOption(value: 6, label: 'DisplayPort', description: AppText.tr('显示Port', 'Display port')),
  ];
}

/// OSD单位选项
class OsdUnitsOption {
  final int value;
  final String label;
  final String description;

  OsdUnitsOption({
    required this.value,
    required this.label,
    required this.description,
  });

  static final List<OsdUnitsOption> options = [
    OsdUnitsOption(value: 0, label: AppText.tr('公制', 'Metric'), description: AppText.tr('Metric (米、公里/小时、摄氏度)', 'Metric (m, km/h, °C)')),
    OsdUnitsOption(
        value: 1, label: AppText.tr('英制', 'Imperial'), description: AppText.tr('Imperial (英尺、英里/小时、华氏度)', 'Imperial (ft, mph, °F)')),
    OsdUnitsOption(value: 2, label: AppText.tr('瑞典', 'Swedish'), description: 'Swedish'),
    OsdUnitsOption(value: 3, label: AppText.tr('航空', 'Aviation'), description: AppText.tr('Aviation (英尺、节、摄氏度)', 'Aviation (ft, knots, °C)')),
  ];
}

/// OSD切换方法选项
class OsdSwMethodOption {
  final int value;
  final String label;
  final String description;

  OsdSwMethodOption({
    required this.value,
    required this.label,
    required this.description,
  });

  static final List<OsdSwMethodOption> options = [
    OsdSwMethodOption(value: 0, label: AppText.tr('改变时切屏', 'Switch screen on change'), description: AppText.tr('通道值改变时切换屏幕', 'Switch screen when a channel value changes')),
    OsdSwMethodOption(value: 1, label: AppText.tr('PWM范围选择', 'PWM range selection'), description: AppText.tr('根据PWM范围选择屏幕', 'Select screen by PWM range')),
    OsdSwMethodOption(value: 2, label: AppText.tr('跳变+持续', 'Toggle + hold'), description: AppText.tr('低高跳变+持续1秒切换', 'Low-high toggle + hold 1 s to switch')),
  ];
}

/// OSD事件屏幕选项
class OsdEventScreenOption {
  final int value;
  final String label;

  OsdEventScreenOption({
    required this.value,
    required this.label,
  });

  static final List<OsdEventScreenOption> options = [
    OsdEventScreenOption(value: 0, label: AppText.tr('禁用', 'Disabled')),
    OsdEventScreenOption(value: 1, label: AppText.tr('屏幕1', 'Screen 1')),
    OsdEventScreenOption(value: 2, label: AppText.tr('屏幕2', 'Screen 2')),
    OsdEventScreenOption(value: 3, label: AppText.tr('屏幕3', 'Screen 3')),
    OsdEventScreenOption(value: 4, label: AppText.tr('屏幕4', 'Screen 4')),
  ];
}
