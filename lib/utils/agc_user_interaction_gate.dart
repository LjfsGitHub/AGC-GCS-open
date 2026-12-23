import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

/// 记录用户首次交互（点击/滑动），用于延后更新检查、登录刷新等非关键任务。
class AgcUserInteractionGate {
  AgcUserInteractionGate._();

  static bool _hadInteraction = false;
  static final List<VoidCallback> _pending = [];
  static Timer? _fallbackTimer;

  static bool get hadInteraction => _hadInteraction;

  static void markUserInteraction() {
    if (_hadInteraction) return;
    _hadInteraction = true;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    final copy = List<VoidCallback>.from(_pending);
    _pending.clear();
    for (final action in copy) {
      try {
        action();
      } catch (e) {
        debugPrint('AgcUserInteractionGate action failed: $e');
      }
    }
  }

  /// [action] 在首次交互后执行；若一直无交互则在 [fallbackDelay] 后仍执行一次。
  static void runAfterFirstInteraction(
    VoidCallback action, {
    Duration fallbackDelay = const Duration(seconds: 20),
  }) {
    if (_hadInteraction) {
      action();
      return;
    }
    _pending.add(action);
    _fallbackTimer ??= Timer(fallbackDelay, markUserInteraction);
  }

  /// 异步版：返回在交互（或 fallback）触发后完成的 Future。
  static Future<void> runAfterFirstInteractionAsync(
    Future<void> Function() action, {
    Duration fallbackDelay = const Duration(seconds: 20),
  }) {
    final completer = Completer<void>();
    runAfterFirstInteraction(
      () {
        unawaited(action().whenComplete(() {
          if (!completer.isCompleted) completer.complete();
        }));
      },
      fallbackDelay: fallbackDelay,
    );
    return completer.future;
  }
}
