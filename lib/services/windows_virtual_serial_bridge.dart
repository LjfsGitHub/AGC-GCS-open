import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 虚拟串口打开失败（含原生 error code）。
class VirtualSerialBridgeException implements Exception {
  final String code;
  final String message;
  final String portName;

  const VirtualSerialBridgeException({
    required this.code,
    required this.message,
    required this.portName,
  });

  @override
  String toString() => 'VirtualSerialBridgeException($code, $message)';
}

/// Windows 虚拟/物理 COM 口桥接（非 Windows 为 no-op）。
class WindowsVirtualSerialBridge {
  WindowsVirtualSerialBridge._();
  static final WindowsVirtualSerialBridge instance =
      WindowsVirtualSerialBridge._();

  static const MethodChannel _channel =
      MethodChannel('com.agc.groundcontrol/virtual_serial_bridge');
  static const EventChannel _dataChannel =
      EventChannel('com.agc.groundcontrol/virtual_serial_bridge/data');

  StreamSubscription<dynamic>? _dataSub;
  final StreamController<List<int>> _rxController =
      StreamController<List<int>>.broadcast();

  Stream<List<int>> get onData => _rxController.stream;

  bool get isSupported => Platform.isWindows;

  Future<bool> isCom0comInstalled() async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('isCom0comInstalled');
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> portExists(String portName) async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('portExists', {
        'portName': portName,
      });
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Future<List<String>> listComPorts() async {
    if (!isSupported) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('listComPorts');
      if (raw == null) return const [];
      return raw.map((e) => e.toString()).toList();
    } catch (_) {
      return const [];
    }
  }

  /// 读取 com0com 默认配对 CNCA0/CNCB0 的 COM 名；未配置时返回 null。
  Future<(String, String)?> getCom0comPairPorts() async {
    if (!isSupported) return null;
    try {
      final raw =
          await _channel.invokeMethod<Map<dynamic, dynamic>>('getCom0comPair');
      if (raw == null) return null;
      final a = raw['portA']?.toString();
      final b = raw['portB']?.toString();
      if (a == null || b == null || a.isEmpty || b.isEmpty) return null;
      return (a, b);
    } catch (_) {
      return null;
    }
  }

  Future<bool> probePort(String portName, {int baudRate = 115200}) async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('probePort', {
        'portName': portName,
        'baudRate': baudRate,
      });
      return ok == true;
    } on PlatformException catch (e) {
      if (kDebugMode) {
        debugPrint('[VirtualSerial] probePort failed: $e');
      }
      return false;
    }
  }

  /// 确保 EventChannel 已订阅（仅在首次 open 时订阅，recovery 不重订阅）。
  Future<void> _ensureDataStream() async {
    if (_dataSub != null) return;
    _dataSub = _dataChannel.receiveBroadcastStream().listen(
      (event) {
        if (event is Uint8List) {
          _rxController.add(event);
        } else if (event is List) {
          _rxController.add(List<int>.from(event));
        }
      },
      onError: (Object e) {
        if (kDebugMode) {
          debugPrint('[VirtualSerial] data stream error: $e');
        }
      },
    );
  }

  Future<void> openPort(String portName,
      {int baudRate = 115200, bool resetOnConnect = false}) async {
    if (!isSupported) {
      throw UnsupportedError('Virtual serial bridge is Windows-only');
    }
    await _ensureDataStream();
    try {
      await _channel.invokeMethod<void>('openPort', {
        'portName': portName,
        'baudRate': baudRate,
        'resetOnConnect': resetOnConnect,
      });
    } on PlatformException catch (e) {
      await _dataSub?.cancel();
      _dataSub = null;
      throw VirtualSerialBridgeException(
        code: e.code,
        message: e.message ?? e.toString(),
        portName: portName,
      );
    }
  }

  /// 写入失败 recovery：仅重置原生句柄/读线程，不取消 EventChannel 订阅。
  Future<void> reopenPort(String portName, {int baudRate = 115200}) async {
    if (!isSupported) {
      throw UnsupportedError('Virtual serial bridge is Windows-only');
    }
    try {
      await _channel.invokeMethod<void>('reopenPort', {
        'portName': portName,
        'baudRate': baudRate,
      });
    } on PlatformException catch (e) {
      throw VirtualSerialBridgeException(
        code: e.code,
        message: e.message ?? e.toString(),
        portName: portName,
      );
    }
  }

  Future<void> closePort() async {
    await _dataSub?.cancel();
    _dataSub = null;
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('closePort');
    } catch (_) {}
  }

  Future<bool> write(List<int> data) async {
    if (!isSupported || data.isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('write', {
        'data': Uint8List.fromList(data),
      });
      return ok == true;
    } on PlatformException catch (e) {
      if (kDebugMode) {
        debugPrint(
            '[VirtualSerial] write failed: ${e.code} ${e.message ?? e}');
      }
      return false;
    }
  }

  Future<bool> isOpen() async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('isOpen');
      return ok == true;
    } catch (_) {
      return false;
    }
  }
}
