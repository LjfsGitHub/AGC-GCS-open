import 'package:flutter/foundation.dart';

/// BLE 链路时间线埋点。
///
/// 每个关键节点打一行 `[BLE-TL] {"id":"...","ms":123}`，现场用
/// `adb logcat | grep BLE-TL` 就能还原「点击 → 可用」的每一段耗时，
/// 不用再靠掐表猜。
///
/// 只在调试/诊断需要时输出：release 下 `debugPrint` 仍会走（可被
/// `debugPrintThrottled` 节流），但一条连接最多 8~10 行，可接受。
class BleTimeline {
  BleTimeline._();

  static final Stopwatch _watch = Stopwatch();
  static String _session = 'idle';
  static bool _enabled = true;

  static bool get isRunning => _watch.isRunning;

  /// 开始一次会话（点设备时调用）。
  static void start(String session) {
    _session = session;
    _watch
      ..reset()
      ..start();
    mark('tap');
  }

  /// 打一个节点。重复 id 会各自输出，便于看"重试"。
  static void mark(String id, {Map<String, Object?>? extra}) {
    if (!_enabled) return;
    if (!_watch.isRunning) {
      // 没 start 也允许打点（例如拉参阶段单独计时）
      _watch
        ..reset()
        ..start();
    }
    final ms = _watch.elapsedMilliseconds;
    final buf = StringBuffer('[BLE-TL] {"s":"$_session","id":"$id","ms":$ms');
    if (extra != null) {
      for (final e in extra.entries) {
        if (e.value == null) continue;
        buf.write(',"${e.key}":');
        final v = e.value;
        if (v is num || v is bool) {
          buf.write(v);
        } else {
          buf.write('"${v.toString().replaceAll('"', "'")}"');
        }
      }
    }
    buf.write('}');
    debugPrint(buf.toString());
  }

  /// 结束会话。
  static void stop() {
    if (_watch.isRunning) {
      mark('done');
      _watch.stop();
    }
  }

  static void setEnabled(bool value) => _enabled = value;
}
