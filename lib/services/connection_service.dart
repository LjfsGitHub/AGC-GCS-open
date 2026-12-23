import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
// Windows/Linux串口支持
import 'package:flutter_libserialport/flutter_libserialport.dart'
    if (dart.library.html) 'serial_port_stub.dart';
// import '../protocol/protocol_detector.dart'; // 文件已删除
// import '../protocol/protocol_processor.dart'; // 文件已删除
import '../models/dtu_connect_mode.dart';
import 'storage_service.dart';
import '../config/app_config.dart';
import 'dtu_gps_service.dart';
import 'dtu_cloud_api_service.dart';
import 'dtu_passthrough_bridge_service.dart';
import 'alert_service.dart';
import 'windows_bluetooth_service.dart';
import 'ble_session_keepalive.dart';
import 'ble_session_phase.dart';
import '../utils/ble_timeline.dart';
import '../protocol/mavlink_command_builder.dart';
import '../protocol/mavlink_wire_version.dart';
import '../protocol/msp/msp_frame.dart';
import '../protocol/protocol_byte_scorer.dart';
import '../utils/link_protocol_guard.dart';
import '../utils/msp_probe_validation.dart';
import 'msp/msp_client.dart';
import 'mavlink_network.dart';
import 'msp/msp_probe.dart';
import '../utils/performance_monitor.dart';
import '../utils/platform_io_usb.dart';
import '../utils/usb_port_classifier.dart';
import 'usb/usb_board_detector.dart';
import 'windows_virtual_serial_bridge.dart';
import '../utils/app_text.dart';

// 占位符定义（原文件已删除）
enum ProtocolType {
  unknown,
  mavlink,
  mavlink2,
  crsf, // CRSF协议
  msp, // MSPv1/MSPv2（INAV/Betaflight类飞控常用）
}

// 协议检测器
/// MAVLink 与 CRSF 采用 [ProtocolByteScorer] 并行计分（整帧 CRC 通过才加分，参考 AET-GroundStation-openipc）。
/// MSP 保留原启发式，且优先于 CRSF/MAVLink 定案（INAV 探测兼容）。
class ProtocolDetector {
  final Function(ProtocolType)? onProtocolDetected;
  final Function(MavlinkWireVersion)? onMavlinkWireVersionDetected;

  final ProtocolByteScorer _scorer = ProtocolByteScorer();


  // MSP协议检测状态（$M< / $M> / $X< / $X>）
  static const int MSP_SYNC_BYTE = 0x24; // '$'
  static const int MSP_PROTO_M = 0x4D; // 'M'
  static const int MSP_PROTO_X = 0x58; // 'X'
  static const int MSP_DIR_TO = 0x3C; // '<'
  static const int MSP_DIR_FROM = 0x3E; // '>'
  static const int MSP_DIR_UNSUPPORTED = 0x21; // '!'
  int _mspState = 0; // 0=等待'$' 1=等待'M'/'X' 2=等待方向
  int _mspFrameCount = 0;
  // MSP 设备（INAV/Betaflight）经常是“静默等待请求”，主动 probe 通常只会收到 1 帧回包。
  // 阈值设为 3：进一步避免 MAVLink 数据流中偶然出现 $M</$M> 被误判为 MSP，导致 AP 被识别成 INAV（计划 5.2 方案 A）。
  static const int MSP_DETECTION_THRESHOLD = 3;

  ProtocolDetector({this.onProtocolDetected, this.onMavlinkWireVersionDetected});

  ProtocolType? detect(List<int> data) => null;

  void feedData(dynamic data) {
    if (data is int) {
      _processByte(data);
    } else if (data is List<int>) {
      for (int byte in data) {
        _processByte(byte);
      }
    }
  }

  void _processByte(int byte) {
    _scorer.feed(byte);
    final wireVersion = _scorer.takeLastMavlinkVersion();
    if (wireVersion != null) {
      onMavlinkWireVersionDetected?.call(wireVersion);
    }

    // MSP协议检测（$ M/X <|>|!）在 MAVLink/CRSF 计分之前完成状态推进，但定案在 MAVLink/CRSF 之前
    if (_mspState == 0) {
      if (byte == MSP_SYNC_BYTE) {
        _mspState = 1;
      }
    } else if (_mspState == 1) {
      if (byte == MSP_PROTO_M || byte == MSP_PROTO_X) {
        _mspState = 2;
      } else {
        _mspState = 0;
      }
    } else if (_mspState == 2) {
      // 仅计飞控→地面站方向（$M> / $X> / !）；不计 $M<（含本机主动 MSP 探测发包），避免 AP 误判为 MSP。
      if (byte == MSP_DIR_FROM || byte == MSP_DIR_UNSUPPORTED) {
        _mspFrameCount++;
        if (_mspFrameCount >= MSP_DETECTION_THRESHOLD) {
          onProtocolDetected?.call(ProtocolType.msp);
          return;
        }
      }
      _mspState = 0;
    }

    final scored = _scorer.resolveWinner();
    if (scored == ScoredLinkProtocol.crsf) {
      onProtocolDetected?.call(ProtocolType.crsf);
      return;
    }
    if (scored == ScoredLinkProtocol.mavlink) {
      onProtocolDetected?.call(ProtocolType.mavlink2);
      return;
    }
  }

  void clear() {
    _scorer.reset();
    _mspState = 0;
    _mspFrameCount = 0;
  }
}

// 占位符类（原文件已删除）
class ProtocolProcessor {
  ProtocolProcessor();
}

enum ConnectionType {
  bluetooth,
  tcp,
  udp,
  usb,
  dtuCloud,
  dtuLocator,
  mavlinkRemote,
  none,
}

enum ConnectionStatus {
  disconnected,
  connecting,
  connected,
  error,
}

/// 多设备次要链路类型。
enum SecondaryLinkKind { tcp, udp, serial }

/// 多设备连接：次要链路载具信息（供 UI 列表与地图使用）
class VehicleConnectionInfo {
  final String id;
  final String host;
  final int port;
  final SecondaryLinkKind kind;
  ConnectionStatus status;
  int? systemId;
  int? componentId;
  VehicleConnectionInfo({
    required this.id,
    required this.host,
    required this.port,
    this.kind = SecondaryLinkKind.tcp,
    this.status = ConnectionStatus.disconnected,
    this.systemId,
    this.componentId,
  });
  String get displayName => kind == SecondaryLinkKind.serial
      ? '$host @ $port'
      : '$host:$port';
}

class _SecondaryTcpHandle {
  final VehicleConnectionInfo info;
  final Socket socket;
  final StreamController<List<int>> streamController;
  _SecondaryTcpHandle({
    required this.info,
    required this.socket,
    required this.streamController,
  });
}

class _SecondaryUdpHandle {
  final VehicleConnectionInfo info;
  final RawDatagramSocket socket;
  final InternetAddress targetAddress;
  final int targetPort;
  final StreamController<List<int>> streamController;
  _SecondaryUdpHandle({
    required this.info,
    required this.socket,
    required this.targetAddress,
    required this.targetPort,
    required this.streamController,
  });
}

class _SecondarySerialHandle {
  final VehicleConnectionInfo info;
  final SerialPort port;
  final SerialPortReader reader;
  final StreamController<List<int>> streamController;
  StreamSubscription<Uint8List>? subscription;
  _SecondarySerialHandle({
    required this.info,
    required this.port,
    required this.reader,
    required this.streamController,
  });
}

class _UsbConnectSuperseded implements Exception {
  const _UsbConnectSuperseded();
}

/// iOS / macOS 单次 BLE 写的结果。
///
/// 必须把「数据超过 MTU」与「链路忙 / 写失败」分开：前者缩包有用，
/// 后者缩包只会把同一帧拆成更多次写、更慢，还多占连接事件。
enum _DarwinBleWriteResult {
  /// 已交给系统蓝牙栈。
  ok,

  /// 超过 `maximumWriteValueLength`，需要缩小 chunk。
  tooLong,

  /// 退避重试后仍然失败（链路忙 / 已断开）。
  failed,
}

/// 安全解析 MethodChannel 入站字节（Android byte[]→Uint8List、List、Int32List 等）。
List<int>? _bytesFromPlatformChannelArgs(dynamic raw, {required String tag}) {
  if (raw is Uint8List) {
    return raw;
  }
  if (raw is Int32List || raw is Int64List) {
    return raw.cast<int>();
  }
  if (raw is List<int>) {
    return raw;
  }
  if (raw is List) {
    try {
      return raw.map((e) => (e as num).toInt()).toList();
    } catch (e) {
      debugPrint('❌ [$tag] List转换失败: $e');
      return null;
    }
  }
  if (raw != null) {
    debugPrint('❌ [$tag] arguments不是可解析的字节容器: ${raw.runtimeType}');
  }
  return null;
}

class ConnectionService {
  static final ConnectionService _instance = ConnectionService._internal();
  factory ConnectionService() => _instance;
  ConnectionService._internal();

  ConnectionType _currentType = ConnectionType.none;
  ConnectionStatus _status = ConnectionStatus.disconnected;
  StreamController<List<int>>? _dataStreamController;
  Stream<List<int>>? get dataStream => _dataStreamController?.stream;

  MspClient? _sharedMspClient;

  /// 全应用唯一 MSP 会话（单飞队列），避免多 Client 并发抢串口。
  MspClient get sharedMspClient =>
      _sharedMspClient ??= MspClient(connectionService: this);

  void _resetSharedMspClient() {
    _sharedMspClient?.stop();
    _sharedMspClient = null;
  }

  /// 协议检测到时的广播流（建立连接并识别到协议后触发一次），供 UI 订阅以做自动跳转等。
  final StreamController<ProtocolType> _protocolDetectedController =
      StreamController<ProtocolType>.broadcast(sync: true);
  Stream<ProtocolType> get onProtocolDetectedStream =>
      _protocolDetectedController.stream;

  /// 断开前钩子（socket 关闭前调用，用于 HL 遥测关闭等）
  Future<void> Function()? beforeDisconnect;

  ConnectionType get currentType => _currentType;

  /// 连接状态/类型变化时递增，供设备卡片等局部刷新「已连接」角标。
  final ValueNotifier<int> connectionUiEpoch = ValueNotifier<int>(0);
  int _connectionUiNotifySuspendDepth = 0;

  /// 远程协助连接握手期间暂停 epoch，避免设备列表/顶栏连锁 rebuild 卡 UI。
  bool get isConnectionUiNotifySuppressed =>
      _connectionUiNotifySuspendDepth > 0;

  void beginSuppressConnectionUiNotify() {
    _connectionUiNotifySuspendDepth++;
  }

  void endSuppressConnectionUiNotify({bool flush = true}) {
    if (_connectionUiNotifySuspendDepth <= 0) return;
    _connectionUiNotifySuspendDepth--;
    if (_connectionUiNotifySuspendDepth == 0 && flush) {
      _notifyConnectionUiChanged();
    }
  }

  void _notifyConnectionUiChanged() {
    if (_connectionUiNotifySuspendDepth > 0) return;
    connectionUiEpoch.value++;
  }

  /// 规范化为 `AA:BB:CC:DD:EE:FF`；非 MAC 返回 null。
  static String? normalizeMacAddress(String raw) {
    final hex = raw.trim().toUpperCase().replaceAll(RegExp(r'[^0-9A-F]'), '');
    if (hex.length != 12) return null;
    final parts = <String>[];
    for (var i = 0; i < 12; i += 2) {
      parts.add(hex.substring(i, i + 2));
    }
    return parts.join(':');
  }

  /// 比较蓝牙 MAC（忽略 `:` / `-` 分隔符差异）。
  static bool macAddressesMatch(String? a, String? b) {
    if (a == null || b == null) return false;
    final na = normalizeMacAddress(a);
    final nb = normalizeMacAddress(b);
    if (na != null && nb != null) return na == nb;
    return a.trim().toUpperCase() == b.trim().toUpperCase();
  }

  /// 比较设备 id（MAC 按规范格式，其它按大小写不敏感精确匹配）。
  static bool connectionDeviceIdsMatch(String? a, String? b) {
    if (a == null || b == null) return false;
    if (macAddressesMatch(a, b)) return true;
    return a.trim().toUpperCase() == b.trim().toUpperCase();
  }

  /// 仅定位模式：与 USB/蓝牙等飞控链路并行，不占主连接槽位；可多台同时轮询。
  final Set<String> _dtuLocatorImeis = {};
  String? _dtuPrimaryLocatorImei;

  /// 最近一次 4G 数传（:5003）连接失败原因码；如 [dtuCloudErrorImeiInUse]。
  String? _lastDtuCloudConnectErrorCode;

  static const String dtuCloudErrorImeiInUse = 'imei_in_use';
  static const String dtuCloudErrorKicked = 'kicked';
  static const String dtuCloudErrorAssistForbidden = 'assist_forbidden';

  bool _dtuCloudAssistActive = false;
  String? _dtuCloudAssistImei;
  bool get isDtuCloudAssistActive => _dtuCloudAssistActive;

  /// 远程协助连接的目标 IMEI（仅 [isDtuCloudAssistActive] 为 true 时有效）。
  String? get dtuCloudAssistImei => _dtuCloudAssistImei;

  bool _mavlinkRemoteGuestActive = false;
  bool _mavlinkRemoteHostActive = false;
  bool _mavlinkRemoteAssistArmed = false;
  bool _mavlinkRemoteHostStreaming = false;
  String? _mavlinkRemoteGuestSessionId;
  String? _mavlinkRemoteHostSessionId;
  Socket? _mavlinkRemoteHostSocket;
  StreamSubscription<List<int>>? _mavlinkRemoteHostTeeSub;
  StreamSubscription<List<int>>? _mavlinkRemoteHostRxSub;
  Timer? _mavlinkRemoteHostStatusPoll;
  final ValueNotifier<MavlinkRemoteAssistStatus?>
      mavlinkRemoteHostStatusNotifier =
      ValueNotifier<MavlinkRemoteAssistStatus?>(null);
  String? _lastMavlinkRemoteConnectErrorCode;

  static const String mavlinkRemoteErrorSessionInUse = 'session_in_use';
  static const String mavlinkRemoteErrorKicked = 'kicked';
  static const String mavlinkRemoteErrorAssistForbidden = 'assist_forbidden';

  bool get isMavlinkRemoteGuestActive => _mavlinkRemoteGuestActive;

  /// 协助方：已通过远程协助接入飞控（4G :5003 或 MAVLink :5004）。
  bool get isRemoteAssistGuestConnected =>
      isConnected && (_dtuCloudAssistActive || _mavlinkRemoteGuestActive);
  bool get isMavlinkRemoteHostActive => _mavlinkRemoteHostActive;
  bool get isMavlinkRemoteAssistArmed => _mavlinkRemoteAssistArmed;
  bool get isMavlinkRemoteHostStreaming => _mavlinkRemoteHostStreaming;
  String? get mavlinkRemoteGuestSessionId => _mavlinkRemoteGuestSessionId;
  String? get mavlinkRemoteHostSessionId => _mavlinkRemoteHostSessionId;
  MavlinkRemoteAssistStatus? get mavlinkRemoteHostAssistStatus =>
      mavlinkRemoteHostStatusNotifier.value;
  String? get lastMavlinkRemoteConnectErrorCode =>
      _lastMavlinkRemoteConnectErrorCode;

  /// 本机已连飞控时可作为 :5004 HOST Agent（USB/蓝牙/TCP/UDP）。
  bool get canActAsMavlinkRemoteHost =>
      isConnected &&
      !_dtuCloudAssistActive &&
      (_currentType == ConnectionType.bluetooth ||
          _currentType == ConnectionType.usb ||
          _currentType == ConnectionType.tcp ||
          _currentType == ConnectionType.udp);

  bool _dtuPassthroughBridgeActive = false;
  bool get isDtuPassthroughBridgeActive => _dtuPassthroughBridgeActive;

  void setDtuPassthroughBridgeActive(bool active) {
    if (_dtuPassthroughBridgeActive == active) return;
    _dtuPassthroughBridgeActive = active;
  }

  /// 远程协助前须清空的链路：任意飞控连接、次要链路或 4G 仅定位轮询。
  bool get hasBlockingLinkForRemoteAssist =>
      isConnected ||
      _status == ConnectionStatus.connecting ||
      _dtuLocatorImeis.isNotEmpty ||
      _secondaryTcp.isNotEmpty ||
      _secondaryUdp.isNotEmpty ||
      _secondarySerial.isNotEmpty;

  bool get isDtuLocatorActive => _dtuLocatorImeis.isNotEmpty;
  String? get dtuLocatorImei =>
      _dtuPrimaryLocatorImei ??
      (_dtuLocatorImeis.isEmpty ? null : _dtuLocatorImeis.first);
  Set<String> get dtuLocatorImeis => Set<String>.unmodifiable(_dtuLocatorImeis);
  bool isDtuLocatorImeiConnected(String imei) =>
      _dtuLocatorImeis.contains(imei.trim());
  String? get lastDtuCloudConnectErrorCode => _lastDtuCloudConnectErrorCode;

  /// 当前是否为 4G 数传或仅定位连接。
  bool get isDtuLink =>
      _dtuLocatorImeis.isNotEmpty ||
      _currentType == ConnectionType.dtuCloud ||
      _currentType == ConnectionType.dtuLocator;
  ConnectionStatus get status => _status;
  bool get isConnected => _status == ConnectionStatus.connected;

  /// 判断当前是否是SPP经典蓝牙连接（而非BLE低功耗蓝牙）
  bool get isClassicBluetooth => _classicBtDeviceAddress != null;

  /// 当前已连接/正在连接的SPP经典蓝牙设备地址（MAC字符串），用于UI显示“已连接设备”
  String? get classicBluetoothDeviceAddress => _classicBtDeviceAddress;

  /// 当前 BLE 连接的设备 remoteId（非 SPP 经典蓝牙时有值）
  String? get bluetoothBleRemoteId =>
      _currentType == ConnectionType.bluetooth &&
              _classicBtDeviceAddress == null &&
              _bluetoothDevice != null
          ? _bluetoothDevice!.remoteId.toString()
          : null;

  /// Windows 平台 BLE 连接的设备 ID
  String? get windowsBluetoothDeviceId => _windowsBtDeviceId;

  /// 当前 USB 连接使用的本机串口名（如 COM3、/dev/ttyUSB0），仅当 currentType == usb 时有值
  String? get currentUsbDeviceName =>
      _currentType == ConnectionType.usb ? _usbDeviceName : null;

  /// 当前 USB 连接波特率（仅当 currentType == usb 时有值）
  int? get currentUsbBaudrate =>
      _currentType == ConnectionType.usb ? _usbBaudrate : null;

  /// AM32 ESC 配置独占：暂停 MAVLink 解析，仅允许 AM32 会话写入串口。
  bool _isAm32ExclusiveMode = false;
  final ValueNotifier<bool> _isAm32ExclusiveModeNotifier =
      ValueNotifier<bool>(false);
  ValueNotifier<bool> get isAm32ExclusiveModeNotifier =>
      _isAm32ExclusiveModeNotifier;
  bool get isAm32ExclusiveMode => _isAm32ExclusiveMode;


  void setAm32ExclusiveMode(bool value) {
    if (_isAm32ExclusiveMode == value) return;
    _isAm32ExclusiveMode = value;
    _isAm32ExclusiveModeNotifier.value = value;
    if (kDebugMode) {
      debugPrint('🔧 [AM32Exclusive] value=$value');
    }
  }

  /// AM32 配置独占时，主链路不应解析 MAVLink / 发 GCS 心跳。
  bool get blocksMavlinkTelemetryParsing => _isAm32ExclusiveMode;

  // 蓝牙相关
  BluetoothDevice? _bluetoothDevice;
  BluetoothCharacteristic? _bluetoothCharacteristic;
  BluetoothCharacteristic? _writeCharacteristic; // 用于写入的特征值
  StreamSubscription? _bluetoothSubscription;
  List<StreamSubscription>? _bluetoothSubscriptions; // 多个特征值的订阅

  /// BLE（Android/iOS/macOS）GATT 连接状态；掉线时 `lastValueStream` 往往既不报错
  /// 也不吐数据，必须靠它上报「真断开」，否则状态会一直停在 connected。
  StreamSubscription<BluetoothConnectionState>? _bluetoothConnStateSub;
  // 用于多个特征值并行检测（在disconnect中会使用）
  // ignore: unused_field
  List<BluetoothCharacteristic>? _notifyCharacteristics;
  Map<String, ProtocolDetector>? _bluetoothProtocolDetectors;
  bool _bluetoothServiceSelected = false;
  Timer? _bluetoothTimeoutTimer;

  // TCP/UDP相关
  Socket? _socket;
  ServerSocket? _udpServer;
  RawDatagramSocket? _udpSocket;
  StreamSubscription<RawSocketEvent>? _udpSubscription;
  InternetAddress? _udpTargetAddress;
  int? _udpTargetPort;
  /// 每次关闭/重建 UDP 链路递增，用于忽略旧 listen 回调。
  int _udpLinkGeneration = 0;
  /// 串行化 UDP connect/disconnect，避免断连未完成时重连互相踩 socket。
  Future<void> _udpLinkOpChain = Future<void>.value();
  int _udpLinkLockDepth = 0;
  Timer? _reconnectTimer;

  // 多设备：次要连接（与 Primary 并存；支持 TCP / UDP / 桌面串口）
  final Map<String, _SecondaryTcpHandle> _secondaryTcp = {};
  final Map<String, _SecondaryUdpHandle> _secondaryUdp = {};
  final Map<String, _SecondarySerialHandle> _secondarySerial = {};
  final ValueNotifier<List<VehicleConnectionInfo>> _secondaryVehiclesNotifier =
      ValueNotifier<List<VehicleConnectionInfo>>([]);
  ValueNotifier<List<VehicleConnectionInfo>> get secondaryVehiclesNotifier =>
      _secondaryVehiclesNotifier;
  List<VehicleConnectionInfo> get secondaryVehicleList => [
        ..._secondaryTcp.values.map((h) => h.info),
        ..._secondaryUdp.values.map((h) => h.info),
        ..._secondarySerial.values.map((h) => h.info),
      ];

  /// 当前操作的载具 ID（null = Primary connection）。设置后 sendData 会发往该载具。
  String? _currentVehicleId;
  String? get currentVehicleId => _currentVehicleId;
  set currentVehicleId(String? id) => _currentVehicleId = id;

  void _notifySecondaryVehicles() {
    _secondaryVehiclesNotifier.value = List.from(secondaryVehicleList);
  }

  /// 获取某次要连接的数据流（供 TelemetryProvider 订阅解析）
  Stream<List<int>>? getSecondaryDataStream(String vehicleId) {
    return _secondaryTcp[vehicleId]?.streamController.stream ??
        _secondaryUdp[vehicleId]?.streamController.stream ??
        _secondarySerial[vehicleId]?.streamController.stream;
  }

  /// 更新次要连接的 MAV system/component id（由 TelemetryProvider 解析到 HEARTBEAT 后调用）
  void updateSecondaryVehicleIds(
      String vehicleId, int systemId, int componentId) {
    final h = _secondaryTcp[vehicleId];
    if (h != null) {
      h.info.systemId = systemId;
      h.info.componentId = componentId;
      _notifySecondaryVehicles();
      return;
    }
    final u = _secondaryUdp[vehicleId];
    if (u != null) {
      u.info.systemId = systemId;
      u.info.componentId = componentId;
      _notifySecondaryVehicles();
      return;
    }
    final s = _secondarySerial[vehicleId];
    if (s != null) {
      s.info.systemId = systemId;
      s.info.componentId = componentId;
      _notifySecondaryVehicles();
    }
  }

  /// 添加次要 TCP 连接（多设备 Phase 1）；与Primary connection并存，不断开Primary connection
  Future<String?> addSecondaryTcp(String host, int port) async {
    final id = 'tcp_${host}_$port';
    if (_secondaryTcp.containsKey(id)) return id;
    try {
      final socket =
          await Socket.connect(host, port, timeout: const Duration(seconds: 5));
      // 关闭 Nagle：低速率遥测/控制包在 4G RTT 下会被合并推迟一个 RTT。
      socket.setOption(SocketOption.tcpNoDelay, true);
      final controller = StreamController<List<int>>.broadcast();
      final info = VehicleConnectionInfo(
        id: id,
        host: host,
        port: port,
        kind: SecondaryLinkKind.tcp,
        status: ConnectionStatus.connected,
      );
      final handle = _SecondaryTcpHandle(
        info: info,
        socket: socket,
        streamController: controller,
      );
      socket.listen(
        (data) => controller.add(data),
        onError: (e) {
          debugPrint('次要TCP $host:$port 错误: $e');
          handle.info.status = ConnectionStatus.error;
          _notifySecondaryVehicles();
        },
        onDone: () {
          handle.info.status = ConnectionStatus.disconnected;
          _notifySecondaryVehicles();
        },
      );
      _secondaryTcp[id] = handle;
      _notifySecondaryVehicles();
      debugPrint('多设备: 已添加次要 TCP $host:$port');
      return id;
    } catch (e) {
      debugPrint('多设备: 添加次要 TCP $host:$port 失败: $e');
      return null;
    }
  }

  /// 移除次要 TCP 连接
  Future<void> removeSecondaryTcp(String vehicleId) async {
    final handle = _secondaryTcp.remove(vehicleId);
    if (handle == null) return;
    try {
      await handle.socket.close().timeout(
            const Duration(seconds: 2),
            onTimeout: () => null,
          );
    } catch (_) {}
    try {
      await handle.streamController.close().timeout(
            const Duration(seconds: 1),
            onTimeout: () => null,
          );
    } catch (_) {}
    if (_currentVehicleId == vehicleId) {
      _currentVehicleId = null;
    }
    _notifySecondaryVehicles();
  }

  /// 添加次要 UDP 客户端连接
  Future<String?> addSecondaryUdp(String host, int port) async {
    final id = 'udp_${host}_$port';
    if (_secondaryUdp.containsKey(id)) return id;
    try {
      final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      final target = InternetAddress(host);
      socket.send(const [], target, port);
      final controller = StreamController<List<int>>.broadcast();
      final info = VehicleConnectionInfo(
        id: id,
        host: host,
        port: port,
        kind: SecondaryLinkKind.udp,
        status: ConnectionStatus.connected,
      );
      final handle = _SecondaryUdpHandle(
        info: info,
        socket: socket,
        targetAddress: target,
        targetPort: port,
        streamController: controller,
      );
      socket.listen((event) {
        if (event == RawSocketEvent.read) {
          final dg = socket.receive();
          if (dg != null) controller.add(dg.data);
        }
      }, onError: (e) {
        debugPrint('次要UDP $host:$port 错误: $e');
        handle.info.status = ConnectionStatus.error;
        _notifySecondaryVehicles();
      }, onDone: () {
        handle.info.status = ConnectionStatus.disconnected;
        _notifySecondaryVehicles();
      });
      _secondaryUdp[id] = handle;
      _notifySecondaryVehicles();
      debugPrint('多设备: 已添加次要 UDP $host:$port');
      return id;
    } catch (e) {
      debugPrint('多设备: 添加次要 UDP $host:$port 失败: $e');
      return null;
    }
  }

  Future<void> removeSecondaryUdp(String vehicleId) async {
    final handle = _secondaryUdp.remove(vehicleId);
    if (handle == null) return;
    try {
      handle.socket.close();
    } catch (_) {}
    try {
      await handle.streamController.close();
    } catch (_) {}
    if (_currentVehicleId == vehicleId) {
      _currentVehicleId = null;
    }
    _notifySecondaryVehicles();
  }

