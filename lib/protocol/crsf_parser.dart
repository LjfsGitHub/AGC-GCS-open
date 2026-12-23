import 'package:flutter/foundation.dart';
import '../models/telemetry_data.dart';
import '../utils/crsf_flight_mode_resolve.dart';

/// CRSF协议解析器
/// 官方协议格式：[sync] [len] [type] [payload...] [crc]
/// - sync: 0xC8（EdgeTX某些出向帧可能是0xEE，建议兼容）
/// - len: 后续字节数（包含 type + payload + crc），即 PayloadLength + 2
/// - crc: CRC8(poly=0xD5)，覆盖范围为 type..payload（不包含sync/len/crc）
class CrsfParser {
  static const int CRSF_SYNC_BYTE = 0xC8;
  static const int CRSF_SYNC_BYTE_EDGETX = 0xEE;

  /// 与 AET CrsfProtocol（RADIO_ADDRESS）及部分 ELRS 模块一致
  static const int CRSF_SYNC_BYTE_RADIO = 0xEA;
  static const int CRSF_FRAME_SIZE_MAX = 64;

  // CRSF消息类型
  static const int CRSF_FRAMETYPE_GPS = 0x02;
  static const int CRSF_FRAMETYPE_VARIO = 0x07; // 垂直速度
  static const int CRSF_FRAMETYPE_BATTERY = 0x08;
  static const int CRSF_FRAMETYPE_VARIO_ALT = 0x09; // Baro altitude（可选含垂直速度）
  static const int CRSF_FRAMETYPE_AIRSPEED = 0x0A;
  static const int CRSF_FRAMETYPE_LINK_STATISTICS = 0x14;
  static const int CRSF_FRAMETYPE_ATTITUDE = 0x1E;
  static const int CRSF_FRAMETYPE_FLIGHT_MODE = 0x21;
  static const int CRSF_FRAMETYPE_AP_CUSTOM_TELEM_LEGACY = 0x7F;
  static const int CRSF_FRAMETYPE_AP_CUSTOM_TELEM = 0x80;

  static const int _crsfApPassthroughSingle = 0xF0;
  static const int _crsfApPassthroughMulti = 0xF2;
  static const int _apPassthroughAppStatus = 0x5001;
  static const int _apArmedBitOffset = 8;

  final TelemetryData telemetryData;
  Function()? onDataUpdated;

  // 解析状态
  int _state = 0; // 0=等待sync, 1=等待len, 2=读取(type+payload+crc)
  int _frameLength = 0;
  List<int> _frameData = [];
  int _dataIndex = 0;

  // 高度缓存（单位：mm）。优先使用BARO_ALTITUDE(0x09)，否则使用GPS(0x02)
  int _baroAltitudeMm = 0;
  int _gpsAltitudeMm = 0;
  /// CRSF 无 HOME 时，用首帧有效海拔作相对高度基准（mm）
  int? _altitudeBaselineMm;

  CrsfParser(this.telemetryData);

  /// 计算CRC8
  int _crc8(List<int> data, int start, int length) {
    int crc = 0;
    for (int i = start; i < start + length; i++) {
      crc ^= data[i];
      for (int j = 0; j < 8; j++) {
        if ((crc & 0x80) != 0) {
          crc = (crc << 1) ^ 0xD5;
        } else {
          crc <<= 1;
        }
        crc &= 0xFF;
      }
    }
    return crc;
  }

  /// [optional] 为 true 时表示当前主协议非 CRSF，仅尝试从混合流中提取 CRSF（如 LQ），不打印 CRC 失败日志，避免 MAVLink 纯流刷屏
  void parseData(List<int> data, {bool optional = false}) {
    for (int byte in data) {
      switch (_state) {
        case 0: // 等待同步字节
          if (byte == CRSF_SYNC_BYTE ||
              byte == CRSF_SYNC_BYTE_EDGETX ||
              byte == CRSF_SYNC_BYTE_RADIO) {
            _state = 1;
            _frameData = [byte];
          }
          break;

        case 1: // 等待长度
          if (byte > 0 && byte <= CRSF_FRAME_SIZE_MAX) {
            _frameLength = byte;
            _dataIndex = 0;
            _frameData.add(byte);
            _state = 2; // 接下来读取 len 字节（type+payload+crc）
          } else {
            _resetState();
          }
          break;

        case 2: // 读取(type+payload+crc)
          _frameData.add(byte);
          _dataIndex++;
          if (_dataIndex >= _frameLength) {
            // type+payload+crc 接收完成，处理帧
            _processFrame(optional: optional);
            _resetState();
          }
          break;
      }
    }
  }

