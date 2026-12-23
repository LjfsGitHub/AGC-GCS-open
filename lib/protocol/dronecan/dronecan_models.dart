/// NodeStatus 解析结果（uavcan.protocol.NodeStatus）
class DronecanNodeStatus {
  final int nodeId;
  final int uptimeSec;
  final int health; // 0=OK, 1=Warning, 2=Error, 3=Critical
  final int
      mode; // 0=Operational, 1=Initialization, 2=Maintenance, 3=SoftwareUpdate, 7=Offline
  final int vendorSpecificStatusCode;

  const DronecanNodeStatus({
    required this.nodeId,
    required this.uptimeSec,
    required this.health,
    required this.mode,
    required this.vendorSpecificStatusCode,
  });
}

/// GetNodeInfo.Response 解析结果（含多帧重组后的完整字段）
class DronecanGetNodeInfoResponse {
  final int nodeId;
  final String? name;
  final int? uptimeSec;
  final int? health;
  final int? mode;
  final String? softwareVersion;
  final String? hardwareVersion;
  final List<int>? hardwareUid;

  /// Software image CRC (uint64 from DSDL)
  final int? softwareVersionImageCrc;

  const DronecanGetNodeInfoResponse({
    required this.nodeId,
    this.name,
    this.uptimeSec,
    this.health,
    this.mode,
    this.softwareVersion,
    this.hardwareVersion,
    this.hardwareUid,
    this.softwareVersionImageCrc,
  });
}

/// 节点聚合信息（由 NodeStatus + GetNodeInfo.Response 更新）
class DronecanNode {
  final int nodeId;
  String? name;
  int? uptimeSec;
  int? health;
  int? mode;
  int? vendorSpecificStatusCode;
  String? softwareVersion;
  String? hardwareVersion;
  List<int>? hardwareUid;

  /// Software image CRC (from GetNodeInfo)
  int? softwareVersionImageCrc;
  DateTime lastSeen;

  /// 超过该时长未收到 NodeStatus 则视为离线（DroneCAN 规范建议 3000ms）
  static const Duration offlineThreshold = Duration(milliseconds: 3000);

  DronecanNode({
    required this.nodeId,
    this.name,
    this.uptimeSec,
    this.health,
    this.mode,
    this.vendorSpecificStatusCode,
    this.softwareVersion,
    this.hardwareVersion,
    this.hardwareUid,
    this.softwareVersionImageCrc,
    DateTime? lastSeen,
  }) : lastSeen = lastSeen ?? DateTime.now();

  /// 是否已离线（超过 [offlineThreshold] 未收到该节点数据）
  bool get isOffline =>
      DateTime.now().difference(lastSeen) > DronecanNode.offlineThreshold;

  void updateFromNodeStatus(DronecanNodeStatus s) {
    uptimeSec = s.uptimeSec;
    health = s.health;
    mode = s.mode;
    vendorSpecificStatusCode = s.vendorSpecificStatusCode;
    lastSeen = DateTime.now();
  }

  void updateFromGetNodeInfo(DronecanGetNodeInfoResponse r) {
    if (r.name != null) name = r.name;
    if (r.uptimeSec != null) uptimeSec = r.uptimeSec;
    if (r.health != null) health = r.health;
    if (r.mode != null) mode = r.mode;
    if (r.softwareVersion != null) softwareVersion = r.softwareVersion;
    if (r.hardwareVersion != null) hardwareVersion = r.hardwareVersion;
    if (r.hardwareUid != null) hardwareUid = r.hardwareUid;
    if (r.softwareVersionImageCrc != null)
      softwareVersionImageCrc = r.softwareVersionImageCrc;
    lastSeen = DateTime.now();
  }
}
