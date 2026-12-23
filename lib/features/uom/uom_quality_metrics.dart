import 'dart:math' as math;

class UomQualityMetrics {
  final List<int> _intervalSamples = <int>[];
  int _lastSentAtMs = 0;
  int _maxRealtimeLagMs = 0;
  double _lastUnknownRatio = 0;

  void onPacketAttempt({
    required int nowMs,
    required int flightTimestampMs,
    required double unknownRatio,
  }) {
    if (_lastSentAtMs > 0) {
      _intervalSamples.add(nowMs - _lastSentAtMs);
      if (_intervalSamples.length > 240) {
        _intervalSamples.removeAt(0);
      }
    }
    _lastSentAtMs = nowMs;
    final lag = nowMs - flightTimestampMs;
    if (lag > _maxRealtimeLagMs) {
      _maxRealtimeLagMs = lag;
    }
    _lastUnknownRatio = unknownRatio;
  }

  double averageIntervalMs() {
    if (_intervalSamples.isEmpty) return 0;
    final sum = _intervalSamples.fold<int>(0, (int p, int c) => p + c);
    return sum / _intervalSamples.length;
  }

  int maxIntervalMs() {
    if (_intervalSamples.isEmpty) return 0;
    return _intervalSamples.reduce(math.max);
  }

  double lastUnknownRatio() => _lastUnknownRatio;

  int maxRealtimeLagMs() => _maxRealtimeLagMs;
}
