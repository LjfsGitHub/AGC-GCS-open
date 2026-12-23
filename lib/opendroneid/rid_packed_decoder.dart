import 'dart:typed_data';



import '../models/rid_detected_aircraft.dart';



/// ASTM / opendroneid-core-c 对齐常量（参见 opendroneid.h / opendroneid.c）。

const int _odidMessageSize = 25;

const int _odidIdSize = 20;

const int _latLonMult = 10000000;

const double _altDiv = 0.5;

const int _altAdder = 1000;

const int _invTimestamp = 0xFFFF;

const double _speedDiv0 = 0.25;

const double _speedDiv1 = 0.75;

const double _vSpeedDiv = 0.5;

const int _maxLikelyProtocolVersion = 2;

const int _minLikelyIdLen = 3;



int _messageType(int byte0) => (byte0 >> 4) & 0x0f;

int _messageVersion(int byte0) => byte0 & 0x0f;



double _decodeLatLon(int raw) => raw / _latLonMult;



double _decodeAlt(int raw) => raw * _altDiv - _altAdder;



double _decodeDirection(int enc, int ew) =>

    ew != 0 ? enc + 180.0 : enc.toDouble();



double _decodeSpeedH(int enc, int mult) {

  if (mult != 0) {

    return enc * _speedDiv1 + (0xFF * _speedDiv0);

  }

  return enc * _speedDiv0;

}



double _decodeSpeedV(int enc) => enc * _vSpeedDiv;



double _decodeTimestamp(int enc) {

  if (enc == _invTimestamp) return _invTimestamp.toDouble();

  return enc / 10.0;

}



String _asciiString(Uint8List bytes, int maxLen) {

  final end = bytes.length > maxLen ? maxLen : bytes.length;

  final sb = StringBuffer();

  for (var i = 0; i < end; i++) {

    final c = bytes[i];

    if (c == 0) break;

    if (c >= 32 && c < 127) {

      sb.writeCharCode(c);

    }

  }

  return sb.toString();

}



String _basicIdDisplayString(Uint8List rawIdBytes, int idType) {

  if (idType == RidOdidIdType.utmAssignedUuid ||

      idType == RidOdidIdType.specificSessionId) {

    final sb = StringBuffer('0x');

    for (var i = 0; i < rawIdBytes.length && i < _odidIdSize; i++) {

      final b = rawIdBytes[i];

      if (b == 0) break;

      sb.write(b.toRadixString(16).padLeft(2, '0').toUpperCase());

    }

    return sb.toString();

  }

  return _asciiString(rawIdBytes, _odidIdSize);

}



bool _isWgs84(double la, double lo) =>

    la >= -90.0 && la <= 90.0 && lo >= -180.0 && lo <= 180.0;



bool _isLikelyAsciiId(String id) {

  if (id.length < _minLikelyIdLen) return false;

  var alphaNum = 0;

  for (final rune in id.runes) {

    final c = rune;

    final isAlphaNum =

        (c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122);

    if (isAlphaNum) alphaNum++;

  }

  return alphaNum * 2 >= id.length;

}



bool _isLikelySingleMessage(Uint8List m) {

  if (m.length < _odidMessageSize) return false;

  final version = _messageVersion(m[0]);

  if (version > _maxLikelyProtocolVersion) return false;

  final mt = _messageType(m[0]);

  switch (mt) {

    case 0: // Basic ID

      final uaType = m[1] & 0x0f;

      final idType = (m[1] >> 4) & 0x0f;

      if (uaType == 0 && idType == 0) return false;

      if (idType > 5) return false;

      if (idType == RidOdidIdType.utmAssignedUuid ||

          idType == RidOdidIdType.specificSessionId) {

        return m.sublist(2, 2 + _odidIdSize).any((b) => b != 0);

      }

      final id = _asciiString(m.sublist(2, 2 + _odidIdSize), _odidIdSize);

      return _isLikelyAsciiId(id);

    case 1: // Location

      final lat = m.buffer.asByteData().getInt32(5, Endian.little);

      final lon = m.buffer.asByteData().getInt32(9, Endian.little);

      final la = _decodeLatLon(lat);

      final lo = _decodeLatLon(lon);

      return _isWgs84(la, lo);

    case 4: // System

      final opLat = m.buffer.asByteData().getInt32(2, Endian.little);

      final opLon = m.buffer.asByteData().getInt32(6, Endian.little);

      final la = _decodeLatLon(opLat);

      final lo = _decodeLatLon(opLon);

      if (la == 0.0 && lo == 0.0) return true;

      return _isWgs84(la, lo);

    case 5: // Operator ID

      final op = _asciiString(m.sublist(2, 2 + _odidIdSize), _odidIdSize);

      return _isLikelyAsciiId(op);

    default:

      return false;

  }

}



/// 从 25 字节 ODID 单条消息解析并合并到 [acc]。

