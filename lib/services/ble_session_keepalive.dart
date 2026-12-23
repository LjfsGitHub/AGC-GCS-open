import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// BLE 会话保活（仅 Android）。
///
/// 连接期间启动一个 `foregroundServiceType=connectedDevice` 的前台服务，
/// 让进程在退到后台后不被系统冻结/回收 —— GATT 链路因此不会断。
/// 用户切出去再回来是"已连接"，而不是"重新连 7 秒"。
///
/// 原生实现：`android/.../ble/BleSessionService.kt`，通道 `com.agc.groundcontrol/ble_session`。
class BleSessionKeepAlive {
  BleSessionKeepAlive._();

  static const MethodChannel _channel =
      MethodChannel('com.agc.groundcontrol/ble_session');

  static bool _active = false;

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  /// 当前是否已启动保活（仅用于内部去重，不保证系统真的没杀）。
  static bool get isActive => _active;

  /// 连接成功后调用。重复调用等价于 update，不会重复起服务。
  static Future<void> start({String? deviceName}) async {
    if (!isSupported) return;
    if (_active) {
      await update(deviceName: deviceName);
      return;
    }
    try {
      await _channel.invokeMethod<void>('start', {
        'title': 'AGC 地面站',
        'text': _text(deviceName),
      });
      _active = true;
    } catch (e) {
      _active = false;
      debugPrint('⚠️ [BLE保活] 启动失败: $e');
    }
  }

  static Future<void> update({String? deviceName}) async {
    if (!isSupported || !_active) return;
    try {
      await _channel.invokeMethod<void>('update', {
        'title': 'AGC 地面站',
        'text': _text(deviceName),
      });
    } catch (e) {
      debugPrint('⚠️ [BLE保活] 更新失败: $e');
    }
  }

  static Future<void> stop() async {
    if (!isSupported) return;
    if (!_active) return;
    _active = false;
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (e) {
      debugPrint('⚠️ [BLE保活] 停止失败: $e');
    }
  }

  static String _text(String? deviceName) {
    final name = (deviceName ?? '').trim();
    if (name.isEmpty) return '保持蓝牙链路在后台不被回收';
    return '已连接 $name · 保持链路';
  }
}
