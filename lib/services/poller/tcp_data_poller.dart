import 'dart:async';
import 'dart:io';
import 'data_poller.dart';

/// TCP数据轮询器
/// 用于处理TCP连接
class TcpDataPoller implements DataPoller {
  final String host;
  final int port;
  final Function(List<int>)? onDataReceived;
  final Function()? onConnected;
  final Function()? onDisconnected;
  final Function()? onConnectionFailed;

  Socket? _socket;
  StreamSubscription? _dataSubscription;
  bool _isDisconnected = false;
  bool _connectedOnce = false;

  TcpDataPoller({
    required this.host,
    required this.port,
    this.onDataReceived,
    this.onConnected,
    this.onDisconnected,
    this.onConnectionFailed,
  });

  /// 开始接收数据
  Future<void> startReceiving() async {
    try {
      _socket =
          await Socket.connect(host, port, timeout: const Duration(seconds: 5));
      _connectedOnce = true;
      _isDisconnected = false;

      onConnected?.call();

      // 监听数据
      _dataSubscription = _socket!.listen(
        (data) {
          if (!_isDisconnected && data.isNotEmpty) {
            onDataReceived?.call(data);
          }
        },
        onError: (error) {
          print('TCP数据接收错误: $error');
          if (!_isDisconnected) {
            _isDisconnected = true;
            if (_connectedOnce) {
              onDisconnected?.call();
            } else {
              onConnectionFailed?.call();
            }
          }
          closeResources();
        },
        onDone: () {
          if (!_isDisconnected) {
            _isDisconnected = true;
            if (_connectedOnce) {
              onDisconnected?.call();
            } else {
              onConnectionFailed?.call();
            }
          }
          closeResources();
        },
      );
    } catch (e) {
      print('TCP连接失败: $e');
      _isDisconnected = true;
      if (_connectedOnce) {
        onDisconnected?.call();
      } else {
        onConnectionFailed?.call();
      }
      closeResources();
    }
  }

  void closeResources() {
    _dataSubscription?.cancel();
    _dataSubscription = null;
    _socket?.close();
    _socket = null;
  }

  @override
  void disconnect() {
    _isDisconnected = true;
    closeResources();
    onDisconnected?.call();
  }

  @override
  void stopThread() {
    disconnect();
  }

  @override
  void writeData(List<int> data) {
    if (_isDisconnected || _socket == null) {
      return;
    }

    try {
      _socket!.add(data);
    } catch (e) {
      print('TCP写入数据失败: $e');
      onConnectionFailed?.call();
    }
  }

  @override
  void startThread() {
    if (_isDisconnected) {
      startReceiving();
    }
  }
}
