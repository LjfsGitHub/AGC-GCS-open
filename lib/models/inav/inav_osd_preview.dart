import 'inav_osd.dart';

/// OSD 预览盒的「字符画」数据层。
///
/// 官方 INAV Configurator 的 OSD 预览不是把元素名摆在格子里，而是先给每个元素
/// 生成一串**字符编码**（`OSD_ITEMS[].preview`，`tabs/osd.js:930+`），再把这串
/// 编码按 12×18 的 MAX7456 点阵画到预览画布上（`OSD.GUI.updatePreviews()`，
/// `tabs/osd.js:3219-3304`）。其中：
///   * 符号字符用 `FONT.symbol(SYM.X)` 取（`osd.js:390-392`），即把 SYM 表里的
///     字模地址直接当 charCode 用；
///   * 小数用「半高小数点」字符替换（`FONT.embed_dot`，`osd.js:394-401`）——
///     数字 `3.90` 会变成 `3<0xA1半点>9<0xB1半点>0`；
///   * 同一格被两个元素占用时官方把该格标红（`osd.js:3286-3290`）。
///
/// 本文件只做「元素 → 字符编码串」与「字符编码串 → 预览缓冲」两件事，不碰 UI。

/// 官方 `tabs/osd.js:18-157` 的 SYM 表（只收录预览串里用到的项）。
///
/// 注意 MAX7456 每页 256 个字符：`< 0x100` 在第一页、`>= 0x100` 在第二页。
/// 官方随包 `.mcm` 两页共 512 个字形都能画（R48 起，见 `InavOsdFont`），
/// 仅兜底的 `clarity.png` 只有第一页。
abstract final class InavOsdSym {
  static const int rssi = 0x01;
  static const int lq = 0x02;
  static const int lat = 0x03;
  static const int lon = 0x04;
  static const int azimuth = 0x05;
  static const int gpsSat1 = 0x08;
  static const int gpsSat2 = 0x09;
  static const int degrees = 0x0B;
  static const int heading = 0x0C;
  static const int scale = 0x0D;
  static const int gpsHdp1 = 0x0E;
  static const int gpsHdp2 = 0x0F;
  static const int home = 0x10;
  static const int direction = 0x17;
  static const int volt = 0x1F;
  static const int vtxPower = 0x27;
  static const int milliohm = 0x62;
  static const int batt = 0x63;
  static const int amp = 0x6A;
  static const int mahKm0 = 0x6B;
  static const int mahKm1 = 0x6C;
  static const int wh = 0x6D;
  static const int whKm = 0x6E;
  static const int watt = 0x71;
  static const int mw = 0x72;
  static const int tripDist = 0x75;
  static const int altM = 0x76;
  static const int altFt = 0x78;
  static const int distKm = 0x7E;
  static const int distMi = 0x80;
  static const int distNm = 0x81;
  static const int m = 0x82;
  static const int km = 0x83;
  static const int windHoriz = 0x86;
  static const int windVert = 0x87;
  static const int kmh3d = 0x88;
  static const int rpm = 0x8B;
  static const int air = 0x8C;
  static const int ftS = 0x8D;
  static const int mS = 0x8F;
  static const int kmh = 0x90;
  static const int mph = 0x91;
  static const int kt = 0x92;
  static const int mahMi0 = 0x93;
  static const int mahMi1 = 0x94;
  static const int thr = 0x95;
  static const int tempF = 0x96;
  static const int tempC = 0x97;
  static const int mah = 0x99;
  static const int glideslope = 0x9C;
  static const int onM = 0x9E;
  static const int flyM = 0x9F;
  static const int clock = 0xA0;
  static const int zeroHalfTrailingDot = 0xA1;
  static const int rollLeft = 0xAD;
  static const int rollLevel = 0xAE;
  static const int rollRight = 0xAF;
  static const int pitchUp = 0xB0;
  static const int zeroHalfLeadingDot = 0xB1;
  static const int pitchDown = 0xBB;
  static const int gforce = 0xBC;
  static const int gforceX = 0xBD;
  static const int gforceY = 0xBE;
  static const int gforceZ = 0xBF;
  static const int baroTemp = 0xC0;
  static const int imuTemp = 0xC1;
  static const int temp = 0xC2;
  static const int escTemp = 0xC3;
  static const int headingN = 0xC8;
  static const int headingW = 0xCB;
  static const int headingDividedLine = 0xCC;
  static const int headingLine = 0xCD;
  static const int max = 0xCE;
  static const int profile = 0xCF;
  static const int switchIndicatorHigh = 0xD2;
  static const int glideRange = 0xD4;
  static const int glideMins = 0xD5;
  static const int flightMinsRemaining = 0xDA;
  static const int groundCourse = 0xDC;
  static const int alert = 0xDD;
  static const int minGndSpeed = 0xDE;
  static const int crossTrackError = 0xFC;
  static const int adsb = 0xFD;
  static const int blackbox = 0xFE;

