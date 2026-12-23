import 'dart:async';

import '../models/telemetry_data.dart';
import '../protocol/mavlink_envelope.dart';

/// MAVLink 网络对象图。接收身份与 UI 当前选择无关。
class MavlinkNetwork {
  MavlinkNetwork._();
  static final MavlinkNetwork instance = MavlinkNetwork._();

  final Map<String, VehicleContext> _vehicles = {};
  final Map<String, Set<String>> _reachableLinksByComponent = {};
  final StreamController<MavlinkEnvelope<Object>> _messages =
      StreamController<MavlinkEnvelope<Object>>.broadcast(sync: true);

  Stream<MavlinkEnvelope<Object>> get messages => _messages.stream;
  List<VehicleContext> get vehicles =>
      List<VehicleContext>.unmodifiable(_vehicles.values);

  VehicleContext? vehicleFor({
    required String? connectionId,
    required int systemId,
  }) =>
      _vehicles[vehicleKey(connectionId, systemId)];

  VehicleContext? vehicleForSource(MavlinkSource source) =>
      vehicleFor(connectionId: source.connectionId, systemId: source.systemId);

  static String vehicleKey(String? connectionId, int systemId) =>
      '${connectionId ?? MavlinkLinkScope.primary}|$systemId';

  /// 所有合法帧都会学习可达链路，但只有 autopilot HEARTBEAT 会创建载具。
  void observe(MavlinkEnvelope<Object> envelope) {
    if (envelope.sourceSystem <= 0 || envelope.sourceComponent <= 0) return;
    final componentKey = '${envelope.sourceSystem}|${envelope.sourceComponent}';
    _reachableLinksByComponent
        .putIfAbsent(componentKey, () => <String>{})
        .add(envelope.linkScope);
    _vehicles[vehicleKey(envelope.connectionId, envelope.sourceSystem)]
        ?.components
        .observe(envelope.sourceComponent, envelope.receivedAt);
    _messages.add(envelope);
  }

  VehicleContext? observeHeartbeat({
    required MavlinkEnvelope<Object> envelope,
    required int autopilotType,
    required int mavType,
    required int baseMode,
    required int customMode,
    required int systemStatus,
  }) {
    // 与 QGC 一致：载具由 AUTOPILOT1(1) 心跳锚定。GCS(6) 不创建载具。
    const mavCompIdAutopilot1 = 1;
    const mavTypeGcs = 6;
    if (envelope.sourceComponent != mavCompIdAutopilot1 ||
        mavType == mavTypeGcs) {
      return null;
    }
    final key = vehicleKey(envelope.connectionId, envelope.sourceSystem);
    final context = _vehicles.putIfAbsent(
      key,
      () => VehicleContext(
        connectionId: envelope.connectionId,
        systemId: envelope.sourceSystem,
      ),
    );
    context
      ..autopilotComponentId = envelope.sourceComponent
      ..autopilotType = autopilotType
      ..mavType = mavType
      ..lastHeartbeat = envelope.receivedAt;
    context.components.observe(
      envelope.sourceComponent,
      envelope.receivedAt,
      isAutopilot: true,
    );
    context.telemetry
      ..systemId = envelope.sourceSystem
      ..componentId = envelope.sourceComponent
      ..autopilotType = autopilotType
      ..mavType = mavType
      ..baseMode = baseMode
      ..customMode = customMode
      ..systemStatus = systemStatus
      ..lastUpdate = envelope.receivedAt;
    return context;
  }

  /// 精确目标优先使用已学习路由。null 表示主链路。
  String? resolveConnectionId(int systemId, int componentId) {
    final links = _reachableLinksByComponent['$systemId|$componentId'];
    if (links == null || links.isEmpty) return null;
    if (links.contains(MavlinkLinkScope.primary)) return null;
    return links.first;
  }

  bool isReachable(int systemId, int componentId) =>
      _reachableLinksByComponent['$systemId|$componentId']?.isNotEmpty ?? false;

  /// 淘汰离线载具，防止主链路未断开时出现幽灵飞机。
  void evictStale({Duration timeout = const Duration(seconds: 5)}) {
    final cutoff = DateTime.now().subtract(timeout);
    _vehicles.removeWhere((_, vehicle) {
      final heartbeat = vehicle.lastHeartbeat;
      return heartbeat == null || heartbeat.isBefore(cutoff);
    });
  }

