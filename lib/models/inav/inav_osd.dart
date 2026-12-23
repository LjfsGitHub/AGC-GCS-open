import 'dart:typed_data';

/// INAV OSD data models (MSP2 INAV OSD layouts / alarms / preferences).
///
/// Reference: INAV Configurator `tabs/osd.js`.
class InavOsdConstants {
  /// `OSD.constants.VISIBLE`
  static const int visibleMask = 0x2000;

  static const List<String> videoTypes = <String>[
    'AUTO',
    'PAL',
    'NTSC',
    'HDZERO',
    'DJIWTF',
    'AVATAR',
    'BF43COMPAT',
    'BFHDCOMPAT',
    'DJI_NATIVE',
  ];

  static const Map<String, int> videoLines = <String, int>{
    'PAL': 16,
    'NTSC': 13,
    'HDZERO': 18,
    'DJIWTF': 22,
    'AVATAR': 20,
    'BF43COMPAT': 16,
    'BFHDCOMPAT': 20,
    'DJI_NATIVE': 20,
  };

  static const Map<String, int> videoCols = <String, int>{
    'PAL': 30,
    'NTSC': 30,
    'HDZERO': 50,
    'DJIWTF': 60,
    'AVATAR': 53,
    'BF43COMPAT': 30,
    'BFHDCOMPAT': 53,
    'DJI_NATIVE': 53,
  };

  /// `OSD.constants.VIDEO_BUFFER_CHARS`（`tabs/osd.js:687-696`）：整屏字符数，
  /// 官方用它做 `display_size.total`（拖放时换算 `position` 要用）。
  static const Map<String, int> videoBufferChars = <String, int>{
    'PAL': 480,
    'NTSC': 390,
    'HDZERO': 900,
    'DJIWTF': 1320,
    'AVATAR': 1060,
    'BF43COMPAT': 480,
    'BFHDCOMPAT': 1060,
    'DJI_NATIVE': 1060,
  };

  /// 数字图传（MSP DisplayPort）能选的制式下标：
  /// `tabs/osd.js:2826` 的 `mspVideoSystem = [1,3,4,5,6,7,8]`
  /// —— 注意 PAL(1) 在里面，NTSC(2) 与 AUTO(0) 不在。
  static const List<int> mspVideoSystems = <int>[1, 3, 4, 5, 6, 7, 8];

  /// 模拟图传能选的制式下标：`osd.js:2827` 的 `analogVideoSystem = [0,1,2]`。
  static const List<int> analogVideoSystems = <int>[0, 1, 2];

  /// 按硬件能力给出下拉里允许出现的制式（官方 `OSD.GUI.updateVideoMode`，
  /// `osd.js:2828-2876`）。
  static List<int> allowedVideoSystems({required bool isMspDisplay}) =>
      isMspDisplay ? mspVideoSystems : analogVideoSystems;

  /// 官方 `OSD.constants.UNIT_TYPES`（`osd.js:697-703`）：
  /// value / 文案 key / 提示 key。5 项都没有 `min_version`，所以全露。
  static const List<InavOsdUnitType> unitTypes = <InavOsdUnitType>[
    InavOsdUnitType(
      value: 0,
      en: 'Imperial',
      zh: '英制',
    ),
    InavOsdUnitType(
      value: 1,
      en: 'Metric',
      zh: '米制',
    ),
    InavOsdUnitType(
      value: 2,
      en: 'Metric + MPH',
      zh: '米制 + 英制',
      tipEn:
          'Use metric units except for the speed, which is displayed in miles per hour.',
      tipZh: '除了速度显示米制单位，其余显示英制单位',
    ),
    InavOsdUnitType(
      value: 3,
      en: 'UK',
      zh: 'UK',
      tipEn:
          'Use imperial units except for the temperature, which is displayed in Celsius.',
      tipZh: '除了温度显示摄氏度外，使用英制单位。',
    ),
    InavOsdUnitType(
      value: 4,
      en: 'General Aviation',
      zh: '通用航空',
      tipEn:
          'Use GA standard units (non-SI): Nautical Miles, Feet, Knots, Celcius.',
      tipZh: '使用GA标准单位(non-SI):海里，英尺，节，摄氏度。',
    ),
  ];
}

/// 单位制式（官方 `OSD.constants.UNIT_TYPES`，`osd.js:697-703`）。
class InavOsdUnitType {
  const InavOsdUnitType({
    required this.value,
    required this.en,
    required this.zh,
    this.tipEn,
    this.tipZh,
  });

  /// `preferences.units` 的取值。
  final int value;
  final String en;
  final String zh;

