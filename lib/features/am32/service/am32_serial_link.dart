import 'dart:async';
import 'dart:typed_data';

import '../../../services/connection_service.dart';
import '../am32_failure.dart';

/// Raw byte IO for AM32 while [ConnectionService.setAm32ExclusiveMode] is active.
class Am32SerialLink {
  Am32SerialLink({ConnectionService? connectionService})
      : _connectionService = connectionService ?? ConnectionService();

  final ConnectionService _connectionService;
  final List<int> _rx = [];
  StreamSubscription<List<int>>? _sub;
  bool _open = false;

  bool get isOpen => _open;

  Future<void> open() async {
    if (_open) return;
    if (!_connectionService.isConnected) {
      throw const Am32Failure(Am32Msg.notConnected);
    }
    _connectionService.setAm32ExclusiveMode(true);
    _rx.clear();
    final stream = _connectionService.dataStream;
    if (stream == null) {
      throw const Am32Failure(Am32Msg.noDataStream);
    }
    _sub = stream.listen((chunk) {
      if (chunk.isNotEmpty) _rx.addAll(chunk);
    });
    _open = true;
  }

  Future<void> close() async {
    if (!_open) return;
    await _sub?.cancel();
    _sub = null;
    _rx.clear();
    _connectionService.setAm32ExclusiveMode(false);
    _open = false;
  }

  void drainRx() => _rx.clear();

  /// Snapshot of received bytes since [open] (not consumed).
  Uint8List get rxSnapshot => Uint8List.fromList(_rx);

  Future<bool> write(Uint8List data) {
    return _connectionService.sendData(data, fromAm32Session: true);
  }

  Future<Uint8List> transact(
    Uint8List request, {
    required bool Function(Uint8List buffer) hasCompleteResponse,
    Duration timeout = const Duration(milliseconds: 800),
    Duration pollInterval = const Duration(milliseconds: 20),
  }) async {
    drainRx();
    final ok = await write(request);
    if (!ok) {
      throw const Am32Failure(Am32Msg.serialWriteFailed);
    }
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (_rx.isNotEmpty) {
        final buf = Uint8List.fromList(_rx);
        if (hasCompleteResponse(buf)) {
          return buf;
        }
      }
      await Future<void>.delayed(pollInterval);
    }
    throw const Am32Failure(Am32Msg.serialTimeout);
  }
}

class Am32SerialException implements Exception {
  final String message;
  Am32SerialException(this.message);
  @override
  String toString() => 'Am32SerialException: $message';
}

/// Connection mode for AM32 tool.
enum Am32ConnectionMode {
  apPassthroughUsb,
  apPassthroughBluetooth,
  directUsb,
}

extension Am32ConnectionModeX on Am32ConnectionMode {
  Duration get defaultTimeout {
    switch (this) {
      case Am32ConnectionMode.apPassthroughBluetooth:
        return const Duration(milliseconds: 2400);
      case Am32ConnectionMode.apPassthroughUsb:
        return const Duration(milliseconds: 1200);
      case Am32ConnectionMode.directUsb:
        return const Duration(milliseconds: 2000);
    }
  }

  int get retryMultiplier {
    switch (this) {
      case Am32ConnectionMode.apPassthroughBluetooth:
        return 3;
      case Am32ConnectionMode.apPassthroughUsb:
      case Am32ConnectionMode.directUsb:
        return 2;
    }
  }
}