  /// 第二页符号（`>= 0x100`）：官方 `.mcm` 的第 256.. 个字形，
  /// 兜底 `clarity.png` 只有第一页。
  static const int dirToHome = 0x13C;
  static const int flightDistRemaining = 0x167;
  static const int odometer = 0x168;
  static const int throttleGaugeEmpty = 0x16B;
  static const int throttleGaugeFull = 0x16D;
  static const int panServoIsOffsetL = 0x1C7;
  static const int pilotLogoSmlL = 0x1D5;
  static const int pilotLogoSmlC = 0x1D6;
  static const int pilotLogoSmlR = 0x1D7;
}

/// `FONT.symbol(hexVal)`（`tabs/osd.js:390`）。
String _sym(int code) => String.fromCharCode(code);

/// `FONT.embed_dot(str)`（`tabs/osd.js:394-401`）：把 `d.d` 里的两个点换成
/// MAX7456 的半高小数点字符（前者取左半、后者取右半）。
String _embedDot(String str) {
  const zero = 0x30;
  final re = RegExp(r'\d\.\d');
  return str.replaceAllMapped(re, (m) {
    final s = m.group(0)!;
    final c1 = s.codeUnitAt(0) + InavOsdSym.zeroHalfTrailingDot - zero;
    final c2 = s.codeUnitAt(2) + InavOsdSym.zeroHalfLeadingDot - zero;
    return _sym(c1) + _sym(c2);
  });
}

/// 单位后缀（`osdDecimalsDistancePreview`，`tabs/osd.js:512-533`）。
/// 官方 `preferences.units`：0 Imperial / 1 Metric / 3 UK / 4 GA。
int _distUnitSym(int units) {
  switch (units) {
    case 0:
    case 3:
      return InavOsdSym.distMi;
    case 4:
      return InavOsdSym.distNm;
    default:
      return InavOsdSym.distKm;
  }
}

int _altUnitSym(int units) {
  switch (units) {
    case 0:
    case 3:
    case 4:
      return InavOsdSym.altFt;
    default:
      return InavOsdSym.altM;
  }
}

