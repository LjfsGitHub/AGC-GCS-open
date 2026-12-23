import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android USB 设备插入类型（与 MainActivity.classifyUsbAttachCategory 一致）。
enum UsbAttachCategory {
  uvc,
  wifi,
  serial,
  dfu,
  crsf,
  unknown;

  static UsbAttachCategory parse(String? raw) {
    switch (raw?.toLowerCase()) {
      case 'uvc':
        return UsbAttachCategory.uvc;
      case 'wifi':
        return UsbAttachCategory.wifi;
      case 'serial':
        return UsbAttachCategory.serial;
      case 'dfu':
        return UsbAttachCategory.dfu;
      case 'crsf':
        return UsbAttachCategory.crsf;
      default:
        return UsbAttachCategory.unknown;
    }
  }
}

class UsbAttachEvent {
  const UsbAttachEvent({
    required this.category,
    required this.deviceId,
    required this.deviceName,
    required this.launchedFromIntent,
    required this.hasPermission,
    this.vendorId,
    this.productId,
  });

  final UsbAttachCategory category;
  final String deviceId;
  final String deviceName;
  final bool launchedFromIntent;
  final bool hasPermission;
  final int? vendorId;
  final int? productId;
}

/// 监听 Android 端 USB 设备插入（系统「用 AGC 打开」、应用内 Broadcast、后台通知）。
class UsbAttachService {
  UsbAttachService._();
  static final UsbAttachService instance = UsbAttachService._();

  static const EventChannel _channel =
      EventChannel('com.agc.groundcontrol/usb_attach_events');

  final StreamController<UsbAttachEvent> _controller =
      StreamController<UsbAttachEvent>.broadcast();

  Stream<UsbAttachEvent> get onAttach => _controller.stream;

  StreamSubscription<dynamic>? _sub;

  void start() {
    if (!Platform.isAndroid || _sub != null) return;
    _sub = _channel.receiveBroadcastStream().listen(
      (dynamic raw) {
        if (raw is! Map) return;
        if (raw['event']?.toString() != 'onUsbDeviceAttached') return;
        final deviceId = raw['deviceId']?.toString() ?? '';
        if (deviceId.isEmpty) return;
        final category = UsbAttachCategory.parse(raw['category']?.toString());
        if (category == UsbAttachCategory.unknown) return;
        _controller.add(
          UsbAttachEvent(
            category: category,
            deviceId: deviceId,
            deviceName: raw['deviceName']?.toString() ?? 'USB Device',
            launchedFromIntent: raw['launchedFromIntent'] == true,
            hasPermission: raw['hasPermission'] == true,
            vendorId: raw['vendorId'] is int ? raw['vendorId'] as int : null,
            productId: raw['productId'] is int ? raw['productId'] as int : null,
          ),
        );
      },
      onError: (Object e) {
        debugPrint('⚠️ [USB Attach] EventChannel: $e');
      },
    );
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
  }
}
