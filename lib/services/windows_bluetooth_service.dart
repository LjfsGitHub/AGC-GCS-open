import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../utils/app_text.dart';

/// Windows BLE 设备信息
class WindowsBleDevice {
  final String deviceId;
  final String deviceName;
  final int rssi;
  final bool isConnectable;

  WindowsBleDevice({
    required this.deviceId,
    required this.deviceName,
    required this.rssi,
    required this.isConnectable,
  });

  factory WindowsBleDevice.fromMap(Map<dynamic, dynamic> map) {
    return WindowsBleDevice(
      deviceId: map['deviceId'] as String? ?? '',
      deviceName: map['deviceName'] as String? ?? AppText.ui('未知设备'),
      rssi: map['rssi'] as int? ?? 0,
      isConnectable: map['isConnectable'] as bool? ?? false,
    );
  }
}

/// Windows 蓝牙连接状态
enum WindowsBleConnectionState {
  disconnected,
  connecting,
  connected,
  error,
}

/// Windows 蓝牙服务
/// 用于处理 Windows 平台的 BLE 蓝牙操作
class WindowsBluetoothService {
  static const MethodChannel _channel =
      MethodChannel('com.agc.groundcontrol/windows_bluetooth');

  static final WindowsBluetoothService _instance =
      WindowsBluetoothService._internal();
  factory WindowsBluetoothService() => _instance;
  WindowsBluetoothService._internal();

  // 设备发现回调
  final StreamController<WindowsBleDevice> _deviceFoundController =
      StreamController<WindowsBleDevice>.broadcast();
  Stream<WindowsBleDevice> get onDeviceFound => _deviceFoundController.stream;

  // 连接状态变化回调
  final StreamController<WindowsBleConnectionState> _connectionStateController =
      StreamController<WindowsBleConnectionState>.broadcast();
  Stream<WindowsBleConnectionState> get onConnectionStateChanged =>
      _connectionStateController.stream;

  // 数据接收回调
  final StreamController<List<int>> _dataReceivedController =
      StreamController<List<int>>.broadcast();
  Stream<List<int>> get onDataReceived => _dataReceivedController.stream;

  bool _isInitialized = false;

  /// 初始化服务（设置方法调用处理器）
  void initialize() {
    if (_isInitialized) return;

    _channel.setMethodCallHandler((call) async {
      try {
        if (call.method == 'onDeviceFound') {
          final deviceMap = call.arguments as Map<dynamic, dynamic>?;
          if (deviceMap != null) {
            final device = WindowsBleDevice.fromMap(deviceMap);
            _deviceFoundController.add(device);
          }
        } else if (call.method == 'onConnectionStateChanged') {
          final stateMap = call.arguments as Map<dynamic, dynamic>?;
          if (stateMap != null) {
            final stateStr = stateMap['state'] as String? ?? 'disconnected';
            WindowsBleConnectionState state;
            switch (stateStr) {
              case 'connecting':
                state = WindowsBleConnectionState.connecting;
                break;
              case 'connected':
                state = WindowsBleConnectionState.connected;
                break;
              case 'error':
                state = WindowsBleConnectionState.error;
                break;
              default:
                state = WindowsBleConnectionState.disconnected;
            }
            _connectionStateController.add(state);
          }
        } else if (call.method == 'onDataReceived') {
          final dataList = call.arguments as List<dynamic>?;
          if (dataList != null) {
            final data = dataList.map((e) => (e as int) & 0xFF).toList();
            _dataReceivedController.add(data);
          }
        }
      } catch (e) {
        debugPrint('❌ [Windows蓝牙] 处理回调失败: $e');
      }
    });

    _isInitialized = true;
  }

  /// 开始扫描 BLE 设备
  Future<bool> startScan() async {
    if (!Platform.isWindows) {
      debugPrint('⚠️ [Windows蓝牙] 当前平台不是 Windows');
      return false;
    }

    try {
      initialize();
      final result = await _channel.invokeMethod<bool>('startScan');
      return result ?? false;
    } catch (e) {
      debugPrint('❌ [Windows蓝牙] 开始扫描失败: $e');
      return false;
    }
  }

  /// 停止扫描
  Future<void> stopScan() async {
    if (!Platform.isWindows) return;

    try {
      await _channel.invokeMethod('stopScan');
    } catch (e) {
      debugPrint('❌ [Windows蓝牙] 停止扫描失败: $e');
    }
  }

  /// 连接设备
  Future<bool> connectDevice(String deviceId) async {
    if (!Platform.isWindows) {
      return false;
    }

    try {
      final result = await _channel.invokeMethod<bool>('connectDevice', {
        'deviceId': deviceId,
      });
      return result ?? false;
    } catch (e) {
      debugPrint('❌ [Windows蓝牙] 连接设备失败: $e');
      return false;
    }
  }

  /// 断开连接
  Future<void> disconnectDevice() async {
    if (!Platform.isWindows) return;

    try {
      await _channel.invokeMethod('disconnectDevice');
    } catch (e) {
      debugPrint('❌ [Windows蓝牙] 断开连接失败: $e');
    }
  }

  /// 发送数据
  Future<bool> writeData(List<int> data) async {
    if (!Platform.isWindows) {
      debugPrint('❌ [Windows蓝牙] 当前平台不是Windows');
      return false;
    }

    try {
      // 拉参热路径：禁止每包 debugPrint，否则会拖死 UI isolate。
      final result = await _channel.invokeMethod<bool>('writeData', {
        'data': data,
      });
      final success = result ?? false;
      if (!success) {
        debugPrint('❌ [Windows蓝牙] writeData 返回 false (len=${data.length})');
      }
      return success;
    } catch (e, stackTrace) {
      debugPrint('❌ [Windows蓝牙] 发送数据失败: $e');
      debugPrint('❌ [Windows蓝牙] 堆栈跟踪: $stackTrace');
      return false;
    }
  }

  /// 检查是否已连接
  Future<bool> isConnected() async {
    if (!Platform.isWindows) {
      return false;
    }

    try {
      final result = await _channel.invokeMethod<bool>('isConnected');
      return result ?? false;
    } catch (e) {
      debugPrint('❌ [Windows蓝牙] 检查连接状态失败: $e');
      return false;
    }
  }

  /// 获取已配对设备
  Future<List<WindowsBleDevice>> getBondedDevices() async {
    if (!Platform.isWindows) {
      return [];
    }

    try {
      final result = await _channel.invokeMethod<List>('getBondedDevices');
      if (result == null) {
        return [];
      }

      return result.map((item) {
        return WindowsBleDevice.fromMap(item as Map<dynamic, dynamic>);
      }).toList();
    } catch (e) {
      debugPrint('❌ [Windows蓝牙] 获取已配对设备失败: $e');
      return [];
    }
  }

  /// 清理资源
  void dispose() {
    _deviceFoundController.close();
    _connectionStateController.close();
    _dataReceivedController.close();
    _isInitialized = false;
  }
}
