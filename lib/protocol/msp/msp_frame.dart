import 'dart:typed_data';

import 'msp_crc.dart';

enum MspProtocolVersion { v1, v2 }

enum MspDirection {
  /// 发送到飞控（'$M<' / '$X<'）
  toFc,

  /// 飞控返回（'$M>' / '$X>'）
  fromFc,

  /// 不支持（'$M!' / '$X!'）
  unsupported,
}

class MspFrame {
  final MspProtocolVersion version;
  final MspDirection direction;
  final int code;
  final int flagV2; // MSPv2 only, otherwise 0
  final Uint8List payload;

  const MspFrame({
    required this.version,
    required this.direction,
    required this.code,
    required this.payload,
    this.flagV2 = 0,
  });

  bool get isUnsupported => direction == MspDirection.unsupported;

  /// 将请求编码为 MSP 帧字节（默认 MSPv2）。
  static Uint8List encodeRequest({
    required int code,
    Uint8List? payload,
    MspProtocolVersion version = MspProtocolVersion.v2,
    int flagV2 = 0,
  }) {
    final p = payload ?? Uint8List(0);
    if (version == MspProtocolVersion.v1) {
      final len = p.length & 0xFF;
      final c = code & 0xFF;
      final out = BytesBuilder(copy: false);
      out.addByte(r'$'.codeUnitAt(0));
      out.addByte(r'M'.codeUnitAt(0));
      out.addByte(r'<'.codeUnitAt(0));
      out.addByte(len);
      out.addByte(c);
      out.add(p);
      final checksum = mspV1XorChecksum([len, c, ...p]);
      out.addByte(checksum);
      return out.takeBytes();
    }

    // MSPv2
    final len = p.length & 0xFFFF;
    final c = code & 0xFFFF;
    final flag = flagV2 & 0xFF;
    final out = BytesBuilder(copy: false);
    out.addByte(r'$'.codeUnitAt(0));
    out.addByte(r'X'.codeUnitAt(0));
    out.addByte(r'<'.codeUnitAt(0));
    out.addByte(flag);
    out.addByte(c & 0xFF);
    out.addByte((c >> 8) & 0xFF);
    out.addByte(len & 0xFF);
    out.addByte((len >> 8) & 0xFF);
    out.add(p);
    final crc = crc8DvbS2Of([
      flag,
      c & 0xFF,
      (c >> 8) & 0xFF,
      len & 0xFF,
      (len >> 8) & 0xFF,
      ...p,
    ]);
    out.addByte(crc);
    return out.takeBytes();
  }
}

/// MSP 帧增量解析器（支持拆包/粘包）。
///
/// 参考 INAV Configurator 的 `js/msp.js` 状态机，但用 Dart 重写。
class MspFrameParser {
  static const int _bDollar = 0x24; // '$'
  static const int _bM = 0x4D; // 'M'
  static const int _bX = 0x58; // 'X'
  static const int _bTo = 0x3C; // '<'
  static const int _bFrom = 0x3E; // '>'
  static const int _bUnsupported = 0x21; // '!'

  int _state = 0;
  MspProtocolVersion? _version;
  MspDirection? _direction;

  // v2 fields
  int _flag = 0;
  int _code = 0;
  int _len = 0;
  int _crc = 0;

  // v1 checksum
  int _xor = 0;

  final BytesBuilder _payload = BytesBuilder(copy: false);
  int _payloadRemaining = 0;

  /// CRC 校验失败的帧数，对应官方 `js/msp.js:366` 的 `packet_error`，
  /// 底部状态栏「数据错误」直接读这个值。
  int packetErrorCount = 0;

  /// 喂入一段数据并返回解析出的帧列表。
  List<MspFrame> feed(Uint8List data) {
    final frames = <MspFrame>[];
    for (final raw in data) {
      final b = raw & 0xFF;
      final frame = _processByte(b);
      if (frame != null) {
        frames.add(frame);
      }
    }
    return frames;
  }

  void reset() {
    _state = 0;
    _version = null;
    _direction = null;
    _flag = 0;
    _code = 0;
    _len = 0;
    _crc = 0;
    _xor = 0;
    _payload.clear();
    _payloadRemaining = 0;
  }

