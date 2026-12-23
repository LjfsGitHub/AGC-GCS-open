import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../protocol/mavlink_command_builder.dart';
import '../services/connection_service.dart';

import 'package:dart_mavlink/crc.dart';
import 'package:dart_mavlink/dialects/common.dart' as common;

/// USB 遥测为了跟手会只解析最新一块数据。FTP 回包（`@SYS/uarts.txt`）
/// 一旦被盖掉，串口页就永远停在占位名 UART1。传输期间必须按顺序解析。
/// 把 FTP 传输串行化。
///
/// 原来只是个计数器（`begin/end`），**不阻塞任何东西**：参数包下载和
/// uarts.txt 读取可以同时跑，两套 ResetSessions/Open 交错使用同一串 seq，
/// 飞控端会话互相覆盖，表现就是"第一次、第二次都失败，第三次才成功"。
/// 改成真正的排队：后来者等前者跑完再发。
class MavlinkFtpTransferGuard {
  static int _depth = 0;
  static Future<void> _tail = Future<void>.value();

  static bool get isActive => _depth > 0;

  static Future<T> run<T>(Future<T> Function() body) async {
    final previous = _tail;
    final gate = Completer<void>();
    _tail = gate.future;
    await previous;
    _depth++;
    try {
      return await body();
    } finally {
      _depth--;
      if (!gate.isCompleted) gate.complete();
    }
  }
}

/// 组一帧裁掉尾部零的 MAVLink 2 `FILE_TRANSFER_PROTOCOL`。
///
/// [ftpPayload] 是 FTP 头 + 数据（最长 251）。返回值可以直接写到链路上。
/// 长度必须能放进 iOS 的单次 ATT 写（MTU 185 → 182 字节），否则
/// CoreBluetooth 会把一帧拆开，BRE 模块的 UART 桥容易丢掉后半段。
List<int> buildTrimmedMavlink2FtpFrame({
  required int sequence,
  required int targetSystemId,
  required int targetComponentId,
  required Uint8List ftpPayload,
}) {
  final raw = Uint8List(3 + math.min(ftpPayload.length, 251));
  raw[0] = 0;
  raw[1] = targetSystemId & 0xff;
  raw[2] = targetComponentId & 0xff;
  raw.setRange(3, raw.length, ftpPayload.sublist(0, raw.length - 3));
  var len = raw.length;
  while (len > 2 && raw[len - 1] == 0) {
    len--;
  }

  const msgid = 110;
  const crcExtra = 84;
  final seq8 = sequence & 0xff;
  final frame = Uint8List(12 + len);
  frame[0] = 0xFD;
  frame[1] = len;
  frame[2] = 0;
  frame[3] = 0;
  frame[4] = seq8;
  frame[5] = MavlinkCommandBuilder.GCS_SYSTEM_ID;
  frame[6] = MavlinkCommandBuilder.GCS_COMPONENT_ID;
  frame[7] = msgid & 0xff;
  frame[8] = 0;
  frame[9] = 0;
  frame.setRange(10, 10 + len, raw);

  final crc = CrcX25();
  for (var i = 1; i < 10 + len; i++) {
    crc.accumulate(frame[i]);
  }
  crc.accumulate(crcExtra);
  frame[10 + len] = crc.crc & 0xff;
  frame[11 + len] = (crc.crc >> 8) & 0xff;
  return frame;
}

/// MAVLink FTP服务
/// 参考 Mission Planner: ExtLibs/ArduPilot/Mavlink/MAVFtp.cs
/// 用于从飞控读取文件（如 `@SYS/uarts.txt`）
class MavlinkFtpService {
  final bool Function() _isConnected;
  final Future<bool> Function(List<int> data) _sendFrame;
  final int _targetSystemId;
  final int _targetComponentId;

  int _sequenceNumber = 0;
  final Map<int, Completer<_FtpResponse>> _responseCompleters = {};
  _BurstReadState? _burstReadState;

  /// 当前下载的「收到任何 FTP 响应」心跳（2026-12-18）。
  ///
  /// 上层看门狗原来只看整数百分比：只要协议层正在收包/补洞/重开 session，
  /// 百分比不动就会被误判「进度停滞」并中止整包。这里把「有 FTP 响应到达」
  /// 作为活性信号交给上层续命；真正的死链由超时和总预算兜底。
  void Function()? _activityListener;

  /// 上层（参数加载看门狗）请求中止本次下载。
  ///
  /// 现场反馈（2026-12-10）：部分电脑上整包「Open 能过、burst 推到一半就再也
  /// 不涨」，靠服务内部超时要磨十几秒到整条预算。上层按「进度停滞」判死后
  /// 置位这里，挂起中的请求立刻以异常收口，不再等各自的 timeout。
  bool _abortRequested = false;

  /// 请求中止当前传输（幂等）。只影响正在进行的这一次，不影响下一次 getFile。
  void requestAbort() {
    if (_abortRequested) return;
    _abortRequested = true;
    final reason = _FtpAbortedException('MAVFTP 被上层看门狗中止');
    final pending = _responseCompleters.values.toList(growable: false);
    _responseCompleters.clear();
    for (final completer in pending) {
      if (!completer.isCompleted) completer.completeError(reason);
    }
    _burstReadState?.cancel(reason);
  }

  /// 统一的「该不该继续」检查：上层中止优先于整包时限。
  void _checkStop(DateTime? deadline, String where) {
    if (_abortRequested) {
      throw _FtpAbortedException('$where：被上层看门狗中止');
    }
    _throwIfPastDeadline(deadline, where);
  }

  static const Duration _defaultTimeout = Duration(seconds: 5);
  static const Duration _readFileTimeout = Duration(seconds: 30);
  /// Burst 整轮收包的超时，必须明显大于 [requestTimeout]（单包超时）和
  /// burst 内部的 2s 静默判定。否则最后一包稍慢、或飞控没给 burstComplete
  /// 时，整轮下载会在进度接近 100% 处被误判超时并整份丢弃。
  static const Duration _defaultBurstTimeout = Duration(seconds: 6);

  /// 「本轮一个包都没回来」的判死时限。
  ///
  /// 链路正常时 burst 请求发出后首包在 1~2 个连接间隔（15~40ms）内就到，
  /// 2.5s 是 60 倍余量，不会误杀；而链路真静默时，能把 3 次 attempt
  /// 各白等 6s（合计 ~18s）压缩到各 2.5s（合计 ~8s）。
  /// 只有「零响应」才按这个时限收口，收到过包则仍交给轮级超时/静默判定。
  static const Duration _firstResponseTimeout = Duration(milliseconds: 2500);

  /// 参考 Mission Planner: rwSize = 80
  // MAVFTP 单包上限是 239（251 字节载荷 − 12 字节 FTP 头）。
  // 旧值 80 是早年保守取值：USB 上 12KB 要 154 次往返，BLE 上更慢。
  static const int _readWriteSize = 239;

  factory MavlinkFtpService(
    ConnectionService connectionService,
    int targetSystemId,
    int targetComponentId,
  ) {
    return MavlinkFtpService.raw(
      isConnected: () => connectionService.isConnected,
      sendFrame: (data) => connectionService.sendDataToTarget(
        targetSystem: targetSystemId,
        targetComponent: targetComponentId,
        data: data,
      ),
      targetSystemId: targetSystemId,
      targetComponentId: targetComponentId,
    );
  }

  /// 测试或独立串口读取使用，不经过 [ConnectionService]。
  MavlinkFtpService.raw({
    required bool Function() isConnected,
    required Future<bool> Function(List<int> data) sendFrame,
    required int targetSystemId,
    required int targetComponentId,
  }) : _isConnected = isConnected,
       _sendFrame = sendFrame,
       _targetSystemId = targetSystemId,
       _targetComponentId = targetComponentId;

  int get targetSystemId => _targetSystemId;
  int get targetComponentId => _targetComponentId;

  int _getNextSequence() {
    _sequenceNumber = (_sequenceNumber + 1) % 65536;
    return _sequenceNumber;
  }

  /// 构建 FTP payload（对齐 MP FTPPayloadHeader）
  ///
  /// [size]：显式指定 size 字段。ReadFile/BurstRead 必须传请求字节数；
  /// 若为 null，则用 [data] 长度（OpenFileRO 等）。
  Uint8List _buildFtpPayload({
    required int opcode,
    required int seqNumber,
    int session = 0,
    int offset = 0,
    int? size,
    Uint8List? data,
  }) {
    final dataSize = data?.length ?? 0;
    final headerSize = size ?? dataSize;

    final payload = ByteData(251);
    var pos = 0;

    payload.setUint16(pos, seqNumber, Endian.little);
    pos += 2;
    payload.setUint8(pos, session);
    pos += 1;
    payload.setUint8(pos, opcode);
    pos += 1;
    payload.setUint8(pos, headerSize.clamp(0, 239));
    pos += 1;
    payload.setUint8(pos, 0); // req_opcode
    pos += 1;
    payload.setUint8(pos, 0); // burst_complete
    pos += 1;
    payload.setUint8(pos, 0); // padding
    pos += 1;
    payload.setUint32(pos, offset, Endian.little);
    pos += 4;

    if (data != null && data.isNotEmpty) {
      final copySize = data.length > 239 ? 239 : data.length;
      for (var i = 0; i < copySize; i++) {
        payload.setUint8(pos + i, data[i]);
      }
    }

    // 只发实际用到的长度，不要把 251 字节整块发出去。
    // 例：ResetSessions 真实载荷只有 12 字节，旧实现固定发 254 字节
    // （MAVLink 帧 266B），不少 BLE-UART 桥的接收缓冲没那么大，
    // 大帧会被静默丢弃 —— 表现就是「ResetSessions 超时、飞控完全不回」。
    final dataLen = (data == null || data.isEmpty)
        ? 0
        : (data.length > 239 ? 239 : data.length);
    final usedLen = pos + dataLen;
    return payload.buffer.asUint8List(0, usedLen);
  }

