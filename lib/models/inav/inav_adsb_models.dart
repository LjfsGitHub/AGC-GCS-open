/// ADSB 车辆与统计（INAV `MSP2_ADSB_VEHICLE_LIST` 0x2090）。
///
/// 事实来源：
/// - 载荷布局：官方镜像 `inav/src/main/fc/fc_msp.c:1093-1118`（serialize 分支）
///   与配置器 `js/msp/MSPHelper.js:243-271`（parse 分支，两者逐字段一一对应）。
/// - 车辆类型表：`tabs/gps.js:45-67` 的 `ADSB_VEHICLE_TYPE`（0~19，索引即
///   固件 `vehicleValues.emitterType`，对应 MAVLink `ADSB_EMITTER_TYPE_*`）。
library;

import 'dart:typed_data';

/// 单架 ADSB 目标。
///
/// 固件按固定槽位（`MAX_ADSB_VEHICLES`）整表下发，空槽位靠 `ttl == 0` 标记
/// （`fc_msp.c:1100` 起 for 循环遍历全部槽位，不判空）。
class InavAdsbVehicle {
  /// 呼号，固件定长 `ADSB_CALL_SIGN_MAX_LENGTH`，尾部以 0 填充。
  final String callsign;

  /// ICAO 24 位地址。
  final int icao;

  /// 纬度 1e-7 度（固件 `gps.lat`，与 MSP_RAW_GPS 同单位）。
  final int latE7;

  /// 经度 1e-7 度。
  final int lonE7;

  /// 高度，厘米。
  final int altCm;

  /// 航向，度（固件下发的已是 `CENTIDEGREES_TO_DEGREES` 后的整数度，
  /// 见 `fc_msp.c:1107`）。
  final int headingDeg;

  /// TCAS 灵敏度等级。
  final int tslc;

  /// 发射机类型，索引见 [inavAdsbEmitterNames]。
  final int emitterType;

  /// 剩余存活时间，秒。0 = 该槽位没有目标。
  final int ttl;

  const InavAdsbVehicle({
    required this.callsign,
    required this.icao,
    required this.latE7,
    required this.lonE7,
    required this.altCm,
    required this.headingDeg,
    required this.tslc,
    required this.emitterType,
    required this.ttl,
  });

  double get latDeg => latE7 / 10000000.0;
  double get lonDeg => lonE7 / 10000000.0;
  double get altM => altCm / 100.0;

  /// 官方 `tabs/gps.js:565`：只有「坐标非 0 且 ttl > 0」才画到地图上。
  bool get isTrackable => latE7 != 0 && lonE7 != 0 && ttl > 0;

  /// 发射机类型名，越界按 `No info`（官方表 0 号即 `No info`）。
  String get emitterName => emitterType >= 0 &&
          emitterType < inavAdsbEmitterNames.length
      ? inavAdsbEmitterNames[emitterType]
      : inavAdsbEmitterNames[0];

  /// 官方 `tabs/gps.js:46-66` 的 `iconNum`（1..15，对应
  /// `resources/adsb/adsb_<n>.png`）。越界与 0 号一样取 `No info` 的 14 号图标
  /// —— 官方 `ADSB_VEHICLE_TYPE[vehicle.emitterType].icon` 对未知类型会
  /// `TypeError` 直接不画，这里退成「未知机型」图标而不是让整层崩掉。
  int get emitterIconNum => emitterType >= 0 &&
          emitterType < inavAdsbEmitterIconNums.length
      ? inavAdsbEmitterIconNums[emitterType]
      : inavAdsbEmitterIconNums[0];

  /// 机型图标资源路径（官方 `resources/adsb/adsb_<iconNum>.png` 原样随包）。
  String get emitterIconAsset => 'assets/images/adsb/adsb_$emitterIconNum.png';

  /// 官方地图悬停浮层（`tabs/gps.js:436-444` 的 jBox `Mouse`）逐行内容。
  ///
  /// 官方顺序与字段：`callsign` / `lat` / `lon` / `ASL` / `heading` / `type`，
  /// 其中 `lat`、`lon` 是 `raw / 1e7`，`ASL` 是 `altCM / 100`（米），`heading`
  /// 带 `°`。数值格式按 JS `Number.prototype.toString`（整数不带 `.0`）。
  List<InavAdsbTooltipRow> get tooltipRows => <InavAdsbTooltipRow>[
        InavAdsbTooltipRow('callsign', displayName),
        InavAdsbTooltipRow('lat', inavJsNumber(latDeg)),
        InavAdsbTooltipRow('lon', inavJsNumber(lonDeg)),
        InavAdsbTooltipRow('ASL', '${inavJsNumber(altM)}m'),
        InavAdsbTooltipRow('heading', '$headingDeg°'),
        InavAdsbTooltipRow('type', emitterName),
      ];

  /// 呼号为空时用 ICAO 十六进制兜底（官方地图标签直接用 callsign，
  /// 空串会画出没有文字的图标，这里给个可读标识）。
  String get displayName =>
      callsign.isNotEmpty ? callsign : 'ICAO ${icao.toRadixString(16).toUpperCase()}';
}

/// 整表结果 + 两个累计计数（官方 `gps.html:176-195` 的 `adsb_info_block`）。
class InavAdsbStatus {
  /// 固件下发的槽位数（`MAX_ADSB_VEHICLES`），同时也是本次车辆数组长度。
  final int vehiclesCount;

  /// 呼号字段定长。
  final int callsignLength;

  /// 累计收到的 ADSB 车辆报文数。
  final int vehiclePacketCount;

