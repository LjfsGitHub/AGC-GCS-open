import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'crsf_platform.dart';

/// Android 原生 CRSF（[com.agc.groundcontrol.CrsfPlugin]）封装。非 Android 下为 no-op。
class CrsfUsbService {
  CrsfUsbService();

  static const MethodChannel _method = MethodChannel('com.agc.groundcontrol/crsf');
  static const EventChannel _events = EventChannel('com.agc.groundcontrol/crsf_events');

  bool get isSupported => crsfUsbPlatformSupported;

  Future<List<Map<String, dynamic>>> getDeviceList() async {
    if (!isSupported) return [];
    final raw = await _method.invokeMethod<List<dynamic>>('getDeviceList');
    if (raw == null) return [];
    return raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> open({
    required int vendorId,
    required int productId,
    int baudRate = 420000,
    String devType = 'serial',
  }) async {
    if (!isSupported) {
      return {'ok': false, 'error': 'not_supported'};
    }
    final r = await _method.invokeMethod<Map<dynamic, dynamic>>('open', {
      'vendorId': vendorId,
      'productId': productId,
      'baudRate': baudRate,
      'devType': devType,
    });
    return Map<String, dynamic>.from(r ?? {});
  }

  Future<void> close() async {
    if (!isSupported) return;
    await _method.invokeMethod<void>('close');
  }

  Future<void> startHeartbeat() async {
    if (!isSupported) return;
    await _method.invokeMethod<void>('startHeartbeat');
  }

  /// 向模块发送参数读探测（字段 0），促使上报设备信息与参数字段列表。
  Future<void> paramProbe() async {
    if (!isSupported) return;
    await _method.invokeMethod<void>('paramProbe');
  }

  Future<void> stopHeartbeat() async {
    if (!isSupported) return;
    await _method.invokeMethod<void>('stopHeartbeat');
  }

  Future<bool> getAuthorized() async {
    if (!isSupported) return false;
    final v = await _method.invokeMethod<bool>('getAuthorized');
    return v ?? false;
  }

  /// 16 通道，CRSF 脉宽 172–1811。
  Future<void> sendChannels(List<int> channels) async {
    if (!isSupported) return;
    if (channels.length < 16) {
      throw ArgumentError('Need 16 channels');
    }
    await _method.invokeMethod<void>('sendChannels', {
      'channels': channels.take(16).toList(),
    });
  }

  Stream<Map<String, dynamic>> events() {
    if (!isSupported) {
      return const Stream.empty();
    }
    return _events.receiveBroadcastStream().map((event) {
      if (event is String) {
        return Map<String, dynamic>.from(jsonDecode(event) as Map);
      }
      if (event is Map) {
        return Map<String, dynamic>.from(event);
      }
      return <String, dynamic>{'type': 'unknown', 'raw': event.toString()};
    });
  }
}
