import 'dart:typed_data';

import 'package:dart_mavlink/crc.dart';
import 'package:dart_mavlink/dialects/ardupilotmega.dart';
import 'package:dart_mavlink/mavlink_dialect.dart';
import 'package:dart_mavlink/mavlink_frame.dart';
import 'package:dart_mavlink/mavlink_version.dart';
import 'mavlink_wire_version.dart';

/// MAVLink / CRSF 并行计分检测结果（由 [ProtocolByteScorer.resolveWinner] 返回）。
enum ScoredLinkProtocol {
  mavlink,
  crsf,
}

/// 参考 AET-GroundStation-openipc [ProtocolDetector]：MAVLink / CRSF 并行按字节推进，
/// 仅当 **整帧 CRC 校验通过** 时加分；先达到阈值者胜（CRSF 与 MAVLink 平局时优先 CRSF，避免 ELRS 误判）。
class ProtocolByteScorer {
  ProtocolByteScorer();

  static const int scoreThreshold = 3;

  final MavlinkDialect _mavlinkDialect = MavlinkDialectArdupilotmega();
  final _mavlink = _MavlinkCrcByteDetector();
  final _crsf = _CrsfCrcByteDetector();

  int mavlinkScore = 0;
  int crsfScore = 0;
  MavlinkWireVersion? _lastMavlinkVersion;

  MavlinkWireVersion? takeLastMavlinkVersion() {
    final value = _lastMavlinkVersion;
    _lastMavlinkVersion = null;
    return value;
  }

  void reset() {
    mavlinkScore = 0;
    crsfScore = 0;
    _mavlink.reset();
    _crsf.reset();
    _lastMavlinkVersion = null;
  }

  /// 喂入一字节；若本字节结束时 MAVLink/CRSF 任一侧刚完成一帧且 CRC 正确，则增加对应 score。
  void feed(int byte) {
    if (_mavlink.feed(byte & 0xFF, _mavlinkDialect)) {
      mavlinkScore++;
      _lastMavlinkVersion = _mavlink.lastVersion == MavlinkVersion.v2
          ? MavlinkWireVersion.v2
          : MavlinkWireVersion.v1;
    }
    if (_crsf.feed(byte & 0xFF)) {
      crsfScore++;
    }
  }

  /// 根据当前分数返回应采用的协议；未达阈值返回 null。
  /// 平局（两者均 ≥ 阈值）：优先 CRSF（与 AET 在 Sport 之后 CRSF 索引低于 MAVLink 的精神一致，且针对 ELRS 客户场景）。
  ScoredLinkProtocol? resolveWinner() {
    final m = mavlinkScore >= scoreThreshold;
    final c = crsfScore >= scoreThreshold;
    if (c && (!m || crsfScore >= mavlinkScore)) {
      return ScoredLinkProtocol.crsf;
    }
    if (m) {
      return ScoredLinkProtocol.mavlink;
    }
    return null;
  }
}

// ---------------------------------------------------------------------------
// MAVLink：与 dart_mavlink [MavlinkParser] 相同状态转移，但 CRC 通过即计分（不要求 dialect.parse 成功）。
// ---------------------------------------------------------------------------

enum _MvState {
  init,
  waitPayloadLength,
  waitIncompat,
  waitCompat,
  waitSeq,
  waitSys,
  waitComp,
  waitMsgLow,
  waitMsgMid,
  waitMsgHigh,
  waitPayload,
  waitCrcLo,
  waitCrcHi,
}

class _MavlinkCrcByteDetector {
  static const int _maxPayload = 255;
  static const int _iflagSigned = 0x01;

  _MvState _state = _MvState.init;
  MavlinkVersion _ver = MavlinkVersion.v1;
  int _len = 0;
  int _incompat = 0;
  int _compat = 0;
  int _seq = 0;
  int _sys = 0;
  int _comp = 0;
  int _msgLo = 0;
  int _msgMid = 0;
  int _msgHi = 0;
  int _messageId = 0;
  final Uint8List _payload = Uint8List(_maxPayload);
  int _payIdx = 0;
  int _crcLo = 0;
  int _crcHi = 0;
  MavlinkVersion? lastVersion;

  void reset() {
    _state = _MvState.init;
    _resetFields();
    lastVersion = null;
  }

  void _resetFields() {
    _ver = MavlinkVersion.v1;
    _len = 0;
    _incompat = 0;
    _compat = 0;
    _seq = 0;
    _sys = 0;
    _comp = 0;
    _msgLo = 0;
    _msgMid = 0;
    _msgHi = 0;
    _messageId = 0;
    _payIdx = 0;
    _crcLo = 0;
    _crcHi = 0;
  }