  /// 重置状态
  void _resetState() {
    _state = 0;
    _frameLength = 0;
    _frameData = [];
    _dataIndex = 0;
  }

  /// 处理完整的CRSF帧
  /// [optional] 为 true 时不打印 CRC 失败（主协议为 MAVLink 时仅尝试提取 CRSF LQ，失败属正常）
  void _processFrame({bool optional = false}) {
    // 最小长度：sync + len + type + crc = 4
    if (_frameData.length < 4) {
      return; // 帧不完整
    }

    // 验证CRC
    // - CRC覆盖范围：type(buffer[2]) 到 payload末尾
    // - 不包含sync/len/crc
    final crc = _frameData[_frameData.length - 1];
    final calculatedCrc = _crc8(_frameData, 2, _frameData.length - 3);

    if (crc != calculatedCrc) {
      if (!optional) {
        debugPrint('❌ [CRSF] CRC校验失败: 期望=$calculatedCrc, 实际=$crc');
      }
      return;
    }

    final frameType = _frameData[2];
    // payload：紧跟type之后，直到crc之前
    final payload = _frameData.sublist(3, _frameData.length - 1);

    // 根据消息类型处理
    switch (frameType) {
      case CRSF_FRAMETYPE_GPS:
        _processGpsFrame(payload);
        break;
      case CRSF_FRAMETYPE_VARIO:
        _processVarioFrame(payload);
        break;
      case CRSF_FRAMETYPE_BATTERY:
        _processBatteryFrame(payload);
        break;
      case CRSF_FRAMETYPE_VARIO_ALT:
        _processVarioAltFrame(payload);
        break;
      case CRSF_FRAMETYPE_AIRSPEED:
        _processAirspeedFrame(payload);
        break;
      case CRSF_FRAMETYPE_LINK_STATISTICS:
        _processLinkStatisticsFrame(payload);
        break;
      case CRSF_FRAMETYPE_ATTITUDE:
        _processAttitudeFrame(payload);
        break;
      case CRSF_FRAMETYPE_FLIGHT_MODE:
        _processFlightModeFrame(payload);
        break;
      case CRSF_FRAMETYPE_AP_CUSTOM_TELEM:
      case CRSF_FRAMETYPE_AP_CUSTOM_TELEM_LEGACY:
        _processApCustomTelemFrame(payload);
        break;
      default:
        // debugPrint('ℹ️ [CRSF] 未处理的消息类型: 0x${frameType.toRadixString(16)}');
        break;
    }

    // 更新高度（优先 Baro，否则 GPS）；与 MAVLink 一致存 mm
    _applyAltitudeToTelemetry();

    // 通知数据更新
    onDataUpdated?.call();
  }

  /// 处理GPS帧 (0x02)
  /// 官方格式（big-endian）：
  /// - int32 latitude: degrees * 1e7
  /// - int32 longitude: degrees * 1e7
  /// - int16 ground speed: km/h * 10
  /// - int16 heading: degrees * 100
  /// - uint16 altitude: meters + 1000
  /// - uint8 satellites
  void _processGpsFrame(List<int> payload) {
    if (payload.length < 15) return;

    // 解析GPS数据（big-endian）
    final lat = _readInt32BE(payload, 0);
    final lon = _readInt32BE(payload, 4);
    final speedKmhX10 = _readInt16BE(payload, 8);
    final headingCdeg = _readInt16BE(payload, 10); // degrees * 100
    final altitudeMetersPlus1000 = _readUint16BE(payload, 12);
    final satellites = payload[14];

    // 转换为度
    final wgs84Lat = lat / 1e7;
    final wgs84Lng = lon / 1e7;

    telemetryData.latitude = wgs84Lat;
    telemetryData.longitude = wgs84Lng;
    // GPS altitude: meters + 1000
    final altitudeMeters = altitudeMetersPlus1000 - 1000;
    _gpsAltitudeMm = altitudeMeters * 1000;
    // ground speed: km/h * 10 -> m/s
    final speedMs = (speedKmhX10 / 10.0) / 3.6;
    telemetryData.groundSpeed = speedMs;
    telemetryData.heading = headingCdeg; // cdeg
    telemetryData.satellitesVisible = satellites;
    telemetryData.gpsFixType = satellites > 0 ? 3 : 0; // 3=3D fix
    telemetryData.lastUpdate = DateTime.now();

    debugPrint(
        '📡 [CRSF GPS] lat=$lat, lon=$lon, speedKmhX10=$speedKmhX10, alt(m+1000)=$altitudeMetersPlus1000, sats=$satellites');
  }

