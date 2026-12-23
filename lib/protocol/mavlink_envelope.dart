/// 一条已解码 MAVLink 消息及其不可丢失的链路/来源身份。
///
/// 业务层必须使用 [sourceSystem]/[sourceComponent] 关联响应；payload 中的
/// target 字段表示消息接收方，不能用来判断响应来自哪架飞机。
class MavlinkEnvelope<T extends Object> {
  const MavlinkEnvelope({
    required this.connectionId,
    required this.sourceSystem,
    required this.sourceComponent,
    required this.sequence,
    required this.messageId,
    required this.payload,
    required this.receivedAt,
    this.targetSystem,
    this.targetComponent,
  });

  /// null 表示主链路；非 null 为 ConnectionService 的次要连接 ID。
  final String? connectionId;
  final int sourceSystem;
  final int sourceComponent;
  final int sequence;
  final int messageId;
  final T payload;
  final int? targetSystem;
  final int? targetComponent;
  final DateTime receivedAt;

  String get linkScope => connectionId ?? MavlinkLinkScope.primary;

  MavlinkSource get source => MavlinkSource(
        connectionId: connectionId,
        systemId: sourceSystem,
        componentId: sourceComponent,
      );
}

abstract final class MavlinkLinkScope {
  static const String primary = 'main';
}

class MavlinkSource {
  const MavlinkSource({
    required this.connectionId,
    required this.systemId,
    required this.componentId,
  });

  final String? connectionId;
  final int systemId;
  final int componentId;

  String get linkScope => connectionId ?? MavlinkLinkScope.primary;
  String get systemKey => '$linkScope|$systemId';
  String get componentKey => '$systemKey|$componentId';

  @override
  bool operator ==(Object other) =>
      other is MavlinkSource &&
      other.connectionId == connectionId &&
      other.systemId == systemId &&
      other.componentId == componentId;

  @override
  int get hashCode => Object.hash(connectionId, systemId, componentId);
}
