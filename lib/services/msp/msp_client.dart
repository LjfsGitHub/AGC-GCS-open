import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../utils/msp_probe_validation.dart';
import '../../protocol/msp/msp_frame.dart';
import '../connection_service.dart';
import 'msp_setting_info_cache.dart';
import 'dart:io' show Platform;
import '../../utils/app_text.dart';

class MspResponse {
  final MspFrame frame;
  final Duration roundTrip;

  const MspResponse({required this.frame, required this.roundTrip});

  int get code => frame.code;
  Uint8List get payload => frame.payload;
  bool get isUnsupported => frame.isUnsupported;
}

class MspException implements Exception {
  final String message;
  const MspException(this.message);
  @override
  String toString() => 'MspException: $message';
}

class _PendingRequest {
  final int code;
  final Uint8List payload;
  final MspProtocolVersion version;
  final int flagV2;
  final Duration timeout;

  /// Allow sending even when the connection is currently classified as non-MSP.
  ///
  /// Used only for explicit protocol probing at UI entry points.
  final bool allowWhenNonMspProtocol;

  /// 实时轮询（姿态 / RC / 传感器）传 false：尊重调用方自己给的短超时，
  /// 不被 USB 的 1200ms 地板抬高。轮询本就高频重发，等太久只会堵死队列。
  final bool usbMinTimeout;

  /// 去重键；null 表示该请求不参与去重（写命令）。
  final String? dedupKey;
  final DateTime createdAt;
  int retriesRemaining;
  final Completer<MspResponse> completer = Completer<MspResponse>();

  /// 兜底硬超时：不管卡在排队、原生写入还是回包匹配，到点必定收口。
  ///
  /// 没有这个兜底时，任何一处「Future 永不完成」都会让 `_inFlight` 永久占位，
  /// 后续请求永远发不出去、也不会报错——界面表现为一直转圈、顶栏没数据、
  /// 日志一片空白（实测 INAV 7.1.2 配置页就是这样）。
  Timer? hardTimer;

  _PendingRequest({
    required this.code,
    required this.payload,
    required this.version,
    required this.flagV2,
    required this.timeout,
    required this.allowWhenNonMspProtocol,
    required this.retriesRemaining,
    required this.usbMinTimeout,
    required this.dedupKey,
  }) : createdAt = DateTime.now();
}

/// MSP 会话客户端：单飞队列 + 去重 + 优先级 + 超时 + 重试
///
/// 设计目标（对齐 INAV Configurator 的 `serial_queue.js` / `mspDeduplicationQueue.js`）：
/// - 一次只在途一个请求（串口天然单工），避免 UI 触发大量并发导致链路拥塞
/// - **去重**：同 code + 同 payload 的只读请求若已在队/在途，直接复用同一个 Future，
///   高频轮询（50ms 姿态、25ms RC）不会把队列灌爆
/// - **优先级**：实时轮询插队，保证页面重负载时姿态仍然跟手
/// - **超时可旁路**：轮询类请求用自身的短超时，不被 USB 1200ms 地板抬高
class MspClient {
  final ConnectionService _connectionService;
  final MspFrameParser _parser = MspFrameParser();
  StreamSubscription<List<int>>? _sub;

  /// 单飞队列深度上限；超出则丢弃新请求，避免 USB 串口请求堆积后「假死」。
  /// 有去重兜底后，只有真正互不相同的请求才会计入深度。
  static const int maxQueuedRequests = 12;

  void _onUpgradeModeChanged() {
    if (_connectionService.blocksMavlinkTelemetryParsing) {
      _sub?.pause();
    } else {
      _sub?.resume();
    }
  }

  final Queue<_PendingRequest> _queue = Queue<_PendingRequest>();

  /// dedupKey -> 在队/在途请求；完成后移除。
  final Map<String, _PendingRequest> _dedup = {};

  _PendingRequest? _inFlight;
  DateTime? _inFlightSentAt;
  Timer? _timeoutTimer;

  /// 当前连接固件的大版本号（INAV），由 `MspProvider.refreshBasicInfo()` 在读到
  /// `MSP_FC_VERSION` 后写入。仅用于「已知会打死老固件的命令」的门禁。
  int? firmwareMajor;

