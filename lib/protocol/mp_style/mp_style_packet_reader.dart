import 'package:flutter/foundation.dart';

import 'mavlink_crc_extra.dart';
import 'mavlink_signature_verifier.dart';
import 'raw_mav_frame.dart';

class MpStylePacketReader {
  MpStylePacketReader({
    MavlinkSignatureVerifier? signatureVerifier,
  }) : _signatureVerifier =
            signatureVerifier ?? const MavlinkSignatureVerifier();

  static const int _stxV1 = 0xFE;
  static const int _stxV2 = 0xFD;
  static const int _iflagSigned = 0x01;
  static const int _signatureLength = 13;
  static const Duration _crcSummaryInterval = Duration(seconds: 5);

  final MavlinkSignatureVerifier _signatureVerifier;
  final MpStyleReaderStats stats = MpStyleReaderStats();
  final List<int> _buffer = <int>[];
  DateTime? _crcSummaryStartAt;
  int _crcSummaryValidFrames = 0;
  int _crcSummaryInvalidFrames = 0;
  int _crcSummaryCrcFailures = 0;
  int _crcSummaryMissingExtraFrames = 0;
  int _crcSummaryResyncCount = 0;
  int _crcSummaryMaxRewind = 0;
  final Map<int, int> _missingExtraMsgCounts = <int, int>{};

  List<RawMavFrame> feed(List<int> bytes) {
    if (bytes.isEmpty) return const <RawMavFrame>[];
    _buffer.addAll(bytes.map((e) => e & 0xFF));
    final out = <RawMavFrame>[];

    while (true) {
      final stxIndex = _findStxIndex();
      if (stxIndex < 0) {
        stats.bytesDropped += _buffer.length;
        _buffer.clear();
        break;
      }
      if (stxIndex > 0) {
        stats.bytesDropped += stxIndex;
        _buffer.removeRange(0, stxIndex);
      }

      if (_buffer.length < 3) break;
      final stx = _buffer[0];
      final isV2 = stx == _stxV2;
      if (!isV2 && stx != _stxV1) {
        _buffer.removeAt(0);
        stats.bytesDropped++;
        continue;
      }

      // 基础头部完整性检查：避免在明显非法头上继续按帧长/CRC推进，减少伪帧放大。
      final headerMin = isV2 ? 10 : 6;
      if (_buffer.length < headerMin) break;

      if (isV2) {
        final incompatFlags = _buffer[2];
        // MAVLink2 当前仅支持 signed 标志，其余不兼容位直接丢弃本字节重找帧头。
        if ((incompatFlags & ~_iflagSigned) != 0) {
          _buffer.removeAt(0);
          stats.bytesDropped++;
          continue;
        }
      }

      final payloadLen = _buffer[1];
      final signed =
          isV2 && (_buffer.length > 2) && ((_buffer[2] & _iflagSigned) != 0);
      final baseLen = isV2 ? 12 : 8;
      final frameLen = baseLen + payloadLen + (signed ? _signatureLength : 0);

      if (_buffer.length < frameLen) break;

      // 来源 system/component 为 0 几乎总是伪帧，提前过滤可显著降低错位链式影响。
      final sourceSystemId = isV2 ? _buffer[5] : _buffer[3];
      final sourceComponentId = isV2 ? _buffer[6] : _buffer[4];
      if (sourceSystemId == 0 || sourceComponentId == 0) {
        _buffer.removeAt(0);
        stats.bytesDropped++;
        continue;
      }

      stats.totalFrames++;
      final frameBytes = List<int>.from(_buffer.take(frameLen));

      final payloadStart = isV2 ? 10 : 6;
      final payloadEnd = payloadStart + payloadLen;
      final payload = frameBytes.sublist(payloadStart, payloadEnd);
      final crcLo = frameBytes[payloadEnd];
      final crcHi = frameBytes[payloadEnd + 1];
      final crcRead = (crcHi << 8) | crcLo;

      final messageId = isV2
          ? (frameBytes[7] | (frameBytes[8] << 8) | (frameBytes[9] << 16))
          : frameBytes[5];
      final sequence = isV2 ? frameBytes[4] : frameBytes[2];
      final systemId = isV2 ? frameBytes[5] : frameBytes[3];
      final componentId = isV2 ? frameBytes[6] : frameBytes[4];

      final crcInputEnd = payloadEnd;
      final crcInput = frameBytes.sublist(1, crcInputEnd);
      final hasCrcExtra = MavlinkCrcExtra.hasExtraFor(messageId);
      var crc = MavlinkCrcX25.calculate(crcInput);
      crc = MavlinkCrcX25.accumulate(crc, MavlinkCrcExtra.extraFor(messageId));
      final crcOk = (crc & 0xFFFF) == (crcRead & 0xFFFF);

      if (!crcOk) {
        stats.invalidFrames++;
        stats.crcFailures++;
        _crcSummaryInvalidFrames++;
        _crcSummaryCrcFailures++;
        if (!hasCrcExtra) {
          // 本端 CRC Extra 表缺失该消息时，按帧长整帧跳过，避免误重同步吞掉后续合法帧。
          _crcSummaryMissingExtraFrames++;
          _missingExtraMsgCounts[messageId] =
              (_missingExtraMsgCounts[messageId] ?? 0) + 1;
          _buffer.removeRange(0, frameLen);
          stats.bytesDropped += frameLen;
        } else {
          _resyncOnError(frameBytes);
        }
        _logCrcSummaryIfNeeded();
        continue;
      }

      final signatureBytes = signed
          ? frameBytes.sublist(
              payloadEnd + 2, payloadEnd + 2 + _signatureLength)
          : null;
      final signOk = _signatureVerifier.verify(
        frameSigned: signed,
        signatureBytes: signatureBytes,
        frameWithoutSignature: frameBytes.sublist(0, payloadEnd + 2),
      );
      if (!signOk) {
        stats.invalidFrames++;
        stats.signatureFailures++;
        _crcSummaryInvalidFrames++;
        _buffer.removeRange(0, frameLen);
        _logCrcSummaryIfNeeded();
        continue;
      }

      stats.validFrames++;
      _crcSummaryValidFrames++;
      out.add(
        RawMavFrame(
          isMavlink2: isV2,
          sequence: sequence,
          systemId: systemId,
          componentId: componentId,
          messageId: messageId,
          payload: payload,
          frameBytes: frameBytes,
          crc: crcRead,
          signatureBytes: signatureBytes,
        ),
      );
      _buffer.removeRange(0, frameLen);
      _logCrcSummaryIfNeeded();
    }

    return out;
  }

