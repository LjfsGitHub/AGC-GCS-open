import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'connection_service.dart';
import 'storage_service.dart';
import 'windows_virtual_serial_bridge.dart';
import '../utils/app_text.dart';

/// 4G 数传 ↔ Windows 虚拟 COM 双向字节透传（协议无关）。
class DtuPassthroughBridgeService extends ChangeNotifier {
  DtuPassthroughBridgeService._();
  static final DtuPassthroughBridgeService instance =
      DtuPassthroughBridgeService._();

  final ConnectionService _connectionService = ConnectionService();
  final StorageService _storage = StorageService();
  final WindowsVirtualSerialBridge _serial = WindowsVirtualSerialBridge.instance;

  StreamSubscription<List<int>>? _dtuSub;
  StreamSubscription<List<int>>? _serialSub;
  bool _active = false;
  String? _lastError;
  String? _lastErrorCode;
  bool _portOpen = false;

  bool get isSupported => Platform.isWindows;
  bool get isActive => _active;
  bool get isPortOpen => _portOpen;
  String? get lastError => _lastError;
  String? get lastErrorCode => _lastErrorCode;

  String get internalPort =>
      _storage.getString(StorageService.dtuBridgeInternalPortKey) ??
      StorageService.defaultDtuBridgeInternalPort;

  String get externalPortHint =>
      _storage.getString(StorageService.dtuBridgeExternalPortKey) ??
      StorageService.defaultDtuBridgeExternalPort;

  bool get canStart {
    if (!isSupported) return false;
    if (_active) return false;
    return _connectionService.isConnected &&
        _connectionService.currentType == ConnectionType.dtuCloud ||
        _connectionService.currentType == ConnectionType.mavlinkRemote;
  }

  Future<bool> isCom0comInstalled() => _serial.isCom0comInstalled();

  Future<bool> portExists(String portName) => _serial.portExists(portName);

  /// 从注册表读取 com0com CNCA0/CNCB0 配对端口。
  Future<(String, String)?> detectCom0comPair() =>
      _serial.getCom0comPairPorts();

  /// 若已保存端口不可用但系统存在 com0com 配对，则同步为实际 COM 名。
  Future<void> syncPortsFromCom0comPair() async {
    if (!isSupported) return;
    if (!await _serial.isCom0comInstalled()) return;
    final pair = await _serial.getCom0comPairPorts();
    if (pair == null) return;

    await _storage.init();
    final savedInternal =
        _storage.getString(StorageService.dtuBridgeInternalPortKey) ??
            StorageService.defaultDtuBridgeInternalPort;
    final savedExternal =
        _storage.getString(StorageService.dtuBridgeExternalPortKey) ??
            StorageService.defaultDtuBridgeExternalPort;

    final internalExists = await _serial.portExists(savedInternal);
    final externalExists = await _serial.portExists(savedExternal);
    var internal = savedInternal;
    var external = savedExternal;

    if (!internalExists || internal != pair.$1) {
      internal = pair.$1;
    }
    if (!externalExists || external != pair.$2) {
      external = pair.$2;
    }

    if (internal == savedInternal && external == savedExternal) return;

    await setPortNames(internalPort: internal, externalHint: external);
  }

  Future<void> setPortNames({
    required String internalPort,
    required String externalHint,
  }) async {
    await _storage.init();
    await _storage.setString(
      StorageService.dtuBridgeInternalPortKey,
      internalPort.trim(),
    );
    await _storage.setString(
      StorageService.dtuBridgeExternalPortKey,
      externalHint.trim(),
    );
    notifyListeners();
  }

  Future<bool> probeInternalPort() async {
    if (!isSupported) return false;
    _lastError = null;
    _lastErrorCode = null;
    if (!await _serial.isCom0comInstalled()) {
      _lastErrorCode = 'COM0COM_MISSING';
      notifyListeners();
      return false;
    }
    final ok = await _serial.probePort(internalPort);
    if (!ok) {
      _lastErrorCode = 'PORT_NOT_FOUND';
      notifyListeners();
    }
    return ok;
  }

  Future<bool> start() async {
    if (!canStart) {
      _lastError = AppText.ui('4G 数传未连接');
      _lastErrorCode = 'NOT_CONNECTED';
      notifyListeners();
      return false;
    }
    _lastError = null;
    _lastErrorCode = null;

    if (!await _serial.isCom0comInstalled()) {
      _lastErrorCode = 'COM0COM_MISSING';
      notifyListeners();
      return false;
    }

    if (!await _serial.probePort(internalPort)) {
      _lastErrorCode = 'PORT_NOT_FOUND';
      notifyListeners();
      return false;
    }

    try {
      await _serial.openPort(internalPort);
      _portOpen = true;
      _active = true;
      _connectionService.setDtuPassthroughBridgeActive(true);

      _dtuSub = _connectionService.dataStream?.listen(_onDtuDownstream);
      _serialSub = _serial.onData.listen(_onSerialUpstream);

      if (kDebugMode) {
        debugPrint(
            '[DtuBridge] started internal=$internalPort externalHint=$externalPortHint');
      }
      notifyListeners();
      return true;
    } on VirtualSerialBridgeException catch (e) {
      _lastError = e.message;
      _lastErrorCode = e.code;
      await _cleanup();
      notifyListeners();
      return false;
    } catch (e) {
      _lastError = e.toString();
      _lastErrorCode = 'OPEN_FAILED';
      await _cleanup();
      notifyListeners();
      return false;
    }
  }

  Future<void> stop() async {
    await _cleanup();
    notifyListeners();
  }

  void onConnectionChanged() {
    if (_active &&
        (!_connectionService.isConnected ||
            (_connectionService.currentType != ConnectionType.dtuCloud &&
                _connectionService.currentType != ConnectionType.mavlinkRemote))) {
      unawaited(stop());
    }
  }

  Future<void> _cleanup() async {
    _active = false;
    _connectionService.setDtuPassthroughBridgeActive(false);
    await _dtuSub?.cancel();
    _dtuSub = null;
    await _serialSub?.cancel();
    _serialSub = null;
    await _serial.closePort();
    _portOpen = false;
  }

  void _onDtuDownstream(List<int> data) {
    if (!_active || data.isEmpty) return;
    unawaited(_serial.write(data));
  }

  void _onSerialUpstream(List<int> data) {
    if (!_active || data.isEmpty) return;
    if (!_connectionService.isConnected) return;
    unawaited(_connectionService.sendData(data));
  }
}
