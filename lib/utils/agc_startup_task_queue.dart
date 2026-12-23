import 'dart:async';

import 'package:flutter/foundation.dart';

/// Serializes non-critical startup/background tasks.
///
/// Cold start used to schedule several network, preferences, and parsing tasks
/// at nearly the same time. On weaker Android ROMs that can starve frames long
/// enough for an ANR. This queue keeps those jobs best-effort, bounded, and
/// one-at-a-time.
class AgcStartupTaskQueue {
  AgcStartupTaskQueue._();

  static final List<_AgcStartupTask> _pending = [];
  static bool _running = false;
  static int _sequence = 0;

  static void enqueue(
    String name,
    Future<void> Function() task, {
    Duration timeout = const Duration(seconds: 8),
    Duration delay = Duration.zero,
  }) {
    _pending.add(_AgcStartupTask(
      order: _sequence++,
      name: name,
      task: task,
      timeout: timeout,
      delay: delay,
    ));
    if (!_running) {
      _running = true;
      Timer.run(_drain);
    }
  }

  static Future<void> _drain() async {
    try {
      while (_pending.isNotEmpty) {
        _pending.sort((a, b) => a.order.compareTo(b.order));
        final next = _pending.removeAt(0);
        if (next.delay > Duration.zero) {
          await Future<void>.delayed(next.delay);
        }
        try {
          await next.task().timeout(next.timeout);
        } catch (e) {
          debugPrint('[StartupQueue] ${next.name} failed: $e');
        }
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
    } finally {
      _running = false;
      if (_pending.isNotEmpty) {
        _running = true;
        Timer.run(_drain);
      }
    }
  }
}

class _AgcStartupTask {
  const _AgcStartupTask({
    required this.order,
    required this.name,
    required this.task,
    required this.timeout,
    required this.delay,
  });

  final int order;
  final String name;
  final Future<void> Function() task;
  final Duration timeout;
  final Duration delay;
}
