import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:agc_flutter/services/mavlink_ftp_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// 复现客户反馈的「参数读取卡在某个百分比」：
/// BLE 模块在累计推送若干字节后彻底不再回包（UART→BLE 桥缓冲打满）。
///
/// 修复前：burst 最多可跑 256 轮，且 [MavlinkFtpService.getFile] 没有截止时间，
/// 外层 25s 预算只在两次 attempt 之间检查 → 单次下载能磨掉几十秒到几分钟。
/// 修复后：deadline 到点立刻收口返回 null，上层随即走逐条兜底。
class _StallingFc {
  _StallingFc({
    required this.fileSize,
    required this.stallAfterBytes,
    this.interval = const Duration(milliseconds: 2),
  }) : file = Uint8List(fileSize)..fillRange(0, fileSize, 0x41);

  final int fileSize;

  /// 累计推送超过这个字节数后，飞控/模块完全静默（连 ACK 都不回）。
  final int stallAfterBytes;
  final Duration interval;
  final Uint8List file;
  final int session = 7;

  late final MavlinkFtpService service;
  int bytesPushed = 0;
  int burstRequests = 0;
  bool get stalled => bytesPushed >= stallAfterBytes;

  Future<bool> send(List<int> frame) async {
    if (frame.length < 15) return true;
    const base = 13;
    final payloadLen = frame[1];
    final end = math.min(base + payloadLen, frame.length);
    final payload = Uint8List.fromList(frame.sublist(base, end));
    if (payload.length < 12) return true;

    final seq = payload[0] | (payload[1] << 8);
    final reqSession = payload[2];
    final opcode = payload[3];
    final sizeField = payload[4];
    final offset = payload[8] |
        (payload[9] << 8) |
        (payload[10] << 16) |
        (payload[11] << 24);

    switch (opcode) {
      case 2: // ResetSessions
        _ack(seq, reqSession, 2, Uint8List(0));
        break;
      case 4: // OpenFileRO
        final data = ByteData(4)..setUint32(0, fileSize, Endian.little);
        _ack(seq, session, 4, data.buffer.asUint8List());
        break;
      case 1: // TerminateSession
        _ack(seq, reqSession, 1, Uint8List(0));
        break;
      case 5: // ReadFile
        await _serveRead(seq, offset, sizeField);
        break;
      case 15: // BurstReadFile
        burstRequests++;
        await _serveBurst(offset, sizeField);
        break;
      default:
        _ack(seq, session, opcode, Uint8List(0));
    }
    return true;
  }

