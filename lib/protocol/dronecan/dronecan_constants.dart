/// DroneCAN / UAVCAN v0 常量（与规范一致）
class DronecanConstants {
  DronecanConstants._();

  /// NodeStatus 消息类型 ID（广播）
  static const int nodeStatusMessageTypeId = 341;

  /// GetNodeInfo 服务类型 ID（请求与响应使用同一类型，用 Request not response 位区分）
  static const int getNodeInfoServiceTypeId = 1;

  /// CAN ID 位布局（29-bit）：
  /// - 消息：Priority(5) + Message type ID(16) + Service not message(1)=0 + Source node ID(7)
  /// - 服务：Priority(5) + Service type ID(8) + Request not response(1) + Destination(7) + Service not message(1)=1 + Source(7)
  static const int canIdPriorityShift = 24;
  static const int canIdPriorityMask = 0x1F;
  static const int canIdServiceNotMessageBit = 7;
  static const int canIdSourceNodeIdMask = 0x7F;

  /// 消息：Type ID 在 [23:8]
  static const int messageTypeIdShift = 8;
  static const int messageTypeIdMask = 0xFFFF;

  /// 服务：Service type ID 在 [23:16]，Request not response 在 bit 15，Destination 在 [14:8]
  static const int serviceTypeIdShift = 16;
  static const int serviceTypeIdMask = 0xFF;
  static const int serviceRequestNotResponseBit = 15;
  static const int serviceDestNodeIdShift = 8;
  static const int serviceDestNodeIdMask = 0x7F;

  /// 单帧尾字节：Start=1, End=1, Toggle=0, TransferID 低 5 位
  static int tailByteSingleFrame(int transferId) => 0xC0 | (transferId & 0x1F);

  /// 单帧最大数据长度（8 字节 CAN 数据 - 1 尾字节 = 7）
  static const int singleFrameMaxPayload = 7;
}
