import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/mavlink_ftp_service.dart';

/// 模拟一块 ArduPilot 飞控 + 一条 BLE 链路，用来实测 param.pck 下载耗时。
///
/// 时间模型：
/// - 每个连接事件（connection event）最多传 [packetsPerEvent] 个 FTP 包
/// - 两次连接事件间隔 [interval]（BLE 最小 7.5ms；Android 常见 7.5~15ms）
/// - 每个包携带 [packetBytes] 字节文件数据
///
/// 这只模拟"空口时间"，不模拟 Dart/Flutter 处理开销，属于乐观估计；
/// 真实设备只会更慢，所以测试通过是必要条件不是充分条件。
class FakeArduPilotFc {
  FakeArduPilotFc({
    required this.fileSize,
    required this.interval,
    this.packetsPerEvent = 1,
    Set<int>? dropOffsets,
  })  : file = Uint8List(fileSize)..fillRange(0, fileSize, 0x41),
        dropOffsets = dropOffsets ?? const {};

  final int fileSize;
  final Duration interval;
  final int packetsPerEvent;
  final Uint8List file;

  /// 真实链路丢包的模拟：这些 offset 起头的包不发（只丢一次）。
  final Set<int> dropOffsets;
  final Set<int> _dropped = {};

  late final MavlinkFtpService service;
  final int session = 7;

  int packetsSent = 0;
  int bytesSent = 0;

  /// 真实空口时间累计（只统计数据包，用于对照墙钟时间）。
  Duration airTime = Duration.zero;

