import 'dart:async';
import 'package:flutter/foundation.dart';
import '../protocol/mavlink_command_builder.dart';
import 'connection_service.dart';

/// 负责周期性向飞控发送 MAV_CMD_CAN_FORWARD，使飞控将指定 CAN 总线的帧转发到 GCS。
/// 调用 [start] 后约每 1 秒发送一次；[stop] 或切换连接方式时停止。
class CanForwardService {
  Timer? _timer;
  int _currentBus = 0;

  /// 当前是否正在转发（已调用 start 且未 stop）
  bool get isActive => _timer != null && _timer!.isActive;

  /// 当前转发的 CAN 总线号（1 或 2），未启动时为 0。
  int get currentBus => _currentBus;

  /// 启动 CAN 转发：每约 1 秒发送一次 MAV_CMD_CAN_FORWARD。
  /// [connectionService] 连接服务；[targetSystem]、[targetComponent] 飞控系统/组件 ID；[bus] 1=CAN1，2=CAN2。
  void start(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int bus,
  ) {
    final busClamped = bus < 1 ? 1 : (bus > 2 ? 2 : bus);
    stop();
    _currentBus = busClamped;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!connectionService.isConnected) return;
      MavlinkCommandBuilder.sendCanForwardCommand(
        connectionService,
        targetSystem,
        targetComponent,
        busClamped,
      );
    });
    // 立即发一次
    if (connectionService.isConnected) {
      MavlinkCommandBuilder.sendCanForwardCommand(
        connectionService,
        targetSystem,
        targetComponent,
        busClamped,
      );
    }
    debugPrint('✅ [CanForwardService] 已启动 CAN$busClamped 转发');
  }

  /// 停止转发，取消定时器。
  void stop() {
    _timer?.cancel();
    _timer = null;
    if (_currentBus != 0) {
      debugPrint('✅ [CanForwardService] 已停止 CAN$_currentBus 转发');
      _currentBus = 0;
    }
  }
}
