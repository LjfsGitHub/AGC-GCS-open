import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../connection_service.dart';
import '../usb/usb_board_detector.dart';
import '../windows_bluetooth_service.dart';
import 'agc_automation_telemetry.dart';

HttpServer? _server;
final List<Map<String, dynamic>> _bleScanHits = <Map<String, dynamic>>[];
StreamSubscription<WindowsBleDevice>? _bleScanSub;

String _enumName(Object value) => value.toString().split('.').last;

Map<String, dynamic> _ok(Map<String, dynamic> data) {
  return {
    'ok': true,
    'data': data,
    'timestamp': DateTime.now().toUtc().toIso8601String(),
  };
}

Map<String, dynamic> _fail(String code, String message, [Map<String, dynamic>? data]) {
  return {
    'ok': false,
    'code': code,
    'message': message,
    'data': data ?? <String, dynamic>{},
    'timestamp': DateTime.now().toUtc().toIso8601String(),
  };
}

Future<void> _writeJson(HttpRequest req, int status, Map<String, dynamic> payload) async {
  req.response.statusCode = status;
  req.response.headers.contentType = ContentType.json;
  req.response.write(jsonEncode(payload));
  await req.response.close();
}

Future<Map<String, dynamic>> _readBodyJson(HttpRequest req) async {
  final raw = await utf8.decoder.bind(req).join();
  if (raw.trim().isEmpty) return <String, dynamic>{};
  final parsed = jsonDecode(raw);
  if (parsed is Map<String, dynamic>) return parsed;
  return <String, dynamic>{};
}

/// 自动化专用的指针注入：直接走 Flutter 的 pointer 管线。
///
/// 为什么不用 Windows 的 SendInput/mouse_event：
/// 1. 这台机器上注入的鼠标键事件经常收不到（窗口已在前台、hover 正常），
///    键盘却可以，属于宿主环境问题，不能拿来判断 App 有没有卡死；
/// 2. 鼠标 pointer id 在 Windows 上恒为 1，一旦某个 down 丢了 up，后续所有
///    点击都会被丢掉 —— 注入方自己也可能把 App 打成“点不动”。
/// 这里每次用**新的 pointer id**，并在同一帧内补发 up，等价于一次真实点击。
int _autoPointerSeq = 10000;

Future<Map<String, dynamic>> _injectTap(double x, double y) async {
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final position = Offset(x, y);
  final id = _autoPointerSeq++;
  final binding = WidgetsBinding.instance;
  // 真机序列：Added → Hover → Down → Up → Removed。
  // 少了 Added/Hover 时，带 MouseRegion/悬停态的按钮收不到进入事件，
  // 页面里就有“点按钮没反应、左侧导航却能点”的怪现象。
  binding.handlePointerEvent(PointerAddedEvent(
    pointer: id,
    position: position,
    kind: PointerDeviceKind.mouse,
  ));
  binding.handlePointerEvent(PointerHoverEvent(
    pointer: id,
    position: position,
    kind: PointerDeviceKind.mouse,
  ));
  await Future<void>.delayed(const Duration(milliseconds: 40));
  binding.handlePointerEvent(PointerDownEvent(
    pointer: id,
    position: position,
    kind: PointerDeviceKind.mouse,
    buttons: kPrimaryMouseButton,
  ));
  await Future<void>.delayed(const Duration(milliseconds: 40));
  binding.handlePointerEvent(PointerUpEvent(
    pointer: id,
    position: position,
    kind: PointerDeviceKind.mouse,
  ));
  await Future<void>.delayed(const Duration(milliseconds: 20));
  binding.handlePointerEvent(PointerRemovedEvent(
    pointer: id,
    position: position,
    kind: PointerDeviceKind.mouse,
  ));
  return _ok({
    'tapped': [x, y],
    'view': [view.physicalSize.width, view.physicalSize.height],
    'dpr': view.devicePixelRatio,
  });
}