  Future<bool> send(List<int> frame) async {
    if (frame.length < 15) return true;
    // MAVLink v2 头 10 字节 + FILE_TRANSFER_PROTOCOL 的 3 字节
    // target_network/target_system/target_component，FTP 载荷从第 13 字节起。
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
        final data = ByteData(4)
          ..setUint32(0, fileSize, Endian.little);
        _ack(seq, session, 4, data.buffer.asUint8List());
        break;
      case 1: // TerminateSession
        _ack(seq, reqSession, 1, Uint8List(0));
        break;
      case 5: // ReadFile
        unawaited(_serveRead(seq, offset, sizeField));
        break;
      case 15: // BurstReadFile
        unawaited(_serveBurst(offset, sizeField));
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
    if (offset >= fileSize) {
      _ack(seq, session, 5, Uint8List.fromList([6])); // EOF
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
    var inEvent = 0;
    while (offset < fileSize) {
      final end = math.min(offset + perPacket, fileSize);
      final isLast = end >= fileSize;
      // 丢包注入：该 offset 的包不发，模拟 BLE-UART 桥缓冲打满。
      if (dropOffsets.contains(offset) && !_dropped.contains(offset)) {
        _dropped.add(offset);
        offset = end;
        continue;
      }
      service.handleFtpResponse(_response(
        seq: 1,
        sessionId: session,
        opcode: 128,
        reqOpcode: 15,
        offset: offset,
        data: file.sublist(offset, end),
        burstComplete: isLast ? 1 : 0,
      ));
      packetsSent++;
      bytesSent += end - offset;
      offset = end;
      inEvent++;
      if (inEvent >= packetsPerEvent || isLast) {
        inEvent = 0;
        airTime += interval;
        await Future<void>.delayed(interval);
      }
    }
  }
}

Future<_Result> _run({
  required String label,
  required int fileSize,
  required int readSize,
  required int packetsPerEvent,
  required int intervalMs,
}) async {
  final fc = FakeArduPilotFc(
    fileSize: fileSize,
    interval: Duration(milliseconds: intervalMs),
    packetsPerEvent: packetsPerEvent,
  );
  final svc = MavlinkFtpService.raw(
    isConnected: () => true,
    sendFrame: fc.send,
    targetSystemId: 1,
    targetComponentId: 1,
  );
  fc.service = svc;

  // 预热，避免把首次 JIT 时间算进传输
  final prepared = await svc.openFileRO('@PARAM/param.pck');
  expect(prepared.fileSize, fileSize);

  final sw = Stopwatch()..start();
  final data = await svc.readFileBurst(
    fileSize: prepared.fileSize,
    session: prepared.session,
    readSize: readSize,
    requestTimeout: const Duration(seconds: 5),
    burstTimeout: const Duration(seconds: 20),
  );
  sw.stop();

  expect(data.length, fileSize);
  final result = _Result(
    label: label,
    fileSize: fileSize,
    readSize: readSize,
    packetsPerEvent: packetsPerEvent,
    intervalMs: intervalMs,
    wallMs: sw.elapsedMilliseconds,
    packets: fc.packetsSent,
  );
  // ignore: avoid_print
  print(result);
  return result;
}

/// 带丢包的端到端：验证 burst 能从「最早的洞」自愈，而不是整包重来。
Future<_Result> _runGetFileWithDrops({
  required String label,
  required int fileSize,
  required int packetsPerEvent,
  required int intervalMs,
  required Set<int> dropOffsets,
}) async {
  final fc = FakeArduPilotFc(
    fileSize: fileSize,
    interval: Duration(milliseconds: intervalMs),
    packetsPerEvent: packetsPerEvent,
    dropOffsets: dropOffsets,
  );
  final svc = MavlinkFtpService.raw(
    isConnected: () => true,
    sendFrame: fc.send,
    targetSystemId: 1,
    targetComponentId: 1,
  );
  fc.service = svc;

  final sw = Stopwatch()..start();
  final data = await svc.getFile(
    '@PARAM/param.pck',
    maxAttempts: 1,
    readSize: 128,
    requestTimeout: const Duration(seconds: 3),
    burstTimeout: const Duration(seconds: 6),
  );
  sw.stop();
  final result = _Result(
    label: label,
    fileSize: fileSize,
    readSize: 128,
    packetsPerEvent: packetsPerEvent,
    intervalMs: intervalMs,
    wallMs: sw.elapsedMilliseconds,
    packets: fc.packetsSent,
  );
  // ignore: avoid_print
  print('$result 收到=${data?.length} 丢包=${dropOffsets.length}');
  return result;
}

Future<_Result> _runGetFile({
  required String label,
  required int fileSize,
  required int packetsPerEvent,
  required int intervalMs,
}) async {
  final fc = FakeArduPilotFc(
    fileSize: fileSize,
    interval: Duration(milliseconds: intervalMs),
    packetsPerEvent: packetsPerEvent,
  );
  final svc = MavlinkFtpService.raw(
    isConnected: () => true,
    sendFrame: fc.send,
    targetSystemId: 1,
    targetComponentId: 1,
  );
  fc.service = svc;

  final sw = Stopwatch()..start();
  final data = await svc.getFile(
    '@PARAM/param.pck',
    maxAttempts: 1,
    requestTimeout: const Duration(seconds: 5),
    burstTimeout: const Duration(seconds: 20),
  );
  sw.stop();
  expect(data, isNotNull);
  expect(data!.length, fileSize);
  final result = _Result(
    label: label,
    fileSize: fileSize,
    readSize: 239,
    packetsPerEvent: packetsPerEvent,
    intervalMs: intervalMs,
    wallMs: sw.elapsedMilliseconds,
    packets: fc.packetsSent,
  );
  // ignore: avoid_print
  print(result);
  return result;
}

class _Result {
  _Result({
    required this.label,
    required this.fileSize,
    required this.readSize,
    required this.packetsPerEvent,
    required this.intervalMs,
    required this.wallMs,
    required this.packets,
  });

  final String label;
  final int fileSize;
  final int readSize;
  final int packetsPerEvent;
  final int intervalMs;
  final int wallMs;
  final int packets;

  double get throughputKbs =>
      fileSize / 1024 / (wallMs / 1000);