/// 元素 key → 预览字符编码串。
///
/// 逐项口径取自 `tabs/osd.js:930-2100` 的 `preview:` 字段；`function(osd_data)`
/// 形式的项取官方函数体里的符号与代表数值（小数位设置固件侧可变，这里固定用
/// 默认档，见 docs 里的已知差异）。
///
/// 返回 `''` 表示官方该元素本身没有预览（例如 `ARTIFICIAL_HORIZON` 是图形元素，
/// 官方用 `AH_CROSSHAIRS`/`AH_BAR9` 系列**多格图形**拼，不是一行字符）。
String inavOsdPreviewText(String key, {int units = 1}) {
  final dist = _distUnitSym(units);
  final alt = _altUnitSym(units);
  switch (key) {
    // ── 通用 ─────────────────────────────────────────────── osd.js:938-1010
    case 'RSSI_VALUE':
      return '${_sym(InavOsdSym.rssi)}99';
    case 'MAIN_BATT_VOLTAGE':
    case 'SAG_COMP_MAIN_BATT_VOLTAGE':
      // osdDecimalsMainBatteryPreview（osd.js:465-473）：默认 16.8
      return _sym(InavOsdSym.batt) + _embedDot('16.8') + _sym(InavOsdSym.volt);
    case 'MAIN_BATT_CELL_VOLTAGE':
      return _sym(InavOsdSym.batt) + _embedDot('3.90') + _sym(InavOsdSym.volt);
    case 'SAG_COMP_MAIN_BATT_CELL_VOLTAGE':
      return _sym(InavOsdSym.batt) + _embedDot('4.18') + _sym(InavOsdSym.volt);
    case 'POWER_SUPPLY_IMPEDANCE':
      return ' 23${_sym(InavOsdSym.milliohm)}';
    case 'MAIN_BATT_REMAINING_PERCENTAGE':
      return '${_sym(InavOsdSym.batt)}100%';
    case 'REMAINING_FLIGHT_TIME':
      return '${_sym(InavOsdSym.flightMinsRemaining)}10:35';
    case 'REMAINING_FLIGHT_DISTANCE':
      // 官方用第二页的 FLIGHT_DIST_REMAINING；位图无此字模，退化成距离串。
      return _embedDot('24.9') + _sym(dist);
    case 'THROTTLE_POSITION':
      return ' ${_sym(InavOsdSym.thr)} 69';
    case 'SCALED_THROTTLE_POSITION':
      return '${_sym(InavOsdSym.scale)}${_sym(InavOsdSym.thr)} 51';
    case 'CRAFT_NAME':
      return '[CRAFT_NAME]';
    case 'PILOT_NAME':
      return '[PILOT_NAME]';
    case 'FLYMODE':
      return 'ACRO';
    case 'MESSAGES':
      // 28 字符，同固件 OSD_MESSAGE_LENGTH（osd.js:1020）
      return '       SYSTEM MESSAGE       ';
    case 'HEADING':
      return '${_sym(InavOsdSym.heading)}175${_sym(InavOsdSym.degrees)}';
    case 'HEADING_GRAPH':
      // osd.js:1030-1038：W|┃|N|┃|E 的 9 格罗盘带
      return _sym(InavOsdSym.headingW) +
          _sym(InavOsdSym.headingLine) +
          _sym(InavOsdSym.headingDividedLine) +
          _sym(InavOsdSym.headingLine) +
          _sym(InavOsdSym.headingN) +
          _sym(InavOsdSym.headingLine) +
          _sym(InavOsdSym.headingDividedLine) +
          _sym(InavOsdSym.headingLine) +
          _sym(InavOsdSym.azimuth);
    case 'RTC_TIME':
      return '${_sym(InavOsdSym.clock)}13:37:25';
    case 'RC_SOURCE':
      return 'MSP';
    case 'GLIDESLOPE':
      return _sym(InavOsdSym.glideslope) + _embedDot('12.3');
    case 'GLIDE_TIME':
      return '${_sym(InavOsdSym.glideMins)}02:34';
    case 'GLIDE_RANGE':
      return _sym(InavOsdSym.glideRange) + _embedDot('12.3');
    case 'PAN_SERVO_CENTRED':
      return '120${_sym(InavOsdSym.degrees)}';
    case 'MISSION_INFO':
      return 'M1/6>101WP';
    case 'VERSION':
      return 'INAV 2.7.0';
    case 'BLACKBOX':
      return '${_sym(InavOsdSym.blackbox)}REC';

    // ── 温度 ─────────────────────────────────────────────── osd.js:756-830
    case 'IMU_TEMPERATURE':
      return '32${_sym(InavOsdSym.imuTemp)}';
    case 'BARO_TEMPERATURE':
      return '32${_sym(InavOsdSym.baroTemp)}';
    case 'ESC_TEMPERATURE':
      return '32${_sym(InavOsdSym.escTemp)}';
    case 'SENSOR1_TEMPERATURE':
    case 'SENSOR2_TEMPERATURE':
    case 'SENSOR3_TEMPERATURE':
    case 'SENSOR4_TEMPERATURE':
    case 'SENSOR5_TEMPERATURE':
    case 'SENSOR6_TEMPERATURE':
    case 'SENSOR7_TEMPERATURE':
    case 'SENSOR8_TEMPERATURE':
      return '32${_sym(InavOsdSym.tempC)}';

    // ── 高度 / 速度 ────────────────────────────────────────
    case 'ALTITUDE':
      // osdDecimalsAltitudePreview（osd.js:475-493）
      return ' 114${_sym(alt)}';
    case 'MSL_ALTITUDE':
      return ' 142${_sym(alt)}';
    case 'VARIO':
    case 'VERTICAL_SPEED_INDICATOR':
      // 官方 VARIO 是第二页的 2A 箭头串，这里退化成数值 + m/s
      return _embedDot('0.5') + _sym(InavOsdSym.mS);
    case 'AIR_SPEED':
      return '${_sym(InavOsdSym.air)} 24.9${_sym(InavOsdSym.kmh)}';
    case 'MIN_GROUND_SPEED':
      return _sym(InavOsdSym.minGndSpeed) + _embedDot('12.3') + _sym(InavOsdSym.kmh);
    case 'AIR_MAX_SPEED':
      return _embedDot('48.2') + _sym(InavOsdSym.kmh);
    case 'GPS_SPEED':
      return _embedDot('24.9') + _sym(InavOsdSym.kmh);
    case '3D_SPEED':
      return _embedDot('25.4') + _sym(InavOsdSym.kmh3d);
    case 'GPS_MAX_SPEED':
      return _embedDot('48.2') + _sym(InavOsdSym.kmh);
    case '3D_MAX_SPEED':
      return _embedDot('49.0') + _sym(InavOsdSym.kmh3d);
    case 'G_FORCE':
      return _sym(InavOsdSym.gforce) + _embedDot('1.00');
    case 'G_FORCE_X':
      return _sym(InavOsdSym.gforceX) + _embedDot('-0.10');
    case 'G_FORCE_Y':
      return _sym(InavOsdSym.gforceY) + _embedDot('-0.20');
    case 'G_FORCE_Z':
      return _sym(InavOsdSym.gforceZ) + _embedDot('-0.30');

    // ── 计时 ─────────────────────────────────────────────── osd.js:1188-1200
    case 'ONTIME':
      return '${_sym(InavOsdSym.onM)}04:11';
    case 'FLYTIME':
    case 'ONTIME_FLYTIME':
      return '${_sym(InavOsdSym.flyM)}04:11';

    // ── 姿态角 ───────────────────────────────────────────── osd.js:1212-1240
    case 'PITCH_ANGLE':
      return '${_sym(InavOsdSym.pitchUp)} 12${_sym(InavOsdSym.degrees)}';
    case 'ROLL_ANGLE':
      return '${_sym(InavOsdSym.rollLevel)} 12${_sym(InavOsdSym.degrees)}';

    // ── 电流 / 功耗 ────────────────────────────────────────
    case 'CURRENT_DRAW':
      return _sym(InavOsdSym.amp) + _embedDot('12.3');
    case 'MAH_DRAWN':
      return '245${_sym(InavOsdSym.mah)}';
    case 'WH_DRAWN':
      return _embedDot('12.3') + _sym(InavOsdSym.wh);
    case 'POWER':
      return '150${_sym(InavOsdSym.watt)}';
    case 'MAIN_BATT_REMAINING_CAPACITY':
      return '1200${_sym(InavOsdSym.mah)}';
    case 'EFFICIENCY_MAH':
      return '${_sym(InavOsdSym.mahKm0)}${_sym(InavOsdSym.mahKm1)}';
    case 'EFFICIENCY_WH':
      return _embedDot('12.3') + _sym(InavOsdSym.whKm);
    case 'CLIMB_EFFICIENCY':
      return _embedDot('3.0') + _sym(InavOsdSym.mS);
    case 'PLIMIT_REMAINING_BURST_TIME':
      return _embedDot('10.0S');
    case 'PLIMIT_ACTIVE_CURRENT_LIMIT':
      return _embedDot('42.1') + _sym(InavOsdSym.amp);
    case 'PLIMIT_ACTIVE_POWER_LIMIT':
      return '500${_sym(InavOsdSym.watt)}';

    // ── GPS ───────────────────────────────────────────────
    case 'GPS_SATS':
      return '${_sym(InavOsdSym.gpsSat1)}${_sym(InavOsdSym.gpsSat2)}14';
    case 'LATITUDE':
      // osdCoordinatePreview(SYM.LAT, 52.9872367)（osd.js:544-553）
      return _sym(InavOsdSym.lat) + _embedDot('52.9872367');
    case 'LONGITUDE':
      return _sym(InavOsdSym.lon) + _embedDot('114.7652134');
    case 'GPS_HDOP':
      return _sym(InavOsdSym.gpsHdp1) +
          _sym(InavOsdSym.gpsHdp2) +
          _embedDot('1.8');

    // ── 回家 / 航线 ────────────────────────────────────────
    case 'DIRECTION_TO_HOME':
      // 官方用第二页 0x13C 的箭头，位图无字模 → 用 HOME 符号代替
      return _sym(InavOsdSym.home);
    case 'HOME_HEADING_ERROR':
      return '${_sym(InavOsdSym.home)}${_sym(InavOsdSym.heading)} -10'
          '${_sym(InavOsdSym.degrees)}';
    case 'AZIMUTH':
      return '${_sym(InavOsdSym.azimuth)}120${_sym(InavOsdSym.degrees)}';
    case 'DISTANCE_TO_HOME':
      return _sym(InavOsdSym.home) + _embedDot('24.9') + _sym(dist);
    case 'TRIP_DIST':
      return _sym(InavOsdSym.tripDist) + _embedDot('24.9') + _sym(dist);
    case 'ODOMETER':
      return _embedDot('12.3') + _sym(InavOsdSym.km);
    case 'WIND_SPEED_HORIZONTAL':
      return _sym(InavOsdSym.windHoriz) + _embedDot('5.2') + _sym(InavOsdSym.mS);
    case 'WIND_SPEED_VERTICAL':
      return _sym(InavOsdSym.windVert) + _embedDot('1.2') + _sym(InavOsdSym.mS);
    case 'COURSE_HOLD_ERROR':
      return '${_sym(InavOsdSym.heading)}  5${_sym(InavOsdSym.degrees)}';
    case 'COURSE_HOLD_ADJUSTMENT':
      return '${_sym(InavOsdSym.heading)} -90${_sym(InavOsdSym.degrees)}';
    case 'ADSB_INFO':
      return '${_sym(InavOsdSym.adsb)}2';
    case 'COURSE_NEXT_GEOZONE':
      return _sym(InavOsdSym.home);
    case 'ESC_RPM':
      return '${_sym(InavOsdSym.rpm)}12345';

    default:
      return '';
  }
}

