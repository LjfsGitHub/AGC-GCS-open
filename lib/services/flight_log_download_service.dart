import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import '../protocol/mavlink_command_builder.dart';
import '../services/connection_service.dart';
import '../providers/telemetry_provider.dart';
import 'flight_log_transfer_guard.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import '../utils/app_text.dart';

/// 飞行日志下载服务
/// 负责从飞控下载.bin格式的日志文件
class FlightLogDownloadService {
  static final FlightLogDownloadService _instance =
      FlightLogDownloadService._internal();
  factory FlightLogDownloadService() => _instance;
  FlightLogDownloadService._internal();

  ConnectionService? _connectionService;
  TelemetryProvider? _telemetryProvider;

  // 下载状态
  final Map<int, _DownloadState> _downloadStates = {};

  // 日志列表收集
  final List<LogEntryInfo> _logEntries = [];
  Timer? _logListTimeout;

  // 回调函数
  Function(int logId, double progress)? onDownloadProgress;
  Function(int logId, bool success, String? error)? onDownloadComplete;
  Function(List<LogEntryInfo> entries)? onLogListReceived;

  /// 最近一次成功下载的本地 .bin 完整路径
  String? lastDownloadedFilePath;

  /// 初始化服务
  void initialize(ConnectionService connectionService,
      TelemetryProvider telemetryProvider) {
    _connectionService = connectionService;
    _telemetryProvider = telemetryProvider;

    // 设置日志消息回调
    _telemetryProvider?.mavlinkAdapterListener.onLogEntryCallback =
        _handleLogEntry;
    _telemetryProvider?.mavlinkAdapterListener.onLogDataCallback =
        _handleLogData;
  }

  /// 处理LOG_ENTRY消息
  void _handleLogEntry(
      int id, int numLogs, int lastLogNum, int timeUtc, int size) {
    debugPrint(
        '📋 [FlightLogDownloadService] 收到LOG_ENTRY: id=$id, numLogs=$numLogs, lastLogNum=$lastLogNum, timeUtc=$timeUtc, size=$size');

    // 如果是列表请求的响应（id=0表示列表结束）
    if (id == 0 && numLogs == 0) {
      debugPrint(
          '📋 [FlightLogDownloadService] 日志列表请求完成，共${_logEntries.length}条');
      // 无论是否为空都通知，避免飞控无日志时界面一直转圈
      onLogListReceived?.call(List.from(_logEntries));
      _logEntries.clear();
      _logListTimeout?.cancel();
      return;
    }

    // 收集日志条目
    final entry = LogEntryInfo(
      id: id,
      numLogs: numLogs,
      lastLogNum: lastLogNum,
      timeUtc: timeUtc,
      size: size,
    );
    _logEntries.add(entry);

    // 如果这是最后一个日志条目，立即通知
    if (id == lastLogNum) {
      debugPrint('📋 [FlightLogDownloadService] 收到最后一个日志条目，立即通知');
      onLogListReceived?.call(List.from(_logEntries));
      _logEntries.clear();
      _logListTimeout?.cancel();
    }
  }

  // 上次对“未请求的 LOG_DATA”发送 LOG_REQUEST_END 的时间（节流）。
  DateTime? _lastStaleLogStopAt;

  /// 处理LOG_DATA消息
  void _handleLogData(int id, int ofs, int count, List<int> data) {
    final state = _downloadStates[id];
    if (state == null) {
      // 没有活动下载却收到 LOG_DATA：通常是上次下载被中断（如进程被杀，未发 LOG_REQUEST_END），
      // 飞控仍按 count=0xFFFFFFFF 持续吐数据。节流地补发 LOG_REQUEST_END 让飞控停止推送，
      // 避免刷屏并释放链路带宽。
      final now = DateTime.now();
      if (_lastStaleLogStopAt == null ||
          now.difference(_lastStaleLogStopAt!) > const Duration(seconds: 2)) {
        _lastStaleLogStopAt = now;
        debugPrint(
            '⚠️ [FlightLogDownloadService] 收到未请求的LOG_DATA: id=$id，补发 LOG_REQUEST_END 停止飞控推送');
        final cs = _connectionService;
        if (cs != null && cs.isConnected) {
          final t = _telemetryProvider?.resolveMavlinkAutopilotCommandTarget();
          MavlinkCommandBuilder.requestLogEnd(cs, t?.$1 ?? 1, t?.$2 ?? 1);
        }
      }
      return;
    }
    // 大日志下每包都打日志会拖慢调试构建，按 ~1MB 间隔节流。
    const int logEveryBytes = 1048576;
    if (state._receivedBytes == 0 ||
        (state._receivedBytes ~/ logEveryBytes) !=
            ((state._receivedBytes + count) ~/ logEveryBytes)) {
      debugPrint(
          '📦 [FlightLogDownloadService] 收到 LOG_DATA: id=$id ofs=$ofs count=$count (已收 ${state._receivedBytes + count} 字节)');
    }

    // 关键修复：LOG_DATA 的 data 字段通常固定 90 字节，count 才是有效字节数
    // 必须截取有效数据，否则会导致“长度不匹配”被丢弃或写入垃圾填充字节
    final safeCount = count.clamp(0, data.length);
    final payload =
        safeCount > 0 ? data.take(safeCount).toList() : const <int>[];
    state._handleData(ofs, payload);
  }