void _applySingleMessage(Uint8List m, _Accum acc) {

  if (m.length < _odidMessageSize) return;

  final mt = _messageType(m[0]);

  switch (mt) {

    case 0: // Basic ID

      final uaType = m[1] & 0x0f;

      final idType = (m[1] >> 4) & 0x0f;

      if (idType == RidOdidIdType.none && uaType == 0) return;

      acc.uaType ??= uaType;

      final rawId = m.sublist(2, 2 + _odidIdSize);

      final id = _basicIdDisplayString(rawId, idType);

      if (id.isEmpty) return;

      final slot = RidBasicIdSlot(idType: idType, uasId: id);

      final merged =

          RidDetectedAircraft.mergeBasicIdSlotPair(acc.basicId1, acc.basicId2, slot);

      acc.basicId1 = merged.$1;

      acc.basicId2 = merged.$2;

      break;

    case 1: // Location

      final b1 = m[1];

      final speedMult = b1 & 1;

      final ewDir = (b1 >> 1) & 1;

      final status = (b1 >> 4) & 0x0f;

      acc.status ??= status;

      final dirEnc = m[2];

      final spdHEnc = m[3];

      final spdVEnc = m[4];

      final lat = m.buffer.asByteData().getInt32(5, Endian.little);

      final lon = m.buffer.asByteData().getInt32(9, Endian.little);

      final altBaro = m.buffer.asByteData().getUint16(13, Endian.little);

      final altGeo = m.buffer.asByteData().getUint16(15, Endian.little);

      final height = m.buffer.asByteData().getUint16(17, Endian.little);

      final ts = m.buffer.asByteData().getUint16(19, Endian.little);

      acc.latitude ??= _decodeLatLon(lat);

      acc.longitude ??= _decodeLatLon(lon);

      acc.directionDeg ??= _decodeDirection(dirEnc, ewDir);

      acc.altitudeGeoM ??= _decodeAlt(altGeo);

      acc.heightM ??= _decodeAlt(height);

      acc.status ??= status;

      acc.timestampEnc ??= ts;

      _decodeSpeedH(spdHEnc, speedMult);

      _decodeSpeedV(spdVEnc);

      _decodeAlt(altBaro);

      _decodeTimestamp(ts);

      break;

    case 4: // System

      final opLocType = m[1] & 0x03;

      final opLat = m.buffer.asByteData().getInt32(2, Endian.little);

      final opLon = m.buffer.asByteData().getInt32(6, Endian.little);

      final opAlt = m.buffer.asByteData().getUint16(18, Endian.little);

      acc.operatorLocationType ??= opLocType;

      acc.operatorLatitude ??= _decodeLatLon(opLat);

      acc.operatorLongitude ??= _decodeLatLon(opLon);

      acc.operatorAltitudeGeoM ??= _decodeAlt(opAlt);

      break;

    case 5: // Operator ID

      final op = _asciiString(m.sublist(2, 2 + _odidIdSize), _odidIdSize);

      if (op.isNotEmpty) acc.operatorId = op;

      break;

    case 0xf: // Message pack — 由调用方切片处理

      break;

    default:

      break;

  }

}



class _Accum {

  RidBasicIdSlot? basicId1;

  RidBasicIdSlot? basicId2;

  int? uaType;

  double? latitude;

  double? longitude;

  int? status;

  double? directionDeg;

  double? altitudeGeoM;

  double? heightM;

  double? operatorLatitude;

  double? operatorLongitude;

  int? operatorLocationType;

  double? operatorAltitudeGeoM;

  int? timestampEnc;

  String? operatorId;



  bool get _hasPayload =>

      basicId1 != null ||

      basicId2 != null ||

      latitude != null ||

      operatorLatitude != null ||

      operatorId != null;



  RidDetectedAircraft? toAircraft({

    required RidObservationSource source,

    required DateTime lastSeen,

    required String? deviceKey,

    required int? rssi,

    required String? bssid,

  }) {

    if (!_hasPayload) return null;

    return RidDetectedAircraft(

      source: source,

      lastSeen: lastSeen,

      deviceKey: deviceKey,

      basicId1: basicId1,

      basicId2: basicId2,

      uaType: uaType,

      latitude: latitude,

      longitude: longitude,

      status: status,

      directionDeg: directionDeg,

      altitudeGeoM: altitudeGeoM,

      heightM: heightM,

      operatorLatitude: operatorLatitude,

      operatorLongitude: operatorLongitude,

      operatorLocationType: operatorLocationType,

      operatorAltitudeGeoM: operatorAltitudeGeoM,

      operatorIdText: operatorId,

      rssi: rssi,

      bssid: bssid,

    );

  }

}



