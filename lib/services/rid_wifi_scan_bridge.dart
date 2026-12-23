import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Android Wi‑Fi 桥：EventChannel 推送载荷字节（Beacon Vendor IE 或 NaN serviceSpecificInfo）。
/// API 33+ 走 Beacon 扫描 IE；API 26+ 且硬件支持时并行 **Wi‑Fi NaN** 订阅 `org.opendroneid.remoteid`。
/// iOS 无等价能力；iOS 仅 BLE（见 [RidBleScanService]）。
class RidWifiScanBridge {
  RidWifiScanBridge._();
  static final RidWifiScanBridge instance = RidWifiScanBridge._();

  static const MethodChannel _method =
      MethodChannel('com.agc.groundcontrol/rid_wifi_scan');
  static const EventChannel _events =
      EventChannel('com.agc.groundcontrol/rid_wifi_scan_events');

  StreamSubscription<dynamic>? _sub;
  void Function(Map<dynamic, dynamic> payload)? onPayload;

  bool get supported => Platform.isAndroid;

  Future<void> start() async {
    if (!supported) return;
    await _sub?.cancel();
    _sub = null;
    // 先停原生侧再监听，避免上一次未完全释放的 NaN/扫描与本次叠加。
    try {
      await _method.invokeMethod<void>('stop');
    } catch (_) {}
    _sub = _events.receiveBroadcastStream().listen((event) {
      if (event is Map && onPayload != null) {
        onPayload!(event);
      }
    }, onError: (_) {});
    await _method.invokeMethod<void>('start');
  }

  Future<void> stop() async {
    if (!supported) return;
    await _sub?.cancel();
    _sub = null;
    try {
      await _method.invokeMethod<void>('stop');
    } catch (_) {}
  }
}
