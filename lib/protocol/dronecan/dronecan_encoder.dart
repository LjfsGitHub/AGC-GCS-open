import 'dronecan_constants.dart';

/// 构建 GetNodeInfo.Request 的 CAN 帧 payload（单帧，请求无 body，仅尾字节）。
/// 返回 8 字节：7 字节空 + 1 尾字节。
/// [transferId] 0..31，与规范一致。
List<int> dronecanEncodeGetNodeInfoRequest(int transferId) {
  final tail = DronecanConstants.tailByteSingleFrame(transferId);
  return List.filled(7, 0)..add(tail);
}

/// 构建 GetNodeInfo 服务请求的 29-bit CAN ID。
/// [priority] 0-31；[sourceNodeId] 客户端（GCS 通常用 0 或 127）；[destNodeId] 目标节点。
int dronecanCanIdGetNodeInfoRequest({
  int priority = 0,
  int sourceNodeId = 0,
  required int destNodeId,
}) {
  // 服务：Priority(5) + Service type ID(8) + Request not response(1)=1 + Dest(7) + Service not message(1)=1 + Source(7)
  return ((priority & DronecanConstants.canIdPriorityMask) <<
          DronecanConstants.canIdPriorityShift) |
      (DronecanConstants.getNodeInfoServiceTypeId <<
          DronecanConstants.serviceTypeIdShift) |
      (1 << DronecanConstants.serviceRequestNotResponseBit) |
      ((destNodeId & DronecanConstants.serviceDestNodeIdMask) <<
          DronecanConstants.serviceDestNodeIdShift) |
      (1 << DronecanConstants.canIdServiceNotMessageBit) |
      (sourceNodeId & DronecanConstants.canIdSourceNodeIdMask);
}
