import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/mavlink_ftp_service.dart';

/// 用真实 ArduPilot 语义模拟飞控，复现并回归 MAVSDK PR #3141 描述的三个坑：
///  1. param.pck 锁死首次 read size，后续变小的 ReadFile 被 NAK(errno=2)
///  2. Open 报的 size 是估计值，真实结尾靠 NAK(EOF)
///  3. 一个 BurstRead 请求换多个响应，响应 seq 递增，服务端缓存最后一个
///     并对旧 seq 重播（不推进 seq 的客户端会收到过期包）
///
/// 这些是 AET-405A-ble 真机上"参数读不全 / 反复归零"的真实根因。
class MavsdkSemanticFc {
  MavsdkSemanticFc({
    required this.realSize,
    required this.reportedSize,
    this.chunkHint = 239,
    Set<int> dropOffsetOnce = const {},
    this.replayOldSeq = true,
  })  : file = Uint8List.fromList(
          List<int>.generate(realSize, (i) => (i * 37 + 11) & 0xFF),
        ),
        dropOffsets = Set<int>.from(dropOffsetOnce);

  final int realSize;
  final int reportedSize;
  final int chunkHint;
  final Uint8List file;
  final Set<int> dropOffsets;
  final bool replayOldSeq;

  late final MavlinkFtpService service;
  final int session = 3;

  /// 首个读操作锁定的 size（ArduPilot AP_Filesystem_Param::read 行为）
  int? lockedReadSize;
  /// burst 响应的最后一个 seq（用于模拟服务端重播）
  int lastBurstRspSeq = 0;
  /// 缓存的最后一个 burst 响应包
  Map<String, dynamic>? lastBurstRsp;
  final Set<int> _dropped = {};

  int readNakCount = 0;
  int burstRounds = 0;
  int replayCount = 0;

  Future<bool> send(List<int> frame) async {
    if (frame.length < 15) return true;
    const base = 13;
    final payloadLen = frame[1];
    final end = math.min(base + payloadLen, frame.length);
    final payload = Uint8List.fromList(frame.sublist(base, end));
    if (payload.length < 12) return true;

    final seq = payload[0] | (payload[1] << 8);
    final opcode = payload[3];
    final size = payload[4];
    final offset = payload[8] |
        (payload[9] << 8) |
        (payload[10] << 16) |
        (payload[11] << 24);

    switch (opcode) {
      case 2: // ResetSessions
        _ack(seq, 2, Uint8List(0));
        break;
      case 4: // OpenFileRO —— 报估计值
        final data = ByteData(4)..setUint32(0, reportedSize, Endian.little);
        _ack(seq, 4, data.buffer.asUint8List(), sessionId: session);
        break;
      case 1: // TerminateSession
        _ack(seq, 1, Uint8List(0));
        break;
      case 5: // ReadFile
        _serveRead(seq, offset, size);
        break;
      case 15: // BurstReadFile
        _serveBurst(seq, offset, size);
        break;
    }
    return true;
  }

  void _ack(int seq, int reqOpcode, Uint8List data, {int? sessionId}) {
    service.handleFtpResponse(_response(
      seq: seq + 1,
      sessionId: sessionId ?? session,
      opcode: 128,
      reqOpcode: reqOpcode,
      offset: 0,
      data: data,
    ));
  }

  void _nak(int seq, int reqOpcode, int code) {
    service.handleFtpResponse(_response(
      seq: seq + 1,
      sessionId: session,
      opcode: 129,
      reqOpcode: reqOpcode,
      offset: 0,
      data: Uint8List.fromList([code]),
    ));
  }

  Uint8List _response({
    required int seq,
    required int sessionId,
    required int opcode,
    required int reqOpcode,
    required int offset,
    required Uint8List data,
    int burstComplete = 0,
  }) {
    final bytes = ByteData(12 + data.length);
    bytes.setUint16(0, seq, Endian.little);
    bytes.setUint8(2, sessionId);
    bytes.setUint8(3, opcode);
    bytes.setUint8(4, data.length);
    bytes.setUint8(5, reqOpcode);
    bytes.setUint8(6, burstComplete);
    bytes.setUint8(7, 0);
    bytes.setUint32(8, offset, Endian.little);
    final out = bytes.buffer.asUint8List();
    out.setRange(12, 12 + data.length, data);
    return out;
  }

  void _serveRead(int seq, int offset, int size) {
    // 坑 1：param.pck 锁死首次 size；后续任何变小的读都 NAK(errno=2)
    if (lockedReadSize == null) {
      lockedReadSize = size;
    } else if (size != lockedReadSize) {
      readNakCount++;
      _nak(seq, 5, 2); // ERR_FAIL_ERRNO
      return;
    }
    if (offset >= realSize) {
      _nak(seq, 5, 6); // ERR_EOF —— 坑 2：真实结尾信号
      return;
    }
    final end = math.min(offset + size, realSize);
    _ackBytes(seq, 5, offset, file.sublist(offset, end));
  }

  void _ackBytes(int seq, int reqOpcode, int offset, Uint8List data,
      {int burstComplete = 0}) {
    service.handleFtpResponse(_response(
      seq: seq + 1,
      sessionId: session,
      opcode: 128,
      reqOpcode: reqOpcode,
      offset: offset,
      data: data,
      burstComplete: burstComplete,
    ));
  }