  /// 添加次要串口连接（独立数传；桌面端，可与主连接并存）。
  ///
  /// Windows 主串口仍走 VirtualSerialBridge；次要串口用 flutter_libserialport
  /// 以支持多 COM 同时打开。Android/iOS 暂不支持多串口次要连接。
  Future<String?> addSecondarySerial(String portName, int baudrate) async {
    if (kIsWeb || !supportsDesktopSerialUsb) {
      debugPrint('多设备串口: 仅桌面端支持');
      return null;
    }
    final normalized = Platform.isWindows
        ? _normalizeWindowsComPortName(portName)
        : _resolveMacOsCallOutPort(portName.trim());
    if (normalized.isEmpty) return null;
    if (baudrate <= 0) return null;

    final id =
        'serial_${normalized.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')}';
    if (_secondarySerial.containsKey(id)) return id;

    final primaryKey = _usbPortKey(_usbDeviceName);
    final nextKey = _usbPortKey(normalized);
    if (_currentType == ConnectionType.usb &&
        primaryKey.isNotEmpty &&
        primaryKey == nextKey) {
      debugPrint('多设备串口: 与主连接端口冲突 $normalized');
      return null;
    }
    for (final h in _secondarySerial.values) {
      if (_usbPortKey(h.info.host) == nextKey) {
        debugPrint('多设备串口: 端口已占用 $normalized');
        return h.info.id;
      }
    }

    SerialPort? port;
    SerialPortReader? reader;
    try {
      port = SerialPort(normalized);
      await Future<void>.delayed(Duration.zero);
      port.open(mode: SerialPortMode.readWrite);
      if (!port.isOpen) {
        throw Exception('无法打开串口: $normalized');
      }
      final config = SerialPortConfig()
        ..baudRate = baudrate
        ..bits = 8
        ..stopBits = 1
        ..parity = SerialPortParity.none;
      config.setFlowControl(SerialPortFlowControl.none);
      config.xonXoff = SerialPortXonXoff.disabled;
      config.rts = SerialPortRts.off;
      config.dtr = SerialPortDtr.off;
      port.config = config;
      try {
        port.flush(SerialPortBuffer.both);
      } catch (_) {}

      reader = SerialPortReader(port);
      final controller = StreamController<List<int>>.broadcast();
      final info = VehicleConnectionInfo(
        id: id,
        host: normalized,
        port: baudrate,
        kind: SecondaryLinkKind.serial,
        status: ConnectionStatus.connected,
      );
      final handle = _SecondarySerialHandle(
        info: info,
        port: port,
        reader: reader,
        streamController: controller,
      );
      handle.subscription = reader.stream.listen(
        (data) {
          if (data.isNotEmpty) controller.add(data.toList());
        },
        onError: (e) {
          debugPrint('次要串口 $normalized 错误: $e');
          handle.info.status = ConnectionStatus.error;
          _notifySecondaryVehicles();
        },
        onDone: () {
          handle.info.status = ConnectionStatus.disconnected;
          _notifySecondaryVehicles();
        },
      );
      _secondarySerial[id] = handle;
      port = null;
      reader = null;
      _notifySecondaryVehicles();
      debugPrint('多设备: 已添加次要串口 $normalized @ $baudrate');
      return id;
    } catch (e) {
      debugPrint('多设备: 添加次要串口 $normalized @$baudrate 失败: $e');
      try {
        reader?.close();
      } catch (_) {}
      try {
        port?.close();
      } catch (_) {}
      try {
        port?.dispose();
      } catch (_) {}
      return null;
    }
  }

  Future<void> removeSecondarySerial(String vehicleId) async {
    final handle = _secondarySerial.remove(vehicleId);
    if (handle == null) return;
    try {
      await handle.subscription?.cancel();
    } catch (_) {}
    try {
      handle.reader.close();
    } catch (_) {}
    try {
      handle.port.close();
    } catch (_) {}
    try {
      handle.port.dispose();
    } catch (_) {}
    try {
      await handle.streamController.close();
    } catch (_) {}
    if (_currentVehicleId == vehicleId) {
      _currentVehicleId = null;
    }
    _notifySecondaryVehicles();
  }

  /// 按 id 前缀移除任一次要连接。
  Future<void> removeSecondary(String vehicleId) async {
    if (_secondaryTcp.containsKey(vehicleId)) {
      await removeSecondaryTcp(vehicleId);
      return;
    }
    if (_secondaryUdp.containsKey(vehicleId)) {
      await removeSecondaryUdp(vehicleId);
      return;
    }
    if (_secondarySerial.containsKey(vehicleId)) {
      await removeSecondarySerial(vehicleId);
    }
  }

  bool _writeSecondary(String vehicleId, List<int> data) {
    final tcp = _secondaryTcp[vehicleId];
    if (tcp != null) {
      tcp.socket.add(data);
      return true;
    }
    final udp = _secondaryUdp[vehicleId];
    if (udp != null) {
      udp.socket.send(data, udp.targetAddress, udp.targetPort);
      return true;
    }
    final serial = _secondarySerial[vehicleId];
    if (serial != null) {
      final written = serial.port.write(Uint8List.fromList(data));
      return written == data.length;
    }
    return false;
  }

  /// 向指定连接发送数据（主连接忽略 currentVehicleId 路由）。
  Future<bool> sendDataToTarget({
    String? connectionId,
    int? targetSystem,
    int? targetComponent,
    required List<int> data,
  }) async {
    if (targetSystem != null && targetComponent != null) {
      if (targetSystem <= 0 || targetComponent <= 0) return false;
      final reachable = MavlinkNetwork.instance.isReachable(
        targetSystem,
        targetComponent,
      );
      if (!reachable && !isConnected) {
        debugPrint('定向发送: 拒绝向未学习目标 $targetSystem/$targetComponent 发送');
        return false;
      }
      if (!reachable && isConnected) {
        debugPrint(
          '定向发送: 目标 $targetSystem/$targetComponent 未学习路由，经主链路按 target_system 尝试',
        );
      }
      connectionId ??= MavlinkNetwork.instance.resolveConnectionId(
        targetSystem,
        targetComponent,
      );
    }
    if (connectionId != null &&
        (_secondaryTcp.containsKey(connectionId) ||
            _secondaryUdp.containsKey(connectionId) ||
            _secondarySerial.containsKey(connectionId))) {
      try {
        return _writeSecondary(connectionId, data);
      } catch (e) {
        debugPrint('定向发送: 向次要链路 $connectionId 发送失败: $e');
        return false;
      }
    }
    if (connectionId != null) {
      return sendDataToVehicle(data, vehicleId: connectionId);
    }
    final prev = _currentVehicleId;
    _currentVehicleId = null;
    try {
      return await sendData(data);
    } finally {
      _currentVehicleId = prev;
    }
  }

  /// 断开所有次要连接（主断开时可选调用；当前策略：主断开保留次要）
  Future<void> disconnectAllSecondaryTcp() async {
    for (final id in _secondaryTcp.keys.toList()) {
      await removeSecondaryTcp(id);
    }
    for (final id in _secondaryUdp.keys.toList()) {
      await removeSecondaryUdp(id);
    }
    for (final id in _secondarySerial.keys.toList()) {
      await removeSecondarySerial(id);
    }
  }

  // 协议检测
  ProtocolDetector? _protocolDetector;
  ProtocolType _detectedProtocol = ProtocolType.unknown;
  ProtocolType get detectedProtocol => _detectedProtocol;

  /// MSP 链路上被拦下的非 MSP 二进制帧计数（见 [sendData] 的拦截说明）。
  int _mspNonBinaryDropped = 0;
  DateTime? _lastMspNonBinaryDropAt;

  /// 该帧的首字节是否是其它协议的二进制帧头。
  ///
  /// 只按"首字节"判断，避免误伤 MSP 文本命令：MSP 帧一律以 `$`(0x24) 开头，
  /// INAV CLI 走可打印 ASCII，两者都不在这里面。
  bool _isNonMspBinaryFrame(List<int> data) {
    if (data.isEmpty) return false;
    switch (data.first & 0xFF) {
      case 0xFD: // MAVLink v2
      case 0xFE: // MAVLink v1
      case 0xC8: // CRSF
      case 0xEE: // CRSF（部分固件用 0xEE 作 sync）
        return true;
      default:
        return false;
    }
  }

  /// Effective MAVLink framing for outbound commands. Keep MAVLink 1 as the
  /// compatibility default until a valid MAVLink 2 frame is observed.
  MavlinkWireVersion get effectiveMavlinkWireVersion =>
      _detectedProtocol == ProtocolType.mavlink2
          ? MavlinkWireVersion.v2
          : MavlinkWireVersion.v1;

  bool _aetDatalinkUsbActive = false;
  bool _aetDatalinkProbeSettled = false;
  VoidCallback? onAetDatalinkDetected;
  bool get isAetDatalinkUsb => _aetDatalinkUsbActive;
  bool get isLikelyAetDatalinkUsb =>
      _currentType == ConnectionType.usb &&
      (_aetDatalinkUsbActive || _aetDatalinkProbeSettled);

  void markAetDatalinkUsb({bool active = true}) {
    _aetDatalinkUsbActive = active;
    _aetDatalinkProbeSettled = true;
    if (active) onAetDatalinkDetected?.call();
  }

  /// USB 上仅当主动 MSP 探测（含 payload 校验）成功后才允许定案为 MSP。
  bool _mspActiveProbeConfirmed = false;

  /// 由 [TelemetryProvider] 注入，供 MSP/AP 识别保护读取 HEARTBEAT 状态。
  LinkTelemetrySnapshot Function()? linkTelemetrySnapshot;

  /// 对端是否已被**真实 MAVLink HEARTBEAT** 确认（而非「探测超时后默认」）。
  bool get mavlinkHeartbeatConfirmed =>
      LinkProtocolGuard.isMavlinkConfirmedByHeartbeat(
          _currentLinkTelemetrySnapshot());

  /// USB 连接后若首次 MSP 探测没成功（飞控还在 boot / 恰好在重启），
  /// 旧逻辑会把它永久定为 MAVLink2，之后再也不探测 —— 表现就是
  /// 「连的是 INAV，界面却显示 Autopilot --、等待飞控响应、姿态全 0」。
  /// 这里按退避重试，一旦确认 MSP 立即改写协议并停掉 MAVLink 唤醒流量。
  Timer? _usbMspReprobeTimer;
  int _usbMspReprobeAttempt = 0;
  static const List<int> _usbMspReprobeDelaysMs = [1500, 3000, 6000, 12000, 20000];

  final ProtocolByteScorer _mavlinkRecoveryScorer = ProtocolByteScorer();

  /// 与 QGC 类似：周期性 GCS HEARTBEAT，静默飞控/数传收到后才开闸；在 CRSF/MSP 等判定后停止。
  Timer? _gcsMavlinkHeartbeatTimer;

  /// 调试：每条连接仅打印前若干次入站块，区分「链路无字节」与「有字节解析失败」。
  int _debugInboundChunkCount = 0;
  int _blePacketDebugCount = 0;
  static const int _blePacketDebugLimit = 6;
  bool _enableBlePacketDiagnostics = false;


  void setBlePacketDiagnosticsEnabled(bool enabled) {
    _enableBlePacketDiagnostics = enabled;
    _blePacketDebugCount = 0;
  }

  bool _shouldLogBlePacket() {
    if (kReleaseMode) return false;
    if (_enableBlePacketDiagnostics) return true;
    if (_detectedProtocol != ProtocolType.unknown) return false;
    if (_blePacketDebugCount >= _blePacketDebugLimit) return false;
    _blePacketDebugCount++;
    return true;
  }

  /// Force-set the detected protocol for the current session.
  ///
  /// This is used when we actively probe MSP at UI entry points and confirm MSP
  /// via a valid response, but the heuristic detector may have misclassified
  /// the stream earlier (e.g. MAVLink noise). Forcing is safe only after a
  /// successful probe.
  /// [debugSource] 可选，用于日志区分调用来源（如 'router' / 'ground_station_timer'），便于排查 AP 误识别为 INAV。
  void forceDetectedProtocol(ProtocolType protocol, [String? debugSource]) {
    if (protocol == ProtocolType.msp &&
        _shouldRejectMspCommit(probePayloadValid: true)) {
      if (kDebugMode) {
        debugPrint(
            '🔍 [协议] 拒绝 forceDetectedProtocol(MSP) source=${debugSource ?? "unknown"}（链路已为 MAVLink 或已收 HEARTBEAT）');
      }
      return;
    }
    if (protocol == ProtocolType.msp) {
      _mspActiveProbeConfirmed = true;
    }
    if (protocol == ProtocolType.msp && kDebugMode) {
      debugPrint(
          '🔍 [协议] forceDetectedProtocol(MSP) source=${debugSource ?? "unknown"}');
    }
    try {
      _protocolDetector?.clear();
    } catch (_) {}
    if (protocol == ProtocolType.mavlink || protocol == ProtocolType.mavlink2) {
      _mavlinkRecoveryScorer.reset();
    }
    _commitDetectedProtocol(protocol);
  }

  LinkTelemetrySnapshot _currentLinkTelemetrySnapshot() {
    try {
      return linkTelemetrySnapshot?.call() ?? const LinkTelemetrySnapshot();
    } catch (_) {
      return const LinkTelemetrySnapshot();
    }
  }

  bool _shouldRejectMspCommit({
    bool probePayloadValid = true,
    bool allowOverrideUnconfirmedMavlink = false,
  }) {
    return LinkProtocolGuard.shouldRejectMspCommit(
      currentProtocol: _detectedProtocol,
      telemetry: _currentLinkTelemetrySnapshot(),
      probePayloadValid: probePayloadValid,
      allowOverrideUnconfirmedMavlink: allowOverrideUnconfirmedMavlink,
    );
  }

  bool _shouldRejectPassiveMspCommit() {
    if (_currentType == ConnectionType.usb && !_mspActiveProbeConfirmed) {
      return true;
    }
    return _shouldRejectMspCommit(probePayloadValid: true);
  }

  /// HEARTBEAT 已确认 MAVLink 飞控时，纠正误标为 MSP 的链路。
  void reconcileMisclassifiedMspLink({
    required bool hasMavlinkHeartbeat,
    required int autopilotType,
    required int systemId,
  }) {
    if (_detectedProtocol != ProtocolType.msp) return;
    final reject = LinkProtocolGuard.shouldRejectMspCommit(
      currentProtocol: _detectedProtocol,
      telemetry: LinkTelemetrySnapshot(
        hasMavlinkHeartbeat: hasMavlinkHeartbeat,
        autopilotType: autopilotType,
        systemId: systemId,
      ),
      probePayloadValid: true,
    );
    if (!reject) return;
    if (kDebugMode) {
      debugPrint(
          '🔍 [协议] HEARTBEAT 纠正 MSP 误判 → MAVLink2 (autopilot=$autopilotType, sys=$systemId)');
    }
    _mavlinkRecoveryScorer.reset();
    try {
      _protocolDetector?.clear();
    } catch (_) {}
    _commitDetectedProtocol(ProtocolType.mavlink2);
  }

  void _onInboundLinkBytes(List<int> data) {
    if (data.isEmpty) return;
    if (_detectedProtocol != ProtocolType.msp) return;
    for (final raw in data) {
      _mavlinkRecoveryScorer.feed(raw & 0xFF);
    }
    if (_mavlinkRecoveryScorer.mavlinkScore >=
        ProtocolByteScorer.scoreThreshold) {
      _mavlinkRecoveryScorer.reset();
      if (kDebugMode) {
        debugPrint('🔍 [协议] 入站 MAVLink CRC 计分达标，纠正 MSP 误判 → MAVLink2');
      }
      try {
        _protocolDetector?.clear();
      } catch (_) {}
      _commitDetectedProtocol(ProtocolType.mavlink2);
    }
  }

  /// 与被动协议检测成功时相同的副作用（GCS HEARTBEAT 等）。
  ///
  /// [bypassMspGuards] 仅给「已校验通过的 MSP API_VERSION 探测」使用：允许把
  /// 暂定的 MAVLink 误判改回来（真实 HEARTBEAT 确认过的 MAVLink 仍受保护）。
  void _commitDetectedProtocol(ProtocolType protocol,
      {bool bypassMspGuards = false}) {
    if (protocol == ProtocolType.msp &&
        !bypassMspGuards &&
        _shouldRejectPassiveMspCommit()) {
      if (kDebugMode) {
        debugPrint('🔍 [协议] 拒绝 MSP 定案（HEARTBEAT/MAVLink 证据或 USB 未主动探测确认）');
      }
      return;
    }
    if (protocol == ProtocolType.msp) {
      _mspActiveProbeConfirmed = true;
    } else if (LinkProtocolGuard.isMavlinkProtocol(protocol)) {
      _mspActiveProbeConfirmed = false;
    }
    _detectedProtocol = protocol;
    if (_currentType == ConnectionType.usb &&
        (_usbDeviceName ?? '').trim().isNotEmpty) {
      _usbProtocolVerified = true;
      _persistVerifiedUsbPortIfReady();
    }
    if (!_protocolDetectedController.isClosed) {
      _protocolDetectedController.add(protocol);
    }
    if (protocol == ProtocolType.mavlink || protocol == ProtocolType.mavlink2) {
      _selectedProtocolProcessor = null;
    } else if (protocol == ProtocolType.crsf) {
      _selectedProtocolProcessor = null;
      debugPrint('✅ [协议检测] CRSF协议已检测到，将使用CRSF解析器');
    } else if (protocol == ProtocolType.msp) {
      _selectedProtocolProcessor = null;
      debugPrint('✅ [协议检测] MSP协议已检测到，将使用MSP会话客户端');
    } else {
      debugPrint('警告：协议 $protocol 的处理器尚未实现');
    }
    if (!_wantsMavlinkGcsTraffic()) {
      _stopGcsMavlinkLinkWake();
    }
  }

  /// 已验证的 MSP 探测：把链路改判为 MSP，并允许推翻「暂定 MAVLink」误判。
  /// 真实 HEARTBEAT 确认过的 MAVLink 链路仍然拒绝（避免 AP 被误标 INAV）。
  bool forceVerifiedMspProtocol(String source) {
    if (!isConnected) return false;
    if (mavlinkHeartbeatConfirmed) {
      if (kDebugMode) {
        debugPrint('🔍 [协议] 拒绝 $source 的 MSP 改判：已收 MAVLink HEARTBEAT');
      }
      return false;
    }
    if (_detectedProtocol == ProtocolType.msp) return true;
    if (kDebugMode) {
      debugPrint(
          '🔍 [协议] 已验证 MSP 探测 → 改判 MSP（source=$source，原协议=$_detectedProtocol）');
    }
    _mspActiveProbeConfirmed = true;
    try {
      _protocolDetector?.clear();
    } catch (_) {}
    _commitDetectedProtocol(ProtocolType.msp, bypassMspGuards: true);
    _stopUsbMspReprobe();
    _stopGcsMavlinkLinkWake();
    return _detectedProtocol == ProtocolType.msp;
  }

  /// 按退避计划重试 MSP 探测（仅 USB，且对端尚未被 HEARTBEAT 确认为 MAVLink）。
  void scheduleUsbMspReprobe(String source) {
    if (_currentType != ConnectionType.usb) return;
    _usbMspReprobeAttempt = 0;
    _armUsbMspReprobe(source);
  }

  void _armUsbMspReprobe(String source) {
    _usbMspReprobeTimer?.cancel();
    if (_usbMspReprobeAttempt >= _usbMspReprobeDelaysMs.length) return;
    final delay = _usbMspReprobeDelaysMs[_usbMspReprobeAttempt];
    _usbMspReprobeTimer = Timer(Duration(milliseconds: delay), () {
      unawaited(_runUsbMspReprobe(source));
    });
  }

  Future<void> _runUsbMspReprobe(String source) async {
    _usbMspReprobeAttempt++;
    if (!isConnected ||
        _currentType != ConnectionType.usb ||
        _usbTeardownInProgress) {
      _stopUsbMspReprobe();
      return;
    }
    if (_detectedProtocol == ProtocolType.msp) {
      _stopUsbMspReprobe();
      return;
    }
    // CRSF 已有明确证据，不再用 MSP 去打扰它们。
    if (_detectedProtocol == ProtocolType.crsf) {
      _stopUsbMspReprobe();
      return;
    }
    // 真 MAVLink：别再往它嘴里塞 MSP 帧。
    if (mavlinkHeartbeatConfirmed) {
      if (kDebugMode) {
        debugPrint('🔍 [USB/MSP] 已确认 MAVLink HEARTBEAT，停止 MSP 重探');
      }
      _stopUsbMspReprobe();
      return;
    }
    if (_usbConsecutiveWriteFailures >= _usbMaxWriteFailuresBeforeStopMavlink) {
      _stopUsbMspReprobe();
      return;
    }
    if (kDebugMode) {
      debugPrint(
          '🔍 [USB/MSP] 第 $_usbMspReprobeAttempt 次重探（source=$source，当前协议=$_detectedProtocol）');
    }
    final ok = await _probeMspOnCurrentLink();
    if (!isConnected || _currentType != ConnectionType.usb) {
      _stopUsbMspReprobe();
      return;
    }
    if (ok || _detectedProtocol == ProtocolType.msp) {
      _stopUsbMspReprobe();
      return;
    }
    _armUsbMspReprobe(source);
  }

  void _stopUsbMspReprobe() {
    _usbMspReprobeTimer?.cancel();
    _usbMspReprobeTimer = null;
  }

  /// 连接设置中「强制 CRSF / 强制 MAVLink」等持久化偏好（0=自动，1=CRSF，2=MAVLink2）。
  Future<void> _applyLinkProtocolOverrideFromStorage() async {
    await _storageService.init();
    switch (_storageService.getInt('link_protocol_override', 0)) {
      case 1:
        forceDetectedProtocol(ProtocolType.crsf, 'link_protocol_override');
        break;
      case 2:
        forceDetectedProtocol(ProtocolType.mavlink2, 'link_protocol_override');
        break;
      default:
        break;
    }
  }

  // 协议处理器（检测到协议后创建）
  // ignore: unused_field
  ProtocolProcessor? _selectedProtocolProcessor;

  // 连接状态跟踪
  bool _connectedOnce = false; // 是否曾经Connection successful过

  // 连接监控
  DateTime? _lastDataReceivedTime;
  Timer? _connectionMonitorTimer;
  static const Duration _monitorInterval = Duration(seconds: 3);
  static const Duration _reconnectDelay = Duration(seconds: 5);
  /// BLE 会话阶段（UI 订阅显示"建链中/发现服务/等待重连"等细分文案）
  final BleSessionStatus bleStatus = BleSessionStatus();

  bool _autoReconnect = true;

  // UDP接收诊断（用于判断“是否真的收到UDP包”）
  int _udpRxPacketCount = 0;
  DateTime? _udpFirstPacketTime;
  InternetAddress? _udpFirstPacketFromAddress;
  int? _udpFirstPacketFromPort;

  // BLE数据接收频率统计（用于诊断刷新频率问题）
  int _bleReceiveCount = 0;
  DateTime? _bleReceiveStartTime;
  DateTime? _bleReceiveLastTime;
  double _bleReceiveFrequency = 0.0; // 实际接收频率（Hz）
  Timer? _bleFrequencyReportTimer;

  // USB 自动重连（用于“飞控重启导致COM口短暂掉线”的场景）
  Timer? _usbAutoReconnectTimer;
  bool _usbAutoReconnectInProgress = false;
  bool get usbAutoReconnectInProgress => _usbAutoReconnectInProgress;

  /// USB 连接后 MSP 探测是否已完成（供 INAV UI 错峰刷新）。
  bool get usbMspProbeFinished => _usbMspProbeFinished;

  Future<bool>? _fcRebootReconnectFuture;
  bool get isFcRebootReconnectInProgress => _fcRebootReconnectFuture != null;

  Timer? _dtuAutoReconnectTimer;
  Timer? _bluetoothAutoReconnectTimer;
  bool _bluetoothAutoReconnectInProgress = false;
  bool _dtuAutoReconnectInProgress = false;

  /// 用户主动断开 USB 后，抑制自动连接直到设备拔插。
  bool _userManuallyDisconnectedUsb = false;
  bool get userManuallyDisconnectedUsb => _userManuallyDisconnectedUsb;

  void markUserManuallyDisconnectedUsb() {
    _userManuallyDisconnectedUsb = true;
  }

  void clearUserManuallyDisconnectedUsb() {
    _userManuallyDisconnectedUsb = false;
  }

  // USB串口相关（通过platform channel - Android，或flutter_libserialport - Windows/Linux）
  static const MethodChannel _usbChannel =
      MethodChannel('com.agc.groundcontrol/usb_serial');
  String? _usbDeviceName;
  int? _usbBaudrate;

  /// 本次 USB 连接是否已经识别到飞控协议（MAVLink/MSP/CRSF…）。
  ///
  /// 只有为 true 才会把端口写进 `usb_device`：串口能打开不等于连上了飞控
  /// （蓝牙 SPP 的 COM3 也能 open，只是一直没数据），早期一进 connectUsb
  /// 就保存会把错误端口钉死成「上次端口」，下次默认选中和自动连接都继续
  /// 连错的口。
  bool _usbProtocolVerified = false;

  /// 已落盘的 USB 端口键（`端口@波特率`），避免重复写存储。
  String? _usbPersistedPortKey;

  /// 当前 USB 口的物理类型：飞控原生 CDC 还是 USB 转串口桥。
  ///
  /// 连接时先置 [UsbPortKind.unknown]（按波特率保守处理），PnP 元数据
  /// 异步取回后更新，并通过 [onUsbPortKindChanged] 通知上层重算流率。
  /// 判据与理由见 `utils/usb_port_classifier.dart`。
  UsbPortKind _usbPortKind = UsbPortKind.unknown;
  UsbPortKind get usbPortKind => _usbPortKind;

  /// 端口类型在连接后被修正时回调（unknown → 直连/数传）。
  ///
  /// PnP 查询走 PowerShell，通常 200ms~2s，不能阻塞连接；上层收到回调
  /// 后重算消息预算即可（见 TelemetryProvider 的注册处）。
  VoidCallback? onUsbPortKindChanged;

  String get _usbPortKindLog => UsbPortClassifier.labelOf(_usbPortKind);

  /// 「识别到飞控协议且连接已建立」之后才记住这个 USB 端口。
  ///
  /// 连错口（蓝牙 SPP 的 COM 能打开但永远没有飞控协议）不会落盘，
  /// 下次打开连接页仍按端口排序重新选最优口。
  void _persistVerifiedUsbPortIfReady() {
    if (_currentType != ConnectionType.usb) return;
    if (_status != ConnectionStatus.connected) return;
    if (!_usbProtocolVerified || _detectedProtocol == ProtocolType.unknown) {
      return;
    }
    final device = (_usbDeviceName ?? '').trim();
    final baud = _usbBaudrate;
    if (device.isEmpty || baud == null) return;
    final key = '${device.toUpperCase()}@$baud';
    if (_usbPersistedPortKey == key) return;
    _usbPersistedPortKey = key;
    unawaited(_storageService.saveUsbSettings(device, baud));
  }

  // Windows/Linux串口支持（Linux 用 flutter_libserialport；Windows 用原生 VirtualSerialBridge）
  SerialPort? _serialPort;
  SerialPortReader? _serialPortReader;
  final WindowsVirtualSerialBridge _winSerialBridge =
      WindowsVirtualSerialBridge.instance;
  StreamSubscription<List<int>>? _winUsbSerialSub;
  bool _usbUseWinSerialBridge = false;
  Future<List<Map<String, dynamic>>>? _usbDeviceEnumerationInFlight;
  String _windowsComMetadataPortSignature = '';
  Map<String, Map<String, dynamic>> _windowsComMetadataCache = const {};
  Future<void>? _windowsComMetadataRefreshInFlight;

  /// 串口 open/close 串行化，避免快速切换 COM 时并发 close/open 卡死。
  Future<void> _usbSerialOpChain = Future<void>.value();
  int _usbSerialLockDepth = 0;

  /// 最近一次 USB 串口连接失败的原因。
  ///
  /// 原生 `openPort` 失败时只回 `PlatformException(code, message)`
  /// （`windows/runner/virtual_serial_bridge_handler.cpp:135-145`：
  /// `PORT_NOT_FOUND` / `ACCESS_DENIED` / `OPEN_FAILED`），此前这些信息只进
  /// `debugPrint`，UI 只能弹一句「USB 串口连接失败」，用户无法判断是口被占用、
  /// 还是设备掉了。这里把码与详情存下来，供连接页直接展示。
  String? _lastUsbConnectErrorCode;
  String? _lastUsbConnectErrorDetail;

  String? get lastUsbConnectErrorCode => _lastUsbConnectErrorCode;
  String? get lastUsbConnectErrorDetail => _lastUsbConnectErrorDetail;

  void _recordUsbConnectFailure(String code, String? detail) {
    _lastUsbConnectErrorCode = code;
    _lastUsbConnectErrorDetail = detail;
  }

  /// 连接成功后清空上一次的失败原因，避免 UI 展示过期信息。
  void clearUsbConnectFailure() {
    _lastUsbConnectErrorCode = null;
    _lastUsbConnectErrorDetail = null;
  }

  /// 每次切换 USB 链路递增，用于忽略旧读流的 onDone/onError。
  int _usbLinkGeneration = 0;

  /// 仅由 [cancelPendingUsbLink] 递增，用于作废用户主动发起的连接尝试。
  int _usbConnectCancelGeneration = 0;

  /// USB 连接后 MSP 探测是否已结束（成功或失败）；结束前不向 unknown 链路发 MAVLink 唤醒。
  bool _usbMspProbeFinished = false;
  Future<bool>? _usbMspProbeInFlight;

  /// 蓝牙（SPP / BLE）连接后 MSP 主动探测的退避计划。
  ///
  /// INAV / Betaflight 的 MSP 口是「有问才答」的静默链路：飞控不会主动发
  /// 任何字节，被动 ProtocolDetector 永远等不到首帧。USB 侧靠
  /// [_usbConnectMspProbeThenMaybeMavlinkWake] 主动探测识别，蓝牙侧此前没有
  /// 对应逻辑 —— 表现为连上蓝牙后设备详情页长时间「协议 --、未识别 MSP」。
  static const List<int> _btMspProbeDelaysMs = <int>[
    600,
    1500,
    3000,
    6000,
    12000,
  ];
  int _btMspProbeAttempt = 0;
  Timer? _btMspProbeTimer;
  String _btMspProbeSource = 'bt_connect';

  /// Windows BLE 存活探测：原生侧没有 GATT 会话状态回调，只能靠「问一句」判断。
  int _winBleLivenessFailures = 0;
  DateTime? _lastWinBleLivenessAt;
  bool _usbHasInboundData = false;
  int _usbConsecutiveWriteFailures = 0;
  static const int _usbMaxWriteFailuresBeforeStopMavlink = 3;
  DateTime? _usbLastWinReopenAt;
  int _usbRecoveryCountSinceConnect = 0;
  static const Duration _usbMinRecoveryInterval = Duration(seconds: 8);
  static const Duration _usbRecoveryGracePeriod = Duration(seconds: 15);
  static const int _usbMaxRecoveryInGracePeriod = 1;
  static const Duration _usbAutoReconnectGraceAfterConnect =
      Duration(seconds: 30);
  Timer? _usbStreamFaultDebounce;
  bool _usbReconnectInProgress = false;
  DateTime? _usbLastConnectAt;
  bool _usbTeardownInProgress = false;
  // 2026-11-30 G2-5：BytesBuilder 保持字节连续内存，takeBytes() 直接返回
  // Uint8List，让下游 mavlink_official_parser 的 `data is Uint8List` 优化生效，
  // 同时去掉 List<int> 逐元素装箱（8B/int）与二次 Uint8List.fromList 拷贝。
  BytesBuilder _usbInboundBuffer = BytesBuilder(copy: false);
  Timer? _usbInboundFlushTimer;
  static const Duration _usbInboundBatchWindowDefault =
      Duration(milliseconds: 2);
  static const Duration _usbInboundBatchWindowFastPath =
      Duration(milliseconds: 1);
  static const int _usbInboundMaxBatchBytes = 1024;
  static const int _usbInboundImmediateFlushBytes = 256;

  // BLE 小包聚合：只对 <128B 的 notify 聚合（MTU=512 的整帧直通，零延迟
  // 代价）。客户现场若 MTU 回落到 23，一个 MAVLink 帧被拆成多包，聚合能把
  // parseData 调用数降 5~20 倍；本机 MTU=512 时此层完全不介入。
  BytesBuilder _bleInboundBuffer = BytesBuilder(copy: false);
  Timer? _bleInboundFlushTimer;
  static const Duration _bleInboundBatchWindow = Duration(milliseconds: 1);
  static const int _bleInboundMaxBatchBytes = 1024;
  static const int _bleInboundImmediateFlushBytes = 256;
  static const int _bleSmallPacketThreshold = 128;
  DateTime? _usbConnectRequestAt;
  DateTime? _usbFirstFlutterInboundAt;
  DateTime? _usbFirstStreamEmitAt;
  int _usbInboundBatchSeq = 0;

  /// Windows/Linux: 清理 USB 串口资源（避免Port句柄残留导致“必须重启App才能再连接”）
  ///
  /// 典型触发场景：
  /// - 飞控在校准完成/参数重置后重启，COM 口短暂消失
  /// - `SerialPortReader.stream` 触发 onDone/onError，但旧代码未释放句柄，导致下一次 open 失败
  /// 兜底清理：只摘引用，不做释放。
  ///
  /// 调用点都是"`close()` 已经超时/被取消"的场景，此时原生侧可能仍有一次
  /// `sp_close` 在执行；再 close/dispose 一次会二次释放（崩溃风险）。
  /// 真正需要补的 `dispose()` 已加在 [_cleanupUsbSerialPortResources] 与连接
  /// 失败分支里——那两条是常态路径，也是此前每次断开都会漏一个 `sp_port` 的地方。
  void _forceClearUsbSerialHandles() {
    _serialPortReader = null;
    _serialPort = null;
    _winUsbSerialSub = null;
    _usbUseWinSerialBridge = false;
  }

  Future<T> _withUsbSerialLock<T>(Future<T> Function() action) {
    // connectUsb 持锁期间 disconnect 会再次进入：可重入，避免死锁导致 UI 转圈卡死。
    if (_usbSerialLockDepth > 0) {
      return action();
    }
    final run = _usbSerialOpChain.then((_) async {
      _usbSerialLockDepth++;
      try {
        return await action();
      } finally {
        _usbSerialLockDepth--;
      }
    });
    _usbSerialOpChain = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> _releaseUsbSerialPort({required String reason}) async {
    if (_usbSerialLockDepth > 0) {
      await _prepareUsbLinkTeardown(reason: reason);
      return;
    }
    await _withUsbSerialLock(() => _prepareUsbLinkTeardown(reason: reason));
  }

  /// 用户快速切换 COM 卡片时作废进行中的连接，避免串行锁排队导致 UI 卡死。
  void cancelPendingUsbLink({String reason = 'user_switch'}) {
    _usbConnectCancelGeneration++;
    _usbLinkGeneration++;
    _usbAutoReconnectTimer?.cancel();
    _usbAutoReconnectTimer = null;
    _usbAutoReconnectInProgress = false;
    _stopConnectionMonitor();
    _stopGcsMavlinkLinkWake();
    if (kDebugMode) {
      debugPrint('🔌 [USB] 作废连接 ($reason) gen=$_usbLinkGeneration');
    }
    _forceClearUsbSerialHandles();
    if (Platform.isWindows) {
      unawaited(() async {
        try {
          await _winSerialBridge.closePort();
        } catch (_) {}
      }());
    }
    _setStatusSilently(ConnectionStatus.disconnected);
  }

  Future<void> _openWinSerialWithCancel(
    String portName,
    int baudrate,
    int cancelGen, {
    bool resetOnConnect = false,
  }) async {
    final openFuture = _winSerialBridge.openPort(
      portName,
      baudRate: baudrate,
      resetOnConnect: resetOnConnect,
    );
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (DateTime.now().isBefore(deadline)) {
      if (cancelGen != _usbConnectCancelGeneration) {
        throw const _UsbConnectSuperseded();
      }
      try {
        await openFuture.timeout(const Duration(milliseconds: 250));
        return;
      } on TimeoutException {
        // 继续等待同一次 openPort，不重复发起原生调用
      }
    }
    throw TimeoutException('openPort timeout: $portName');
  }

  String _usbPortKey(String? name) {
    if (name == null || name.trim().isEmpty) return '';
    return Platform.isWindows
        ? _normalizeWindowsComPortName(name).toUpperCase()
        : name.trim().toUpperCase();
  }

  /// 切换 COM 前停止监控/自动重连并释放句柄，避免 onDone 与新一轮 open 竞态。
  Future<void> _prepareUsbLinkTeardown({String reason = 'switch'}) async {
    _usbStreamFaultDebounce?.cancel();
    _usbStreamFaultDebounce = null;
    _usbTeardownInProgress = true;
    _usbLinkGeneration++;
    _usbAutoReconnectTimer?.cancel();
    _usbAutoReconnectTimer = null;
    _usbAutoReconnectInProgress = false;
    _stopConnectionMonitor();
    _stopGcsMavlinkLinkWake();
    if (kDebugMode) {
      debugPrint('🔌 [USB] 准备释放串口 ($reason) gen=$_usbLinkGeneration');
    }
    try {
      await _cleanupUsbSerialPortResourcesWithTimeout();
    } finally {
      _usbTeardownInProgress = false;
    }
  }

  Future<void> _closeWinSerialBridgeWithTimeout() {
    return _withUsbSerialLock(() async {
      try {
        await _winSerialBridge.closePort().timeout(
          const Duration(seconds: 2),
          onTimeout: () {
            debugPrint('⚠️ [USB] WinBridge closePort 超时(2秒)，强制继续');
          },
        );
      } catch (e) {
        debugPrint('⚠️ [USB] WinBridge closePort 异常: $e');
      }
    });
  }

  Future<void> _reopenWinSerialBridgeForRecovery() {
    return _withUsbSerialLock(() async {
      final device = _usbDeviceName;
      final baud = _usbBaudrate;
      if (device == null || baud == null) return;
      final portName = _normalizeWindowsComPortName(device);
      final msSinceConnect = _usbLastConnectAt == null
          ? -1
          : DateTime.now().difference(_usbLastConnectAt!).inMilliseconds;
      if (kDebugMode) {
        debugPrint('⚠️ [USB] WinBridge recovery reopen $portName @ $baud '
            'gen=$_usbLinkGeneration msSinceConnect=$msSinceConnect '
            'writeFailures=$_usbConsecutiveWriteFailures');
      }
      await _winSerialBridge.reopenPort(portName, baudRate: baud);
      _usbUseWinSerialBridge = true;
      await Future<void>.delayed(const Duration(milliseconds: 450));
    });
  }

  Future<bool> _winSerialWriteWithRecovery(List<int> data) async {
    var ok = await _winSerialBridge.write(data);
    if (ok) {
      _usbConsecutiveWriteFailures = 0;
      return true;
    }
    if (_currentType != ConnectionType.usb ||
        !_usbUseWinSerialBridge ||
        _usbDeviceName == null) {
      _usbConsecutiveWriteFailures++;
      return false;
    }
    final now = DateTime.now();
    if (_usbLastWinReopenAt != null &&
        now.difference(_usbLastWinReopenAt!) < _usbMinRecoveryInterval) {
      _usbConsecutiveWriteFailures++;
      return false;
    }
    if (_usbLastConnectAt != null) {
      final sinceConnect = now.difference(_usbLastConnectAt!);
      if (sinceConnect < _usbRecoveryGracePeriod &&
          _usbRecoveryCountSinceConnect >= _usbMaxRecoveryInGracePeriod) {
        _usbConsecutiveWriteFailures++;
        if (kDebugMode) {
          debugPrint(
              '⚠️ [USB] 连接后 ${_usbRecoveryGracePeriod.inSeconds}s 内已 recovery '
              '$_usbRecoveryCountSinceConnect 次，跳过重开');
        }
        return false;
      }
    }
    if (_usbConsecutiveWriteFailures >= _usbMaxWriteFailuresBeforeStopMavlink) {
      return false;
    }
    _usbLastWinReopenAt = now;
    _usbRecoveryCountSinceConnect++;
    if (kDebugMode) {
      debugPrint(
          '⚠️ [USB] WinBridge 写入失败，尝试重开串口 ${_usbDeviceName} @ $_usbBaudrate');
    }
    try {
      await _reopenWinSerialBridgeForRecovery();
      ok = await _winSerialBridge.write(data);
      if (ok) {
        _usbConsecutiveWriteFailures = 0;
        return true;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [USB] WinBridge 重开/重试写入失败: $e');
      }
    }
    _usbConsecutiveWriteFailures++;
    if (_usbConsecutiveWriteFailures >= _usbMaxWriteFailuresBeforeStopMavlink) {
      if (kDebugMode) {
        debugPrint(
            '⚠️ [USB] 连续写入失败 $_usbConsecutiveWriteFailures 次，仍保持 MAVLink 唤醒重试');
      }
    }
    return false;
  }

  Future<bool> _enqueueWinSerialWrite(List<int> data) {
    return _withUsbSerialLock(() => _winSerialWriteWithRecovery(data));
  }

  Future<void> _cleanupUsbSerialPortResources() async {
    if (!supportsDesktopSerialUsb) return;
    _flushUsbInboundBuffer(force: true);
    _usbInboundFlushTimer?.cancel();
    _usbInboundFlushTimer = null;

    if (Platform.isWindows && _usbUseWinSerialBridge) {
      try {
        await _winUsbSerialSub?.cancel();
      } catch (_) {}
      _winUsbSerialSub = null;
      await _closeWinSerialBridgeWithTimeout();
      _usbUseWinSerialBridge = false;
      return;
    }

    try {
      _serialPortReader?.close();
    } catch (_) {}
    try {
      _serialPort?.close();
    } catch (_) {}
    // close() 只放 OS 句柄，sp_port 本身要 dispose() 才释放；
    // 缺这一步时每次断开都会留下一个原生结构，直到下一次 GC。
    try {
      _serialPort?.dispose();
    } catch (_) {}
    _serialPortReader = null;
    _serialPort = null;
  }

  /// Windows/Linux: 带超时保护的 USB 串口清理，避免 USB 拔出时 close() 阻塞导致软件卡死
  ///
  /// Windows 上拔出 USB 时，COM 口驱动可能无响应，SerialPort.close() 会长时间阻塞。
  /// 通过先让出事件循环（让 UI 更新"正在断开"）再执行清理，超时后强制继续。
  Future<void> _cleanupUsbSerialPortResourcesWithTimeout() async {
    if (!supportsDesktopSerialUsb) return;
    await Future<void>.delayed(Duration.zero);
    try {
      await _cleanupUsbSerialPortResources().timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          debugPrint('⚠️ [断开连接] USB串口关闭超时(3秒)，强制继续。若无法重连请重启Apply。');
          _forceClearUsbSerialHandles();
        },
      );
    } on TimeoutException catch (_) {
      debugPrint('⚠️ [断开连接] USB串口关闭超时，已强制跳过');
      _forceClearUsbSerialHandles();
    }
  }

  void _handleDesktopUsbInboundData(List<int> dataList) {
    if (dataList.isNotEmpty) {
      _usbHasInboundData = true;
      _usbConsecutiveWriteFailures = 0;
    }
    _updateDataReceivedTime();
    // _maybeDebugLogInbound 内部已调用 _onInboundLinkBytes，这里不再重复。
    _maybeDebugLogInbound(dataList, 'USB-Desktop');

    if (_protocolDetector != null &&
        _detectedProtocol == ProtocolType.unknown) {
      for (int byte in dataList) {
        _protocolDetector!.feedData(byte);
      }
    }

    if (_dataStreamController == null || _dataStreamController!.isClosed) {
      if (kDebugMode) {
        debugPrint('⚠️ [串口] 数据流控制器不可用，跳过本包 ${dataList.length} 字节');
      }
      return;
    }
    _enqueueUsbInboundData(dataList);
  }

  void _onDesktopUsbSerialStreamError(Object error, {required int linkGen}) {
    if (_usbTeardownInProgress) return;
    debugPrint('串口读取错误: $error');
    if (_currentType == ConnectionType.usb) {
      _scheduleUsbStreamFault(reason: 'serial_onError', linkGen: linkGen);
    }
  }

  void _onDesktopUsbSerialStreamDone({required int linkGen}) {
    if (_usbTeardownInProgress) return;
    debugPrint('⚠️ [串口] 串口读取完成 - 这可能表示串口被关闭或读取流结束');
    if (_currentType == ConnectionType.usb && _usbDeviceName != null) {
      _scheduleUsbStreamFault(reason: 'serial_onDone', linkGen: linkGen);
    }
  }

  void _scheduleUsbStreamFault({required String reason, required int linkGen}) {
    if (_usbTeardownInProgress) return;
    _usbStreamFaultDebounce?.cancel();
    _usbStreamFaultDebounce = Timer(const Duration(milliseconds: 600), () {
      unawaited(_confirmUsbStreamFault(reason: reason, linkGen: linkGen));
    });
  }

  Future<void> _confirmUsbStreamFault({
    required String reason,
    required int linkGen,
  }) async {
    if (linkGen != _usbLinkGeneration) return;
    if (_usbTeardownInProgress) return;
    if (_currentType != ConnectionType.usb || _usbDeviceName == null) return;

    if (Platform.isWindows && _usbUseWinSerialBridge) {
      try {
        final open = await _winSerialBridge.isOpen();
        if (open) {
          if (kDebugMode) {
            debugPrint('🔌 [USB] $reason 防抖：端口仍开(gen=$linkGen)，忽略掉线');
          }
          return;
        }
      } catch (_) {}
    }

    final msSinceConnect = _usbLastConnectAt == null
        ? -1
        : DateTime.now().difference(_usbLastConnectAt!).inMilliseconds;
    debugPrint(
        '⚠️ [USB] 确认掉线($reason) gen=$linkGen msSinceConnect=$msSinceConnect');
    _setStatus(ConnectionStatus.disconnected);
    _stopConnectionMonitor();
    _scheduleUsbAutoReconnect(reason: reason);
    unawaited(_prepareUsbLinkTeardown(reason: reason));
  }

  void _resetUsbPipelineProbe({
    required String deviceName,
    required int baudrate,
    required String source,
  }) {
    _usbConnectRequestAt = DateTime.now();
    _usbFirstFlutterInboundAt = null;
    _usbFirstStreamEmitAt = null;
    _usbInboundBatchSeq = 0;
    if (kDebugMode) {
      final override = _storageService.getInt('link_protocol_override', 0);
      debugPrint(
          '🧪 [USB延迟探针] connect_request source=$source device=$deviceName baud=$baudrate override=$override');
    }
  }

  void _markUsbFlutterInbound(int bytes) {
    final now = DateTime.now();
    _usbFirstFlutterInboundAt ??= now;
    if (kDebugMode && _usbConnectRequestAt != null && _usbInboundBatchSeq < 3) {
      final dt = now.difference(_usbConnectRequestAt!).inMilliseconds;
      debugPrint('🧪 [USB延迟探针] stage=flutter_inbound bytes=$bytes dt=${dt}ms');
    }
  }

  void _markUsbStreamEmit(int bytes) {
    final now = DateTime.now();
    _usbInboundBatchSeq++;
    _usbFirstStreamEmitAt ??= now;
    if (!kDebugMode) return;
    final connectMs = _usbConnectRequestAt == null
        ? -1
        : now.difference(_usbConnectRequestAt!).inMilliseconds;
    final flutterMs = _usbFirstFlutterInboundAt == null
        ? -1
        : now.difference(_usbFirstFlutterInboundAt!).inMilliseconds;
    if (_usbInboundBatchSeq <= 6) {
      debugPrint(
          '🧪 [USB延迟探针] stage=stream_emit batch=$_usbInboundBatchSeq bytes=$bytes dt_connect=${connectMs}ms dt_flutter=${flutterMs}ms');
    }
  }

  void _enqueueUsbInboundData(List<int> data) {
    if (data.isEmpty) return;
    if (_dataStreamController == null || _dataStreamController!.isClosed) {
      return;
    }
    _markUsbFlutterInbound(data.length);
    // MSP 回包需尽快送达 MspClient，避免 1–2ms 聚合窗口导致请求超时。
    if (_detectedProtocol == ProtocolType.msp) {
      _usbInboundFlushTimer?.cancel();
      _usbInboundFlushTimer = null;
      _usbInboundBuffer.add(data);
      _flushUsbInboundBuffer(force: true);
      return;
    }
    _usbInboundBuffer.add(data);
    final isMavlinkLike = _detectedProtocol == ProtocolType.mavlink ||
        _detectedProtocol == ProtocolType.mavlink2 ||
        _detectedProtocol == ProtocolType.unknown;
    // 关键修复：MAVLink/unknown 链路不再“每个小分片都立刻flush”。
    // 之前这里会因为 isMavlinkLike=true 导致每次 onData 都直接 add 到上层，造成过度分片喂入解析器。
    // 改为短窗口聚合（1ms）+ 达阈值立即flush，减少跨帧分割造成的解析损耗。
    final shouldFlushImmediately =
        _usbInboundBuffer.length >= _usbInboundImmediateFlushBytes;
    if (shouldFlushImmediately ||
        _usbInboundBuffer.length >= _usbInboundMaxBatchBytes) {
      _flushUsbInboundBuffer(force: true);
      return;
    }
    final batchWindow = isMavlinkLike
        ? _usbInboundBatchWindowFastPath
        : _usbInboundBatchWindowDefault;
    _usbInboundFlushTimer ??= Timer(batchWindow, () {
      _flushUsbInboundBuffer(force: true);
    });
  }

  void _flushUsbInboundBuffer({bool force = false}) {
    if (!force && _usbInboundBuffer.isEmpty) return;
    if (_usbInboundBuffer.isEmpty) return;
    final payload = _usbInboundBuffer.takeBytes();
    _usbInboundBuffer = BytesBuilder(copy: false);
    _usbInboundFlushTimer?.cancel();
    _usbInboundFlushTimer = null;
    if (_dataStreamController == null || _dataStreamController!.isClosed)
      return;
    _dataStreamController!.add(payload);
    _markUsbStreamEmit(payload.length);
  }

  /// BLE 小包聚合入口。大包（≥128B，典型 MTU=512 整帧）直接投递，
  /// 零延迟代价；小包进 1ms 窗口聚合，达 256B 立即 flush。
  /// MSP 回包直通避免超时。
  void _enqueueBleInboundData(List<int> data) {
    if (data.isEmpty) return;
    if (_dataStreamController == null || _dataStreamController!.isClosed) return;
    if (_detectedProtocol == ProtocolType.msp ||
        data.length >= _bleSmallPacketThreshold) {
      // 大包/ MSP：直接投递（和改动前行为一致）
      _dataStreamController!.add(data);
      return;
    }
    _bleInboundBuffer.add(data);
    if (_bleInboundBuffer.length >= _bleInboundImmediateFlushBytes ||
        _bleInboundBuffer.length >= _bleInboundMaxBatchBytes) {
      _flushBleInboundBuffer();
      return;
    }
    _bleInboundFlushTimer ??= Timer(
      _bleInboundBatchWindow,
      _flushBleInboundBuffer,
    );
  }

  void _flushBleInboundBuffer() {
    _bleInboundFlushTimer?.cancel();
    _bleInboundFlushTimer = null;
    if (_bleInboundBuffer.isEmpty) return;
    if (_dataStreamController == null || _dataStreamController!.isClosed) return;
    final payload = _bleInboundBuffer.takeBytes();
    _bleInboundBuffer = BytesBuilder(copy: false);
    _dataStreamController!.add(payload);
  }

  /// USB 掉线后自动重连（飞控重启/Port重枚举）
  ///
  /// - 仅在当前连接类型仍为 USB 且开启了自动重连时触发
  /// - 避免与用户主动断开冲突（用户断开会把 _currentType 设为 none）
  void _scheduleUsbAutoReconnect({String reason = 'unknown'}) {
    if (!_autoReconnect) return;
    if (_currentType != ConnectionType.usb) return;
    if (_userManuallyDisconnectedUsb) return;
    if (_fcRebootReconnectFuture != null) return;

    // 如果已经在连或已连，不要重复触发
    if (_status == ConnectionStatus.connecting ||
        _status == ConnectionStatus.connected) return;

    // 连接后短时间内抑制自动重连，避免误报掉线引发 disconnect+connect 风暴
    if (_usbLastConnectAt != null &&
        DateTime.now().difference(_usbLastConnectAt!) <
            _usbAutoReconnectGraceAfterConnect) {
      if (kDebugMode) {
        debugPrint(
            '🔁 [USB] 连接后 ${_usbAutoReconnectGraceAfterConnect.inSeconds}s 内抑制自动重连($reason)');
      }
      return;
    }

    // 避免并发重连
    if (_usbAutoReconnectInProgress) return;

    _usbAutoReconnectTimer?.cancel();
    _usbAutoReconnectTimer = Timer(const Duration(seconds: 2), () async {
      // 2秒后再开始尝试，给飞控重启/Port枚举留时间
      if (!_autoReconnect) return;
      if (_currentType != ConnectionType.usb) return;
      if (_status == ConnectionStatus.connected ||
          _status == ConnectionStatus.connecting) return;
      if (_usbAutoReconnectInProgress) return;

      _usbAutoReconnectInProgress = true;
      try {
        debugPrint('🔁 [USB] 检测到掉线($reason)，开始自动重连...');
        // 快速重试：最多约 25 秒（典型飞控重启窗口）
        await reconnectFromSavedSettings(
          initialDelay: Duration.zero,
          maxAttempts: 25,
          retryDelay: const Duration(seconds: 1),
        );
      } finally {
        _usbAutoReconnectInProgress = false;
      }
    });
  }

  /// DTU 模块重启后 TCP/5003 会断开；需多次重试等待模块三通道重新上线（约 20~40s）。
  void _scheduleDtuAutoReconnect({String reason = 'unknown'}) {
    if (!_autoReconnect) return;
    if (_currentType != ConnectionType.dtuCloud) return;
    if (_lastDtuCloudConnectErrorCode == dtuCloudErrorImeiInUse) return;
    if (_lastDtuCloudConnectErrorCode == dtuCloudErrorKicked) return;
    if (_status == ConnectionStatus.connecting ||
        _status == ConnectionStatus.connected) {
      return;
    }
    if (_dtuAutoReconnectInProgress) return;

    _dtuAutoReconnectTimer?.cancel();
    _dtuAutoReconnectTimer = Timer(const Duration(seconds: 5), () async {
      if (!_autoReconnect) return;
      if (_currentType != ConnectionType.dtuCloud) return;
      if (_status == ConnectionStatus.connected ||
          _status == ConnectionStatus.connecting) {
        return;
      }
      if (_dtuAutoReconnectInProgress) return;

      _dtuAutoReconnectInProgress = true;
      try {
        debugPrint('🔁 [DTU] 检测到掉线($reason)，等待模块重启并重连...');
        await reconnectFromSavedSettings(
          initialDelay: const Duration(seconds: 10),
          maxAttempts: 30,
          retryDelay: const Duration(seconds: 2),
        );
      } finally {
        _dtuAutoReconnectInProgress = false;
      }
    });
  }

  // 经典蓝牙相关（通过platform channel - Android）
  static const MethodChannel _classicBtChannel =
      MethodChannel('com.agc.groundcontrol/classic_bluetooth');
  String? _classicBtDeviceAddress;

  /// 当前 SPP 连接在 UI 上展示的友好名（如 AET-H743-Basic）；与 [_classicBtDeviceAddress] 同步清空。
  String? _classicBtDisplayName;

  /// 经典蓝牙（SPP）当前展示名；用于连接设置左侧卡片在未扫描时仍能显示型号与设备动图。
  String? get classicBluetoothDisplayName => _classicBtDisplayName;

  /// 最近一次 Windows/Android SPP 连接失败时的原生错误详情。
  String? _lastClassicBtConnectError;
  String? get lastClassicBtConnectError => _lastClassicBtConnectError;

  void _clearClassicBluetoothLinkState() {
    _classicBtDeviceAddress = null;
    _classicBtDisplayName = null;
  }

  String? _extractClassicBtPlatformError(PlatformException e) {
    final details = e.details;
    if (details is Map) {
      final message = details['message'] ?? details['errorMessage'];
      if (message != null && message.toString().trim().isNotEmpty) {
        return message.toString();
      }
    }
    if (e.message != null && e.message!.trim().isNotEmpty) {
      return e.message;
    }
    return null;
  }

  /// 释放原生 SPP 句柄（Dart 已断开但 macOS 静态变量仍占用时，首次卡片连接会失败）。
  Future<void> _releaseClassicBluetoothNative() async {
    try {
      await _classicBtChannel.invokeMethod('disconnect').timeout(
        const Duration(seconds: 2),
        onTimeout: () {
          debugPrint('⚠️ [SPP蓝牙] 预清理原生连接超时');
          return null;
        },
      );
    } catch (e) {
      debugPrint('⚠️ [SPP蓝牙] 预清理原生连接: $e');
    }
    await Future.delayed(const Duration(milliseconds: 150));
  }

  /// 经 MethodChannel 发起一次经典蓝牙连接（不含 handler 注册与状态机）。
  Future<bool> _invokeClassicBluetoothConnect(String deviceAddress) async {
    try {
      final result = await _classicBtChannel.invokeMethod<bool>('connect', {
        'address': deviceAddress,
      }).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          debugPrint('❌ [SPP蓝牙] 连接超时（30秒）');
          return false;
        },
      );
      return result == true;
    } on PlatformException catch (e) {
      debugPrint('❌ [SPP蓝牙] 连接平台异常: ${e.code}, ${e.message}');
      if (e.details != null) {
        debugPrint('❌ [SPP蓝牙] 错误详情: $e.details');
      }
      _lastClassicBtConnectError = _extractClassicBtPlatformError(e);
      return false;
    }
  }

  bool _looksLikeBtMacAddress(String raw) {
    final t = raw.trim().replaceAll(RegExp(r'\s'), '');
    return RegExp(r'^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$',
            caseSensitive: false)
        .hasMatch(t);
  }

  String? _normalizeClassicFriendlyName(String? raw) {
    if (raw == null) return null;
    final t = raw.trim();
    if (t.isEmpty) return null;
    if (_looksLikeBtMacAddress(t)) return null;
    final lower = t.toLowerCase();
    if (lower == 'bluetooth' ||
        lower == 'bluetooth le' ||
        lower == 'bluetoothlowenergy') {
      return null;
    }
    if (t == '未知设备' || lower == 'unknown device' || t == '蓝牙') return null;
    return t;
  }

  /// 已连接 SPP 但仅有 MAC 等占位信息时，从系统已配对列表补全展示名（不重连）。
  Future<void> refreshClassicBluetoothDisplayNameFromSystem() async {
    final addr = _classicBtDeviceAddress;
    if (addr == null || addr.isEmpty) return;
    if (_normalizeClassicFriendlyName(_classicBtDisplayName) != null) return;
    try {
      final paired = await getClassicBluetoothDevices();
      final addrNorm = addr.trim().toUpperCase();
      for (final d in paired) {
        final a = (d['address'] ?? d['deviceId'] ?? '')
            .toString()
            .trim()
            .toUpperCase();
        if (a != addrNorm) continue;
        final n = _normalizeClassicFriendlyName((d['name'] ?? '').toString());
        if (n != null) {
          _classicBtDisplayName = n;
          debugPrint('✅ [SPP蓝牙] 已从系统配对列表补全展示名: $n ($addrNorm)');
          return;
        }
      }
    } catch (e) {
      debugPrint('⚠️ [SPP蓝牙] 从系统补全展示名失败: $e');
    }
  }

  // Android WiFi 组播锁（用于允许接收 UDP 组播/部分广播）
  static const MethodChannel _wifiMulticastChannel =
      MethodChannel('com.agc.groundcontrol/wifi_multicast');

  // Windows 蓝牙相关
  WindowsBluetoothService? _windowsBtService;
  StreamSubscription<WindowsBleConnectionState>? _windowsBtStateSubscription;
  StreamSubscription<List<int>>? _windowsBtDataSubscription;
  String? _windowsBtDeviceId;

  // 存储服务
  final StorageService _storageService = StorageService();

  // 标志：是否在静默模式下（用于避免在dispose时触发UI更新）
  bool _isSilentMode = false;

  String _localizedStatusText({required String zh, required String en}) {
    final rawLang =
        (_storageService.getString('app_language') ?? '').toLowerCase();
    final isZh = rawLang.isEmpty || rawLang.startsWith('zh');
    return isZh ? zh : en;
  }

  void _setStatus(ConnectionStatus status) {
    final oldStatus = _status;
    _status = status;
    if (oldStatus != status) {
      _notifyConnectionUiChanged();
    }
    if (status == ConnectionStatus.connected) {
      _connectedOnce = true;
      _persistVerifiedUsbPortIfReady();
    }
    _syncBleKeepAlive(oldStatus, status);

    // 连接状态变化时提示用户（除非在静默模式下）
    if (oldStatus != status && !_isSilentMode) {
      try {
        final alertService = AlertService();
        String statusText;
        int severity;

        switch (status) {
          case ConnectionStatus.connecting:
            // 连接中由连接页卡片转圈/顶栏展示，不弹告警避免卡 UI。
            return;
          case ConnectionStatus.connected:
            if (_dtuCloudAssistActive || _mavlinkRemoteGuestActive) {
              return;
            }
            statusText =
                _localizedStatusText(zh: AppText.tr('连接成功', 'Connected'), en: 'Connection successful');
            severity = 6; // INFO
            break;
          case ConnectionStatus.disconnected:
            statusText = _localizedStatusText(zh: AppText.tr('连接已断开', 'Disconnected'), en: 'Disconnected');
            severity = 4; // WARNING
            break;
          case ConnectionStatus.error:
            statusText =
                _localizedStatusText(zh: AppText.tr('连接错误', 'Connection error'), en: 'Connection error');
            severity = 3; // ERROR
            break;
        }

        alertService.addAlert(severity, statusText, 'CONNECTION_STATUS');
      } catch (e) {
        // 忽略AlertService调用时的异常（可能在dispose时发生）
        debugPrint('⚠️ [ConnectionService] 设置状态时AlertService异常: $e');
      }
    }
  }

  /// 静默设置状态，不触发AlertService（用于dispose时避免UI更新）
  /// 断开/失败时把阶段复位；具体的"等待重连"由重连调度器推进。
  void _syncBlePhaseOnStatus(ConnectionStatus status) {
    if (_currentType != ConnectionType.bluetooth || isClassicBluetooth) return;
    switch (status) {
      case ConnectionStatus.connected:
        // ready 由 notify 就绪处推进，这里不覆盖
        break;
      case ConnectionStatus.connecting:
        break;
      case ConnectionStatus.disconnected:
        bleStatus.update(BleSessionPhase.idle);
        bleStatus.setReconnectAttempt(0);
        break;
      case ConnectionStatus.error:
        bleStatus.update(BleSessionPhase.failed);
        break;
    }
  }

  /// 连接就绪后在后台补一次配对。
  ///
  /// 好处：已配对设备重连更快，`autoConnect` 由控制器守候时也更稳
  /// （配对信息在链路层可用，不用每次重新协商加密）。
  /// 用 Just Works 的模块系统会自动接受；需要 PIN 的模块会弹框，
  /// 失败也只是没配上，不影响当前连接。
  void _scheduleBleBondIfNeeded(BluetoothDevice device) {
    // 默认关闭：实测 AET-405A-ble 模块不支持配对，createBond 会在
    // BOND_NONE -> BOND_BONDING 后超时（btm_ble_conn_proc_timer_timeout），
    // 期间链路被 SMP 流程占用，反而拖慢数据。
    // 确认某款模块需要配对时，再按机型白名单打开。
    const autoBondEnabled = false;
    if (!autoBondEnabled) return;
    if (!Platform.isAndroid || isClassicBluetooth) return;
    unawaited(() async {
      try {
        final state = await device.bondState
            .first
            .timeout(const Duration(seconds: 2));
        if (state == BluetoothBondState.bonded) return;
        BleTimeline.mark('bond_start');
        await device.createBond(timeout: 20);
        BleTimeline.mark('bond_ok');
        debugPrint('🔗 [BLE] 已与 ${device.remoteId} 配对，后续重连更快');
      } catch (e) {
        debugPrint('ℹ️ [BLE] 后台配对未完成（不影响连接）: $e');
      }
    }());
  }

  /// BLE 连接期间维持前台服务，退后台不被回收；断开/切换链路时关闭。
  void _syncBleKeepAlive(ConnectionStatus oldStatus, ConnectionStatus status) {
    _syncBlePhaseOnStatus(status);
    if (!Platform.isAndroid) return;
    try {
      final isBleLink =
          _currentType == ConnectionType.bluetooth && !isClassicBluetooth;
      if (status == ConnectionStatus.connected && isBleLink) {
        unawaited(
          BleSessionKeepAlive.start(
            deviceName: _bluetoothDevice?.platformName ??
                _bluetoothDevice?.remoteId.toString(),
          ),
        );
      } else if (status != ConnectionStatus.connected &&
          oldStatus == ConnectionStatus.connected) {
        unawaited(BleSessionKeepAlive.stop());
      }
    } catch (e) {
      debugPrint('⚠️ [BLE保活] 状态同步失败: $e');
    }
  }

  void _setStatusSilently(ConnectionStatus status) {
    final oldStatus = _status;
    _status = status;
    if (oldStatus != status) {
      _notifyConnectionUiChanged();
    }
    if (status == ConnectionStatus.connected) {
      _connectedOnce = true;
    }
    // 不调用AlertService，避免在dispose时触发UI更新
  }

  Future<void> _acquireAndroidWifiMulticastLockIfNeeded() async {
    if (!Platform.isAndroid) return;
    try {
      await _wifiMulticastChannel.invokeMethod('acquire');
    } catch (e) {
      debugPrint('⚠️ [UDP] 获取Android WiFi MulticastLock失败: $e');
    }
  }

  Future<void> _releaseAndroidWifiMulticastLockIfNeeded() async {
    if (!Platform.isAndroid) return;
    try {
      await _wifiMulticastChannel.invokeMethod('release');
    } catch (e) {
      // 释放失败不影响主流程（例如通道未初始化、系统不支持等）
      debugPrint('⚠️ [UDP] 释放Android WiFi MulticastLock失败: $e');
    }
  }

  /// 获取连接状态详情
  /// 参考：工程1 TcpDataPoller.java 第84-92行
  /// 区分首次连接失败和已连接后断开
  bool get hasConnectedOnce => _connectedOnce;

  /// 初始化协议检测器
  /// 参考：工程1 TcpDataPoller.java 第57-70行
  void _initProtocolDetector() {
    _protocolDetector = ProtocolDetector(
      onProtocolDetected: _commitDetectedProtocol,
    );
  }

  /// 启动连接监控
  void _startConnectionMonitor() {
    _connectionMonitorTimer?.cancel();
    _lastDataReceivedTime = DateTime.now();

    _connectionMonitorTimer = Timer.periodic(_monitorInterval, (timer) {
      if (!isConnected) {
        timer.cancel();
        return;
      }

      // 检查数据接收情况
      if (_lastDataReceivedTime != null) {
        final timeSinceLastData =
            DateTime.now().difference(_lastDataReceivedTime!);
        if (timeSinceLastData > const Duration(seconds: 10)) {
          // 4G 数传 v3 门控需等待 :5002 遥测确认 lua_ver（周期可达 60s），勿过早重连。
          // INAV/MSP USB 常静默等待请求，勿按 MAVLink 无数据 30s 即重连（会 close/open 风暴导致 WriteFile 121）。
          Duration? noDataReconnectAfter;
          if (_currentType == ConnectionType.dtuCloud) {
            noDataReconnectAfter = const Duration(seconds: 90);
          } else if (_currentType == ConnectionType.usb &&
              (_detectedProtocol == ProtocolType.msp ||
                  _detectedProtocol == ProtocolType.unknown)) {
            noDataReconnectAfter = const Duration(seconds: 180);
          } else if (_currentType == ConnectionType.bluetooth) {
            // BLE/SPP 拉参常有数十秒洪峰后静默；更重要的是 MSP 链路本身就是
            // 「有问才答」，空闲时一个字节都不会有。静默 ≠ 掉线：真实掉线由
            // BLE connectionState（Android/iOS）与原生断开回调（SPP / Windows BLE）
            // 上报，这里只对「本该持续吐流」的 MAVLink / CRSF 做无数据重连。
            //
            // 旧逻辑固定 120s 就 _attemptReconnect()：Windows BLE 侧 connectDevice
            // 会因 "Already connected" 返回 false，把状态打成 error 并摘掉数据订阅，
            // 于是一条健康的空闲链路每 2 分钟「自己断」一次。
            final streaming = _detectedProtocol == ProtocolType.mavlink ||
                _detectedProtocol == ProtocolType.mavlink2 ||
                _detectedProtocol == ProtocolType.crsf;
            noDataReconnectAfter =
                streaming ? const Duration(seconds: 60) : null;
          } else {
            noDataReconnectAfter = const Duration(seconds: 30);
          }
          // 静默本就正常的链路（MSP 蓝牙等）不重连、也不刷「未收到数据」日志：
          // 监控每 3s 一跳，空闲一条 MSP 链路会把控制台刷满。
          if (noDataReconnectAfter != null) {
            debugPrint(
                '警告：已${timeSinceLastData.inSeconds}秒未收到数据（阈值 ${noDataReconnectAfter.inSeconds}s）');
            if (_autoReconnect &&
                timeSinceLastData > noDataReconnectAfter &&
                !_usbReconnectInProgress &&
                _status != ConnectionStatus.connecting) {
              debugPrint('尝试自动重连...');
              _attemptReconnect();
            }
          }
        }
      }

      // Windows BLE：原生不上报 GATT 掉线，空闲链路靠低频探活兜底
      //（见 [_probeWindowsBleLiveness]；非 MSP / 有数据流时内部直接返回）。
      if (Platform.isWindows && _currentType == ConnectionType.bluetooth) {
        final last = _lastWinBleLivenessAt;
        if (last == null ||
            DateTime.now().difference(last) >= const Duration(seconds: 20)) {
          _lastWinBleLivenessAt = DateTime.now();
          unawaited(_probeWindowsBleLiveness());
        }
      }
    });
  }

  /// 停止连接监控
  void _stopConnectionMonitor() {
    _connectionMonitorTimer?.cancel();
    _connectionMonitorTimer = null;
    _lastDataReceivedTime = null;
  }

  /// 更新数据接收时间
  void _updateDataReceivedTime() {
    _lastDataReceivedTime = DateTime.now();
  }

  /// 是否应对当前链路发送 MAVLink GCS 侧唤醒流量（HEARTBEAT 等）。
  /// 参考：QGroundControl 链路上线后周期性 HEARTBEAT；Mission Planner 串口侧另有 DTR/线控（见 Android MainActivity）。
  bool _wantsMavlinkGcsTraffic() {
    if (_isAm32ExclusiveMode) return false;
    if (_currentType == ConnectionType.usb &&
        _detectedProtocol == ProtocolType.msp &&
        _mspActiveProbeConfirmed) {
      return false;
    }
    if (_currentType == ConnectionType.usb &&
        _detectedProtocol == ProtocolType.unknown &&
        _usbMspProbeFinished &&
        !_usbHasInboundData &&
        _usbConsecutiveWriteFailures >= _usbMaxWriteFailuresBeforeStopMavlink) {
      return false;
    }
    switch (_detectedProtocol) {
      case ProtocolType.unknown:
      case ProtocolType.mavlink:
      case ProtocolType.mavlink2:
        return true;
      case ProtocolType.msp:
        // USB 上 MSP 未主动确认前仍发 MAVLink 唤醒，便于纠正误判并拉起 AP 遥测。
        return _currentType == ConnectionType.usb && !_mspActiveProbeConfirmed;
      default:
        return false;
    }
  }

  void _stopGcsMavlinkLinkWake() {
    _gcsMavlinkHeartbeatTimer?.cancel();
    _gcsMavlinkHeartbeatTimer = null;
  }

  /// Connection successful后：短时 burst + 约 1Hz 周期 GCS HEARTBEAT，打破「外设静默等地面站先发」的死锁（与 QGC 行为对齐）。
  void _startGcsMavlinkLinkWake() {
    _stopGcsMavlinkLinkWake();
    _debugInboundChunkCount = 0;
    Future<void> sendOne() async {
      if (!isConnected || !_wantsMavlinkGcsTraffic()) return;
      await MavlinkCommandBuilder.sendHeartbeat(this);
    }

    unawaited(sendOne());
    unawaited(Future.delayed(const Duration(milliseconds: 50), sendOne));
    unawaited(Future.delayed(const Duration(milliseconds: 150), sendOne));
    unawaited(Future.delayed(const Duration(milliseconds: 300), sendOne));
    unawaited(Future.delayed(const Duration(milliseconds: 600), sendOne));

    _gcsMavlinkHeartbeatTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!isConnected) {
        _stopGcsMavlinkLinkWake();
        return;
      }
      if (!_wantsMavlinkGcsTraffic()) {
        _stopGcsMavlinkLinkWake();
        return;
      }
      unawaited(MavlinkCommandBuilder.sendHeartbeat(this));
    });
  }

  /// USB 串口连接后：先探测 MSP（INAV/Betaflight 常静默），成功则不再发 MAVLink 唤醒流量。
  void _startLinkWakeAfterUsbConnect() {
    _mspActiveProbeConfirmed = false;
    _startGcsMavlinkLinkWake();
    unawaited(_usbConnectMspProbeThenMaybeMavlinkWake());
  }

  Future<void> _usbConnectMspProbeThenMaybeMavlinkWake() async {
    _usbMspProbeFinished = false;

    // 先仅跑 MAVLink GCS 唤醒（已在 _startLinkWakeAfterUsbConnect 启动），
    // 2.5s 内若已有入站数据/HEARTBEAT 则视为 MAVLink 飞控，不再并发 MSP 探测（避免 WinBridge WriteFile 121）。
    for (var i = 0; i < 25; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!isConnected || _currentType != ConnectionType.usb) {
        _usbMspProbeFinished = true;
        return;
      }
      if (_usbHasInboundData ||
          LinkProtocolGuard.isMavlinkProtocol(_detectedProtocol)) {
        _usbMspProbeFinished = true;
        if (!LinkProtocolGuard.isMavlinkProtocol(_detectedProtocol)) {
          forceDetectedProtocol(
              ProtocolType.mavlink2, 'usb_inbound_assume_mavlink');
        }
        if (kDebugMode) {
          debugPrint('🔍 [USB/MSP] 已收到入站数据，跳过 MSP 探测');
        }
        // 仅凭「收到过字节」下的 MAVLink 判断是暂定的，安排退避重探。
        scheduleUsbMspReprobe('usb_inbound_assume_mavlink');
        return;
      }
      final snap = _currentLinkTelemetrySnapshot();
      if (snap.hasMavlinkHeartbeat && snap.systemId > 0) {
        _usbMspProbeFinished = true;
        if (!LinkProtocolGuard.isMavlinkProtocol(_detectedProtocol)) {
          forceDetectedProtocol(
              ProtocolType.mavlink2, 'usb_heartbeat_assume_mavlink');
        }
        if (kDebugMode) {
          debugPrint('🔍 [USB/MSP] 已收到 HEARTBEAT，跳过 MSP 探测');
        }
        return;
      }
    }

    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!isConnected || _currentType != ConnectionType.usb) {
      _usbMspProbeFinished = true;
      return;
    }
    if (_detectedProtocol == ProtocolType.msp) {
      _usbMspProbeFinished = true;
      return;
    }
    if (LinkProtocolGuard.isMavlinkProtocol(_detectedProtocol)) {
      _usbMspProbeFinished = true;
      return;
    }

    var mspOk = false;
    for (var attempt = 0; attempt < 3 && !mspOk; attempt++) {
      if (!isConnected || _currentType != ConnectionType.usb) break;
      if (LinkProtocolGuard.isMavlinkProtocol(_detectedProtocol)) break;
      if (_shouldRejectMspCommit(probePayloadValid: true)) break;
      if (attempt > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      mspOk = await _probeMspOnCurrentLink();
    }
    _usbMspProbeFinished = true;
    if (!isConnected || _currentType != ConnectionType.usb) return;
    if (mspOk || _detectedProtocol == ProtocolType.msp) {
      if (_mspActiveProbeConfirmed) {
        if (kDebugMode) {
          debugPrint('🔍 [USB/MSP] 主动探测确认 MSP，停止 MAVLink GCS 唤醒');
        }
        _stopGcsMavlinkLinkWake();
      }
      return;
    }
    if (!LinkProtocolGuard.isMavlinkProtocol(_detectedProtocol)) {
      if (kDebugMode) {
        debugPrint('🔍 [USB/MSP] 探测未确认 MSP，默认 MAVLink2 并继续 GCS 唤醒');
      }
      forceDetectedProtocol(ProtocolType.mavlink2, 'usb_probe_default_mavlink');
    }
    if (_usbConsecutiveWriteFailures >= _usbMaxWriteFailuresBeforeStopMavlink) {
      if (kDebugMode) {
        debugPrint('🔍 [USB/MSP] 串口写入曾失败，仍尝试继续 MAVLink GCS 唤醒');
      }
    }
    _startGcsMavlinkLinkWake();
    // 「探测没成功 → 默认 MAVLink2」不是结论，只是兜底。飞控刚上电 / 正在重启 /
    // 首包丢失都会让 INAV 错过这一次探测，按退避继续重探直到收到 HEARTBEAT。
    scheduleUsbMspReprobe('usb_probe_default_mavlink');
  }

  /// 主动发送 MSP_API_VERSION，用于 USB 连接后识别 INAV/Betaflight。
  Future<bool> probeMspProtocol() {
    if (_detectedProtocol == ProtocolType.msp) {
      return Future<bool>.value(true);
    }
    final inFlight = _usbMspProbeInFlight;
    if (inFlight != null) return inFlight;
    final future = _probeMspOnCurrentLink();
    _usbMspProbeInFlight = future;
    return future.whenComplete(() {
      if (identical(_usbMspProbeInFlight, future)) {
        _usbMspProbeInFlight = null;
      }
    });
  }

  Future<bool> _probeMspOnCurrentLink() async {
    if (_detectedProtocol == ProtocolType.msp) return true;
    // 有校验通过的 API_VERSION 响应即可推翻「暂定 MAVLink」；
    // 但真实 HEARTBEAT 确认过的 MAVLink 链路直接放弃（省一次 1.2s 往返）。
    if (mavlinkHeartbeatConfirmed) return false;
    if (_shouldRejectMspCommit(
        probePayloadValid: true, allowOverrideUnconfirmedMavlink: true)) {
      return false;
    }
    final client = sharedMspClient;
    client.start();
    try {
      final ok = await probeMspApiVersion(client);
      if (!ok) return false;
      if (mavlinkHeartbeatConfirmed) return false;
      _mspActiveProbeConfirmed = true;
      if (_detectedProtocol != ProtocolType.msp) {
        forceVerifiedMspProtocol('usb_connect_probe');
      }
      return _detectedProtocol == ProtocolType.msp || ok;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('🔍 [USB/MSP] 探测未响应（可能为 ArduPilot/MAVLink）: $e');
      }
      return false;
    }
  }

  /// 蓝牙（SPP / Windows BLE / Android BLE）连接成功后主动识别 MSP。
  ///
  /// 蓝牙链路和 USB 一样会遇到「静默飞控」：INAV / Betaflight 只有收到
  /// 请求才回包，被动检测永远等不到首帧，设备详情页就一直停在「协议 --」，
  /// 必须手动进一次飞控设置（那里会调用 [probeMspProtocol]）才识别。
  /// 这里在连接成功后按退避计划自动补上这次探测。
  void _startBluetoothMspIdentify(String source) {
    if (_currentType != ConnectionType.bluetooth) return;
    _cancelBluetoothMspIdentify();
    _btMspProbeSource = source;
    // 新连接：清掉上一次链路的存活探测计数，避免刚连上就被判掉线。
    _winBleLivenessFailures = 0;
    _lastWinBleLivenessAt = null;
    _armBluetoothMspIdentify();
  }

  void _armBluetoothMspIdentify() {
    _btMspProbeTimer?.cancel();
    if (_btMspProbeAttempt >= _btMspProbeDelaysMs.length) return;
    final delay = _btMspProbeDelaysMs[_btMspProbeAttempt];
    _btMspProbeTimer = Timer(Duration(milliseconds: delay), () {
      unawaited(_runBluetoothMspIdentify());
    });
  }

  Future<void> _runBluetoothMspIdentify() async {
    _btMspProbeAttempt++;
    if (!isConnected || _currentType != ConnectionType.bluetooth) {
      _cancelBluetoothMspIdentify();
      return;
    }
    // 只要协议已经定案（MSP / MAVLink / CRSF）就绝不再发 MSP 帧。
    // 蓝牙链路没有「探测失败 → 默认 MAVLink」的兜底，所以一旦被计分器判成
    // MAVLink，那是 3 个 CRC 校验通过的真帧（ArduPilot），属于硬证据，
    // 不能再拿 MSP 去打扰 —— 这正是「AP 被认成 INAV」最容易出事的入口。
    if (_detectedProtocol != ProtocolType.unknown || mavlinkHeartbeatConfirmed) {
      _cancelBluetoothMspIdentify();
      return;
    }
    final ok = await probeMspProtocol();
    if (!isConnected || _currentType != ConnectionType.bluetooth) {
      _cancelBluetoothMspIdentify();
      return;
    }
    if (ok || _detectedProtocol == ProtocolType.msp) {
      if (kDebugMode) {
        debugPrint(
            '✅ [蓝牙/MSP] 主动探测确认 MSP（source=$_btMspProbeSource，第 $_btMspProbeAttempt 次）');
      }
      _cancelBluetoothMspIdentify();
      return;
    }
    if (kDebugMode) {
      debugPrint(
          '🔍 [蓝牙/MSP] 第 $_btMspProbeAttempt 次探测未确认（source=$_btMspProbeSource），继续退避重试');
    }
    _armBluetoothMspIdentify();
  }

  void _cancelBluetoothMspIdentify() {
    _btMspProbeTimer?.cancel();
    _btMspProbeTimer = null;
    _btMspProbeAttempt = 0;
  }

  /// Windows BLE 存活探测。
  ///
  /// 原生 handler 只维护「自己发起的 connect/disconnect」，没有订阅 WinRT 的
  /// `GattSession` 会话状态，飞控关机 / 飞出范围时 Dart 侧会一直停在 connected。
  /// MSP 链路本来就不吐数据，不能靠「无数据」判断，于是空闲时定期发一次
  /// MSP_API_VERSION：有回包 = 链路活着；连续两次无回包 = 判定掉线并自动重连。
  Future<void> _probeWindowsBleLiveness() async {
    if (!Platform.isWindows) return;
    if (!isConnected || _currentType != ConnectionType.bluetooth) return;
    if (_detectedProtocol != ProtocolType.msp) return;
    if (_windowsBtService == null || _windowsBtDeviceId == null) return;
    // 链路还在吐数据就不用探活（配置器拉参、轮询期间不会走到这里）。
    if (_lastDataReceivedTime != null &&
        DateTime.now().difference(_lastDataReceivedTime!) <
            const Duration(seconds: 45)) {
      return;
    }
    // 队列里还有别人的请求：这一轮不算「无回包」，跳过即可。
    final client = sharedMspClient;
    if (client.pendingRequestCount > 0) return;
    final ok = await probeMspApiVersion(client);
    if (!isConnected || _currentType != ConnectionType.bluetooth) return;
    if (ok) {
      _winBleLivenessFailures = 0;
      _updateDataReceivedTime();
      return;
    }
    _winBleLivenessFailures++;
    debugPrint(
        '🔍 [Windows蓝牙] 存活探测失败 $_winBleLivenessFailures/3（无 MSP 回包）');
    if (_winBleLivenessFailures < 3) return;
    _winBleLivenessFailures = 0;
    debugPrint('🔌 [Windows蓝牙] 连续三次存活探测无回包，判定已掉线');
    // 原生 handler 的状态可能还停在 Connected：先主动断开，否则自动重连会
    // 在 connectWindowsBluetooth 里「复用」这条死链。
    try {
      await _windowsBtService?.disconnectDevice();
    } catch (e) {
      debugPrint('⚠️ [Windows蓝牙] 清理死链失败: $e');
    }
    _cancelBluetoothMspIdentify();
    _stopBleFrequencyReport();
    _stopConnectionMonitor();
    if (_isSilentMode) {
      _setStatusSilently(ConnectionStatus.disconnected);
    } else {
      _setStatus(ConnectionStatus.disconnected);
    }
    if (_autoReconnect && _connectedOnce) {
      _scheduleBluetoothAutoReconnect(reason: 'win_ble_liveness');
    }
  }

  void _maybeDebugLogInbound(List<int> data, String source) {
    _onInboundLinkBytes(data);
    if (!kDebugMode || data.isEmpty) return;
    if (_debugInboundChunkCount >= 3) return;
    _debugInboundChunkCount++;
    final hex = data.length > 24
        ? '${data.take(24).map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0')).join(' ')}…'
        : data
            .map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0'))
            .join(' ');
    debugPrint(
        '🔗 [链路诊断#$_debugInboundChunkCount] $source ${data.length}B $hex');
  }

  /// 更新BLE数据接收统计（用于诊断刷新频率问题）
  void _updateBleReceiveStatistics() {
    final now = DateTime.now();

    // 初始化统计
    if (_bleReceiveStartTime == null) {
      _bleReceiveStartTime = now;
      _bleReceiveCount = 0;
      _startBleFrequencyReport();
    }

    _bleReceiveCount++;
    _bleReceiveLastTime = now;

    // 计算频率（每秒更新一次）
    if (_bleReceiveStartTime != null) {
      final elapsed = now.difference(_bleReceiveStartTime!);
      if (elapsed.inSeconds > 0) {
        _bleReceiveFrequency = _bleReceiveCount / elapsed.inSeconds;
      }
    }
  }

  /// 启动BLE频率报告定时器（每5秒报告一次）
  void _startBleFrequencyReport() {
    _bleFrequencyReportTimer?.cancel();

    // 立即输出一次初始状态（如果已有数据）
    if (_bleReceiveStartTime != null && _bleReceiveCount > 0) {
      final elapsed = DateTime.now().difference(_bleReceiveStartTime!);
      if (elapsed.inSeconds > 0) {
        final currentFreq = _bleReceiveCount / elapsed.inSeconds;
        debugPrint(
            '📊 [BLE频率统计] 初始状态 - 接收频率: ${currentFreq.toStringAsFixed(2)}Hz, '
            '总接收次数: $_bleReceiveCount, '
            '运行时间: ${elapsed.inSeconds}秒');
      }
    } else {
      debugPrint('📊 [BLE频率统计] 已启动，等待数据接收...');
    }

    _bleFrequencyReportTimer =
        Timer.periodic(const Duration(seconds: 5), (timer) {
      if (_status == ConnectionStatus.connected &&
          _currentType == ConnectionType.bluetooth) {
        if (_bleReceiveStartTime != null && _bleReceiveCount > 0) {
          final elapsed = DateTime.now().difference(_bleReceiveStartTime!);
          final currentFreq = elapsed.inSeconds > 0
              ? _bleReceiveCount / elapsed.inSeconds
              : 0.0;

          debugPrint('📊 [BLE频率统计] 接收频率: ${currentFreq.toStringAsFixed(2)}Hz, '
              '总接收次数: $_bleReceiveCount, '
              '运行时间: ${elapsed.inSeconds}秒');

          // 如果频率过低（<2Hz），发出警告
          if (currentFreq < 2.0) {
            debugPrint(
                '⚠️ [BLE频率警告] 接收频率过低 (${currentFreq.toStringAsFixed(2)}Hz)，可能影响UI刷新！');
          }
        } else {
          debugPrint('📊 [BLE频率统计] 等待数据接收中...');
        }
      } else {
        timer.cancel();
      }
    });
  }

  /// 停止BLE频率报告并重置统计
  void _stopBleFrequencyReport() {
    _bleFrequencyReportTimer?.cancel();
    _bleFrequencyReportTimer = null;
    _bleReceiveCount = 0;
    _bleReceiveStartTime = null;
    _bleReceiveLastTime = null;
    _bleReceiveFrequency = 0.0;
  }

  /// 获取当前BLE接收频率（用于外部查询）
  double get bleReceiveFrequency => _bleReceiveFrequency;

  /// 获取BLE数据接收总次数（用于统计对比）
  int get bleReceiveCount => _bleReceiveCount;

  /// 验证BLE连接参数是否生效
  void _verifyBleConnectionParams() {
    if (_bleReceiveStartTime == null || _bleReceiveCount == 0) {
      debugPrint('⚠️ [BLE参数验证] 尚未收到数据，无法验证连接参数');
      return;
    }

    final elapsed = DateTime.now().difference(_bleReceiveStartTime!);
    if (elapsed.inSeconds < 3) {
      // 数据接收时间太短，无法准确判断
      return;
    }

    final currentFreq = _bleReceiveCount / elapsed.inSeconds;

    debugPrint('📊 [BLE参数验证] 连接参数验证结果:');
    debugPrint('   数据接收频率: ${currentFreq.toStringAsFixed(2)}Hz');
    debugPrint('   总接收次数: $_bleReceiveCount');
    debugPrint('   运行时间: ${elapsed.inSeconds}秒');

    // 如果频率过低（<5Hz），可能是连接参数未生效
    if (currentFreq < 5.0) {
      debugPrint(
          '⚠️ [BLE参数验证] 数据接收频率较低 (${currentFreq.toStringAsFixed(2)}Hz)，可能原因:');
      debugPrint('   1. 连接间隔（Connection Interval）可能过大');
      debugPrint('   2. 连接优先级设置可能未生效');
      debugPrint('   3. 设备或系统可能限制了BLE通知频率');
      debugPrint('   4. 飞控端BLE配置可能限制了发送频率');
    } else if (currentFreq >= 20.0) {
      debugPrint(
          '✅ [BLE参数验证] 数据接收频率正常 (${currentFreq.toStringAsFixed(2)}Hz)，连接参数可能已生效');
    } else {
      debugPrint(
          'ℹ️ [BLE参数验证] 数据接收频率中等 (${currentFreq.toStringAsFixed(2)}Hz)，连接参数可能部分生效');
    }
  }

  /// 尝试重连
  Future<void> _attemptReconnect() async {
    if (!_autoReconnect) return;
    if (_fcRebootReconnectFuture != null) return;
    if (_usbReconnectInProgress) return;
    if (_status == ConnectionStatus.connecting) return;
    if (_currentType == ConnectionType.usb &&
        _usbLastConnectAt != null &&
        DateTime.now().difference(_usbLastConnectAt!) <
            const Duration(seconds: 20)) {
      return;
    }

    _usbReconnectInProgress = true;
    try {
      _setStatus(ConnectionStatus.connecting);
      debugPrint('开始自动重连...');

      // 根据连接类型重连
      switch (_currentType) {
        case ConnectionType.tcp:
          final settings = _storageService.loadTcpSettings();
          await connectTcp(settings['host'], settings['port']);
          break;
        case ConnectionType.dtuCloud:
        case ConnectionType.dtuLocator:
          final dtu = _storageService.loadDtuCloudSettings();
          final imei = (dtu['imei'] as String?) ?? '';
          if (imei.length == 15) {
            final mode = DtuCloudConnectModeStorage.fromStorage(
              dtu['mode'] as String?,
            );
            await disconnect(silently: true);
            await Future.delayed(const Duration(milliseconds: 300));
            if (mode == DtuCloudConnectMode.locatorOnly) {
              final imeis = _storageService.loadDtuLocatorImeis();
              final targets = imeis.isNotEmpty ? imeis : [imei];
              for (final id in targets) {
                await connectDtuCloud(id, mode: mode);
              }
            } else {
              await connectDtuCloud(
                imei,
                mode: mode,
                replaceExistingAgc: true,
              );
            }
          }
          break;
        case ConnectionType.udp:
          final settings = _storageService.loadUdpSettings();
          if (settings['isServerMode']) {
            await connectUdpServer(settings['port']);
          } else {
            await connectUdpClient(settings['host'], settings['port']);
          }
          break;
        case ConnectionType.usb:
          // NOTE: disconnect() clears _usbDeviceName/_usbBaudrate.
          // Use persisted settings so auto-reconnect can still work.
          final deviceName = _usbDeviceName;
          final baud = _usbBaudrate;
          if (deviceName != null && baud != null) {
            await connectUsb(deviceName, baud);
            break;
          }
          final saved = _storageService.loadUsbSettings();
          final savedName = (saved['deviceName'] as String?) ?? '';
          final savedBaud = (saved['baudrate'] as int?) ?? 57600;
          if (savedName.isNotEmpty) {
            await connectUsb(savedName, savedBaud);
          }
          break;
        case ConnectionType.bluetooth:
          await _reconnectBluetoothFromSnapshot(
              _snapshotBluetoothReconnectTarget());
          break;
        default:
          break;
      }
    } finally {
      _usbReconnectInProgress = false;
    }
  }

  /// 飞控 save+reboot 后主动重连（参数导入、快速设置等）。
  ///
  /// Windows USB 在飞控重启后可能保留一个仍显示 open 的失效句柄，因此不能用
  /// [isConnected] 判断是否需要重连。该场景会主动关闭旧串口，再等待 COM 口重新枚举。
  /// 返回同一个 Future 以避免多个页面或掉线监控并发执行 disconnect/connect。
  Future<bool> scheduleReconnectAfterFcReboot() {
    final existing = _fcRebootReconnectFuture;
    if (existing != null) {
      debugPrint('🔁 [飞控重启] 已有重连任务，复用当前任务');
      return existing;
    }

    final forceWindowsUsbReconnect =
        Platform.isWindows && _currentType == ConnectionType.usb;
    if (forceWindowsUsbReconnect) {
      _usbAutoReconnectTimer?.cancel();
      _usbAutoReconnectTimer = null;
    }

    late final Future<bool> task;
    task = _runFcRebootReconnect(
      forceWindowsUsbReconnect: forceWindowsUsbReconnect,
    );
    _fcRebootReconnectFuture = task;
    unawaited(task.whenComplete(() {
      if (identical(_fcRebootReconnectFuture, task)) {
        _fcRebootReconnectFuture = null;
      }
    }));
    return task;
  }

  Future<bool> _runFcRebootReconnect({
    required bool forceWindowsUsbReconnect,
  }) async {
    try {
      // 给重启命令留出发送时间，也等待 Windows 开始卸载旧 COM 设备。
      await Future<void>.delayed(const Duration(seconds: 2));

      if (!forceWindowsUsbReconnect && isConnected) {
        return true;
      }

      debugPrint(
        forceWindowsUsbReconnect
            ? '🔁 [飞控重启] Windows USB 主动关闭旧串口并等待重新枚举...'
            : '🔁 [飞控重启] 检测到连接已断开，开始主动重连...',
      );
      return await reconnectFromSavedSettings(
        initialDelay: Duration.zero,
        maxAttempts: 45,
        retryDelay: const Duration(seconds: 1),
      );
    } catch (error, stackTrace) {
      debugPrint('❌ [飞控重启] 主动重连异常: $error\n$stackTrace');
      return false;
    }
  }

  Future<void> _persistLastBluetoothLink({
    required String deviceId,
    required bool isClassic,
    String? displayName,
  }) async {
    final id = deviceId.trim();
    if (id.isEmpty) return;
    unawaited(
        _storageService.saveConnectionType(ConnectionType.bluetooth.index));
    unawaited(_storageService.saveLastBluetoothLink(
      deviceId: id,
      isClassic: isClassic,
      displayName: displayName,
    ));
  }

  ({String? deviceId, bool isClassic, String? displayName})
      _snapshotBluetoothReconnectTarget() {
    if (_classicBtDeviceAddress != null &&
        _classicBtDeviceAddress!.trim().isNotEmpty) {
      return (
        deviceId: _classicBtDeviceAddress,
        isClassic: true,
        displayName: _classicBtDisplayName,
      );
    }
    if (_windowsBtDeviceId != null && _windowsBtDeviceId!.trim().isNotEmpty) {
      return (
        deviceId: _windowsBtDeviceId,
        isClassic: false,
        displayName: null,
      );
    }
    final ble = _bluetoothDevice;
    if (ble != null) {
      return (
        deviceId: ble.remoteId.toString(),
        isClassic: false,
        displayName: ble.platformName,
      );
    }
    final saved = _storageService.loadLastBluetoothLink();
    if (saved.deviceId.trim().isNotEmpty) {
      return (
        deviceId: saved.deviceId,
        isClassic: saved.isClassic,
        displayName: saved.displayName,
      );
    }
    final prev = _storageService.loadPreviouslyConnectedDevices();
    if (prev.isNotEmpty) {
      return (
        deviceId: prev.first['id'],
        isClassic: false,
        displayName: prev.first['name'],
      );
    }
    return (deviceId: null, isClassic: false, displayName: null);
  }

  Future<bool> _reconnectBluetoothFromSnapshot(
    ({String? deviceId, bool isClassic, String? displayName}) snapshot,
  ) async {
    final id = snapshot.deviceId?.trim();
    if (id == null || id.isEmpty) {
      debugPrint('🔁 [蓝牙重连] 无可用设备 ID/MAC');
      return false;
    }
    debugPrint('🔁 [蓝牙重连] 尝试连接 ${snapshot.isClassic ? "SPP" : "BLE"}: $id');
    if (snapshot.isClassic) {
      return connectClassicBluetooth(id, displayName: snapshot.displayName);
    }
    if (Platform.isWindows) {
      return connectWindowsBluetooth(id);
    }
    try {
      // 复用已缓存的设备对象：FBP 的服务缓存按实例记，fromId() 每次都新建
      // 实例会让 discoverServices 重跑一遍。
      final cached = _bluetoothDevice;
      final device = (cached != null &&
              cached.remoteId.toString().toUpperCase() == id.toUpperCase())
          ? cached
          : BluetoothDevice.fromId(id);
      if (await connectBluetooth(device, fastReconnect: true)) return true;
      // 快连失败（设备没在广播 / 控制器守候超时）再退回冷连接一次
      return connectBluetooth(device);
    } catch (e) {
      debugPrint('🔁 [蓝牙重连] BLE fromId 失败: $e');
      return false;
    }
  }

  void _scheduleBluetoothAutoReconnect({String reason = 'unknown'}) {
    if (!_autoReconnect) return;
    if (_isAm32ExclusiveMode) return;
    if (_fcRebootReconnectFuture != null) return;
    if (_bluetoothAutoReconnectInProgress) return;
    if (_status == ConnectionStatus.connecting) return;

    _bluetoothAutoReconnectTimer?.cancel();
    bleStatus.update(BleSessionPhase.reconnectWait);
    _bluetoothAutoReconnectTimer = Timer(const Duration(seconds: 3), () async {
      if (!_autoReconnect) return;
      if (_status == ConnectionStatus.connected ||
          _status == ConnectionStatus.connecting) {
        return;
      }
      if (_bluetoothAutoReconnectInProgress) return;

      _bluetoothAutoReconnectInProgress = true;
      try {
        debugPrint('🔁 [蓝牙] 检测到掉线($reason)，开始自动重连...');
        await reconnectFromSavedSettings(
          initialDelay: Duration.zero,
          maxAttempts: 25,
          retryDelay: const Duration(seconds: 1),
        );
      } finally {
        _bluetoothAutoReconnectInProgress = false;
      }
    });
  }

  /// 从后台回到前台：链路还在则保持；已掉且不是用户主动断开则按上次设置静默重连。
  Future<void> reconnectIfNeededAfterResume() async {
    if (isConnected || _status == ConnectionStatus.connecting) return;
    if (_usbAutoReconnectInProgress) return;
    if (_userManuallyDisconnectedUsb &&
        (_currentType == ConnectionType.usb ||
            _currentType == ConnectionType.none)) {
      return;
    }
    final typeIndex = _storageService.loadConnectionType();
    if (typeIndex < 0 && _currentType == ConnectionType.none) return;
    debugPrint('🔁 [生命周期] 从后台恢复且未连接，尝试按已保存设置重连');
    try {
      await reconnectFromSavedSettings(
        initialDelay: Duration.zero,
        maxAttempts: 8,
        retryDelay: const Duration(seconds: 1),
      );
    } catch (e) {
      debugPrint('⚠️ [生命周期] 恢复重连失败: $e');
    }
  }

  /// Force a reconnect attempt using persisted settings.
  ///
  /// This is used after a "save + reboot" flow (INAV behavior), so we reconnect
  /// quickly instead of waiting for the 30s connection monitor timeout.
  /// 手机端 USB：飞控重启后设备会重新枚举，路径可能变化，因此先试保存的 deviceName，失败则枚举当前设备列表逐一试连。
  Future<bool> reconnectFromSavedSettings({
    Duration initialDelay = const Duration(seconds: 2),
    int maxAttempts = 25,
    Duration retryDelay = const Duration(seconds: 1),
  }) async {
    await Future.delayed(initialDelay);

    ConnectionType? type;
    if (_currentType != ConnectionType.none) {
      type = _currentType;
    } else {
      final typeIndex = _storageService.loadConnectionType();
      if (typeIndex >= 0 && typeIndex < ConnectionType.values.length) {
        type = ConnectionType.values[typeIndex];
      }
    }
    final btSnapshot = type == ConnectionType.bluetooth
        ? _snapshotBluetoothReconnectTarget()
        : (deviceId: null, isClassic: false, displayName: null);

    // Ensure we're disconnected (close port/socket) before retrying.
    try {
      await disconnect(silently: true);
    } catch (_) {}

    // 手机端 USB：飞控重启后设备需重新枚举，首次尝试前多等一会
    if (type == ConnectionType.usb) {
      if (Platform.isAndroid) {
        await Future.delayed(const Duration(seconds: 2));
      } else if (Platform.isMacOS || Platform.isLinux) {
        await Future.delayed(const Duration(milliseconds: 1800));
      }
    } else if (type == ConnectionType.bluetooth) {
      // 旧值 2s：等飞控重启后重新广播。快连路径依赖控制器守候，
      // 只需给协议栈一个极短的调度间隙。
      await Future.delayed(const Duration(milliseconds: 300));
    }

    var retryDelayCurrent = retryDelay;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (type == ConnectionType.bluetooth && !isClassicBluetooth) {
        bleStatus.setReconnectAttempt(attempt + 1);
        bleStatus.update(BleSessionPhase.reconnectWait);
      }
      try {
        if (type == ConnectionType.usb) {
          final saved = _storageService.loadUsbSettings();
          var savedName = (saved['deviceName'] as String?) ?? '';
          if (savedName.isNotEmpty && Platform.isMacOS) {
            savedName = resolveMacOsCallOutPort(savedName);
          }
          final savedBaud = (saved['baudrate'] as int?) ?? 115200;
          if (savedName.isEmpty) continue;
          // 先按保存的设备名连接（兼容 Windows/Linux 及未重新枚举的 Android）
          var ok = await connectUsb(savedName, savedBaud);
          if (ok) return true;
          // 手机端 USB：飞控重启后设备路径常会变，用当前设备列表回退重连
          if (Platform.isAndroid) {
            final devices = await getUsbDevices();
            final withPermission = devices
                .where((e) => (e['hasPermission'] as bool?) == true)
                .toList();
            for (final d in withPermission) {
              final name = (d['name'] as String?) ?? '';
              if (name.isEmpty) continue;
              try {
                await disconnect(silently: true);
              } catch (_) {}
              ok = await connectUsb(name, savedBaud);
              if (ok) {
                debugPrint('🔁 [USB重连] Android 通过设备列表匹配成功: $name');
                return true;
              }
            }
          }
          if (supportsDesktopSerialUsb) {
            await UsbBoardDetector.instance.ensureLoaded();
            final devices = await getUsbDevices();
            final found =
                await UsbBoardDetector.instance.findFirstPixhawkDevice(
              devices,
              allowSikRadio: false,
            );
            if (found != null) {
              try {
                await disconnect(silently: true);
              } catch (_) {}
              final fallbackName =
                  UsbBoardDetector.instance.connectDeviceName(found.device);
              final fallbackBaud = found.match.baudRate;
              ok = await connectUsb(fallbackName, fallbackBaud);
              if (ok) {
                debugPrint('🔁 [USB重连] 桌面端通过板卡识别匹配成功: $fallbackName');
                return true;
              }
            }
            debugPrint('🔁 [USB重连] 桌面端保存端口 $savedName 连接失败，未找到可信板卡回退端口');
          }
        } else if (type == ConnectionType.tcp) {
          final s = _storageService.loadTcpSettings();
          final ok = await connectTcp(s['host'], s['port']);
          if (ok) return true;
        } else if (type == ConnectionType.dtuCloud ||
            type == ConnectionType.dtuLocator) {
          final s = _storageService.loadDtuCloudSettings();
          final imei = (s['imei'] as String?) ?? '';
          if (imei.length == 15) {
            final mode = DtuCloudConnectModeStorage.fromStorage(
              s['mode'] as String?,
            );
            if (mode == DtuCloudConnectMode.locatorOnly) {
              final imeis = _storageService.loadDtuLocatorImeis();
              final targets = imeis.isNotEmpty ? imeis : [imei];
              var anyOk = false;
              for (final id in targets) {
                final ok = await connectDtuCloud(id, mode: mode);
                anyOk = anyOk || ok;
              }
              if (anyOk) return true;
            } else {
              final ok = await connectDtuCloud(
                imei,
                mode: mode,
                replaceExistingAgc: true,
              );
              if (ok) return true;
            }
            if (_lastDtuCloudConnectErrorCode == dtuCloudErrorImeiInUse) {
              return false;
            }
            if (_lastDtuCloudConnectErrorCode == dtuCloudErrorKicked) {
              return false;
            }
          }
        } else if (type == ConnectionType.udp) {
          final s = _storageService.loadUdpSettings();
          final isServer = (s['isServerMode'] as bool?) ?? true;
          final ok = isServer
              ? await connectUdpServer(s['port'])
              : await connectUdpClient(s['host'], s['port']);
          if (ok) return true;
        } else if (type == ConnectionType.bluetooth) {
          final ok = await _reconnectBluetoothFromSnapshot(btSnapshot);
          if (ok) return true;
        } else {
          continue;
        }
      } catch (_) {
        // ignore and retry
      }
      // 指数退避：固定间隔 × 25~45 次会在半分钟内反复 open/close 原生串口，
      // 每次都要走一遍"关句柄 + join 读线程"，是弱机上句柄与线程抖动的主要放大器。
      // 从调用方给的间隔起步，按 1.6 倍增长，上限 4s（retryDelay 为 0 的调用方不受影响）。
      await Future.delayed(retryDelayCurrent);
      if (retryDelayCurrent.inMilliseconds >= 500 &&
          retryDelayCurrent < const Duration(seconds: 4)) {
        final next = (retryDelayCurrent.inMilliseconds * 1.6).round();
        retryDelayCurrent =
            Duration(milliseconds: next.clamp(500, 4000));
      }
    }
    return false;
  }

  /// 若当前已有连接/正在连接，先断开原连接再建立新连接，保证同一时间只有一种连接方式。
  ///
  /// 注意：`ConnectionType.bluetooth` 同时包含 BLE 与 SPP(经典蓝牙)，因此需要用 `bluetoothIsClassic`
  /// 区分两者的切换，否则会出现“BLE 已连但还能再连 SPP/反之”的残留状态与发送路径错误。
  Future<void> _disconnectIfNeededBeforeConnect(
    ConnectionType newType, {
    bool? bluetoothIsClassic,
    String? bluetoothClassicAddress,
    String? bluetoothBleId,
    String? usbDeviceName,
  }) async {
    final hasActiveConnection = (_status == ConnectionStatus.connected ||
            _status == ConnectionStatus.connecting) &&
        _currentType != ConnectionType.none;
    if (!hasActiveConnection) return;

    bool shouldDisconnect = false;

    // 不同大类连接：必须先断开
    if (_currentType != newType) {
      shouldDisconnect = true;
    } else if (newType == ConnectionType.usb &&
        _currentType == ConnectionType.usb) {
      // 同 USB 换 COM：必须完整断开，不能只 cleanup 句柄
      if (usbDeviceName != null && (_usbDeviceName ?? '').isNotEmpty) {
        final nextKey = _usbPortKey(usbDeviceName);
        final curKey = _usbPortKey(_usbDeviceName);
        if (nextKey.isNotEmpty && curKey.isNotEmpty && nextKey != curKey) {
          shouldDisconnect = true;
        }
      }
    } else if (newType == ConnectionType.udp || newType == ConnectionType.tcp) {
      // UDP/TCP 同类型重连也必须先释放旧 socket；否则易端口占用/旧 teardown 关掉新链路导致卡死
      shouldDisconnect = true;
    } else if (newType == ConnectionType.dtuCloud ||
        newType == ConnectionType.dtuLocator) {
      // 4G 重连须先关旧 :5003 会话，否则云服报 IMEI_IN_USE
      shouldDisconnect = true;
    } else if (newType == ConnectionType.bluetooth &&
        bluetoothIsClassic != null) {
      // 同为蓝牙：BLE <-> SPP 也必须先断开
      final currentIsClassic = _classicBtDeviceAddress != null;
      if (currentIsClassic != bluetoothIsClassic) {
        shouldDisconnect = true;
      } else if (bluetoothIsClassic &&
          currentIsClassic &&
          _currentType == ConnectionType.bluetooth) {
        if (bluetoothClassicAddress != null &&
            _classicBtDeviceAddress != null &&
            macAddressesMatch(
                bluetoothClassicAddress, _classicBtDeviceAddress)) {
          shouldDisconnect = false;
        } else {
          // SPP 换设备重连：须先释放旧 RFCOMM
          shouldDisconnect = true;
        }
      } else if (!bluetoothIsClassic &&
          !currentIsClassic &&
          _currentType == ConnectionType.bluetooth) {
        // BLE 换设备：旧 GATT 链路不会自己断。不主动释放会同时挂着两条
        // BLE 连接（旧飞控仍被系统占用、继续广播也不可见），且旧设备的
        // connectionState 监听已被取代，状态彻底失控。
        final currentBleId =
            _bluetoothDevice?.remoteId.toString() ?? _windowsBtDeviceId;
        if (bluetoothBleId != null &&
            currentBleId != null &&
            currentBleId.trim().isNotEmpty &&
            !connectionDeviceIdsMatch(currentBleId, bluetoothBleId)) {
          shouldDisconnect = true;
        }
      }
    }

    if (!shouldDisconnect) return;

    // USB 换 COM：先停监控/自动重连；串口释放由 connectUsb 统一执行一次。
    if (newType == ConnectionType.usb &&
        _currentType == ConnectionType.usb &&
        usbDeviceName != null) {
      debugPrint(
          '🔌 [连接] USB 切换端口: ${_usbDeviceName ?? "?"} -> $usbDeviceName');
      _usbAutoReconnectTimer?.cancel();
      _usbAutoReconnectTimer = null;
      _usbAutoReconnectInProgress = false;
      _stopConnectionMonitor();
      _stopGcsMavlinkLinkWake();
      _setStatusSilently(ConnectionStatus.disconnected);
      return;
    }

    debugPrint('🔌 [连接] 已有$_currentType连接/正在连接，先断开原连接再建立$newType连接');
    final fastHandoff = isConnectionUiNotifySuppressed;
    await disconnect(silently: true, fastHandoff: fastHandoff);
    if (!fastHandoff) {
      await Future.delayed(const Duration(milliseconds: 150));
    } else {
      await Future<void>.delayed(Duration.zero);
    }
  }

  // 蓝牙连接（BLE）
  /// 参考：工程1 BluetoothLeDataPoller.java
  /// 优化：支持多个特征值并行检测，添加10秒超时
  Future<bool> connectBluetooth(
    BluetoothDevice device, {
    bool fastReconnect = false,
    bool gattCacheRetried = false,
  }) async {
    // 建链前先停扫描：Android 控制器要在「扫描窗口」和「连接发起窗口」之间
    // 分时，扫描期间建链会从 200~600ms 拉长到 1~3s，且更容易出 GATT_ERROR(133)。
    // 幂等操作，未在扫描时调用无副作用；超时/异常一律吞掉，不能挡住连接。
    bleStatus.update(BleSessionPhase.connecting);
    bleStatus.setReconnectAttempt(0);
    BleTimeline.start('ble_${device.remoteId}');
    try {
      await FlutterBluePlus.stopScan().timeout(const Duration(seconds: 2));
    } catch (_) {}
    BleTimeline.mark('scan_stopped');

    await _disconnectIfNeededBeforeConnect(ConnectionType.bluetooth,
        bluetoothIsClassic: false,
        bluetoothBleId: device.remoteId.toString());
    // Windows 平台使用 Windows 蓝牙服务
    if (Platform.isWindows) {
      return connectWindowsBluetooth(device.remoteId.toString());
    }

    try {
      _setStatus(ConnectionStatus.connecting);
      _currentType = ConnectionType.bluetooth;
      _bluetoothDevice = device;
      _connectedOnce = false; // 重置连接状态
      unawaited(_persistLastBluetoothLink(
        deviceId: device.remoteId.toString(),
        isClassic: false,
        displayName: device.platformName,
      ));

      _initProtocolDetector();

      // 没有超时时，若 GATT 回调不触发（重启后用 BluetoothDevice.fromId()
      // 构造的裸设备尤其常见），这两个 await 会永久挂起：状态永远停在
      // connecting，卡片转圈不消，拉参与设备详情页也永远不会启动。
      if (fastReconnect && Platform.isAndroid) {
        // 快连：autoConnect=true 让控制器/协议栈在链路层守候，省掉「扫描 + 冷建链」。
        // FBP 断言 autoConnect 与 mtu 互斥，所以这里必须 mtu:null，
        // 连通后再单独补一次 MTU 协商。
        await device
            .connect(
              mtu: null,
              autoConnect: true,
              timeout: const Duration(seconds: 8),
            )
            .timeout(const Duration(seconds: 9));
        // autoConnect=true 时 connect() 不等待连通，需要自己等状态翻转。
        await device.connectionState
            .firstWhere((s) => s == BluetoothConnectionState.connected)
            .timeout(const Duration(seconds: 8));
        // 补 MTU：失败不影响主流程，后续 setNotifyValue 仍可用默认 MTU。
        unawaited(device
            .requestMtu(512)
            .timeout(const Duration(seconds: 5))
            .catchError((Object _) => -1));
      } else {
        await device.connect().timeout(const Duration(seconds: 15));
      }
      BleTimeline.mark('gatt_connected');
      bleStatus.update(BleSessionPhase.discovering);

      // 真实掉线检测。GATT 断开时 `lastValueStream` 通常既不发 error 也不发
      // done，只靠「无数据」判断会把静默的 MSP 链路误判成掉线；直接听
      // connectionState 才能在飞控关机/飞出范围时第一时间把状态改回来。
      await _bluetoothConnStateSub?.cancel();
      _bluetoothConnStateSub = device.connectionState.listen(
        (state) {
          if (state != BluetoothConnectionState.disconnected) return;
          // 期间可能已切到别的设备/链路：忽略旧设备的迟到事件。
          if (_bluetoothDevice?.remoteId.toString() !=
              device.remoteId.toString()) {
            return;
          }
          // 只在「已连上之后」处理：连接过程中的掉线交给 connect()/
          // discoverServices() 的超时与 catch 分支，避免和正在建立的会话打架。
          if (_status != ConnectionStatus.connected) return;
          debugPrint('🔌 [BLE] connectionState=disconnected，链路已掉线');
          _cancelBluetoothMspIdentify();
          _stopConnectionMonitor();
          _stopBleFrequencyReport();
          if (_isSilentMode) {
            _setStatusSilently(ConnectionStatus.disconnected);
          } else {
            _setStatus(ConnectionStatus.disconnected);
          }
          if (_autoReconnect && _connectedOnce) {
            _scheduleBluetoothAutoReconnect(reason: 'ble_connection_state');
          }
        },
        onError: (Object e) {
          debugPrint('⚠️ [BLE] connectionState 监听异常: $e');
        },
      );

      List<BluetoothService> services =
          await device.discoverServices().timeout(const Duration(seconds: 15));
      BleTimeline.mark('services', extra: {'n': services.length});
      if (services.isEmpty && !gattCacheRetried) {
        // Android 的 GATT 服务缓存是进程级的：链路异常断开后重新连，
        // 有时会拿到一张空表（或旧表），表现为「连上了但读不到参数」。
        // 官方解法是反射调 BluetoothGatt.refresh()，但需要 fork 插件；
        // 这里用等效手段：断开 + 换一个全新的 BluetoothDevice 实例冷连一次。
        debugPrint('⚠️ [BLE] 服务发现为空，判定 GATT 缓存陈旧，重建链路重试');
        BleTimeline.mark('gatt_cache_retry');
        try {
          await disconnect(silently: true, fastHandoff: true);
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 250));
        final fresh = BluetoothDevice.fromId(device.remoteId.toString());
        return connectBluetooth(
          fresh,
          fastReconnect: false,
          gattCacheRetried: true,
        );
      }
      bleStatus.update(BleSessionPhase.subscribing);

      // 查找所有支持notify的特征值
      // 参考：工程1 BluetoothLeDataPoller.java 第105-108行
      List<BluetoothCharacteristic> notifyCharacteristics = [];
      BluetoothCharacteristic? writeCharacteristic;

      bool _isWritable(BluetoothCharacteristic c) =>
          c.properties.write || c.properties.writeWithoutResponse;

      for (BluetoothService service in services) {
        for (BluetoothCharacteristic characteristic
            in service.characteristics) {
          if (characteristic.properties.notify) {
            notifyCharacteristics.add(characteristic);
          }
          // 许多 BLE 透传（含 CoreWing 等）TX 特征仅支持 writeWithoutResponse，只判断 write 会漏选，
          // 导致回退到仅 notify 的 RX 特征，下行 MAVLink 全部失败。
          if (_isWritable(characteristic) && writeCharacteristic == null) {
            writeCharacteristic = characteristic;
          }
        }
      }

      if (notifyCharacteristics.isEmpty) {
        throw Exception('未找到支持notify的特征值');
      }

      // 保存特征值列表和协议检测器
      _notifyCharacteristics = notifyCharacteristics;
      _bluetoothProtocolDetectors = {};
      _bluetoothServiceSelected = false;

      // 如果之前的数据流已关闭，重新创建
      if (_dataStreamController == null || _dataStreamController!.isClosed) {
        _dataStreamController = StreamController<List<int>>.broadcast();
      }
      await _applyLinkProtocolOverrideFromStorage();

      // 取消之前的订阅
      await _bluetoothSubscription?.cancel();
      _bluetoothSubscription = null;
      // 清掉上次连接残留的小包聚合缓冲，避免串到本次连接
      _bleInboundFlushTimer?.cancel();
      _bleInboundFlushTimer = null;
      _bleInboundBuffer = BytesBuilder(copy: false);
      if (_bluetoothSubscriptions != null) {
        for (var sub in _bluetoothSubscriptions!) {
          await sub.cancel();
        }
        _bluetoothSubscriptions = null;
      }

      // 为每个特征值启用通知、创建协议检测器并立即订阅数据流
      // 关键：在启用通知后立即订阅，避免丢失数据
      // 参考：工程1 BluetoothLeDataPoller.java 第123-136行
      _bluetoothSubscriptions = [];
      var notifyEnabledCount = 0;
      for (BluetoothCharacteristic characteristic in notifyCharacteristics) {
        // 启用通知。CCCD 写入没有回包时旧代码会永久卡在这里，状态停在
        // connecting、卡片一直转圈；加超时并逐个跳过，全部失败才算连接失败。
        try {
          await characteristic
              .setNotifyValue(true)
              .timeout(const Duration(seconds: 5));
        } catch (e) {
          debugPrint('⚠️ [蓝牙] 启用通知失败/超时(${characteristic.uuid}): $e');
          continue;
        }
        notifyEnabledCount++;
        debugPrint('📡 [蓝牙] Enabled特征值通知: ${characteristic.uuid}');

        // 为每个特征值创建独立的协议检测器
        final detector = ProtocolDetector(
          onProtocolDetected: (protocol) {
            if (!_bluetoothServiceSelected) {
              _bluetoothServiceSelected = true;
              _bluetoothCharacteristic = characteristic;
              if (_detectedProtocol == ProtocolType.unknown) {
                _commitDetectedProtocol(protocol);
              }

              debugPrint(
                  '✅ [协议检测] 检测到协议: $protocol (特征值: ${characteristic.uuid})');

              // 不禁用其他特征值的通知，因为：
              // 1. 设备可能从多个特征值发送数据
              // 2. 禁用通知可能导致设备停止发送数据
              // 3. 订阅的流仍然可以接收数据，即使通知被禁用
              // 只标记已检测到的特征值，保留所有特征值的通知
              // debugPrint('协议检测成功，保留所有特征值的通知以继续接收数据'); // 已关闭：频繁日志

              _bluetoothProtocolDetectors?.clear();
              _bluetoothTimeoutTimer?.cancel();
              // debugPrint('协议检测成功: $protocol (特征值: ${characteristic.uuid})'); // 已关闭：频繁日志
              // debugPrint('已禁用其他特征值的通知，但保留数据订阅'); // 已关闭：频繁日志
              if (!_wantsMavlinkGcsTraffic()) {
                _stopGcsMavlinkLinkWake();
              }
            }
          },
        );

        _bluetoothProtocolDetectors![characteristic.uuid.toString()] = detector;

        // 立即订阅该特征值的数据流（在启用通知后立即订阅，避免丢失数据）
        // 关键修复：必须用 onValueReceived（只含 notify 入站数据），不能用
        // lastValueStream —— 后者是 onCharacteristicReceived +
        // onCharacteristicWritten 的合并流，我们自己每发一包 MAVLink 命令
        // 都会被当成"收到数据"再喂一次解析器（TX 回声），写越频繁浪费越大。
        debugPrint('📡 [蓝牙] 订阅特征值数据流: ${characteristic.uuid}');
        final subscription = characteristic.onValueReceived.listen(
          (data) {
            if (data.isNotEmpty) {
              _updateDataReceivedTime();
              _maybeDebugLogInbound(List<int>.from(data), 'BLE');
              PerformanceMonitor().recordScenarioEvent(
                PerformanceMonitor.scenarioParamLoadBle,
                'ble_packets',
              );
              PerformanceMonitor().recordScenarioEvent(
                PerformanceMonitor.scenarioParamLoadBle,
                'ble_bytes',
                data.length,
              );

              // BLE数据接收频率统计
              _updateBleReceiveStatistics();

              // 修复：如果收到数据但状态不是已连接，更新为已连接
              // 这解决了蓝牙连接显示未连接但实际有数据回传的问题
              if (_status != ConnectionStatus.connected) {
                debugPrint('📡 [蓝牙] 收到数据但状态未连接，更新为已连接');
                _setStatus(ConnectionStatus.connected);
                _startConnectionMonitor();
              }

              if (_shouldLogBlePacket()) {
                final previewBytes =
                    data.length > 50 ? data.sublist(0, 50) : data;
                final dataPreview = previewBytes
                    .map((b) =>
                        b.toRadixString(16).padLeft(2, '0').toUpperCase())
                    .join(' ');
                debugPrint(
                    '📡 [蓝牙接收] 收到${data.length}字节数据 (特征值: ${characteristic.uuid}), 数据(前50字节): $dataPreview');
              }

              // 协议检测（如果还未确定协议）- 逐字节处理（与原工程一致）
              if (!_bluetoothServiceSelected &&
                  _bluetoothProtocolDetectors != null &&
                  _bluetoothProtocolDetectors!.isNotEmpty) {
                // 为当前特征值使用对应的协议检测器
                final detector = _bluetoothProtocolDetectors![
                    characteristic.uuid.toString()];
                if (detector != null) {
                  for (int byte in data) {
                    detector.feedData(byte & 0xFF);
                  }
                }
              } else if (_protocolDetector != null &&
                  _detectedProtocol == ProtocolType.unknown) {
                // 如果已确定特征值，使用主协议检测器
                for (int byte in data) {
                  _protocolDetector!.feedData(byte & 0xFF);
                }
              }

              // 关键：原工程是批量传递给globalParser.parseData(bytes)，而不是逐字节
              // 参考：BluetoothLeDataPoller.java 第102-109行
              // 走 BLE 小包聚合（大包直通），减少过多分片喂入解析器。
              _enqueueBleInboundData(data);
            }
          },
          onError: (error) {
            debugPrint('蓝牙数据接收错误 (特征值: ${characteristic.uuid}): $error');
            if (_connectedOnce) {
              _setStatus(ConnectionStatus.disconnected);
              _stopConnectionMonitor();
            } else {
              _setStatus(ConnectionStatus.error);
            }
          },
        );
        _bluetoothSubscriptions!.add(subscription);
        debugPrint(
            '📡 [蓝牙] 特征值 ${characteristic.uuid} 订阅已添加，当前订阅数: ${_bluetoothSubscriptions!.length}');
      }

      if (notifyEnabledCount == 0) {
        throw Exception('启用通知失败：所有 notify 特征值都超时');
      }

      // 设置10秒超时检测
      // 优化：QGC风格，超时后默认假设MAVLink协议（而非保持unknown）
      // 思翼高频头等透传设备连接后可能数据包较少，避免无法正常使用
      _bluetoothTimeoutTimer = Timer(const Duration(seconds: 10), () {
        if (!_bluetoothServiceSelected) {
          // 仅合并到「主通道」逻辑，不再强行默认 MAVLink：ELRS/CRSF 纯遥测会被误判为 mavlink2 导致无 CRSF UI。
          // unknown 时 TelemetryProvider 仍会 MAVLink+optional CRSF 双喂；MAVLink 在凑满 CRC 有效帧后由计分检测器定案。
          _bluetoothServiceSelected = true;
          debugPrint(
            '⚠️ [协议检测] 10秒内未从多特征值并列检测中定案，已合并主通道；'
            '协议保持为 $_detectedProtocol（若为 unknown 将继续 CRC 计分识别，而非默认 MAVLink）',
          );
        }
      });

      // 使用第一个特征值作为主要特征值（用于读取和兼容）
      _bluetoothCharacteristic = notifyCharacteristics.first;

      // 查找支持写入的特征值（使用之前找到的writeCharacteristic）
      if (writeCharacteristic != null) {
        _writeCharacteristic = writeCharacteristic;
        debugPrint('使用写入特征值: ${_writeCharacteristic!.uuid}');
      } else {
        // 回退：在已订阅 notify 的特征里找第一个可写的；仍没有则保持第一个并打错误日志
        BluetoothCharacteristic? notifyWritable;
        for (final c in notifyCharacteristics) {
          if (_isWritable(c)) {
            notifyWritable = c;
            break;
          }
        }
        if (notifyWritable != null) {
          _writeCharacteristic = notifyWritable;
          debugPrint(
              '未找到独立 TX 特征，使用可写的 notify 特征: ${_writeCharacteristic!.uuid}');
        } else {
          _writeCharacteristic = notifyCharacteristics.first;
          debugPrint(
            '❌ [蓝牙] 未找到任何可写特征（write/writeWithoutResponse），当前回退 ${_writeCharacteristic!.uuid}，'
            '下行命令将无法发送。请检查设备 GATT 是否暴露 TX 特征。',
          );
        }
      }

      // 已删除"兼容订阅"：它用 lastValueStream 重复订阅同一特征值，
      // 只为打一行日志，却和上面的循环订阅一起把 TX 回声再放大一遍。
      // 第一个 notify 特征值必然已在上面的循环里被订阅，不会丢数据。

      // BLE 已连上，说明当前不是经典蓝牙。清掉可能残留的 SPP 地址：
      // 否则 isClassicBluetooth 仍为 true，参数加载会被判成"经典蓝牙链路"
      // 从而跳过 MAVFTP 整包（实测踩过：连的是 -ble，却按 SPP 走了逐条）。
      _clearClassicBluetoothLinkState();
      _setStatus(ConnectionStatus.connected);
      _scheduleBleBondIfNeeded(device);
      BleTimeline.mark('notify_ready', extra: {'subs': _bluetoothSubscriptions?.length ?? 0});
      bleStatus.update(BleSessionPhase.ready);
      _startConnectionMonitor();
      _startGcsMavlinkLinkWake();
      _startBluetoothMspIdentify('ble_connected');
      // 如果还没有启动BLE频率报告，立即启动（防止首次数据接收延迟）
      if (_bleFrequencyReportTimer == null ||
          !_bleFrequencyReportTimer!.isActive) {
        _startBleFrequencyReport();
      }
      debugPrint(
          '蓝牙Connection successful，数据流已订阅，共订阅了${_bluetoothSubscriptions!.length}个特征值');

      // 优化BLE连接参数以提升传输速度（仅Android平台）
      if (Platform.isAndroid) {
        try {
          debugPrint('🔧 [BLE优化] 开始优化BLE连接参数...');

          // 0. MTU 不再在这里请求。
          //    flutter_blue_plus 的 connect() 默认参数 mtu=512，连接成功后会自己
          //    await requestMtu(512)，此时早已协商完毕。这里再请求一次等于白花
          //    predelay(0.35s) + 一次 GATT 往返；设备不响应时还会阻塞后续优化最多 15s。
          //    只保留监听与日志，用于诊断。
          try {
            debugPrint('📊 [BLE优化] 当前 MTU: ${device.mtuNow} 字节（由 connect() 协商）');
          } catch (_) {}
          device.mtu.listen((mtu) {
            debugPrint('📊 [BLE诊断] MTU已更新: $mtu 字节');
          });

          // 1. 连接间隔优先：它决定之后每一帧的时延，必须最先生效。
          //    目标：interval≈7.5-10ms, latency=0, timeout≈5-6秒。
          try {
            await device
                .requestConnectionPriority(
                  connectionPriorityRequest: ConnectionPriority.high,
                )
                .timeout(const Duration(seconds: 5));
            debugPrint('✅ [BLE优化] 连接优先级已设置为HIGH（最小间隔、零延迟、短超时）');
          } catch (e) {
            debugPrint('⚠️ [BLE优化] 连接优先级设置失败: $e');
          }

          // 2. 首选PHY 2M：纯锦上添花，放后台跑，不阻塞「连上即可用」。
          //    Android PHY掩码：PHY_LE_1M_MASK=0x1, PHY_LE_2M_MASK=0x2, PHY_LE_CODED_MASK=0x4
          unawaited(() async {
            try {
              await device
                  .setPreferredPhy(
                    txPhy: 0x2, // PHY_LE_2M_MASK (2M PHY)
                    rxPhy: 0x2, // PHY_LE_2M_MASK (2M PHY)
                    option: PhyCoding.noPreferred, // 编码选项（仅在使用leCoded时有效）
                  )
                  .timeout(const Duration(seconds: 5));
              debugPrint('✅ [BLE优化] 首选PHY已设置为LE_2M（2Mbps，如果设备支持）');
            } catch (e) {
              debugPrint('⚠️ [BLE优化] PHY设置失败: $e（可能设备不支持2M PHY）');
            }
          }());

          BleTimeline.mark('link_tuned');
          debugPrint('✅ [BLE优化] BLE连接参数优化完成');

          // 4. 延迟验证连接参数是否生效（通过监控数据接收频率）
          // 在连接参数设置后5秒，检查数据接收频率是否正常
          Future.delayed(const Duration(seconds: 5), () {
            if (_status == ConnectionStatus.connected &&
                _currentType == ConnectionType.bluetooth) {
              _verifyBleConnectionParams();
            }
          });
        } catch (e) {
          debugPrint('❌ [BLE优化] BLE连接参数优化过程中出现错误: $e');
          // 即使优化失败，连接仍然有效，继续执行
        }
      } else {
        debugPrint('ℹ️ [BLE优化] 非Android平台，MTU和连接参数由系统自动协商');
      }

      // 如果特征值支持read，立即读取一次（加超时：个别固件在 CCCD 之后
      // 不回 READ_RSP，旧代码会一直挂在这里，卡片转圈不消）
      if (_bluetoothCharacteristic!.properties.read) {
        try {
          final initialData = await _bluetoothCharacteristic!
              .read()
              .timeout(const Duration(seconds: 3));
          if (initialData.isNotEmpty) {
            _updateDataReceivedTime();
            _dataStreamController?.add(initialData);
          }
        } catch (e) {
          debugPrint('读取初始数据失败: $e');
        }
      }

      return true;
    } catch (e) {
      debugPrint('❌ [BLE蓝牙] 连接或服务发现失败: $e');
      _bluetoothTimeoutTimer?.cancel();
      _bluetoothTimeoutTimer = null;
      await _bluetoothConnStateSub?.cancel();
      _bluetoothConnStateSub = null;
      // 半连接必须释放：服务发现/特征值订阅失败时设备其实已经被系统连上，
      // 不主动 disconnect 会留下一条「系统说已连接、App 说没连」的幽灵链路，
      // 下次点卡片直接 already connected，只能重启蓝牙/换设备。
      try {
        await device
            .disconnect()
            .timeout(const Duration(seconds: 3), onTimeout: () {});
      } catch (_) {}
      for (final sub in _bluetoothSubscriptions ?? const <StreamSubscription>[]) {
        try {
          await sub.cancel();
        } catch (_) {}
      }
      _bluetoothSubscriptions = null;
      _bluetoothSubscription = null;
      _bluetoothDevice = null;
      _bluetoothCharacteristic = null;
      _writeCharacteristic = null;
      _notifyCharacteristics = null;
      _bluetoothProtocolDetectors?.clear();
      _bluetoothProtocolDetectors = null;
      _bluetoothServiceSelected = false;
      _setStatus(ConnectionStatus.error);
      return false;
    }
  }

  // Windows 蓝牙连接（BLE）
  Future<bool> connectWindowsBluetooth(String deviceId) async {
    await _disconnectIfNeededBeforeConnect(ConnectionType.bluetooth,
        bluetoothIsClassic: false, bluetoothBleId: deviceId);
    try {
      debugPrint('🔵 [Windows蓝牙] 开始连接设备: $deviceId');
      // 原生 GATT 可能还连着这台设备（上次连接 Dart 侧失败、或自动重连时
      // connectDevice 因 "Already connected" 直接返回 false）。原生拒绝重连时
      // 旧逻辑会把状态打成 error 并摘掉数据订阅 —— 链路其实还活着。
      // 这里先探测：同设备直接复用，异设备先断开。
      final previousDeviceId = _windowsBtDeviceId;
      _windowsBtService ??= WindowsBluetoothService();
      _windowsBtService!.initialize();
      var reuseNativeLink = false;
      try {
        reuseNativeLink = await _windowsBtService!.isConnected();
      } catch (e) {
        debugPrint('⚠️ [Windows蓝牙] 读取原生连接状态失败: $e');
      }
      if (reuseNativeLink) {
        final sameDevice = previousDeviceId != null &&
            connectionDeviceIdsMatch(previousDeviceId, deviceId);
        if (!sameDevice) {
          debugPrint(
              '🔵 [Windows蓝牙] 原生仍连着 ${previousDeviceId ?? "?"}，先断开再连 $deviceId');
          try {
            await _windowsBtService!.disconnectDevice();
          } catch (e) {
            debugPrint('⚠️ [Windows蓝牙] 断开旧原生连接失败: $e');
          }
          await Future<void>.delayed(const Duration(milliseconds: 350));
          reuseNativeLink = false;
        } else {
          debugPrint('🔵 [Windows蓝牙] 原生链路已就绪，复用并重挂订阅');
        }
      }

      _setStatus(ConnectionStatus.connecting);
      _currentType = ConnectionType.bluetooth;
      _windowsBtDeviceId = deviceId;
      _connectedOnce = false;
      unawaited(_persistLastBluetoothLink(
        deviceId: deviceId,
        isClassic: false,
      ));

      _initProtocolDetector();
      debugPrint('🔵 [Windows蓝牙] 协议检测器已初始化');

      debugPrint('🔵 [Windows蓝牙] Windows蓝牙服务已初始化');

      // 如果之前的数据流已关闭，重新创建
      if (_dataStreamController == null || _dataStreamController!.isClosed) {
        _dataStreamController = StreamController<List<int>>.broadcast();
        debugPrint('🔵 [Windows蓝牙] 数据流控制器已创建');
      }
      await _applyLinkProtocolOverrideFromStorage();

      // 取消之前的订阅
      await _windowsBtStateSubscription?.cancel();
      await _windowsBtDataSubscription?.cancel();
      debugPrint('🔵 [Windows蓝牙] 已取消之前的订阅');

      // 订阅连接状态变化
      _windowsBtStateSubscription =
          _windowsBtService!.onConnectionStateChanged.listen((state) {
        try {
          debugPrint('🔵 [Windows蓝牙] 连接状态变化: $state');
          switch (state) {
            case WindowsBleConnectionState.connected:
              debugPrint('✅ [Windows蓝牙] 已连接到设备');
              _setStatus(ConnectionStatus.connected);
              _startConnectionMonitor();
              _startGcsMavlinkLinkWake();
              _startBluetoothMspIdentify('win_ble_connected');
              _connectedOnce = true;
              // 如果还没有启动BLE频率报告，立即启动（防止首次数据接收延迟）
              if (_bleFrequencyReportTimer == null ||
                  !_bleFrequencyReportTimer!.isActive) {
                _startBleFrequencyReport();
              }
              break;
            case WindowsBleConnectionState.disconnected:
              debugPrint('🔌 [Windows蓝牙] 设备已断开连接');
              _cancelBluetoothMspIdentify();
              _stopBleFrequencyReport();
              // 如果在静默模式下，使用静默状态更新
              if (_isSilentMode) {
                _setStatusSilently(ConnectionStatus.disconnected);
              } else {
                _setStatus(ConnectionStatus.disconnected);
              }
              _stopConnectionMonitor();
              if (_autoReconnect && _connectedOnce) {
                _scheduleBluetoothAutoReconnect(reason: 'win_ble_disconnected');
              }
              break;
            case WindowsBleConnectionState.error:
              debugPrint('❌ [Windows蓝牙] 连接错误');
              _cancelBluetoothMspIdentify();
              _stopBleFrequencyReport();
              // 如果在静默模式下，使用静默状态更新
              if (_isSilentMode) {
                _setStatusSilently(ConnectionStatus.error);
              } else {
                _setStatus(ConnectionStatus.error);
              }
              _stopConnectionMonitor();
              break;
            case WindowsBleConnectionState.connecting:
              debugPrint('🔄 [Windows蓝牙] 正在连接...');
              _setStatus(ConnectionStatus.connecting);
              break;
          }
        } catch (e) {
          // 忽略状态更新时的异常（可能在dispose时发生）
          debugPrint('⚠️ [Windows蓝牙] 连接状态回调异常: $e');
        }
      });

      // 订阅数据接收
      int dataReceiveCount = 0;
      _windowsBtDataSubscription =
          _windowsBtService!.onDataReceived.listen((data) {
        dataReceiveCount++;
        _updateDataReceivedTime();

        // BLE数据接收频率统计（Windows平台）
        if (data.isNotEmpty) {
          _updateBleReceiveStatistics();
          _maybeDebugLogInbound(List<int>.from(data), 'WinBLE');
        }

        // 每100次或首次输出诊断信息
        if (dataReceiveCount == 1 || dataReceiveCount % 100 == 0) {
          debugPrint(
              '📥 [Windows蓝牙] 收到数据 #$dataReceiveCount: ${data.length} 字节');
          if (data.length > 0 && data.length <= 20) {
            final preview = data
                .take(20)
                .map((b) => b.toRadixString(16).padLeft(2, '0'))
                .join(' ');
            debugPrint('📥 [Windows蓝牙] 数据预览: $preview');
          }
        }

        // 协议检测
        if (_protocolDetector != null &&
            _detectedProtocol == ProtocolType.unknown) {
          for (int byte in data) {
            _protocolDetector!.feedData(byte);
          }
        }

        // 检查数据流控制器状态
        if (_dataStreamController == null) {
          debugPrint('⚠️ [Windows蓝牙] 数据流控制器为null，重新创建');
          _dataStreamController = StreamController<List<int>>.broadcast();
        }
        if (_dataStreamController!.isClosed) {
          debugPrint('⚠️ [Windows蓝牙] 数据流已关闭，重新创建');
          _dataStreamController = StreamController<List<int>>.broadcast();
        }

        _dataStreamController?.add(data);
      });
      debugPrint('🔵 [Windows蓝牙] 已订阅数据接收和状态变化');

      // 连接设备（45s 超时，避免 WinRT GATT 卡住 UI）
      final bool success;
      if (reuseNativeLink) {
        // 原生侧已连上：不会再收到 connected 回调，直接把状态补齐，
        // 数据订阅已在上面重建，链路立刻可用。
        debugPrint('✅ [Windows蓝牙] 复用原生链路，跳过 connectDevice');
        _setStatus(ConnectionStatus.connected);
        _startConnectionMonitor();
        _startGcsMavlinkLinkWake();
        _startBluetoothMspIdentify('win_ble_reuse');
        _connectedOnce = true;
        success = true;
      } else {
        debugPrint('🔵 [Windows蓝牙] 调用connectDevice...');
        success = await _windowsBtService!
            .connectDevice(deviceId)
            .timeout(
          const Duration(seconds: 45),
          onTimeout: () {
            debugPrint('❌ [Windows蓝牙] connectDevice 超时 (45s)');
            unawaited(_windowsBtService!.disconnectDevice());
            return false;
          },
        );
      }

      if (!success) {
        debugPrint('❌ [Windows蓝牙] connectDevice返回false');
        _setStatus(ConnectionStatus.error);
        _cancelBluetoothMspIdentify();
        await _windowsBtStateSubscription?.cancel();
        await _windowsBtDataSubscription?.cancel();
        _windowsBtStateSubscription = null;
        _windowsBtDataSubscription = null;
        return false;
      }

      debugPrint('✅ [Windows蓝牙] connectDevice返回true，等待状态回调...');
      // Connection successful（状态会通过回调更新）
      return true;
    } catch (e, stackTrace) {
      debugPrint('❌ [Windows蓝牙] 连接错误: $e');
      debugPrint('❌ [Windows蓝牙] 堆栈跟踪: $stackTrace');
      _setStatus(ConnectionStatus.error);
      _cancelBluetoothMspIdentify();
      await _windowsBtStateSubscription?.cancel();
      await _windowsBtDataSubscription?.cancel();
      _windowsBtStateSubscription = null;
      _windowsBtDataSubscription = null;
      return false;
    }
  }

  // 经典蓝牙连接（RFCOMM SPP）
  Future<bool> connectClassicBluetooth(String deviceAddress,
      {String? displayName}) async {
    final normalizedAddress =
        normalizeMacAddress(deviceAddress) ?? deviceAddress.trim();

    if (isConnected &&
        _currentType == ConnectionType.bluetooth &&
        _classicBtDeviceAddress != null &&
        macAddressesMatch(_classicBtDeviceAddress, normalizedAddress)) {
      debugPrint('✅ [SPP蓝牙] 已连接同一设备，跳过重连: $normalizedAddress');
      final friendly = _normalizeClassicFriendlyName(displayName);
      if (friendly != null) {
        _classicBtDisplayName = friendly;
      }
      _notifyConnectionUiChanged();
      return true;
    }

    await _disconnectIfNeededBeforeConnect(ConnectionType.bluetooth,
        bluetoothIsClassic: true, bluetoothClassicAddress: normalizedAddress);
    _lastClassicBtConnectError = null;
    await _releaseClassicBluetoothNative();
    try {
      _setStatus(ConnectionStatus.connecting);
      _currentType = ConnectionType.bluetooth;
      _classicBtDeviceAddress = normalizedAddress;
      _classicBtDisplayName = _normalizeClassicFriendlyName(displayName);
      unawaited(_persistLastBluetoothLink(
        deviceId: normalizedAddress,
        isClassic: true,
        displayName: displayName,
      ));

      _initProtocolDetector();

      // 如果之前的数据流已关闭，重新创建
      if (_dataStreamController == null || _dataStreamController!.isClosed) {
        _dataStreamController = StreamController<List<int>>.broadcast();
      }
      await _applyLinkProtocolOverrideFromStorage();

      // 先设置数据接收监听器（在连接之前设置，确保不会丢失数据）
      _classicBtChannel.setMethodCallHandler((call) async {
        if (call.method == 'onDataReceived') {
          final bytes = _bytesFromPlatformChannelArgs(
            call.arguments,
            tag: 'SPP',
          );
          if (bytes != null && bytes.isNotEmpty) {
            _updateDataReceivedTime();
            _maybeDebugLogInbound(bytes, 'SPP');

            // 修复：如果收到数据但状态不是已连接，更新为已连接
            // 这解决了经典蓝牙连接显示未连接但实际有数据回传的问题
            if (_status != ConnectionStatus.connected) {
              try {
                debugPrint('📡 [经典蓝牙] 收到数据但状态未连接，更新为已连接');
                _setStatus(ConnectionStatus.connected);
                _startConnectionMonitor();
              } catch (e) {
                // 忽略状态更新时的异常（可能在dispose时发生）
                debugPrint('⚠️ [经典蓝牙] 数据接收时状态更新异常: $e');
              }
            }

            // 协议检测 - 逐字节处理（与原工程一致）
            if (_protocolDetector != null &&
                _detectedProtocol == ProtocolType.unknown) {
              for (int byte in bytes) {
                _protocolDetector!.feedData(byte);
              }
            }

            // 关键：原工程是批量传递给globalParser.parseData(dataChunk)，而不是逐字节
            // 参考：BluetoothDataPoller.java 第200-202行
            // currentDataListener.onDataReceived(dataChunk) - 批量传递
            // globalParser.parseData(dataChunk) - 批量传递完整字节数组
            // 然后逐字节调用 protocolDetector.feedData(data) - 用于协议检测
            // 我们需要将完整数据批量添加到数据流，让解析器批量处理
            _dataStreamController?.add(bytes);
          }
        } else if (call.method == 'onConnectionStateChanged') {
          final connected = call.arguments as bool? ?? false;
          try {
            if (connected) {
              _setStatus(ConnectionStatus.connected);
              _startConnectionMonitor();
              _startGcsMavlinkLinkWake();
              _startBluetoothMspIdentify('spp_connected');
              _connectedOnce = true;
              debugPrint('✅ [SPP蓝牙] 连接状态变化：已连接');
            } else {
              // 断开连接时，确保清理资源
              _cancelBluetoothMspIdentify();
              _stopBleFrequencyReport();
              // 如果在静默模式下，使用静默状态更新
              if (_isSilentMode) {
                _setStatusSilently(ConnectionStatus.disconnected);
              } else {
                _setStatus(ConnectionStatus.disconnected);
              }
              _stopConnectionMonitor();
              if (_autoReconnect && _connectedOnce) {
                _scheduleBluetoothAutoReconnect(reason: 'spp_disconnected');
              }
              // 不在这里清空设备地址：
              // Windows 端如果原生回调线程不安全/消息丢失，可能出现“误报断开后又立即连上”的抖动；
              // 若此处清空，会导致后续仍处于SPP连接时被误判为BLE，从而参数请求等下行命令发送失败。
              // 统一在 disconnect()（用户主动断开/切换连接）中清空地址即可。
              debugPrint('⚠️ [SPP蓝牙] 连接状态变化：已断开');
            }
          } catch (e) {
            // 忽略状态更新时的异常（可能在dispose时发生）
            debugPrint('⚠️ [SPP蓝牙] 连接状态回调异常: $e');
          }
        }
      });

      // 通过platform channel连接经典蓝牙
      // Windows和Android平台：使用MethodChannel
      // Linux平台：使用rfcomm命令
      try {
        if (Platform.isLinux) {
          // Linux平台：使用rfcomm连接
          final success = await _connectLinuxBluetooth(normalizedAddress);
          if (!success) {
            _setStatus(ConnectionStatus.error);
            _clearClassicBluetoothLinkState();
            return false;
          }
        } else {
          var result = await _invokeClassicBluetoothConnect(normalizedAddress);
          if (!result) {
            for (var attempt = 1; attempt <= 2 && !result; attempt++) {
              debugPrint(
                  '🔄 [SPP蓝牙] 连接失败，${350 * attempt}ms 后第 ${attempt + 1} 次尝试…');
              await _releaseClassicBluetoothNative();
              await Future.delayed(Duration(milliseconds: 350 * attempt));
              result = await _invokeClassicBluetoothConnect(normalizedAddress);
            }
          }

          if (!result) {
            debugPrint('❌ [SPP蓝牙] 连接返回false');
            debugPrint(
                '💡 [SPP蓝牙] 提示：请查看Windows控制台（如果Apply以控制台模式运行）或Visual Studio输出窗口获取C++层详细日志');
            debugPrint(
                '💡 [SPP蓝牙] C++后台日志: %TEMP%\\agc_classic_bt.log（[ClassicBt] 开头）');
            // 确保清理连接
            try {
              await _classicBtChannel.invokeMethod('disconnect');
            } catch (e) {
              debugPrint('⚠️ [SPP蓝牙] 清理失败连接时出错: $e');
            }
            _setStatus(ConnectionStatus.error);
            _clearClassicBluetoothLinkState();
            // 延迟恢复状态，给UI时间显示错误
            Future.delayed(const Duration(seconds: 2), () {
              if (_status == ConnectionStatus.error &&
                  _currentType == ConnectionType.bluetooth) {
                _setStatus(ConnectionStatus.disconnected);
                _clearClassicBluetoothLinkState();
                debugPrint('🔄 [SPP蓝牙] 连接失败后自动恢复状态');
              }
            });
            return false;
          }
        }
      } on PlatformException catch (e) {
        // 处理平台异常（连接失败会抛出异常）
        debugPrint('❌ [SPP蓝牙] 连接平台异常: ${e.code}, ${e.message}');
        _lastClassicBtConnectError = _extractClassicBtPlatformError(e);

        // 处理配对失败的情况
        if (e.code == 'PAIRING_FAILED') {
          debugPrint('❌ [SPP蓝牙] 设备配对失败: ${e.message}');
        }

        // 确保清理连接
        try {
          await _classicBtChannel.invokeMethod('disconnect');
        } catch (e) {
          debugPrint('⚠️ [SPP蓝牙] 清理异常连接时出错: $e');
        }
        _setStatus(ConnectionStatus.error);
        _clearClassicBluetoothLinkState();
        // 延迟恢复状态
        Future.delayed(const Duration(seconds: 2), () {
          if (_status == ConnectionStatus.error &&
              _currentType == ConnectionType.bluetooth) {
            _setStatus(ConnectionStatus.disconnected);
            _clearClassicBluetoothLinkState();
            debugPrint('🔄 [SPP蓝牙] 连接异常后自动恢复状态');
          }
        });
        return false;
      } catch (e) {
        debugPrint('❌ [SPP蓝牙] 连接异常: $e');
        // 确保清理连接
        try {
          await _classicBtChannel.invokeMethod('disconnect');
        } catch (e2) {
          debugPrint('⚠️ [SPP蓝牙] 清理异常连接时出错: $e2');
        }
        _setStatus(ConnectionStatus.error);
        _clearClassicBluetoothLinkState();
        // 延迟恢复状态
        Future.delayed(const Duration(seconds: 2), () {
          if (_status == ConnectionStatus.error &&
              _currentType == ConnectionType.bluetooth) {
            _setStatus(ConnectionStatus.disconnected);
            _clearClassicBluetoothLinkState();
            debugPrint('🔄 [SPP蓝牙] 连接异常后自动恢复状态');
          }
        });
        return false;
      }

      // Connection successful，等待onConnectionStateChanged回调确认
      // 注意：Windows/Android端会在Connection successful后调用onConnectionStateChanged(true)
      // 这里不立即设置connected状态，等待回调确认
      // 添加超时检查：如果10秒内没有收到Connection successful回调，认为连接失败
      Future.delayed(const Duration(seconds: 10), () {
        if (_status == ConnectionStatus.connecting &&
            _currentType == ConnectionType.bluetooth &&
            macAddressesMatch(_classicBtDeviceAddress, normalizedAddress)) {
          debugPrint('⚠️ [SPP蓝牙] 连接超时：10秒内未收到Connection successful确认');
          // 确保清理连接
          _classicBtChannel.invokeMethod('disconnect').catchError((e) {
            debugPrint('⚠️ [SPP蓝牙] 清理超时连接时出错: $e');
          });
          _setStatus(ConnectionStatus.error);
          _clearClassicBluetoothLinkState();
          // 延迟恢复状态
          Future.delayed(const Duration(seconds: 2), () {
            if (_status == ConnectionStatus.error &&
                _currentType == ConnectionType.bluetooth) {
              _setStatus(ConnectionStatus.disconnected);
              _clearClassicBluetoothLinkState();
              debugPrint('🔄 [SPP蓝牙] 连接超时后自动恢复状态');
            }
          });
        }
      });

      return true;
    } catch (e) {
      debugPrint('❌ [SPP蓝牙] 经典蓝牙连接错误: $e');
      _setStatus(ConnectionStatus.error);
      _clearClassicBluetoothLinkState();
      return false;
    }
  }

  // TCP连接
  Future<bool> connectTcp(String host, int port) async {
    await _disconnectIfNeededBeforeConnect(ConnectionType.tcp);
    try {
      _setStatus(ConnectionStatus.connecting);
      _currentType = ConnectionType.tcp;

      _initProtocolDetector();

      // 保存连接参数
      await _storageService.saveTcpSettings(host, port);
      await _storageService.saveConnectionType(ConnectionType.tcp.index);

      _socket =
          await Socket.connect(host, port, timeout: const Duration(seconds: 5));
      _socket!.setOption(SocketOption.tcpNoDelay, true);
      // 如果之前的数据流已关闭，重新创建
      if (_dataStreamController == null || _dataStreamController!.isClosed) {
        _dataStreamController = StreamController<List<int>>.broadcast();
      }
      await _applyLinkProtocolOverrideFromStorage();

      _socket!.listen(
        (data) {
          _updateDataReceivedTime();
          _maybeDebugLogInbound(List<int>.from(data), 'TCP');

          // 协议检测
          if (_protocolDetector != null &&
              _detectedProtocol == ProtocolType.unknown) {
            for (int byte in data) {
              _protocolDetector!.feedData(byte);
            }
          }

          _dataStreamController?.add(data);
        },
        onError: (error) {
          debugPrint('TCP连接错误: $error');
          // 参考：工程1 TcpDataPoller.java 第84-92行
          // 区分首次连接失败和已连接后断开
          if (_connectedOnce) {
            _setStatus(ConnectionStatus.disconnected);
          } else {
            _setStatus(ConnectionStatus.error);
          }
          _stopConnectionMonitor();
          if (_autoReconnect && _connectedOnce) {
            Future.delayed(_reconnectDelay, () => _attemptReconnect());
          } else {
            disconnect();
          }
        },
        onDone: () {
          debugPrint('TCP连接已关闭');
          // 参考：工程1 TcpDataPoller.java 第84-92行
          if (_connectedOnce) {
            _setStatus(ConnectionStatus.disconnected);
          } else {
            _setStatus(ConnectionStatus.error);
          }
          _stopConnectionMonitor();
          if (_autoReconnect && _connectedOnce) {
            Future.delayed(_reconnectDelay, () => _attemptReconnect());
          } else {
            disconnect();
          }
        },
      );

      _setStatus(ConnectionStatus.connected);
      _startConnectionMonitor();
      _startGcsMavlinkLinkWake();
      return true;
    } catch (e) {
      debugPrint('TCP连接失败: $e');
      _setStatus(ConnectionStatus.error);
      return false;
    }
  }

  /// 4G 云连接：数传模式建 :5003 MAVLink；仅定位模式仅 REST 轮询 GPS。
  Future<bool> connectDtuCloud(
    String imei, {
    DtuCloudConnectMode mode = DtuCloudConnectMode.telemetry,
    bool replaceExistingAgc = false,
  }) async {
    _lastDtuCloudConnectErrorCode = null;
    final trimmed = imei.trim();
    if (trimmed.length != 15) {
      debugPrint('DTU cloud: invalid imei length');
      _setStatus(ConnectionStatus.error);
      return false;
    }
    final token = _storageService.getToken();
    if (token == null || token.isEmpty) {
      debugPrint('DTU cloud: missing login token');
      _setStatus(ConnectionStatus.error);
      return false;
    }

    final targetType = mode == DtuCloudConnectMode.locatorOnly
        ? ConnectionType.dtuLocator
        : ConnectionType.dtuCloud;

    if (mode == DtuCloudConnectMode.locatorOnly) {
      return _connectDtuLocatorOnly(trimmed);
    }

    if (_dtuLocatorImeis.isNotEmpty) {
      await disconnectDtuLocator();
    }
    await _disconnectIfNeededBeforeConnect(targetType);
    return _connectDtuTelemetry(trimmed, token,
        replaceExistingAgc: replaceExistingAgc);
  }

  /// 断开全部链路，供远程协助控制端连接前调用。
  Future<void> disconnectAllForRemoteAssist() async {
    await Future<void>.delayed(Duration.zero);
    beginSuppressConnectionUiNotify();
    try {
      if (_dtuLocatorImeis.isNotEmpty) {
        await disconnectDtuLocator();
        await Future<void>.delayed(Duration.zero);
      }
      await disconnectAllSecondaryTcp();
      if (isConnected || _status == ConnectionStatus.connecting) {
        await disconnect(silently: true, fastHandoff: true);
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
    } finally {
      endSuppressConnectionUiNotify(flush: false);
    }
  }

  /// 控制端退出远程协助数传（关闭 :5003 会话并清除 assist 状态）。
  Future<void> disconnectDtuCloudAssist() async {
    if (!_dtuCloudAssistActive &&
        !(_currentType == ConnectionType.dtuCloud && isConnected)) {
      return;
    }
    _dtuCloudAssistImei = null;
    _dtuCloudAssistActive = false;
    if (_currentType == ConnectionType.dtuCloud ||
        _status == ConnectionStatus.connecting) {
      await disconnect();
    }
  }

  /// 远程协助他人：凭 redeem 得到的 assist_token 连接目标 IMEI 数传。
  Future<bool> connectDtuCloudAssist(
    String imei,
    String assistToken,
  ) async {
    _lastDtuCloudConnectErrorCode = null;
    _dtuCloudAssistActive = false;
    _dtuCloudAssistImei = null;
    final trimmed = imei.trim();
    final tokenPlain = assistToken.trim();
    if (trimmed.length != 15 || tokenPlain.length < 16) {
      debugPrint('DTU cloud assist: invalid imei or token');
      _setStatus(ConnectionStatus.error);
      return false;
    }
    final jwt = _storageService.getToken();
    if (jwt == null || jwt.isEmpty) {
      debugPrint('DTU cloud assist: missing login token');
      _setStatus(ConnectionStatus.error);
      return false;
    }
    if (_dtuLocatorImeis.isNotEmpty) {
      await disconnectDtuLocator();
    }
    await _disconnectIfNeededBeforeConnect(ConnectionType.dtuCloud);
    return _connectDtuTelemetry(
      trimmed,
      jwt,
      replaceExistingAgc: true,
      assistToken: tokenPlain,
    );
  }

  /// 协助方：凭 redeem 得到的 assist_token 经 :5004 连接通用 MAVLink 远程。
  Future<bool> connectMavlinkRemoteAssist(
    String sessionId,
    String assistToken,
  ) async {
    _lastMavlinkRemoteConnectErrorCode = null;
    _mavlinkRemoteGuestActive = false;
    _mavlinkRemoteGuestSessionId = null;
    final trimmed = sessionId.trim();
    final tokenPlain = assistToken.trim();
    if (!DtuCloudApiService.isValidMavlinkRemoteSessionId(trimmed) ||
        tokenPlain.length < 16) {
      debugPrint('Mavlink remote assist: invalid session or token');
      _setStatus(ConnectionStatus.error);
      return false;
    }
    final jwt = _storageService.getToken();
    if (jwt == null || jwt.isEmpty) {
      debugPrint('Mavlink remote assist: missing login token');
      _setStatus(ConnectionStatus.error);
      return false;
    }
    if (_dtuLocatorImeis.isNotEmpty) {
      await disconnectDtuLocator();
    }
    await _disconnectIfNeededBeforeConnect(ConnectionType.mavlinkRemote);
    return _connectMavlinkRemoteGuest(trimmed, jwt, tokenPlain);
  }

  Future<void> disconnectMavlinkRemoteAssist() async {
    if (!_mavlinkRemoteGuestActive &&
        !(_currentType == ConnectionType.mavlinkRemote && isConnected)) {
      return;
    }
    _mavlinkRemoteGuestActive = false;
    _mavlinkRemoteGuestSessionId = null;
    if (_currentType == ConnectionType.mavlinkRemote ||
        _status == ConnectionStatus.connecting) {
      await disconnect();
    }
  }

  /// 被控方：仅注册 REST 协助凭证，不连接 :5004（等待协助方上线后再传数据）。
  void armMavlinkRemoteAssist(String sessionId) {
    final trimmed = sessionId.trim();
    if (!DtuCloudApiService.isValidMavlinkRemoteSessionId(trimmed)) return;
    _mavlinkRemoteAssistArmed = true;
    _mavlinkRemoteHostSessionId = trimmed;
    _startMavlinkRemoteHostStatusPolling();
  }

  void disarmMavlinkRemoteAssist() {
    _mavlinkRemoteAssistArmed = false;
    _stopMavlinkRemoteHostStatusPolling();
    mavlinkRemoteHostStatusNotifier.value = null;
    unawaited(stopMavlinkRemoteHost(clearArmed: true));
  }

  /// 机主端拉取协助状态（界面打开时可主动刷新；armed 时后台也会轮询）。
  Future<void> refreshMavlinkRemoteHostStatus() async {
    await _tickMavlinkRemoteHostRelay();
  }

  void _startMavlinkRemoteHostStatusPolling() {
    _mavlinkRemoteHostStatusPoll?.cancel();
    _mavlinkRemoteHostStatusPoll = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_tickMavlinkRemoteHostRelay()),
    );
    unawaited(_tickMavlinkRemoteHostRelay());
  }

  void _stopMavlinkRemoteHostStatusPolling() {
    _mavlinkRemoteHostStatusPoll?.cancel();
    _mavlinkRemoteHostStatusPoll = null;
  }

  Future<void> _tickMavlinkRemoteHostRelay() async {
    if (!_mavlinkRemoteAssistArmed) {
      _stopMavlinkRemoteHostStatusPolling();
      return;
    }
    final sid = _mavlinkRemoteHostSessionId?.trim() ?? '';
    if (!DtuCloudApiService.isValidMavlinkRemoteSessionId(sid)) return;
    try {
      final api = DtuCloudApiService()..init();
      final st = await api.getMavlinkRemoteAssistStatus(sid);
      mavlinkRemoteHostStatusNotifier.value = st;
      await _syncMavlinkRemoteHostRelayFromStatus(st);
    } catch (e) {
      debugPrint('Mavlink remote host status poll: $e');
    }
  }

  Future<void> _syncMavlinkRemoteHostRelayFromStatus(
    MavlinkRemoteAssistStatus status,
  ) async {
    if (!status.active) {
      _stopMavlinkRemoteHostStatusPolling();
      if (_mavlinkRemoteAssistArmed ||
          _mavlinkRemoteHostActive ||
          _mavlinkRemoteHostStreaming) {
        await stopMavlinkRemoteHost(clearArmed: true);
        mavlinkRemoteHostStatusNotifier.value = null;
      }
      return;
    }
    final guestOnline = status.remoteConnected;
    if (guestOnline) {
      if (!_mavlinkRemoteHostActive) {
        final ok = await connectMavlinkRemoteHostWhenGuestReady();
        if (ok) {
          await startMavlinkRemoteHostStreaming();
        }
      } else if (!_mavlinkRemoteHostStreaming) {
        await startMavlinkRemoteHostStreaming();
      }
    } else if (_mavlinkRemoteHostActive || _mavlinkRemoteHostStreaming) {
      await stopMavlinkRemoteHost(clearArmed: false);
    }
  }

  /// 被协助方：协助方已连接时建立 :5004 HOST 会话（不传数据，需再调 [startMavlinkRemoteHostStreaming]）。
  Future<bool> connectMavlinkRemoteHostWhenGuestReady() async {
    final trimmed = _mavlinkRemoteHostSessionId?.trim() ?? '';
    if (!DtuCloudApiService.isValidMavlinkRemoteSessionId(trimmed))
      return false;
    if (_mavlinkRemoteHostActive && _mavlinkRemoteHostSocket != null)
      return true;
    return _connectMavlinkRemoteHostSocket(trimmed);
  }

  /// 开始将本机飞控数据 tee 到 :5004 HOST 会话。
  Future<bool> startMavlinkRemoteHostStreaming() async {
    if (!_mavlinkRemoteHostActive || _mavlinkRemoteHostSocket == null) {
      return false;
    }
    if (_mavlinkRemoteHostStreaming) return true;
    _mavlinkRemoteHostTeeSub = dataStream?.listen((data) {
      try {
        _mavlinkRemoteHostSocket?.add(data);
      } catch (_) {}
    });
    _mavlinkRemoteHostStreaming = true;
    return true;
  }

  Future<void> stopMavlinkRemoteHostStreaming() async {
    _mavlinkRemoteHostStreaming = false;
    await _mavlinkRemoteHostTeeSub?.cancel();
    _mavlinkRemoteHostTeeSub = null;
  }

  /// 被协助方：本机飞控连接保持，额外打开 :5004 HOST 并立即 tee（兼容旧调用）。
  Future<bool> startMavlinkRemoteHost(String sessionId) async {
    final ok = await _connectMavlinkRemoteHostSocket(sessionId.trim());
    if (!ok) return false;
    return startMavlinkRemoteHostStreaming();
  }

  /// 通用 MAVLink 远程协助 TCP：优先 :5003（与 4G 共用，云服已复用 HOST/GUEST），:5004 作兼容回退。
  Future<Socket> _connectMavlinkRemoteRelaySocket() async {
    const timeout = Duration(seconds: 10);
    Object? lastError;
    for (final port in <int>[
      AppConfig.dtuRelayPort,
      AppConfig.mavlinkRemoteRelayPort,
    ]) {
      try {
        final socket = await Socket.connect(
          AppConfig.dtuRelayHost,
          port,
          timeout: timeout,
        );
        socket.setOption(SocketOption.tcpNoDelay, true);
        if (port != AppConfig.mavlinkRemoteRelayPort) {
          debugPrint('Mavlink remote relay: connected via :$port');
        }
        return socket;
      } catch (e) {
        lastError = e;
        debugPrint('Mavlink remote relay: :$port failed: $e');
      }
    }
    if (lastError != null) {
      throw lastError!;
    }
    throw Exception('mavlink remote relay unreachable');
  }

  Future<bool> _connectMavlinkRemoteHostSocket(String trimmed) async {
    if (!DtuCloudApiService.isValidMavlinkRemoteSessionId(trimmed))
      return false;
    if (!canActAsMavlinkRemoteHost) {
      debugPrint('Mavlink remote host: no local FC link');
      return false;
    }
    await stopMavlinkRemoteHost(clearArmed: false);
    final jwt = _storageService.getToken();
    if (jwt == null || jwt.isEmpty) return false;
    try {
      final socket = await _connectMavlinkRemoteRelaySocket();
      socket.write('AUTH $jwt\n');
      socket.write('HOST $trimmed REPLACE\n');

      _mavlinkRemoteHostSocket = socket;
      _mavlinkRemoteHostSessionId = trimmed;

      final handshakeCompleter = Completer<bool>();
      var handshakeDone = false;
      final pending = <int>[];

      _mavlinkRemoteHostRxSub = socket.listen(
        (data) {
          if (!handshakeDone) {
            pending.addAll(data);
            final nl = pending.indexOf(0x0A);
            if (nl < 0) return;
            final line = utf8.decode(pending.sublist(0, nl)).trim();
            final rest = pending.sublist(nl + 1);
            pending.clear();
            handshakeDone = true;
            if (line == 'OK') {
              if (!handshakeCompleter.isCompleted) {
                handshakeCompleter.complete(true);
              }
              if (rest.isNotEmpty) {
                unawaited(sendData(List<int>.from(rest)));
              }
            } else if (line.startsWith('ERR ')) {
              if (line.contains('SESSION_IN_USE')) {
                _lastMavlinkRemoteConnectErrorCode =
                    mavlinkRemoteErrorSessionInUse;
              } else if (line.contains('KICKED')) {
                _lastMavlinkRemoteConnectErrorCode = mavlinkRemoteErrorKicked;
              } else if (line.contains('FORBIDDEN')) {
                _lastMavlinkRemoteConnectErrorCode =
                    mavlinkRemoteErrorAssistForbidden;
              }
              if (!handshakeCompleter.isCompleted) {
                handshakeCompleter.complete(false);
              }
            } else if (!handshakeCompleter.isCompleted) {
              handshakeCompleter.complete(false);
            }
            return;
          }
          if (data.isEmpty) return;
          final head = utf8.decode(
            data.length > 32 ? data.sublist(0, 32) : data,
            allowMalformed: true,
          );
          if (head.startsWith('ERR KICKED')) {
            _lastMavlinkRemoteConnectErrorCode = mavlinkRemoteErrorKicked;
            unawaited(stopMavlinkRemoteHost(clearArmed: false));
            return;
          }
          unawaited(sendData(List<int>.from(data)));
        },
        onError: (_) {
          if (!handshakeCompleter.isCompleted) {
            handshakeCompleter.complete(false);
          }
          unawaited(stopMavlinkRemoteHost(clearArmed: false));
        },
        onDone: () {
          if (!handshakeCompleter.isCompleted) {
            handshakeCompleter.complete(false);
          }
          unawaited(stopMavlinkRemoteHost(clearArmed: false));
        },
        cancelOnError: true,
      );

      final handshakeOk = await handshakeCompleter.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () => false,
      );
      if (!handshakeOk) {
        await stopMavlinkRemoteHost(clearArmed: false);
        return false;
      }

      _mavlinkRemoteHostActive = true;
      return true;
    } catch (e) {
      debugPrint('Mavlink remote host failed: $e');
      await stopMavlinkRemoteHost(clearArmed: false);
      return false;
    }
  }

  Future<void> stopMavlinkRemoteHost({bool clearArmed = true}) async {
    _mavlinkRemoteHostActive = false;
    await stopMavlinkRemoteHostStreaming();
    await _mavlinkRemoteHostRxSub?.cancel();
    _mavlinkRemoteHostRxSub = null;
    try {
      await _mavlinkRemoteHostSocket?.close();
    } catch (_) {}
    _mavlinkRemoteHostSocket = null;
    if (clearArmed) {
      _mavlinkRemoteAssistArmed = false;
      _mavlinkRemoteHostSessionId = null;
      _stopMavlinkRemoteHostStatusPolling();
      mavlinkRemoteHostStatusNotifier.value = null;
    }
  }

  Future<bool> _connectMavlinkRemoteGuest(
    String sessionId,
    String jwt,
    String assistToken,
  ) async {
    try {
      await Future<void>.delayed(Duration.zero);
      _setStatus(ConnectionStatus.connecting);
      _currentType = ConnectionType.mavlinkRemote;
      _mavlinkRemoteGuestActive = true;
      _mavlinkRemoteGuestSessionId = sessionId;
      _initProtocolDetector();
      unawaited(_storageService
          .saveConnectionType(ConnectionType.mavlinkRemote.index));

      _socket = await _connectMavlinkRemoteRelaySocket();
      _socket!.write('AUTH $jwt\n');
      _socket!.write(
        'GUEST $sessionId ASSIST $assistToken REPLACE\n',
      );

      if (_dataStreamController == null || _dataStreamController!.isClosed) {
        _dataStreamController = StreamController<List<int>>.broadcast();
      }
      await _applyLinkProtocolOverrideFromStorage();

      final handshakeOk = await _startMavlinkRemoteGuestListener();
      if (!handshakeOk) {
        _setStatus(ConnectionStatus.error);
        _mavlinkRemoteGuestActive = false;
        _mavlinkRemoteGuestSessionId = null;
        await disconnect(silently: true);
        return false;
      }
      _setStatus(ConnectionStatus.connected);
      _startConnectionMonitor();
      _startGcsMavlinkLinkWake();
      unawaited(_storageService.addPreviouslyConnectedDevice(
        'Remote · $sessionId',
        'REMOTE:$sessionId',
      ));
      return true;
    } catch (e) {
      debugPrint('Mavlink remote guest connect failed: $e');
      _mavlinkRemoteGuestActive = false;
      _mavlinkRemoteGuestSessionId = null;
      _setStatus(ConnectionStatus.error);
      return false;
    }
  }

  Future<bool> _startMavlinkRemoteGuestListener() async {
    final handshakeCompleter = Completer<bool>();
    var handshakeDone = false;
    final pending = <int>[];

    void feedMavlink(List<int> data) {
      _updateDataReceivedTime();
      _maybeDebugLogInbound(List<int>.from(data), 'REMOTE');
      if (_protocolDetector != null &&
          _detectedProtocol == ProtocolType.unknown) {
        for (final byte in data) {
          _protocolDetector!.feedData(byte);
        }
      }
      _dataStreamController?.add(data);
    }

    _socket!.listen(
      (data) {
        if (!handshakeDone) {
          pending.addAll(data);
          final nl = pending.indexOf(0x0A);
          if (nl < 0) return;
          final line = utf8.decode(pending.sublist(0, nl)).trim();
          final rest = pending.sublist(nl + 1);
          pending.clear();
          handshakeDone = true;
          if (line == 'OK') {
            if (!handshakeCompleter.isCompleted) {
              handshakeCompleter.complete(true);
            }
            if (rest.isNotEmpty) feedMavlink(rest);
          } else if (line.startsWith('ERR ')) {
            if (line.contains('SESSION_IN_USE')) {
              _lastMavlinkRemoteConnectErrorCode =
                  mavlinkRemoteErrorSessionInUse;
            } else if (line.contains('KICKED')) {
              _lastMavlinkRemoteConnectErrorCode = mavlinkRemoteErrorKicked;
            } else if (line.contains('assist token') ||
                line.contains('FORBIDDEN')) {
              _lastMavlinkRemoteConnectErrorCode =
                  mavlinkRemoteErrorAssistForbidden;
            }
            if (!handshakeCompleter.isCompleted) {
              handshakeCompleter.complete(false);
            }
          } else if (!handshakeCompleter.isCompleted) {
            handshakeCompleter.complete(false);
          }
          return;
        }
        if (handshakeDone && data.isNotEmpty) {
          final head = utf8.decode(
            data.length > 32 ? data.sublist(0, 32) : data,
            allowMalformed: true,
          );
          if (head.startsWith('ERR KICKED')) {
            _lastMavlinkRemoteConnectErrorCode = mavlinkRemoteErrorKicked;
            return;
          }
        }
        feedMavlink(data);
      },
      onError: (error) {
        debugPrint('Mavlink remote guest error: $error');
        if (!handshakeCompleter.isCompleted) {
          handshakeCompleter.complete(false);
        }
        _mavlinkRemoteGuestActive = false;
        _setStatus(ConnectionStatus.error);
        disconnect();
      },
      onDone: () {
        if (!handshakeCompleter.isCompleted) {
          handshakeCompleter.complete(false);
        }
        _mavlinkRemoteGuestActive = false;
        _setStatus(ConnectionStatus.disconnected);
        disconnect();
      },
    );

    return handshakeCompleter.future.timeout(
      const Duration(seconds: 12),
      onTimeout: () => false,
    );
  }

  /// 停止一台或全部仅定位轮询，不影响 USB/蓝牙等飞控连接。
  Future<void> disconnectDtuLocator([String? imei]) async {
    if (_dtuLocatorImeis.isEmpty) return;
    if (imei == null) {
      final all = _dtuLocatorImeis.toList();
      _dtuLocatorImeis.clear();
      _dtuPrimaryLocatorImei = null;
      DtuGpsService().stopPolling();
      await _storageService.saveDtuLocatorImeis(const []);
      for (final id in all) {
        _notifyConnectionUiChanged();
      }
      return;
    }
    final trimmed = imei.trim();
    if (!_dtuLocatorImeis.remove(trimmed)) return;
    DtuGpsService().stopPolling(trimmed);
    if (_dtuPrimaryLocatorImei == trimmed) {
      _dtuPrimaryLocatorImei =
          _dtuLocatorImeis.isEmpty ? null : _dtuLocatorImeis.first;
    }
    await _storageService.saveDtuLocatorImeis(_dtuLocatorImeis.toList());
    _notifyConnectionUiChanged();
  }

  Future<bool> _connectDtuLocatorOnly(String trimmed) async {
    try {
      if (_dtuLocatorImeis.contains(trimmed)) {
        _dtuPrimaryLocatorImei = trimmed;
        await _storageService.saveDtuCloudSettings(
          trimmed,
          mode: DtuCloudConnectMode.locatorOnly,
        );
        return true;
      }
      _dtuLocatorImeis.add(trimmed);
      _dtuPrimaryLocatorImei = trimmed;
      await _storageService.saveDtuCloudSettings(
        trimmed,
        mode: DtuCloudConnectMode.locatorOnly,
      );
      await _storageService.saveDtuLocatorImeis(_dtuLocatorImeis.toList());
      DtuGpsService().startPolling(
        trimmed,
        interval: const Duration(seconds: 60),
        locatorMode: true,
      );
      await _storageService.addPreviouslyConnectedDevice(
        '4G · ${trimmed.substring(trimmed.length - 4)}',
        'DTU:$trimmed',
      );
      _notifyConnectionUiChanged();
      return true;
    } catch (e) {
      debugPrint('DTU locator connect failed: $e');
      _dtuLocatorImeis.remove(trimmed);
      if (_dtuPrimaryLocatorImei == trimmed) {
        _dtuPrimaryLocatorImei =
            _dtuLocatorImeis.isEmpty ? null : _dtuLocatorImeis.first;
      }
      return false;
    }
  }

  Future<bool> _connectDtuTelemetry(
    String trimmed,
    String token, {
    bool replaceExistingAgc = false,
    String? assistToken,
  }) async {
    try {
      if (_socket != null) {
        try {
          await _socket!.close();
        } catch (_) {}
        _socket = null;
      }
      await Future<void>.delayed(Duration.zero);
      _setStatus(ConnectionStatus.connecting);
      _currentType = ConnectionType.dtuCloud;
      final assist = assistToken != null && assistToken.isNotEmpty;
      _dtuCloudAssistActive = assist;
      _dtuCloudAssistImei = assist ? trimmed : null;
      _initProtocolDetector();

      await _storageService.saveDtuCloudSettings(
        trimmed,
        mode: DtuCloudConnectMode.telemetry,
      );
      await _storageService.saveConnectionType(ConnectionType.dtuCloud.index);
      _dtuRxPending.clear();

      _socket = await Socket.connect(
        AppConfig.dtuRelayHost,
        AppConfig.dtuRelayPort,
        timeout: const Duration(seconds: 10),
      );
      _socket!.setOption(SocketOption.tcpNoDelay, true);

      _socket!.write('AUTH $token\n');
      final String subscribeLine;
      if (assistToken != null && assistToken.isNotEmpty) {
        subscribeLine = 'SUBSCRIBE $trimmed ASSIST $assistToken REPLACE\n';
      } else if (replaceExistingAgc) {
        subscribeLine = 'SUBSCRIBE $trimmed REPLACE\n';
      } else {
        subscribeLine = 'SUBSCRIBE $trimmed\n';
      }
      _socket!.write(subscribeLine);

      if (_dataStreamController == null || _dataStreamController!.isClosed) {
        _dataStreamController = StreamController<List<int>>.broadcast();
      }
      await _applyLinkProtocolOverrideFromStorage();

      final handshakeOk = await _startDtuCloudSocketListener();
      if (!handshakeOk) {
        debugPrint('DTU cloud handshake failed');
        _setStatus(ConnectionStatus.error);
        await disconnect(silently: true);
        return false;
      }

      _setStatus(ConnectionStatus.connected);
      // 4G 数传固定为 MAVLink v2，跳过 MSP 启发式误判
      _protocolDetector?.clear();
      _commitDetectedProtocol(ProtocolType.mavlink2);
      _startConnectionMonitor();
      _startGcsMavlinkLinkWake();
      DtuGpsService().startPolling(
        trimmed,
        interval: const Duration(seconds: 15),
      );
      await _storageService.addPreviouslyConnectedDevice(
        '4G · ${trimmed.substring(trimmed.length - 4)}',
        'DTU:$trimmed',
      );
      return true;
    } catch (e) {
      debugPrint('DTU cloud connect failed: $e');
      _setStatus(ConnectionStatus.error);
      return false;
    }
  }

  List<int> _dtuRxPending = [];

  /// 从 :5003 混流中提取 `GPS lon lat ts` 文本行（可与 MAVLink 二进制交错）。
  List<int> _stripDtuGpsLines(List<int> pending) {
    final out = <int>[];
    var i = 0;
    while (i < pending.length) {
      final gpsAt = _findDtuGpsLineStart(pending, i);
      if (gpsAt < 0) {
        out.addAll(pending.sublist(i));
        return out;
      }
      out.addAll(pending.sublist(i, gpsAt));
      final nl = pending.indexOf(0x0A, gpsAt);
      if (nl < 0) {
        return [...out, ...pending.sublist(gpsAt)];
      }
      final line =
          utf8.decode(pending.sublist(gpsAt, nl), allowMalformed: true);
      if (line.startsWith('GPS ')) {
        DtuGpsService().applyGpsLine(line);
      } else {
        out.addAll(pending.sublist(gpsAt, nl + 1));
      }
      i = nl + 1;
    }
    return out;
  }

  int _findDtuGpsLineStart(List<int> b, int from) {
    for (var i = from; i + 3 < b.length; i++) {
      if (b[i] == 0x47 &&
          b[i + 1] == 0x50 &&
          b[i + 2] == 0x53 &&
          b[i + 3] == 0x20) {
        if (i == from || b[i - 1] == 0x0A) {
          return i;
        }
      }
    }
    return -1;
  }

  void _feedDtuCloudPayload(
      List<int> data, void Function(List<int>) feedMavlink) {
    _dtuRxPending.addAll(data);
    _dtuRxPending = _stripDtuGpsLines(_dtuRxPending);
    if (_dtuRxPending.isNotEmpty) {
      feedMavlink(List<int>.from(_dtuRxPending));
      _dtuRxPending.clear();
    }
  }

  Future<bool> _startDtuCloudSocketListener() async {
    final handshakeCompleter = Completer<bool>();
    var handshakeDone = false;
    final pending = <int>[];

    void feedMavlink(List<int> data) {
      _updateDataReceivedTime();
      _maybeDebugLogInbound(List<int>.from(data), 'DTU');
      if (_protocolDetector != null &&
          _detectedProtocol == ProtocolType.unknown) {
        for (final byte in data) {
          _protocolDetector!.feedData(byte);
        }
      }
      _dataStreamController?.add(data);
    }

    _socket!.listen(
      (data) {
        if (!handshakeDone) {
          pending.addAll(data);
          final nl = pending.indexOf(0x0A);
          if (nl < 0) return;
          final line = utf8.decode(pending.sublist(0, nl)).trim();
          final rest = pending.sublist(nl + 1);
          pending.clear();
          handshakeDone = true;
          if (line == 'OK') {
            if (!handshakeCompleter.isCompleted) {
              handshakeCompleter.complete(true);
            }
            if (rest.isNotEmpty) _feedDtuCloudPayload(rest, feedMavlink);
          } else if (line.startsWith('ERR ')) {
            if (line.contains('IMEI_IN_USE')) {
              _lastDtuCloudConnectErrorCode = dtuCloudErrorImeiInUse;
            } else if (line.contains('KICKED')) {
              _lastDtuCloudConnectErrorCode = dtuCloudErrorKicked;
            } else if (line.contains('assist token') ||
                line.contains('FORBIDDEN')) {
              _lastDtuCloudConnectErrorCode = dtuCloudErrorAssistForbidden;
            }
            debugPrint('DTU cloud handshake rejected: $line');
            if (!handshakeCompleter.isCompleted) {
              handshakeCompleter.complete(false);
            }
          } else if (!handshakeCompleter.isCompleted) {
            handshakeCompleter.complete(false);
          }
          return;
        }
        if (handshakeDone && data.isNotEmpty) {
          final head = utf8.decode(
            data.length > 32 ? data.sublist(0, 32) : data,
            allowMalformed: true,
          );
          if (head.startsWith('ERR KICKED')) {
            _lastDtuCloudConnectErrorCode = dtuCloudErrorKicked;
            return;
          }
        }
        _feedDtuCloudPayload(data, feedMavlink);
      },
      onError: (error) {
        debugPrint('DTU cloud connection error: $error');
        if (!handshakeCompleter.isCompleted) {
          handshakeCompleter.complete(false);
        }
        if (_connectedOnce) {
          _setStatus(ConnectionStatus.disconnected);
        } else {
          _setStatus(ConnectionStatus.error);
        }
        _stopConnectionMonitor();
        if (_autoReconnect && _connectedOnce) {
          _scheduleDtuAutoReconnect(reason: 'error');
        } else {
          disconnect();
        }
      },
      onDone: () {
        debugPrint('DTU cloud connection closed');
        if (!handshakeCompleter.isCompleted) {
          handshakeCompleter.complete(false);
        }
        if (_connectedOnce) {
          _setStatus(ConnectionStatus.disconnected);
        } else {
          _setStatus(ConnectionStatus.error);
        }
        _stopConnectionMonitor();
        if (_autoReconnect && _connectedOnce) {
          _scheduleDtuAutoReconnect(reason: 'closed');
        } else {
          disconnect();
        }
      },
    );

    return handshakeCompleter.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () => false,
    );
  }

  Future<T> _withUdpLinkLock<T>(Future<T> Function() action) {
    if (_udpLinkLockDepth > 0) {
      return action();
    }
    final run = _udpLinkOpChain.then((_) async {
      _udpLinkLockDepth++;
      try {
        return await action();
      } finally {
        _udpLinkLockDepth--;
      }
    });
    _udpLinkOpChain = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// 先清空字段再关捕获到的旧资源，避免慢 disconnect 把新 socket 关掉。
  Future<void> _closeUdpLink({String reason = 'close'}) async {
    _udpLinkGeneration++;
    final gen = _udpLinkGeneration;
    final sub = _udpSubscription;
    final sock = _udpSocket;
    final server = _udpServer;
    _udpSubscription = null;
    _udpSocket = null;
    _udpServer = null;
    _udpTargetAddress = null;
    _udpTargetPort = null;

    if (kDebugMode) {
      debugPrint('🔌 [UDP] 关闭链路 ($reason) gen=$gen');
    }

    if (sub != null) {
      try {
        await sub.cancel().timeout(
          const Duration(seconds: 2),
          onTimeout: () {},
        );
      } catch (e) {
        debugPrint('⚠️ [UDP] 取消订阅失败: $e');
      }
    }
    if (sock != null) {
      try {
        sock.close();
      } catch (e) {
        debugPrint('⚠️ [UDP] 关闭 socket 失败: $e');
      }
    }
    if (server != null) {
      try {
        await server.close().timeout(
          const Duration(seconds: 2),
          onTimeout: () => server,
        );
      } catch (e) {
        debugPrint('⚠️ [UDP Server] 关闭错误: $e');
      }
    }
  }

  void _attachUdpSocketListener(RawDatagramSocket socket, int linkGen,
      {required bool serverMode}) {
    _udpSubscription?.cancel();
    _udpSubscription = socket.listen((RawSocketEvent event) {
      if (linkGen != _udpLinkGeneration) return;
      if (event != RawSocketEvent.read) return;
      // 回调期间字段可能被新链路替换；只读本 listener 绑定的 socket
      Datagram? datagram;
      try {
        datagram = socket.receive();
      } catch (_) {
        return;
      }
      if (datagram == null) return;
      if (linkGen != _udpLinkGeneration) return;

      _updateDataReceivedTime();
      _recordUdpRxPacket(datagram);
      _maybeDebugLogInbound(List<int>.from(datagram.data), 'UDP');

      if (_protocolDetector != null &&
          _detectedProtocol == ProtocolType.unknown) {
        for (int byte in datagram.data) {
          _protocolDetector!.feedData(byte);
        }
      }

      _dataStreamController?.add(datagram.data);
      if (serverMode) {
        _udpTargetAddress = datagram.address;
        _udpTargetPort = datagram.port;
      }
    });
  }

  // UDP连接（客户端模式）
  Future<bool> connectUdpClient(String host, int port) {
    return _withUdpLinkLock(() => _connectUdpClientImpl(host, port));
  }

  Future<bool> _connectUdpClientImpl(String host, int port) async {
    await _disconnectIfNeededBeforeConnect(ConnectionType.udp);
    // 即便状态已是 disconnected，后台 teardown 也可能残留 socket；重连前强制清掉
    await _closeUdpLink(reason: 'before_client_connect');
    final linkGen = _udpLinkGeneration;
    try {
      _setStatus(ConnectionStatus.connecting);
      _currentType = ConnectionType.udp;

      _initProtocolDetector();

      // 保存连接参数
      await _storageService.saveUdpSettings(host, port, false);
      await _storageService.saveConnectionType(ConnectionType.udp.index);

      // Android：允许接收WiFi组播（部分设备对广播也有影响）
      await _acquireAndroidWifiMulticastLockIfNeeded();
      if (linkGen != _udpLinkGeneration) {
        debugPrint('⚠️ [UDP] 客户端连接已被更新的链路取代');
        return false;
      }

      final socket = await _bindUdpSocket(InternetAddress.anyIPv4, 0);
      if (linkGen != _udpLinkGeneration) {
        try {
          socket.close();
        } catch (_) {}
        return false;
      }
      _udpSocket = socket;
      _udpTargetAddress = InternetAddress(host);
      _udpTargetPort = port;

      // 如果之前的数据流已关闭，重新创建
      if (_dataStreamController == null || _dataStreamController!.isClosed) {
        _dataStreamController = StreamController<List<int>>.broadcast();
      }
      await _applyLinkProtocolOverrideFromStorage();
      if (linkGen != _udpLinkGeneration) {
        await _closeUdpLink(reason: 'client_stale_after_init');
        return false;
      }

      // 重置UDP接收诊断
      _resetUdpRxDiagnostics();
      _attachUdpSocketListener(socket, linkGen, serverMode: false);

      // 发送空数据包建立连接（可选）
      if (_udpTargetAddress != null && _udpTargetPort != null) {
        socket.send([], _udpTargetAddress!, _udpTargetPort!);
      }

      _setStatus(ConnectionStatus.connected);
      _startConnectionMonitor();
      _startGcsMavlinkLinkWake();

      // 轻量诊断：5秒内没收到任何UDP包时提示
      _scheduleUdpRxDiagnosticsCheck(expectedPort: port);
      return true;
    } catch (e) {
      debugPrint('UDP客户端连接失败: $e');
      await _closeUdpLink(reason: 'client_connect_failed');
      await _releaseAndroidWifiMulticastLockIfNeeded();
      _setStatus(ConnectionStatus.error);
      return false;
    }
  }

  // UDP服务器模式
  Future<bool> connectUdpServer(int port) {
    return _withUdpLinkLock(() => _connectUdpServerImpl(port));
  }

  Future<bool> _connectUdpServerImpl(int port) async {
    await _disconnectIfNeededBeforeConnect(ConnectionType.udp);
    await _closeUdpLink(reason: 'before_server_connect');
    final linkGen = _udpLinkGeneration;
    try {
      _setStatus(ConnectionStatus.connecting);
      _currentType = ConnectionType.udp;

      _initProtocolDetector();

      // 保存连接参数
      await _storageService.saveUdpSettings('0.0.0.0', port, true);
      await _storageService.saveConnectionType(ConnectionType.udp.index);

      // Android：允许接收WiFi组播（部分设备对广播也有影响）
      await _acquireAndroidWifiMulticastLockIfNeeded();
      if (linkGen != _udpLinkGeneration) {
        debugPrint('⚠️ [UDP] 服务器连接已被更新的链路取代');
        return false;
      }

      final socket = await _bindUdpSocket(InternetAddress.anyIPv4, port);
      if (linkGen != _udpLinkGeneration) {
        try {
          socket.close();
        } catch (_) {}
        return false;
      }
      _udpSocket = socket;
      // 如果之前的数据流已关闭，重新创建
      if (_dataStreamController == null || _dataStreamController!.isClosed) {
        _dataStreamController = StreamController<List<int>>.broadcast();
      }
      await _applyLinkProtocolOverrideFromStorage();
      if (linkGen != _udpLinkGeneration) {
        await _closeUdpLink(reason: 'server_stale_after_init');
        return false;
      }

      // 尝试加入与QGC一致的组播组（即便实际是广播，加入组播也不影响接收广播）
      try {
        socket.joinMulticast(InternetAddress('224.0.0.1'));
        debugPrint('✅ [UDP] 已加入组播组 224.0.0.1');
      } catch (e) {
        debugPrint('⚠️ [UDP] 加入组播组失败（可能平台/网络不支持）: $e');
      }

      // 重置UDP接收诊断
      _resetUdpRxDiagnostics();
      _attachUdpSocketListener(socket, linkGen, serverMode: true);

      _setStatus(ConnectionStatus.connected);
      _startConnectionMonitor();
      _startGcsMavlinkLinkWake();

      // 轻量诊断：5秒内没收到任何UDP包时提示
      _scheduleUdpRxDiagnosticsCheck(expectedPort: port);
      return true;
    } catch (e) {
      debugPrint('UDP服务器连接失败: $e');
      await _closeUdpLink(reason: 'server_connect_failed');
      await _releaseAndroidWifiMulticastLockIfNeeded();
      _setStatus(ConnectionStatus.error);
      return false;
    }
  }

  Future<RawDatagramSocket> _bindUdpSocket(
      InternetAddress address, int port) async {
    Future<RawDatagramSocket> bindOnce() async {
      // 尽可能与QGC的 ReuseAddress/ShareAddress 行为对齐
      try {
        return await RawDatagramSocket.bind(
          address,
          port,
          reuseAddress: true,
          reusePort: true,
        );
      } catch (_) {
        // 某些平台可能不支持 reusePort，退化到 reuseAddress
        try {
          return await RawDatagramSocket.bind(
            address,
            port,
            reuseAddress: true,
          );
        } catch (_) {
          // 最后退化到默认绑定
          return await RawDatagramSocket.bind(address, port);
        }
      }
    }

    return bindOnce().timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        throw TimeoutException('UDP bind 超时 (${address.address}:$port)');
      },
    );
  }

  void _resetUdpRxDiagnostics() {
    _udpRxPacketCount = 0;
    _udpFirstPacketTime = null;
    _udpFirstPacketFromAddress = null;
    _udpFirstPacketFromPort = null;
  }

  void _recordUdpRxPacket(Datagram datagram) {
    if (datagram.data.isEmpty) return;
    _udpRxPacketCount++;
    if (_udpFirstPacketTime == null) {
      _udpFirstPacketTime = DateTime.now();
      _udpFirstPacketFromAddress = datagram.address;
      _udpFirstPacketFromPort = datagram.port;
      debugPrint(
        '✅ [UDP] 收到首个数据包: ${datagram.data.length} bytes from ${datagram.address.address}:${datagram.port}',
      );
    }
  }

  void _scheduleUdpRxDiagnosticsCheck({required int expectedPort}) {
    Future.delayed(const Duration(seconds: 5), () {
      if (!_autoReconnect) {
        // 与重连无关，但避免在关闭自动重连的特殊场景里刷屏
      }
      if (!_isSilentMode &&
          _currentType == ConnectionType.udp &&
          _status == ConnectionStatus.connected &&
          _udpRxPacketCount == 0) {
        debugPrint('⚠️ [UDP诊断] 已连接UDP并监听Port $expectedPort，但5秒内未收到任何数据包。可能原因：');
        debugPrint('  1) 飞控未向该Port发送（请核对输出Port是否为 $expectedPort）');
        debugPrint(
            '  2) 数据为组播且Android未允许组播（需要 MulticastLock / CHANGE_WIFI_MULTICAST_STATE）');
        debugPrint('  3) 当前WiFi/热点隔离（AP隔离）导致广播/组播不可达');
        debugPrint('  4) 手机在省电/后台限制网络包（尽量保持前台运行）');
      }
    });
  }

  // USB串口连接
  Future<bool> connectUsb(String deviceName, int baudrate) {
    return _withUsbSerialLock(() async {
      final cancelGen = _usbConnectCancelGeneration;
      // 让出事件循环，确保连接页转圈先完成绘制再执行断开/打开串口。
      await Future<void>.delayed(Duration.zero);
      await SchedulerBinding.instance.endOfFrame;
      if (cancelGen != _usbConnectCancelGeneration) return false;

      await _disconnectIfNeededBeforeConnect(
        ConnectionType.usb,
        usbDeviceName: deviceName,
      );
      if (cancelGen != _usbConnectCancelGeneration) return false;
      try {
        var effectiveDeviceName = deviceName;
        if (Platform.isAndroid) {
          effectiveDeviceName =
              await _resolvePreferredAndroidUsbDeviceName(deviceName);
        }

        // 已连接同一 USB 且近期仍有数据：跳过重复 open
        if (_status == ConnectionStatus.connected &&
            _currentType == ConnectionType.usb &&
            _usbPortKey(_usbDeviceName) == _usbPortKey(effectiveDeviceName) &&
            _usbBaudrate == baudrate &&
            _lastDataReceivedTime != null &&
            DateTime.now().difference(_lastDataReceivedTime!) <
                const Duration(seconds: 8)) {
          debugPrint(
              '🔌 [USB] 已连接 $effectiveDeviceName @ ${baudrate}bps 且链路活跃，跳过重复 connectUsb');
          return true;
        }

        _resetUsbPipelineProbe(
          deviceName: effectiveDeviceName,
          baudrate: baudrate,
          source: Platform.isAndroid ? 'android_usb' : 'desktop_serial',
        );
        if (supportsDesktopSerialUsb) {
          await _releaseUsbSerialPort(reason: 'connect_usb');
        }
        if (cancelGen != _usbConnectCancelGeneration) return false;

        _setStatus(ConnectionStatus.connecting);
        _currentType = ConnectionType.usb;
        _usbDeviceName = effectiveDeviceName;
        _usbBaudrate = baudrate;
        // 新连接先按"未知"处理，避免把上一台设备的判定带过来。
        _usbPortKind = UsbPortKind.unknown;
        _usbProtocolVerified = false;

        _initProtocolDetector();

        // 端口不在这里落盘：必须等识别到飞控协议后再保存
        // （见 [_persistVerifiedUsbPortIfReady]），避免连错蓝牙 COM 被固化。
        unawaited(_storageService.saveConnectionType(ConnectionType.usb.index));

        if (_dataStreamController == null || _dataStreamController!.isClosed) {
          _dataStreamController = StreamController<List<int>>.broadcast();
        }
        await _applyLinkProtocolOverrideFromStorage();
        if (kDebugMode) {
          debugPrint(
              '🔌 [USB连接上下文] device=$effectiveDeviceName baud=$baudrate protocol=$_detectedProtocol type=$_currentType status=$_status');
        }

        if (supportsDesktopSerialUsb) {
          await Future<void>.delayed(Duration.zero);
          if (cancelGen != _usbConnectCancelGeneration) return false;
          final ok = await _connectUsbSerialPort(
            effectiveDeviceName,
            baudrate,
            cancelGen: cancelGen,
          );
          if (ok) {
            clearUserManuallyDisconnectedUsb();
            // 元数据查询走 PowerShell PnP，200ms~2s，不能阻塞连接：
            // 先按 unknown（波特率兜底）跑，确认类型后由回调重算预算。
            unawaited(_classifyUsbPort(effectiveDeviceName));
          }
          return ok;
        }

        return await _connectUsbNativeChannel(effectiveDeviceName, baudrate);
      } catch (e) {
        debugPrint('USB连接错误: $e');
        if (_lastUsbConnectErrorCode == null) {
          _recordUsbConnectFailure(
            e is TimeoutException ? 'TIMEOUT' : 'OPEN_FAILED',
            '$e',
          );
        }
        _setStatus(ConnectionStatus.error);
        return false;
      }
    });
  }

  Future<bool> _connectUsbNativeChannel(
      String effectiveDeviceName, int baudrate) async {
    try {
      // 重要：在连接之前就设置handler，确保能接收到连接后立即发送的数据
      _usbChannel.setMethodCallHandler((call) async {
        // debugPrint('📥 [USB串口] Flutter收到平台调用: method=${call.method}'); // 减少日志输出
        if (call.method == 'onDataReceived') {
          // 优先处理 Android 原生 byte[]（StandardMessageCodec -> Uint8List），减少装箱/拆箱开销。
          List<int>? data;
          final raw = call.arguments;
          if (raw is Uint8List) {
            data = raw;
          } else if (raw is Int32List || raw is Int64List) {
            data = raw.cast<int>();
          } else if (raw is List<int>) {
            data = raw;
          } else if (raw is List) {
            try {
              data = raw.map((e) => (e as num).toInt()).toList();
              // debugPrint('🔍 [USB串口] 成功转换List，长度: ${data.length}'); // 减少日志输出
            } catch (e) {
              debugPrint('❌ [USB串口] List转换失败: $e');
              debugPrint('🔍 [USB串口] arguments内容: $raw');
            }
          } else {
            debugPrint('❌ [USB串口] arguments不是可解析的字节容器: ${raw.runtimeType}');
            debugPrint('🔍 [USB串口] arguments内容: $raw');
          }

          if (data != null && data.isNotEmpty) {
            // debugPrint('📥 [USB串口] Flutter收到数据: ${data.length} 字节'); // 减少日志输出
            _updateDataReceivedTime();
            _maybeDebugLogInbound(data, 'USB-Android');

            // 协议检测
            if (_protocolDetector != null &&
                _detectedProtocol == ProtocolType.unknown) {
              for (int byte in data) {
                _protocolDetector!.feedData(byte);
              }
            }

            // 检查数据流控制器状态
            if (_dataStreamController == null) {
              debugPrint('⚠️ [USB串口] 数据流控制器为null，重新创建');
              _dataStreamController = StreamController<List<int>>.broadcast();
            }
            if (_dataStreamController!.isClosed) {
              debugPrint('⚠️ [USB串口] 数据流已关闭，重新创建');
              _dataStreamController = StreamController<List<int>>.broadcast();
            }

            _enqueueUsbInboundData(data);
            // debugPrint('✅ [USB串口] 数据已添加到数据流: ${data.length} 字节'); // 减少日志输出
          } else {
            // debugPrint('⚠️ [USB串口] Flutter收到空数据或null: data=$data, isEmpty=${data?.isEmpty ?? true}'); // 减少日志输出
          }
        } else if (call.method == 'onConnectionStateChanged') {
          final connected = call.arguments as bool? ?? false;
          debugPrint('📡 [USB串口] 连接状态变化: connected=$connected');
          if (!connected) {
            _setStatus(ConnectionStatus.disconnected);
            _stopConnectionMonitor();
            _scheduleUsbAutoReconnect(
                reason: 'android_connection_state_changed');
          }
        }
      });

      // 通过platform channel连接USB串口
      final result = await _usbChannel.invokeMethod<bool>('connect', {
        'deviceName': effectiveDeviceName,
        'baudrate': baudrate,
      });

      if (result != true) {
        throw Exception('USB串口连接失败');
      }

      _usbLastConnectAt = DateTime.now();
      _setStatus(ConnectionStatus.connected);
      _startConnectionMonitor();
      _startLinkWakeAfterUsbConnect();
      clearUserManuallyDisconnectedUsb();
      debugPrint(
          'USB串口Connection successful: $effectiveDeviceName @ $baudrate');

      return true;
    } catch (e) {
      debugPrint('USB串口连接错误: $e');
      _setStatus(ConnectionStatus.error);
      return false;
    }
  }

  Future<String> _resolvePreferredAndroidUsbDeviceName(
      String deviceName) async {
    if (!Platform.isAndroid) return deviceName;
    final requestedPort = _extractAndroidUsbPortIndex(deviceName);
    if (requestedPort == null || requestedPort <= 0) return deviceName;

    final baseName = _extractAndroidUsbBaseName(deviceName);
    if (baseName.isEmpty) return deviceName;

    try {
      final devices = await getUsbDevices();
      String? port0Name;
      for (final d in devices) {
        final name = (d['name'] ?? '').toString();
        if (name.isEmpty) continue;
        if (_extractAndroidUsbBaseName(name) != baseName) continue;
        final idx = _extractAndroidUsbPortIndex(name);
        if (idx == 0) {
          port0Name = name;
          break;
        }
      }
      if (port0Name != null && port0Name != deviceName) {
        debugPrint('🔁 [USB端口纠偏] Android默认优先主端口: $deviceName -> $port0Name');
        return port0Name;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [USB端口纠偏] 获取设备列表失败，继续使用原端口: $e');
      }
    }
    return deviceName;
  }

  int? _extractAndroidUsbPortIndex(String deviceName) {
    final match = RegExp(r'\(Port\s+(\d+)\)').firstMatch(deviceName);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  String _extractAndroidUsbBaseName(String deviceName) {
    return deviceName.replaceFirst(RegExp(r'\s*\(Port\s+\d+\)\s*$'), '').trim();
  }

  // 获取USB设备列表；可选 onDeviceFound 每发现一个设备就回调，便于界面边刷新边追加
  Future<List<Map<String, dynamic>>> getUsbDevices(
      {void Function(Map<String, dynamic>)? onDeviceFound}) async {
    if (onDeviceFound == null) {
      final existing = _usbDeviceEnumerationInFlight;
      if (existing != null) {
        if (kDebugMode) {
          debugPrint('🔍 [串口] 复用进行中的串口设备枚举');
        }
        return existing;
      }
      final future = _loadUsbDevices();
      _usbDeviceEnumerationInFlight = future;
      try {
        return await future;
      } finally {
        if (identical(_usbDeviceEnumerationInFlight, future)) {
          _usbDeviceEnumerationInFlight = null;
        }
      }
    }
    return _loadUsbDevices(onDeviceFound: onDeviceFound);
  }

  Future<List<Map<String, dynamic>>> _loadUsbDevices(
      {void Function(Map<String, dynamic>)? onDeviceFound}) async {
    try {
      if (supportsDesktopSerialUsb) {
        return await _getUsbDevicesSerialPort(onDeviceFound: onDeviceFound);
      }

      // Android / iOS：MethodChannel（iOS 仅 MFi External Accessory）
      // 加超时：避免原生侧异常时 UI 一直处于枚举中（转圈）无法恢复。
      final result = await _usbChannel
          .invokeMethod<List>('getDevices')
          .timeout(const Duration(seconds: 5));
      if (result != null) {
        // 安全地转换类型，避免 '_Map<Object?, Object?>' 类型错误
        final List<Map<String, dynamic>> devices = [];
        for (var item in result) {
          if (item is Map) {
            try {
              // 手动转换每个字段，确保类型安全
              final deviceMap = <String, dynamic>{};
              item.forEach((key, value) {
                deviceMap[key.toString()] = value;
              });
              devices.add(deviceMap);
              onDeviceFound?.call(deviceMap);
            } catch (e) {
              debugPrint('转换USB设备信息失败: $e, item: $item');
            }
          }
        }
        return devices;
      }
      return [];
    } catch (e) {
      debugPrint('获取USB设备列表错误: $e');
      return [];
    }
  }

  static const String _kUsbSerialResetOnConnect = 'usb_serial_reset_on_connect';

  /// 对齐 Mission Planner `FixBlueToothPortNameBug`：取 `COM` 后至多 3 个字符中的数字，去掉蓝牙枚举等异常后缀。
  String _normalizeWindowsComPortName(String portName) {
    final trimmed = portName.trim();
    if (!Platform.isWindows) return trimmed;
    final upper = trimmed.toUpperCase();
    if (upper.length < 4 || !upper.startsWith('COM')) return trimmed;
    final tail = upper.substring(3);
    final head = tail.length > 3 ? tail.substring(0, 3) : tail;
    final buf = StringBuffer('COM');
    for (var i = 0; i < head.length; i++) {
      final c = head.codeUnitAt(i);
      if (c >= 0x30 && c <= 0x39) buf.writeCharCode(c);
    }
    return buf.length > 3 ? buf.toString() : trimmed;
  }

  /// Windows 上 [SerialPort.availablePorts] 偶发对同一物理口枚举多次（或 COM 名变体重复），
  /// Linux 亦可能重复路径；去重后再展示/连接，避免 USB 列表出现两行相同 COM。
  /// macOS 连接应使用 /dev/cu.*（call-out）；/dev/tty.* 易阻塞或占用冲突。
  String resolveMacOsCallOutPort(String deviceName) =>
      _resolveMacOsCallOutPort(deviceName);

  String _resolveMacOsCallOutPort(String deviceName) {
    final trimmed = deviceName.trim();
    if (!Platform.isMacOS || trimmed.isEmpty) return trimmed;
    if (trimmed.startsWith('/dev/tty.')) {
      final cu = '/dev/cu.${trimmed.substring('/dev/tty.'.length)}';
      if (SerialPort.availablePorts.contains(cu)) return cu;
    }
    return trimmed;
  }

  /// macOS：同一物理口只保留 cu.*，去掉成对的 tty.*。
  List<String> _filterMacOsSerialPorts(List<String> ports) {
    if (!Platform.isMacOS || ports.isEmpty) return ports;
    final cuSuffixes = ports
        .where((p) => p.startsWith('/dev/cu.'))
        .map((p) => p.substring('/dev/cu.'.length))
        .toSet();
    return ports.where((p) {
      if (p.startsWith('/dev/tty.') &&
          cuSuffixes.contains(p.substring('/dev/tty.'.length))) {
        return false;
      }
      return true;
    }).toList();
  }

  List<String> _dedupeSerialPortNames(List<String> ports) {
    ports = _filterMacOsSerialPorts(ports);
    if (ports.isEmpty) return ports;
    final seen = <String>{};
    final out = <String>[];
    for (final raw in ports) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final key = Platform.isWindows
          ? _normalizeWindowsComPortName(trimmed).toUpperCase()
          : trimmed;
      if (seen.add(key)) {
        out.add(Platform.isWindows
            ? _normalizeWindowsComPortName(trimmed)
            : trimmed);
      }
    }
    return out;
  }

  // Windows/Linux平台串口连接
  // Windows：原生 VirtualSerialBridge（MethodChannel + 后台读线程），避免 flutter_libserialport 同步 open 卡死/闪退
  // Linux：flutter_libserialport（必须先 open 再设置 config，见 #104）
  Future<bool> _connectUsbSerialPort(String deviceName, int baudrate,
      {int? cancelGen}) async {
    if (Platform.isWindows) {
      return _connectUsbSerialPortWindows(
        deviceName,
        baudrate,
        cancelGen: cancelGen ?? _usbConnectCancelGeneration,
      );
    }
    // Linux / macOS：flutter_libserialport
    return _connectUsbSerialPortLinux(deviceName, baudrate);
  }

  Future<bool> _connectUsbSerialPortWindows(
    String deviceName,
    int baudrate, {
    required int cancelGen,
  }) async {
    try {
      final portName = _normalizeWindowsComPortName(deviceName);

      await _storageService.init();
      final resetOnConnect =
          _storageService.getBool(_kUsbSerialResetOnConnect, false);
      _usbHasInboundData = false;
      _usbConsecutiveWriteFailures = 0;
      _usbRecoveryCountSinceConnect = 0;
      _usbLastWinReopenAt = null;
      _usbStreamFaultDebounce?.cancel();
      _usbStreamFaultDebounce = null;
      _usbMspProbeFinished = false;
      _usbMspProbeInFlight = null;

      await _openWinSerialWithCancel(
        portName,
        baudrate,
        cancelGen,
        resetOnConnect: resetOnConnect,
      );
      if (cancelGen != _usbConnectCancelGeneration) {
        await _closeWinSerialBridgeWithTimeout();
        return false;
      }
      final linkGen = _usbLinkGeneration;
      _usbUseWinSerialBridge = true;

      _winUsbSerialSub = _winSerialBridge.onData.listen(
        (data) {
          if (linkGen != _usbLinkGeneration) return;
          _handleDesktopUsbInboundData(data);
        },
        onError: (error) {
          if (linkGen != _usbLinkGeneration) return;
          _onDesktopUsbSerialStreamError(error, linkGen: linkGen);
        },
        onDone: () {
          if (linkGen != _usbLinkGeneration) return;
          _onDesktopUsbSerialStreamDone(linkGen: linkGen);
        },
      );

      // USB-VCP 枚举/DTR 稳定期。2026-11-30 G3-4：500ms→200ms——
      // 订阅已在上方建立、字节已在流入，这里只是推迟 _setStatus(connected)，
      // 用户观感为「连上了但 500ms 没数据」。保留 200ms 供 DTR 稳定，
      // 真机若出现首包 WriteFile 失败再回调至 500ms。
      await Future<void>.delayed(const Duration(milliseconds: 200));

      _usbLastConnectAt = DateTime.now();
      _setStatus(ConnectionStatus.connected);
      _startConnectionMonitor();
      _startLinkWakeAfterUsbConnect();
      clearUserManuallyDisconnectedUsb();
      clearUsbConnectFailure();
      debugPrint('串口Connection successful (WinBridge): $portName @ $baudrate');
      return true;
    } on _UsbConnectSuperseded {
      await _closeWinSerialBridgeWithTimeout();
      _usbUseWinSerialBridge = false;
      return false;
    } on VirtualSerialBridgeException catch (e) {
      _recordUsbConnectFailure(e.code, e.message);
      debugPrint('串口连接错误(WinBridge): ${e.code} ${e.message}');
      await _winUsbSerialSub?.cancel();
      _winUsbSerialSub = null;
      await _closeWinSerialBridgeWithTimeout();
      _usbUseWinSerialBridge = false;
      _setStatus(ConnectionStatus.error);
      return false;
    } on TimeoutException catch (e) {
      _recordUsbConnectFailure('TIMEOUT', e.toString());
      debugPrint('串口连接超时(WinBridge): $e');
      await _winUsbSerialSub?.cancel();
      _winUsbSerialSub = null;
      await _closeWinSerialBridgeWithTimeout();
      _usbUseWinSerialBridge = false;
      _setStatus(ConnectionStatus.error);
      return false;
    } catch (e) {
      _recordUsbConnectFailure('OPEN_FAILED', '$e');
      debugPrint('串口连接错误(WinBridge): $e');
      await _winUsbSerialSub?.cancel();
      _winUsbSerialSub = null;
      await _closeWinSerialBridgeWithTimeout();
      _usbUseWinSerialBridge = false;
      _setStatus(ConnectionStatus.error);
      return false;
    }
  }

  Future<bool> _connectUsbSerialPortLinux(
      String deviceName, int baudrate) async {
    try {
      await _storageService.init();
      final portName =
          _resolveMacOsCallOutPort(_normalizeWindowsComPortName(deviceName));
      final resetOnConnect =
          _storageService.getBool(_kUsbSerialResetOnConnect, false);

      _serialPort = SerialPort(portName);
      await Future<void>.delayed(Duration.zero);
      _serialPort!.open(mode: SerialPortMode.readWrite);

      if (!_serialPort!.isOpen) {
        throw Exception('无法打开串口: $portName');
      }

      final config = SerialPortConfig()
        ..baudRate = baudrate
        ..bits = 8
        ..stopBits = 1
        ..parity = SerialPortParity.none;
      config.setFlowControl(SerialPortFlowControl.none);
      config.xonXoff = SerialPortXonXoff.disabled;
      config.rts = SerialPortRts.off;
      config.dtr = SerialPortDtr.off;
      _serialPort!.config = config;

      try {
        _serialPort!.flush(SerialPortBuffer.both);
      } catch (e) {
        if (kDebugMode) debugPrint('⚠️ [串口] flush 缓冲失败（可忽略）: $e');
      }

      if (resetOnConnect) {
        config.dtr = SerialPortDtr.off;
        config.rts = SerialPortRts.off;
        _serialPort!.config = config;
        await Future.delayed(const Duration(milliseconds: 50));
        config.dtr = SerialPortDtr.on;
        config.rts = SerialPortRts.on;
        _serialPort!.config = config;
        await Future.delayed(const Duration(milliseconds: 50));
      }

      _serialPortReader = SerialPortReader(_serialPort!);

      final linkGen = _usbLinkGeneration;
      _serialPortReader!.stream.listen(
        (data) => _handleDesktopUsbInboundData(data.toList()),
        onError: (error) {
          if (linkGen != _usbLinkGeneration) return;
          _onDesktopUsbSerialStreamError(error, linkGen: linkGen);
        },
        onDone: () {
          if (linkGen != _usbLinkGeneration) return;
          _onDesktopUsbSerialStreamDone(linkGen: linkGen);
        },
      );

      _usbLastConnectAt = DateTime.now();
      _setStatus(ConnectionStatus.connected);
      _startConnectionMonitor();
      _startLinkWakeAfterUsbConnect();
      clearUserManuallyDisconnectedUsb();
      debugPrint('串口Connection successful: $portName @ $baudrate');

      return true;
    } catch (e) {
      debugPrint('串口连接错误: $e');
      if (Platform.isMacOS &&
          e.toString().contains('Operation not permitted')) {
        debugPrint(
            '⚠️ [串口] macOS 需在 Runner/*.entitlements 中启用 com.apple.security.device.serial');
      }
      _serialPort?.close();
      _serialPort?.dispose();
      _serialPort = null;
      _serialPortReader = null;
      _setStatus(ConnectionStatus.error);
      return false;
    }
  }

  /// 读取 libserialport 提供的 USB 描述（macOS/Linux 上为 AET-H743-Air 等）。
  _SerialPortMetadata _readSerialPortMetadata(String portName) {
    if (!Platform.isMacOS && !Platform.isLinux) {
      return _SerialPortMetadata(description: portName);
    }
    SerialPort? sp;
    try {
      sp = SerialPort(portName);
      final desc = sp.description?.trim();
      final manufacturer = sp.manufacturer?.trim() ?? '';
      final product = sp.productName?.trim() ?? '';
      final friendly = _joinUsbFriendlyName(manufacturer, product);
      final description = (desc != null && desc.isNotEmpty)
          ? desc
          : (friendly.isNotEmpty ? friendly : portName);
      final transport = sp.transport;
      final isBluetooth = transport == SerialPortTransport.bluetooth;
      return _SerialPortMetadata(
        description: description,
        manufacturer: manufacturer,
        productName: product.isNotEmpty ? product : desc ?? '',
        vendorId: sp.vendorId ?? 0,
        productId: sp.productId ?? 0,
        serialNumber: sp.serialNumber?.trim() ?? '',
        isBluetooth: isBluetooth,
      );
    } catch (e) {
      debugPrint('⚠️ [串口] 读取 $portName 元数据失败: $e');
      return _SerialPortMetadata(description: portName);
    } finally {
      sp?.dispose();
    }
  }

  String _joinUsbFriendlyName(String manufacturer, String product) {
    if (manufacturer.isNotEmpty && product.isNotEmpty) {
      if (product.toLowerCase().contains(manufacturer.toLowerCase())) {
        return product;
      }
      return '$manufacturer $product';
    }
    return product.isNotEmpty ? product : manufacturer;
  }

  // Windows/Linux/macOS平台获取串口设备列表；可选 onDeviceFound 每发现一个设备就回调
  // Windows 上先按Port名逐个回调（避免等 PowerShell 取描述时一直转圈），再取描述并补全列表
  Future<List<Map<String, dynamic>>> _getUsbDevicesSerialPort(
      {void Function(Map<String, dynamic>)? onDeviceFound}) async {
    try {
      debugPrint('🔍 [串口] 开始获取Windows/Linux串口设备列表...');
      late final List<String> ports;
      ports = await _listSerialPortsInBackgroundIsolate();
      final uniquePorts = _dedupeSerialPortNames(ports);
      debugPrint('🔍 [串口] 找到 ${uniquePorts.length} 个串口(去重后): $uniquePorts');
      if (Platform.isWindows && uniquePorts.isEmpty) {
        _windowsComMetadataPortSignature = '';
        _windowsComMetadataCache = const {};
      }

      // Windows：首次枚举 / 端口集合变化时，先取 PnP 描述再返回列表。
      // 之前是「先返回一排裸 COM/蓝牙残影，后台再补描述」，对话框若在
      // 补全前打开就会一直停在未描述快照（只显示 COM3/COM6…、排序/过滤
      // 全部失效）。这里最多等 2.5s，拿不到再降级用裸名。
      if (Platform.isWindows && uniquePorts.isNotEmpty) {
        final signature = uniquePorts
            .map((port) => _normalizeWindowsComPortName(port).toUpperCase())
            .toList()
          ..sort();
        final signatureKey = signature.join('|');
        if (_windowsComMetadataPortSignature != signatureKey) {
          _windowsComMetadataPortSignature = signatureKey;
          _windowsComMetadataCache = const {};
          final refresh = _getWindowsPnpComEntityDetails().then((details) {
            if (_windowsComMetadataPortSignature == signatureKey) {
              _windowsComMetadataCache = details;
            }
          }).catchError((Object e) {
            debugPrint('⚠️ [串口] 后台刷新 Windows COM 元数据失败: $e');
          });
          _windowsComMetadataRefreshInFlight = refresh;
          unawaited(refresh.whenComplete(() {
            if (identical(_windowsComMetadataRefreshInFlight, refresh)) {
              _windowsComMetadataRefreshInFlight = null;
            }
          }));
        }
        final pendingRefresh = _windowsComMetadataRefreshInFlight;
        if (pendingRefresh != null) {
          try {
            await pendingRefresh.timeout(const Duration(milliseconds: 2500));
          } catch (_) {
            // 超时/失败：继续用当前缓存（可能为空）兜底，不阻塞连接页
          }
        }
      }

      final List<Map<String, dynamic>> devices = [];

      // 先按Port名逐个加入并回调，让界面边刷新边出现（Windows 上不先等 PowerShell 取描述）
      for (var portName in uniquePorts) {
        try {
          final meta = _readSerialPortMetadata(portName);
          final device = <String, dynamic>{
            'name': portName,
            'deviceName': portName,
            'vendorId': meta.vendorId,
            'productId': meta.productId,
            'description': meta.description,
            'manufacturer': meta.manufacturer,
            'manufacturerName': meta.manufacturer,
            'productName': meta.productName,
            'type': meta.isBluetooth ? '蓝牙' : 'USB',
          };
          if (meta.serialNumber.isNotEmpty) {
            device['serialNumber'] = meta.serialNumber;
          }
          devices.add(device);
          onDeviceFound?.call(device);
          await Future.delayed(Duration.zero);
          debugPrint('✅ [串口] 添加串口设备: $portName (${meta.description})');
        } catch (e) {
          debugPrint('⚠️ [串口] 无法访问串口 $portName: $e');
          final device = <String, dynamic>{
            'name': portName,
            'deviceName': portName,
            'vendorId': 0,
            'productId': 0,
            'description': '${portName}${AppText.ui(' (可能被占用)')}',
            'type': 'USB',
          };
          devices.add(device);
          onDeviceFound?.call(device);
          await Future.delayed(Duration.zero);
        }
      }

      // Windows：PnP 查询明显慢于 COM 枚举，只在端口集合变化时执行一次。
      // 自动连接服务每秒都会枚举；缓存可避免反复启动 PowerShell/WMI，
      // 同时仍能在设备插拔后立刻按新的端口集合刷新元数据。
      if (Platform.isWindows && uniquePorts.isNotEmpty) {
        try {
          final signature = uniquePorts
              .map((port) => _normalizeWindowsComPortName(port).toUpperCase())
              .toList()
            ..sort();
          final signatureKey = signature.join('|');
          if (_windowsComMetadataPortSignature != signatureKey) {
            _windowsComMetadataPortSignature = signatureKey;
            _windowsComMetadataCache = const {};
            final refresh = _getWindowsPnpComEntityDetails().then((details) {
              if (_windowsComMetadataPortSignature == signatureKey) {
                _windowsComMetadataCache = details;
              }
            }).catchError((Object e) {
              debugPrint('⚠️ [串口] 后台刷新 Windows COM 元数据失败: $e');
            });
            _windowsComMetadataRefreshInFlight = refresh;
            unawaited(refresh.whenComplete(() {
              if (identical(_windowsComMetadataRefreshInFlight, refresh)) {
                _windowsComMetadataRefreshInFlight = null;
              }
            }));
          }
          final pnpDetails = _windowsComMetadataCache;
          for (var i = 0; i < devices.length; i++) {
            final portName = devices[i]['name'] as String? ?? '';
            final comKey = _normalizeWindowsComPortName(portName).toUpperCase();
            final pnp =
                pnpDetails[comKey] ?? pnpDetails[portName.toUpperCase()];
            final deviceDescription = pnp?['description']?.toString() ?? '';
            final description =
                deviceDescription.isNotEmpty ? deviceDescription : portName;
            final descLower = deviceDescription.toLowerCase();
            final portType = (descLower.contains('bluetooth') ||
                    descLower.contains('蓝牙') ||
                    descLower.contains('bt ') ||
                    descLower.contains('bt-'))
                ? AppText.ui('蓝牙')
                : 'USB';
            devices[i]['description'] = description;
            devices[i]['type'] = portType;
            if (pnp != null) {
              if ((pnp['vendorId'] as int? ?? 0) > 0) {
                devices[i]['vendorId'] = pnp['vendorId'];
              }
              if ((pnp['productId'] as int? ?? 0) > 0) {
                devices[i]['productId'] = pnp['productId'];
              }
              final serial = pnp['serialNumber']?.toString() ?? '';
              if (serial.isNotEmpty) {
                devices[i]['serialNumber'] = serial;
              }
              final pnpDesc = pnp['description']?.toString() ?? '';
              if (pnpDesc.isNotEmpty) {
                final currentDesc = devices[i]['description']?.toString() ?? '';
                if (currentDesc == portName ||
                    _shouldPreferWindowsPnpUsbDescription(
                        currentDesc, pnpDesc)) {
                  devices[i]['description'] = pnpDesc;
                }
              }
            }
            if (portType == '蓝牙') {
              debugPrint('🔵 [串口] 检测到蓝牙串口: $portName - $deviceDescription');
            }
          }
        } catch (e) {
          debugPrint('⚠️ [串口] 获取WindowsPort描述信息失败: $e');
        }
      }

      debugPrint('✅ [串口] 返回 ${devices.length} 个串口设备');
      return devices;
    } catch (e, stackTrace) {
      debugPrint('❌ [串口] 获取串口设备列表错误: $e');
      debugPrint('堆栈: $stackTrace');
      return [];
    }
  }

  /// Windows PnP：从 Win32_PnPEntity 解析 COM 口描述、VID/PID、序列号。
  Future<Map<String, Map<String, dynamic>>>
      _getWindowsPnpComEntityDetails() async {
    final Map<String, Map<String, dynamic>> details = {};
    try {
      final result = await Process.run(
        'powershell',
        [
          '-NoProfile',
          '-Command',
          r"Get-CimInstance Win32_PnPEntity | Where-Object { $_.Name -match '\(COM\d+\)' } | Select-Object Name, HardwareID, PNPDeviceID | ConvertTo-Json -Compress",
        ],
      );
      if (result.exitCode != 0) return details;

      final output = result.stdout.toString().trim();
      if (output.isEmpty) return details;

      final decoded = jsonDecode(output);
      final List<dynamic> items;
      if (decoded is List) {
        items = decoded;
      } else if (decoded is Map) {
        items = [decoded];
      } else {
        return details;
      }

      final comRe = RegExp(r'\((COM\d+)\)\s*$', caseSensitive: false);
      for (final item in items) {
        if (item is! Map) continue;
        final name = item['Name']?.toString() ?? '';
        if (name.isEmpty) continue;
        final comMatch = comRe.firstMatch(name.trim());
        if (comMatch == null) continue;
        final comKey = comMatch.group(1)!.toUpperCase();

        final hardwareIds = _coerceStringList(item['HardwareID']);
        final pnpDeviceId = item['PNPDeviceID']?.toString() ?? '';
        final vidPid = _parseVidPidFromHardwareIds([
          ...hardwareIds,
          pnpDeviceId,
        ]);

        details[comKey] = {
          'description': name,
          'vendorId': vidPid.$1,
          'productId': vidPid.$2,
          'serialNumber': _parseSerialFromPnpDeviceId(pnpDeviceId),
        };
      }
    } catch (e) {
      debugPrint('⚠️ [串口] 查询 Win32_PnPEntity 失败: $e');
    }
    return details;
  }

  /// 读取端口的 VID/PID/友好名，判定它是飞控 CDC 还是 USB-UART 桥。
  ///
  /// Windows 走 PnP（`Win32_PnPEntity`，带缓存）；macOS/Linux 走 libserialport
  /// 的 `sp_get_port_usb_vid_pid`。两者都拿不到时返回 unknown，由上层按
  /// 波特率保守处理。
  Future<UsbPortKind> _resolveUsbPortKind(String portName) async {
    var vendorId = 0;
    var productId = 0;
    var description = '';

    if (Platform.isWindows) {
      final key = _normalizeWindowsComPortName(portName).toUpperCase();
      var meta = _windowsComMetadataCache[key];
      if (meta == null) {
        // 缓存只在“端口集合变化”时刷新；用户直接从历史记录连接时可能
        // 一次都没枚举过设备列表，这里按需补一次。
        final details = await _getWindowsPnpComEntityDetails();
        if (details.isNotEmpty) {
          _windowsComMetadataCache = {
            ..._windowsComMetadataCache,
            ...details,
          };
        }
        meta = details[key];
      }
      if (meta != null) {
        vendorId = meta['vendorId'] as int? ?? 0;
        productId = meta['productId'] as int? ?? 0;
        description = meta['description']?.toString() ?? '';
      }
    } else {
      final meta = _readSerialPortMetadata(portName);
      vendorId = meta.vendorId;
      productId = meta.productId;
      description = meta.description;
    }

    return UsbPortClassifier.classify(
      vendorId: vendorId,
      productId: productId,
      description: description,
    );
  }

  /// 连接后异步确认端口类型；结果变化时通知上层重算流率。
  ///
  /// 不阻塞连接：PnP 查询通常 200ms~2s，而打开串口只需要几十毫秒。
  /// 期间上层按 unknown（波特率兜底）先跑，确认后再升级/降级。
  Future<void> _classifyUsbPort(String portName) async {
    try {
      final kind = await _resolveUsbPortKind(portName);
      if (_currentType != ConnectionType.usb) return;
      // 查询期间用户可能已经换到别的口。
      if (_usbPortKey(_usbDeviceName) != _usbPortKey(portName)) return;
      if (kind == _usbPortKind) return;

      final previous = _usbPortKind;
      _usbPortKind = kind;
      debugPrint('🔍 [USB类型] $portName：${UsbPortClassifier.labelOf(previous)}'
          ' → ${UsbPortClassifier.labelOf(kind)}');
      onUsbPortKindChanged?.call();
    } catch (e) {
      debugPrint('⚠️ [USB类型] 判定 $portName 失败: $e');
    }
  }

  bool _shouldPreferWindowsPnpUsbDescription(
      String currentDesc, String pnpDesc) {
    final cur = currentDesc.trim();
    final pnp = pnpDesc.trim();
    if (pnp.isEmpty) return false;
    if (cur.isEmpty) return true;
    final aetRe = RegExp(r'\bAET[- ]?[A-Za-z0-9]', caseSensitive: false);
    if (aetRe.hasMatch(pnp) && !aetRe.hasMatch(cur)) return true;
    return pnp.length > cur.length;
  }

  List<String> _coerceStringList(dynamic raw) {
    if (raw is List) {
      return raw.map((e) => e.toString()).toList();
    }
    if (raw is String && raw.isNotEmpty) {
      return [raw];
    }
    return const [];
  }

  (int, int) _parseVidPidFromHardwareIds(List<String> hardwareIds) =>
      UsbPortClassifier.vidPidFromHardwareIds(hardwareIds);

  String _parseSerialFromPnpDeviceId(String pnpDeviceId) {
    if (pnpDeviceId.isEmpty) return '';
    final parts = pnpDeviceId.split('\\');
    if (parts.length < 3) return '';
    final tail = parts.last;
    if (tail.contains('&')) return '';
    return tail;
  }

  // 获取经典蓝牙设备列表
  Future<List<Map<String, dynamic>>> getClassicBluetoothDevices() async {
    try {
      // Linux平台：使用bluetoothctl命令获取已配对设备
      if (Platform.isLinux) {
        return await _getLinuxPairedDevices();
      }

      // Windows和Android平台：使用MethodChannel
      final result =
          await _classicBtChannel.invokeMethod<List>('getPairedDevices');
      if (result != null) {
        // 安全地转换类型，避免类型错误
        final List<Map<String, dynamic>> devices = [];
        for (var item in result) {
          if (item is Map) {
            devices.add(Map<String, dynamic>.from(item));
          }
        }
        return devices;
      }
      return [];
    } catch (e) {
      debugPrint('获取经典蓝牙设备列表错误: $e');
      return [];
    }
  }

  // Linux平台：获取已配对设备（使用bluetoothctl）
  Future<List<Map<String, dynamic>>> _getLinuxPairedDevices() async {
    try {
      final result = await Process.run('bluetoothctl', ['devices']);
      if (result.exitCode == 0) {
        final List<Map<String, dynamic>> devices = [];
        final lines = result.stdout.toString().split('\n');
        for (var line in lines) {
          line = line.trim();
          if (line.startsWith('Device ')) {
            final parts = line.substring(7).split(' ');
            if (parts.length >= 2) {
              final address = parts[0];
              final name = parts.sublist(1).join(' ');
              devices.add({
                'name': name,
                'address': address,
                'type': 'Classic',
              });
            }
          }
        }
        return devices;
      }
      return [];
    } catch (e) {
      debugPrint('Linux获取已配对设备错误: $e');
      return [];
    }
  }

  // 获取经典蓝牙channel（用于直接调用）
  MethodChannel get getClassicBtChannel => _classicBtChannel;

  // 扫描经典蓝牙设备
  Future<void> startClassicBluetoothScan() async {
    try {
      // Linux平台：使用bluetoothctl命令扫描
      if (Platform.isLinux) {
        await _startLinuxBluetoothScan();
        return;
      }

      // Windows和Android平台：使用MethodChannel
      await _classicBtChannel.invokeMethod('startScan');
    } catch (e) {
      debugPrint('开始经典蓝牙扫描错误: $e');
    }
  }

  // 停止经典蓝牙扫描
  Future<void> stopClassicBluetoothScan() async {
    try {
      // Linux平台：使用bluetoothctl命令停止扫描
      if (Platform.isLinux) {
        await _stopLinuxBluetoothScan();
        return;
      }

      // Windows和Android平台：使用MethodChannel
      await _classicBtChannel.invokeMethod('stopScan');
    } catch (e) {
      debugPrint('停止经典蓝牙扫描错误: $e');
    }
  }

  // Linux平台：开始蓝牙扫描（使用bluetoothctl）
  Future<void> _startLinuxBluetoothScan() async {
    try {
      // 启动扫描
      await Process.run('bluetoothctl', ['scan', 'on']);
      debugPrint('✅ [Linux蓝牙] 开始扫描');
    } catch (e) {
      debugPrint('❌ [Linux蓝牙] 开始扫描失败: $e');
    }
  }

  // Linux平台：停止蓝牙扫描（使用bluetoothctl）
  Future<void> _stopLinuxBluetoothScan() async {
    try {
      await Process.run('bluetoothctl', ['scan', 'off']);
      debugPrint('✅ [Linux蓝牙] 停止扫描');
    } catch (e) {
      debugPrint('❌ [Linux蓝牙] 停止扫描失败: $e');
    }
  }

  // Linux平台：连接蓝牙设备（使用rfcomm和bluetoothctl）
  Future<bool> _connectLinuxBluetooth(String deviceAddress) async {
    try {
      // 1. 先配对设备（如果未配对）
      final pairResult =
          await Process.run('bluetoothctl', ['pair', deviceAddress]);
      if (pairResult.exitCode != 0) {
        // 如果配对失败，检查是否已配对
        final infoResult =
            await Process.run('bluetoothctl', ['info', deviceAddress]);
        if (infoResult.exitCode != 0 ||
            !infoResult.stdout.toString().contains('Paired: yes')) {
          debugPrint('❌ [Linux蓝牙] 配对失败: ${pairResult.stderr}');
          return false;
        }
        debugPrint('✅ [Linux蓝牙] 设备已配对');
      } else {
        debugPrint('✅ [Linux蓝牙] 配对成功');
      }

      // 2. 信任设备
      await Process.run('bluetoothctl', ['trust', deviceAddress]);

      // 3. 连接设备（使用rfcomm）
      // 注意：Linux的SPP连接通常需要先通过bluetoothctl连接，然后使用rfcomm
      // 这里简化处理，使用bluetoothctl connect
      final connectResult =
          await Process.run('bluetoothctl', ['connect', deviceAddress]);
      if (connectResult.exitCode != 0) {
        debugPrint('❌ [Linux蓝牙] 连接失败: ${connectResult.stderr}');
        return false;
      }

      debugPrint('✅ [Linux蓝牙] Connection successful');

      // 注意：Linux平台的SPP数据通信需要使用rfcomm或socket
      // 这里简化处理，实际Apply中可能需要使用原生插件或socket连接
      // 暂时返回成功，实际数据通信需要额外实现

      return true;
    } catch (e) {
      debugPrint('❌ [Linux蓝牙] 连接异常: $e');
      return false;
    }
  }


  // 发送数据
  /// 向指定载具发送数据（多设备：vehicleId 为 null 或 Primary 时走主连接，否则发往该次要链路）
  Future<bool> sendDataToVehicle(List<int> data,
      {String? vehicleId,
        bool fromAm32Session = false}) async {
    if (vehicleId != null &&
        (_secondaryTcp.containsKey(vehicleId) ||
            _secondaryUdp.containsKey(vehicleId) ||
            _secondarySerial.containsKey(vehicleId))) {
      try {
        return _writeSecondary(vehicleId, data);
      } catch (e) {
        debugPrint('多设备: 向 $vehicleId 发送失败: $e');
        return false;
      }
    }
    return sendData(
      data,
      fromAm32Session: fromAm32Session,
    );
  }

  /// iOS/macOS 的 CoreBluetooth 不允许一次 writeWithoutResponse 超过 MTU-3。
  /// Android 可以协商到 512，仍走整帧写入。
  bool get _usesDarwinBleWrite => Platform.isIOS || Platform.isMacOS;

  /// 当前 BLE 链路协商到的 MTU（未连接/未协商时返回 23）。
  ///
  /// 注意：23 是 BLE 规范下限，也是「拿不到真实值」时的兜底，**不代表协商结果**。
  /// 需要区分「测得的值」与「不知道」时用 [bleMeasuredMtu]。
  int get bluetoothMtu => _bluetoothDevice?.mtuNow ?? 23;

  /// 可信的协商 MTU；null = 这条链路报不出可信值。
  ///
  /// - Android / iOS / macOS：插件通过 `OnMtuChanged` 回报，未回报前
  ///   `mtuNow` 恒为 23（规范下限），按「未知」处理；
  /// - Windows：走自研 win_ble（WinRT），没有 `_bluetoothDevice`，
  ///   也就没有 MTU 上报 —— 同样按「未知」处理。
  ///
  /// 参数整包策略拿它做「是否收窄读块」的输入：null 时按已验证的 48 字节走，
  /// 不再像旧代码那样拿 23 当真实值把整包通道整条挡死。
  int? get bleMeasuredMtu {
    final mtu = _bluetoothDevice?.mtuNow;
    // < 35 说明还停在下限兜底值上（插件未上报 / 刚连上还没收到 MTU 事件），
    // 视为未知。这里只判断「值可不可信」，不判断容量 —— 一帧能装多少数据
    // 由 ParamPckPolicy.perFrameOverhead（27）单独算。
    if (mtu == null || mtu < 35) return null;
    return mtu;
  }

  /// 当前 BLE 设备名（用于按机型做策略记忆，如"整包下载是否可用"）。
  String? get bluetoothDeviceName {
    final name = _bluetoothDevice?.platformName?.trim();
    if (name != null && name.isNotEmpty) return name;
    return null;
  }

  /// CoreBluetooth `maximumWriteValueLength(withoutResponse)`，未协商时为 20。
  int _darwinBleChunkSize() {
    final mtu = _bluetoothDevice?.mtuNow ?? 23;
    final payload = mtu - 3;
    if (payload < 20) return 20;
    return payload;
  }

  /// flutter_blue_plus 写入。iOS/macOS 超长帧按 MTU 切开，飞控 UART 按字节流重组。
  Future<bool> _writeFlutterBluePayload(List<int> data) async {
    final characteristic = _writeCharacteristic;
    if (characteristic == null) return false;
    final withoutResponse = characteristic.properties.writeWithoutResponse;
    final withResponse = characteristic.properties.write;
    if (!withoutResponse && !withResponse) {
      debugPrint(
        '❌ [ConnectionService] BLE 特征值不支持写入: ${characteristic.uuid} '
        '(write=$withResponse, writeWithoutResponse=$withoutResponse)',
      );
      return false;
    }
    if (_usesDarwinBleWrite) {
      return _writeDarwinBleChunked(
        characteristic,
        data,
        withoutResponse: withoutResponse,
      );
    }
    try {
      await characteristic.write(data, withoutResponse: withoutResponse);
      return true;
    } catch (e) {
      debugPrint('❌ [ConnectionService] BLE发送失败: $e');
      return false;
    }
  }

  Future<bool> _writeDarwinBleChunked(
    BluetoothCharacteristic characteristic,
    List<int> data, {
    required bool withoutResponse,
    int? chunkSize,
  }) async {
    final chunk = chunkSize ?? _darwinBleChunkSize();
    if (data.length > chunk && chunkSize == null) {
      debugPrint(
        '📤 [Darwin BLE] 分包写入 ${data.length} 字节, chunk=$chunk, '
        'mtu=${_bluetoothDevice?.mtuNow ?? 23}',
      );
    }
    for (var offset = 0; offset < data.length;) {
      final end = offset + chunk < data.length ? offset + chunk : data.length;
      final result = await _writeDarwinBleOnce(
        characteristic,
        data.sublist(offset, end),
        withoutResponse: withoutResponse,
      );
      switch (result) {
        case _DarwinBleWriteResult.ok:
          break;
        case _DarwinBleWriteResult.tooLong:
          // 只有「真的超过 MTU」才值得缩包重发；链路忙缩包没用。
          if (chunk > 20) {
            debugPrint('⚠️ [Darwin BLE] chunk=$chunk 超出 MTU，剩余数据改用 20 字节');
            return _writeDarwinBleChunked(
              characteristic,
              data.sublist(offset),
              withoutResponse: withoutResponse,
              chunkSize: 20,
            );
          }
          return false;
        case _DarwinBleWriteResult.failed:
          return false;
      }
      offset = end;
    }
    return true;
  }

  /// iOS 写缓冲满时的退避序列（毫秒）。
  ///
  /// CoreBluetooth 的 `canSendWriteWithoutResponse` 变 false 只代表「这一
  /// 瞬间缓冲满」，不是帧坏了。以前只重试一次、固定 20ms，连续两次被拒
  /// 就把整帧判死 —— 对 FTP 来说是致命的：请求丢了飞控游标照样前进，
  /// `param.pck` 只能重开 session 从头下。
  static const List<int> _darwinWriteBackoffMs = <int>[10, 20, 40];

  Future<_DarwinBleWriteResult> _writeDarwinBleOnce(
    BluetoothCharacteristic characteristic,
    List<int> packet, {
    required bool withoutResponse,
  }) async {
    for (var attempt = 0; ; attempt++) {
      try {
        await characteristic.write(packet, withoutResponse: withoutResponse);
        return _DarwinBleWriteResult.ok;
      } catch (e) {
        final message = e.toString();
        if (message.contains('data longer than allowed')) {
          return _DarwinBleWriteResult.tooLong;
        }
        if (withoutResponse &&
            message.contains('canSendWriteWithoutResponse') &&
            attempt < _darwinWriteBackoffMs.length) {
          final waitMs = _darwinWriteBackoffMs[attempt];
          debugPrint(
            '⏳ [Darwin BLE] 写缓冲满，${waitMs}ms 后重试 '
            '(${attempt + 1}/${_darwinWriteBackoffMs.length})',
          );
          await Future<void>.delayed(Duration(milliseconds: waitMs));
          continue;
        }
        debugPrint('❌ [Darwin BLE] 写入失败: $e');
        return _DarwinBleWriteResult.failed;
      }
    }
  }

  Future<bool> sendData(List<int> data,
      {bool fromAm32Session = false}) async {
    if (_isAm32ExclusiveMode && !fromAm32Session) {
      return false;
    }
    // MSP 链路（INAV/Betaflight）绝不能收到非 MSP 的二进制帧。
    // 固件 `io/msp_serial.c:mspEvaluateNonMspData` 里有两个暗门：游离的
    // `#`(0x23) → 进 CLI；`reboot_character`（7.x/8.x 默认 'R'=0x52）→
    // 100ms 静默后重启进 bootloader。MAVLink 是二进制，payload 里很容易凑出
    // 这两个字节（实测 `MAV_CMD_ACCELCAL_VEHICLE_POS` 的 param1=163.0 就是
    // `00 00 23 43`）。一旦落进飞控，MSP 整条失联：顶栏没有版本、配置页全部
    // 「固件不支持/未读取」，断电重启才恢复 —— 现场会误判成"某版本固件不支持"。
    //
    // 两个窗口都要拦：
    //  1) 已确认 MSP：任何非 MSP 二进制帧都不许发；
    //  2) 协议尚未判定（USB/蓝牙串口刚打开的 2–3 秒）：MAVLink 帧同样不许发。
    //     MAVLink 识别靠**收**心跳，不需要我们主动发；而这段时间正好是
    //     ArduPilot 侧自动校准/高延迟遥测乱发命令的高发期。
    if (!_isAm32ExclusiveMode &&
        _isNonMspBinaryFrame(data)) {
      final first = data.first & 0xFF;
      final isMavlinkFrame = first == 0xFD || first == 0xFE;
      final unknownSerialLink = _detectedProtocol == ProtocolType.unknown &&
          (_currentType == ConnectionType.usb ||
              _currentType == ConnectionType.bluetooth);
      if (_detectedProtocol == ProtocolType.msp ||
          (isMavlinkFrame && unknownSerialLink)) {
        _mspNonBinaryDropped++;
        final now = DateTime.now();
        if (_lastMspNonBinaryDropAt == null ||
            now.difference(_lastMspNonBinaryDropAt!) >=
                const Duration(seconds: 2)) {
          _lastMspNonBinaryDropAt = now;
          debugPrint('🛑 [MSP链路] 已丢弃非 MSP 二进制帧 ${data.length}B '
              'first=0x${first.toRadixString(16).padLeft(2, '0')} '
              'proto=$_detectedProtocol（累计 $_mspNonBinaryDropped 次）：'
              'INAV 的 MSP 口收到 #/R 会进 CLI/DFU，收到 MAVLink 只会污染链路');
        }
        // 回 true：上层按"已发出"处理，不要重试刷屏。
        return true;
      }
    }
    // 多设备：当前选中次要载具时，发往该载具
    if (_currentVehicleId != null &&
        (_secondaryTcp.containsKey(_currentVehicleId) ||
            _secondaryUdp.containsKey(_currentVehicleId) ||
            _secondarySerial.containsKey(_currentVehicleId))) {
      try {
        return _writeSecondary(_currentVehicleId!, data);
      } catch (e) {
        debugPrint('多设备: 向 $_currentVehicleId 发送失败: $e');
        return false;
      }
    }
    // Primary connection
    // 只在校准命令时输出发送日志（通过检查数据是否包含COMMAND_LONG消息ID=76）
    final isCalibrationCommand = data.length >= 10 &&
        data[7] == 0x4C &&
        data[8] == 0x00 &&
        data[9] == 0x00; // Message ID 76 = 0x4C
    if (isCalibrationCommand) {
      debugPrint('📤 [ACCEL_CAL] [发送] sendData被调用: ${data.length} 字节');
      debugPrint(
          '📤 [ACCEL_CAL] [发送] 数据(hex): ${data.map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0')).join(' ')}');
      debugPrint(
          '📤 [ACCEL_CAL] [发送] 连接状态: isConnected=$isConnected, type=$_currentType');
    }
    // debugPrint('📤 [ConnectionService] sendData被调用: ${data.length} 字节');
    // debugPrint('📤 [ConnectionService] 数据(hex): ${data.map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0')).join(' ')}');
    // debugPrint('📤 [ConnectionService] 连接状态: isConnected=$isConnected, type=$_currentType');

    if (!isConnected) {
      // debugPrint('❌ [ConnectionService] 未连接，无法发送数据');
      return false;
    }

    try {
      switch (_currentType) {
        case ConnectionType.bluetooth:
          // 关键修复：Classic(Bluetooth SPP) 与 BLE 都属于 ConnectionType.bluetooth，
          // 但发送路径不同。必须优先走 SPP（classic_bluetooth channel），否则可能被残留的 Windows BLE 状态“抢走”，导致写入失败。
          if (_classicBtDeviceAddress != null) {
            // MISSION_COUNT(44)：支持 MAVLink 1.0(0xFE) 与 2.0(0xFD)
            final isMissionCount = data.isNotEmpty &&
                ((data[0] == 0xFE && data.length >= 6 && data[5] == 44) ||
                    (data[0] == 0xFD && data.length >= 10 && data[7] == 44));
            if (isMissionCount) {
              debugPrint(
                  '📤 [ConnectionService] 通过经典蓝牙发送MISSION_COUNT消息: ${data.length}字节');
              debugPrint(
                  '   数据(hex): ${data.take(12).map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0')).join(' ')}');
            }
            if (isCalibrationCommand) {
              debugPrint('📤 [ACCEL_CAL] [发送] 通过经典蓝牙发送数据');
            }

            try {
              final bool success;
              final result = await _classicBtChannel
                  .invokeMethod<bool>('write', {'data': data});
              success = result ?? true; // Android端可能未返回bool，默认视为成功
              if (!success) {
                debugPrint('❌ [ConnectionService] 经典蓝牙发送失败（平台返回false）');
              }
              if (isMissionCount) {
                debugPrint('✅ [ConnectionService] MISSION_COUNT发送结果: $success');
              }
              if (isCalibrationCommand) {
                debugPrint('✅ [ACCEL_CAL] [发送] 经典蓝牙发送结果: $success');
              }
              return success;
            } catch (e) {
              if (isMissionCount) {
                debugPrint('❌ [ConnectionService] 经典蓝牙发送MISSION_COUNT失败: $e');
              }
              return false;
            }
          }

          // Windows 平台 BLE 发送（仅当当前不是SPP连接时才走这里）
          if (Platform.isWindows &&
              _windowsBtService != null &&
              _windowsBtDeviceId != null) {
            try {
              if (kDebugMode) {
                debugPrint('📤 [Windows蓝牙] 准备发送数据: ${data.length} 字节');
                if (data.length <= 20) {
                  final dataHex = data
                      .map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0'))
                      .join(' ');
                  debugPrint('📤 [Windows蓝牙] 数据(hex): $dataHex');
                } else {
                  final preview = data
                      .take(20)
                      .map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0'))
                      .join(' ');
                  debugPrint('📤 [Windows蓝牙] 数据预览(前20字节): $preview');
                }
              }
              final success = await _windowsBtService!.writeData(data);
              if (kDebugMode) {
                if (success) {
                  debugPrint('✅ [Windows蓝牙] 数据发送成功');
                } else {
                  debugPrint('❌ [Windows蓝牙] 数据发送失败（返回false）');
                }
              }
              return success;
            } catch (e, stackTrace) {
              debugPrint('❌ [Windows蓝牙] 数据发送异常: $e');
              debugPrint('❌ [Windows蓝牙] 堆栈跟踪: $stackTrace');
              return false;
            }
          }

          // Android/iOS BLE（flutter_blue_plus 特征值写入）
          if (_writeCharacteristic != null) {
              // Android 整帧写。iOS/macOS 在 _writeFlutterBluePayload 里按 MTU 分包。
              return _writeFlutterBluePayload(data);
          }
          return false;
        case ConnectionType.tcp:
        case ConnectionType.dtuCloud:
        case ConnectionType.mavlinkRemote:
          if (_socket != null) {
            // debugPrint('📤 [ConnectionService] 通过TCP发送数据');
            _socket!.add(data);
            // debugPrint('✅ [ConnectionService] TCP数据已发送');
            return true;
          } else {
            // debugPrint('❌ [ConnectionService] TCP socket为空');
          }
          break;
        case ConnectionType.udp:
          if (_udpSocket != null &&
              _udpTargetAddress != null &&
              _udpTargetPort != null) {
            var sent = _udpSocket!.send(
              data,
              _udpTargetAddress!,
              _udpTargetPort!,
            );
            // Windows/高速率下 send 可能返回 0（发送缓冲满），不重试会被静默丢掉
            for (var i = 0; i < 8 && sent == 0; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 2));
              sent = _udpSocket!.send(
                data,
                _udpTargetAddress!,
                _udpTargetPort!,
              );
            }
            if (sent <= 0) {
              debugPrint(
                '❌ [UDP] send 失败 ($sent) → '
                '${_udpTargetAddress!.address}:$_udpTargetPort',
              );
              return false;
            }
            return true;
          } else {
            // debugPrint('❌ [ConnectionService] UDP socket或目标地址为空');
          }
          break;
        case ConnectionType.usb:
          // MISSION_COUNT(44)：支持 MAVLink 1.0(0xFE) 与 2.0(0xFD)
          final isMissionCount = data.isNotEmpty &&
              ((data[0] == 0xFE && data.length >= 6 && data[5] == 44) ||
                  (data[0] == 0xFD && data.length >= 10 && data[7] == 44));
          if (isMissionCount) {
            debugPrint(
                '📤 [ConnectionService] 通过USB串口发送MISSION_COUNT消息: ${data.length}字节');
            debugPrint(
                '   数据(hex): ${data.take(12).map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0')).join(' ')}');
          }
          try {
            // Windows 用原生桥接；Linux 用 flutter_libserialport
            if (supportsDesktopSerialUsb) {
              if (Platform.isWindows && _usbUseWinSerialBridge) {
                return await _enqueueWinSerialWrite(data);
              }
              if (_serialPort != null && _serialPort!.isOpen) {
                final bytesWritten =
                    _serialPort!.write(Uint8List.fromList(data));
                if (isMissionCount) {
                  debugPrint(
                      '✅ [ConnectionService] MISSION_COUNT消息已写入串口: $bytesWritten/${data.length} 字节');
                  if (bytesWritten != data.length) {
                    debugPrint('⚠️ [ConnectionService] 警告: 写入字节数不匹配，可能发送不完整');
                  }
                }
                return bytesWritten == data.length;
              } else {
                if (isMissionCount) {
                  debugPrint('❌ [ConnectionService] 串口未打开，无法发送MISSION_COUNT');
                }
                return false;
              }
            } else {
              // Android平台使用platform channel
              if (isMissionCount) {
                debugPrint(
                    '📤 [ConnectionService] 通过USB platform channel发送MISSION_COUNT消息: ${data.length}字节');
                debugPrint(
                    '   数据(hex): ${data.take(12).map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0')).join(' ')}');
              }
              try {
                final result =
                    await _usbChannel.invokeMethod('write', {'data': data});
                if (isMissionCount) {
                  debugPrint(
                      '✅ [ConnectionService] MISSION_COUNT消息已通过platform channel发送，平台返回: $result');
                }
                return true;
              } catch (e) {
                if (isMissionCount) {
                  debugPrint(
                      '❌ [ConnectionService] platform channel发送MISSION_COUNT失败: $e');
                }
                return false;
              }
            }
          } catch (e) {
            if (isMissionCount) {
              debugPrint('❌ [ConnectionService] USB串口发送MISSION_COUNT失败: $e');
            }
            return false;
          }
        case ConnectionType.bluetooth:
          // Windows 平台使用 Windows 蓝牙服务发送
          if (Platform.isWindows &&
              _windowsBtService != null &&
              _windowsBtDeviceId != null) {
            try {
              final success = await _windowsBtService!.writeData(data);
              return success;
            } catch (e) {
              debugPrint('❌ [ConnectionService] Windows蓝牙发送失败: $e');
              return false;
            }
          }
          // Android/iOS 平台使用 flutter_blue_plus
          if (_writeCharacteristic != null) {
            return _writeFlutterBluePayload(data);
          }
          return false;
        default:
          // debugPrint('❌ [ConnectionService] 未知连接类型: $_currentType');
          return false;
      }
    } catch (e, stackTrace) {
      // debugPrint('❌ [ConnectionService] 发送数据错误: $e');
      debugPrint('堆栈: $stackTrace');
      return false;
    }
    // debugPrint('❌ [ConnectionService] 发送数据failed: 未匹配到有效的发送路径');
    return false;
  }


  // 设置自动重连
  void setAutoReconnect(bool enabled) {
    _autoReconnect = enabled;
  }

  // 断开连接
  Future<void> disconnect(
      {bool silently = false, bool fastHandoff = false}) async {
    final wasUsb = _currentType == ConnectionType.usb;
    final nativeTimeout = fastHandoff
        ? const Duration(milliseconds: 250)
        : const Duration(seconds: 3);
    final channelTimeout = fastHandoff
        ? const Duration(milliseconds: 200)
        : const Duration(seconds: 2);
    // 记录断开连接的调用（用于诊断）
    debugPrint(
        '🔌 [断开连接] disconnect() 被调用 (silently=$silently, fastHandoff=$fastHandoff, currentType=$_currentType, status=$_status)');

    // 作废进行中的 USB 连接尝试，避免用户点「断开」时与 connectUsb 串行锁互相等待。
    _usbConnectCancelGeneration++;
    _usbAutoReconnectTimer?.cancel();
    _usbAutoReconnectTimer = null;
    _usbAutoReconnectInProgress = false;

    if (_status == ConnectionStatus.connected &&
        beforeDisconnect != null &&
        !fastHandoff) {
      try {
        await beforeDisconnect!().timeout(
          const Duration(seconds: 3),
          onTimeout: () {
            debugPrint('⚠️ [断开连接] beforeDisconnect 超时(3秒)，继续断开');
          },
        );
      } catch (e) {
        debugPrint('⚠️ [断开连接] beforeDisconnect 钩子失败: $e');
      }
    }

    // 关键：先让出事件循环，确保UI能完成"正在断开"渲染，避免disconnect中平台调用阻塞导致界面卡死
    await Future.delayed(Duration.zero);

    // 设置静默模式标志（在取消订阅之前设置，避免回调触发UI更新）
    bool wasSilentMode = _isSilentMode;
    if (silently) {
      _isSilentMode = true;
    }

    try {
      _usbInboundFlushTimer?.cancel();
      _usbInboundFlushTimer = null;
      _usbInboundBuffer = BytesBuilder(copy: false);

      // UDP 必须尽早释放：disconnect 会先把 status 置为 disconnected，
      // 若拖到末尾才 close，UI 超时后重连的新 socket 会被旧 teardown 误关导致“卡死”。
      if (_udpSocket != null ||
          _udpSubscription != null ||
          _udpServer != null ||
          _currentType == ConnectionType.udp) {
        try {
          await _withUdpLinkLock(() => _closeUdpLink(reason: 'disconnect_early'))
              .timeout(
            channelTimeout,
            onTimeout: () {
              debugPrint('⚠️ [UDP] 早期关闭超时，强制继续');
            },
          );
        } catch (e) {
          debugPrint('⚠️ [UDP] 早期关闭错误: $e');
        }
      }

      try {
        await stopMavlinkRemoteHost().timeout(
          fastHandoff
              ? const Duration(milliseconds: 300)
              : const Duration(seconds: 2),
          onTimeout: () {
            debugPrint('⚠️ [断开连接] stopMavlinkRemoteHost 超时，继续断开');
          },
        );
      } catch (e) {
        debugPrint('⚠️ [断开连接] stopMavlinkRemoteHost 失败: $e');
      }

      // 先取消所有订阅，避免在断开连接过程中有回调被触发。
      // Windows BLE 的 cancel 在底层 WinRT 清理未完成时会阻塞；修复底层句柄泄漏后
      // 应能较快完成，但仍给足 10s 窗口，避免强制置 null 导致原生回调/句柄残留。
      const subscriptionCancelTimeout = Duration(seconds: 10);
      try {
        await (_windowsBtStateSubscription?.cancel() ?? Future.value()).timeout(
          subscriptionCancelTimeout,
          onTimeout: () {
            debugPrint('⚠️ [断开连接] Windows蓝牙状态订阅取消超时');
            return null;
          },
        );
      } catch (e) {
        debugPrint('⚠️ [断开连接] 取消Windows蓝牙状态订阅失败: $e');
      } finally {
        _windowsBtStateSubscription = null;
      }

      try {
        await (_windowsBtDataSubscription?.cancel() ?? Future.value()).timeout(
          subscriptionCancelTimeout,
          onTimeout: () {
            debugPrint('⚠️ [断开连接] Windows蓝牙数据订阅取消超时');
            return null;
          },
        );
      } catch (e) {
        debugPrint('⚠️ [断开连接] 取消Windows蓝牙数据订阅失败: $e');
      } finally {
        _windowsBtDataSubscription = null;
      }

      // 取消经典蓝牙MethodChannel回调（通过设置null handler）
      try {
        _classicBtChannel.setMethodCallHandler(null);
      } catch (e) {
        debugPrint('⚠️ [断开连接] 取消经典蓝牙回调失败: $e');
      }

      // 清理BLE连接订阅（带超时）。给足时间完成原生 GATT 清理，避免句柄残留。
      try {
        await (_bluetoothSubscription?.cancel() ?? Future.value()).timeout(
          subscriptionCancelTimeout,
          onTimeout: () {
            debugPrint('⚠️ [断开连接] BLE主订阅取消超时');
            return null;
          },
        );
      } catch (e) {
        debugPrint('⚠️ [断开连接] 取消BLE主订阅失败: $e');
      } finally {
        _bluetoothSubscription = null;
      }
      // 断开时丢弃 BLE 小包聚合缓冲
      _bleInboundFlushTimer?.cancel();
      _bleInboundFlushTimer = null;
      _bleInboundBuffer = BytesBuilder(copy: false);
      if (_bluetoothSubscriptions != null) {
        for (var sub in _bluetoothSubscriptions!) {
          try {
            await sub.cancel().timeout(
                  subscriptionCancelTimeout,
                  onTimeout: () {
                    debugPrint('⚠️ [断开连接] BLE特征值订阅取消超时');
                    return null;
                  },
                );
          } catch (e) {
            debugPrint('⚠️ [断开连接] 取消BLE订阅失败: $e');
          }
        }
        _bluetoothSubscriptions = null;
      }

      // 现在可以安全地更新状态（因为所有订阅都已取消）
      // 注意：先保存当前连接类型，用于日志
      final oldType = _currentType;
      if (oldType == ConnectionType.dtuCloud) {
        DtuGpsService().stopPolling();
        _dtuRxPending.clear();
        _dtuCloudAssistActive = false;
        _dtuCloudAssistImei = null;
        unawaited(DtuPassthroughBridgeService.instance.stop());
        setDtuPassthroughBridgeActive(false);
      } else if (oldType == ConnectionType.mavlinkRemote) {
        _mavlinkRemoteGuestActive = false;
        _mavlinkRemoteGuestSessionId = null;
      } else if (oldType == ConnectionType.dtuLocator &&
          _dtuLocatorImeis.isEmpty) {
        DtuGpsService().stopPolling();
      }
      if (silently) {
        _setStatusSilently(ConnectionStatus.disconnected);
      } else {
        _setStatus(ConnectionStatus.disconnected);
      }
      _currentType = ConnectionType.none;
      _connectedOnce = false; // 重置连接状态
      setAm32ExclusiveMode(false);

      // 记录断开连接的详细信息（用于诊断）
      if (oldType != ConnectionType.none) {
        debugPrint('🔌 [断开连接] 连接类型从 $oldType 变为 none (silently=$silently)');
      }

      _stopConnectionMonitor();
      _stopBleFrequencyReport(); // 停止BLE频率报告

      // 清理SPP经典蓝牙连接（Windows/Android 均可能阻塞，添加超时）
      if (_classicBtDeviceAddress != null) {
        if (fastHandoff) {
          debugPrint('⚡ [SPP蓝牙] 远程切换：跳过平台断开');
          _clearClassicBluetoothLinkState();
        } else {
          try {
            await _classicBtChannel.invokeMethod('disconnect').timeout(
              nativeTimeout,
              onTimeout: () {
                debugPrint('⚠️ [SPP蓝牙] 断开超时，强制继续');
                return null;
              },
            );
            debugPrint('✅ [SPP蓝牙] 已断开连接');
          } catch (e) {
            debugPrint('⚠️ [SPP蓝牙] 断开连接失败: $e');
          }
          _clearClassicBluetoothLinkState();
        }
      }
      // flutter_blue_plus BLE 断开（Android/iOS，可能阻塞）
      // 先摘掉 connectionState 监听：主动断开时它也会发 disconnected，
      // 不能让它再走一遍「掉线 → 自动重连」。
      await _bluetoothConnStateSub?.cancel();
      _bluetoothConnStateSub = null;
      if (_bluetoothDevice != null) {
        if (fastHandoff) {
          _bluetoothDevice = null;
        } else {
          try {
            await _bluetoothDevice!.disconnect().timeout(
              nativeTimeout,
              onTimeout: () {
                debugPrint('⚠️ [BLE] 断开超时，强制继续');
                return null;
              },
            );
          } catch (e) {
            debugPrint('⚠️ [BLE] 断开连接失败: $e');
          }
          _bluetoothDevice = null;
        }
      }
      _bluetoothCharacteristic = null;
      _writeCharacteristic = null;
      _notifyCharacteristics = null;
      _bluetoothProtocolDetectors?.clear();
      _bluetoothProtocolDetectors = null;
      _bluetoothServiceSelected = false;
      _bluetoothTimeoutTimer?.cancel();
      _bluetoothTimeoutTimer = null;

      // 断开 Windows BLE 蓝牙（PlatformChannel 可能阻塞）
      if (Platform.isWindows &&
          _windowsBtService != null &&
          _windowsBtDeviceId != null) {
        if (fastHandoff) {
          _windowsBtDeviceId = null;
        } else {
          try {
            await _windowsBtService!.disconnectDevice().timeout(
              nativeTimeout,
              onTimeout: () {
                debugPrint('⚠️ [Windows BLE] 断开超时，强制继续');
                return null;
              },
            );
            _windowsBtDeviceId = null;
          } catch (e) {
            debugPrint('断开Windows蓝牙错误: $e');
          }
        }
      }

      // TCP/UDP/Socket 关闭（通常很快，但添加超时以防异常）
      try {
        await (_socket?.close() ?? Future.value()).timeout(
          channelTimeout,
          onTimeout: () {
            debugPrint('⚠️ [TCP] 关闭超时，强制继续');
            _socket = null;
            return null;
          },
        );
      } catch (e) {
        debugPrint('⚠️ [TCP] 关闭错误: $e');
      }
      _socket = null;

      // UDP 已在 disconnect 开头释放；此处仅兜底残留
      if (_udpSocket != null || _udpSubscription != null || _udpServer != null) {
        try {
          await _closeUdpLink(reason: 'disconnect_late').timeout(
            channelTimeout,
            onTimeout: () {
              debugPrint('⚠️ [UDP] 关闭超时，强制继续');
            },
          );
        } catch (e) {
          debugPrint('⚠️ [UDP] 关闭错误: $e');
        }
      }

      // Android：释放WiFi组播锁（PlatformChannel 可能阻塞）
      try {
        await _releaseAndroidWifiMulticastLockIfNeeded().timeout(
          const Duration(seconds: 2),
          onTimeout: () => null,
        );
      } catch (e) {
        debugPrint('⚠️ [WiFi] 释放组播锁错误: $e');
      }

      // 断开USB串口
      // 关键修复：不要只依赖 _usbDeviceName。某些异常路径下（如Port重启/读流结束）
      // 可能已进入 disconnected/error，但串口句柄仍残留，导致下次无法连接。
      // 关键修复：Windows上关闭COM口可能阻塞（USB拔出时驱动无响应），添加超时保护避免软件卡死
      try {
        if (supportsDesktopSerialUsb) {
          if (_serialPortReader != null ||
              _serialPort != null ||
              _usbUseWinSerialBridge) {
            debugPrint('🔌 [断开连接] 开始断开USB串口(桌面): $_usbDeviceName');
            await _releaseUsbSerialPort(reason: 'disconnect');
            debugPrint('✅ [断开连接] USB串口已关闭');
          }
        } else {
          if (_usbDeviceName != null) {
            debugPrint('🔌 [断开连接] 开始断开USB串口(iOS/Android): $_usbDeviceName');
            await _usbChannel.invokeMethod('disconnect').timeout(
              const Duration(seconds: 3),
              onTimeout: () {
                debugPrint('⚠️ [断开连接] Android USB断开超时，强制继续');
                return null;
              },
            );
          }
        }
      } catch (e) {
        debugPrint('⚠️ [断开连接] 断开USB串口错误: $e');
      }
      _usbDeviceName = null;
      _usbBaudrate = null;
      _usbProtocolVerified = false;
      // 端口类型不能跨连接复用：换一根线就是另一条链路。
      _usbPortKind = UsbPortKind.unknown;

      _reconnectTimer?.cancel();
      _reconnectTimer = null;

      _stopGcsMavlinkLinkWake();
      _stopUsbMspReprobe();
      _cancelBluetoothMspIdentify();
      _usbAutoReconnectTimer?.cancel();
      _usbAutoReconnectTimer = null;
      _usbAutoReconnectInProgress = false;
      _usbStreamFaultDebounce?.cancel();
      _usbStreamFaultDebounce = null;

      _dtuAutoReconnectTimer?.cancel();
      _dtuAutoReconnectTimer = null;
      _dtuAutoReconnectInProgress = false;

      _bluetoothAutoReconnectTimer?.cancel();
      _bluetoothAutoReconnectTimer = null;
      _bluetoothAutoReconnectInProgress = false;

      _protocolDetector?.clear();
      _protocolDetector = null;
      _mavlinkRecoveryScorer.reset();
      _mspActiveProbeConfirmed = false;
      _resetSharedMspClient();
      _detectedProtocol = ProtocolType.unknown;

      try {
        await (_dataStreamController?.close() ?? Future.value()).timeout(
          const Duration(seconds: 2),
          onTimeout: () {
            _dataStreamController = null;
            return null;
          },
        );
      } catch (e) {
        debugPrint('⚠️ [断开连接] 关闭数据流失败: $e');
      }
      _dataStreamController = null;

      if (!silently && wasUsb) {
        markUserManuallyDisconnectedUsb();
      }
    } finally {
      // 恢复静默模式标志
      _isSilentMode = wasSilentMode;
    }
  }

  /// 静默断开连接，不触发UI更新（用于dispose时）
  Future<void> disconnectSilently() async {
    return disconnect(silently: true);
  }
}