  _FtpResponse _parseFtpPayload(Uint8List payload) {
    if (payload.length < 12) {
      throw Exception('FTP payload too short: ${payload.length} bytes');
    }

    final data = ByteData.sublistView(payload);
    var pos = 0;

    final seqNumber = data.getUint16(pos, Endian.little);
    pos += 2;
    final session = data.getUint8(pos);
    pos += 1;
    final opcode = data.getUint8(pos);
    pos += 1;
    final size = data.getUint8(pos);
    pos += 1;
    final reqOpcode = data.getUint8(pos);
    pos += 1;
    final burstComplete = data.getUint8(pos);
    pos += 1;
    pos += 1; // padding
    final offset = data.getUint32(pos, Endian.little);
    pos += 4;

    final end = (pos + size).clamp(0, payload.length);
    final responseData = payload.sublist(pos, end);

    return _FtpResponse(
      seqNumber: seqNumber,
      session: session,
      opcode: opcode,
      reqOpcode: reqOpcode,
      size: size,
      offset: offset,
      burstComplete: burstComplete,
      data: responseData,
    );
  }

  Future<_FtpResponse> _sendFtpRequest({
    required int opcode,
    Uint8List? data,
    int offset = 0,
    int session = 0,
    int? size,
    Duration? timeout,
  }) async {
    if (!_isConnected()) {
      throw Exception('Not connected to flight controller');
    }
    if (_abortRequested) {
      throw _FtpAbortedException('中止后不再发起新的 FTP 请求');
    }

    final seqNumber = _getNextSequence();
    final timeoutDuration = timeout ?? _defaultTimeout;

    final payload = _buildFtpPayload(
      opcode: opcode,
      seqNumber: seqNumber,
      session: session,
      offset: offset,
      size: size,
      data: data,
    );

    final completer = Completer<_FtpResponse>();
    _responseCompleters[seqNumber] = completer;

    Timer? timeoutTimer;
    timeoutTimer = Timer(timeoutDuration, () {
      _responseCompleters.remove(seqNumber);
      if (!completer.isCompleted) {
        completer.completeError(
          TimeoutException(
            'FTP request timeout after ${timeoutDuration.inSeconds}s '
            '(opcode=$opcode seq=$seqNumber)',
            timeoutDuration,
          ),
        );
      }
    });

    try {
      await _sendPayload(payload, seqNumber);
      // 不要在每帧都打日志：burst 一轮 50+ 个响应，release 诊断包里
      // 这些字符串拼接和 logcat 写入本身就是可观的开销（实测能拖慢 30%+）。
      // 只记录控制类请求（Reset/Open/Terminate），数据包静默。
      if (offset == 0 && opcode != _FtpOpcode.kCmdReadFile &&
          opcode != _FtpOpcode.kCmdBurstReadFile) {
        debugPrint('📤 [MAVFtp] opcode=$opcode seq=$seqNumber '
            'session=$session size=${size ?? data?.length ?? 0}');
      }

      final response = await completer.future;

      if (response.opcode == _FtpOpcode.kRspNak) {
        final errorCode = response.data.isNotEmpty ? response.data[0] : 0;
        // EOF 在读文件循环里单独处理
        if (errorCode == _FtpErrorCode.kErrEOF) {
          return response;
        }
        throw _FtpException('FTP NAK error', errorCode);
      }

      if (response.opcode != _FtpOpcode.kRspAck) {
        throw Exception('Unexpected FTP response opcode: ${response.opcode}');
      }

      return response;
    } finally {
      timeoutTimer.cancel();
    }
  }

  /// 处理收到的 FTP 响应。MP：响应 seq = 请求 seq + 1。
  void handleFtpResponse(Uint8List payload) {
    try {
      final response = _parseFtpPayload(payload);
      // 解析成功即说明链路还活着（数据/NAK/EOF 都算），给上层看门狗续命。
      _activityListener?.call();
      final burst = _burstReadState;
      if (burst != null &&
          (response.reqOpcode == _FtpOpcode.kCmdBurstReadFile ||
              (response.opcode == _FtpOpcode.kRspNak &&
                  response.reqOpcode == _FtpOpcode.kCmdBurstReadFile))) {
        burst.accept(response);
        return;
      }
      final requestSeq = (response.seqNumber - 1) & 0xFFFF;
      final completer = _responseCompleters[requestSeq];
      if (completer != null && !completer.isCompleted) {
        _responseCompleters.remove(requestSeq);
        completer.complete(response);
        // 正常响应不打日志（burst 一轮 50+ 条，纯开销）
      } else {
        debugPrint(
          '⚠️ [MAVFtp] 未匹配 FTP 响应: reqSeq=$requestSeq rspSeq=${response.seqNumber} opcode=${response.opcode} pending=${_responseCompleters.keys.toList()}',
        );
      }
    } catch (e) {
      debugPrint('❌ [MAVFtp] 解析 FTP 响应失败: $e');
    }
  }

  Future<void> _sendPayload(Uint8List payload, int sequence) async {
    // dart_mavlink 的 FileTransferProtocol.serialize() 固定写 254 字节，
    // MavlinkFrame 又不裁尾部零，线上每一帧都是 266B。
    // iPhone / macOS 的 BLE MTU 是 185（一次 ATT 写最多 182B），266B 必被
    // 拆成两次写。模块按包切到 UART 时第二片容易丢或和遥测帧粘在一起，
    // 真机表现就是流水线读到约 2KB（offset=1920）后连续超时，然后回退逐条。
    // 安卓协商 MTU≥247，266B 能一次写完，所以没有这个问题。
    // MAVLink 2 允许裁掉载荷尾部的 0，对端会补回。Reset 实测 19B 即可被飞控 ACK。
    final frame = buildTrimmedMavlink2FtpFrame(
      sequence: sequence,
      targetSystemId: _targetSystemId,
      targetComponentId: _targetComponentId,
      ftpPayload: payload,
    );
    final sent = await _sendFrame(frame);
    if (!sent) {
      throw Exception('FTP frame was not written to the link');
    }
  }

  Future<bool> resetSessions({Duration? timeout}) async {
    try {
      await _sendFtpRequest(
        opcode: _FtpOpcode.kCmdResetSessions,
        timeout: timeout,
      );
      return true;
    } catch (e) {
      debugPrint('⚠️ [MAVFtp] ResetSessions 失败: $e');
      return false;
    }
  }

  /// 打开文件，返回 (session, fileSize)
  Future<({int session, int fileSize})> openFileRO(
    String filePath, {
    Duration? timeout,
  }) async {
    final fileData = utf8.encode(filePath);
    final response = await _sendFtpRequest(
      opcode: _FtpOpcode.kCmdOpenFileRO,
      data: Uint8List.fromList(fileData),
      timeout: timeout,
    );

    if (response.data.length < 4) {
      throw Exception('Invalid response from OpenFileRO');
    }

    final fileSize = ByteData.sublistView(response.data)
        .getUint32(0, Endian.little);
    debugPrint(
      '📂 [MAVFtp] 打开文件: $filePath size=$fileSize session=${response.session}',
    );
    return (session: response.session, fileSize: fileSize);
  }

  /// 按块读取文件。ReadFile 的 size 字段必须是请求字节数（MP rwSize=80）。
  Future<Uint8List> readFile({
    required int fileSize,
    required int session,
    // 239 = MAVFTP 单包上限。一次只发一个请求、只收一个响应，
    // 永远不会把模块的 UART→BLE 桥冲垮，也不需要"补洞"。
    int chunkSize = _readWriteSize,
    Duration? requestTimeout,
    // 从指定 offset 起读，用于 burst 中断后补齐剩余部分。
    // 返回「从 startOffset 开始真正读到的字节」。
    int startOffset = 0,
    void Function(int current, int total)? onProgress,
    // 整次读取的硬截止时间。和 burst 一样：链路静默时不能靠「每包 3 次重试」
    // 把 4KB 小文件拖成几十秒（8 包 × 3 次 × 3s）。
    DateTime? deadline,
  }) async {
    final result = Uint8List(fileSize);
    var offset = startOffset;
    final perChunk = chunkSize.clamp(1, 239);
    // 30s 的默认超时对串行读太致命：一包卡住就白等半分钟。
    final perReqTimeout = requestTimeout ?? const Duration(seconds: 5);

    while (offset < fileSize) {
      _checkStop(deadline, 'ReadFile @$offset');
      // 关键（MAVSDK is_refused_short_read）：@PARAM/param.pck 虚拟文件
      // 锁死首次 size，最后一包若把 size 缩小到剩余长度会被 NAK(errno=2)。
      // 永远请求固定 perChunk，飞控到 EOF 会自己截断并返回实际字节数。
      final want = perChunk;

      // 失败的粒度必须是「这一包」，不能是「整个文件」。
      // 实测这条 BLE-UART 链路随便丢一帧就会让单个 ReadFile 超时；
      // 如果为此重下 12KB（十几秒），用户看到的就是"一直在循环读"。
      // 这里单包重试 3 次，代价最多 2 秒，整份进度不会退回去。
      _FtpResponse response;
      var chunkAttempt = 0;
      while (true) {
        chunkAttempt++;
        // 单包超时也不越过剩余预算：链路已经静默时，剩下的几毫秒不该
        // 被「3 次重试」放大成十几秒。
        final left = _remainingUntil(deadline);
        final reqTimeout =
            left != null && left < perReqTimeout ? left : perReqTimeout;
        try {
          response = await _sendFtpRequest(
            opcode: _FtpOpcode.kCmdReadFile,
            offset: offset,
            session: session,
            size: want,
            timeout: reqTimeout,
          );
          if (response.opcode == _FtpOpcode.kRspNak) {
            final errorCode = response.data.isNotEmpty ? response.data[0] : 0;
            if (errorCode == _FtpErrorCode.kErrEOF) {
              return Uint8List.fromList(result.sublist(startOffset, offset));
            }
          }
          break;
        } catch (e) {
          final leftAfter = _remainingUntil(deadline);
          if (chunkAttempt >= 3 ||
              (leftAfter != null && leftAfter <= Duration.zero)) {
            rethrow;
          }
          debugPrint('↩️ [MAVFtp] offset=$offset 第 $chunkAttempt 次失败，重试该包');
          await Future<void>.delayed(
            Duration(milliseconds: 120 * chunkAttempt),
          );
          if (!_isConnected()) rethrow;
        }
      }

      if (response.opcode == _FtpOpcode.kRspNak) {
        final errorCode = response.data.isNotEmpty ? response.data[0] : 0;
        if (errorCode == _FtpErrorCode.kErrEOF) {
          return Uint8List.fromList(result.sublist(startOffset, offset));
        }
        throw _FtpException('FTP NAK during ReadFile', errorCode);
      }

      if (response.data.isEmpty) {
        break;
      }

      final copySize = response.size > (fileSize - offset)
          ? (fileSize - offset)
          : response.size;
      if (copySize > 0) {
        result.setRange(offset, offset + copySize, response.data);
        offset += copySize;
      }
      onProgress?.call(offset, fileSize);

      if (offset >= fileSize || copySize == 0) {
        break;
      }
    }

    return Uint8List.fromList(result.sublist(startOffset, offset));
  }

