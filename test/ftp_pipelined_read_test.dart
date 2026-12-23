import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/mavlink_ftp_service.dart';

/// 流水线读（`readFilePipelined`）的回归测试。
///
/// 背景：ArduPilot 的 `AP_Filesystem_Param::read` 在**同一 session 内会把
/// 首个 read 的 count 锁死**，后续任何不同值都返回 `EINVAL` → NAK(FailErrno=2)。
/// 而 `@PARAM/param.pck` 的 stat 大小（13188）比真实内容（11611）大，
/// 末尾那块必然不足 chunkSize —— 旧实现用 `min(chunkSize, 剩余)` 会让
/// 最后一个请求变小，直接把整条读路径打死。
///
/// 这里用一个"会锁 size 的假飞控"把这两个坑都模拟出来：只要实现里出现
/// 一次变化的 size，用例就会看到 NAK 和 0 字节。
class _FakeParamFc {
  _FakeParamFc({
    required this.declaredSize,
    required this.realSize,
    this.dropOffsets = const {},
    this.cursorModel = false,
  });

  /// Open 时上报的大小（param.pck 是 13188，真实 11611）。
  final int declaredSize;
  final int realSize;

  /// 这些 offset 起头的包第一次不发，模拟 BLE 丢包。
  final Set<int> dropOffsets;
  final Set<int> _dropped = {};

  /// 是否模拟 `AP_Filesystem_Param` 的真实游标语义：
  /// - 游标只能向前；往回读一律回 EOF（源码 `token_seek` 的
  ///   `if (c.token_ofs > data_ofs) return false`）；
  /// - 响应丢了但飞控已经把数据读走时，游标照样前进。
  ///
  /// 关掉时只按 offset 供数据（旧用例的简化模型）。
  final bool cursorModel;

  int _cursor = 0;

  late final MavlinkFtpService service;
  final int session = 3;

  int? _lockedReadSize;
  final List<int> readSizes = [];
  int nakFailErrno = 0;
  int eofCount = 0;