  /// 请求日志列表
  /// [targetSystem] 目标系统ID
  /// [targetComponent] 目标组件ID
  /// [start] 起始日志ID（0表示第一个）
  /// [end] 结束日志ID（0xFFFF表示最后一个）
  Future<bool> requestLogList({
    int targetSystem = 1,
    int targetComponent = 1,
    int start = 0,
    int end = 0xFFFF,
  }) async {
    if (_connectionService == null || !_connectionService!.isConnected) {
      debugPrint('❌ [FlightLogDownloadService] 未连接，无法请求日志列表');
      return false;
    }

    _logEntries.clear();
    _logListTimeout?.cancel();
    const timeoutDuration = Duration(seconds: 6);
    _logListTimeout = Timer(timeoutDuration, () {
      _logListTimeout = null;
      _logEntries.clear();
      debugPrint('⏳ [FlightLogDownloadService] 日志列表请求超时');
      onLogListReceived?.call([]);
    });

    debugPrint('📤 [FlightLogDownloadService] 请求日志列表: start=$start, end=$end');
    final result = await MavlinkCommandBuilder.requestLogList(
      _connectionService!,
      targetSystem,
      targetComponent,
      start: start,
      end: end,
    );
    if (!result) {
      _logListTimeout?.cancel();
      _logListTimeout = null;
      onLogListReceived?.call([]);
    }
    return result;
  }

