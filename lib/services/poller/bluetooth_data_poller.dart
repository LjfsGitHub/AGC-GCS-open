import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'data_poller.dart';

/// 经典蓝牙数据轮询器
/// 用于处理经典蓝牙（Bluetooth Classic）连接
class BluetoothDataPoller implements DataPoller {
  final BluetoothDevice device;
  final BluetoothCharacteristic? characteristic;
  final Function(List<int>)? onDataReceived;
  final Function()? onConnected;
  final Function()? onDisconnected;
  final Function()? onConnectionFailed;

  StreamSubscription? _dataSubscription;
  bool _isDisconnected = false;

  BluetoothDataPoller({
    required this.device,
    this.characteristic,
    this.onDataReceived,
    this.onConnected,
    this.onDisconnected,
    this.onConnectionFailed,
  });

  /// 开始接收数据
  Future<void> startReceiving() async {
    try {
      // 如果特征值支持通知，启用通知
      if (characteristic != null && characteristic!.properties.notify) {
        await characteristic!.setNotifyValue(true);

        // 监听数据
        _dataSubscription = characteristic!.lastValueStream.listen(
          (data) {
            if (!_isDisconnected && data.isNotEmpty) {
              onDataReceived?.call(data);
            }
          },
          onError: (error) {
            print('蓝牙数据接收错误: $error');
            onConnectionFailed?.call();
          },
        );

        onConnected?.call();
      } else {
        // 如果不支持通知，尝试读取
        if (characteristic != null && characteristic!.properties.read) {
          // 定期读取数据
          Timer.periodic(const Duration(milliseconds: 100), (timer) {
            if (_isDisconnected) {
              timer.cancel();
              return;
            }
            characteristic!.read().then((data) {
              if (data.isNotEmpty) {
                onDataReceived?.call(data);
              }
            }).catchError((error) {
              timer.cancel();
              onConnectionFailed?.call();
            });
          });
          onConnected?.call();
        } else {
          onConnectionFailed?.call();
        }
      }
    } catch (e) {
      print('启动蓝牙数据接收失败: $e');
      onConnectionFailed?.call();
    }
  }

  @override
  void disconnect() {
    _isDisconnected = true;
    _dataSubscription?.cancel();
    _dataSubscription = null;
    onDisconnected?.call();
  }

  @override
  void stopThread() {
    _isDisconnected = true;
  }

  @override
  void writeData(List<int> data) {
    if (_isDisconnected || characteristic == null) {
      return;
    }

    if (characteristic!.properties.write ||
        characteristic!.properties.writeWithoutResponse) {
      characteristic!
          .write(
        data,
        withoutResponse: characteristic!.properties.writeWithoutResponse,
      )
          .catchError((error) {
        print('蓝牙写入数据失败: $error');
      });
    }
  }

  @override
  void startThread() {
    _isDisconnected = false;
    startReceiving();
  }
}