  /// 精确读取一段区间（用于补洞）。
  ///
  /// 只读 [length] 字节，不读到文件尾 —— burst 中断后通常只缺几百字节，
  /// 按洞补比"从洞读到 EOF"快一个数量级。
  Future<Uint8List?> readRange({
    required int offset,
    required int length,
    required int session,
    int chunkSize = 239,
    Duration? requestTimeout,
    // 补洞也要受整包时限约束：链路静默时，一个洞的 3 次重试
    // （3×3s）就能把最后的预算全部吃掉。
    DateTime? deadline,
  }) async {
    if (length <= 0) return Uint8List(0);
    final out = Uint8List(length);
    final timeout = requestTimeout ?? const Duration(seconds: 3);
    // 关键（MAVSDK is_refused_short_read）：@PARAM/param.pck 这类虚拟文件
    // 在首次 ReadFile/BurstRead 时锁死 size，后续任何**变小**的读一律
    // NAK(FAIL_ERRNO=2)。旧实现用 min(chunk, 剩余长度)，补最后一个洞时
    // 必然变小 → NAK → 误判成"虚拟文件不支持随机读" → 整包重来。
    // 正确做法：每次都请求固定 chunk，读回来的数据按需要的长度截取。
    // 越界部分飞控会以 EOF 截断，不会写坏洞后面的数据。
    final want = chunkSize.clamp(1, 239);
    var done = 0;
    while (done < length) {
      _checkStop(deadline, 'readRange @${offset + done}');
      final left = _remainingUntil(deadline);
      final reqTimeout = left != null && left < timeout ? left : timeout;
      _FtpResponse rsp;
      var a = 0;
      var shortReadRefused = false;
      while (true) {
        a++;
        try {
          rsp = await _sendFtpRequest(
            opcode: _FtpOpcode.kCmdReadFile,
            offset: offset + done,
            session: session,
            size: want,
            timeout: reqTimeout,
          );
          break;
        } on _FtpException catch (e) {
          // 兜底：万一飞控端锁的 size 比我们要的小，改用更小的固定 size 重试。
          // 注意这是"整段统一"的 fallback，不是每次 min —— 避免反复触发 NAK。
          if (e.errorCode == _FtpErrorCode.kErrFailErrno &&
              !shortReadRefused && want > 1) {
            shortReadRefused = true;
            debugPrint('⚠️ [MAVFtp] readRange size=$want 被拒(errno=2)，'
                '改用 80B 固定 size 重试');
            return readRange(
              offset: offset,
              length: length,
              session: session,
              chunkSize: math.min(want, 80),
              requestTimeout: timeout,
              deadline: deadline,
            );
          }
          final leftAfter = _remainingUntil(deadline);
          if (a >= 3 ||
              (leftAfter != null && leftAfter <= Duration.zero)) {
            rethrow;
          }
          await Future<void>.delayed(Duration(milliseconds: 80 * a));
        } catch (e) {
          final leftAfter = _remainingUntil(deadline);
          if (a >= 3 ||
              (leftAfter != null && leftAfter <= Duration.zero)) {
            rethrow;
          }
          await Future<void>.delayed(Duration(milliseconds: 80 * a));
        }
      }
      if (rsp.opcode == _FtpOpcode.kRspNak) {
        final code = rsp.data.isNotEmpty ? rsp.data.first : 0;
        if (code == _FtpErrorCode.kErrEOF) break;
        throw _FtpException('FTP NAK during readRange', code);
      }
      if (rsp.data.isEmpty) break;
      final n = math.min(rsp.data.length, length - done);
      out.setRange(done, done + n, rsp.data);
      done += n;
    }
    return done == 0 ? null : Uint8List.fromList(out.sublist(0, done));
  }

  /// 流水线顺序读取：同时挂 [window] 个 ReadFile 请求，按 seq 匹配响应。
  ///
  /// 为什么比 burst 稳：burst 是让飞控一口气猛推，而 ArduPilot 的
  /// `BurstReadFile` 一次请求会**试图推完整份文件**（`transfer_size=2000`），
  /// 且限速公式 `burst_delay_ms = 3000 * pkt_size / bw` 用的是 **UART 带宽**
  /// 而不是 BLE 有效吞吐。模块接 SERIAL6 115200 时按 3.84KB/s 猛推，而
  /// iOS 的 BLE 实际只有 1~2KB/s，差值全部堆在模块 UART 缓冲里 —— 约 2 秒
  /// 填满，飞控 `push_reply` 失败直接 break 且不发 burst_complete，本轮就断
  /// 在 3KB 左右（现场表现：参数文件加载到 20~30% 失败）。
  ///
  /// 流水线反过来：一次只让飞控回 [chunkSize] 字节，靠同时挂多个请求堆吞吐，
  /// 在途数据最多 `window * chunkSize`，永远不会压满模块缓冲，也不会产生
  /// 需要"补"的洞。单包失败只重发这一包，进度绝不回退。
  ///
  /// ## 三个必须遵守的飞控约束（读 AP_Filesystem_Param.cpp 得到）
  ///
  /// 1. **同一 session 内首个 read 的 count 会锁死**，后续任何不同值都会
  ///    `EINVAL` → NAK(FailErrno=2)。所以这里每个请求都用固定 [chunkSize]，
  ///    绝不因为"剩余不足一块"而缩小 —— 越界由飞控回 EOF 截断。
  /// 2. `lseek` 支持 SEEK_SET，但**游标只能向前 seek**：往回读会返回 0，
  ///    FTP 层当成 EOF。所以 [window] 必须保证请求严格递增 —— 客户端节奏
  ///    场景下传 1（并发请求的到达顺序没有保证，乱序就是往回读）。
  /// 3. 重试同一 offset 只对"请求丢了"有效；"响应丢了"时飞控游标已前进，
  ///    重试会得到 EOF。这种 EOF 由 [_FtpSessionDesyncException] 识别，
  ///    交给外层重开 session，而不是静默截断。
  Future<Uint8List> readFilePipelined({
    required int fileSize,
    required int session,
    int chunkSize = 239,
    int window = 4,
    Duration? requestTimeout,
    DateTime? deadline,
    // 单块最多发几次。BLE 上"响应丢了"重试也拿不到（见约束 3），
    // 3 次只是白等三个超时，所以默认 2。
    int attemptsPerBlock = 2,
    void Function(int current, int total)? onProgress,
  }) async {
    if (fileSize <= 0) return Uint8List(0);
    final startedAt = DateTime.now();
    final buf = Uint8List(fileSize);
    final got = Uint8List(fileSize);
    var received = 0;
    final timeout = requestTimeout ?? _readFileTimeout;
    // 飞控明确回 EOF 的位置（真实长度可能远小于 Open 报的 size）：
    // param.pck 的 stat 是 13188，真实只有 11611。
    var eofAt = fileSize;

    var offset = 0;
    var rounds = 0;
    while (offset < fileSize && offset < eofAt && rounds < 8192) {
      rounds++;
      _checkStop(deadline, '流水线读取 @$offset/$fileSize');
      final batch = <Future<void>>[];
      for (var i = 0; i < window && offset < fileSize && offset < eofAt; i++) {
        final ofs = offset;
        // 固定步长：即使最后一块不足 chunkSize 也照发，让飞控用 EOF 收尾。
        offset += chunkSize;
        batch.add(() async {
          var attempt = 0;
          // 这一块是否已经失败过一次。用来识别「会话错位」：
          // 请求超时后飞控可能已经把数据读走（游标已前进），此时再读同一
          // offset 会被 `AP_Filesystem_Param` 当成往回读 → 回 EOF。
          // 合法的文件尾只会在**第一次**请求就回 EOF，不会在重试之后才回。
          var failedBefore = false;
          while (true) {
            attempt++;
            _checkStop(deadline, '流水线包 @$ofs');
            try {
              final rsp = await _sendFtpRequest(
                opcode: _FtpOpcode.kCmdReadFile,
                offset: ofs,
                session: session,
                size: chunkSize,
                timeout: timeout,
              );
              if (rsp.opcode == _FtpOpcode.kRspNak) {
                final code = rsp.data.isNotEmpty ? rsp.data.first : 0;
                if (code == _FtpErrorCode.kErrEOF) {
                  if (failedBefore) {
                    // 重试后拿到 EOF = 游标已经越过 ofs（数据被飞控读走、
                    // 响应丢了）。这里不能当成文件尾：静默截断会把半包
                    // 参数缓存下来，解码失败后才回退逐条，用户看到的是
                    // 「卡在某个百分比」。直接判失败让外层重开 session。
                    throw _FtpSessionDesyncException(ofs);
                  }
                  if (ofs < eofAt) eofAt = ofs;
                  return;
                }
                throw _FtpException('FTP ReadFile NAK', code);
              }
              if (rsp.data.isEmpty) return;
              // 诊断日志：记录每块的 seq/offset/实际数据长度，定位「读到某块后
              // 飞控不回」的真实原因（seq 错位 / 数据跨块 / 链路中断）。
              // 仅 debug 输出，release 拉参每块都打日志会有可观开销。
              if (kDebugMode) {
                debugPrint('🔬 [MAVFtp-Diag] block ofs=$ofs rspSeq=${rsp.seqNumber} '
                    'rspOffset=${rsp.offset} dataLen=${rsp.data.length} '
                    'size=${rsp.size} try=$attempt');
              }
              final n = math.min(rsp.data.length, fileSize - rsp.offset);
              if (n <= 0) return;
              buf.setRange(rsp.offset, rsp.offset + n, rsp.data);
              for (var k = 0; k < n; k++) {
                final pos = rsp.offset + k;
                if (got[pos] == 0) {
                  got[pos] = 1;
                  received++;
                }
              }
              onProgress?.call(received, fileSize);
              return;
            } catch (e) {
              if (e is _FtpDeadlineException) rethrow;
              if (e is _FtpSessionDesyncException) rethrow;
              if (attempt >= attemptsPerBlock) rethrow;
              failedBefore = true;
              debugPrint('↩️ [MAVFtp] 流水线 offset=$ofs 失败（$e），'
                  '重试 $attempt/$attemptsPerBlock');
              await Future<void>.delayed(Duration(milliseconds: 80 * attempt));
            }
          }
        }());
      }
      if (batch.isEmpty) break;
      await Future.wait(batch);
    }

    // 真实结尾 = min(EOF, 第一个洞)。EOF 之后必然是空洞，不能算失败。
    var end = math.min(eofAt, fileSize);
    for (var i = 0; i < end; i++) {
      if (got[i] == 0) {
        end = i;
        break;
      }
    }
    final out = Uint8List.fromList(buf.sublist(0, end));
    final elapsedMs = DateTime.now().difference(startedAt).inMilliseconds;
    debugPrint('📥 [MAVFtp] 流水线读取完成: ${out.length}/$fileSize '
        '（$rounds 批 × 窗口 $window × ${chunkSize}B，'
        '耗时 ${elapsedMs}ms，'
        '均 ${rounds == 0 ? 0 : (elapsedMs / rounds).round()}ms/批）');
    return out;
  }

