/// RTSP 播放选项
/// 参考 QGC GStreamer rtspsrc 参数及低延迟模式
class RtspOptions {
  /// 是否启用低延迟模式（减少 buffer，目标与 QGC 相当约 200–500ms）
  final bool lowLatency;

  /// 是否强制 RTSP over TCP（解决部分设备 UDP 兼容问题）
  final bool forceTcp;

  /// 连接超时秒数（3–60）
  final int timeoutSeconds;

  const RtspOptions({
    this.lowLatency = true,
    this.forceTcp = false,
    this.timeoutSeconds = 8,
  });

  RtspOptions copyWith({
    bool? lowLatency,
    bool? forceTcp,
    int? timeoutSeconds,
  }) {
    return RtspOptions(
      lowLatency: lowLatency ?? this.lowLatency,
      forceTcp: forceTcp ?? this.forceTcp,
      timeoutSeconds: timeoutSeconds ?? this.timeoutSeconds,
    );
  }
}
