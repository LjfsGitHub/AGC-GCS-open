/// 重启命令生效判定（纯逻辑，无 Flutter / 硬件依赖，便于单元测试与模拟）。
///
/// 背景：MAVLink 的 PREFLIGHT_REBOOT 命令写入后，飞控重启会导致 USB/串口链路短暂
/// 断开；写入回调 `sendData` 在链路抖动时可能报失败，但这并不代表命令未生效。
/// 真机（ArduPlane）实测：命令往往先被 ACCEPTED，随后链路才断开；若断开后又快速
/// 重连，只在单个时间点采样极易错过断开瞬间，从而把"已经重启"误判为"发送失败"。
///
/// 因此判定依据是：
/// 1. 命令写入成功 —— 直接判定生效；
/// 2. 写入失败时，只要观察窗口内链路"曾经断开过" —— 判定飞控已进入重启；
/// 3. 观察窗口内链路始终连接 —— 判定命令确未生效。
class RebootOutcome {
  const RebootOutcome._();

  /// 观察窗口：每 [observeInterval] 采样一次，共 [observeSamples] 次（约 2 秒）。
  static const Duration observeInterval = Duration(milliseconds: 250);
  static const int observeSamples = 8;

  /// 根据写入结果与链路采样序列判定重启命令是否已生效。
  ///
  /// [commandSent] 命令是否在任一次写入尝试中返回成功。
  /// [linkConnectedSamples] 写失败后观察窗口内对链路连接状态的采样，true 表示仍连接。
  static bool commandTookEffect({
    required bool commandSent,
    required Iterable<bool> linkConnectedSamples,
  }) {
    if (commandSent) return true;
    // 链路曾断开（哪怕随后立即重连）即为飞控进入重启的正向证据。
    return linkConnectedSamples.any((connected) => !connected);
  }
}