/// 预览缓冲里的一格。
class InavOsdPreviewCell {
  const InavOsdPreviewCell({
    required this.charCode,
    required this.itemId,
    this.overlap = false,
  });

  /// MAX7456 字模地址（0~255 才有位图）。
  final int charCode;

  /// 该格归属的元素编号。
  final int itemId;

  /// 多个元素抢同一格（官方把该格底色画成红色，`osd.js:3286-3290`）。
  final bool overlap;

  InavOsdPreviewCell copyWith({bool? overlap}) => InavOsdPreviewCell(
        charCode: charCode,
        itemId: itemId,
        overlap: overlap ?? this.overlap,
      );
}

/// 30×16 / 53×20 的字符缓冲，对应官方 `OSD.data.preview`（`osd.js:3226-3230`）。
class InavOsdPreviewBuffer {
  InavOsdPreviewBuffer({required this.cols, required this.lines})
      : cells = List<InavOsdPreviewCell?>.filled(cols * lines, null);

  final int cols;
  final int lines;
  final List<InavOsdPreviewCell?> cells;

  InavOsdPreviewCell? at(int col, int line) {
    if (col < 0 || col >= cols || line < 0 || line >= lines) return null;
    return cells[line * cols + col];
  }

  bool get hasOverlap => cells.any((c) => c != null && c.overlap);

