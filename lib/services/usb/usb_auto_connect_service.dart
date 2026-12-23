import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../connection_service.dart';
import '../storage_service.dart';
import '../../utils/usb_port_priority.dart';
import 'usb_board_detector.dart';

/// QGC 式 USB 自动连接：1s 轮询 + VID/PID 识别 + 二次延迟（规避 bootloader）。
class UsbAutoConnectService {
  UsbAutoConnectService._();
  static final UsbAutoConnectService instance = UsbAutoConnectService._();

  static const int _updateIntervalMs = 1000;

  /// 上次枚举到 0 个串口时的重扫间隔。
  ///
  /// 没有串口设备时没必要每秒跑一遍 Isolate + SetupAPI 全量枚举：那等于每秒
  /// 新建一条 OS 线程，弱机上表现为线程数抖动 + 句柄缓慢增长。插入设备由
  /// 原生 WM_DEVICECHANGE 事件即时唤醒（见 [start]），所以这里放慢不影响手感。
  static const int _idleScanIntervalMs = 3000;

  DateTime? _lastEnumerationAt;
  bool _lastScanFoundDevices = true;
  static const EventChannel _usbEventsChannel =
      EventChannel('com.agc.groundcontrol/usb_serial_events');

  Timer? _timer;
  ConnectionService? _connection;
  StreamSubscription<dynamic>? _deviceAttachSub;
  final Map<String, int> _portWaitList = {};
  bool _tickInProgress = false;
  bool _started = false;
  bool _connectImmediately = false;

  /// 首次发现端口后至少等待的毫秒数（Windows 略长以规避 bootloader）。
  int get _connectDelayMs => Platform.isWindows ? 1500 : 1000;

  bool get isStarted => _started;

  void start(ConnectionService connection) {
    if (_started && identical(_connection, connection)) return;
    _connection = connection;
    _started = true;
    unawaited(UsbBoardDetector.instance.ensureLoaded());

    _timer?.cancel();
    _timer = Timer.periodic(
      const Duration(milliseconds: _updateIntervalMs),
      (_) => unawaited(tick()),
    );

    if (Platform.isAndroid || Platform.isWindows) {
      // Windows 侧原生已把 WM_DEVICECHANGE 转成该事件流（flutter_window.cpp），
      // 插入/拔出立即触发一次检测，不必靠每秒轮询。
      _deviceAttachSub?.cancel();
      _deviceAttachSub = _usbEventsChannel.receiveBroadcastStream().listen(
        (_) {
          _lastEnumerationAt = null;
          unawaited(tick());
        },
        onError: (Object e) {
          debugPrint('⚠️ [USB自动连接] EventChannel 错误: $e');
        },
      );
    }

    Future.delayed(const Duration(milliseconds: 500), () => unawaited(tick()));
    debugPrint('✅ [USB自动连接] 服务已启动');
  }

  void stop() {
    _started = false;
    _timer?.cancel();
    _timer = null;
    _deviceAttachSub?.cancel();
    _deviceAttachSub = null;
    _portWaitList.clear();
    _connectImmediately = false;
    _connection = null;
    debugPrint('🛑 [USB自动连接] 服务已停止');
  }

  /// 清除等待/抑制状态（用户开启自动连接或手动刷新设备后调用）。
  void resetSuppressions({bool connectImmediately = false}) {
    _portWaitList.clear();
    _connectImmediately = connectImmediately;
  }

  /// 立即执行一轮检测（Android 热插拔 / 手动触发）。
  Future<void> tick() async {
    if (!_started) return;
    final connection = _connection;
    if (connection == null) return;
    if (_tickInProgress) return;
    _tickInProgress = true;
    try {
      await _runTick(connection);
    } finally {
      _tickInProgress = false;
    }
  }

