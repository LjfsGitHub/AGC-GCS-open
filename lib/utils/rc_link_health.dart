import '../models/telemetry_data.dart';

/// RC 链路健康判定（地面站 UI / 告警），与 Mission Planner 思路对齐。
abstract final class RcLinkHealth {
  static const int rcReceiverMask = 1 << 16;

  static bool isRcReceiverReported(TelemetryData t) {
    return (t.sensorsPresent & rcReceiverMask) != 0 &&
        (t.sensorsEnabled & rcReceiverMask) != 0;
  }

  static bool isRcReceiverHealthy(TelemetryData t) {
    return isRcReceiverReported(t) &&
        (t.sensorsHealth & rcReceiverMask) != 0;
  }

  static bool isRcReceiverUnhealthy(TelemetryData t) {
    return isRcReceiverReported(t) &&
        (t.sensorsHealth & rcReceiverMask) == 0;
  }

  /// 地面站侧 RC 是否正常。
  ///
  /// - 有效 RC 通道（800–2200µs）：正常；可覆盖 SYS_STATUS RC 健康位抖动。
  /// - 飞控 [SYS_STATUS] RC_RECEIVER 健康：正常；兼容 GCS 链路不下发 RC_CHANNELS 的场景。
  ///
  /// 不用「超过 N 秒未收到 RC_CHANNELS」单独判丢失——低带宽/部分固件本来就不向 GCS 推 RC 消息。
  static bool isGcsRcLinkOk(TelemetryData t) {
    if (t.hasValidRcInput) return true;
    if (isRcReceiverHealthy(t)) return true;
    return false;
  }
}