  /// 某元素占用的格子范围（用于给选中元素描边）。
  ({int x0, int y0, int x1, int y1})? boundsOf(int itemId) {
    int? x0, y0, x1, y1;
    for (var i = 0; i < cells.length; i++) {
      final c = cells[i];
      if (c == null || c.itemId != itemId) continue;
      final x = i % cols;
      final y = i ~/ cols;
      x0 = (x0 == null || x < x0) ? x : x0;
      y0 = (y0 == null || y < y0) ? y : y0;
      x1 = (x1 == null || x > x1) ? x : x1;
      y1 = (y1 == null || y > y1) ? y : y1;
    }
    if (x0 == null || y0 == null || x1 == null || y1 == null) return null;
    return (x0: x0, y0: y0, x1: x1, y1: y1);
  }
}

/// 把已显示元素铺进字符缓冲（官方 `OSD.GUI.updatePreviews()`，`osd.js:3219-3304`）。
///
/// 口径：
/// - 只画 `isVisible` 且左上角落在视口内的元素（官方 `osd.js:3243-3256`）；
/// - 串里的 `\n` 换到下一行行首（`osd.js:3279-3282`）；
/// - 超出右边界继续往右走但丢弃（官方只是跳格，不换行）；
/// - 目标格已被占用 → 覆盖并标红。
InavOsdPreviewBuffer buildInavOsdPreview({
  required int cols,
  required int lines,
  required List<InavOsdItemPosition> items,
  required String Function(int itemId) keyOf,
  int units = 1,
  Map<int, String>? previewOverride,
}) {
  final buffer = InavOsdPreviewBuffer(cols: cols, lines: lines);
  for (var id = 0; id < items.length; id++) {
    final pos = items[id];
    if (!pos.isVisible) continue;
    if (pos.x < 0 || pos.x >= cols || pos.y < 0 || pos.y >= lines) continue;
    final text = previewOverride?[id] ?? inavOsdPreviewText(keyOf(id), units: units);
    if (text.isEmpty) continue;

    var dx = 0;
    var dy = 0;
    for (final unit in text.codeUnits) {
      if (unit == 0x0A) {
        dx = 0;
        dy++;
        continue;
      }
      final x = pos.x + dx;
      final y = pos.y + dy;
      if (x >= cols || y >= lines) {
        dx++;
        continue;
      }
      final idx = y * cols + x;
      final existing = buffer.cells[idx];
      buffer.cells[idx] = InavOsdPreviewCell(
        charCode: unit,
        itemId: id,
        overlap: existing != null,
      );
      dx++;
    }
  }
  return buffer;
}