int _decodeMessagePackAt(Uint8List buf, int offset, _Accum acc) {

  final remain = buf.length - offset;

  if (remain < 3 + _odidMessageSize) return 0;

  if (_messageType(buf[offset]) != 0x0f) return 0;

  final singleSize = buf[offset + 1];

  final n = buf[offset + 2];

  if (singleSize != _odidMessageSize || n <= 0 || n > 9) return 0;

  final need = 3 + n * _odidMessageSize;

  if (remain < need) return 0;

  for (var i = 0; i < n; i++) {

    final off = offset + 3 + i * _odidMessageSize;

    final msg = buf.sublist(off, off + _odidMessageSize);

    _applySingleMessage(msg, acc);

  }

  return need;

}



/// 结构化解码：Message Pack 优先；BT4 Legacy 单帧直解；不做全 buffer 滑动误对齐。

bool _decodePayload(Uint8List payload, _Accum acc) {

  if (payload.isEmpty) return false;



  if (payload.length >= 3 + _odidMessageSize &&

      _messageType(payload[0]) == 0x0f) {

    if (_decodeMessagePackAt(payload, 0, acc) > 0) return true;

  }



  if (payload.length == _odidMessageSize) {

    if (_isLikelySingleMessage(payload)) {

      _applySingleMessage(payload, acc);

      return acc._hasPayload;

    }

    return false;

  }



  for (var i = 0; i <= payload.length - 3 - _odidMessageSize; i++) {

    if (_messageType(payload[i]) == 0x0f) {

      if (_decodeMessagePackAt(payload, i, acc) > 0) return true;

    }

  }

  return acc._hasPayload;

}



/// OpenDroneID 广播解码（Dart 实现，对齐 opendroneid-core-c 25 字节报文布局）。

class RidPackedDecoder {

  RidPackedDecoder._();

  static final RidPackedDecoder instance = RidPackedDecoder._();



  /// ASTM 公司 ID 0x085D（小端序）在 Manufacturer Data 开头（少数实现仍用）。

  static const int astmBluetoothCompanyId = 0x085d;



  /// 个别平台对 Company ID 的 Map key 使用大端 16 位（0x5D08），与 [astmBluetoothCompanyId] 等价于同一广播。

  static const int astmBluetoothCompanyIdSwappedKey = 0x5d08;



  RidDetectedAircraft? _decodeRaw(

    Uint8List payload, {

    required RidObservationSource source,

    required String deviceKey,

    required int? rssi,

    required String? bssid,

    required DateTime receivedAt,

  }) {

    if (payload.isEmpty) return null;

    final acc = _Accum();

    _decodePayload(payload, acc);

    return acc.toAircraft(

      source: source,

      lastSeen: receivedAt,

      deviceKey: deviceKey,

      rssi: rssi,

      bssid: bssid,

    );

  }



  /// 从 BLE **Service Data**（AD 0x16）解码：16-bit UUID **0xFFFA**（ASTM）+ Apply码 **0x0D**（F3411 / OpenDroneID）。

  RidDetectedAircraft? decodeBleAstmServiceData(

    Uint8List raw, {

    required String mac,

    required int rssi,

    required DateTime receivedAt,

  }) {

    if (raw.isEmpty) return null;

    var payload = raw;

    if (raw[0] == 0x0d) {

      payload = raw.sublist(1);

    }

    return _decodeRaw(

      payload,

      source: RidObservationSource.ble,

      deviceKey: mac.toUpperCase(),

      rssi: rssi,

      bssid: null,

      receivedAt: receivedAt,

    );

  }



  /// 从 BLE Manufacturer Data 解码（可含 0x5D 0x08 前缀）。

  RidDetectedAircraft? decodeBleManufacturerData(

    Uint8List raw, {

    required String mac,

    required int rssi,

    required DateTime receivedAt,

  }) {

    var payload = raw;

    if (raw.length >= 2) {

      final cid = raw[0] | (raw[1] << 8);

      if (cid == astmBluetoothCompanyId) {

        payload = raw.sublist(2);

      }

    }

    return _decodeRaw(

      payload,

      source: RidObservationSource.ble,

      deviceKey: mac.toUpperCase(),

      rssi: rssi,

      bssid: null,

      receivedAt: receivedAt,

    );

  }



  /// 从 Wi‑Fi Vendor IE 负载解码（已去掉 Element ID/Length，或含 Wi‑Fi Alliance OUI）。

  RidDetectedAircraft? decodeWifiVendorPayload(

    Uint8List raw, {

    required String bssid,

    required int rssi,

    required DateTime receivedAt,

    RidObservationSource source = RidObservationSource.wifiBeacon,

  }) {

    var p = raw;

    if (raw.length >= 3 && raw[0] == 0x50 && raw[1] == 0x6f && raw[2] == 0x9a) {

      p = raw.sublist(3);

      if (p.isNotEmpty && p[0] == 0x13) {

        p = p.sublist(1);

      }

    }

    return _decodeRaw(

      p,

      source: source,

      deviceKey: bssid.toUpperCase(),

      rssi: rssi,

      bssid: bssid,

      receivedAt: receivedAt,

    );

  }

}


