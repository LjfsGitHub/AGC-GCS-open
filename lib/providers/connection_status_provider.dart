import 'package:flutter/foundation.dart';

import '../services/connection_service.dart';

/// Hub 首屏用：仅暴露连接状态，不依赖 [TelemetryProvider] 全量初始化。
class ConnectionStatusProvider extends ChangeNotifier {
  ConnectionStatusProvider() {
    _connectionService.connectionUiEpoch.addListener(_onConnectionUi);
  }

  final ConnectionService _connectionService = ConnectionService();

  ConnectionService get connectionService => _connectionService;

  ConnectionStatus get status => _connectionService.status;

  bool get isConnected => status == ConnectionStatus.connected;

  bool get isConnecting => status == ConnectionStatus.connecting;

  void _onConnectionUi() => notifyListeners();

  @override
  void dispose() {
    _connectionService.connectionUiEpoch.removeListener(_onConnectionUi);
    super.dispose();
  }
}
