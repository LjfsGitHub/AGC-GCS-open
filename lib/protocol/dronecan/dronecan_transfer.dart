/// 多帧传输重组：仅针对 GetNodeInfo 服务响应（service type 1, response）。
/// 按 (sourceNodeId, destNodeId, transferId) 标识，按序拼接首/中/末帧，超时丢弃。

class _GetNodeInfoTransfer {
  final int sourceNodeId;
  final int destNodeId;
  final int transferId;
  final List<int> chunks = [];
  int toggle = 0;
  DateTime lastAt = DateTime.now();

  _GetNodeInfoTransfer({
    required this.sourceNodeId,
    required this.destNodeId,
    required this.transferId,
  });
}

const Duration _transferTimeout = Duration(seconds: 1);

final Map<int, _GetNodeInfoTransfer> _transfers = {};
int _transferKey(int source, int dest, int tid) =>
    (source << 14) | (dest << 7) | tid;

/// 喂入一帧 GetNodeInfo 响应（canId 已确认为该服务响应，data 长度>=8）。
/// 返回重组完成的完整 payload，否则返回 null。
List<int>? dronecanReassembleGetNodeInfoResponse(
  int canId,
  List<int> data,
) {
  if (data.length < 8) return null;
  final decoded = _decodeCanId(canId);
  if (decoded == null) return null;
  final sourceNodeId = decoded.sourceNodeId!;
  final destNodeId = decoded.destNodeId!;
  if (sourceNodeId == 0) return null;

  final payloadData = data.sublist(0, 7);
  final tail = data[7];
  final start = (tail >> 7) & 1;
  final end = (tail >> 6) & 1;
  final toggleBit = (tail >> 5) & 1;
  final transferId = tail & 0x1F;

  // 单帧：Start=1, End=1，直接返回
  if (start == 1 && end == 1) {
    _cleanupOld();
    return payloadData;
  }

  final key = _transferKey(sourceNodeId, destNodeId, transferId);
  _GetNodeInfoTransfer? t = _transfers[key];

  if (start == 1) {
    if (t != null) {
      _transfers.remove(key);
    }
    t = _GetNodeInfoTransfer(
      sourceNodeId: sourceNodeId,
      destNodeId: destNodeId,
      transferId: transferId,
    );
    t.chunks.addAll(payloadData);
    t.toggle = toggleBit;
    t.lastAt = DateTime.now();
    _transfers[key] = t;
    if (end == 1) {
      _transfers.remove(key);
      return t.chunks;
    }
    return null;
  }

  if (t == null) return null;
  if (DateTime.now().difference(t.lastAt) > _transferTimeout) {
    _transfers.remove(key);
    return null;
  }
  if (toggleBit != (1 - t.toggle)) {
    return null;
  }
  t.chunks.addAll(payloadData);
  t.toggle = toggleBit;
  t.lastAt = DateTime.now();

  if (end == 1) {
    _transfers.remove(key);
    return t.chunks;
  }
  return null;
}

({int? sourceNodeId, int? destNodeId})? _decodeCanId(int canId) {
  final id = canId & 0x1FFFFFFF;
  final isService = ((id >> 7) & 1) == 1;
  if (!isService) return null;
  final sourceNodeId = id & 0x7F;
  final destNodeId = (id >> 8) & 0x7F;
  return (sourceNodeId: sourceNodeId, destNodeId: destNodeId);
}

void _cleanupOld() {
  final now = DateTime.now();
  _transfers.removeWhere((_, t) => now.difference(t.lastAt) > _transferTimeout);
}