  /// 返回本字节是否 **刚完成一帧** 且 CRC（含 crc_extra）正确。
  bool feed(int d, MavlinkDialect dialect) {
    var completedOk = false;
    switch (_state) {
      case _MvState.init:
        if (d == MavlinkFrame.mavlinkStxV1) {
          _ver = MavlinkVersion.v1;
          _state = _MvState.waitPayloadLength;
        } else if (d == MavlinkFrame.mavlinkStxV2) {
          _ver = MavlinkVersion.v2;
          _state = _MvState.waitPayloadLength;
        }
        break;
      case _MvState.waitPayloadLength:
        _len = d;
        if (_len > _maxPayload) {
          _state = _MvState.init;
          _resetFields();
          break;
        }
        _state = _ver == MavlinkVersion.v1
            ? _MvState.waitSeq
            : _MvState.waitIncompat;
        break;
      case _MvState.waitIncompat:
        _incompat = d;
        _state = _MvState.waitCompat;
        break;
      case _MvState.waitCompat:
        _compat = d;
        _state = _MvState.waitSeq;
        break;
      case _MvState.waitSeq:
        _seq = d;
        _state = _MvState.waitSys;
        break;
      case _MvState.waitSys:
        _sys = d;
        _state = _MvState.waitComp;
        break;
      case _MvState.waitComp:
        _comp = d;
        _state = _ver == MavlinkVersion.v1
            ? _MvState.waitMsgHigh
            : _MvState.waitMsgLow;
        break;
      case _MvState.waitMsgLow:
        _msgLo = d;
        _state = _MvState.waitMsgMid;
        break;
      case _MvState.waitMsgMid:
        _msgMid = d;
        _state = _MvState.waitMsgHigh;
        break;
      case _MvState.waitMsgHigh:
        if (_ver == MavlinkVersion.v1) {
          _messageId = d;
        } else {
          _msgHi = d;
          _messageId = (_msgHi << 16) ^ (_msgMid << 8) ^ _msgLo;
        }
        if (_len == 0) {
          _state = _MvState.waitCrcLo;
        } else {
          _payIdx = 0;
          _state = _MvState.waitPayload;
        }
        break;
      case _MvState.waitPayload:
        if (_payIdx < _len) {
          _payload[_payIdx++] = d;
        }
        if (_payIdx >= _len) {
          _state = _MvState.waitCrcLo;
        }
        break;
      case _MvState.waitCrcLo:
        _crcLo = d;
        _state = _MvState.waitCrcHi;
        break;
      case _MvState.waitCrcHi:
        _crcHi = d;
        if (_ver == MavlinkVersion.v2 && _incompat == _iflagSigned) {
          _state = _MvState.init;
          _resetFields();
          break;
        }
        completedOk = _crcOk(dialect);
        if (completedOk) lastVersion = _ver;
        _state = _MvState.init;
        _resetFields();
        break;
    }
    return completedOk;
  }

  bool _crcOk(MavlinkDialect dialect) {
    final header = _ver == MavlinkVersion.v1
        ? <int>[_len, _seq, _sys, _comp, _messageId]
        : <int>[
            _len,
            _incompat,
            _compat,
            _seq,
            _sys,
            _comp,
            _msgLo,
            _msgMid,
            _msgHi,
          ];
    final crc = CrcX25();
    for (final b in header) {
      crc.accumulate(b & 0xFF);
    }
    for (var i = 0; i < _len; i++) {
      crc.accumulate(_payload[i] & 0xFF);
    }
    final ext = dialect.crcExtra(_messageId);
    if (ext < 0) {
      return false;
    }
    crc.accumulate(ext & 0xFF);
    final want = ((_crcHi & 0xFF) << 8) ^ (_crcLo & 0xFF);
    return crc.crc == want;
  }
}

// ---------------------------------------------------------------------------
// CRSF：与 [CrsfParser] 一致 — sync ∈ {C8, EE, EA}，len 为 type..crc 总字节数，CRC8 poly 0xD5 覆盖 type..payload末字节。
// ---------------------------------------------------------------------------

class _CrsfCrcByteDetector {
  static const int _frameMax = 64;
  int _state = 0;
  int _frameLen = 0;
  final List<int> _buf = <int>[];
  int _got = 0;

  void reset() {
    _state = 0;
    _frameLen = 0;
    _buf.clear();
    _got = 0;
  }

  bool feed(int byte) {
    switch (_state) {
      case 0:
        if (byte == 0xC8 || byte == 0xEE || byte == 0xEA) {
          _buf
            ..clear()
            ..add(byte);
          _state = 1;
        }
        break;
      case 1:
        if (byte > 0 && byte <= _frameMax) {
          _frameLen = byte;
          _buf.add(byte);
          _got = 0;
          _state = 2;
        } else {
          reset();
          feed(byte);
        }
        break;
      case 2:
        _buf.add(byte);
        _got++;
        if (_got >= _frameLen) {
          final ok = _crcFrameOk();
          reset();
          if (ok) {
            return true;
          }
          feed(byte);
        }
        break;
    }
    return false;
  }

  bool _crcFrameOk() {
    if (_buf.length < 4) return false;
    final crcRx = _buf.last;
    final calc = _crc8(_buf, 2, _buf.length - 3);
    return crcRx == calc;
  }

  int _crc8(List<int> data, int start, int length) {
    var crc = 0;
    for (var i = start; i < start + length; i++) {
      crc ^= data[i] & 0xFF;
      for (var j = 0; j < 8; j++) {
        if ((crc & 0x80) != 0) {
          crc = ((crc << 1) ^ 0xD5) & 0xFF;
        } else {
          crc = (crc << 1) & 0xFF;
        }
      }
    }
    return crc;
  }
}