  /// 客户端节奏的顺序读，支持响应丢失后「重开 session + 从断点续传」。
  ///
  /// 2026-12-18 真机现场（H743 Basic-ble）：BLE 用 burst 猛推会打满模块
  /// UART→BLE 缓冲（推到 80% 左右丢包后彻底不推进）；改用客户端一次只要
  /// 一块后，剩下的敌人是「单块响应丢失」：
  ///
  /// - `@PARAM/param.pck` 是虚拟文件，`AP_Filesystem_Param` 的 token 游标
  ///   只能向前；响应丢了但飞控已经把这块读走，重试同一 offset 会 NAK(EOF)，
  ///   即 [_FtpSessionDesyncException]。
  /// - 旧实现把这种错位抛给外层，外层从 0 重下一整份；H743 的包更大，
  ///   45s 预算里重下往往来不及，于是回退逐条。
  ///
  /// 这里在**同一 session 周期内**自愈：ResetSessions + 重新 Open 后，
  /// 直接从丢块的 offset 继续读（新 session 的游标从头开始，lseek 向前跳过
  /// 已收前缀是合法的，前缀不需要重传）。`chunkSize` 在每次重开时保持
  /// 不变，避免同一 session 内 size 变化被 NAK(FailErrno=2)。
  Future<Uint8List> readFilePaced({
    required String filePath,
    required int fileSize,
    required int session,
    int chunkSize = 239,
    Duration? requestTimeout,
    Duration? openTimeout,
    DateTime? deadline,
    int attemptsPerBlock = 2,
    int maxReopens = 4,
    void Function(int current, int total)? onProgress,
  }) async {
    if (fileSize <= 0) return Uint8List(0);
    final startedAt = DateTime.now();
    final buf = Uint8List(fileSize);
    final got = Uint8List(fileSize);
    var received = 0;
    final timeout = requestTimeout ?? _readFileTimeout;
    var eofAt = fileSize;
    var activeSession = session;
    var offset = 0;
    var reopens = 0;
    var blocks = 0;

    while (offset < fileSize && offset < eofAt) {
      _checkStop(deadline, '顺序读取 @$offset/$fileSize');
      final ofs = offset;
      var attempt = 0;
      var failedBefore = false;
      Object? failure;
      var blockDone = false;

      while (!blockDone) {
        attempt++;
        _checkStop(deadline, '顺序包 @$ofs');
        try {
          final rsp = await _sendFtpRequest(
            opcode: _FtpOpcode.kCmdReadFile,
            offset: ofs,
            session: activeSession,
            size: chunkSize,
            timeout: timeout,
          );
          if (rsp.opcode == _FtpOpcode.kRspNak) {
            final code = rsp.data.isNotEmpty ? rsp.data.first : 0;
            if (code == _FtpErrorCode.kErrEOF) {
              if (failedBefore) {
                // 重试拿 EOF：游标已被推进（响应丢了）→ 交给下面重开续传。
                failure = _FtpSessionDesyncException(ofs);
                break;
              }
              eofAt = math.min(eofAt, ofs);
              blockDone = true;
              break;
            }
            failure = _FtpException('FTP ReadFile NAK', code);
          } else if (rsp.data.isEmpty) {
            eofAt = math.min(eofAt, ofs);
            blockDone = true;
            break;
          } else {
            final n = math.min(rsp.data.length, fileSize - rsp.offset);
            if (n <= 0) {
              eofAt = math.min(eofAt, ofs);
              blockDone = true;
              break;
            }
            buf.setRange(rsp.offset, rsp.offset + n, rsp.data);
            for (var k = 0; k < n; k++) {
              final pos = rsp.offset + k;
              if (got[pos] == 0) {
                got[pos] = 1;
                received++;
              }
            }
            offset = rsp.offset + n;
            blocks++;
            onProgress?.call(received, fileSize);
            blockDone = true;
            break;
          }
        } on _FtpDeadlineException {
          rethrow;
        } on _FtpAbortedException {
          rethrow;
        } catch (e) {
          failure = e;
          if (e is _FtpSessionDesyncException) break;
        }

        // 可重试失败（超时/NAK/链路抖动）：先原 offset 重试；
        // 请求丢了时重试直接成功，省掉一次 3~6s 的 param.pck Open。
        if (attempt >= attemptsPerBlock) break;
        failedBefore = true;
        debugPrint('↩️ [MAVFtp] 顺序读 offset=$ofs 失败（$failure），'
            '重试 $attempt/$attemptsPerBlock');
        await Future<void>.delayed(Duration(milliseconds: 80 * attempt));
      }

      if (blockDone) continue;
      if (offset >= eofAt) break;
      if (reopens >= maxReopens) {
        throw failure ?? StateError('顺序读失败 @$ofs');
      }
      reopens++;
      debugPrint('♻️ [MAVFtp] 顺序读 @$ofs 失败（$failure），'
          '重开 session 从断点续传（$reopens/$maxReopens，已收 $received/$fileSize）');
      // 重开本身也可能丢包（Reset 回包丢失无所谓，Open 要重试一次），
      // 不能因为一次 Open 抖动就把前面已收的几十 KB 丢掉重来。
      var openedOk = false;
      for (var openTry = 0; openTry < 2 && !openedOk; openTry++) {
        _checkStop(deadline, '重开 session 前');
        try {
          try {
            await resetSessions(timeout: const Duration(milliseconds: 300));
          } catch (_) {}
          final reopened = await openFileRO(
            filePath,
            timeout: openTimeout ?? requestTimeout,
          );
          if (reopened.fileSize <= 0) {
            throw StateError('reopen param.pck returned size 0');
          }
          activeSession = reopened.session;
          openedOk = true;
          debugPrint('♻️ [MAVFtp] 新 session=${reopened.session}，'
              '继续从 @$ofs 读（已收 $received 字节不重传）');
        } catch (e) {
          if (e is _FtpDeadlineException || e is _FtpAbortedException) rethrow;
          debugPrint('⚠️ [MAVFtp] 重开 session 失败（第 ${openTry + 1}/2 次）: $e');
          if (openTry + 1 < 2) {
            await Future<void>.delayed(const Duration(milliseconds: 200));
          }
        }
      }
      if (!openedOk) {
        throw failure ?? StateError('重开 session 失败 @$ofs');
      }
    }

    var end = math.min(eofAt, fileSize);
    // 防御：只返回连续前缀，避免把带洞的 buffer 当成功结果。
    for (var i = 0; i < end; i++) {
      if (got[i] == 0) {
        end = i;
        break;
      }
    }
    final out = Uint8List.fromList(buf.sublist(0, end));
    final elapsedMs = DateTime.now().difference(startedAt).inMilliseconds;
    debugPrint('📥 [MAVFtp] 顺序读完成: ${out.length}/$fileSize '
        '（${blocks}块×${chunkSize}B，重开 $reopens 次，耗时 ${elapsedMs}ms）');
    return out;
  }

