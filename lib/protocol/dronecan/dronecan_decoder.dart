import 'dronecan_constants.dart';
import 'dronecan_models.dart';
import 'dronecan_transfer.dart';

/// DroneCAN 解码结果（单帧）：NodeStatus 或 GetNodeInfo.Response
sealed class DronecanDecodeResult {}

class DronecanDecodeNodeStatus extends DronecanDecodeResult {
  final DronecanNodeStatus status;
  DronecanDecodeNodeStatus(this.status);
}

class DronecanDecodeGetNodeInfoResponse extends DronecanDecodeResult {
  final DronecanGetNodeInfoResponse response;
  DronecanDecodeGetNodeInfoResponse(this.response);
}

/// 解码 29-bit DroneCAN CAN ID 的结果
class DronecanCanIdResult {
  final int priority;
  final bool isService;
  final int? messageTypeId;
  final int? serviceTypeId;
  final bool? requestNotResponse;
  final int? sourceNodeId;
  final int? destNodeId;

  DronecanCanIdResult({
    required this.priority,
    required this.isService,
    this.messageTypeId,
    this.serviceTypeId,
    this.requestNotResponse,
    this.sourceNodeId,
    this.destNodeId,
  });
}

/// 解码 29-bit DroneCAN CAN ID
/// 消息：Priority(5) + Message type ID(16) + 0 + Source(7)
/// 服务：Priority(5) + Service type ID(8) + Request not response(1) + Dest(7) + 1 + Source(7)
DronecanCanIdResult dronecanDecodeCanId(int canId) {
  final id = canId & 0x1FFFFFFF;
  final priority = (id >> DronecanConstants.canIdPriorityShift) &
      DronecanConstants.canIdPriorityMask;
  final isService =
      ((id >> DronecanConstants.canIdServiceNotMessageBit) & 1) == 1;
  final sourceNodeId = id & DronecanConstants.canIdSourceNodeIdMask;

  if (isService) {
    final serviceTypeId = (id >> DronecanConstants.serviceTypeIdShift) &
        DronecanConstants.serviceTypeIdMask;
    final requestNotResponse =
        ((id >> DronecanConstants.serviceRequestNotResponseBit) & 1) == 1;
    final destNodeId = (id >> DronecanConstants.serviceDestNodeIdShift) &
        DronecanConstants.serviceDestNodeIdMask;
    return DronecanCanIdResult(
      priority: priority,
      isService: true,
      serviceTypeId: serviceTypeId,
      requestNotResponse: requestNotResponse,
      sourceNodeId: sourceNodeId,
      destNodeId: destNodeId,
    );
  } else {
    final messageTypeId = (id >> DronecanConstants.messageTypeIdShift) &
        DronecanConstants.messageTypeIdMask;
    return DronecanCanIdResult(
      priority: priority,
      isService: false,
      messageTypeId: messageTypeId,
      sourceNodeId: sourceNodeId,
    );
  }
}

/// 单帧 payload：最多 7 字节数据 + 第 8 字节为尾字节（Start, End, Toggle, TransferID）
/// 返回有效 payload（不含尾字节），若长度不足 8 则返回 null
List<int>? dronecanSingleFramePayload(List<int> data) {
  if (data.length < 8) return null;
  final tail = data[7];
  final start = (tail >> 7) & 1;
  final end = (tail >> 6) & 1;
  if (start != 1 || end != 1) return null; // 非单帧
  return data.sublist(0, 7);
}

/// 解析 NodeStatus 单帧（7 字节）：uptime_sec(4) + health(2bit)+mode(3bit)(1) + vendor_specific_status_code(2)
DronecanNodeStatus? dronecanParseNodeStatus(
    int sourceNodeId, List<int> payload) {
  if (payload.length < 7) return null;
  final uptimeSec =
      payload[0] | (payload[1] << 8) | (payload[2] << 16) | (payload[3] << 24);
  final byte4 = payload[4];
  final health = byte4 & 3;
  final mode = (byte4 >> 2) & 7;
  final vsc = payload[5] | (payload[6] << 8);
  return DronecanNodeStatus(
    nodeId: sourceNodeId,
    uptimeSec: uptimeSec,
    health: health,
    mode: mode,
    vendorSpecificStatusCode: vsc,
  );
}

/// 解析 GetNodeInfo.Response 短 payload（单帧 7 字节或重组未完成时的首帧）：仅 status/uptime/health/mode
/// NodeStatus 布局：uptime_sec(4) + status_byte(1: health 2bit, mode 3bit, sub_mode 3bit) + vsc(2)
DronecanGetNodeInfoResponse? dronecanParseGetNodeInfoResponse(
  int sourceNodeId,
  List<int> payload,
) {
  if (payload.isEmpty) return null;
  int? uptimeSec;
  if (payload.length >= 4) {
    uptimeSec = payload[0] |
        (payload[1] << 8) |
        (payload[2] << 16) |
        (payload[3] << 24);
  }
  final statusByte = payload.length >= 5 ? payload[4] : 0;
  final health = statusByte & 3;
  final mode = (statusByte >> 2) & 7;
  return DronecanGetNodeInfoResponse(
    nodeId: sourceNodeId,
    name: null,
    uptimeSec: uptimeSec,
    health: health,
    mode: mode,
  );
}