  Future<bool> send(List<int> frame) async {
    // MAVLink 2 会裁掉载荷尾部的 0，接收端要补回来。
    // 旧假飞控要求帧里自带满 12 字节 FTP 头，裁短后的 ReadFile 会被直接丢掉。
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
        _ack(seq, reqSession, 2, Uint8List(0));
        break;
      case 1: // TerminateSession
        _ack(seq, reqSession, 1, Uint8List(0));
        break;
      case 4: // OpenFileRO
        final data = ByteData(4)..setUint32(0, declaredSize, Endian.little);
        _ack(seq, session, 4, data.buffer.asUint8List());
        break;
      case 5: // ReadFile
        unawaited(_serveRead(seq, offset, sizeField));
        break;
    }
    return true;
  }

  Future<void> _serveRead(int seq, int offset, int size) async {
    readSizes.add(size);
    // 飞控侧锁 size：首个请求决定本 session 的所有读块大小。
    _lockedReadSize ??= size;
    if (_lockedReadSize != size) {
      nakFailErrno++;
      _nak(seq, 2); // FailErrno
      return;
    }
    if (cursorModel && offset < _cursor) {
      // 往回读：read() 返回 0，FTP 层当 EOF。
      eofCount++;
      _nak(seq, 6);
      return;
    }
    if (offset >= realSize) {
      eofCount++;
      _nak(seq, 6); // EOF
      return;
    }
    if (dropOffsets.contains(offset) && !_dropped.contains(offset)) {
      _dropped.add(offset);
      if (cursorModel) {
        // 飞控已经把这块读走并推进了游标，只是响应在链路上丢了。
        _cursor = math.min(offset + size, realSize);
      }
      return; // 丢一次：不发任何响应
    }
    final end = math.min(offset + size, realSize);
    if (cursorModel) _cursor = end;
    // 用 offset 生成可校验的 pattern：窗口并发时如果落位错了，
    // 内容断言会立刻发现（不会像全 0 缓冲区那样"怎么都对"）。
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

Future<(_FakeParamFc, Uint8List)> _read({
  required int declaredSize,
  required int realSize,
  int chunkSize = 48,
  int window = 4,
  Set<int> dropOffsets = const {},
  bool cursorModel = false,
  Duration requestTimeout = const Duration(seconds: 2),
}) async {
  final fc = _FakeParamFc(
    declaredSize: declaredSize,
    realSize: realSize,
    dropOffsets: dropOffsets,
    cursorModel: cursorModel,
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

  final data = await svc.readFilePipelined(
    fileSize: opened.fileSize,
    session: opened.session,
    chunkSize: chunkSize,
    window: window,
    requestTimeout: requestTimeout,
  );
  return (fc, data);
}

void main() {
  // 与真机一致：Open 报 13188，真实内容 11611。
  const declared = 13188;
  const real = 11611;

  test('固定 size：末尾不足一块也不缩小，靠 EOF 收尾', () async {
    final (fc, data) = await _read(declaredSize: declared, realSize: real);

    expect(data.length, real, reason: '必须按 EOF 截断，不能多带占位零');
    expect(
      fc.readSizes.toSet(),
      {48},
      reason: '同一 session 内 size 必须恒定，否则飞控返回 EINVAL',
    );
    expect(fc.nakFailErrno, 0, reason: '不允许出现 size 不一致的 NAK');
    expect(fc.eofCount, greaterThan(0), reason: '越过真实结尾时应收到 EOF');
  });

  test('数据内容逐字节正确（窗口并发不乱序）', () async {
    final (_, data) = await _read(
      declaredSize: declared,
      realSize: real,
      window: 6,
    );
    expect(data.length, real);
    for (var i = 0; i < data.length; i++) {
      if (data[i] != (i & 0xFF)) {
        fail('offset $i 内容错位：期望 ${i & 0xFF}，实际 ${data[i]}');
      }
    }
  });

  test('单包丢失会重发该包，不整包重来', () async {
    final (fc, data) = await _read(
      declaredSize: declared,
      realSize: real,
      dropOffsets: {480, 2400},
    );
    expect(data.length, real, reason: '丢两包不应该让整次读取失败');
    expect(fc.nakFailErrno, 0);
  });

  test('窗口 1 也能读完整（iOS 最保守档）', () async {
    final (fc, data) = await _read(
      declaredSize: declared,
      realSize: real,
      window: 1,
    );
    expect(data.length, real);
    expect(fc.readSizes.toSet(), {48});
  });

  test('declaredSize == realSize 时不需要 EOF，也能收满', () async {
    final (fc, data) = await _read(declaredSize: 480, realSize: 480);
    expect(data.length, 480);
    expect(fc.nakFailErrno, 0);
  });

  test('窗口 1 + 96B（iOS 配置）：游标模型下顺序严格递增，能读满', () async {
    final (fc, data) = await _read(
      declaredSize: declared,
      realSize: real,
      chunkSize: 96,
      window: 1,
      cursorModel: true,
    );
    expect(data.length, real);
    expect(fc.readSizes.toSet(), {96}, reason: '同一 session 内 size 必须恒定');
    expect(fc.nakFailErrno, 0);
    expect(fc.eofCount, greaterThan(0), reason: '越过真实结尾时应收到 EOF');
  });

  test('丢响应后重读同一 offset = 会话错位：必须整体失败，不能静默截断', () async {
    // 真实 AP 语义：飞控已经把这块读走（游标前进），响应丢了；
    // 客户端重试同一个 offset 就是「往回读」→ NAK(EOF)。
    // 如果把它当文件尾，就会把半包参数写进缓存，用户看到的是
    // 「卡在某个百分比」。这里要求实现抛出可识别的错位异常。
    await expectLater(
      _read(
        declaredSize: declared,
        realSize: real,
        window: 1,
        cursorModel: true,
        dropOffsets: {480},
        requestTimeout: const Duration(milliseconds: 300),
      ),
      throwsA(
        predicate<Object>(
          (e) => e.toString().contains('游标已越过'),
          '会话错位异常（不能返回截断数据）',
        ),
      ),
    );
  });

  test('iOS MTU 185 下 FTP 帧必须一次写完，不能再是 266 字节', () {
    // ResetSessions：只有 opcode 非零，裁零后应远小于一次 ATT 写。
    final reset = Uint8List(12);
    reset[0] = 1; // seq
    reset[3] = 2; // opcode ResetSessions
    final resetFrame = buildTrimmedMavlink2FtpFrame(
      sequence: 1,
      targetSystemId: 1,
      targetComponentId: 1,
      ftpPayload: reset,
    );
    expect(resetFrame.length, lessThanOrEqualTo(182));
    expect(resetFrame.length, isNot(266));
    expect(resetFrame[0], 0xFD);
    expect(resetFrame[1], resetFrame.length - 12);

    // ReadFile 96B @1920：数据本身没有尾部零可裁，整帧仍必须 ≤ 182。
    final read = Uint8List(12);
    ByteData.sublistView(read).setUint16(0, 24, Endian.little);
    read[3] = 5; // ReadFile
    read[4] = 96;
    ByteData.sublistView(read).setUint32(8, 1920, Endian.little);
    final readFrame = buildTrimmedMavlink2FtpFrame(
      sequence: 24,
      targetSystemId: 1,
      targetComponentId: 1,
      ftpPayload: read,
    );
    expect(readFrame.length, lessThanOrEqualTo(182));
    expect(readFrame.length, lessThan(40));
  });
}