  /// 处理VARIO帧 (0x07) - 垂直速度
  /// 官方格式（big-endian）：int16 vertical speed (cm/s)
  void _processVarioFrame(List<int> payload) {
    if (payload.length < 2) return;

    final vspeedCmS = _readInt16BE(payload, 0);

    // 更新遥测数据（转换为m/s）
    telemetryData.vz = vspeedCmS / 100.0;
    telemetryData.lastUpdate = DateTime.now();

    debugPrint(
        '⬆️ [CRSF VARIO] vspeed=${(vspeedCmS / 100.0).toStringAsFixed(2)}m/s');
  }

  /// 处理BARO_ALTITUDE帧 (0x09)
  /// 官方格式（big-endian）：
  /// - uint16 altitude：
  ///   - high bit未设置：单位为分米 + 10000（即 decimetersOffset = value - 10000）
  ///   - high bit设置：单位为米（value & 0x7FFF）
  /// - int16 vertical speed（可选，cm/s）
  void _processVarioAltFrame(List<int> payload) {
    if (payload.length < 2) return;

    final rawAltitude = _readUint16BE(payload, 0);

    int altitudeMm = 0;
    if ((rawAltitude & 0x8000) != 0) {
      // high bit设置：米单位
      final meters = rawAltitude & 0x7FFF;
      altitudeMm = meters * 1000;
    } else {
      // high bit未设置：分米 + 10000
      final decimetersOffset = rawAltitude - 10000;
      altitudeMm = (decimetersOffset * 100).toInt(); // 0.1m -> 100mm
    }

    _baroAltitudeMm = altitudeMm;

    // 可选垂直速度（cm/s）
    if (payload.length >= 4) {
      final vspeedCmS = _readInt16BE(payload, 2);
      telemetryData.vz = vspeedCmS / 100.0;
    }

    telemetryData.lastUpdate = DateTime.now();

    debugPrint('📏 [CRSF BARO_ALT] altitudeMm=$altitudeMm (raw=$rawAltitude)');
  }

  /// 处理电池帧 (0x08)
  /// 官方格式（big-endian）：
  /// - int16 voltage in dV (0.1V)
  /// - int16 current in dA (0.1A)
  /// - int24 used capacity in mAh
  /// - int8 remaining percent
  void _processBatteryFrame(List<int> payload) {
    if (payload.length < 8) return;

    // 解析电池数据（big-endian）
    final voltageDv = _readInt16BE(payload, 0);
    final currentDa = _readInt16BE(payload, 2);
    final usedMah = _readUint24BE(payload, 4);
    final remaining = payload[7];

    // 更新遥测数据
    // voltageBattery: mV。dV(0.1V) -> mV = dV * 100
    // 防闪烁：若新电压为 0 或无效且当前已有有效电压（>3V），不覆盖
    const int minValidVoltageMv = 3000;
    final newVoltageMv = voltageDv * 100;
    if (newVoltageMv >= minValidVoltageMv ||
        telemetryData.voltageBattery <= minValidVoltageMv) {
      telemetryData.voltageBattery = newVoltageMv;
    }
    // currentBattery: cA。dA(0.1A) -> cA = dA * 10
    telemetryData.currentBattery = currentDa * 10;
    telemetryData.currentConsumedMah = usedMah;
    telemetryData.batteryRemaining = remaining.clamp(0, 100); // 百分比
    telemetryData.lastUpdate = DateTime.now();

    debugPrint(
        '🔋 [CRSF Battery] voltage=${(voltageDv / 10.0).toStringAsFixed(1)}V, current=${(currentDa / 10.0).toStringAsFixed(1)}A, used=$usedMah mAh, remaining=$remaining%');
  }

