import 'dart:typed_data';

import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';
import '../../models/inav/inav_adsb_models.dart';
import '../../models/inav/inav_setup_models.dart';

/// GPS 数据服务：MSP_RAW_GPS、MSP_GPSSTATISTICS、MSP_COMP_GPS
class InavGpsService {
  final MspClient _client;
  InavGpsService(this._client);

  Future<InavRawGps> readRawGps() async {
    final resp = await _client.request(
      code: MspCodes.mspRawGps,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 900),
      retries: 1,
    );
    final d = resp.payload;
    // 固件未编译 USE_GPS 时 MSP_RAW_GPS 整个命令不存在（fc_msp.c:1042 `#ifdef USE_GPS`），
    // 会收到 ERROR/空载荷。这种情况下不该让整个页面报错，按「无定位」返回。
    if (resp.isUnsupported || d.length < 10) {
      return const InavRawGps(
        fixType: 0,
        numSat: 0,
        latE7: 0,
        lonE7: 0,
        altCm: 0,
        speedCmS: 0,
        groundCourseCdeg: 0,
        hdop: 0,
      );
    }
    final bd = ByteData.sublistView(d);
    final fix = bd.getUint8(0);
    final sats = bd.getUint8(1);
    final lat = bd.getInt32(2, Endian.little);
    final lon = bd.getInt32(6, Endian.little);
    // 注意：固件 MSP_RAW_GPS 第 10 字节起是 `gpsSol.llh.alt / 100`，单位**已经是米**
    // （fc_msp.c:1049 `sbufWriteU16(dst, gpsSol.llh.alt/100); // meters`）。
    // 模型侧 altCm 仍沿用厘米语义，这里换算回厘米，否则界面高度会小 100 倍。
    final altMeters = d.length >= 12 ? bd.getInt16(10, Endian.little) : 0;
    final altCm = altMeters * 100;
    final speedCmS = d.length >= 14 ? bd.getUint16(12, Endian.little) : 0;
    final groundCourse = d.length >= 16 ? bd.getUint16(14, Endian.little) : 0;
    final hdop = d.length >= 18 ? bd.getUint16(16, Endian.little) : 0;
    return InavRawGps(
      fixType: fix,
      numSat: sats,
      latE7: lat,
      lonE7: lon,
      altCm: altCm,
      speedCmS: speedCmS,
      groundCourseCdeg: groundCourse,
      hdop: hdop,
    );
  }

  /// MSP_GPSSTATISTICS 166，固件不支持时返回 null
  Future<InavGpsStatistics?> readGpsStatistics() async {
    try {
      final resp = await _client.request(
        code: MspCodes.mspGpsStatistics,
        version: MspProtocolVersion.v1,
        timeout: const Duration(milliseconds: 600),
        retries: 1,
      );
      final d = resp.payload;
      if (d.length < 20) return null;
      final bd = ByteData.sublistView(d);
      // 官方 `MSPHelper.js:237-240`：payload >= 21 时第 20 字节是 u-blox
      // hwVersion，供 detectGPSPreset（0x48=M8 / 0x49=M9 / 0x4A=M10）使用。
      final hwVersion = d.length >= 21 ? bd.getUint8(20) : 0;
      return InavGpsStatistics(
        messageDt: bd.getUint16(0, Endian.little),
        errors: bd.getUint32(2, Endian.little),
        timeouts: bd.getUint32(6, Endian.little),
        packetCount: bd.getUint32(10, Endian.little),
        hdop: bd.getUint16(14, Endian.little),
        eph: bd.getUint16(16, Endian.little),
        epv: bd.getUint16(18, Endian.little),
        hwVersion: hwVersion,
      );
    } catch (_) {
      return null;
    }
  }

  /// MSP_COMP_GPS 107，固件不支持时返回 null
  Future<InavCompGps?> readCompGps() async {    try {
      final resp = await _client.request(
        code: MspCodes.mspCompGps,
        version: MspProtocolVersion.v1,
        timeout: const Duration(milliseconds: 600),
        retries: 1,
      );
      final d = resp.payload;
      if (d.length < 5) return null;
      final bd = ByteData.sublistView(d);
      return InavCompGps(
        // 米（不是厘米）：`fc_msp.c:1056` 回的就是 `GPS_distanceToHome`（单位 m）。
        distanceToHomeM: bd.getUint16(0, Endian.little),
        directionToHomeCdeg: bd.getUint16(2, Endian.little),
        update: bd.getUint8(4),
      );
    } catch (_) {
      return null;
    }
  }

  /// MSP2_ADSB_VEHICLE_LIST(0x2090)，固件无 `USE_ADSB` 时返回空表。
  ///
  /// 布局（`fc_msp.c:1093-1118`，与 `MSPHelper.js:243-271` 对齐）：
  /// ```
  /// u8  vehiclesCount        // = MAX_ADSB_VEHICLES（槽位数，不是「有目标数」）
  /// u8  callsignLength       // = ADSB_CALL_SIGN_MAX_LENGTH
  /// u32 vehiclePacketCount
  /// u32 heartbeatPacketCount
  /// n × { char callsign[callsignLength]; u32 icao; i32 lat; i32 lon; i32 alt;
  ///       u16 headingDeg; u8 tslc; u8 emitterType; u8 ttl }
  /// ```
  /// `lat/lon` 固件写的是 `sbufWriteU32`（无符号写入器）但语义是 int32，
  /// 南半球/西半球要按有符号读，所以这里统一 `getInt32`（官方用 `getInt32`）。
  Future<InavAdsbStatus?> readAdsbVehicles() async {
    try {
      final resp = await _client.request(
        code: MspCodes.msp2AdsbVehicleList,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 600),
        retries: 0,
      );
      final d = resp.payload;
      // 头部 10 字节都没有 → 命令不存在/被截断，交给上层按「本固件无 ADSB」处理。
      if (resp.isUnsupported || d.length < 10) return null;
      return parseInavAdsbVehicleList(d);
    } catch (_) {
      return null;
    }
  }
}