  MspFrame? _processByte(int b) {
    switch (_state) {
      case 0: // IDLE
        if (b == _bDollar) {
          _state = 1;
        }
        return null;

      case 1: // PROTO IDENTIFIER
        if (b == _bM) {
          _version = MspProtocolVersion.v1;
          _state = 2;
        } else if (b == _bX) {
          _version = MspProtocolVersion.v2;
          _state = 2;
        } else {
          reset();
        }
        return null;

      case 2: // DIRECTION
        if (b == _bTo) {
          _direction = MspDirection.toFc;
        } else if (b == _bFrom) {
          _direction = MspDirection.fromFc;
        } else if (b == _bUnsupported) {
          _direction = MspDirection.unsupported;
        } else {
          reset();
          return null;
        }

        if (_version == MspProtocolVersion.v1) {
          _xor = 0;
          _payload.clear();
          _state = 3; // LEN_V1
        } else {
          _crc = 0;
          _flag = 0;
          _code = 0;
          _len = 0;
          _payload.clear();
          _state = 10; // FLAG_V2
        }
        return null;

      // MSPv1
      case 3: // LEN_V1
        _len = b & 0xFF;
        _xor = mspV1XorChecksum([_len]); // start checksum
        _payloadRemaining = _len;
        _state = 4; // CODE_V1
        return null;

      case 4: // CODE_V1
        _code = b & 0xFF;
        _xor = mspV1XorChecksum([_xor, _code]);
        if (_payloadRemaining == 0) {
          _state = 6; // CHECKSUM_V1
        } else {
          _state = 5; // PAYLOAD_V1
        }
        return null;

      case 5: // PAYLOAD_V1
        _payload.addByte(b);
        _xor = mspV1XorChecksum([_xor, b]);
        _payloadRemaining--;
        if (_payloadRemaining <= 0) {
          _state = 6;
        }
        return null;

      case 6: // CHECKSUM_V1
        final expected = _xor & 0xFF;
        final got = b & 0xFF;
        final payloadBytes = _payload.takeBytes();
        if (expected != got) packetErrorCount++;
        final frame = (expected == got)
            ? MspFrame(
                version: MspProtocolVersion.v1,
                direction: _direction!,
                code: _code,
                payload: Uint8List.fromList(payloadBytes),
              )
            : null;
        reset();
        return frame;

      // MSPv2
      case 10: // FLAG_V2
        _flag = b & 0xFF;
        _crc = crc8DvbS2(_crc, _flag);
        _state = 11; // CODE_LOW
        return null;

      case 11: // CODE_LOW
        _code = b & 0xFF;
        _crc = crc8DvbS2(_crc, b);
        _state = 12; // CODE_HIGH
        return null;

      case 12: // CODE_HIGH
        _code |= (b & 0xFF) << 8;
        _crc = crc8DvbS2(_crc, b);
        _state = 13; // LEN_LOW
        return null;

      case 13: // LEN_LOW
        _len = b & 0xFF;
        _crc = crc8DvbS2(_crc, b);
        _state = 14; // LEN_HIGH
        return null;

      case 14: // LEN_HIGH
        _len |= (b & 0xFF) << 8;
        _crc = crc8DvbS2(_crc, b);
        _payloadRemaining = _len;
        if (_payloadRemaining == 0) {
          _state = 16; // CHECKSUM_V2
        } else {
          _state = 15; // PAYLOAD_V2
        }
        return null;

      case 15: // PAYLOAD_V2
        _payload.addByte(b);
        _crc = crc8DvbS2(_crc, b);
        _payloadRemaining--;
        if (_payloadRemaining <= 0) {
          _state = 16;
        }
        return null;

      case 16: // CHECKSUM_V2
        final expected = _crc & 0xFF;
        final got = b & 0xFF;
        final payloadBytes = _payload.takeBytes();
        if (expected != got) packetErrorCount++;
        final frame = (expected == got)
            ? MspFrame(
                version: MspProtocolVersion.v2,
                direction: _direction!,
                code: _code,
                flagV2: _flag,
                payload: Uint8List.fromList(payloadBytes),
              )
            : null;
        reset();
        return frame;

      default:
        reset();
        return null;
    }
  }
}