Future<Map<String, dynamic>> _handleCommand(Map<String, dynamic> body) async {
  final action = (body['action'] ?? '').toString().trim();
  final params = (body['params'] is Map<String, dynamic>)
      ? body['params'] as Map<String, dynamic>
      : <String, dynamic>{};
  final connection = ConnectionService();

  if (action == 'tap') {
    final x = (params['x'] as num?)?.toDouble() ?? 0;
    final y = (params['y'] as num?)?.toDouble() ?? 0;
    return _injectTap(x, y);
  }

  if (action == 'status') {
    return _ok({
      'isConnected': connection.isConnected,
      'status': _enumName(connection.status),
      'currentType': _enumName(connection.currentType),
      'usbDeviceName': connection.currentUsbDeviceName,
      'usbBaudrate': connection.currentUsbBaudrate,
    });
  }

  if (action == 'list_usb') {
    final devices = await connection.getUsbDevices();
    return _ok({'devices': devices});
  }

  if (action == 'connect_usb') {
    final deviceName = (params['deviceName'] ?? '').toString().trim();
    final baudrate = (params['baudrate'] is num) ? (params['baudrate'] as num).toInt() : 115200;
    if (deviceName.isEmpty) {
      return _fail('E_INVALID_ARGUMENT', 'deviceName is required');
    }
    final ok = await connection.connectUsb(deviceName, baudrate);
    return ok
        ? _ok({
            'connected': true,
            'status': _enumName(connection.status),
            'currentType': _enumName(connection.currentType),
            'usbDeviceName': connection.currentUsbDeviceName,
            'usbBaudrate': connection.currentUsbBaudrate,
          })
        : _fail('E_CONNECTION_FAILED', 'connectUsb failed', {
            'status': _enumName(connection.status),
            'currentType': _enumName(connection.currentType),
            'usbDeviceName': connection.currentUsbDeviceName,
            'usbBaudrate': connection.currentUsbBaudrate,
          });
  }

  if (action == 'connect_usb_auto') {
    final baudrate = (params['baudrate'] is num) ? (params['baudrate'] as num).toInt() : 115200;
    final devices = await connection.getUsbDevices();
    await UsbBoardDetector.instance.ensureLoaded();
    final found = await UsbBoardDetector.instance.findFirstPixhawkDevice(
      devices,
      allowSikRadio: true,
    );
    if (found == null) {
      return _fail('E_PRECONDITION_NOT_MET', 'no candidate usb device found', {'devices': devices});
    }
    final selected = UsbBoardDetector.instance.connectDeviceName(found.device);
    final effectiveBaud = found.match.baudRate > 0 ? found.match.baudRate : baudrate;
    if (selected.isEmpty) {
      return _fail('E_PRECONDITION_NOT_MET', 'no candidate usb device found', {'devices': devices});
    }
    final ok = await connection.connectUsb(selected, effectiveBaud);
    return ok
        ? _ok({
            'connected': true,
            'selectedDevice': selected,
            'status': _enumName(connection.status),
            'currentType': _enumName(connection.currentType),
            'usbDeviceName': connection.currentUsbDeviceName,
            'usbBaudrate': connection.currentUsbBaudrate,
          })
        : _fail('E_CONNECTION_FAILED', 'connectUsb auto failed', {
            'selectedDevice': selected,
            'status': _enumName(connection.status),
            'currentType': _enumName(connection.currentType),
          });
  }

  if (action == 'disconnect') {
    await connection.disconnect();
    return _ok({
      'disconnected': true,
      'status': _enumName(connection.status),
      'currentType': _enumName(connection.currentType),
    });
  }

  if (action == 'telemetry_snapshot') {
    return _ok(AgcAutomationTelemetry.mavlinkSnapshot(connection));
  }

  if (action == 'request_parameters') {
    final force = params['force'] != false;
    return _ok(AgcAutomationTelemetry.requestParameters(force: force));
  }

  if (action == 'ble_scan') {
    if (!Platform.isWindows) {
      return _fail('E_NOT_SUPPORTED', 'ble_scan is Windows-only');
    }
    final seconds =
        (params['seconds'] is num) ? (params['seconds'] as num).toInt() : 12;
    final nameContains =
        (params['nameContains'] ?? '').toString().trim().toLowerCase();
    final svc = WindowsBluetoothService()..initialize();
    await _bleScanSub?.cancel();
    _bleScanHits.clear();
    _bleScanSub = svc.onDeviceFound.listen((d) {
      final hit = {
        'deviceId': d.deviceId,
        'deviceName': d.deviceName,
        'rssi': d.rssi,
        'isConnectable': d.isConnectable,
      };
      _bleScanHits.removeWhere((e) => e['deviceId'] == d.deviceId);
      _bleScanHits.add(hit);
    });
    final started = await svc.startScan();
    if (!started) {
      await _bleScanSub?.cancel();
      _bleScanSub = null;
      return _fail('E_SCAN_FAILED', 'Windows BLE startScan returned false');
    }
    await Future<void>.delayed(Duration(seconds: seconds.clamp(3, 30)));
    await svc.stopScan();
    await _bleScanSub?.cancel();
    _bleScanSub = null;
    final hits = nameContains.isEmpty
        ? List<Map<String, dynamic>>.from(_bleScanHits)
        : _bleScanHits
            .where((e) =>
                (e['deviceName'] ?? '').toString().toLowerCase().contains(nameContains))
            .toList();
    return _ok({
      'seconds': seconds,
      'totalSeen': _bleScanHits.length,
      'devices': hits,
    });
  }

  if (action == 'ble_connect') {
    if (!Platform.isWindows) {
      return _fail('E_NOT_SUPPORTED', 'ble_connect is Windows-only');
    }
    var deviceId = (params['deviceId'] ?? '').toString().trim();
    final nameContains =
        (params['nameContains'] ?? '').toString().trim().toLowerCase();
    if (deviceId.isEmpty && nameContains.isNotEmpty) {
      // 先短扫找设备
      final scan = await _handleCommand({
        'action': 'ble_scan',
        'params': {'seconds': 10, 'nameContains': nameContains},
      });
      final data = (scan['data'] is Map<String, dynamic>)
          ? scan['data'] as Map<String, dynamic>
          : <String, dynamic>{};
      final devices = (data['devices'] is List) ? data['devices'] as List : const [];
      if (devices.isNotEmpty && devices.first is Map) {
        deviceId = (devices.first as Map)['deviceId']?.toString() ?? '';
      }
    }
    if (deviceId.isEmpty) {
      return _fail('E_INVALID_ARGUMENT', 'deviceId or nameContains required');
    }
    final ok = await connection.connectWindowsBluetooth(deviceId);
    return ok
        ? _ok({
            'connected': true,
            'deviceId': deviceId,
            'status': _enumName(connection.status),
            'currentType': _enumName(connection.currentType),
            'telemetry': AgcAutomationTelemetry.mavlinkSnapshot(connection),
          })
        : _fail('E_CONNECTION_FAILED', 'connectWindowsBluetooth failed', {
            'deviceId': deviceId,
            'status': _enumName(connection.status),
          });
  }

  if (action == 'aet_datalink_probe') {
    final includePeers = params['includePeers'] != false;
    final includePing = params['includePing'] != false;
    if (!connection.isConnected) {
      return _fail('E_PRECONDITION_NOT_MET', 'USB not connected');
    }
    final probe = await AgcAutomationTelemetry.aetDatalinkProbe(
      connection,
      includePeers: includePeers,
      includePing: includePing,
    );
    return _ok(probe);
  }

  return _fail('E_NOT_SUPPORTED', 'unsupported action: $action');
}

Future<void> agcStartAutomationBridgeIfNeeded() async {
  if (!Platform.isWindows) return;
  if (_server != null) return;

  try {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 19090);
  } catch (e) {
    debugPrint('⚠️ [AGC Automation Bridge] bind failed: $e');
    return;
  }

  _server!.listen((HttpRequest req) async {
    try {
      if (req.method == 'GET' && req.uri.path == '/health') {
        await _writeJson(req, 200, _ok({'service': 'agc_automation_bridge', 'version': '0.1'}));
        return;
      }
      if (req.method == 'POST' && req.uri.path == '/command') {
        final body = await _readBodyJson(req);
        final result = await _handleCommand(body);
        await _writeJson(req, 200, result);
        return;
      }
      await _writeJson(req, 404, _fail('E_NOT_FOUND', 'endpoint not found'));
    } catch (e) {
      await _writeJson(req, 500, _fail('E_INTERNAL', 'bridge exception: $e'));
    }
  });

  debugPrint('✅ [AGC Automation Bridge] listening on http://127.0.0.1:19090');
}

