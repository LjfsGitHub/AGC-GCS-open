import 'dart:typed_data';

enum InavBatteryCapacityUnit { mAh, mWh }

/// Full MSPV2_INAV_MISC payload state used by INAV "Configuration" tab.
///
/// Encoding/decoding matches INAV Configurator `MSPHelper.crunch(MSPV2_INAV_SET_MISC)`
/// and `processData(MSPV2_INAV_MISC)`.
class InavMiscConfig {
  final int midrc; // i16
  final int minthrottle; // u16
  final int maxthrottle; // u16
  final int mincommand; // u16
  final int failsafeThrottle; // u16

  final int gpsType; // u8
  final int sensorsBaudrate; // u8
  final int gpsUbxSbas; // i8
  final int rssiChannel; // u8
  final double magDeclinationDeg; // float, stored as i16 = deg * 10

  final int vbatScale; // u16
  final int voltageSource; // u8

  final int batteryCells; // u8
  final double vbatDetectCellVoltage; // stored as u16 = V * 100
  final double vbatMinCellVoltage; // stored as u16 = V * 100
  final double vbatMaxCellVoltage; // stored as u16 = V * 100
  final double vbatWarningCellVoltage; // stored as u16 = V * 100

  final int batteryCapacity; // u32
  final int batteryCapacityWarning; // u32 (absolute)
  final int batteryCapacityCritical; // u32 (absolute)
  final InavBatteryCapacityUnit batteryCapacityUnit;

  const InavMiscConfig({
    required this.midrc,
    required this.minthrottle,
    required this.maxthrottle,
    required this.mincommand,
    required this.failsafeThrottle,
    required this.gpsType,
    required this.sensorsBaudrate,
    required this.gpsUbxSbas,
    required this.rssiChannel,
    required this.magDeclinationDeg,
    required this.vbatScale,
    required this.voltageSource,
    required this.batteryCells,
    required this.vbatDetectCellVoltage,
    required this.vbatMinCellVoltage,
    required this.vbatMaxCellVoltage,
    required this.vbatWarningCellVoltage,
    required this.batteryCapacity,
    required this.batteryCapacityWarning,
    required this.batteryCapacityCritical,
    required this.batteryCapacityUnit,
  });

  InavMiscConfig copyWith({
    int? midrc,
    int? minthrottle,
    int? maxthrottle,
    int? mincommand,
    int? failsafeThrottle,
    int? gpsType,
    int? sensorsBaudrate,
    int? gpsUbxSbas,
    int? rssiChannel,
    double? magDeclinationDeg,
    int? vbatScale,
    int? voltageSource,
    int? batteryCells,
    double? vbatDetectCellVoltage,
    double? vbatMinCellVoltage,
    double? vbatMaxCellVoltage,
    double? vbatWarningCellVoltage,
    int? batteryCapacity,
    int? batteryCapacityWarning,
    int? batteryCapacityCritical,
    InavBatteryCapacityUnit? batteryCapacityUnit,
  }) {
    return InavMiscConfig(
      midrc: midrc ?? this.midrc,
      minthrottle: minthrottle ?? this.minthrottle,
      maxthrottle: maxthrottle ?? this.maxthrottle,
      mincommand: mincommand ?? this.mincommand,
      failsafeThrottle: failsafeThrottle ?? this.failsafeThrottle,
      gpsType: gpsType ?? this.gpsType,
      sensorsBaudrate: sensorsBaudrate ?? this.sensorsBaudrate,
      gpsUbxSbas: gpsUbxSbas ?? this.gpsUbxSbas,
      rssiChannel: rssiChannel ?? this.rssiChannel,
      magDeclinationDeg: magDeclinationDeg ?? this.magDeclinationDeg,
      vbatScale: vbatScale ?? this.vbatScale,
      voltageSource: voltageSource ?? this.voltageSource,
      batteryCells: batteryCells ?? this.batteryCells,
      vbatDetectCellVoltage:
          vbatDetectCellVoltage ?? this.vbatDetectCellVoltage,
      vbatMinCellVoltage: vbatMinCellVoltage ?? this.vbatMinCellVoltage,
      vbatMaxCellVoltage: vbatMaxCellVoltage ?? this.vbatMaxCellVoltage,
      vbatWarningCellVoltage:
          vbatWarningCellVoltage ?? this.vbatWarningCellVoltage,
      batteryCapacity: batteryCapacity ?? this.batteryCapacity,
      batteryCapacityWarning:
          batteryCapacityWarning ?? this.batteryCapacityWarning,
      batteryCapacityCritical:
          batteryCapacityCritical ?? this.batteryCapacityCritical,
      batteryCapacityUnit: batteryCapacityUnit ?? this.batteryCapacityUnit,
    );
  }

