import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:agc_flutter/services/mavlink_ftp_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// [MavlinkFtpService.readFilePaced] 的回归测试（2026-12-18）。
///
/// 现场（AET-1H743-Basic-ble）：BLE 上 param.pck 推到 80% 左右丢一次响应后，
/// 旧逻辑要么整包重下、要么超时回退逐条。这里模拟飞控的真实游标语义：
///  - 响应丢失时飞控已经把数据读走、token 游标前进；
///  - 对同一 offset 重试就是「往回读」→ NAK(EOF)；
///  - ResetSessions + 重新 Open 后游标回到 0，可以合法地向前 seek 到断点。
/// 期望：客户端自动重开 session 并从**丢块处**继续，已收前缀不重传。
class _FakeParamFc {
  _FakeParamFc({
    required this.realSize,
    required this.declaredSize,
    this.dropOffsets = const {},
    this.dropWithoutAdvance = false,
  });

  final int realSize;
  final int declaredSize;

  /// 第一次到达这些 offset 时丢掉响应（数据已读走，游标前进）。
  final Set<int> dropOffsets;

  /// true = 丢的是请求（游标没前进），重试同 offset 直接成功。
  final bool dropWithoutAdvance;

  final Set<int> _dropped = {};
  final List<int> readOffsets = [];
  final List<int> readSizes = [];
  final List<bool> readAfterFirstReopen = [];
  int opens = 0;
  int resets = 0;
  int eofCount = 0;
  int nakSizeFail = 0;
  int _cursor = 0;
  int? _lockedReadSize;
  int session = 1;

  late final MavlinkFtpService service;

  Future<bool> send(List<int> frame) async {
    if (frame.length < 12 || frame[0] != 0xFD) return true;
    final payloadLen = frame[1];
    if (frame.length < 12 + payloadLen) return true;
    final body = frame.sublist(10, 10 + payloadLen);
    if (body.length < 3) return true;
    final payload = Uint8List(math.max(12, body.length - 3));
    payload.setRange(0, body.length - 3, body.sublist(3));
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
        resets++;
        _cursor = 0;
        _lockedReadSize = null;
        _ack(seq, reqSession, 2, Uint8List(0));
        break;
      case 4: // OpenFileRO
        opens++;
        session = opens;
        _cursor = 0;
        _lockedReadSize = null;
        final data = ByteData(4)..setUint32(0, declaredSize, Endian.little);
        _ack(seq, session, 4, data.buffer.asUint8List());
        break;
      case 5: // ReadFile
        unawaited(_serveRead(seq, offset, sizeField));
        break;
      default:
        _ack(seq, reqSession, opcode, Uint8List(0));
    }
    return true;
  }

  Future<void> _serveRead(int seq, int offset, int size) async {
    readSizes.add(size);
    readOffsets.add(offset);
    readAfterFirstReopen.add(opens > 1);
    _lockedReadSize ??= size;
    if (_lockedReadSize != size) {
      nakSizeFail++;
      _nak(seq, 2);
      return;
    }
    if (offset < _cursor) {
      eofCount++;
      _nak(seq, 6); // 往回读 → EOF
      return;
    }
    if (offset >= realSize) {
      eofCount++;
      _nak(seq, 6);
      return;
    }
    if (dropOffsets.contains(offset) && !_dropped.contains(offset)) {
      _dropped.add(offset);
      if (!dropWithoutAdvance) {
        _cursor = math.min(offset + size, realSize);
      }
      return; // 丢一次响应/请求
    }
    final end = math.min(offset + size, realSize);
    _cursor = end;
    final data = Uint8List.fromList(
      List<int>.generate(end - offset, (i) => (offset + i) & 0xFF),
    );
    _ack(seq, session, 5, data, offset: offset);
  }

  void _ack(
    int seq,
    int sessionId,
    int reqOpcode,
    Uint8List data, {
    int offset = 0,
  }) {
    service.handleFtpResponse(
      _response(seq + 1, sessionId, 128, reqOpcode, offset, data),
    );
  }

  void _nak(int seq, int errorCode) {
    service.handleFtpResponse(
      _response(
        seq + 1,
        session,
        129,
        5,
        0,
        Uint8List.fromList([errorCode]),
      ),
    );
  }

  Uint8List _response(
    int seq,
    int sessionId,
    int opcode,
    int reqOpcode,
    int offset,
    Uint8List data,
  ) {
    final bytes = ByteData(12 + data.length);
    bytes.setUint16(0, seq, Endian.little);
    bytes.setUint8(2, sessionId);
    bytes.setUint8(3, opcode);
    bytes.setUint8(4, data.length);
    bytes.setUint8(5, reqOpcode);
    bytes.setUint8(6, 0);
    bytes.setUint8(7, 0);
    bytes.setUint32(8, offset, Endian.little);
    final out = bytes.buffer.asUint8List();
    out.setRange(12, 12 + data.length, data);
    return out;
  }
}

