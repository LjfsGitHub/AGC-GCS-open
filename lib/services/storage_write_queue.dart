import 'dart:async';
import 'dart:collection';

/// 串行执行持久化任务，避免多处同时 [await] SharedPreferences 在 UI 异步间隙堆积造成卡顿。
///
/// UI 侧调用 [enqueue] 立即返回；实际写入在单 worker 中顺序执行。
class StorageWriteQueue {
  StorageWriteQueue._();
  static final StorageWriteQueue instance = StorageWriteQueue._();

  final Queue<Future<void> Function()> _pending =
      Queue<Future<void> Function()>();
  bool _draining = false;

  void enqueue(Future<void> Function() job) {
    _pending.addLast(job);
    unawaited(_drain());
  }

  Future<void> _drain() async {
    if (_draining) return;
    _draining = true;
    try {
      while (_pending.isNotEmpty) {
        final op = _pending.removeFirst();
        try {
          await op();
        } catch (_) {}
      }
    } finally {
      _draining = false;
      if (_pending.isNotEmpty) {
        unawaited(_drain());
      }
    }
  }
}
