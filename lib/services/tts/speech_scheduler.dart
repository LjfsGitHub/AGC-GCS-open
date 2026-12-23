import 'dart:async';

/// 播报请求类别，决定排队与替换策略。
enum SpeechKind {
  /// 一次性事件：飞行模式、解锁、告警。必须播出去，不能被状态播报挤掉。
  event,

  /// 周期状态：遥测。同类只保留最新，允许被覆盖。
  status,
}

/// 一条待播报请求。
class SpeechRequest {
  SpeechRequest({
    required this.text,
    required this.kind,
    Completer<void>? done,
    DateTime? enqueuedAt,
  })  : done = done ?? Completer<void>(),
        enqueuedAt = enqueuedAt ?? DateTime.now();

  final String text;
  final SpeechKind kind;

  /// 该条被播出、被替换或被清空时收口；调用方可 `await done.future`。
  final Completer<void> done;
  final DateTime enqueuedAt;

  @override
  String toString() => 'SpeechRequest(${kind.name}, $text)';
}

/// 播报调度器：把「来一条就抢一次」改成串行队列，解决客户反馈的
/// 「延迟大 / 有些不报」。
///
/// 旧实现两处硬伤：
/// 1. 高优先级播报期间低优先级直接 `return` 丢弃 -> 「有些不报」。
/// 2. 每条各自合成 + 播放，并发时在 isolate 里排队，被抢占的合成还占 CPU
///    -> 端到端延迟叠加 -> 「延迟大」。
///
/// 规则：
/// - 串行：`take()` 一次只交出队首，播完再取下一条，任意时刻只有一次合成 +
///   一次播放。
/// - 同类替换：同 key 只保留最新一条，旧请求 `done` 收口，避免过期状态
///   堆积、把真正的告警越推越靠后。
/// - 事件优先：入队 event 时排到所有 status 之前（正在播的那条不打断）。
/// - 有界：超过 [capacity] 先淘汰最旧的 status，其次最旧的 event。
///
/// 纯 Dart，不依赖 Flutter 平台通道，便于单元测试。
class SpeechScheduler {
  SpeechScheduler({this.capacity = 6});

  final int capacity;
  final List<SpeechRequest> _queue = <SpeechRequest>[];
  final Map<String, SpeechRequest> _byKey = <String, SpeechRequest>{};

  int get length => _queue.length;
  bool get isEmpty => _queue.isEmpty;

  /// 队首（不移除），仅用于测试与诊断。
  SpeechRequest? get head => _queue.isEmpty ? null : _queue.first;

  /// 入队，返回真正留在队列里的那条请求。
  ///
  /// 同 key 若已有未播请求：用新请求替换其内容与位置，旧请求立即收口，
  /// 使 `await 旧.done.future` 的调用方不会挂死。
  SpeechRequest enqueue(String key, SpeechRequest request) {
    final existing = _byKey[key];
    if (existing != null) {
      final index = _queue.indexOf(existing);
      if (index >= 0) {
        _queue[index] = request;
      } else {
        _queue.add(request);
      }
      _byKey[key] = request;
      if (!existing.done.isCompleted) existing.done.complete();
    } else {
      _queue.add(request);
      _byKey[key] = request;
    }
    if (request.kind == SpeechKind.event) _prioritizeEvents();
    _trim();
    return request;
  }

  /// 取出队首（从队列移除）并开始播；返回 null 表示队列空。
  SpeechRequest? take() {
    if (_queue.isEmpty) return null;
    final request = _queue.removeAt(0);
    // 已经开播：同 key 的下一条应作为独立请求入队，而不是替换「已播」的那条。
    String? key;
    for (final entry in _byKey.entries) {
      if (identical(entry.value, request)) {
        key = entry.key;
        break;
      }
    }
    if (key != null) _byKey.remove(key);
    return request;
  }

  /// 完成一条请求；仅收口 done，不改变队列顺序。
  static void finish(SpeechRequest request) {
    if (!request.done.isCompleted) request.done.complete();
  }

  /// 清空待播队列并收口所有等待者（断连/停止播报时调用）。
  void clear() {
    for (final request in _queue) {
      if (!request.done.isCompleted) request.done.complete();
    }
    _queue.clear();
    _byKey.clear();
  }

  /// event 排到所有 status 之前，组内保持 FIFO。正在播的那条已被 take()
  /// 移出队列，不会被打断。
  void _prioritizeEvents() {
    final events = _queue
        .where((r) => r.kind == SpeechKind.event)
        .toList(growable: false);
    if (events.isEmpty) return;
    final statuses = _queue
        .where((r) => r.kind == SpeechKind.status)
        .toList(growable: false);
    _queue
      ..clear()
      ..addAll(events)
      ..addAll(statuses);
  }

  /// 超容量时优先淘汰 status、其次 event（都从最旧开始）。
  void _trim() {
    while (_queue.length > capacity) {
      var victim = -1;
      for (var i = 0; i < _queue.length; i++) {
        if (_queue[i].kind == SpeechKind.status) {
          victim = i;
          break;
        }
      }
      if (victim < 0) victim = 0;
      final dropped = _queue.removeAt(victim);
      String? key;
      for (final entry in _byKey.entries) {
        if (identical(entry.value, dropped)) {
          key = entry.key;
          break;
        }
      }
      if (key != null) _byKey.remove(key);
      if (!dropped.done.isCompleted) dropped.done.complete();
    }
  }
}
