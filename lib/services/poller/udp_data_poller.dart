import 'dart:async';
import 'dart:io';
import 'data_poller.dart';

/// UDP数据轮询器
/// 用于处理UDP连接（客户端和服务器模式）
class UdpDataPoller implements DataPoller {
  final String? host; // 客户端模式需要，服务器模式为null
  final int port;
  final bool isServerMode;
  final Function(List<int>)? onDataReceived;
  final Function()? onConnected;
  final Function()? onDisconnected;
  final Function()? onConnectionFailed;

  RawDatagramSocket? _socket;
  StreamSubscription? _dataSubscription;
  bool _isDisconnected = false;
  bool _connectedOnce = false;
  InternetAddress? _targetAddress;

  UdpDataPoller({
    this.host,
    required this.port,
    this.isServerMode = true,
    this.onDataReceived,
    this.onConnected,
    this.onDisconnected,
    this.onConnectionFailed,
  });

  /// 开始接收数据
  Future<void> startReceiving() async {
    try {
      if (isServerMode) {
        // 服务器模式：绑定到指定Port
        _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
      } else {
        // 客户端模式：使用系统分配的Port
        _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
        if (host != null) {
          _targetAddress = InternetAddress(host!);
        }
      }

      _connectedOnce = true;
      _isDisconnected = false;

      onConnected?.call();

      // 监听数据
      _dataSubscription = _socket!.listen(
        (RawSocketEvent event) {
          if (event == RawSocketEvent.read && !_isDisconnected) {
            Datagram? datagram = _socket!.receive();
            if (datagram != null && datagram.data.isNotEmpty) {
              // 如果是客户端模式，记录目标地址
              if (!isServerMode && _targetAddress == null) {
                _targetAddress = datagram.address;
              }
              onDataReceived?.call(datagram.data);
            }
          }
        },
        onError: (error) {
          print('UDP数据接收错误: $error');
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
      print('UDP连接失败: $e');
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
      InternetAddress? target = _targetAddress;
      int targetPort = port;

      // 如果是服务器模式但没有目标地址，无法发送
      if (isServerMode && target == null) {
        print('UDP服务器模式：无法发送数据，没有目标地址');
        return;
      }

      // 如果是客户端模式，使用构造时指定的地址
      if (!isServerMode && host != null && _targetAddress == null) {
        target = InternetAddress(host!);
      }

      if (target != null) {
        _socket!.send(data, target, targetPort);
      }
    } catch (e) {
      print('UDP写入数据失败: $e');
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