  /// 官方 `<div class="helpicon">` 的 `title`，只有 2/3/4 三档有。
  final String? tipEn;
  final String? tipZh;

  String label({required bool useZh}) => useZh ? zh : en;
  String? tip({required bool useZh}) => useZh ? tipZh : tipEn;
}

class InavOsdLayoutCounts {
  final int layoutCount;
  final int itemCount;
  const InavOsdLayoutCounts(
      {required this.layoutCount, required this.itemCount});
}

class InavOsdItemPosition {
  final int x;
  final int y;
  final bool isVisible;

  const InavOsdItemPosition({
    required this.x,
    required this.y,
    required this.isVisible,
  });

  InavOsdItemPosition copyWith({int? x, int? y, bool? isVisible}) {
    return InavOsdItemPosition(
      x: x ?? this.x,
      y: y ?? this.y,
      isVisible: isVisible ?? this.isVisible,
    );
  }

  static int pack(InavOsdItemPosition p) {
    return (p.isVisible ? InavOsdConstants.visibleMask : 0) |
        ((p.y & 0x3F) << 6) |
        (p.x & 0x3F);
  }

  static InavOsdItemPosition unpack(int bits) {
    final isVisible = (bits & InavOsdConstants.visibleMask) != 0;
    final x = bits & 0x3F;
    final y = (bits >> 6) & 0x3F;
    return InavOsdItemPosition(x: x, y: y, isVisible: isVisible);
  }
}

class InavOsdPreferences {
  final int videoSystem;
  final int mainVoltageDecimals;
  final int ahiReverseRoll;
  final int crosshairsStyle;
  final int leftSidebarScroll;
  final int rightSidebarScroll;
  final int sidebarScrollArrows;
  final int units;
  final int statsEnergyUnit;
  final int adsbWarningStyle;

  const InavOsdPreferences({
    required this.videoSystem,
    required this.mainVoltageDecimals,
    required this.ahiReverseRoll,
    required this.crosshairsStyle,
    required this.leftSidebarScroll,
    required this.rightSidebarScroll,
    required this.sidebarScrollArrows,
    required this.units,
    required this.statsEnergyUnit,
    required this.adsbWarningStyle,
  });

  factory InavOsdPreferences.defaults() {
    return const InavOsdPreferences(
      videoSystem: 0,
      mainVoltageDecimals: 0,
      ahiReverseRoll: 0,
      crosshairsStyle: 0,
      leftSidebarScroll: 0,
      rightSidebarScroll: 0,
      sidebarScrollArrows: 0,
      units: 0,
      statsEnergyUnit: 0,
      adsbWarningStyle: 0,
    );
  }

  InavOsdPreferences copyWith({
    int? videoSystem,
    int? mainVoltageDecimals,
    int? ahiReverseRoll,
    int? crosshairsStyle,
    int? leftSidebarScroll,
    int? rightSidebarScroll,
    int? sidebarScrollArrows,
    int? units,
    int? statsEnergyUnit,
    int? adsbWarningStyle,
  }) {
    return InavOsdPreferences(
      videoSystem: videoSystem ?? this.videoSystem,
      mainVoltageDecimals: mainVoltageDecimals ?? this.mainVoltageDecimals,
      ahiReverseRoll: ahiReverseRoll ?? this.ahiReverseRoll,
      crosshairsStyle: crosshairsStyle ?? this.crosshairsStyle,
      leftSidebarScroll: leftSidebarScroll ?? this.leftSidebarScroll,
      rightSidebarScroll: rightSidebarScroll ?? this.rightSidebarScroll,
      sidebarScrollArrows: sidebarScrollArrows ?? this.sidebarScrollArrows,
      units: units ?? this.units,
      statsEnergyUnit: statsEnergyUnit ?? this.statsEnergyUnit,
      adsbWarningStyle: adsbWarningStyle ?? this.adsbWarningStyle,
    );
  }

  Uint8List encode() {
    // **固定 9 字节**：这是两代固件唯一的公共可接受长度。
    //
    // 固件写入门禁（7.0.0 / 7.1.2 / 9.0.0 / 9.1.0 一致）：
    //   `if (dataSize == 9
    //    #ifdef USE_ADSB
    //        || dataSize == 10
    //    #endif)`
    // 而 `USE_ADSB` 在常见目标（MATEKF405/MATEKH743/MATEKF722）上**默认没开**：
    // 这类 9.x 板子只收 9 字节，发 10 会被回 `MSP_RESULT_ERROR`。反过来，
    // 开了 USE_ADSB 的板子也接受 9（只是不改 adsb_warning_style）。
    // 所以统一发 9 字节，最大兼容；`adsbWarningStyle` 只读不写。
    return Uint8List.fromList(<int>[
      videoSystem & 0xFF,
      mainVoltageDecimals & 0xFF,
      ahiReverseRoll & 0xFF,
      crosshairsStyle & 0xFF,
      leftSidebarScroll & 0xFF,
      rightSidebarScroll & 0xFF,
      sidebarScrollArrows & 0xFF,
      units & 0xFF,
      statsEnergyUnit & 0xFF,
    ]);
  }