  /// 这些命令在 INAV 7.x/8.x 上会让固件回包缓冲溢出而死机。
  ///
  /// 实测 INAV 7.1.2（AETH743Basic）：发一条空的 `MSP2_INAV_LOGIC_CONDITIONS`
  /// (0x2022)，飞控立刻不再回任何 MSP —— USB 设备还在、中断还活着，但 MSP 死透，
  /// 只能断电恢复；Windows 侧随后 `WriteFile` 报 121，整条链路卡死。
  /// 原因是应答体积 = 条件数 × 14 字节，超过固件 512 字节应答缓冲
  /// （`msp_serial.h:MSP_PORT_OUTBUF_SIZE`，7.x/9.x 都是 512，但 7.x 条件数更多）。
  /// 9.1 / 10.x 实测正常，所以按 major < 9 拦。
  static const Set<int> _legacyFirmwareKillerCodes = <int>{
    0x2022, // MSP2_INAV_LOGIC_CONDITIONS（读）
    0x2023, // MSP2_INAV_SET_LOGIC_CONDITIONS（写）
  };

  bool _isBlockedForFirmware(int code) {
    final major = firmwareMajor;
    if (major == null || major >= 9) return false;
    return _legacyFirmwareKillerCodes.contains(code & 0xFFFF);
  }

  bool get isRunning => _sub != null;

  /// 官方底部状态栏的四项 MSP 统计，滤波系数照抄
  /// `js/serial_queue.js:16-18` 的 SimpleSmoothFilter：
  /// load=(队列长度, 0.85)、roundtrip=(入队到回包, 0.95)、
  /// hardwareRoundtrip=(发出到回包, 0.95)。
  double _mspLoad = 1;
  double _mspRoundtripMs = 0;
  double _hardwareRoundtripMs = 0;
  MspProtocolVersion? _lastFrameVersion;

  double get mspLoad => _mspLoad;
  double get mspRoundtripMs => _mspRoundtripMs;
  double get mspHardwareRoundtripMs => _hardwareRoundtripMs;
  int get packetErrorCount => _parser.packetErrorCount;
  MspProtocolVersion? get lastFrameVersion => _lastFrameVersion;
  bool get isConnected => _connectionService.isConnected;
  int get pendingRequestCount =>
      _queue.length + (_inFlight != null ? 1 : 0);

  MspClient({ConnectionService? connectionService})
      : _connectionService = connectionService ?? ConnectionService();