  /// Mission Planner-style burst download. Missing or out-of-order blocks are
  /// repaired with ordinary ReadFile requests before returning.
  /// 从 [offset] 读一包，判断是 EOF 还是拿到了数据。
  /// 用于 tailGapOnly 时确认文件真实结尾，而不是靠"尾部全空"猜。
  Future<({bool eof, int end, Uint8List? data})?> _probeEof({
    required int offset,
    required int session,
    required int readSize,
    required Duration timeout,
  }) async {
    try {
      final rsp = await _sendFtpRequest(
        opcode: _FtpOpcode.kCmdReadFile,
        offset: offset,
        session: session,
        size: readSize.clamp(1, 239), // 固定 size，不能缩小（锁死 size）
        timeout: timeout,
      );
      if (rsp.opcode == _FtpOpcode.kRspNak) {
        final code = rsp.data.isNotEmpty ? rsp.data.first : 0;
        if (code == _FtpErrorCode.kErrEOF) {
          return (eof: true, end: offset, data: null);
        }
        return null;
      }
      return (eof: false, end: offset + rsp.data.length, data: rsp.data);
    } catch (_) {
      return null; // 探测失败：调用方按前缀收尾
    }
  }

  Future<Uint8List> readFileBurst({
    required int fileSize,
    required int session,
    // 239 = MAVFTP 单包数据上限（251 字节载荷 - 12 字节 FTP 头）。
    // 实测（test/ble_param_load_sim_test.dart）：40KB 在 7.5ms 连接间隔、
    // 每事件 1 包的空口模型下，110B/包 需 3.11s，239B/包 只需 1.43s。
    int readSize = 239,
    Duration? requestTimeout,
    Duration? burstTimeout,
    // 虚拟文件（@ 开头）只能顺序读，缺洞不能拿 ReadFile 补。
    bool virtualFile = false,
    // 中断时把「缺口清单」交出去，调用方按洞精确补，避免重读整段。
    void Function(List<({int offset, int length})> gaps)? onGaps,
    void Function(int current, int total)? onProgress,
    // 整次读取的硬截止时间（含每轮等待）。到点立刻抛异常收口。
    // 没有它时最坏是 256 轮 × 每轮 6s ≈ 25 分钟，界面就停在一个
    // 百分比上不动（客户反馈的「参数读取卡住」就是这个）。
    DateTime? deadline,
    // 本轮「零响应」判死时限；null = 只靠常规轮级超时。
    Duration? firstResponseTimeout,
  }) async {
    final state = _BurstReadState(fileSize: fileSize, onProgress: onProgress);
    _burstReadState?.cancel(StateError('Superseded by a new burst read'));
    _burstReadState = state;

    final perRoundTimeout = burstTimeout ??
        (requestTimeout == null ? _readFileTimeout : _defaultBurstTimeout);
    final zeroResponseLimit = firstResponseTimeout ?? _firstResponseTimeout;

    var burstOffset = -1;
    var rounds = 0;
    var stagnant = 0;
    // 尾部洞只认一次 EOF：虚拟文件末尾没有 padding，最后一个 1~N 字节的洞
    // 很可能只是最后一包丢了（实测 param.pck 11611 字节，偶尔只到 11610，
    // 少的那 1 字节是最后一个参数的值 → 解码直接报错 → 回退 20 秒逐条读）。
    // 所以先重开一轮 burst 从洞位置再要一次，确实拿不到才认文件结束。
    var tailProbed = false;
    // 飞控明确回过 NAK(EOF) 时，真实文件长度已确定；把 eofAt 之后的
    // "洞"视为文件外，不再尝试读取（否则会永远停在尾部洞上）。
    int? eofLimit;
    // 模块的 UART→BLE 桥只有约 2KB/s，飞控用 239B/包猛推时每轮必丢。
    // 丢一个包就要从洞重发整段（虚拟文件不能随机读），实测重传 2.5 倍。
    // 包小一点、飞控自己就发得慢，反而一轮能推完。
    var effectiveSize = readSize;
    var lastReceived = 0;
    try {
      // ArduPilot 的 FTP 是分段推送：一段结束给 burst_complete，客户端要带
      // 新 offset 再发 BurstReadFile。而且**任何中间丢包也必须用 burst 补**：
      // param.pck / @SYS/* 都是虚拟文件，ReadFile 随机读一律 NAK(errorCode=2)。
      // 旧实现从"本轮推进到的位置"续传，一旦出现中间洞就 break 去 ReadFile
      // 补洞 → NAK → 整包作废 → 外层重来。这就是"循环读第三次才成功"。
      // 现在每轮都从「最早的洞」重开 burst，让飞控顺序推，天然自愈。
      while (rounds < 256) {
        _checkStop(deadline, 'burst 第 ${rounds + 1} 轮开始前');
        // 一旦收到 EOF，把 eofAt 之后当作文件外：只找范围是 [0, eofAt) 的洞。
        eofLimit ??= state.eofAt;
        int? missing = state.firstMissingOffset;
        if (missing != null && eofLimit != null && missing >= eofLimit) {
          missing = null;
        }
        if (missing == null) break; // 全部拿到（或剩下的都在 EOF 之后）
        if (state.tailGapOnly ||
            (eofLimit != null && missing >= eofLimit - readSize)) {
          if (tailProbed) break; // 只剩尾部且已重试过一次
          tailProbed = true;
          stagnant = 0;
        }
        if (missing == burstOffset) {
          stagnant++;
          if (stagnant >= 2) {
            // 连续两轮原地踏步：对端不再推进，交给外层重试（会重新 Reset+Open）
            throw _FtpException(
              'FTP burst 停滞在 offset $missing/$fileSize',
              _FtpErrorCode.kErrFail,
            );
          }
        } else {
          stagnant = 0;
        }
        burstOffset = missing;
        rounds++;
        state.beginRound();
        // MAVSDK：跳过上一轮 burst 占用的 seq 区间。否则新请求的 seq
        // 落在服务端缓存区间内，会收到上一轮最后响应的重播 → 停滞。
        if (state.lastResponseSeq > 0) {
          _sequenceNumber = state.lastResponseSeq % 65536;
        }
        final sequence = _getNextSequence();
        final payload = _buildFtpPayload(
          opcode: _FtpOpcode.kCmdBurstReadFile,
          seqNumber: sequence,
          session: session,
          offset: burstOffset,
          size: effectiveSize,
        );
        await _sendPayload(payload, sequence);
        // 每轮等待不能超过剩余时限，否则「最后一轮」白等一整个 perRoundTimeout，
        // 总时长就会超出调用方给的总预算。
        final left = _remainingUntil(deadline);
        final roundTimeout =
            left != null && left < perRoundTimeout ? left : perRoundTimeout;
        // 本轮零响应判死时限不越过整轮超时（剩余预算更小时还要再收窄）。
        final zeroResponse =
            zeroResponseLimit < roundTimeout ? zeroResponseLimit : roundTimeout;
        await state
            .waitForRound(zeroResponseTimeout: zeroResponse)
            .timeout(
              roundTimeout,
              onTimeout: () => throw TimeoutException(
                'FTP burst read timed out at offset $burstOffset',
              ),
            );
        final advanced = state.receivedCount - lastReceived;
        lastReceived = state.receivedCount;
        debugPrint('📥 [MAVFtp] burst 第 $rounds 轮 @$burstOffset '
            '(${effectiveSize}B/包) → ${state.receivedCount}/$fileSize'
            '（本轮 +$advanced）');
        // 不降包大小：param.pck 锁死首次 read size，降 size 后所有
        // ReadFile 补洞会 NAK(errno=2)。丢包靠"从最早的洞重开 burst"
        // 自愈（配合上面的 seq 推进），不需要改 size。
      }
    } on Object catch (e) {
      // 时限已到：不允许再「返回半包让上层补洞」。补洞、重开、重读全都是
      // 继续占用链路，只会把"卡住"再延长几十秒。直接抛给 getFile 收口。
      if (e is _FtpDeadlineException) rethrow;
      final left = _remainingUntil(deadline);
      if (left != null && left <= Duration.zero) {
        throw _FtpDeadlineException('burst 中断且已到时限（$e）');
      }
      // burst 半途断开（NAK 或整轮超时）：虚拟文件已经把前面的数据拿到了，
      // 不能因为尾巴失败就把整包丢掉 —— 交给上层用 ReadFile 从断点补齐，
      // 这也是"不再从头重来"的关键。
      if (virtualFile && state.receivedCount > 0) {
        final g = state.gaps;
        debugPrint('⚠️ [MAVFtp] burst 中断（$e），已收 '
            '${state.receivedCount}/$fileSize，缺口 ${g.length} 段'
            '${_isZeroResponseStall(e) ? '（零响应，链路已静默）' : ''}');
        onGaps?.call(g);
        // 返回「含洞的完整 buffer」而不是连续前缀：调用方拿 gaps 精确补洞，
        // 洞后面已经收到的数据不必重读（那是几秒的差别）。
        return state.bytes;
      } else {
        rethrow;
      }
    } finally {
      if (identical(_burstReadState, state)) {
        _burstReadState = null;
      }
    }

    final tailGap = state.firstMissingOffset;
    final eof = state.eofAt ?? eofLimit;

    // MAVSDK PR #3141：真实长度以 NAK(EOF) 为准，Open 的 size 只是估计值。
    // 收到过 EOF → 直接按 EOF 位置截断，不再"猜尾部空洞"。
    if (eof != null) {
      final end = math.min(eof, state.bytes.length);
      debugPrint('ℹ️ [MAVFtp] 按 NAK(EOF) 确定真实长度: '
          '$end/$fileSize 字节');
      return Uint8List.fromList(state.bytes.sublist(0, end));
    }

    if (tailGap != null && state.tailGapOnly) {
      // 没收到明确 EOF，但只剩尾部洞。主动探测一次：从洞位置 ReadFile，
      // 若 NAK(EOF) 才确认结尾；若拿到数据说明是丢包，继续补（不在这里猜）。
      final probe = await _probeEof(
        offset: tailGap,
        session: session,
        readSize: readSize,
        timeout: requestTimeout ?? _readFileTimeout,
      );
      if (probe != null) {
        if (probe.eof) {
          debugPrint('ℹ️ [MAVFtp] ReadFile 探测确认 EOF @${probe.end}: '
              '${probe.end}/$fileSize 字节');
          return Uint8List.fromList(state.bytes.sublist(0, probe.end));
        }
        if (probe.data != null && probe.data!.isNotEmpty) {
          state.acceptRead(_FtpResponse(
            seqNumber: 0, session: session, opcode: 128, reqOpcode: 5,
            size: probe.data!.length, offset: tailGap,
            burstComplete: 0, data: probe.data!,
          ));
        }
      }
      final prefix = state.contiguousBytes();
      debugPrint('ℹ️ [MAVFtp] 尾部洞探测后收尾: '
          '${prefix.length}/$fileSize 字节');
      return prefix;
    }

    // 虚拟文件（@PARAM/…、@SYS/…）：burst 推不动且无 EOF 信号时，
    // 用固定 size 顺序 ReadFile 补齐中间的洞（不是按洞长缩小）。
    if (virtualFile) {
      final prefix = state.contiguousBytes();
      debugPrint('ℹ️ [MAVFtp] 虚拟文件 burst 结束后返回前缀: '
          '${prefix.length}/$fileSize 字节');
      return prefix;
    }

    while (true) {
      final missingOffset = state.firstMissingOffset;
      if (missingOffset == null) break;
      // 同样不能按洞长缩小 size —— param.pck 锁死 size，缩小就 NAK。
      final want = readSize.clamp(1, 239);
      final response = await _sendFtpRequest(
        opcode: _FtpOpcode.kCmdReadFile,
        offset: missingOffset,
        session: session,
        size: want,
        timeout: requestTimeout ?? _readFileTimeout,
      );
      if (response.opcode == _FtpOpcode.kRspNak) {
        final errorCode = response.data.isNotEmpty ? response.data[0] : 0;
        // @SYS 文件的 Open 大小经常是占位值（例如 100000）。读到 EOF 就是文件结尾，
        // 不能把 NAK 的 1 字节错误码写进空洞，否则会在同一偏移上死循环。
        if (errorCode == _FtpErrorCode.kErrEOF) {
          return state.contiguousBytes();
        }
        throw _FtpException('FTP NAK during burst repair', errorCode);
      }
      if (response.data.isEmpty) {
        throw StateError(
          'FTP returned no data for missing offset $missingOffset',
        );
      }
      state.acceptRead(response);
    }
    return state.bytes;
  }