  static InavOsdPreferences decode(Uint8List payload) {
    final bd = ByteData.sublistView(payload);
    int u8(int o) => o < payload.length ? bd.getUint8(o) : 0;
    return InavOsdPreferences(
      videoSystem: u8(0),
      mainVoltageDecimals: u8(1),
      ahiReverseRoll: u8(2),
      crosshairsStyle: u8(3),
      leftSidebarScroll: u8(4),
      rightSidebarScroll: u8(5),
      sidebarScrollArrows: u8(6),
      units: u8(7),
      statsEnergyUnit: u8(8),
      adsbWarningStyle: u8(9),
    );
  }

  String videoTypeName() {
    final idx = videoSystem;
    if (idx < 0 || idx >= InavOsdConstants.videoTypes.length) return 'PAL';
    return InavOsdConstants.videoTypes[idx];
  }

  int resolvedCols() {
    var t = videoTypeName();
    if (t == 'AUTO') t = 'PAL';
    return InavOsdConstants.videoCols[t] ?? 30;
  }

  int resolvedLines() {
    var t = videoTypeName();
    if (t == 'AUTO') t = 'PAL';
    return InavOsdConstants.videoLines[t] ?? 16;
  }

  /// 整屏字符数（官方 `display_size.total`）。
  int resolvedBufferChars() {
    var t = videoTypeName();
    if (t == 'AUTO') t = 'PAL';
    return InavOsdConstants.videoBufferChars[t] ?? 480;
  }

  /// 官方 `updateVideoMode`（`osd.js:2832-2843`）：数字图传却选着模拟制式
  /// （或反过来）时，强制切到 HDZERO / AUTO，并当场回写。
  ///
  /// 返回修正后的偏好；没有改动时返回 `this`。
  InavOsdPreferences normaliseForCapability({required bool isMspDisplay}) {
    final allowed = InavOsdConstants.allowedVideoSystems(
        isMspDisplay: isMspDisplay);
    if (allowed.contains(videoSystem)) return this;
    final fixed = isMspDisplay
        ? InavOsdConstants.videoTypes.indexOf('HDZERO')
        : InavOsdConstants.videoTypes.indexOf('AUTO');
    return copyWith(videoSystem: fixed);
  }
}

class InavOsdAlarms {
  final int rssi;
  final int flyMinutes;
  final int maxAltitude;
  final int dist;
  final int maxNegAltitude;
  final int gforce;
  final int gforceAxisMin;
  final int gforceAxisMax;
  final int current;
  final int imuTempAlarmMin;
  final int imuTempAlarmMax;
  final int baroTempAlarmMin;
  final int baroTempAlarmMax;
  final int adsbDistanceWarning;
  final int adsbDistanceAlert;

  const InavOsdAlarms({
    required this.rssi,
    required this.flyMinutes,
    required this.maxAltitude,
    required this.dist,
    required this.maxNegAltitude,
    required this.gforce,
    required this.gforceAxisMin,
    required this.gforceAxisMax,
    required this.current,
    required this.imuTempAlarmMin,
    required this.imuTempAlarmMax,
    required this.baroTempAlarmMin,
    required this.baroTempAlarmMax,
    required this.adsbDistanceWarning,
    required this.adsbDistanceAlert,
  });

  factory InavOsdAlarms.defaults() {
    return const InavOsdAlarms(
      rssi: 0,
      flyMinutes: 0,
      maxAltitude: 0,
      dist: 0,
      maxNegAltitude: 0,
      gforce: 0,
      gforceAxisMin: 0,
      gforceAxisMax: 0,
      current: 0,
      imuTempAlarmMin: 0,
      imuTempAlarmMax: 0,
      baroTempAlarmMin: 0,
      baroTempAlarmMax: 0,
      adsbDistanceWarning: 0,
      adsbDistanceAlert: 0,
    );
  }

