import 'dart:io';
import 'dart:typed_data';

import '../../protocol/mp_style/mavlink_crc_extra.dart';
import '../../protocol/mp_style/raw_mav_frame.dart';

/// Mission Planner / QGC `.tlog`：`[8 字节 Unix 微秒时间戳] + [MAVLink 帧]`。
/// 也兼容无时间戳的连续 MAVLink（`.mavlink`）。
class ArdupilotTlogParser {
  ArdupilotTlogParser._();

  static const int _stxV1 = 0xFE;
  static const int _stxV2 = 0xFD;
  static const int _signedFlag = 0x01;
  static const int _sigLen = 13;

  /// 2000-01-01 ～ 2100-01-01 的 Unix 微秒，用于判断 tlog 时间戳字节序。
  static bool isPlausibleUnixUsec(int v) =>
      v >= 946684800000000 && v <= 4102444800000000;

  static bool pathLooksLikeTlog(String path) {
    final p = path.toLowerCase();
    return p.endsWith('.tlog') || p.endsWith('.mavlink');
  }

  static Future<bool> fileLooksLikeTlog(File file) async {
    if (pathLooksLikeTlog(file.path)) return true;
    final lower = file.path.toLowerCase();
    if (lower.endsWith('.bin') || lower.endsWith('.json')) return false;
    final raf = await file.open();
    try {
      final head = await raf.read(16);
      if (head.length >= 2 && head[0] == 0xA3 && head[1] == 0x95) {
        return false;
      }
      if (head.length >= 9 && (head[8] == _stxV1 || head[8] == _stxV2)) {
        return true;
      }
      if (head.isNotEmpty && (head[0] == _stxV1 || head[0] == _stxV2)) {
        return true;
      }
    } finally {
      await raf.close();
    }
    return false;
  }

  /// 流式扫描。 [timeUs] 优先用 tlog 墙钟时间；无时间戳时为 0（调用方改用报文内 time_boot）。
  static Future<ArdupilotTlogScanStats> forEachFrame(
    File file, {
    required void Function(int timeUs, RawMavFrame frame) onFrame,
    int? maxFrames,
  }) async {
    final raf = await file.open();
    final stats = ArdupilotTlogScanStats();
    try {
      const chunk = 256 * 1024;
      final buf = BytesBuilder(copy: false);
      var endian = Endian.big;
      var endianLocked = false;
      var rawMavlink = false;

      Future<bool> fill() async {
        final n = await raf.read(chunk);
        if (n.isEmpty) return false;
        buf.add(n);
        return true;
      }

      if (!await fill()) return stats;

      while (true) {
        var data = buf.toBytes();
        var i = 0;
        var progressed = false;

        while (i < data.length) {
          if (!rawMavlink && i + 9 <= data.length) {
            final ts = _readU64(data, i, endian);
            final stx = data[i + 8];
            if ((stx == _stxV1 || stx == _stxV2) &&
                (endianLocked || isPlausibleUnixUsec(ts))) {
              final fl = _frameLenAt(data, i + 8);
              if (fl == null) break;
              if (i + 8 + fl > data.length) break;
              final frame = _parseFrame(data, i + 8, fl);
              if (frame != null) {
                if (!endianLocked) endianLocked = true;
                stats.validFrames++;
                if (stats.firstTimeUs == 0) stats.firstTimeUs = ts;
                stats.lastTimeUs = ts;
                onFrame(ts, frame);
                stats.emitted++;
                i += 8 + fl;
                progressed = true;
                if (maxFrames != null && stats.emitted >= maxFrames) {
                  return stats;
                }
                continue;
              }
              if (!endianLocked && endian == Endian.big) {
                final tsLe = _readU64(data, i, Endian.little);
                if (isPlausibleUnixUsec(tsLe)) {
                  endian = Endian.little;
                  continue;
                }
              }
            }
          }

          if (i < data.length && (data[i] == _stxV1 || data[i] == _stxV2)) {
            final fl = _frameLenAt(data, i);
            if (fl == null) break;
            if (i + fl > data.length) break;
            final frame = _parseFrame(data, i, fl);
            if (frame != null) {
              rawMavlink = true;
              stats.validFrames++;
              onFrame(0, frame);
              stats.emitted++;
              i += fl;
              progressed = true;
              if (maxFrames != null && stats.emitted >= maxFrames) {
                return stats;
              }
              continue;
            }
          }

          i++;
          stats.bytesSkipped++;
        }

        if (i > 0) {
          if (i < data.length) {
            final rest = Uint8List.sublistView(data, i);
            buf.clear();
            buf.add(rest);
          } else {
            buf.clear();
          }
        }

        if (!await fill()) {
          if (!progressed) break;
        }
      }
    } finally {
      await raf.close();
    }
    return stats;
  }

  static int _readU64(Uint8List data, int offset, Endian endian) {
    final bd = ByteData.sublistView(data, offset, offset + 8);
    return bd.getUint64(0, endian);
  }

  static int? _frameLenAt(Uint8List data, int offset) {
    if (offset + 3 > data.length) return null;
    final stx = data[offset];
    final payloadLen = data[offset + 1];
    if (stx == _stxV1) {
      return 8 + payloadLen;
    }
    if (stx == _stxV2) {
      final signed = (data[offset + 2] & _signedFlag) != 0;
      return 12 + payloadLen + (signed ? _sigLen : 0);
    }
    return null;
  }

  static RawMavFrame? _parseFrame(Uint8List data, int offset, int frameLen) {
    if (offset + frameLen > data.length) return null;
    final stx = data[offset];
    final isV2 = stx == _stxV2;
    if (!isV2 && stx != _stxV1) return null;
    final payloadLen = data[offset + 1];
    final payloadStart = isV2 ? 10 : 6;
    final payloadEnd = payloadStart + payloadLen;
    if (payloadEnd + 2 > frameLen) return null;

    final messageId = isV2
        ? (data[offset + 7] |
            (data[offset + 8] << 8) |
            (data[offset + 9] << 16))
        : data[offset + 5];
    final crcLo = data[offset + payloadEnd];
    final crcHi = data[offset + payloadEnd + 1];
    final crcRead = (crcHi << 8) | crcLo;
    var crc = MavlinkCrcX25.calculate(
      data.sublist(offset + 1, offset + payloadEnd),
    );
    crc = MavlinkCrcX25.accumulate(crc, MavlinkCrcExtra.extraFor(messageId));
    if ((crc & 0xFFFF) != (crcRead & 0xFFFF)) return null;

    return RawMavFrame(
      isMavlink2: isV2,
      sequence: isV2 ? data[offset + 4] : data[offset + 2],
      systemId: isV2 ? data[offset + 5] : data[offset + 3],
      componentId: isV2 ? data[offset + 6] : data[offset + 4],
      messageId: messageId,
      payload: data.sublist(offset + payloadStart, offset + payloadEnd),
      frameBytes: data.sublist(offset, offset + frameLen),
      crc: crcRead,
    );
  }

  /// 扫一遍只取首尾时间和帧数，供导入列表展示。
  static Future<ArdupilotTlogScanStats> scanStats(File file) {
    return forEachFrame(file, onFrame: (_, __) {});
  }
}

class ArdupilotTlogScanStats {
  int validFrames = 0;
  int emitted = 0;
  int bytesSkipped = 0;
  int firstTimeUs = 0;
  int lastTimeUs = 0;
}