/// 官方预览里的三处装饰叠加（`tabs/osd.js:3315-3356`）。
///
/// 官方把元素铺进 `OSD.data.preview` 之后，用
/// `OSD.GUI.checkAndProcessSymbolPosition()`「只在空格上补字」的方式再叠三样：
///
/// - **人工地平线**（`ARTIFICIAL_HORIZON` 勾选）：中心左侧第 4 格起连写 9 个
///   `SYM.AH_BAR9_0 + 4`（= `0x14C + 4` = 0x150），`osd.js:3317-3321`；
/// - **准星**（`CROSSHAIRS` 勾选）：按 `osd_crosshairs_style` 分三路 ——
///   `1` = 飞机 5 格（`AH_AIRCRAFT0..4` = 0x1A2..0x1A6，`:3327-3331`）；
///   `2..7` = `AH_CROSSHAIRS[style]` 三元组（`:3334-3339`）；其余（含 0）=
///   `AH_CENTER_LINE`(0x13A) + `AH_CROSSHAIRS[0]`(0x166) +
///   `AH_CENTER_LINE_RIGHT`(0x13B)（`:3340-3344`）；
/// - **水平侧栏**（`HORIZON_SIDEBARS` 勾选）：`AHISIDEBARWIDTHPOSITION = 7`、
///   `AHISIDEBARHEIGHTPOSITION = 3`（`:704-705`），即左右各 7 格、上下各 3 行
///   写 `SYM.AH_DECORATION`(0x131)，再在中心行左右写 `SYM.AH_LEFT`(0x12C) /
///   `SYM.AH_RIGHT`(0x12D)（`:3348-3356`）。
///
/// 中心索引与官方一致：`cols * lines / 2`，行数为偶数时再 `+ cols / 2`
/// （`:3310-3311`）。`osd_horizon_offset` 按「格」平移整条 HUD
/// （官方 `centerPosition - VIDEO_COLS[videoType] * offset`，`:3313`）。
///
/// 必须**在元素铺好之后**调用：官方那三处只在空格上补字，已占用的格不覆盖。
void decorateInavOsdPreview(
  InavOsdPreviewBuffer buffer, {
  bool artificialHorizon = false,
  bool crosshairs = false,
  bool sidebars = false,
  int crosshairsStyle = 0,
  int horizonOffset = 0,
}) {
  if (!artificialHorizon && !crosshairs && !sidebars) return;

  final cols = buffer.cols;
  final lines = buffer.lines;
  var center = (cols * lines) ~/ 2;
  if (lines.isEven) center += cols ~/ 2;
  final hudCenter = center - cols * horizonOffset;

  // 装饰格不属于任何元素，`itemId = -1`（`boundsOf` 不会被查到这个值）。
  void put(int index, int charCode) {
    if (charCode <= 0) return;
    if (index < 0 || index >= buffer.cells.length) return;
    if (buffer.cells[index] != null) return; // 官方：已占用则不覆盖
    buffer.cells[index] =
        InavOsdPreviewCell(charCode: charCode, itemId: -1);
  }

  /// HUD 行内偏移：跨行的偏移直接丢弃（官方靠线性索引，越界会画到邻行）。
  final rowStart = (hudCenter ~/ cols) * cols;
  void putRow(int offset, int charCode) {
    final idx = hudCenter + offset;
    if (idx < rowStart || idx >= rowStart + cols) return;
    put(idx, charCode);
  }

  if (artificialHorizon) {
    for (var i = 0; i < 9; i++) {
      putRow(i - 4, 0x150); // AH_BAR9_0(0x14C) + 4
    }
  }

  if (crosshairs) {
    if (crosshairsStyle == 1) {
      const aircraft = <int>[0x1A2, 0x1A3, 0x1A4, 0x1A5, 0x1A6];
      for (var i = 0; i < aircraft.length; i++) {
        putRow(i - 2, aircraft[i]);
      }
    } else if (crosshairsStyle > 1 && crosshairsStyle < 8) {
      const triples = <List<int>>[
        [0x190, 0x191, 0x192],
        [0x193, 0x194, 0x195],
        [0x196, 0x197, 0x198],
        [0x199, 0x19A, 0x19B],
        [0x19C, 0x19D, 0x19E],
        [0x19F, 0x1A0, 0x1A1],
      ];
      final t = triples[(crosshairsStyle - 2).clamp(0, triples.length - 1)];
      for (var i = 0; i < 3; i++) {
        putRow(i - 1, t[i]);
      }
    } else {
      putRow(-1, 0x13A); // AH_CENTER_LINE
      putRow(0, 0x166); // AH_CROSSHAIRS[0]
      putRow(1, 0x13B); // AH_CENTER_LINE_RIGHT
    }
  }

  if (sidebars) {
    const width = 7; // AHISIDEBARWIDTHPOSITION
    const height = 3; // AHISIDEBARHEIGHTPOSITION
    for (var i = -height; i <= height; i++) {
      put(hudCenter - width + i * cols, 0x131); // AH_DECORATION
      put(hudCenter + width + i * cols, 0x131);
    }
    put(hudCenter - width + 1, 0x12C); // AH_LEFT
    put(hudCenter + width - 1, 0x12D); // AH_RIGHT
  }
}