  void clear({String? connectionId, bool all = false}) {
    if (all) {
      _vehicles.clear();
      _reachableLinksByComponent.clear();
      return;
    }
    final scope = connectionId ?? MavlinkLinkScope.primary;
    _vehicles.removeWhere((_, value) => value.linkScope == scope);
    for (final links in _reachableLinksByComponent.values) {
      links.remove(scope);
    }
    _reachableLinksByComponent.removeWhere((_, links) => links.isEmpty);
  }
}

class VehicleContext {
  VehicleContext({
    required this.connectionId,
    required this.systemId,
  });

  final String? connectionId;
  final int systemId;
  final TelemetryData telemetry = TelemetryData();
  final ComponentRegistry components = ComponentRegistry();
  final ParameterStore parameters = ParameterStore();
  final CommandTransactionManager commands = CommandTransactionManager();

  int autopilotComponentId = 1;
  int autopilotType = 0;
  int mavType = 0;
  int generation = 0;
  DateTime? lastHeartbeat;

  String get linkScope => connectionId ?? MavlinkLinkScope.primary;
  String get key => MavlinkNetwork.vehicleKey(connectionId, systemId);
}

class ComponentRegistry {
  final Map<int, MavComponent> _components = {};

  List<MavComponent> get values =>
      List<MavComponent>.unmodifiable(_components.values);

  void observe(
    int componentId,
    DateTime at, {
    bool isAutopilot = false,
  }) {
    final component = _components.putIfAbsent(
      componentId,
      () => MavComponent(componentId: componentId),
    );
    component
      ..lastSeen = at
      ..isAutopilot = component.isAutopilot || isAutopilot;
  }
}

class MavComponent {
  MavComponent({required this.componentId});
  final int componentId;
  bool isAutopilot = false;
  DateTime? lastSeen;
}

class ParameterStore {
  final Map<int, Map<String, VehicleParameter>> _byComponent = {};

  void put({
    required int componentId,
    required String paramId,
    required double value,
    required int type,
    required int count,
    required int index,
    required int generation,
    required DateTime receivedAt,
  }) {
    _byComponent.putIfAbsent(componentId, () => {})[paramId] = VehicleParameter(
      value: value,
      type: type,
      count: count,
      index: index,
      generation: generation,
      receivedAt: receivedAt,
    );
  }

  Map<String, VehicleParameter> forComponent(int componentId) =>
      Map.unmodifiable(_byComponent[componentId] ?? const {});

  void clear() => _byComponent.clear();
}

class VehicleParameter {
  const VehicleParameter({
    required this.value,
    required this.type,
    required this.count,
    required this.index,
    required this.generation,
    required this.receivedAt,
  });
  final double value;
  final int type;
  final int count;
  final int index;
  final int generation;
  final DateTime receivedAt;
}

class CommandTransactionManager {
  final Map<String, CommandTransaction> _pending = {};
  int _nextGeneration = 0;

  bool hasPending(int componentId, int command) =>
      _pending.containsKey(_key(componentId, command));

  CommandTransaction begin({
    required int componentId,
    required int command,
    Duration timeout = const Duration(seconds: 10),
  }) {
    final generation = ++_nextGeneration;
    final transaction = CommandTransaction(
      componentId: componentId,
      command: command,
      generation: generation,
      expiresAt: DateTime.now().add(timeout),
    );
    _pending[_key(componentId, command)] = transaction;
    return transaction;
  }

  CommandTransaction? acceptAck({
    required int sourceComponent,
    required int command,
    required int result,
    required int progress,
  }) {
    final key = _key(sourceComponent, command);
    final transaction = _pending[key];
    if (transaction == null || transaction.expiresAt.isBefore(DateTime.now())) {
      _pending.remove(key);
      return null;
    }
    transaction
      ..result = result
      ..progress = progress;
    // MAV_RESULT_IN_PROGRESS=5：只刷新状态，不结束事务。
    if (result != 5) {
      transaction.completedAt = DateTime.now();
      _pending.remove(key);
    }
    return transaction;
  }

  static String _key(int componentId, int command) => '$componentId|$command';
}

class CommandTransaction {
  CommandTransaction({
    required this.componentId,
    required this.command,
    required this.generation,
    required this.expiresAt,
  });
  final int componentId;
  final int command;
  final int generation;
  final DateTime expiresAt;
  int? result;
  int? progress;
  DateTime? completedAt;
}