  /// Download log文件
  /// [logId] 日志ID
  /// [size] 日志文件大小（字节）
  /// [targetSystem] 目标系统ID
  /// [targetComponent] 目标组件ID
  Future<bool> downloadLog({
    required int logId,
    required int size,
    int targetSystem = 1,
    int targetComponent = 1,
  }) async {
    if (_connectionService == null || !_connectionService!.isConnected) {
      debugPrint('❌ [FlightLogDownloadService] 未连接，无法Download log');
      onDownloadComplete?.call(logId, false, AppText.ui('未连接，无法Download log。请先连接飞控。'));
      return false;
    }

    // 创建输出文件
    final logDir = await _getLogDirectory();
    if (!await logDir.exists()) {
      await logDir.create(recursive: true);
    }

    final timestamp = DateTime.now().toUtc();
    final filename =
        'flight_log_${logId}_${timestamp.toIso8601String().replaceAll(':', '-').split('.')[0]}.bin';
    final outputFile = File(path.join(logDir.path, filename));

    // 创建下载状态
    final state = _DownloadState(
      logId: logId,
      totalSize: size,
      outputFile: outputFile,
    );
    _downloadStates[logId] = state;
    FlightLogTransferGuard.begin();

    try {
      await state.openRaf();

      // 与 MissionPlanner MAVLinkInterface.GetLog 一致：首包 count=0xFFFFFFFF，按 ofs 随机写入 + 周期性补洞。
      // 原滑动窗口 + 单调 nextToRequest 会在 pending>=window 时整轮不发包，BLE 丢包后永久卡死。
      final ct = _connectionService!.currentType;
      final bool slowLink =
          ct == ConnectionType.bluetooth || ct == ConnectionType.udp;
      final Duration poll = slowLink
          ? const Duration(milliseconds: 200)
          : const Duration(milliseconds: 80);
      final Duration holeInterval = slowLink
          ? const Duration(milliseconds: 550)
          : const Duration(milliseconds: 320);
      // 不再用固定总时长上限：93MB 等大日志只要还在持续下载就不应判定超时（对齐 MissionPlanner）。
      // 改为「无进展超时」——长时间收不到任何新数据块才判失败；另设一个很大的绝对上限防极端死循环。
      final Duration inactivityTimeout =
          slowLink ? const Duration(seconds: 30) : const Duration(seconds: 20);
      const Duration hardCap = Duration(minutes: 60);

      await MavlinkCommandBuilder.requestLogData(
        _connectionService!,
        targetSystem,
        targetComponent,
        logId,
        0,
        0xFFFFFFFF,
      );
      await Future.delayed(const Duration(milliseconds: 40));

      double lastReportedProgress = -1.0;
      final sw = DateTime.now();
      var lastHole = DateTime.fromMillisecondsSinceEpoch(0);
      var lastReceivedChunks = 0;
      var lastReceivedAt = DateTime.now();

      // 卡死自适应补洞：长时间没有新块时缩短补洞间隔，更激进地重请求缺失段。
      final Duration stallHoleInterval = slowLink
          ? const Duration(milliseconds: 250)
          : const Duration(milliseconds: 120);

      while (true) {
        if (!_connectionService!.isConnected) {
          throw StateError('连接已断开');
        }
        if (state.isCancelled) {
          throw StateError('用户取消下载');
        }
        if (state.hasWriteError) {
          throw StateError('写盘失败: ${state.writeError}');
        }
        if (state.isMissionPlannerComplete) {
          break;
        }
        if (DateTime.now().difference(sw) > hardCap) {
          throw TimeoutException('日志下载超时（超过最大时长）');
        }

        final now = DateTime.now();
        final receivedChunks = state.receivedChunkCount;
        if (receivedChunks != lastReceivedChunks) {
          lastReceivedChunks = receivedChunks;
          lastReceivedAt = now;
        }
        // 无进展超时：持续收不到新数据块才判定失败（避免大日志被固定总时长误杀）。
        if (now.difference(lastReceivedAt) > inactivityTimeout) {
          throw TimeoutException(
              '下载超时（${inactivityTimeout.inSeconds}秒无新数据），请检查与飞控连接');
        }
        final bool stalled =
            now.difference(lastReceivedAt) > const Duration(milliseconds: 1500);
        final Duration effectiveHoleInterval =
            stalled ? stallHoleInterval : holeInterval;

        if (now.difference(lastHole) >= effectiveHoleInterval) {
          lastHole = now;
          await state.requestNextMissingRange(
            _connectionService!,
            targetSystem,
            targetComponent,
          );
        }

        final progress = state.progressForUi(size);
        if (progress - lastReportedProgress >= 0.005 || progress >= 0.999) {
          lastReportedProgress = progress;
          onDownloadProgress?.call(logId, progress.clamp(0.0, 0.999));
        }

        await Future.delayed(poll);
      }

      onDownloadProgress?.call(logId, 1.0);
      await state.closeRafTruncate();

      // 发送结束请求
      await MavlinkCommandBuilder.requestLogEnd(
        _connectionService!,
        targetSystem,
        targetComponent,
      );

      // 清理下载状态
      _downloadStates.remove(logId);

      lastDownloadedFilePath = outputFile.path;
      onDownloadComplete?.call(logId, true, null);
      debugPrint(
          '✅ [FlightLogDownloadService] 日志下载完成: logId=$logId, path=${outputFile.path}, size=$size');
      return true;
    } catch (e) {
      final bool cancelled = state.isCancelled;
      await state.disposeRaf();
      _downloadStates.remove(logId);

      // 取消或失败都通知飞控结束推送，避免后台继续发 LOG_DATA 抢占链路。
      try {
        if (_connectionService?.isConnected == true) {
          await MavlinkCommandBuilder.requestLogEnd(
            _connectionService!,
            targetSystem,
            targetComponent,
          );
        }
      } catch (_) {}

      if (cancelled) {
        // 删除半成品文件
        try {
          if (await outputFile.exists()) {
            await outputFile.delete();
          }
        } catch (_) {}
        onDownloadComplete?.call(logId, false, AppText.ui('已取消下载'));
        debugPrint('🚫 [FlightLogDownloadService] 日志下载已取消: logId=$logId');
        return false;
      }

      final String message =
          e is TimeoutException ? '下载超时，请检查与飞控的连接后重试' : e.toString();
      onDownloadComplete?.call(logId, false, message);
      debugPrint('❌ [FlightLogDownloadService] 日志下载失败: $e');
      return false;
    } finally {
      FlightLogTransferGuard.end();
    }
  }

  /// 取消正在进行的日志下载（由 UI「取消」按钮调用）。
  /// 设置取消标记后，下载主循环会清理资源、删除半成品文件并通知飞控结束。
  void cancelDownload(int logId) {
    final state = _downloadStates[logId];
    if (state != null) {
      state._cancelled = true;
      debugPrint('🚫 [FlightLogDownloadService] 请求取消下载: logId=$logId');
    }
  }