  /// 完整流程：ResetSessions → OpenFileRO → ReadFile
  ///
  /// 整个传输走 [MavlinkFtpTransferGuard.run] 排队：飞控端的 FTP 会话表和
  /// seq 都是全局资源，两路并发（参数包 + uarts.txt）会互相覆盖会话，
  /// 表现是前两次下载莫名失败、第三次才成。
  Future<Uint8List?> getFile(
    String filePath, {
    void Function(String message, int progress)? onProgress,
    int maxAttempts = 2,
    Duration? requestTimeout,
    Duration? burstTimeout,
    int readSize = 239,
    Duration? openTimeout,
    // 整次下载（含重试、补洞）的硬截止时间，来自调用方的链路预算。
    // 到点立刻返回 null，让上层去走逐条兜底，而不是无限期磨在同一个百分比。
    DateTime? deadline,
    // 虚拟文件（@PARAM/param.pck）改用客户端节奏顺序读：一次只让飞控回一块，
    // 从根本上避免 burst 把 BLE 模块缓冲压满。见 [readFilePaced]。
    bool pipelined = false,
    int pipelinedWindow = 4,
    // 收到任何 FTP 响应时回调（不区分数据/NAK/EOF），供上层看门狗判断
    // 「链路是否还活着」，避免协议自愈期间被当成进度停滞。
    void Function()? onActivity,
  }) {
    return MavlinkFtpTransferGuard.run(
      () => _getFileUnlocked(
        filePath,
        onProgress: onProgress,
        maxAttempts: maxAttempts,
        requestTimeout: requestTimeout,
        burstTimeout: burstTimeout,
        readSize: readSize,
        openTimeout: openTimeout,
        deadline: deadline,
        pipelined: pipelined,
        pipelinedWindow: pipelinedWindow,
        onActivity: onActivity,
      ),
    );
  }

