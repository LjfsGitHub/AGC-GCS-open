import 'dart:async';
import 'dart:io';
import '../../utils/app_text.dart';

/// UDP服务器
/// 用于UDP服务器模式，可以接收和广播数据
class UdpServer {
  final int port;
  final Function(List<int>, InternetAddress, int)? onDataReceived;

  RawDatagramSocket? _socket;
  StreamSubscription? _dataSubscription;
  bool _running = false;
  final Set<ClientInfo> _connectedClients = {};

  UdpServer({
    required this.port,
    this.onDataReceived,
  });

  /// 启动服务器
  Future<void> start() async {
    try {
      _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
      _running = true;

      print('UDP服务器已启动，Port：$port');

      _dataSubscription = _socket!.listen(
        (RawSocketEvent event) {
          if (event == RawSocketEvent.read) {
            Datagram? datagram = _socket!.receive();
            if (datagram != null) {
              // 记录已连接的客户端
              _connectedClients.add(ClientInfo(
                datagram.address,
                datagram.port,
              ));

              // 处理接收到的数据
              if (datagram.data.isNotEmpty) {
                onDataReceived?.call(
                  datagram.data,
                  datagram.address,
                  datagram.port,
                );

                // 处理请求并广播响应
                List<int> responseData = handleRequest(datagram.data);
                broadcast(responseData);
              }
            }
          }
        },
        onError: (error) {
          print('UDP服务器错误: $error');
        },
      );
    } catch (e) {
      print('UDP服务器启动失败: $e');
    }
  }

  /// 处理请求数据
  /// 子类可以重写此方法以实现自定义处理逻辑
  List<int> handleRequest(List<int> requestData) {
    // 默认实现：简单地回传收到的数据
    String response = '${AppText.ui('服务器收到：')}${String.fromCharCodes(requestData)}';
    return response.codeUnits;
  }

  /// 向所有已连接的客户端广播消息
  void broadcast(List<int> data) {
    for (ClientInfo client in _connectedClients) {
      sendData(client.address, client.port, data);
    }
  }

  /// 发送UDP数据到指定客户端
  void sendData(InternetAddress address, int port, List<int> data) {
    if (_socket != null && _running) {
      try {
        _socket!.send(data, address, port);
        print('数据已发送，长度：${data.length} 到 $address:$port');
      } catch (e) {
        print('发送UDP数据时出错: $e');
      }
    }
  }

  /// 停止服务器
  void stop() {
    _running = false;
    _dataSubscription?.cancel();
    _dataSubscription = null;
    _socket?.close();
    _socket = null;
    _connectedClients.clear();
    print('UDP服务器已停止');
  }
}

/// 客户端信息
class ClientInfo {
  final InternetAddress address;
  final int port;

  ClientInfo(this.address, this.port);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClientInfo &&
          runtimeType == other.runtimeType &&
          address == other.address &&
          port == other.port;

  @override
  int get hashCode => address.hashCode ^ port.hashCode;
}