  /// 获取日志目录
  Future<Directory> _getLogDirectory() async {
    final appDocDir = await getApplicationDocumentsDirectory();
    return Directory(path.join(appDocDir.path, 'flight_logs'));
  }

  Future<String> getLogDirectoryPath() async {
    return (await _getLogDirectory()).path;
  }
}

/// 下载状态（MissionPlanner GetLog：首包整段请求 + 按 ofs 稀疏写入 + 块索引集合 + 补洞）
class _DownloadState {
  final int logId;
  final int totalSize;
  final File outputFile;
  RandomAccessFile? _raf;

  int _receivedBytes = 0;
  int _maxWrittenEnd = 0;
  int? _tailEndFromShortPacket;
  final Set<int> _chunkIndices = <int>{};
  // 补洞扫描的“最小可能缺失块”游标：已present的块不会再变缺失，游标只前进，
  // 使补洞扫描整体 O(n) 而非每次从 0 扫（O(n²)）。
  int _holeScanCursor = 0;
  bool _isComplete = false;
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  // 异步写盘队列：LOG_DATA 洪峰下绝不能在解析回调里做同步磁盘 I/O，
  // 否则主 isolate 被百万次小写塞满 → App「未响应」。
  // 这里只做廉价的内存记账，真正的写盘交给后台异步泵（dart:io 文件操作走线程池）。
  final Queue<_PendingWrite> _writeQueue = Queue<_PendingWrite>();
  bool _writePumpRunning = false;
  Object? _writeError;

  bool get hasWriteError => _writeError != null;
  Object? get writeError => _writeError;

  _DownloadState({
    required this.logId,
    required this.totalSize,
    required this.outputFile,
  });

  Future<void> openRaf() async {
    _raf = await outputFile.open(mode: FileMode.write);
  }

  Future<void> disposeRaf() async {
    _writeQueue.clear();
    try {
      _raf?.closeSync();
    } catch (_) {}
    _raf = null;
  }

  Future<void> closeRafTruncate() async {
    // 先把队列里残留的数据全部落盘，再截断/关闭。
    await _drainWrites();
    final raf = _raf;
    if (raf == null) return;
    final end = _effectiveFileLength();
    if (end > 0) {
      raf.truncateSync(end);
    }
    raf.closeSync();
    _raf = null;
  }

  /// 等待写盘队列清空（主循环判定完成后调用）。
  Future<void> _drainWrites() async {
    while (_writeQueue.isNotEmpty || _writePumpRunning) {
      if (_writeError != null) return;
      await Future.delayed(const Duration(milliseconds: 5));
    }
  }

  /// 后台异步写盘泵：合并连续区间，批量 writeFrom，最大限度减少异步往返。
  void _pumpWrites() {
    if (_writePumpRunning) return;
    _writePumpRunning = true;
    Future(() async {
      try {
        while (_writeQueue.isNotEmpty) {
          final raf = _raf;
          if (raf == null) break;
          final first = _writeQueue.removeFirst();
          final startOfs = first.ofs;
          final builder = BytesBuilder(copy: false);
          builder.add(first.bytes);
          var curEnd = first.ofs + first.bytes.length;
          // 合并紧邻的连续块，减少 setPosition/writeFrom 调用次数。
          while (_writeQueue.isNotEmpty && _writeQueue.first.ofs == curEnd) {
            final next = _writeQueue.removeFirst();
            builder.add(next.bytes);
            curEnd += next.bytes.length;
          }
          final bytes = builder.takeBytes();
          try {
            await raf.setPosition(startOfs);
            await raf.writeFrom(bytes);
          } catch (e, st) {
            debugPrint('❌ [_DownloadState] 异步写盘失败: $e\n$st');
            _writeError = e;
            break;
          }
        }
      } finally {
        _writePumpRunning = false;
      }
    });
  }

  /// 与 MP 一致：尾包 (count<90) 定总长；否则用 LOG_ENTRY 的 size。
  int _effectiveFileLength() {
    if (_tailEndFromShortPacket != null) return _tailEndFromShortPacket!;
    if (totalSize > 0) return totalSize;
    return _maxWrittenEnd;
  }

  /// 完成判定改为 O(1)：用「已收唯一块数 >= 期望块数」替代每包全量扫描。
  /// 之前 _allChunksPresentForLength 每收到一包就从 0 扫到当前位置，随顺序下载呈 O(n²)，
  /// 在 93MB(约 100 万块) 日志上会把主线程拖到「未响应」并使下载越来越慢。
  int _expectedChunkCountFor(int length) => (length + 89) ~/ 90;

