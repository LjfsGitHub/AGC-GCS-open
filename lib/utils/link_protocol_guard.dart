import '../protocol/mavlink_command_builder.dart';
import '../services/connection_service.dart';

/// 链路遥测快照（由 [TelemetryProvider] 注入，避免 connection_service 循环依赖）。
class LinkTelemetrySnapshot {
  final bool hasMavlinkHeartbeat;
  final int autopilotType;
  final int systemId;

  const LinkTelemetrySnapshot({
    this.hasMavlinkHeartbeat = false,
    this.autopilotType = 0,
    this.systemId = 0,
  });
}

/// AP/INAV 协议识别保护：阻止 MAVLink 飞控被误标为 MSP。
class LinkProtocolGuard {
  LinkProtocolGuard._();

  static bool isMavlinkProtocol(ProtocolType protocol) {
    return protocol == ProtocolType.mavlink ||
        protocol == ProtocolType.mavlink2;
  }

  static bool isMavlinkAutopilot(int autopilotType) {
    return autopilotType ==
            MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA ||
        autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;
  }

  /// 快照是否已由**真实 MAVLink HEARTBEAT** 确认对端是 MAVLink 飞控。
  ///
  /// 只有这种"硬证据"才允许永久否决 MSP 定案；仅凭「探测超时 / 收到过字节」
  /// 得到的 MAVLink 分类属于**暂定**，应当允许后续已验证的 MSP 探测推翻。
  static bool isMavlinkConfirmedByHeartbeat(LinkTelemetrySnapshot? snap) {
    if (snap == null) return false;
    if (!snap.hasMavlinkHeartbeat) return false;
    return isMavlinkAutopilot(snap.autopilotType) || snap.systemId > 0;
  }

  /// 是否应拒绝将链路标为 MSP（主动探测或被动检测定案前调用）。
  ///
  /// [allowOverrideUnconfirmedMavlink]：仅当调用方手里有**校验通过**的 MSP
  /// API_VERSION 响应时置 true。此时若当前协议只是"暂定 MAVLink"（没有心跳
  /// 证据）则允许改判，修掉「INAV 一次探测超时就被永久当成 ArduPilot」的问题。
  static bool shouldRejectMspCommit({
    required ProtocolType currentProtocol,
    LinkTelemetrySnapshot? telemetry,
    bool probePayloadValid = true,
    bool allowOverrideUnconfirmedMavlink = false,
  }) {
    if (!probePayloadValid) return true;
    final snap = telemetry;
    if (isMavlinkProtocol(currentProtocol)) {
      if (isMavlinkConfirmedByHeartbeat(snap)) return true;
      return !allowOverrideUnconfirmedMavlink;
    }
    if (snap == null) return false;
    if (!snap.hasMavlinkHeartbeat) return false;
    if (isMavlinkAutopilot(snap.autopilotType)) return true;
    // 已收到 HEARTBEAT 且 sysid 有效：视为 MAVLink 飞控（INAV 纯 MSP 无此心跳）
    if (snap.systemId > 0) return true;
    return false;
  }
}