  /// 处理链路统计帧 (0x14)
  /// 格式：uint8_t uplinkRSSI1, uint8_t uplinkRSSI2, uint8_t uplinkLQ, uint8_t uplinkSNR, uint8_t activeAntenna, uint8_t rfMode, uint8_t uplinkPower, uint8_t downlinkRSSI, uint8_t downlinkLQ, uint8_t downlinkSNR
  void _processLinkStatisticsFrame(List<int> payload) {
    if (payload.length < 10) return;

    // 解析链路统计
    final uplinkRSSI1 = payload[0];
    final uplinkRSSI2 = payload[1];
    final uplinkLQ = payload[2];
    final uplinkSNR = payload[3];
    final rfMode = payload[5];
    final txPower = payload[6];
    final downlinkRSSI = payload[7];
    final downlinkLQ = payload[8];
    final downlinkSNR = payload[9];

    // 更新遥测数据
    // 对于ELRS/CRSF，“遥控链路健康”主要看 uplinkLQ（TX->RX 的包成功率，0-100%）
    // RSSI在CRSF里是dBm语义（通常为负值），我们在UI里不再显示RSSI百分比，避免误导。
    telemetryData.lq = uplinkLQ.clamp(0, 100); // LQ值 (0-100)
    telemetryData.rssi = 0; // CRSF模式下不展示RSSI百分比，保持为0避免误用
    telemetryData.lastCrsfLqUpdate = DateTime.now(); // 标记为来自 CRSF，UI 可区分真实 LQ

    // 详情字段：按CRSF-wg官方定义
    // - RSSI字段语义：dBm * -1（uint8），0可能表示未知（RX->FC场景下某些字段会置0）
    telemetryData.crsfUplinkRssi1Dbm = uplinkRSSI1 == 0 ? null : -uplinkRSSI1;
    telemetryData.crsfUplinkRssi2Dbm = uplinkRSSI2 == 0 ? null : -uplinkRSSI2;
    telemetryData.crsfDownlinkRssiDbm =
        downlinkRSSI == 0 ? null : -downlinkRSSI;

    // - SNR字段语义：int8（dB）
    telemetryData.crsfUplinkSnrDb =
        uplinkSNR >= 128 ? uplinkSNR - 256 : uplinkSNR;
    telemetryData.crsfDownlinkSnrDb =
        downlinkSNR >= 128 ? downlinkSNR - 256 : downlinkSNR;

    // RF Mode / TX Power（枚举/数值，先存原始值，展示时可再映射）
    telemetryData.crsfRfMode = rfMode;
    telemetryData.crsfTxPower = txPower;

    telemetryData.lastUpdate = DateTime.now();

    debugPrint(
        '📶 [CRSF Link] uplinkRSSI=$uplinkRSSI1/$uplinkRSSI2, uplinkLQ=$uplinkLQ, downlinkRSSI=$downlinkRSSI, downlinkLQ=$downlinkLQ');
  }

  /// 处理姿态帧 (0x1E)
  /// 官方格式（big-endian）：int16 pitch/roll/yaw in radians/10000
  void _processAttitudeFrame(List<int> payload) {
    if (payload.length < 6) return;

    final pitchRaw = _readInt16BE(payload, 0);
    final rollRaw = _readInt16BE(payload, 2);
    final yawRaw = _readInt16BE(payload, 4);

    // 转换为弧度
    telemetryData.pitch = pitchRaw / 10000.0;
    telemetryData.roll = rollRaw / 10000.0;
    telemetryData.yaw = yawRaw / 10000.0;
    // heading: cdeg（从yaw弧度换算）
    final yawDeg = telemetryData.yaw * 180.0 / 3.141592653589793;
    telemetryData.heading = (yawDeg * 100).toInt();
    telemetryData.lastUpdate = DateTime.now();

    debugPrint(
        '🎯 [CRSF Attitude] pitch=${(pitchRaw / 10000.0).toStringAsFixed(4)}rad, roll=${(rollRaw / 10000.0).toStringAsFixed(4)}rad, yaw=${(yawRaw / 10000.0).toStringAsFixed(4)}rad');
  }

  /// 处理飞行模式帧 (0x21)
  /// 格式：char[16] flightMode（ArduPilot 常见 4 字符短名 + null）
  void _processFlightModeFrame(List<int> payload) {
    if (payload.isEmpty) return;

    final raw = String.fromCharCodes(
      payload.length > 16 ? payload.sublist(0, 16) : payload,
    );
    final label = resolveCrsfFlightModeLabel(raw);
    if (label.isEmpty) return;

    telemetryData.crsfFlightMode = label;
    telemetryData.currentFlyMode = resolveCrsfFlyMode(raw);
    telemetryData.lastUpdate = DateTime.now();

    debugPrint('✈️ [CRSF FlightMode] raw=${normalizeCrsfFlightModeRaw(raw)} -> $label');
  }

