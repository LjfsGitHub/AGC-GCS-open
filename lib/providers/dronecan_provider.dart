import 'package:flutter/foundation.dart';
import '../protocol/dronecan/dronecan_decoder.dart';
import '../protocol/dronecan/dronecan_models.dart';

/// 发现新节点或节点尚无 name 时，由 UI 注册此回调以自动发送 GetNodeInfo 请求。
typedef OnNeedNodeInfoCallback = void Function(int nodeId);

/// DroneCAN 节点列表与状态 Provider。
/// 消费 CAN 帧（通过 [processCanFrame]），解析 NodeStatus / GetNodeInfo.Response，维护节点表并通知 UI。
class DronecanProvider with ChangeNotifier {
  final Map<int, DronecanNode> _nodes = {};
  int _transferId = 0;
  final Map<int, DateTime> _lastGetNodeInfoRequest = {};
  static const Duration _getNodeInfoThrottle = Duration(seconds: 8);

  /// 当节点尚无 name 时触发，由 UI 注册后调用 [MavlinkCommandBuilder.sendCanFrameToFlightController] 等发送 GetNodeInfo 请求。节流 8 秒/节点。
  OnNeedNodeInfoCallback? onNeedNodeInfo;

  /// 当前已知节点列表（按 nodeId 聚合）
  List<DronecanNode> get nodes => _nodes.values.toList();

  /// 根据 nodeId 获取节点，若不存在返回 null
  DronecanNode? getNode(int nodeId) => _nodes[nodeId];

  /// 处理一帧 CAN 数据；若解析为 NodeStatus 或 GetNodeInfo.Response 则更新节点表并 [notifyListeners]。
  void processCanFrame(int bus, int canId, bool isCanFd, List<int> data) {
    if (data.length < 8) return;
    final result = dronecanProcessFrame(bus, canId, data);
    if (result == null) return;
    switch (result) {
      case DronecanDecodeNodeStatus():
        final nodeId = result.status.nodeId;
        _nodes[nodeId] ??= DronecanNode(nodeId: nodeId);
        _nodes[nodeId]!.updateFromNodeStatus(result.status);
        _maybeRequestNodeInfo(nodeId);
        notifyListeners();
        break;
      case DronecanDecodeGetNodeInfoResponse():
        final nodeId = result.response.nodeId;
        _nodes[nodeId] ??= DronecanNode(nodeId: nodeId);
        _nodes[nodeId]!.updateFromGetNodeInfo(result.response);
        notifyListeners();
        break;
    }
  }

  void _maybeRequestNodeInfo(int nodeId) {
    final node = _nodes[nodeId];
    if (node == null || (node.name != null && node.name!.isNotEmpty)) return;
    final now = DateTime.now();
    final last = _lastGetNodeInfoRequest[nodeId];
    if (last != null && now.difference(last) < _getNodeInfoThrottle) return;
    _lastGetNodeInfoRequest[nodeId] = now;
    onNeedNodeInfo?.call(nodeId);
  }

  /// 清除所有节点（切换总线或断开时可选调用）
  void clearNodes() {
    if (_nodes.isEmpty && _lastGetNodeInfoRequest.isEmpty) return;
    _nodes.clear();
    _lastGetNodeInfoRequest.clear();
    notifyListeners();
  }

  /// 获取下一次 GetNodeInfo 请求使用的 transfer ID（0..31 循环）
  int nextTransferId() {
    final id = _transferId;
    _transferId = (_transferId + 1) & 0x1F;
    return id;
  }
}