  void _ack(int seq, int sessionId, int reqOpcode, Uint8List data) {
    service.handleFtpResponse(_response(
      seq: seq + 1,
      sessionId: sessionId,
      opcode: 128,
      reqOpcode: reqOpcode,
      offset: 0,
      data: data,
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

  Future<void> _serveRead(int seq, int offset, int size) async {
    // 已经卡死：连补洞的 ReadFile 也不回。
    if (stalled) return;
    if (offset >= fileSize) {
      _ack(seq, session, 5, Uint8List.fromList([6]));
      return;
    }
    final end = math.min(offset + size, fileSize);
    await Future<void>.delayed(interval);
    service.handleFtpResponse(_response(
      seq: seq + 1,
      sessionId: session,
      opcode: 128,
      reqOpcode: 5,
      offset: offset,
      data: file.sublist(offset, end),
    ));
  }

  Future<void> _serveBurst(int startOffset, int chunk) async {
    final perPacket = chunk.clamp(1, 239);
    var offset = startOffset;
    while (offset < fileSize) {
      if (stalled) return; // 静默：一个包都不再推
      final end = math.min(offset + perPacket, fileSize);
      final isLast = end >= fileSize;
      service.handleFtpResponse(_response(
        seq: 1,
        sessionId: session,
        opcode: 128,
        reqOpcode: 15,
        offset: offset,
        data: file.sublist(offset, end),
        burstComplete: isLast ? 1 : 0,
      ));
      bytesPushed += end - offset;
      offset = end;
      if (isLast) return;
      await Future<void>.delayed(interval);
    }
  }
}

MavlinkFtpService _serviceFor(_StallingFc fc) {
  final svc = MavlinkFtpService.raw(
    isConnected: () => true,
    sendFrame: fc.send,
    targetSystemId: 1,
    targetComponentId: 1,
  );
  fc.service = svc;
  return svc;
}

void main() {
  const fileSize = 13188;

  test('链路中途静默：getFile 在截止时间内收口，不会磨到 256 轮', () async {
    final fc = _StallingFc(fileSize: fileSize, stallAfterBytes: 5500);
    final svc = _serviceFor(fc);

    final budget = const Duration(seconds: 2);
    final sw = Stopwatch()..start();
    final data = await svc.getFile(
      '@PARAM/param.pck',
      maxAttempts: 1,
      readSize: 48,
      requestTimeout: const Duration(milliseconds: 200),
      openTimeout: const Duration(milliseconds: 200),
      deadline: DateTime.now().add(budget),
    );
    sw.stop();

    // 拿不完整就该返回 null（交给逐条兜底），不能当成"成功拿到半包"。
    expect(data, isNull, reason: '截断的 param.pck 不应被当作成功');
    // 预算是 2s；留 2s 余量容纳静默判定(250ms)/收尾开销。
    expect(
      sw.elapsed,
      lessThan(const Duration(seconds: 4)),
      reason: '实际耗时 ${sw.elapsedMilliseconds}ms，说明截止时间没有生效',
    );
    // 卡死后不应再疯狂发起 burst 轮次。
    expect(fc.burstRequests, lessThan(40),
        reason: '发起 ${fc.burstRequests} 轮 burst，说明仍在空转');
  });

  test('本轮零响应：按首包时限收口，不白等整轮 6s 超时', () async {
    // stallAfterBytes = 0 → 第一轮 burst 就一个包都拿不到，
    // 模拟「链路彻底静默」而不是「推到一半才静默」。
    final fc = _StallingFc(fileSize: fileSize, stallAfterBytes: 0);
    final svc = _serviceFor(fc);

    final sw = Stopwatch()..start();
    await expectLater(
      svc.readFileBurst(
        fileSize: fileSize,
        session: 1,
        readSize: 48,
        requestTimeout: const Duration(seconds: 3),
        firstResponseTimeout: const Duration(milliseconds: 400),
      ),
      throwsA(isA<TimeoutException>()),
    );
    sw.stop();

    expect(sw.elapsed, lessThan(const Duration(milliseconds: 1500)),
        reason: '首包 400ms 就该判死，实际 ${sw.elapsedMilliseconds}ms');
    expect(fc.burstRequests, 1, reason: '静默链路不该反复重发 burst');
  });

  test('默认首包上限 2.5s：明显短于整轮 6s', () async {
    final fc = _StallingFc(fileSize: fileSize, stallAfterBytes: 0);
    final svc = _serviceFor(fc);

    final sw = Stopwatch()..start();
    await expectLater(
      svc.readFileBurst(
        fileSize: fileSize,
        session: 1,
        readSize: 48,
        requestTimeout: const Duration(seconds: 3),
      ),
      throwsA(isA<TimeoutException>()),
    );
    sw.stop();

    expect(sw.elapsed, greaterThan(const Duration(milliseconds: 2000)));
    expect(sw.elapsed, lessThan(const Duration(milliseconds: 4500)),
        reason: '实际 ${sw.elapsedMilliseconds}ms，说明退回了整轮 6s 超时');
  });

  test('没有截止时间时行为不变（自愈后仍能读完整包）', () async {
    // stallAfterBytes 设成比文件还大 → 全程正常。
    final fc = _StallingFc(fileSize: fileSize, stallAfterBytes: 1 << 30);
    final svc = _serviceFor(fc);

    final data = await svc.getFile(
      '@PARAM/param.pck',
      maxAttempts: 1,
      readSize: 48,
      requestTimeout: const Duration(milliseconds: 500),
      openTimeout: const Duration(milliseconds: 500),
    );

    expect(data, isNotNull);
    expect(data!.length, fileSize);
  });
}