  static String _dedupKeyOf(int code, Uint8List payload) {
    // FNV-1a：只读请求 payload 通常为空或几个字节，几乎零成本
    var h = 0x811C9DC5;
    for (final b in payload) {
      h ^= b & 0xFF;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return '$code:${payload.length}:$h';
  }

  void _release(_PendingRequest req) {
    req.hardTimer?.cancel();
    req.hardTimer = null;
    final key = req.dedupKey;
    if (key != null && identical(_dedup[key], req)) {
      _dedup.remove(key);
    }
  }

  void _failAllQueued(String message) {
    final err = MspException(message);
    while (_queue.isNotEmpty) {
      final req = _queue.removeFirst();
      _release(req);
      if (!req.completer.isCompleted) {
        req.completer.completeError(err);
      }
    }
  }

  void start() {
    if (_sub != null) return;
    final stream = _connectionService.dataStream;
    if (stream == null) return;
    _sub = stream.listen(_onBytes,
        onError: (_) {}, onDone: stop, cancelOnError: false);
    _connectionService.isAm32ExclusiveModeNotifier
        .addListener(_onUpgradeModeChanged);
    if (_connectionService.blocksMavlinkTelemetryParsing) {
      _sub?.pause();
    }
  }

  void stop() {
    _connectionService.isAm32ExclusiveModeNotifier
        .removeListener(_onUpgradeModeChanged);
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    // 停机会把在途请求直接丢掉：必须给它一个异常，否则 await 方会永久挂起
    // （页面一直转圈、且不会再有任何日志）。
    final inFlight = _inFlight;
    if (inFlight != null && !inFlight.completer.isCompleted) {
      _release(inFlight);
      inFlight.completer.completeError(
        MspException(AppText.ui('MSP 会话已停止')),
      );
    }
    _inFlight = null;
    _inFlightSentAt = null;
    _dedup.clear();
    // 断链时清空 setting 元信息缓存：换飞控/刷固件后 index 可能整体变化。
    MspSettingInfoCache.clear();
    _sub?.cancel();
    _sub = null;
    _parser.reset();
  }

  Future<MspResponse> request({
    required int code,
    Uint8List? payload,
    MspProtocolVersion version = MspProtocolVersion.v2,
    int flagV2 = 0,
    Duration timeout = const Duration(milliseconds: 800),
    int retries = 3,
    bool allowWhenNonMspProtocol = false,
    bool highPriority = false,
    bool usbMinTimeout = true,
    bool dedupe = true,
  }) async {
    final body = payload ?? Uint8List(0);
    if (_isBlockedForFirmware(code)) {
      if (kDebugMode) {
        debugPrint('🛡️ [MSP] 已拦截会打死 INAV $firmwareMajor.x 的命令 '
            'code=0x${code.toRadixString(16)}');
      }
      return Future<MspResponse>.error(
        MspException(AppText.ui('该固件版本不支持此命令（已知会导致飞控死机，已拦截）')),
      );
    }
    // 只读请求（无写入载荷）才做去重：同 code 的写命令每次都要真的发出去。
    final key = (dedupe && body.isEmpty) ? _dedupKeyOf(code, body) : null;
    if (key != null) {
      final existing = _dedup[key];
      if (existing != null && !existing.completer.isCompleted) {
        // 已在队/在途：复用同一次往返，避免高频轮询堆积
        return existing.completer.future;
      }
    }

    // 背压：队列满时短暂等待空位，而不是直接失败。
    // 旧行为（立即抛「MSP 队列繁忙」）会让页面批量加载/能力探测被静默丢请求，
    // 表现为「某些字段永远空白」「某个 tab 偶尔消失」。
    if (pendingRequestCount >= maxQueuedRequests) {
      final deadline =
          DateTime.now().add(const Duration(milliseconds: 1500));
      while (pendingRequestCount >= maxQueuedRequests) {
        if (DateTime.now().isAfter(deadline)) {
          throw MspException(AppText.ui('MSP 队列繁忙'));
        }
        await Future<void>.delayed(const Duration(milliseconds: 8));
        if (key != null) {
          final existing = _dedup[key];
          if (existing != null && !existing.completer.isCompleted) {
            return existing.completer.future;
          }
        }
      }
    }

    final req = _PendingRequest(
      code: code,
      payload: body,
      version: version,
      flagV2: flagV2,
      timeout: timeout,
      allowWhenNonMspProtocol: allowWhenNonMspProtocol,
      retriesRemaining: retries,
      usbMinTimeout: usbMinTimeout,
      dedupKey: key,
    );
    if (key != null) _dedup[key] = req;
    // 硬超时 = 单次超时 ×(重试+2) + 4s 余量，覆盖排队 + 写入 + 回包全链路。
    final hardLimit =
        req.timeout * (req.retriesRemaining + 2) + const Duration(seconds: 4);
    req.hardTimer = Timer(hardLimit, () {
      if (req.completer.isCompleted) return;
      if (kDebugMode) {
        debugPrint('⏱ [MSP] 硬超时兜底 code=0x${code.toRadixString(16)}'
            '（${hardLimit.inSeconds}s：排队/写入/回包卡住）');
      }
      _release(req);
      if (identical(_inFlight, req)) {
        _timeoutTimer?.cancel();
        _timeoutTimer = null;
        _inFlight = null;
        _inFlightSentAt = null;
      }
      if (!req.completer.isCompleted) {
        req.completer.completeError(
          MspException(AppText.ui('MSP 请求超时（无响应/不支持/链路异常）')),
        );
      }
      _pump();
    });
    if (highPriority) {
      _queue.addFirst(req);
    } else {
      _queue.add(req);
    }
    _pump();
    return req.completer.future;
  }

  /// 只写不读：编码成帧后直接落串口，**不进入单飞队列**。
  ///
  /// 官方 `tabs/receiver_msp.js:53-70` 的虚拟摇杆以 20Hz 连续发
  /// `MSP_SET_RAW_RC`，飞控不回 ACK；若走 [request] 会等满超时并重试，
  /// 直接把整条链路堵死（单飞队列一次只允许一个在途请求）。
  ///
  /// 返回 false 表示当前没有 MSP 会话（未 start）或底层写入失败 ——
  /// 官方对应行为是关闭摇杆窗口。
  Future<bool> sendNoReply({
    required int code,
    Uint8List? payload,
    MspProtocolVersion version = MspProtocolVersion.v1,
  }) async {
    if (_sub == null || !_connectionService.isConnected) return false;
    final bytes = MspFrame.encodeRequest(
      code: code,
      payload: payload,
      version: version,
    );
    try {
      return await _connectionService.sendData(bytes);
    } catch (_) {
      return false;
    }
  }

  /// 探测某个命令是否被固件支持。
  ///
  /// 注意：返回 false 会让上层**隐藏整个 tab**，所以这里必须把
  /// 「超时 / 队列繁忙」与「固件明确回复不支持」区分开 —— 前者按支持处理。
  Future<bool?> probeOrNull(int code,
      {Duration timeout = const Duration(milliseconds: 400)}) async {
    try {
      final resp = await request(
        code: code,
        timeout: timeout,
        retries: 1,
        allowWhenNonMspProtocol: true,
        // 探测不应被 USB 1200ms 地板抬高，否则一次探测就堵住整条链路
        usbMinTimeout: false,
      );
      return !resp.isUnsupported;
    } on MspException {
      return null; // 超时 / 队列忙：无法判断
    } catch (_) {
      return null;
    }
  }

  Future<bool> probe(int code,
      {Duration timeout = const Duration(milliseconds: 400)}) async {
    return (await probeOrNull(code, timeout: timeout)) ?? false;
  }

  void _onBytes(List<int> bytes) {
    if (bytes.isEmpty) return;
    if (_connectionService.blocksMavlinkTelemetryParsing) return;
    final frames = _parser.feed(Uint8List.fromList(bytes));
    if (frames.isEmpty) return;

    for (final frame in frames) {
      final inFlight = _inFlight;
      if (inFlight == null) continue;

      // 单飞模式：只匹配同 code 的响应帧
      if (frame.code != (inFlight.code & 0xFFFF)) continue;

      // 只接受来自飞控/unsupported 方向
      if (frame.direction != MspDirection.fromFc &&
          frame.direction != MspDirection.unsupported) {
        continue;
      }

      if (inFlight.code == 1 &&
          !isPlausibleMspApiVersionPayload(frame.payload)) {
        continue;
      }

      _timeoutTimer?.cancel();
      _timeoutTimer = null;
      final now = DateTime.now();
      final sentAt = _inFlightSentAt ?? inFlight.createdAt;
      final rtt = now.difference(sentAt);
      final queueRtt = now.difference(inFlight.createdAt);
      _mspLoad = _mspLoad * 0.85 + pendingRequestCount * 0.15;
      _mspRoundtripMs =
          _mspRoundtripMs * 0.95 + queueRtt.inMicroseconds / 1000 * 0.05;
      _hardwareRoundtripMs =
          _hardwareRoundtripMs * 0.95 + rtt.inMicroseconds / 1000 * 0.05;
      _lastFrameVersion = frame.version;

      _inFlight = null;
      _inFlightSentAt = null;
      _release(inFlight);

      if (kDebugMode) {
        debugPrint(
            '🔍 [MSP] request 成功: code=${frame.code}, payloadLen=${frame.payload.length}, rtt=${rtt.inMilliseconds}ms');
      }
      if (!inFlight.completer.isCompleted) {
        inFlight.completer.complete(MspResponse(frame: frame, roundTrip: rtt));
      }
      _pump();
    }
  }

  void _pump() {
    if (_inFlight != null) return;
    if (_queue.isEmpty) return;
    if (!_connectionService.isConnected) {
      // 避免 UI 永久等待：在未连接状态下，直接失败队列请求
      _failAllQueued(AppText.ui('未连接，无法发送 MSP 请求'));
      return;
    }
    // 允许在协议未知时“探测性”发送 MSP 请求，以触发飞控回包并完成协议识别
    final proto = _connectionService.detectedProtocol;
    if (proto != ProtocolType.msp && proto != ProtocolType.unknown) {
      // 已被识别为其它协议：默认拒绝发送 MSP，避免误发。
      // 但允许显式探测（例如路由页的 MSP probe）。
      while (_queue.isNotEmpty && !_queue.first.allowWhenNonMspProtocol) {
        final req = _queue.removeFirst();
        _release(req);
        if (!req.completer.isCompleted) {
          req.completer.completeError(MspException(AppText.ui('当前连接协议不是 MSP')));
        }
      }
      if (_queue.isEmpty) return;
    }

    // 确保已订阅 dataStream
    start();

    _inFlight = _queue.removeFirst();
    unawaited(_sendInFlightAsync());
  }

  Duration _effectiveTimeout(_PendingRequest req) {
    // 实时轮询：调用方自己定的短超时说了算，不被 USB 地板抬高
    if (!req.usbMinTimeout) return req.timeout;
    if (_connectionService.currentType == ConnectionType.usb) {
      final usbMin = const Duration(milliseconds: 1200);
      return req.timeout < usbMin ? usbMin : req.timeout;
    }
    return req.timeout;
  }

  Future<void> _sendInFlightAsync() async {
    final req = _inFlight;
    if (req == null) return;

    final frame = MspFrame.encodeRequest(
      code: req.code,
      payload: req.payload,
      version: req.version,
      flagV2: req.flagV2,
    );

    // rtt 只统计「写完之后到收到回包」，不含写入本身。Windows 上写入要经过
    // MethodChannel + 原生写线程 + PostMessage 回传，这段耗时被 rtt 掩盖了。
    // 慢写诊断：>20ms 说明写入路径在拖慢整体节奏。
    final sendSw = Stopwatch()..start();
    // 写超时必须兜住：Windows 原生 `write` 是无超时的 MethodChannel 调用，
    // 一旦原生写线程卡住（端口被占/驱动异常），这个 await 永不返回 →
    // 下面的超时定时器根本来不及创建 → `_inFlight` 永久占位 → 整个 MSP 会话
    // 静默停摆（页面一直转圈、顶栏无数据、且一条日志都没有）。实测在 INAV
    // 7.1.2 的配置页上就是这个形态。
    bool sent;
    try {
      sent = await _connectionService.sendData(frame).timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          if (kDebugMode) {
            debugPrint('⏱ [MSP] 写入 3s 未返回（原生写阻塞）'
                'code=0x${req.code.toRadixString(16)}，按发送失败处理');
          }
          return false;
        },
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⏱ [MSP] sendData 抛异常 code=0x${req.code.toRadixString(16)}: $e');
      }
      sent = false;
    }
    sendSw.stop();
    if (kDebugMode && sendSw.elapsedMilliseconds > 20) {
      debugPrint(
          '⏱ [MSP] sendData 慢 ${sendSw.elapsedMilliseconds}ms code=${req.code}');
    }
    if (_inFlight != req) return;
    if (!sent) {
      if (req.retriesRemaining > 0) {
        req.retriesRemaining--;
        await Future<void>.delayed(const Duration(milliseconds: 40));
        if (_inFlight == req) {
          await _sendInFlightAsync();
        }
        return;
      }
      _timeoutTimer?.cancel();
      _timeoutTimer = null;
      _inFlight = null;
      _inFlightSentAt = null;
      _release(req);
      if (!req.completer.isCompleted) {
        req.completer.completeError(
          MspException(
            Platform.isWindows
                ? AppText.ui('MSP 串口写入失败（请确认 COM 口未被占用且 INAV USB 已启用 MSP）')
                : AppText.ui('MSP 发送失败（链路不可写）'),
          ),
        );
      }
      _pump();
      return;
    }

    _inFlightSentAt = DateTime.now();
    final timeout = _effectiveTimeout(req);
    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(timeout, () {
      final inFlight = _inFlight;
      if (inFlight == null || inFlight != req) return;

      if (inFlight.retriesRemaining > 0) {
        inFlight.retriesRemaining--;
        unawaited(_sendInFlightAsync());
        return;
      }

      _inFlight = null;
      _inFlightSentAt = null;
      _release(inFlight);
      if (kDebugMode) {
        debugPrint('⏱ [MSP] 请求超时 code=0x${req.code.toRadixString(16)}'
            '（重试已用尽）');
      }
      if (!inFlight.completer.isCompleted) {
        inFlight.completer.completeError(
          MspException(AppText.ui('MSP 请求超时（无响应/不支持/链路异常）')),
        );
      }
      _pump();
    });
  }
}