Future<(_FakeParamFc, Uint8List, List<int>)> _readPaced({
  required int declaredSize,
  required int realSize,
  int chunkSize = 96,
  Set<int> dropOffsets = const {},
  bool dropWithoutAdvance = false,
}) async {
  final fc = _FakeParamFc(
    realSize: realSize,
    declaredSize: declaredSize,
    dropOffsets: dropOffsets,
    dropWithoutAdvance: dropWithoutAdvance,
  );
  final svc = MavlinkFtpService.raw(
    isConnected: () => true,
    sendFrame: fc.send,
    targetSystemId: 1,
    targetComponentId: 1,
  );
  fc.service = svc;
  final opened = await svc.openFileRO('@PARAM/param.pck');
  expect(opened.fileSize, declaredSize);
  final progress = <int>[];
  final data = await svc.readFilePaced(
    filePath: '@PARAM/param.pck',
    fileSize: opened.fileSize,
    session: opened.session,
    chunkSize: chunkSize,
    requestTimeout: const Duration(milliseconds: 250),
    openTimeout: const Duration(milliseconds: 250),
    onProgress: (current, total) => progress.add(current),
  );
  return (fc, data, progress);
}

void _expectPattern(Uint8List data, int length) {
  expect(data.length, length);
  for (var i = 0; i < data.length; i++) {
    if (data[i] != (i & 0xFF)) fail('offset $i 内容错位: ${data[i]}');
  }
}

void main() {
  const declared = 13188;
  const real = 11611;

  test('顺序读正常读完整（96B/块，固定 size，靠 EOF 收尾）', () async {
    final (fc, data, progress) = await _readPaced(
      declaredSize: declared,
      realSize: real,
    );
    _expectPattern(data, real);
    expect(fc.opens, 1);
    expect(fc.readSizes.toSet(), {96});
    expect(fc.nakSizeFail, 0);
    expect(fc.eofCount, greaterThan(0));
    expect(progress.last, real);
    // 进度单调不减
    for (var i = 1; i < progress.length; i++) {
      expect(progress[i], greaterThanOrEqualTo(progress[i - 1]));
    }
  });

  test('请求丢失（游标未前进）：原 offset 重试即可，无需重开 session', () async {
    final (fc, data, _) = await _readPaced(
      declaredSize: declared,
      realSize: real,
      dropOffsets: {4800},
      dropWithoutAdvance: true,
    );
    _expectPattern(data, real);
    expect(fc.opens, 1, reason: '请求丢了，重试同一 offset 应该直接成功');
    expect(fc.resets, 0);
  });

  test('响应丢失（游标已前进）：重开 session 从断点续传，不重下已收前缀', () async {
    final (fc, data, progress) = await _readPaced(
      declaredSize: declared,
      realSize: real,
      dropOffsets: {4800},
    );
    _expectPattern(data, real);
    expect(fc.opens, 2, reason: '需要 Reset+Open 一次');
    expect(fc.resets, greaterThanOrEqualTo(1));
    expect(fc.nakSizeFail, 0, reason: '每次 session 内 size 必须恒定');
    // 重开后的读请求必须从断点 4800 开始，不允许再读 0..4704 的前缀。
    final afterReopen =
        <int>[for (var i = 0; i < fc.readOffsets.length; i++) if (fc.readAfterFirstReopen[i]) fc.readOffsets[i]];
    expect(afterReopen, isNotEmpty);
    expect(afterReopen.first, 4800);
    expect(afterReopen.where((o) => o < 4800), isEmpty);
    // 进度在断点后继续前进，且最终等于真实长度。
    expect(progress.last, real);
    expect(progress.contains(4800), isTrue);
  });

  test('连续多次丢响应也能各自续传（跨多个断点）', () async {
    final (fc, data, _) = await _readPaced(
      declaredSize: declared,
      realSize: real,
      dropOffsets: {1920, 4800, 9024},
    );
    _expectPattern(data, real);
    expect(fc.opens, 4);
    final afterReopen =
        <int>[for (var i = 0; i < fc.readOffsets.length; i++) if (fc.readAfterFirstReopen[i]) fc.readOffsets[i]];
    // 重开后续传点按出现顺序递增，不回退。
    expect(afterReopen.first, 1920);
    expect(afterReopen.contains(4800), isTrue);
    expect(afterReopen.contains(9024), isTrue);
  });
}
