import 'package:flutter/foundation.dart';

/// BLE 会话阶段。
///
/// 只用于「让用户知道现在卡在哪一步」，不参与任何连接逻辑判断
/// （避免 UI 状态和链路真实状态互相污染）。
enum BleSessionPhase {
  /// 未连接
  idle,

  /// 扫描中（列表可用，随时可点）
  scanning,

  /// GATT 建链中
  connecting,

  /// 服务发现中
  discovering,

  /// 订阅 notify 中（可能已放行页面）
  subscribing,

  /// 已连接且收到数据
  ready,

  /// 掉线，等待自动重连
  reconnectWait,

  /// 失败
  failed,
}

extension BleSessionPhaseText on BleSessionPhase {
  bool get isBusy =>
      this == BleSessionPhase.connecting ||
      this == BleSessionPhase.discovering ||
      this == BleSessionPhase.subscribing;

  String label({required bool zh, int reconnectAttempt = 0}) {
    switch (this) {
      case BleSessionPhase.idle:
        return zh ? '未连接' : 'Disconnected';
      case BleSessionPhase.scanning:
        return zh ? '正在搜索附近设备…' : 'Searching nearby devices…';
      case BleSessionPhase.connecting:
        return zh ? '正在建立连接…' : 'Connecting…';
      case BleSessionPhase.discovering:
        return zh ? '正在发现服务…' : 'Discovering services…';
      case BleSessionPhase.subscribing:
        return zh ? '正在同步数据通道…' : 'Syncing data channel…';
      case BleSessionPhase.ready:
        return zh ? '已连接' : 'Connected';
      case BleSessionPhase.reconnectWait:
        return reconnectAttempt > 0
            ? (zh
                ? '正在等待设备重新连接…（第 $reconnectAttempt 次）'
                : 'Waiting for device… (attempt $reconnectAttempt)')
            : (zh ? '正在等待设备重新连接…' : 'Waiting for device…');
      case BleSessionPhase.failed:
        return zh ? '连接失败' : 'Connection failed';
    }
  }
}

/// 阶段 + 重连次数的轻量通知器，UI 用 `ValueListenableBuilder` 直接订阅。
class BleSessionStatus {
  final ValueNotifier<BleSessionPhase> phase =
      ValueNotifier<BleSessionPhase>(BleSessionPhase.idle);

  /// 第几次自动重连尝试（0 表示没在重连）。
  final ValueNotifier<int> reconnectAttempt = ValueNotifier<int>(0);

  BleSessionPhase get value => phase.value;

  void update(BleSessionPhase next) {
    if (phase.value == next) return;
    phase.value = next;
  }

  void setReconnectAttempt(int attempt) {
    if (reconnectAttempt.value == attempt) return;
    reconnectAttempt.value = attempt;
  }

  void reset() {
    setReconnectAttempt(0);
    update(BleSessionPhase.idle);
  }
}
