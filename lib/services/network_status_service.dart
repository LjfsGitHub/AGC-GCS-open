import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';

/// 网络状态服务：在 `connectivity_plus`（仅判断网卡是否连接）之上增加“公网可达性”主动探测。
///
/// 背景：无人机地面站常连接图传/飞控热点，此时网卡已连接但无公网。若仅依赖
/// [isConnected]，瓦片会“在线优先”逐张等待网络超时，导致地图卡死/白屏。
///
/// 因此引入 [isReachable]（短超时 HEAD/GET 探测）与 [effectiveOnline]
/// （= 网卡已连接 且 探测可达），供瓦片 Provider 与 UI 监听，实现“无网无缝切换缓存”。
class NetworkStatusService {
  static final NetworkStatusService _instance =
      NetworkStatusService._internal();
  factory NetworkStatusService() => _instance;
  NetworkStatusService._internal();

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _sub;
  List<ConnectivityResult> _lastResults = const [ConnectivityResult.none];
  bool _initialized = false;

  // 可达性（公网探测结果）。乐观初始为 true，避免首帧误判为离线。
  bool _reachable = true;
  DateTime? _lastProbeAt;
  Future<bool>? _probeInFlight;
  Timer? _periodicTimer;

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: _probeTimeout,
    receiveTimeout: _probeTimeout,
    sendTimeout: _probeTimeout,
    // 探测仅关心“能否连通”，4xx/3xx 也算可达。
    validateStatus: (_) => true,
  ));

  static const Duration _probeTimeout = Duration(milliseconds: 2000);
  static const Duration _probeThrottle = Duration(seconds: 8);
  static const Duration _periodicInterval = Duration(seconds: 20);

  /// 轻量探测地址（国内可达优先）。任一成功即视为公网可达。
  static const List<String> _probeUrls = [
    'https://www.tianditu.gov.cn/',
    'https://www.baidu.com/',
    'https://www.gstatic.com/generate_204',
  ];

  /// 可达性变更通知（true=公网可达，false=无公网）。
  final ValueNotifier<bool> reachable = ValueNotifier<bool>(true);

  /// 综合“网卡已连接 + 公网可达”后的有效在线状态通知。
  final ValueNotifier<bool> online = ValueNotifier<bool>(true);

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      _lastResults = await _connectivity.checkConnectivity();
    } catch (_) {
      _lastResults = const [ConnectivityResult.none];
    }

    _sub = _connectivity.onConnectivityChanged.listen((results) {
      _lastResults = results;
      if (!isConnected) {
        _setReachable(false);
      } else {
        // 网卡刚连上，立即强制探测一次公网。
        unawaited(checkReachableNow(force: true));
      }
    });

    // 启动后做一次探测，并周期性复查（用于双向状态切换）。
    unawaited(checkReachableNow(force: true));
    _periodicTimer ??= Timer.periodic(_periodicInterval, (_) {
      if (isConnected) {
        unawaited(checkReachableNow());
      } else {
        _setReachable(false);
      }
    });
  }

  /// 网卡是否连接（不代表公网可达）。
  bool get isConnected =>
      _lastResults.any((r) => r != ConnectivityResult.none);

  /// 最近一次探测得到的公网可达性。
  bool get isReachable => _reachable;

  /// 有效在线 = 网卡已连接 且 公网可达。瓦片 Provider 应以此为准。
  bool get effectiveOnline => isConnected && _reachable;

  void _setReachable(bool value) {
    if (_reachable != value) {
      _reachable = value;
      reachable.value = value;
    }
    final eff = effectiveOnline;
    if (online.value != eff) {
      online.value = eff;
    }
  }

  /// 主动探测公网可达性。带节流：默认 [_probeThrottle] 内复用上次结果，[force] 可强制。
  Future<bool> checkReachableNow({bool force = false}) async {
    if (!isConnected) {
      _setReachable(false);
      return false;
    }

    final inFlight = _probeInFlight;
    if (inFlight != null) return inFlight;

    final last = _lastProbeAt;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < _probeThrottle) {
      return _reachable;
    }

    final future = _doProbe();
    _probeInFlight = future;
    try {
      return await future;
    } finally {
      _probeInFlight = null;
    }
  }

  Future<bool> _doProbe() async {
    _lastProbeAt = DateTime.now();
    for (final url in _probeUrls) {
      try {
        final resp = await _dio.head(url).timeout(_probeTimeout, onTimeout: () {
          throw TimeoutException('probe head timeout');
        });
        if (resp.statusCode != null) {
          _setReachable(true);
          return true;
        }
      } catch (_) {
        // HEAD 可能被拒，再尝试 GET（少量字节）。
        try {
          final resp = await _dio
              .get(url, options: Options(responseType: ResponseType.bytes))
              .timeout(_probeTimeout, onTimeout: () {
            throw TimeoutException('probe get timeout');
          });
          if (resp.statusCode != null) {
            _setReachable(true);
            return true;
          }
        } catch (_) {
          // 该地址不可达，继续尝试下一个。
        }
      }
    }
    _setReachable(false);
    return false;
  }

  Future<void> dispose() async {
    await _sub?.cancel();
    _sub = null;
    _periodicTimer?.cancel();
    _periodicTimer = null;
    _initialized = false;
  }
}