  void _serveBurst(int reqSeq, int startOffset, int size) {
    burstRounds++;
    // 坑 3：服务端缓存上一轮最后一个 burst 响应，对旧 seq 重播。
    if (replayOldSeq && lastBurstRsp != null && reqSeq <= lastBurstRspSeq) {
      replayCount++;
      service.handleFtpResponse(_response(
        seq: lastBurstRsp!['seq'] as int,
        sessionId: session,
        opcode: 128,
        reqOpcode: 15,
        offset: lastBurstRsp!['offset'] as int,
        data: lastBurstRsp!['data'] as Uint8List,
        burstComplete: 1,
      ));
      return;
    }

    var offset = startOffset;
    // 一轮推到模块缓冲上限（约 9KB）或文件尾
    final end = math.min(offset + 9400, realSize);
    while (offset < end) {
      final pktEnd = math.min(offset + size, end);
      if (dropOffsets.contains(offset) && !_dropped.contains(offset)) {
        _dropped.add(offset);
        offset = pktEnd;
        continue;
      }
      final isLast = pktEnd >= end;
      final rspSeq = lastBurstRspSeq + 1;
      lastBurstRspSeq = rspSeq;
      final data = file.sublist(offset, pktEnd);
      lastBurstRsp = {
        'seq': rspSeq,
        'offset': offset,
        'data': data,
      };
      service.handleFtpResponse(_response(
        seq: rspSeq,
        sessionId: session,
        opcode: 128,
        reqOpcode: 15,
        offset: offset,
        data: data,
        burstComplete: isLast ? 1 : 0,
      ));
      offset = pktEnd;
    }
    // 真实飞控在一轮结束时发 NAK(EOF) 表示没有更多数据
    if (end >= realSize) {
      _nak(lastBurstRspSeq + 1, 15, 6);
    }
  }
}

void main() {
  group('MAVSDK 正确性回归（真机根因）', () {
    test('坑1: 补洞 size 变小不应被 NAK —— readRange 固定 size', () async {
      final fc = MavsdkSemanticFc(
        realSize: 10564,
        reportedSize: 10564,
      );
      final svc = MavlinkFtpService.raw(
        isConnected: () => true,
        sendFrame: fc.send,
        targetSystemId: 1,
        targetComponentId: 1,
      );
      fc.service = svc;

      // 先顺序读一次锁定 size=239
      await svc.readFile(fileSize: 10564, session: fc.session, chunkSize: 239);
      expect(fc.lockedReadSize, 239);

      // 补一个只有 80 字节的洞：如果 readRange 用 min(size, 80)，
      // 飞控会因为 size!=239 而 NAK(errno=2)。修复后应始终发 239。
      final chunk = await svc.readRange(
        offset: 100,
        length: 80,
        session: fc.session,
        chunkSize: 239,
        requestTimeout: const Duration(milliseconds: 800),
      );
      expect(chunk, isNotNull);
      expect(chunk!.length, 80);
      expect(fc.readNakCount, 0,
          reason: '补洞用变小 size 会被 param.pck NAK(errno=2)');
    });

    test('坑2: Open size 是估计值 —— 真实结尾由 NAK(EOF) 确定', () async {
      final fc = MavsdkSemanticFc(
        realSize: 10564,
        reportedSize: 13188, // stat 高估
      );
      final svc = MavlinkFtpService.raw(
        isConnected: () => true,
        sendFrame: fc.send,
        targetSystemId: 1,
        targetComponentId: 1,
      );
      fc.service = svc;

      final opened = await svc.openFileRO('@PARAM/param.pck');
      expect(opened.fileSize, 13188);
      final data = await svc.readFileBurst(
        fileSize: opened.fileSize,
        session: opened.session,
        readSize: 239,
        requestTimeout: const Duration(seconds: 2),
        burstTimeout: const Duration(seconds: 4),
        virtualFile: true,
      );
      // 应截到真实长度 10564，不是报告值 13188，也不能靠"裁尾零"猜
      expect(data.length, 10564,
          reason: 'tailGapOnly 猜 EOF 会丢数据；应以 NAK(EOF) 为准');
    });

    test('坑3: burst 后 seq 应推进，避免重播旧响应', () async {
      final fc = MavsdkSemanticFc(
        realSize: 20000,
        reportedSize: 20000,
        replayOldSeq: true,
      );
      final svc = MavlinkFtpService.raw(
        isConnected: () => true,
        sendFrame: fc.send,
        targetSystemId: 1,
        targetComponentId: 1,
      );
      fc.service = svc;

      final data = await svc.readFileBurst(
        fileSize: 20000,
        session: fc.session,
        readSize: 239,
        requestTimeout: const Duration(seconds: 2),
        burstTimeout: const Duration(seconds: 4),
      );
      expect(data.length, 20000);
      expect(fc.replayCount, 0,
          reason: '下一轮 burst seq 未跳过上一轮响应区间，服务端重播了旧包');
    });

    test('端到端: getFile 中间丢包 + 估计 size，仍完整解码', () async {
      final fc = MavsdkSemanticFc(
        realSize: 12000,
        reportedSize: 14000,
        dropOffsetOnce: {239, 239 * 20}, // 中间丢两包
        replayOldSeq: true,
      );
      final svc = MavlinkFtpService.raw(
        isConnected: () => true,
        sendFrame: fc.send,
        targetSystemId: 1,
        targetComponentId: 1,
      );
      fc.service = svc;

      final data = await svc.getFile(
        '@PARAM/param.pck',
        maxAttempts: 2,
        readSize: 239,
        requestTimeout: const Duration(seconds: 2),
        burstTimeout: const Duration(seconds: 4),
      );
      expect(data, isNotNull);
      // 三个坑全修后应拿到真实长度 12000，而不是报告值 14000 或残缺前缀
      expect(data!.length, 12000,
          reason: '丢包洞 + 估计 size + seq 重播同时发生时，必须读全真实长度');
      // 逐字节校验，确认洞被正确补齐（没有 0 填充）
      for (var i = 0; i < 12000; i++) {
        expect(data[i], (i * 37 + 11) & 0xFF, reason: 'offset $i 数据错误');
      }
    });
  });
}
