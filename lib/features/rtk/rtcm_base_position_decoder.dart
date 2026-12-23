import 'dart:math' as math;
import 'dart:typed_data';

import 'rtk_models.dart';

class RtcmBasePositionDecoder {
  static BasePosition? tryDecode(Uint8List rtcmFrame) {
    if (rtcmFrame.length < 20 || rtcmFrame[0] != 0xD3) return null;
    final bit = _BitReader(rtcmFrame, 3 * 8);
    final msgType = bit.readUnsigned(12);
    if (msgType != 1005 && msgType != 1006) return null;
    bit.readUnsigned(12); // station id
    bit.readUnsigned(6); // ITRF
    bit.readUnsigned(4); // indicators
    final x = bit.readSigned(38) * 0.0001;
    bit.readUnsigned(2); // oscillator + reserved
    final y = bit.readSigned(38) * 0.0001;
    bit.readUnsigned(2); // quarter cycle indicator
    final z = bit.readSigned(38) * 0.0001;
    if (msgType == 1006) {
      bit.readUnsigned(16); // antenna height
    }
    final lla = _ecefToLla(x, y, z);
    return BasePosition(
      lat: lla.$1,
      lon: lla.$2,
      alt: lla.$3,
      name: 'RTCM$msgType',
      updatedAtIso: DateTime.now().toIso8601String(),
    );
  }

  static (double, double, double) _ecefToLla(double x, double y, double z) {
    const a = 6378137.0;
    const e2 = 6.69437999014e-3;
    final lon = math.atan2(y, x);
    final p = math.sqrt(x * x + y * y);
    var lat = math.atan2(z, p * (1.0 - e2));
    for (var i = 0; i < 6; i++) {
      final sinLat = math.sin(lat);
      final n = a / math.sqrt(1.0 - e2 * sinLat * sinLat);
      lat = math.atan2(z + e2 * n * sinLat, p);
    }
    final sinLat = math.sin(lat);
    final n = a / math.sqrt(1.0 - e2 * sinLat * sinLat);
    final alt = p / math.cos(lat) - n;
    return (lat * 180.0 / math.pi, lon * 180.0 / math.pi, alt);
  }
}

class _BitReader {
  _BitReader(this._bytes, this._startBit);

  final Uint8List _bytes;
  int _startBit;

  int readUnsigned(int bits) {
    var out = 0;
    for (var i = 0; i < bits; i++) {
      final bitIndex = _startBit + i;
      final byte = _bytes[bitIndex ~/ 8];
      final shift = 7 - (bitIndex % 8);
      out = (out << 1) | ((byte >> shift) & 0x1);
    }
    _startBit += bits;
    return out;
  }

  int readSigned(int bits) {
    final raw = readUnsigned(bits);
    final sign = 1 << (bits - 1);
    return (raw & sign) == 0 ? raw : raw - (1 << bits);
  }
}