  Future<Uint8List?> _getFileUnlocked(
    String filePath, {
    void Function(String message, int progress)? onProgress,
    int maxAttempts = 2,
    Duration? requestTimeout,
    Duration? burstTimeout,
    int readSize = 239,
    Duration? openTimeout,
    DateTime? deadline,
    bool pipelined = false,
    int pipelinedWindow = 4,
    void Function()? onActivity,
  }) async {
    // 每次新的下载都从「未中止」开始：上层看门狗的中止只对当前这一次生效。
    _abortRequested = false;
    _activityListener = onActivity;
    Object? lastError;
    try {
      for (var attempt = 1; attempt <= maxAttempts; attempt++) {
        try {
          _checkStop(deadline, 'GetFile attempt=$attempt 开始前');
          // ResetSessions 必须发，但**不能等它的响应**。
          //
          // 实测（AET-405A-ble + ArduRover 4.6）：Reset 的回包永远不来
          // （飞控端 FTP 刚被唤醒，响应被丢），但请求本身会让 FTP 服务开始
          // 工作；不发 Reset 直接 Open，Open 会挂满超时。
          // 所以给它一个刚够到达飞控的超时（150ms），响应丢了也无所谓，
          // 后面的 Open 会排在它之后被处理。
          // Reset 必须重试：BLE 链路对 FTP 的首帧丢包率很高，只发一次时
          // 实测经常「零回包」，后面的 Open 也一起石沉大海，表现就是
          // 「参数加载失败 → 回退逐条」。重发 2 次能稳定拿到回包。
          // 2026-12-05 真机日志：400ms 太短，飞控 Reset 响应常在 400~600ms
          // 才到，两次请求都"超时"后其迟到响应在流水线读的中途到达，
          // 与 ReadFile 的 seq 交错 → 后续包匹配混乱/超时。放宽到 1500ms
          // 让 Reset 响应在正常窗口内被消费，避免迟到响应污染会话。
          var resetOk = false;
          for (var i = 0; i < 2 && !resetOk; i++) {
            resetOk = await resetSessions(
              timeout: const Duration(milliseconds: 1500),
            );
            if (!resetOk) {
              debugPrint('🔁 [MAVFtp] ResetSessions 未回包，重试 ${i + 1}/2');
              await Future<void>.delayed(const Duration(milliseconds: 120));
            }
          }

          onProgress?.call('Opening file $filePath', -1);
          // 虚拟文件（@PARAM/param.pck）的 Open 会触发飞控现场生成整包，
          // F405 上 1099 个参数要 3~6 秒；BLE 链路再叠加往返延迟，
          // 沿用 3 秒会稳定超时（表现就是"每次参数都失败回退"）。
          final opened = await openFileRO(
            filePath,
            timeout: openTimeout ?? requestTimeout,
          );
          if (opened.fileSize <= 0) {
            // 飞控忙/会话被抢时 Open 会回一个 0 大小。直接 return null 会让
            // 整次下载悄无声息地失败，这里抛出去交给外层重试。
            throw StateError('FTP open 返回大小 0: $filePath');
          }

          onProgress?.call('Reading file $filePath', 0);
          // uarts.txt 很小。Burst 在丢包时会用全 0 缓冲区“成功”返回，
          // 解析端会当成没读到，界面就一直显示占位 UARTn。小文件直接 ReadFile。
          Uint8List data;
          // @SYS/uarts.txt 的 stat 大小是占位值 100000，不是真实长度。
          // 走 Burst 会在 EOF 处补洞失败，串口页就一直用占位名 UART1。
          if (filePath.startsWith('@SYS/') || opened.fileSize <= 4096) {
            data = await readFile(
              fileSize: opened.fileSize,
              session: opened.session,
              deadline: deadline,
              onProgress: (current, total) {
                final progress = (current * 100 / total).round();
                onProgress?.call('Reading $filePath', progress);
              },
            );
          } else {
            // @PARAM/param.pck、@SYS/* 都是虚拟文件：只能顺序 burst，
            // ReadFile 随机读会 NAK。这类文件 burst 失败就该交给外层重试，
            // 不要退回「80 字节一块」的逐块读取 —— 12KB 要 130+ 次往返，
            // 在 BLE 上是分钟级，还会把模块缓冲拖垮。
            final isVirtual = filePath.startsWith('@');
            if (isVirtual && pipelined) {
              // 客户端节奏顺序读（2026-12-18 起所有 BLE 都走这里）：
              //
              // 1) iOS：远端不会 burst 猛推，避免把模块 UART→BLE 缓冲打满
              //    （旧文档：burst 字节速率 ≈ 串口带宽 1/3，iOS 排水只有
              //    1~2KB/s，20~30% 必断）。
              // 2) 安卓/Windows：同样容易撞模块缓冲（H743 现场推到 80% 左右
              //    停住，48B burst 也救不了），统一改客户端「要一块、收一块」。
              // 3) 单块响应丢失时不再整包从 0 重下：Reset+Open 后直接从
              //    丢块 offset 续传（[readFilePaced]）。
              final effectiveWindow = pipelinedWindow.clamp(1, 16).toInt();
              debugPrint('🚀 [参数列表-MAVFTP] 顺序读（客户端节奏）：'
                  '${readSize}B/块，窗口 $effectiveWindow（第 $attempt 次尝试）');
              data = await readFilePaced(
                filePath: filePath,
                fileSize: opened.fileSize,
                session: opened.session,
                chunkSize: readSize,
                requestTimeout: requestTimeout,
                openTimeout: openTimeout ?? requestTimeout,
                deadline: deadline,
                onProgress: (current, total) {
                  final progress = (current * 100 / total).round();
                  onProgress?.call('Reading $filePath', progress);
                },
              );
              if (data.isEmpty) {
                throw StateError('pipelined payload empty');
              }
            } else if (isVirtual) {
              // 虚拟文件（@PARAM/param.pck、@SYS/*）：burst 拿大头 + 按洞精补。
              //
              // 这台模块的 UART→BLE 桥缓冲约 9KB：burst 累计到 8.5~9.4KB
              // 必丢一个包，虚拟文件又不能随机读，旧实现只能把整段重发。
              // 现在的做法是：burst 中断时把「缺口清单」交出来，只补缺的
              // 那几百字节，洞后面已收到的数据一个字都不重读。
              var gaps = <({int offset, int length})>[];
              // 尾部缺口补齐后的真实结尾（-1 = 没补过）
              var repairedEnd = -1;
              data = await readFileBurst(
                fileSize: opened.fileSize,
                session: opened.session,
                readSize: readSize,
                requestTimeout: requestTimeout,
                burstTimeout: burstTimeout,
                virtualFile: true,
                deadline: deadline,
                onGaps: (g) => gaps = g,
                onProgress: (current, total) {
                  final progress = (current * 100 / total).round();
                  onProgress?.call('Reading $filePath', progress);
                },
              );
              if (data.isEmpty) {
                throw StateError('burst payload empty');
              }

              // 补洞：MAVSDK 验证过虚拟文件（param.pck）支持随机读，
              // 前提是 size 与首次读一致（坑1已修：readRange 固定 size）。
              // 旧结论"虚拟文件不能随机读"其实是 size 变小导致的 NAK。
              // size 必须传 readSize（与 burst 一致），不能默认 239。
              if (gaps.isNotEmpty) {
                // 中间的洞才补；尾部大洞是估计值与真实长度的差异，
                // 交给下面的裁剪切掉。
                final innerGaps = gaps
                    .where((g) => g.offset + g.length < opened.fileSize - 8)
                    .toList();
                if (innerGaps.isNotEmpty) {
                  // 时限已到就别补洞了：Reset+Open+逐段 ReadFile 又是一轮
                  // 「等超时」，只会把卡住的观感继续拖长。
                  _checkStop(deadline, '补洞前');
                  // burst 被打断后会话可能处于错误状态，补洞前 Reset + 重开。
                  try {
                    await resetSessions(
                      timeout: const Duration(milliseconds: 300),
                    );
                  } catch (_) {}
                  final reopened = await openFileRO(
                    filePath,
                    timeout: requestTimeout,
                  );
                  var fixed = 0;
                  for (final gap in innerGaps) {
                    final left = _remainingUntil(deadline);
                    if (left != null && left <= Duration.zero) {
                      debugPrint('⏳ [MAVFtp] 补洞中途到时限，剩 '
                          '${innerGaps.length - fixed} 段不补了');
                      break;
                    }
                    try {
                      final chunk = await readRange(
                        offset: gap.offset,
                        length: gap.length,
                        session: reopened.session,
                        chunkSize: readSize, // 与 burst 同 size，避免 NAK(errno=2)
                        requestTimeout: requestTimeout,
                        deadline: deadline,
                      );
                      if (chunk != null && chunk.isNotEmpty) {
                        data.setRange(
                          gap.offset,
                          gap.offset + chunk.length,
                          chunk,
                        );
                        fixed++;
                      }
                    } catch (e) {
                      debugPrint('⚠️ [MAVFtp] 补洞失败 @${gap.offset}'
                          '+${gap.length}: $e');
                    }
                  }
                  debugPrint('🩹 [MAVFtp] 补洞 ${fixed}/${innerGaps.length} 段'
                      '（size=$readSize）');
                }
              }

              // 去掉尾部空洞：虚拟文件 stat 报的 size 只是上界（param.pck 报
              // 13188，真实 11611）。
              //
              // 若刚补过尾部缺口，说明真实结尾已经确定，直接截到那里，
              // 不能再靠"裁尾零"判断（最后一个参数的值本身就是 0）。
              if (repairedEnd > 0 && repairedEnd < data.length) {
                data = Uint8List.fromList(data.sublist(0, repairedEnd));
              }
              //
              // 但只有「按 stat 大小读满的缓冲区」才可能有尾部占位零。
              // 虚拟文件读到 EOF 提前收尾时，readFileBurst 返回的是**连续前缀**
              // （长度 < stat 大小），此时末尾那个 0 是最后一个参数的真实值
              // （int8 = 0）。无条件裁零会让 param.pck 少 1 字节，解码报
              // "Invalid packed parameter name/value"，于是每次连接都要回退到
              // 20 秒的 PARAM 逐条读取 —— 这就是用户看到的"参数拉取频繁失败"。
              if (data.length == opened.fileSize) {
                var end = data.length;
                while (end > 0 && data[end - 1] == 0) {
                  end--;
                }
                if (end > 0 && end < data.length) {
                  data = Uint8List.fromList(data.sublist(0, end));
                }
              }
                        } else {
              try {
                data = await readFileBurst(
                  fileSize: opened.fileSize,
                  session: opened.session,
                  readSize: readSize,
                  requestTimeout: requestTimeout,
                  burstTimeout: burstTimeout,
                  deadline: deadline,
                  onProgress: (current, total) {
                    final progress = (current * 100 / total).round();
                    onProgress?.call('Reading $filePath', progress);
                  },
                );
                if (_payloadIsEmpty(data)) {
                  throw StateError('burst payload empty');
                }
              } catch (e) {
                debugPrint('⚠️ [MAVFtp] BurstRead 失败，回退普通读取: $e');
                data = await readFile(
                  fileSize: opened.fileSize,
                  session: opened.session,
                  deadline: deadline,
                  onProgress: (current, total) {
                    final progress = (current * 100 / total).round();
                    onProgress?.call('Reading $filePath', progress);
                  },
                );
              }
            }
          }
          if (_payloadIsEmpty(data)) {
            throw StateError('FTP file payload empty: $filePath');
          }

          onProgress?.call('Completed $filePath', 100);
          debugPrint(
            '✅ [MAVFtp] GetFile 成功: $filePath ${data.length} bytes (attempt=$attempt)',
          );
          return data;
        } on _FtpDeadlineException {
          // 时限用尽：不再重试下一次 attempt（重试必然又被时限挡回）。
          rethrow;
        } catch (e) {
          lastError = e;
          debugPrint('❌ [MAVFtp] GetFile 失败 attempt=$attempt/$maxAttempts: $e');
          onProgress?.call('Error: $e', -1);
          // 清空残留 pending，准备重试
          for (final c in _responseCompleters.values) {
            if (!c.isCompleted) {
              c.completeError(StateError('FTP retry reset'));
            }
          }
          _responseCompleters.clear();
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
      }
      debugPrint('❌ [MAVFtp] GetFile 最终失败: $filePath lastError=$lastError');
      return null;
    } on _FtpDeadlineException catch (e) {
      // 链路预算用尽：FTP 层立刻收口返回 null，交给上层走逐条兜底。
      // 不再 reset/open/补洞 —— 那些都是在已经没有预算的链路上继续等。
      debugPrint('⏳ [MAVFtp] $e，放弃整包: $filePath');
      onProgress?.call('Deadline: $e', -1);
      return null;
    } finally {
      // 排队锁由 MavlinkFtpTransferGuard.run 释放
      _activityListener = null;
    }
  }
}

class _BurstReadState {
  final Uint8List _bytes;
  final Uint8List _received;
  final void Function(int current, int total)? onProgress;

  /// 每一轮 BurstReadFile 一个 completer。
  /// ArduPilot 的 FTP 是「一段一段」发的：发完一段给 burst_complete，
  /// 客户端要带着新 offset 再发一次 BurstReadFile，直到拿满整个文件。
  Completer<void> _round = Completer<void>();
  Timer? _quietTimer;

  /// 本轮已收到的响应个数（含 NAK/EOF）。用来判定「本轮零响应」。
  int _roundResponses = 0;

  /// 「零响应」判死时钟：收到第一个响应就作废，见 [waitForRound]。
  Timer? _firstResponseTimer;

  int _receivedCount = 0;

  /// 飞控明确发过 NAK(EOF) 时，记录当时的连续前缀长度 = 真实文件结尾。
  /// MAVSDK PR #3141：Open 报的 size 只是估计值，真实长度以 EOF 为准。
  /// 不再靠"尾部全空"猜 —— 那会在中间丢包时把有效数据截断。
  int? eofAt;

  /// 本轮收到的最大 burst 响应 seq。
  /// MAVSDK 关键：一个 burst 请求换回十几个响应，seq 各不相同；服务端会把
  /// 最后一个响应缓存并对"旧 seq"重播。下一请求前必须把客户端 seq 推进到
  /// 最后响应之后，否则收到上一轮缓存包 → 停滞（真机表现为反复归零）。
  int lastResponseSeq = 0;

  _BurstReadState({required int fileSize, this.onProgress})
    : _bytes = Uint8List(fileSize),
      _received = Uint8List(fileSize);

  Uint8List get bytes => _bytes;

  int get receivedCount => _receivedCount;

  /// 从文件头到第一个空洞。虚拟文件在 EOF 处就以此为真实长度。
  Uint8List contiguousBytes() {
    final end = firstMissingOffset ?? _bytes.length;
    return Uint8List.fromList(_bytes.sublist(0, end));
  }

  int? get firstMissingOffset {
    for (var i = 0; i < _received.length; i++) {
      if (_received[i] == 0) return i;
    }
    return null;
  }