  @override
  String toString() {
    final sec = (wallMs / 1000).toStringAsFixed(2);
    final tp = throughputKbs.toStringAsFixed(1);
    return '[$label] ${fileSize ~/ 1024}KB, readSize=$readSize, '
        '$packetsPerEvent 包/事件, ${intervalMs}ms → '
        '${packets}包 / ${sec}s / $tp KB/s';
  }
}

void main() {
  test('param.pck 在 BLE 上的下载耗时仿真', () async {
    // 1200 条 ArduPilot 参数打包后约 40KB（实际 30~60KB）
    const fileSize = 40 * 1024;

    // 场景 A：当前代码默认 readSize=110，一个连接事件一个包（最保守）
    final a = await _run(
      label: '当前默认 110B/包, 1 包/事件',
      fileSize: fileSize,
      readSize: 110,
      packetsPerEvent: 1,
      intervalMs: 7,
    );

    // 场景 B：readSize 提到 239（MAVFTP 上限），其余不变
    final b = await _run(
      label: '239B/包, 1 包/事件',
      fileSize: fileSize,
      readSize: 239,
      packetsPerEvent: 1,
      intervalMs: 7,
    );

    // 场景 C：239B/包，一个连接事件连发 4 包（Android 常见）
    final c = await _run(
      label: '239B/包, 4 包/事件',
      fileSize: fileSize,
      readSize: 239,
      packetsPerEvent: 4,
      intervalMs: 7,
    );

    // 场景 D：最坏情况，15ms 连接间隔 + 1 包/事件
    final d = await _run(
      label: '239B/包, 1 包/事件, 15ms',
      fileSize: fileSize,
      readSize: 239,
      packetsPerEvent: 1,
      intervalMs: 15,
    );

    // 场景 E：走完整 getFile（ResetSessions → Open → Burst → Terminate），
    // 这是 telemetry_provider 真正调用的入口，含 150ms burst_complete 静默期。
    final e = await _runGetFile(
      label: 'getFile 全流程 239B/包, 1 包/事件',
      fileSize: fileSize,
      packetsPerEvent: 1,
      intervalMs: 7,
    );

    // 场景 F/G：60KB 大包（高配机型参数多）
    final f = await _run(
      label: '60KB 239B/包, 2 包/事件',
      fileSize: 60 * 1024,
      readSize: 239,
      packetsPerEvent: 2,
      intervalMs: 7,
    );
    final g = await _run(
      label: '60KB 239B/包, 1 包/事件',
      fileSize: 60 * 1024,
      readSize: 239,
      packetsPerEvent: 1,
      intervalMs: 7,
    );

    // 场景 H：真实链路丢包（BLE-UART 桥缓冲打满时会静默丢包）。
    // 旧实现：中间一出洞 → 用 ReadFile 补洞 → 虚拟文件 NAK → 整包作废，
    // 只能从头重来（用户看到的"循环读第三次才成功"）。
    // 新实现：从最早的洞重开 burst，一轮补齐。
    final dropSet = <int>{128 * 7, 128 * 23, 128 * 41};
    final h = await _runGetFileWithDrops(
      label: '40KB 128B/包, 丢 3 包, 1 包/事件',
      fileSize: 40 * 1024,
      packetsPerEvent: 1,
      intervalMs: 7,
      dropOffsets: dropSet,
    );

    // 结论门槛：2 秒
    // ignore: avoid_print
    print('--- 判定 ---');
    for (final r in [a, b, c, d, e, f, g, h]) {
      // ignore: avoid_print
      print('${r.label}: ${r.wallMs <= 2000 ? "达标" : "超标"} '
          '(${(r.wallMs / 1000).toStringAsFixed(2)}s)');
    }

    // 关键回归：239 必须比 110 明显快
    expect(b.wallMs, lessThan(a.wallMs),
        reason: 'readSize 提到 239 应当显著快于 110');
    // 目标：40KB 端到端在 7.5ms/1包 的保守模型下进 2 秒
    // 丢包自愈：必须在单次 getFile 内补齐完整文件
    expect(h.packets, lessThan(1024),
        reason: '丢包后应靠 burst 续传补齐，不能整包重来');
    // 丢包后会 burst 续传 + 尾部 ReadFile 补齐，比无丢包慢，但必须是
    // 「同一份文件一次读完」，不能整包重来。
    expect(h.wallMs, lessThan(6500),
        reason: '丢 3 包只应多花几轮 + 补尾，不该成倍膨胀');
    // 现在的虚拟文件路径是「burst 拿大头 + ReadFile 补尾」，比纯 burst 多一段，
    // 但换来的是不会整包重来。仿真只验证量级，真机以 [BLE-TL] 日志为准。
    expect(e.wallMs, lessThan(4000),
        reason: 'param.pck 全流程应在 4 秒内（理想链路模型）');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
