import '../connection_service.dart'
    show ConnectionStatus, ConnectionType, ProtocolType;

/// Narrow transport boundary for future ConnectionService decomposition.
abstract interface class ConnectionTransport {
  ConnectionType get type;
  ConnectionStatus get status;
  ProtocolType get detectedProtocol;
  Stream<List<int>>? get dataStream;

  Future<void> connect();
  Future<void> disconnect();
  Future<bool> send(List<int> bytes);
}

/// Read-only snapshot for UI and diagnostics that do not need the full service.
class ConnectionTransportSnapshot {
  const ConnectionTransportSnapshot({
    required this.type,
    required this.status,
    required this.detectedProtocol,
    required this.isConnected,
  });

  final ConnectionType type;
  final ConnectionStatus status;
  final ProtocolType detectedProtocol;
  final bool isConnected;
}