  bool get isMissionPlannerComplete {
    final len = _tailEndFromShortPacket ?? (totalSize > 0 ? totalSize : null);
    if (len == null || len <= 0) return false;
    return _chunkIndices.length >= _expectedChunkCountFor(len);
  }

  int get receivedChunkCount => _chunkIndices.length;

  /// 进度按「已收块数 / 总块数」计算（对齐 QGC 的位图思路），
  /// 比 _maxWrittenEnd/size 更真实：补洞填补空洞时进度也会增长，不会因首段顺序到达就虚高。
  double progressForUi(int declaredSize) {
    final len = _tailEndFromShortPacket ??
        (declaredSize > 0 ? declaredSize : (totalSize > 0 ? totalSize : 0));
    if (len <= 0) {
      // 总长未知时退回写入位置估计
      return _maxWrittenEnd > 0 ? 0.0 : 0.0;
    }
    final chunkCount = (len + 89) ~/ 90;
    if (chunkCount <= 0) return 0.0;
    return (_chunkIndices.length / chunkCount).clamp(0.0, 1.0);
  }

  /// 发送一条补洞请求（合并连续缺失区间，与 MP 内层 for 一致）
  Future<bool> requestNextMissingRange(
    ConnectionService cs,
    int targetSystem,
    int targetComponent,
  ) async {
    final effectiveLen =
        _tailEndFromShortPacket ?? (totalSize > 0 ? totalSize : 0);
    if (effectiveLen <= 0) return false;
    final chunkCount = (effectiveLen + 89) ~/ 90;

    // 游标只前进：跳过已 present 的连续前缀，避免每次从 0 重扫。
    while (_holeScanCursor < chunkCount &&
        _chunkIndices.contains(_holeScanCursor)) {
      _holeScanCursor++;
    }
    for (int a = _holeScanCursor; a < chunkCount; a++) {
      if (!_chunkIndices.contains(a)) {
        int b = a + 1;
        int byteReq = 90;
        while (b < chunkCount && !_chunkIndices.contains(b)) {
          byteReq += 90;
          b++;
        }
        final ofs = a * 90;
        var count = byteReq;
        final remain = effectiveLen - ofs;
        if (count > remain) count = remain;
        if (count < 1) count = 1;
        debugPrint(
          '📤 [FlightLogDownloadService] 补洞 LOG_REQUEST_DATA id=$logId ofs=$ofs count=$count (已收块 ${_chunkIndices.length}/$chunkCount)',
        );
        return MavlinkCommandBuilder.requestLogData(
          cs,
          targetSystem,
          targetComponent,
          logId,
          ofs,
          count,
        );
      }
    }
    return false;
  }

  void _handleData(int ofs, List<int> data) {
    final raf = _raf;
    if (_isComplete || raf == null) {
      if (_isComplete) {
        debugPrint(
            '⚠️ [_DownloadState] 收到已完成下载的数据块: logId=$logId, offset=$ofs');
      }
      return;
    }
    if (data.isEmpty) {
      debugPrint('⚠️ [_DownloadState] 空数据块: logId=$logId, offset=$ofs');
      return;
    }

    // 仅做廉价的内存记账（同步、O(1)），真正写盘交给后台异步泵。
    final bytes = data is Uint8List ? data : Uint8List.fromList(data);
    _writeQueue.add(_PendingWrite(ofs, bytes));
    _pumpWrites();

    final chunkIndex = ofs ~/ 90;
    _chunkIndices.add(chunkIndex);
    _receivedBytes += data.length;
    final end = ofs + data.length;
    if (end > _maxWrittenEnd) _maxWrittenEnd = end;

    if (data.length < 90) {
      _tailEndFromShortPacket = end;
      debugPrint(
        '📋 [_DownloadState] 尾包: logId=$logId ofs=$ofs len=${data.length} → 总长 $_tailEndFromShortPacket',
      );
    }

    if (isMissionPlannerComplete) {
      _isComplete = true;
      debugPrint(
        '✅ [_DownloadState] 下载完成(MP式): logId=$logId tail=$_tailEndFromShortPacket chunks=${_chunkIndices.length} maxEnd=$_maxWrittenEnd',
      );
    }
  }
}

/// 待写盘的数据块（异步写盘队列元素）
class _PendingWrite {
  final int ofs;
  final Uint8List bytes;
  _PendingWrite(this.ofs, this.bytes);
}

/// 日志条目信息
class LogEntryInfo {
  final int id;
  final int numLogs;
  final int lastLogNum;
  final int timeUtc;
  final int size;

  LogEntryInfo({
    required this.id,
    required this.numLogs,
    required this.lastLogNum,
    required this.timeUtc,
    required this.size,
  });
}