/// 在独立 isolate 中枚举串口，避免 Windows 上 libserialport 同步扫描阻塞 UI（与语音识别等同开时易触发「未响应」）。
List<String> _agcListAvailableSerialPortsInIsolate() =>
    SerialPort.availablePorts;

/// 后台枚举串口；失败时重试 isolate，不在主线程调用 [SerialPort.availablePorts]。
Future<List<String>> _listSerialPortsInBackgroundIsolate(
    {int maxAttempts = 3}) async {
  for (var attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      return await Isolate.run(_agcListAvailableSerialPortsInIsolate);
    } catch (e, st) {
      debugPrint('⚠️ [串口] isolate 枚举失败 ($attempt/$maxAttempts): $e');
      if (attempt >= maxAttempts) {
        debugPrint('$st');
        return const [];
      }
      await Future<void>.delayed(Duration(milliseconds: 100 * attempt));
    }
  }
  return const [];
}

class _SerialPortMetadata {
  const _SerialPortMetadata({
    required this.description,
    this.manufacturer = '',
    this.productName = '',
    this.vendorId = 0,
    this.productId = 0,
    this.serialNumber = '',
    this.isBluetooth = false,
  });

  final String description;
  final String manufacturer;
  final String productName;
  final int vendorId;
  final int productId;
  final String serialNumber;
  final bool isBluetooth;
}