  void clear() {
    _buffer.clear();
  }

  int _findStxIndex() {
    for (var i = 0; i < _buffer.length; i++) {
      final b = _buffer[i];
      if (b == _stxV1 || b == _stxV2) return i;
    }
    return -1;
  }

  void _resyncOnError(List<int> frameBytes) {
    stats.resyncCount++;
    _crcSummaryResyncCount++;
    // 保守重同步：固定单字节滑动，避免 payload 内伪 STX 触发大步跳转导致的持续错位。
    const int rewind = 1;
    if (_buffer.isNotEmpty) {
      final drop = rewind.clamp(1, _buffer.length).toInt();
      _buffer.removeRange(0, drop);
      stats.bytesDropped += drop;
      if (_crcSummaryMaxRewind < drop) {
        _crcSummaryMaxRewind = drop;
      }
    }
  }

  void _logCrcSummaryIfNeeded() {
    if (!kDebugMode) return;
    final now = DateTime.now();
    _crcSummaryStartAt ??= now;
    final elapsed = now.difference(_crcSummaryStartAt!);
    if (elapsed < _crcSummaryInterval) return;

    final total = _crcSummaryValidFrames + _crcSummaryInvalidFrames;
    final crcRate = total > 0 ? (_crcSummaryCrcFailures * 100.0 / total) : 0.0;
    final validRate =
        total > 0 ? (_crcSummaryValidFrames * 100.0 / total) : 0.0;
    String missingTop = '';
    if (_missingExtraMsgCounts.isNotEmpty) {
      final top = _missingExtraMsgCounts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final sample = top.take(3).map((e) => '${e.key}:${e.value}').join(',');
      missingTop = ' missingTop=[$sample]';
    }
    debugPrint(
      '📉 [MPReader] ${elapsed.inSeconds}s窗口: total=$total '
      'valid=$_crcSummaryValidFrames(${validRate.toStringAsFixed(1)}%) '
      'invalid=$_crcSummaryInvalidFrames crcFail=$_crcSummaryCrcFailures(${crcRate.toStringAsFixed(1)}%) '
      'missingExtra=$_crcSummaryMissingExtraFrames '
      'resync=$_crcSummaryResyncCount maxRewind=$_crcSummaryMaxRewind$missingTop',
    );

    _crcSummaryStartAt = now;
    _crcSummaryValidFrames = 0;
    _crcSummaryInvalidFrames = 0;
    _crcSummaryCrcFailures = 0;
    _crcSummaryMissingExtraFrames = 0;
    _crcSummaryResyncCount = 0;
    _crcSummaryMaxRewind = 0;
    _missingExtraMsgCounts.clear();
  }
}