/// 解析 GetNodeInfo.Response 完整 payload（多帧重组后）：status(7) + software_version(15) + hardware_version(18) + cert + name
/// DSDL 布局：NodeStatus 7, SoftwareVersion 15, HardwareVersion major+minor+unique_id 18, cert len + cert, name len + name
DronecanGetNodeInfoResponse? dronecanParseGetNodeInfoResponseFull(
  int sourceNodeId,
  List<int> payload,
) {
  if (payload.length < 41)
    return dronecanParseGetNodeInfoResponse(sourceNodeId, payload);
  // NodeStatus: uptime_sec(4) + status_byte(1) + vsc(2)
  final uptimeSec =
      payload[0] | (payload[1] << 8) | (payload[2] << 16) | (payload[3] << 24);
  final statusByte = payload[4];
  final health = statusByte & 3;
  final mode = (statusByte >> 2) & 7;
  // SoftwareVersion: [7:22] major, minor, optional_field_flags, vcs_commit(4), image_crc(8)
  final swMajor = payload[7];
  final swMinor = payload[8];
  final optFlags = payload[9];
  final vcsCommit = payload[10] |
      (payload[11] << 8) |
      (payload[12] << 16) |
      (payload[13] << 24);
  int? imageCrc;
  if (payload.length >= 22) {
    imageCrc = payload[14] |
        (payload[15] << 8) |
        (payload[16] << 16) |
        (payload[17] << 24) |
        (payload[18] << 32) |
        (payload[19] << 40) |
        (payload[20] << 48) |
        (payload[21] << 56);
  }
  String? softwareVersion = '$swMajor.$swMinor';
  if ((optFlags & 1) != 0 && payload.length >= 18) {
    softwareVersion =
        '$swMajor.$swMinor.${vcsCommit.toRadixString(16).toUpperCase()}';
  }
  // HardwareVersion: [22:40] major, minor, unique_id(16)
  final hwMajor = payload[22];
  final hwMinor = payload[23];
  final hardwareVersion = '$hwMajor.$hwMinor';
  List<int>? hardwareUid;
  if (payload.length >= 40) {
    hardwareUid = payload.sublist(24, 40);
  }
  // [40] = cert_len, skip 1 + cert_len, then name_len, name
  int pos = 40;
  if (payload.length <= pos) {
    return DronecanGetNodeInfoResponse(
      nodeId: sourceNodeId,
      name: null,
      uptimeSec: uptimeSec,
      health: health,
      mode: mode,
      softwareVersion: softwareVersion,
      hardwareVersion: hardwareVersion,
      hardwareUid: hardwareUid,
      softwareVersionImageCrc: imageCrc,
    );
  }
  final certLen = payload[pos];
  pos += 1 + certLen;
  String? name;
  if (payload.length > pos + 1) {
    final nameLen = payload[pos];
    pos += 1;
    if (nameLen > 0 && payload.length >= pos + nameLen) {
      final nameBytes = payload.sublist(pos, pos + nameLen);
      final end = nameBytes.indexOf(0);
      name = String.fromCharCodes(
          end >= 0 ? nameBytes.sublist(0, end) : nameBytes);
      if (name.isEmpty) name = null;
    }
  }
  return DronecanGetNodeInfoResponse(
    nodeId: sourceNodeId,
    name: name,
    uptimeSec: uptimeSec,
    health: health,
    mode: mode,
    softwareVersion: softwareVersion,
    hardwareVersion: hardwareVersion,
    hardwareUid: hardwareUid,
    softwareVersionImageCrc: imageCrc,
  );
}

/// 处理一帧 CAN 数据，返回解码结果（若有）
DronecanDecodeResult? dronecanProcessFrame(int bus, int canId, List<int> data) {
  if (data.length < 8) return null;

  final decoded = dronecanDecodeCanId(canId);
  final messageTypeId = decoded.messageTypeId;
  final serviceTypeId = decoded.serviceTypeId;
  final requestNotResponse = decoded.requestNotResponse;
  final sourceNodeId = decoded.sourceNodeId;

  if (sourceNodeId == null || sourceNodeId == 0) return null;

  // NodeStatus：仅单帧，直接解析
  if (messageTypeId == DronecanConstants.nodeStatusMessageTypeId) {
    final payload = dronecanSingleFramePayload(data);
    if (payload != null && payload.length >= 7) {
      final s = dronecanParseNodeStatus(sourceNodeId, payload);
      if (s != null) return DronecanDecodeNodeStatus(s);
    }
    return null;
  }

  // GetNodeInfo 响应：先经多帧重组，再解析
  if (serviceTypeId == DronecanConstants.getNodeInfoServiceTypeId &&
      requestNotResponse == false) {
    final fullPayload = dronecanReassembleGetNodeInfoResponse(canId, data);
    if (fullPayload != null && fullPayload.isNotEmpty) {
      final r = fullPayload.length >= 41
          ? dronecanParseGetNodeInfoResponseFull(sourceNodeId, fullPayload)
          : dronecanParseGetNodeInfoResponse(sourceNodeId, fullPayload);
      if (r != null) return DronecanDecodeGetNodeInfoResponse(r);
    }
  }
  return null;
}