  InavOsdAlarms copyWith({
    int? rssi,
    int? flyMinutes,
    int? maxAltitude,
    int? dist,
    int? maxNegAltitude,
    int? gforce,
    int? gforceAxisMin,
    int? gforceAxisMax,
    int? current,
    int? imuTempAlarmMin,
    int? imuTempAlarmMax,
    int? baroTempAlarmMin,
    int? baroTempAlarmMax,
    int? adsbDistanceWarning,
    int? adsbDistanceAlert,
  }) {
    return InavOsdAlarms(
      rssi: rssi ?? this.rssi,
      flyMinutes: flyMinutes ?? this.flyMinutes,
      maxAltitude: maxAltitude ?? this.maxAltitude,
      dist: dist ?? this.dist,
      maxNegAltitude: maxNegAltitude ?? this.maxNegAltitude,
      gforce: gforce ?? this.gforce,
      gforceAxisMin: gforceAxisMin ?? this.gforceAxisMin,
      gforceAxisMax: gforceAxisMax ?? this.gforceAxisMax,
      current: current ?? this.current,
      imuTempAlarmMin: imuTempAlarmMin ?? this.imuTempAlarmMin,
      imuTempAlarmMax: imuTempAlarmMax ?? this.imuTempAlarmMax,
      baroTempAlarmMin: baroTempAlarmMin ?? this.baroTempAlarmMin,
      baroTempAlarmMax: baroTempAlarmMax ?? this.baroTempAlarmMax,
      adsbDistanceWarning: adsbDistanceWarning ?? this.adsbDistanceWarning,
      adsbDistanceAlert: adsbDistanceAlert ?? this.adsbDistanceAlert,
    );
  }

  Uint8List encode() {
    // **固定 24 字节**：固件 `MSP2_INAV_OSD_SET_ALARMS` 在两代都是
    // `if (dataSize == 24)`，多写 4 个 ADSB 字节会被回 `MSP_RESULT_ERROR`
    // （9.x 的读包是 28 字节，但写入端不接受 28）。ADSB 告警两项不可写。
    final bd = ByteData(24);
    var o = 0;
    bd.setUint8(o++, rssi & 0xFF);
    bd.setUint16(o, flyMinutes & 0xFFFF, Endian.little);
    o += 2;
    bd.setUint16(o, maxAltitude & 0xFFFF, Endian.little);
    o += 2;
    bd.setUint16(o, dist & 0xFFFF, Endian.little);
    o += 2;
    bd.setUint16(o, maxNegAltitude & 0xFFFF, Endian.little);
    o += 2;
    bd.setUint16(o, gforce & 0xFFFF, Endian.little);
    o += 2;
    bd.setInt16(o, gforceAxisMin, Endian.little);
    o += 2;
    bd.setInt16(o, gforceAxisMax, Endian.little);
    o += 2;
    bd.setUint8(o++, current & 0xFF);
    bd.setInt16(o, imuTempAlarmMin, Endian.little);
    o += 2;
    bd.setInt16(o, imuTempAlarmMax, Endian.little);
    o += 2;
    bd.setInt16(o, baroTempAlarmMin, Endian.little);
    o += 2;
    bd.setInt16(o, baroTempAlarmMax, Endian.little);
    return bd.buffer.asUint8List();
  }

  static InavOsdAlarms decode(Uint8List payload) {
    final bd = ByteData.sublistView(payload);
    int o = 0;
    // 越界一律按 0 读：INAV 7.x 的告警包只有 **24 字节**（没有 ADSB 两项），
    // 9.x 是 28 字节。按键值直接 getUint8(25) 会在 7.x 抛
    // `RangeError (byteOffset): index should be less than 24: 25`，整页加载失败
    // —— 现场只看到「OSD 数据加载中…」加一行 RangeError。
    int u8() {
      if (o >= payload.length) return 0;
      return bd.getUint8(o++);
    }
    int u16() {
      if (o + 1 >= payload.length) {
        o = payload.length;
        return 0;
      }
      final v = bd.getUint16(o, Endian.little);
      o += 2;
      return v;
    }

    int i16() {
      if (o + 1 >= payload.length) {
        o = payload.length;
        return 0;
      }
      final v = bd.getInt16(o, Endian.little);
      o += 2;
      return v;
    }

    return InavOsdAlarms(
      rssi: u8(),
      flyMinutes: u16(),
      maxAltitude: u16(),
      dist: u16(),
      maxNegAltitude: u16(),
      gforce: u16(),
      gforceAxisMin: i16(),
      gforceAxisMax: i16(),
      current: u8(),
      imuTempAlarmMin: i16(),
      imuTempAlarmMax: i16(),
      baroTempAlarmMin: i16(),
      baroTempAlarmMax: i16(),
      adsbDistanceWarning: i16(),
      adsbDistanceAlert: i16(),
    );
  }
}