  /// 累计收到的 ADSB 心跳报文数。
  final int heartbeatPacketCount;

  final List<InavAdsbVehicle> vehicles;

  const InavAdsbStatus({
    required this.vehiclesCount,
    required this.callsignLength,
    required this.vehiclePacketCount,
    required this.heartbeatPacketCount,
    required this.vehicles,
  });

  /// 地图上真正要画的目标。
  List<InavAdsbVehicle> get trackableVehicles =>
      vehicles.where((v) => v.isTrackable).toList(growable: false);
}

/// 解析 `MSP2_ADSB_VEHICLE_LIST`(0x2090) 载荷。
///
/// 布局见 [InavAdsbStatus]，事实来源 `fc_msp.c:1093-1118` /
/// `MSPHelper.js:243-271`。载荷不足 10 字节（命令不存在或被截断）返回 null；
/// 声明条数比实际载荷多时只解析完整条目。
InavAdsbStatus? parseInavAdsbVehicleList(Uint8List d) {
  if (d.length < 10) return null;
  final bd = ByteData.sublistView(d);
  final vehiclesCount = bd.getUint8(0);
  final callsignLength = bd.getUint8(1);
  final vehiclePacketCount = bd.getUint32(2, Endian.little);
  final heartbeatPacketCount = bd.getUint32(6, Endian.little);

  const tailBytes = 4 + 4 + 4 + 4 + 2 + 1 + 1 + 1; // icao..ttl = 21
  final vehicles = <InavAdsbVehicle>[];
  var off = 10;
  for (var i = 0; i < vehiclesCount; i++) {
    final entryLen = callsignLength + tailBytes;
    if (off + entryLen > d.length) break;
    final raw = d.sublist(off, off + callsignLength);
    off += callsignLength;
    // 官方 `MSPHelper.js:258`：只保留可打印 ASCII（0 填充自然被滤掉）。
    final callsign =
        String.fromCharCodes(raw.where((b) => b >= 0x20 && b <= 0x7E))
            .trimRight();
    vehicles.add(
      InavAdsbVehicle(
        callsign: callsign,
        icao: bd.getUint32(off, Endian.little),
        latE7: bd.getInt32(off + 4, Endian.little),
        lonE7: bd.getInt32(off + 8, Endian.little),
        altCm: bd.getInt32(off + 12, Endian.little),
        headingDeg: bd.getUint16(off + 16, Endian.little),
        tslc: bd.getUint8(off + 18),
        emitterType: bd.getUint8(off + 19),
        ttl: bd.getUint8(off + 20),
      ),
    );
    off += tailBytes;
  }
  return InavAdsbStatus(
    vehiclesCount: vehiclesCount,
    callsignLength: callsignLength,
    vehiclePacketCount: vehiclePacketCount,
    heartbeatPacketCount: heartbeatPacketCount,
    vehicles: vehicles,
  );
}

/// 地图悬停浮层的一行（官方 `gps.js:436-444` 的 `<br/>` 分段）。
class InavAdsbTooltipRow {
  /// 官方写死的英文键（`callsign` / `lat` / `lon` / `ASL` / `heading` / `type`），
  /// 官方没走 i18n；调用方按此键取本地化文案，取不到时原样显示。
  final String label;

  final String value;

  const InavAdsbTooltipRow(this.label, this.value);
}

/// JS `Number.prototype.toString()` 的等价格式：整数值不带 `.0`。
///
/// 官方浮层直接把 `lat / 10000000` 拼进字符串，JS 对 `48` 打 `48`、对
/// `47.3977` 打 `47.3977`；Dart 的 `double.toString()` 会给出 `48.0`。
String inavJsNumber(double v) {
  if (!v.isFinite) return v.toString();
  if (v == v.roundToDouble() && v.abs() < 1e21) return v.toInt().toString();
  return v.toString();
}

/// 官方 `tabs/gps.js:45-67` 的 `ADSB_VEHICLE_TYPE` 名称列（索引即发射机类型）。
const List<String> inavAdsbEmitterNames = <String>[
  'No info',
  'Light',
  'Small',
  'Large',
  'High vortex large',
  'Heavy',
  'Manuv',
  'Rotorcraft',
  'Unassigned',
  'Glider',
  'Lighter air',
  'Parachute',
  'Ultra light',
  'Unassigned 2',
  'UAV',
  'Space',
  'Unassigned 3',
  'Surface',
  'Service surface',
  'Pint obstacle',
];

/// 与 [inavAdsbEmitterNames] 同序的 `iconNum` 列，逐项照抄
/// `tabs/gps.js:47-66`（`ADSB_VEHICLE_TYPE[i].iconNum`）。
///
/// `resources/adsb/` 只有 1..15 号图；14 号（`No info`）被 0/4/6/8/13/15/16 号
/// 类型复用，12 号是 `Pint obstacle`。
const List<int> inavAdsbEmitterIconNums = <int>[
  14, // 0  No info
  1, // 1  Light
  1, // 2  Small
  2, // 3  Large
  14, // 4  High vortex large
  5, // 5  Heavy
  14, // 6  Manuv
  13, // 7  Rotorcraft
  14, // 8  Unassigned
  6, // 9  Glider
  7, // 10 Lighter air
  15, // 11 Parachute
  1, // 12 Ultra light
  14, // 13 Unassigned 2
  8, // 14 UAV
  14, // 15 Space
  14, // 16 Unassigned 3
  9, // 17 Surface
  10, // 18 Service surface
  12, // 19 Pint obstacle
];