  static InavMiscConfig decode(Uint8List payload) {
    final bd = ByteData.sublistView(payload);
    var o = 0;
    int needI16() {
      final v = bd.getInt16(o, Endian.little);
      o += 2;
      return v;
    }

    int needU16() {
      final v = bd.getUint16(o, Endian.little);
      o += 2;
      return v;
    }

    int needU8() => payload[o++];
    int needI8() => bd.getInt8(o++);
    int needU32() {
      final v = bd.getUint32(o, Endian.little);
      o += 4;
      return v;
    }

    final midrc = needI16();
    final minthrottle = needU16();
    final maxthrottle = needU16();
    final mincommand = needU16();
    final failsafeThrottle = needU16();

    final gpsType = needU8();
    final sensorsBaudrate = needU8();
    final gpsUbxSbas = needI8();
    final rssiChannel = needU8();

    final magDeclination = needI16() / 10.0;

    final vbatScale = needU16();
    final voltageSource = needU8();

    final batteryCells = needU8();
    final vbatDetect = needU16() / 100.0;
    final vbatMin = needU16() / 100.0;
    final vbatMax = needU16() / 100.0;
    final vbatWarn = needU16() / 100.0;

    final cap = needU32();
    final capWarn = needU32();
    final capCritical = needU32();
    final unit = needU8() != 0
        ? InavBatteryCapacityUnit.mWh
        : InavBatteryCapacityUnit.mAh;

    return InavMiscConfig(
      midrc: midrc,
      minthrottle: minthrottle,
      maxthrottle: maxthrottle,
      mincommand: mincommand,
      failsafeThrottle: failsafeThrottle,
      gpsType: gpsType,
      sensorsBaudrate: sensorsBaudrate,
      gpsUbxSbas: gpsUbxSbas,
      rssiChannel: rssiChannel,
      magDeclinationDeg: magDeclination,
      vbatScale: vbatScale,
      voltageSource: voltageSource,
      batteryCells: batteryCells,
      vbatDetectCellVoltage: vbatDetect,
      vbatMinCellVoltage: vbatMin,
      vbatMaxCellVoltage: vbatMax,
      vbatWarningCellVoltage: vbatWarn,
      batteryCapacity: cap,
      batteryCapacityWarning: capWarn,
      batteryCapacityCritical: capCritical,
      batteryCapacityUnit: unit,
    );
  }

  Uint8List encode() {
    final b = BytesBuilder(copy: false);
    final bd2 = ByteData(2);
    final bd4 = ByteData(4);

    void pushI16(int v) {
      bd2.setInt16(0, v, Endian.little);
      b.add(bd2.buffer.asUint8List());
    }

    void pushU16(int v) {
      bd2.setUint16(0, v & 0xFFFF, Endian.little);
      b.add(bd2.buffer.asUint8List());
    }

    void pushU8(int v) => b.addByte(v & 0xFF);
    void pushI8(int v) => b.addByte(v & 0xFF);

    void pushU32(int v) {
      bd4.setUint32(0, v, Endian.little);
      b.add(bd4.buffer.asUint8List());
    }

    // Mirrors MSPHelper.crunch(MSPV2_INAV_SET_MISC)
    pushI16(midrc);
    pushU16(minthrottle);
    pushU16(maxthrottle);
    pushU16(mincommand);
    pushU16(failsafeThrottle);
    pushU8(gpsType);
    pushU8(sensorsBaudrate);
    pushI8(gpsUbxSbas);
    pushU8(rssiChannel);
    pushI16((magDeclinationDeg * 10).round());
    pushU16(vbatScale);
    pushU8(voltageSource);
    pushU8(batteryCells);
    pushU16((vbatDetectCellVoltage * 100).round());
    pushU16((vbatMinCellVoltage * 100).round());
    pushU16((vbatMaxCellVoltage * 100).round());
    pushU16((vbatWarningCellVoltage * 100).round());
    pushU32(batteryCapacity);
    pushU32(batteryCapacityWarning);
    pushU32(batteryCapacityCritical);
    pushU8(batteryCapacityUnit == InavBatteryCapacityUnit.mAh ? 0 : 1);

    return b.takeBytes();
  }
}

class InavBoardAlignment {
  final int roll; // i16 (tenths of degree)
  final int pitch;
  final int yaw;

  const InavBoardAlignment(
      {required this.roll, required this.pitch, required this.yaw});

  factory InavBoardAlignment.decode(Uint8List payload) {
    final bd = ByteData.sublistView(payload);
    return InavBoardAlignment(
      roll: bd.getInt16(0, Endian.little),
      pitch: bd.getInt16(2, Endian.little),
      yaw: bd.getInt16(4, Endian.little),
    );
  }