  /// 空洞是否一直延伸到文件尾。
  ///
  /// ArduPilot 的虚拟文件（@PARAM/param.pck、@SYS/*）stat 报的 size 常常是
  /// 上界，真实内容更短。尾部没有数据不等于丢包，直接按已拿到的前缀收尾。
  bool get tailGapOnly {
    // 一个字节都没收到：这是失败，不是"文件就这么短"。
    if (_receivedCount == 0) return false;
    final m = firstMissingOffset;
    if (m == null) return false;
    // 前缀不足一半时同样不敢认 EOF：更可能是前面丢了一大段。
    // 宁可让上层重试，也不要把残缺的参数写进飞控配置。
    if (m < _bytes.length ~/ 2) return false;
    for (var i = m; i < _received.length; i++) {
      if (_received[i] != 0) return false;
    }
    return true;
  }

  /// 所有「空洞」区间（offset, length）。补洞时按这个精确补，
  /// 不用把洞后面的已收数据再读一遍。
  List<({int offset, int length})> get gaps {
    final out = <({int offset, int length})>[];
    var i = 0;
    while (i < _received.length) {
      if (_received[i] != 0) {
        i++;
        continue;
      }
      final start = i;
      while (i < _received.length && _received[i] == 0) {
        i++;
      }
      out.add((offset: start, length: i - start));
    }
    return out;
  }

  int missingRunLength(int offset) {
    var length = 0;
    while (offset + length < _received.length &&
        _received[offset + length] == 0) {
      length++;
    }
    return length;
  }

  void accept(_FtpResponse response) {
    if (_round.isCompleted) return;
    _roundResponses++;
    if (response.seqNumber > lastResponseSeq) {
      lastResponseSeq = response.seqNumber;
    }
    if (response.opcode == _FtpOpcode.kRspNak) {
      final error = response.data.isEmpty ? -1 : response.data.first;
      if (error != _FtpErrorCode.kErrEOF) {
        cancel(_FtpException('BurstRead NAK', error));
        return;
      }
      // EOF 明确：offset 之前的连续前缀就是真实文件长度。
      // 注意用 max(已收前缀, EOF offset)，避免乱序时 EOF 先于最后一包到达。
      final prefix = contiguousBytes().length;
      eofAt = math.max(prefix, response.offset > 0 ? response.offset : prefix);
      _finishAfterQuietPeriod();
      return;
    }
    _copy(response);
    if (_receivedCount >= _bytes.length) {
      _complete();
    } else if (response.burstComplete == 1) {
      _finishAfterQuietPeriod();
    } else {
      _armIdleTimeout();
    }
  }

  void acceptRead(_FtpResponse response) {
    _copy(response);
  }

  /// 开始新一轮 burst（重置本轮完成信号）。
  void beginRound() {
    _quietTimer?.cancel();
    _firstResponseTimer?.cancel();
    _roundResponses = 0;
    if (!_round.isCompleted) {
      // 上一轮没收干净：不要带着旧信号进入新轮
    }
    _round = Completer<void>();
  }

  /// 等待本轮结束。
  ///
  /// [zeroResponseTimeout] 非空时：本轮在此时长内**一个响应都没收到**就直接
  /// 判本轮死亡。链路真静默时这是唯一能快速脱身的信号 —— 否则要白等满
  /// 整轮超时（默认 6s），3 次 attempt 就是 18 秒「界面一动不动」。
  /// 只要收到过任何响应（含 NAK/EOF），这个时钟立即失效，交回
  /// [_armIdleTimeout]（250ms 静默）/ 轮级超时判定，不会误杀慢链路。
  Future<void> waitForRound({Duration? zeroResponseTimeout}) {
    if (zeroResponseTimeout != null) {
      _firstResponseTimer?.cancel();
      _firstResponseTimer = Timer(zeroResponseTimeout, () {
        if (_round.isCompleted || _roundResponses > 0) return;
        cancel(_FtpZeroResponseStall(zeroResponseTimeout));
      });
    }
    return _round.future;
  }

  void cancel(Object error) {
    _quietTimer?.cancel();
    _firstResponseTimer?.cancel();
    if (!_round.isCompleted) _round.completeError(error);
  }

  void _copy(_FtpResponse response) {
    if (response.offset < 0 || response.offset >= _bytes.length) return;
    final size = response.data.length.clamp(0, _bytes.length - response.offset);
    for (var i = 0; i < size; i++) {
      final position = response.offset + i;
      _bytes[position] = response.data[i];
      if (_received[position] == 0) {
        _received[position] = 1;
        _receivedCount++;
      }
    }
    onProgress?.call(_receivedCount, _bytes.length);
  }

  void _armIdleTimeout() {
    _quietTimer?.cancel();
    // 静默判定：BLE 一个连接间隔 7.5~15ms，250ms 没有新包即可判定本轮
    // 结束（相当于 16~33 个连接间隔），远大于正常包间隔，不会误判。
    // 旧值 500ms 在 3~4 轮 burst 的场景下白等 0.75~1.25 秒。
    _quietTimer = Timer(const Duration(milliseconds: 250), _complete);
  }

  void _finishAfterQuietPeriod() {
    _quietTimer?.cancel();
    _quietTimer = Timer(const Duration(milliseconds: 150), _complete);
  }

  void _complete() {
    _quietTimer?.cancel();
    _firstResponseTimer?.cancel();
    if (_round.isCompleted) return;
    if (_receivedCount == 0) {
      _round.completeError(StateError('FTP burst received no bytes'));
      return;
    }
    _round.complete();
  }
}

bool _payloadIsEmpty(Uint8List data) {
  for (final b in data) {
    if (b != 0) return false;
  }
  return true;
}

class _FtpOpcode {
  static const int kCmdNone = 0;
  static const int kCmdTerminateSession = 1;
  static const int kCmdResetSessions = 2;
  static const int kCmdListDirectory = 3;
  static const int kCmdOpenFileRO = 4;
  static const int kCmdReadFile = 5;
  static const int kCmdCreateFile = 6;
  static const int kCmdWriteFile = 7;
  static const int kCmdRemoveFile = 8;
  static const int kCmdCreateDirectory = 9;
  static const int kCmdRemoveDirectory = 10;
  static const int kCmdOpenFileWO = 11;
  static const int kCmdTruncateFile = 12;
  static const int kCmdRename = 13;
  static const int kCmdCalcFileCRC32 = 14;
  static const int kCmdBurstReadFile = 15;
  static const int kRspAck = 128;
  static const int kRspNak = 129;
}

class _FtpErrorCode {
  static const int kErrNone = 0;
  static const int kErrFail = 1;
  static const int kErrFailErrno = 2;
  static const int kErrInvalidDataSize = 3;
  static const int kErrInvalidSession = 4;
  static const int kErrNoSessionsAvailable = 5;
  static const int kErrEOF = 6;
  static const int kErrUnknownCommand = 7;
  static const int kErrFileExists = 8;
  static const int kErrFileProtected = 9;
  static const int kErrFileNotFound = 10;
}

class _FtpResponse {
  final int seqNumber;
  final int session;
  final int opcode;
  final int reqOpcode;
  final int size;
  final int offset;
  final int burstComplete;
  final Uint8List data;

  _FtpResponse({
    required this.seqNumber,
    required this.session,
    required this.opcode,
    required this.reqOpcode,
    required this.size,
    required this.offset,
    required this.burstComplete,
    required this.data,
  });
}

class _FtpException implements Exception {
  final String message;
  final int errorCode;

  _FtpException(this.message, this.errorCode);

  @override
  String toString() => 'FtpException: $message (errorCode: $errorCode)';
}

/// 流水线读的会话游标已经越过请求的 offset。
///
/// `AP_Filesystem_Param` 的 token 游标只能向前，往回读会被当成 EOF。
/// 出现这个异常说明「上一次请求的响应丢了、飞控却已经把数据读走」，
/// 继续沿用当前 session 只会读到截断文件，必须重开 session 从头下。
class _FtpSessionDesyncException implements Exception {
  final int offset;

  _FtpSessionDesyncException(this.offset);

  @override
  String toString() =>
      'FtpSessionDesyncException: 游标已越过 offset $offset（丢包后无法回读）';
}

/// 整次传输已经超过调用方给的硬截止时间。
///
/// 与普通超时的区别：这个异常**不允许**再被 burst 的「半途中断」逻辑
/// 吞掉转成"返回已收到的部分数据"，必须一路抛到 `getFile` 之外 ——
/// 时限已到，任何补洞/重开都只是继续占用链路。
class _FtpDeadlineException implements Exception {
  final String message;

  _FtpDeadlineException(this.message);

  @override
  String toString() => 'FtpDeadlineException: $message';
}

/// 一轮 burst 在判死时限内**一个响应都没收到**。
///
/// 与普通轮级超时区分开：这是「链路已静默」的确定信号，不是慢链路。
/// 上层据此打日志、决定是否值得继续补洞。
class _FtpZeroResponseStall extends TimeoutException {
  _FtpZeroResponseStall(Duration waited)
      : super('FTP burst 零响应：${waited.inMilliseconds}ms 内无任何回包', waited);

  @override
  String toString() => 'FtpZeroResponseStall: $message';
}

bool _isZeroResponseStall(Object error) => error is _FtpZeroResponseStall;

/// 上层看门狗主动中止了本次整包下载（2026-12-10）。
///
/// 不是链路错误，也不需要重试：上层已经决定改走逐条兜底，
/// 这里只是把挂起的 await 立刻解开。
class _FtpAbortedException implements Exception {
  final String message;

  _FtpAbortedException(this.message);

  @override
  String toString() => 'FtpAbortedException: $message';
}

/// 距 [deadline] 还剩多久；null 表示调用方没设时限。
Duration? _remainingUntil(DateTime? deadline) =>
    deadline == null ? null : deadline.difference(DateTime.now());

void _throwIfPastDeadline(DateTime? deadline, String where) {
  final left = _remainingUntil(deadline);
  if (left != null && left <= Duration.zero) {
    throw _FtpDeadlineException('$where：已到整包时限');
  }
}
