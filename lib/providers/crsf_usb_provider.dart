import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../services/crsf_usb_service.dart';

/// USB ELRS/CRSF 连接状态与遥测（全Apply单例，由 [ChangeNotifierProvider] 提供）。
class CrsfUsbProvider extends ChangeNotifier {
  CrsfUsbProvider() : _service = CrsfUsbService();

  final CrsfUsbService _service;
  StreamSubscription<Map<String, dynamic>>? _sub;
  DateTime? _lastLinkNotifyAt;

  bool _open = false;
  bool get isOpen => _open;

  bool _authorized = false;
  bool get isAuthorized => _authorized;

  Map<String, dynamic>? _lastDevice;
  Map<String, dynamic>? get lastDeviceInfo => _lastDevice;

  Map<String, dynamic>? _lastLink;
  Map<String, dynamic>? get lastLinkStatistics => _lastLink;

  /// 与 [ElrsConfigActivity] `SenderThread.setTemporaryRate(50)` 类似：ELRS 模块参数页扫参/读写时拉低 RC 包频，为参数帧让出带宽。
  bool _elrsModuleParamTrafficHeavy = false;
  bool get elrsModuleParamTrafficHeavy => _elrsModuleParamTrafficHeavy;

  void setElrsModuleParamTrafficHeavy(bool v) {
    if (_elrsModuleParamTrafficHeavy == v) return;
    _elrsModuleParamTrafficHeavy = v;
    notifyListeners();
  }

  /// [ElrsTransmitterControlOverlay] 定时发送 CRSF 通道的周期（ms）；重载时为 50，平时 40。
  int get elrsRcChannelPeriodMs => _elrsModuleParamTrafficHeavy ? 50 : 40;

  String? _lastError;
  String? get lastError => _lastError;

  bool get isSupported => _service.isSupported;

  void _setError(String? e) {
    _lastError = e;
    notifyListeners();
  }

  /// 原生侧已关闭 USB（拔线、写失败等），与 [disconnect] 区分：不再次调用 [CrsfUsbService.close]。
  void _markNativeUsbGone() {
    _open = false;
    _authorized = false;
    _lastDevice = null;
    _lastLink = null;
    _lastLinkNotifyAt = null;
    notifyListeners();
  }

  Future<void> refreshDeviceList() async {
    if (!_service.isSupported) return;
    try {
      _devices = await _service.getDeviceList();
      notifyListeners();
    } catch (e) {
      _setError(e.toString());
    }
  }

  List<Map<String, dynamic>> _devices = [];
  List<Map<String, dynamic>> get usbDevices => List.unmodifiable(_devices);

  /// 请求模块推送设备信息 / 参数目录（与 Android [CrsfPlugin.paramProbe] 对应）。
  Future<void> paramProbe() async {
    if (!_open) return;
    try {
      await _service.paramProbe();
    } on PlatformException catch (e) {
      if (e.code == 'not_connected') {
        _markNativeUsbGone();
        _setError(e.message ?? 'not_connected');
      }
    } catch (_) {}
  }

  Future<void> _postConnectParamProbes() async {
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!_open) return;
    await paramProbe();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!_open) return;
    await paramProbe();
  }

  Future<void> connect({
    required int vendorId,
    required int productId,
    int baudRate = 420000,
  }) async {
    if (!_service.isSupported) {
      _setError('crsf_not_supported');
      return;
    }
    _setError(null);
    try {
      await _sub?.cancel();
      _sub = null;
      if (_open) {
        await _service.close();
        _open = false;
      }
      final r = await _service.open(
        vendorId: vendorId,
        productId: productId,
        baudRate: baudRate,
        devType: 'serial',
      );
      if (r['ok'] == true) {
        _open = true;
        _authorized = (r['authorized'] as bool?) ?? false;
        _lastLinkNotifyAt = null;
        await _service.startHeartbeat();
        _listen();
        notifyListeners();
        unawaited(_postConnectParamProbes());
      } else {
        _setError(r['error']?.toString() ?? 'open_failed');
      }
    } catch (e) {
      _open = false;
      _setError(e.toString());
    }
  }

  void _listen() {
    _sub = _service.events().listen((m) {
      final t = m['type'] as String?;
      var shouldNotify = false;
      if (t == 'usbLinkLost') {
        unawaited(_sub?.cancel());
        _sub = null;
        _markNativeUsbGone();
        _setError(m['reason']?.toString() ?? 'usb_link_lost');
        return;
      }
      if (t == 'closed') {
        unawaited(_sub?.cancel());
        _sub = null;
        _markNativeUsbGone();
        return;
      }
      if (t == 'linkStatistics') {
        final link = m['link'];
        if (link is Map) {
          _lastLink = Map<String, dynamic>.from(link);
          final now = DateTime.now();
          if (_lastLinkNotifyAt == null ||
              now.difference(_lastLinkNotifyAt!).inMilliseconds >= 200) {
            _lastLinkNotifyAt = now;
            shouldNotify = true;
          }
        }
      } else if (t == 'deviceInfo') {
        final d = m['device'];
        if (d is Map) {
          _lastDevice = Map<String, dynamic>.from(d);
          shouldNotify = true;
        }
      } else if (t == 'paramEntry') {
        // 参数读取事件，用于调试（paramRead 主要走阻塞调用，但 stream 也能看到）
        final param = m['param'];
        if (kDebugMode && param is Map) {
          debugPrint(
              '[CRSF] paramEntry field=${param['fieldIndex']} kind=${param['kind']} name=${param['name']} valid=${param['valid']}');
        }
      } else if (t == 'opened') {
        final nextAuthorized = (m['authorized'] as bool?) ?? false;
        if (_authorized != nextAuthorized) {
          _authorized = nextAuthorized;
          shouldNotify = true;
        }
      } else if (m['type'] == 'raw' || m['frameType'] != null) {
        // 遥测帧，忽略高频调试
        if (kDebugMode && m['parseError'] != null) {
          debugPrint('[CRSF] ${m['parseError']}');
        }
      }
      if (shouldNotify) {
        notifyListeners();
      }
    }, onError: (e) {
      _setError(e.toString());
    });
  }

  Future<void> disconnect() async {
    _setError(null);
    try {
      await _sub?.cancel();
      _sub = null;
      if (_service.isSupported) {
        try {
          await _service.stopHeartbeat();
        } catch (_) {}
        await _service.close();
      }
      _open = false;
      _lastDevice = null;
      _lastLink = null;
    } catch (e) {
      _setError(e.toString());
    } finally {
      notifyListeners();
    }
  }

  /// 16 路 CRSF 脉宽（172–1811）。
  Future<void> sendChannels(List<int> channels) async {
    if (!_open || channels.length < 16) return;
    try {
      await _service.sendChannels(channels);
    } on PlatformException catch (e) {
      if (e.code == 'not_connected') {
        _markNativeUsbGone();
      }
      _setError(e.message ?? e.toString());
    } catch (e) {
      _setError(e.toString());
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    if (_open && _service.isSupported) {
      unawaited(_service.close());
    }
    super.dispose();
  }
}