  /// 处理空速帧 (0x0A)：uint16 speed，0.1 km/h（hectometers/h）
  void _processAirspeedFrame(List<int> payload) {
    if (payload.length < 2) return;

    final speedHectoKmh = _readUint16BE(payload, 0);
    if (speedHectoKmh == 0) return;

    // 0.1 km/h -> m/s
    telemetryData.airSpeed = speedHectoKmh / 36.0;
    telemetryData.lastUpdate = DateTime.now();

    debugPrint(
        '💨 [CRSF Airspeed] ${(speedHectoKmh / 10.0).toStringAsFixed(1)} km/h');
  }

  /// ArduPilot Passthrough（0x80 / 0x7F，需 RC_OPTIONS bit 8）
  void _processApCustomTelemFrame(List<int> payload) {
    if (payload.isEmpty) return;

    final subType = payload[0];
    switch (subType) {
      case _crsfApPassthroughSingle:
        if (payload.length < 7) return;
        _applyPassthroughPacket(
          _readUint16LE(payload, 1),
          _readUint32LE(payload, 3),
        );
        break;
      case _crsfApPassthroughMulti:
        if (payload.length < 2) return;
        final count = payload[1];
        var offset = 2;
        for (var i = 0; i < count && offset + 6 <= payload.length; i++) {
          _applyPassthroughPacket(
            _readUint16LE(payload, offset),
            _readUint32LE(payload, offset + 2),
          );
          offset += 6;
        }
        break;
    }
  }

  void _applyPassthroughPacket(int appId, int data) {
    if (appId != _apPassthroughAppStatus) return;

    final armed = (data & (1 << _apArmedBitOffset)) != 0;
    if (armed) {
      telemetryData.baseMode |= 0x80;
    } else {
      telemetryData.baseMode &= ~0x80;
    }
    telemetryData.lastUpdate = DateTime.now();

    debugPrint('🔐 [CRSF AP_STATUS] armed=$armed');
  }

  void _applyAltitudeToTelemetry() {
    final altMm =
        _baroAltitudeMm != 0 ? _baroAltitudeMm : (_gpsAltitudeMm != 0 ? _gpsAltitudeMm : 0);
    if (altMm == 0) return;

    telemetryData.altitude = altMm.toDouble();
    _altitudeBaselineMm ??= altMm;
    telemetryData.relativeAltitude = (altMm - _altitudeBaselineMm!).toDouble();
    telemetryData.lastUpdate = DateTime.now();
  }

  /// 读取int16（big-endian）
  int _readInt16BE(List<int> data, int offset) {
    if (offset + 1 >= data.length) return 0;
    final value = (data[offset] << 8) | data[offset + 1];
    return value & 0x8000 != 0 ? value - 0x10000 : value;
  }

  /// 读取uint16（big-endian）
  int _readUint16BE(List<int> data, int offset) {
    if (offset + 1 >= data.length) return 0;
    return (data[offset] << 8) | data[offset + 1];
  }

  /// 读取int32（big-endian）
  int _readInt32BE(List<int> data, int offset) {
    if (offset + 3 >= data.length) return 0;
    final b0 = data[offset];
    final b1 = data[offset + 1];
    final b2 = data[offset + 2];
    final b3 = data[offset + 3];
    final value = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3;
    return value & 0x80000000 != 0 ? value - 0x100000000 : value;
  }

  /// 读取uint24（big-endian）
  int _readUint24BE(List<int> data, int offset) {
    if (offset + 2 >= data.length) return 0;
    final b0 = data[offset];
    final b1 = data[offset + 1];
    final b2 = data[offset + 2];
    return (b0 << 16) | (b1 << 8) | b2;
  }

  int _readUint16LE(List<int> data, int offset) {
    if (offset + 1 >= data.length) return 0;
    return data[offset] | (data[offset + 1] << 8);
  }

  int _readUint32LE(List<int> data, int offset) {
    if (offset + 3 >= data.length) return 0;
    return data[offset] |
        (data[offset + 1] << 8) |
        (data[offset + 2] << 16) |
        (data[offset + 3] << 24);
  }
}