  Uint8List encode() {
    final bd = ByteData(6);
    bd.setInt16(0, roll, Endian.little);
    bd.setInt16(2, pitch, Endian.little);
    bd.setInt16(4, yaw, Endian.little);
    return bd.buffer.asUint8List();
  }
}

class InavCurrentMeterConfig {
  final int scale; // i16
  final int offset; // i16 (INAV UI shows /10)
  final int type; // u8
  final int capacity; // i16

  const InavCurrentMeterConfig(
      {required this.scale,
      required this.offset,
      required this.type,
      required this.capacity});

  factory InavCurrentMeterConfig.decode(Uint8List payload) {
    final bd = ByteData.sublistView(payload);
    return InavCurrentMeterConfig(
      scale: bd.getInt16(0, Endian.little),
      offset: bd.getInt16(2, Endian.little),
      type: bd.getUint8(4),
      capacity: bd.getInt16(5, Endian.little),
    );
  }

  Uint8List encode() {
    final payload = Uint8List(7);
    final bd = ByteData.sublistView(payload);
    bd.setInt16(0, scale, Endian.little);
    bd.setInt16(2, offset, Endian.little);
    payload[4] = type & 0xFF;
    bd.setInt16(5, capacity, Endian.little);
    return payload;
  }
}

class InavVtxConfig {
  final int band; // 0 means "no band"
  final int channel; // 1..8
  final int power;
  final int lowPowerDisarm;

  /// 官方 `tabs/configuration.js:165-176` 用 `FC.VTX_CONFIG.power_min .. power_count`
  /// 生成 `#vtx_power` 的候选。两个值都在 `MSP_VTX_CONFIG` 应答的尾部
  /// （`fc_msp.c`：`powerCount`=第 10 字节、`minPowerIndex`=第 11 字节）。
  /// 老固件不返回这两个字节时保持 0，页面退回数字输入框。
  final int powerMin;
  final int powerCount;

  const InavVtxConfig(
      {required this.band,
      required this.channel,
      required this.power,
      required this.lowPowerDisarm,
      this.powerMin = 0,
      this.powerCount = 0});

  /// 固件给了功率等级个数才算「可选」。
  bool get hasPowerTable => powerCount > powerMin;

  factory InavVtxConfig.decode(Uint8List payload) {
    // INAV 的 MSP_VTX_CONFIG 应答布局（fc_msp.c:1648 起，与 Betaflight 完全不同）：
    //   [0] deviceType | [1] band | [2] channel | [3] power | [4] pitmode
    //   [5] ready | [6] lowPowerDisarm | [7] vtxtableAvailable
    //   [8] bandCount | [9] channelCount | [10] powerCount | [11] minPowerIndex
    // 旧实现按 BF 布局读 u16 channelFreqIndex，band/channel/power 全是错位的。
    if (payload.isEmpty) {
      return const InavVtxConfig(
          band: 0, channel: 1, power: 0, lowPowerDisarm: 0);
    }
    // 长度 1 表示 VTXDEV_UNKNOWN：没装 VTX
    if (payload.length < 5) {
      return const InavVtxConfig(
          band: 0, channel: 1, power: 0, lowPowerDisarm: 0);
    }
    // 长度 < 8 的短包按 Betaflight 老布局兜底（u16 索引 + power + pitmode + lowPowerDisarm）
    if (payload.length < 8) {
      final bd = ByteData.sublistView(payload);
      final chanIndex = bd.getUint16(0, Endian.little);
      int band = 0;
      int channel = 1;
      if (chanIndex != 0xFFFF && chanIndex <= 6000) {
        band = (chanIndex ~/ 8) + 1;
        channel = (chanIndex % 8) + 1;
      }
      return InavVtxConfig(
          band: band,
          channel: channel,
          power: bd.getUint8(2),
          lowPowerDisarm: payload.length >= 5 ? bd.getUint8(4) : 0);
    }
    return InavVtxConfig(
      band: payload[1],
      channel: payload[2] == 0 ? 1 : payload[2],
      power: payload[3],
      lowPowerDisarm: payload[6],
      // 尾部的可选字段：长度够才取，否则保持 0（页面会退回数字框）。
      powerCount: payload.length >= 11 ? payload[10] : 0,
      powerMin: payload.length >= 12 ? payload[11] : 0,
    );
  }

  Uint8List encode() {
    final payload = Uint8List(5);
    final bd = ByteData.sublistView(payload);
    final idx = band <= 0 ? 0xFFFF : (((band - 1) * 8) + (channel - 1));
    bd.setUint16(0, idx & 0xFFFF, Endian.little);
    payload[2] = power & 0xFF;
    payload[3] = 0; // pit mode disabled
    payload[4] = lowPowerDisarm & 0xFF;
    return payload;
  }
}