  Future<void> _runTick(ConnectionService connection) async {
    final storage = StorageService();
    await storage.init();
    await UsbBoardDetector.instance.ensureLoaded();

    if (!storage.getUsbAutoConnectEnabled()) return;

    if (connection.status == ConnectionStatus.connected ||
        connection.status == ConnectionStatus.connecting) {
      return;
    }

    if (connection.usbAutoReconnectInProgress) {
      return;
    }

    if (connection.userManuallyDisconnectedUsb) {
      return;
    }

    // 空列表时降频：省掉每秒一次的 Isolate + SetupAPI 枚举。
    // 设备插入由 WM_DEVICECHANGE 事件立即触发（见 start()），不依赖这里的轮询。
    final now = DateTime.now();
    final lastScan = _lastEnumerationAt;
    if (lastScan != null && !_lastScanFoundDevices) {
      if (now.difference(lastScan).inMilliseconds < _idleScanIntervalMs) {
        return;
      }
    }
    _lastEnumerationAt = now;

    final devices = await connection.getUsbDevices();
    _lastScanFoundDevices = devices.isNotEmpty;
    final currentPortKeys = <String>{};

    for (final device in devices) {
      final portKey = UsbBoardDetector.instance.devicePortKey(device);
      if (portKey.isNotEmpty) {
        currentPortKeys.add(portKey);
      }
    }

    _pruneWaitList(currentPortKeys, connection);

    final saved = storage.loadUsbSettings();
    final savedName = (saved['deviceName'] as String?) ?? '';
    final savedBaud = (saved['baudrate'] as int?) ?? 57600;
    final savedDeviceRaw = savedName.isEmpty
        ? null
        : devices.cast<Map<String, dynamic>?>().firstWhere(
              (device) =>
                  device != null &&
                  UsbBoardDetector.instance.connectDeviceName(device) ==
                      savedName,
              orElse: () => null,
            );
    // 旧版本可能把连错的蓝牙 SPP 口 / SLCAN 存成「上次端口」，这里必须按
    // 档位校验：只有飞控/原生 CDC 档的保存口才继续自动连接，否则回落到
    // findFirstPixhawkDevice() 重新找真正的飞控。
    final savedDevice = savedDeviceRaw != null &&
            UsbPortPriority.isTrustedFlightControllerPort(savedDeviceRaw)
        ? savedDeviceRaw
        : null;

    final allowSik = storage.getUsbAutoConnectSikRadioEnabled();
    final candidate = savedDevice != null
        ? (
            device: savedDevice,
            match: UsbBoardMatch(
              boardClass: UsbBoardClass.pixhawk,
              boardName: 'Saved USB port',
              baudRate: savedBaud,
            ),
          )
        : await UsbBoardDetector.instance.findFirstPixhawkDevice(
            devices,
            allowSikRadio: allowSik,
          );
    if (candidate == null) return;

    final device = candidate.device;
    final boardMatch = candidate.match;

    if (Platform.isAndroid) {
      final hasPermission = device['hasPermission'] as bool?;
      if (hasPermission == false) return;
    }

    final portKey = UsbBoardDetector.instance.devicePortKey(device);
    if (portKey.isEmpty) return;

    final passCount = _portWaitList[portKey];
    if (passCount == null && !_connectImmediately) {
      _portWaitList[portKey] = 1;
      debugPrint(
          '⏳ [USB自动连接] 首次发现端口，等待下一周期: $portKey (${boardMatch.boardName})');
      return;
    }

    if (!_connectImmediately) {
      final elapsedMs = ((passCount ?? 1) + 1) * _updateIntervalMs;
      if (elapsedMs <= _connectDelayMs) {
        _portWaitList[portKey] = (passCount ?? 1) + 1;
        return;
      }
    }

    _connectImmediately = false;
    _portWaitList.remove(portKey);

    final deviceName = UsbBoardDetector.instance.connectDeviceName(device);
    if (deviceName.isEmpty) return;

    // 已保存 USB 端口且校验通过时只连接该端口，避免同机多个串口
    // （如 ESP/蓝牙/数传）被启发式误选；保存口不可信时上面已回落到
    // findFirstPixhawkDevice()，这里不能再按 savedName 拦掉。
    if (savedDevice != null && deviceName != savedName) return;

    debugPrint(
        '🔌 [USB自动连接] 连接 ${boardMatch.boardName} @ $deviceName ${boardMatch.baudRate}bps');
    final ok = await connection.connectUsb(deviceName, boardMatch.baudRate);
    if (ok) {
      debugPrint('✅ [USB自动连接] 已连接: $deviceName');
    } else {
      debugPrint('⚠️ [USB自动连接] 连接失败: $deviceName');
      // 失败后短暂等待再重试，避免占满 CPU
      _portWaitList[portKey] = 1;
    }
  }

  void _pruneWaitList(Set<String> currentPortKeys, ConnectionService connection) {
    _portWaitList.removeWhere((key, _) => !currentPortKeys.contains(key));
    if (currentPortKeys.isEmpty && connection.userManuallyDisconnectedUsb) {
      connection.clearUserManuallyDisconnectedUsb();
    }
  }
}
