import 'dart:async';

/// QGC 风格 RTSP 自动重连：1s 看门狗检测无帧，触发后延迟 [reconnectDelay] 再回调 [onReconnect]。
class VideoRtspAutoReconnect {
  VideoRtspAutoReconnect({
    int streamTimeoutSeconds = 8,
    this.reconnectDelay = const Duration(seconds: 3),
    this.watchdogInterval = const Duration(seconds: 1),
  }) : streamTimeoutSeconds = streamTimeoutSeconds;

  /// 与 QGC `rtspTimeout` / 设置项 `video_rtsp_timeout` 一致
  int streamTimeoutSeconds;
  final Duration reconnectDelay;
  final Duration watchdogInterval;

  bool enabled = true;
  Future<void> Function(String reason)? onReconnect;

  Timer? _watchdog;
  Timer? _reconnectTimer;
  DateTime? _lastFrameAt;
  bool _reconnectInProgress = false;

  bool get isReconnecting => _reconnectInProgress;

  void start() {
    stopWatchdogOnly();
    _lastFrameAt = DateTime.now();
    _watchdog = Timer.periodic(watchdogInterval, (_) => _onWatchdogTick());
  }

  void stop() {
    _watchdog?.cancel();
    _watchdog = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _lastFrameAt = null;
    _reconnectInProgress = false;
  }

  void stopWatchdogOnly() {
    _watchdog?.cancel();
    _watchdog = null;
  }

  void recordFrame() {
    _lastFrameAt = DateTime.now();
  }

  void _onWatchdogTick() {
    if (!enabled || _reconnectInProgress || onReconnect == null) return;
    final last = _lastFrameAt;
    if (last == null) return;
    final elapsed = DateTime.now().difference(last);
    if (elapsed.inSeconds >= streamTimeoutSeconds) {
      scheduleReconnect('stream_timeout_${elapsed.inSeconds}s');
    }
  }

  void scheduleReconnect(String reason) {
    if (!enabled || _reconnectInProgress || onReconnect == null) return;
    if (_reconnectTimer?.isActive == true) return;
    stopWatchdogOnly();
    _reconnectInProgress = true;
    _reconnectTimer = Timer(reconnectDelay, () async {
      try {
        await onReconnect!(reason);
      } finally {
        _reconnectInProgress = false;
      }
    });
  }

  void notifyError(String message) {
    scheduleReconnect('error:$message');
  }
}
