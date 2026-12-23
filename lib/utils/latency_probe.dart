import 'dart:io';
import 'dart:math' as math;

/// iPhone 上量化「姿态慢一秒」落在哪一层。
///
/// 只在 `--dart-define=AGC_LATENCY_PROBE=true` 时工作。正式包常量折叠后是空函数。
abstract final class LatencyProbe {
  static const bool enabled = bool.fromEnvironment(
    'AGC_LATENCY_PROBE',
    defaultValue: false,
  );

  static final List<int> _wallGaps = <int>[];
  static final List<int> _bootGaps = <int>[];
  static int? _lastWallUs;
  static int? _lastBootMs;
  static int _attCount = 0;

  static final Map<int, int> _msgs = <int, int>{};
  static DateTime? _msgStart;

  static final List<int> _ackMs = <int>[];
  static DateTime? _pingAt;

  static final List<int> _jsMs = <int>[];

  static String latest = '';

  static void onMessage(int id) {
    if (!enabled) return;
    _msgStart ??= DateTime.now();
    _msgs[id] = (_msgs[id] ?? 0) + 1;
  }

  static void onAttitude(int bootMs) {
    if (!enabled) return;
    final now = DateTime.now().microsecondsSinceEpoch;
    final prevWall = _lastWallUs;
    final prevBoot = _lastBootMs;
    _lastWallUs = now;
    _lastBootMs = bootMs;
    _attCount++;
    if (prevWall != null) {
      _wallGaps.add(((now - prevWall) / 1000).round());
    }
    if (prevBoot != null) {
      var d = bootMs - prevBoot;
      if (d < 0) d += 1 << 32;
      if (d < 5000) _bootGaps.add(d);
    }
    _maybeFlush();
  }

  static void markPing() {
    if (!enabled) return;
    _pingAt = DateTime.now();
  }

  static void onAck(int command) {
    if (!enabled || command != 512) return;
    final sent = _pingAt;
    if (sent == null) return;
    _ackMs.add(DateTime.now().difference(sent).inMilliseconds);
    _pingAt = null;
  }

  static void onJs(int elapsedMs) {
    if (!enabled) return;
    _jsMs.add(elapsedMs);
  }

  static DateTime? _lastFlush;

  static void _maybeFlush() {
    final now = DateTime.now();
    if (_lastFlush != null && now.difference(_lastFlush!) < const Duration(seconds: 5)) {
      return;
    }
    _lastFlush = now;
    final elapsed = _msgStart == null
        ? 1
        : math.max(1, now.difference(_msgStart!).inSeconds);
    final total = _msgs.values.fold<int>(0, (a, b) => a + b);
    final top = _msgs.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topText = top.take(6).map((e) {
      return '${e.key}=${(e.value / elapsed).toStringAsFixed(1)}';
    }).join(' ');
    latest = 'att=${(_attCount / elapsed).toStringAsFixed(1)}Hz '
        'wallP50=${_p50(_wallGaps)}ms bootP50=${_p50(_bootGaps)}ms '
        'ackP50=${_p50(_ackMs)}ms ackN=${_ackMs.length} '
        'jsP50=${_p50(_jsMs)}ms jsMax=${_max(_jsMs)} '
        'msg=${(total / elapsed).toStringAsFixed(1)}Hz $topText';
    try {
      File('${Directory.systemTemp.path}/agc_latency.log').writeAsStringSync(
        '${now.toIso8601String()} $latest\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {}
    _wallGaps.clear();
    _bootGaps.clear();
    _ackMs.clear();
    _jsMs.clear();
    _msgs.clear();
    _attCount = 0;
    _msgStart = now;
  }

  static int _p50(List<int> values) {
    if (values.isEmpty) return -1;
    final copy = List<int>.from(values)..sort();
    return copy[copy.length ~/ 2];
  }

  static int _max(List<int> values) {
    if (values.isEmpty) return -1;
    var m = values.first;
    for (final v in values) {
      if (v > m) m = v;
    }
    return m;
  }
}
