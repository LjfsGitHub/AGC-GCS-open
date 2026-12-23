import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'dart:typed_data';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'dart:async';
import 'dart:io';
import '../providers/telemetry_provider.dart';
import '../services/connection_service.dart'
    show
        ConnectionService,
        ConnectionType,
        ConnectionStatus,
        ProtocolType,
        SecondaryLinkKind,
        VehicleConnectionInfo;
import '../services/storage_service.dart';
import '../services/rc_input_auto_start_service.dart';
import '../services/dtu_cloud_api_service.dart';
import '../utils/platform_io_usb.dart';
import '../services/usb/usb_auto_connect_service.dart';
import '../services/windows_bluetooth_service.dart';
import '../utils/performance_monitor.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:device_info_plus/device_info_plus.dart';
import '../config/app_theme.dart';
import '../config/app_performance_hints.dart';
import '../config/app_breakpoints.dart';
import '../theme/agc_tokens.dart';
import '../widgets/ble/ble_ui.dart';
import '../widgets/agc/agc.dart';
import 'device_detail_screen.dart';
import '../providers/dtu_tracking_provider.dart';
import 'dtu_imei_binding_screen.dart';
import '../widgets/dtu/dtu_connection_settings_panel.dart';
import 'dtu_remote_assist_screen.dart';
import '../services/rid_ble_scan_service.dart';
import '../services/rid_nearby_scan_controller.dart';
import '../utils/app_text.dart';
import '../utils/bluetooth_link_type.dart';
import '../utils/bluetooth_device_filter.dart';
import '../utils/usb_port_priority.dart';

/// 连接设置界面，完全按照参考Android项目的样式实现
class ConnectionSettingsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  /// 已嵌入地面站时：关闭设备详情与连接面板，回到当前地图遥测界面。
  final VoidCallback? onOpenTelemetry;
  final ({String displayName, String deviceId})? initialOpenDeviceDetail;

  const ConnectionSettingsScreen({
    super.key,
    this.onBack,
    this.onOpenTelemetry,
    this.initialOpenDeviceDetail,
  });

  @override
  State<ConnectionSettingsScreen> createState() =>
      _ConnectionSettingsScreenState();
}

enum _ConnectionPaneMode {
  list,
  bluetooth,
  serial,
  elrsBackpack,
  tcp,
  udp,
  dtu,
  remote,
}

enum _SavedLinkType {
  bluetooth,
  usb,
  tcp,
  udp,
  dtu,
  remote,
}

class _ConnectionSettingsScreenState extends State<ConnectionSettingsScreen> {
  static const String _elrsBackpackDeviceId = 'ELRS_BACKPACK:UDP:14550';
  static const String _elrsBackpackDisplayName = 'ELRS Backpack';
  static const int _elrsBackpackUdpPort = 14550;
  bool _lastUdpConnectWasElrsBackpack = false;

  /// 本会话是否已跑过连接页 bootstrap（用于冷启动首次进入时加大错峰）。
  static bool _sessionBootstrapDone = false;

  /// Android SDK 缓存，避免多次 [DeviceInfoPlugin] 查询阻塞首进。
  static int? _cachedAndroidSdkInt;

  final ConnectionService _connectionService = ConnectionService();
  final StorageService _storageService = StorageService();
  final TextEditingController _tcpHostController =
      TextEditingController(text: '192.168.1.1');
  final TextEditingController _tcpPortController =
      TextEditingController(text: '14550');
  final TextEditingController _udpHostController =
      TextEditingController(text: '192.168.1.1');
  final TextEditingController _udpPortController =
      TextEditingController(text: '14550');

  bool _isUdpServerMode = true;
  bool _isBluetoothSearching = false;
  bool _isBluetoothDeviceListVisible = false;
  bool _isBluetoothListEnabled = true; // 控制蓝牙列表是否可点击
  /// 蓝牙弹窗：卡片区只展示 AET 飞控；点「搜索其他设备」才切到全量列表
  bool _bluetoothPreferCardMode = true;
  Timer? _bluetoothUiRefreshTimer;

  /// 扫描窗口等待（可提前唤醒）。旧实现是 `await Future.delayed(10s)`，
  /// 期间点设备、点"停止扫描"都要等满 10 秒才生效。
  Completer<void>? _scanWindowCompleter;

  Future<void> _waitScanWindow(Duration duration) async {
    _scanWindowCompleter?.complete();
    final completer = Completer<void>();
    _scanWindowCompleter = completer;
    final timer = Timer(duration, () {
      if (!completer.isCompleted) completer.complete();
    });
    try {
      await completer.future;
    } finally {
      timer.cancel();
      if (identical(_scanWindowCompleter, completer)) {
        _scanWindowCompleter = null;
      }
    }
  }

  /// 让正在等待的扫描窗口立即结束（点设备连接、手动停止、页面销毁时调用）。
  void _requestStopBluetoothScanWindow() {
    final completer = _scanWindowCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  /// 本次蓝牙扫描会话内主动发现的设备 id（不含仅来自已配对列表的条目）
  final Set<String> _currentBluetoothScanDiscoveredIds = {};

  /// 系统层面（BluetoothProfile.GATT）已连接的 BLE 设备 id。
  /// 这些设备的 ACL 链路已存在，直接 connect 通常 100~300ms，不用扫。
  final Set<String> _systemConnectedBleIds = {};
  final List<BluetoothDevice> _bluetoothDevices = [];
  final List<WindowsBleDevice> _windowsBtDevices = []; // Windows 平台设备列表
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<WindowsBleDevice>? _windowsBtScanSubscription;

  // USB串口相关
  List<Map<String, dynamic>> _usbDevices = [];
  String? _selectedUsbDevice;

  /// 用户本次在端口下拉里手动选过口：只要求该口还在列表里就尊重选择，
  /// 不再被「只保留飞控/CDC 档」的默认选中规则覆盖（数传桥/开发板也能手动连）。
  bool _usbPortUserSelected = false;
  int _usbBaudrate = 57600;
  bool _isUsbRefreshing = false;
  bool _isSerialConnecting = false; // 控制串口连接按钮是否可点击
  Future<void>? _serialRefreshInFlight;
  int _serialRefreshGeneration = 0;
  Timer? _serialDeviceAutoRefreshTimer;

  /// USB 串口连接时可选的 DTR/RTS 脉冲（用于复位飞控）。
  bool _usbSerialResetOnConnect = false;
  bool _usbAutoConnect = true;
  bool _autoConnectUdpListen = false;

  // TCP/UDP连接状态
  bool _isTcpConnecting = false; // 控制TCP连接按钮是否可点击
  bool _isUdpConnecting = false; // 控制UDP连接按钮是否可点击

  // 经典蓝牙相关（已合并到统一列表）
  List<Map<String, dynamic>> _classicBtDevices = [];
  bool _isClassicBtScanning = false;

  // 正在断开连接（避免断开时 UI 卡死导致用户重复点击）
  bool _isDisconnecting = false;

  /// 左侧「已连接设备」列表（持久化：打开时从本地加载）
  List<Map<String, String>> _previouslyConnectedDevices = [];

  /// 左侧设备列表缓存，避免每次 build 重算合并逻辑。
  List<Map<String, String>>? _leftPanelDevicesCache;
  Object? _leftPanelDevicesCacheKey;

  /// 本会话内用户手动隐藏的设备 id（仅来自扫描、未持久化的设备删除后隐藏）
  final Set<String> _hiddenDeviceIds = {};

  /// 蓝牙「连接成功 + 协议确认」保存任务的去重键（id|linkType）。
  /// 同一连接可能被「连接按钮回调」和「connectionUiEpoch 监听」同时触发，
  /// 只允许一个任务等待协议确认后落盘。
  final Set<String> _verifiedDeviceSaveKeys = {};

  /// 系统已配对经典蓝牙地址(大写) → 友好名；打开页面时静默拉取，无需点「搜索」即可刷新左侧卡片型号与动图。
  final Map<String, String> _classicPairedNameByMacUpper = {};

  /// 长按时的位置，用于在长按结束时显示上下文菜单
  Offset? _lastDeviceCardContextMenuPosition;

  /// 设备备注名（id -> 用户自定义备注，仅改显示名不改实际设备名）
  Map<String, String> _deviceAliases = {};
  _ConnectionPaneMode _paneMode = _ConnectionPaneMode.list;
  final ValueNotifier<String?> _connectingDeviceNotifier =
      ValueNotifier<String?>(null);

  /// 卡片转圈的独立兜底：连接函数若因 GATT / 配对回调不返回而永久挂起，
  /// finally 永远不会执行，卡片就会一直转圈。这里用独立 Timer 强制复位。
  Timer? _connectingCardGuardTimer;

  /// 嵌入地面站全屏层时，在面板内展示设备详情（避免 Navigator.push 被遮挡）。
  ({
    String displayName,
    String id,
    String connectionDesc
  })? _embeddedDeviceDetail;

  /// 远程协助连接成功后自动打开设备详情（每会话仅一次）。
  String? _lastAutoOpenedRemoteDeviceId;

  /// 已处理「连接成功 → 设备详情」的 [ConnectionService.connectionUiEpoch] 序号。
  int _deviceDetailHandledConnectionEpoch = -1;

  /// 防止手动连接与自动监听重复打开设备详情（取最后一次 schedule 生效）。
  int _deviceDetailOpenGeneration = 0;

  /// 本页发起的连接流程会自行 schedule 详情页，监听需跳过以免重复 push。
  int _manualDeviceDetailOpenDepth = 0;

  bool get _manualDeviceDetailOpenInProgress =>
      _manualDeviceDetailOpenDepth > 0;

  void _beginManualDeviceDetailOpen() {
    _manualDeviceDetailOpenDepth++;
  }

  void _endManualDeviceDetailOpen() {
    if (_manualDeviceDetailOpenDepth > 0) {
      _manualDeviceDetailOpenDepth--;
    }
  }

  /// 桌面端连接方式弹窗的 setState；父页面 setState 时需同步刷新弹窗内容。
  StateSetter? _connectionDialogSetState;
  StreamSubscription<BluetoothAdapterState>? _adapterStateSubscription;
  _ConnectionPaneMode? _activeConnectionDialogMode;

  /// Android / Windows / macOS 支持经典蓝牙 SPP（macOS 需在系统设置中先配对）。
  bool get _supportsClassicBluetooth =>
      Platform.isAndroid || Platform.isWindows || Platform.isMacOS;

  /// 左侧展示用的合并列表：持久化设备 + 本次搜索到的蓝牙（名称匹配关键词）+ 安卓端 USB 设备（名称匹配我们图片型号时展示在卡片中）
  /// 若同一设备既在持久化列表又在本次扫描中，优先用本次扫描到的名称显示（避免只显示 MAC 而看不到 MLRS 等型号名）
  List<Map<String, String>> get _leftPanelDevices {
    final cacheKey = (
      _previouslyConnectedDevices,
      _classicBtDevices,
      _usbDevices,
      _hiddenDeviceIds,
      _classicPairedNameByMacUpper,
      _bluetoothDevices.length,
      _windowsBtDevices.length,
    );
    if (_leftPanelDevicesCacheKey != cacheKey) {
      _leftPanelDevicesCacheKey = cacheKey;
      _leftPanelDevicesCache = _computeLeftPanelDevices();
    }
    return _leftPanelDevicesCache!;
  }

  List<Map<String, String>> _computeLeftPanelDevices() {
    // 双模飞控（如 AET-F405-mini）的 BLE 与 SPP 共用同一个 MAC。
    // 旧逻辑按 id 去重会把两张卡片合成一张，并把类型丢掉，导致重启后
    // 点 BLE 卡片必然走 SPP 的 createBond() 配对。这里按 (id, linkType)
    // 去重，并把链路类型透传到卡片上。
    final seenKeys = <String>{};
    // USB / DTU / 远程连接仍按 id 去重（它们不会与蓝牙共址）。
    final seenIds = <String>{};
    final list = <Map<String, String>>[];
    final lastBtLink = _storageService.loadLastBluetoothLink();
    // 先收集本次扫描到的蓝牙设备中「匹配关键词」的 id -> name，用于刷新持久化卡片的显示名
    final scannedNameById = <String, String>{};
    for (final d in _allBluetoothDevices) {
      final name = (d['name'] ?? '').toString();
      final id = (d['address'] ?? d['deviceId'] ?? '').toString().toUpperCase();
      if (id.isEmpty || name.isEmpty) continue;
      final existing = scannedNameById[id];
      if (existing == null || name.length > (existing.length)) {
        scannedNameById[id] = name;
      }
    }

    String cardKey(String id, String linkType) =>
        '${id.toUpperCase()}|${linkType.toUpperCase()}';

    for (final e in _previouslyConnectedDevices) {
      final id = (e['id'] ?? '').toUpperCase();
      // 旧版本持久化的记录没有 linkType：用名字后缀与最近一次链路快照补齐，
      // 避免「重启后类型丢失」继续把 BLE 卡片误判成 SPP。
      final kind = resolveBluetoothLinkKind(
        persistedLinkType: e['linkType'],
        lastLinkDeviceId: lastBtLink.deviceId,
        lastLinkIsClassic: lastBtLink.isClassic,
        name: e['name'] ?? '',
        id: id,
      );
      final linkType = switch (kind) {
        BluetoothLinkKind.ble => 'BLE',
        BluetoothLinkKind.classic => 'Classic',
        BluetoothLinkKind.unknown => '',
      };
      final key = cardKey(id, linkType);
      if (id.isEmpty || seenKeys.contains(key) || _hiddenDeviceIds.contains(id))
        continue;
      seenKeys.add(key);
      seenIds.add(id);
      final persistedName = e['name'] ?? '';
      final name = _resolvedLeftPanelBluetoothDisplayName(
          id, persistedName, scannedNameById);
      list.add({
        'name': name,
        'id': e['id'] ?? '',
        if (linkType.isNotEmpty) 'linkType': linkType,
      });
    }
    // 「已连接 / 已保存设备」只展示真正保存过的连接记录：
    // 2026-12-18 起不再把本次扫描到的蓝牙设备（`_allBluetoothDevices`）并入
    // 这张列表 —— 之前扫到的耳机、手环、打印机、笔记本全被当成"已保存设备"
    // 铺出来，用户根本分不清哪些是自己连过的飞控。扫描发现仍在「搜索设备」
    // 弹窗（`_bluetoothPriorityScanDevices` / `_allBluetoothDevices`）里展示。
    // iOS / Android：USB 设备列表中名称匹配关键词的展示在卡片中
    if ((Platform.isAndroid || Platform.isIOS) && _usbDevices.isNotEmpty) {
      for (final e in _usbDevices) {
        final path = (e['path'] ?? e['name'] ?? '').toString().trim();
        if (path.isEmpty) continue;
        final idNorm = path.toUpperCase();
        if (seenIds.contains(idNorm) || _hiddenDeviceIds.contains(idNorm))
          continue;
        final productName = (e['productName'] ?? '').toString().trim();
        final manufacturerName =
            (e['manufacturerName'] ?? '').toString().trim();
        final description = (e['description'] ?? '').toString().trim();
        String friendlyName = '';
        if (productName.isNotEmpty && manufacturerName.isNotEmpty) {
          friendlyName = '$manufacturerName $productName';
        } else if (productName.isNotEmpty) {
          friendlyName = productName;
        } else if (manufacturerName.isNotEmpty) {
          friendlyName = manufacturerName;
        } else if (description.isNotEmpty) {
          friendlyName = description;
        }
        if (friendlyName.isEmpty || !_deviceNameMatchesKeywords(friendlyName))
          continue;
        seenIds.add(idNorm);
        list.add({'name': friendlyName, 'id': path});
      }
    }
    // 电脑端（Windows/Linux/macOS）：串口描述中能识别到飞控型号的也展示在卡片中
    if ((Platform.isWindows || Platform.isLinux || Platform.isMacOS) &&
        _usbDevices.isNotEmpty) {
      for (final e in _usbDevices) {
        final portName = (e['name'] ?? e['deviceName'] ?? '').toString().trim();
        if (portName.isEmpty) continue;
        final idNorm = portName.toUpperCase();
        if (seenIds.contains(idNorm) || _hiddenDeviceIds.contains(idNorm))
          continue;
        String description = (e['description'] ?? '').toString().trim();
        // 去掉 (COMx) 后缀，得到纯描述用于匹配型号
        final comMatch = RegExp(r'\(COM\d+\)').firstMatch(description);
        if (comMatch != null) {
          description = description.replaceAll(comMatch.group(0)!, '').trim();
          description =
              description.replaceAll(RegExp(r'^\s*\(|\)\s*$'), '').trim();
        }
        if (description.isEmpty || !_deviceNameMatchesKeywords(description))
          continue;
        seenIds.add(idNorm);
        list.add({'name': description, 'id': portName});
      }
    }
    // 4G 数传：已连接或已保存 IMEI 时展示卡片（即使尚未写入持久化列表）
    final dtuImei = _activeOrStoredDtuImei();
    if (dtuImei != null) {
      final dtuId = _dtuPersistId(dtuImei);
      final dtuIdNorm = dtuId.toUpperCase();
      if (!seenIds.contains(dtuIdNorm) &&
          !_hiddenDeviceIds.contains(dtuIdNorm)) {
        seenIds.add(dtuIdNorm);
        list.insert(0, {'name': _dtuDefaultDisplayName(dtuImei), 'id': dtuId});
      }
    }
    // MAVLink 远程协助：已连接时展示 Session 卡片
    final remoteSession = _activeRemoteSessionId();
    if (remoteSession != null) {
      final remoteId = _remotePersistId(remoteSession);
      final remoteIdNorm = remoteId.toUpperCase();
      if (!seenIds.contains(remoteIdNorm) &&
          !_hiddenDeviceIds.contains(remoteIdNorm)) {
        seenIds.add(remoteIdNorm);
        list.insert(
          0,
          {'name': _remoteDefaultDisplayName(remoteSession), 'id': remoteId},
        );
      }
    }
    return list;
  }

  /// 持久化条目的展示名：优先本次扫描到的型号名；其次当前 SPP 已连接时服务内保存的友好名；最后才是持久化字段。
  String _resolvedLeftPanelBluetoothDisplayName(
    String idUpper,
    String persistedName,
    Map<String, String> scannedNameById,
  ) {
    final scanned = scannedNameById[idUpper];
    if (scanned != null && scanned.isNotEmpty) return scanned;
    final svc = _connectionService;
    if (svc.isConnected &&
        svc.currentType == ConnectionType.bluetooth &&
        svc.isClassicBluetooth) {
      final ca = svc.classicBluetoothDeviceAddress;
      if (ConnectionService.connectionDeviceIdsMatch(ca, idUpper)) {
        final dn = svc.classicBluetoothDisplayName?.trim();
        if (dn != null && dn.isNotEmpty) return dn;
      }
    }
    final idKey =
        ConnectionService.normalizeMacAddress(idUpper) ?? idUpper.toUpperCase();
    final paired = _classicPairedNameByMacUpper[idKey];
    if (paired != null &&
        paired.isNotEmpty &&
        !_looksLikeStrictBleMac(paired)) {
      return paired;
    }
    return persistedName;
  }

  /// 串口/USB 识别用的型号关键词。蓝牙搜索不再按这份名单过滤。
  /// 含 AET-H743 以匹配电脑端 USB 描述如 "AET-H743-Basic"
  static const List<String> _connectedDeviceKeywords = [
    'AET-H743-SPP',
    'AET-H743-AIR-BLE',
    'AET-H743-AIR',
    'AET-H743',
    'AET-405A-SPP',
    'AET-405-MINI',
    '405MINI',
    // 双模飞控广播名是 AET-F405-mini-ble / AET-F405-mini-spp，405 前有 F，
    // 对不上上面的 AET-405-MINI。
    'AET-F405',
    'AET-U7',
    'WYNH-MLRS-SPP',
  ];

  // 统一的蓝牙设备列表（包含BLE和经典蓝牙）
  List<Map<String, dynamic>> get _allBluetoothDevices {
    final List<Map<String, dynamic>> allDevices = [];

    // 获取经典蓝牙设备地址集合，用于去重（同址优先 Classic / SPP）
    final classicBtAddresses = _classicBtDevices
        .map((d) => _normalizeBluetoothAddress((d['address'] ?? '').toString()))
        .where((a) => a.isNotEmpty)
        .toSet();

    // Windows 平台：添加 Windows 蓝牙设备（无广播名时用 MAC 展示）
    if (Platform.isWindows) {
      final pairedByMac = _classicPairedNameByMac();
      for (var device in _windowsBtDevices) {
        final mac = device.deviceId.trim();
        if (mac.isEmpty) continue;
        if (classicBtAddresses
            .contains(_normalizeBluetoothAddress(mac))) {
          continue;
        }
        final display = _windowsBleDisplayName(device, pairedByMac);
        if (!_bleAdvertisedNameIsMeaningful(display)) continue;
        allDevices.add({
          'name': display,
          'address': device.deviceId,
          'type': 'BLE',
          'isWindows': true,
          'deviceId': device.deviceId,
        });
      }
    }

    // 双模飞控的 BLE 与经典蓝牙（SPP）共用同一个 MAC。旧逻辑在这里按地址
    // 把 BLE 整条丢弃，扫描卡片只剩 Classic，点 BLE 名字也只会走 SPP 配对。
    // 现在两种类型都保留，由卡片携带的 linkType 精确分流。
    for (var device in _bluetoothDevices) {
      final addrRaw = device.remoteId.toString();
      final display = _bleDisplayNameForDeviceList(device);
      if (!_bleAdvertisedNameIsMeaningful(display)) continue;

      allDevices.add({
        'name': display,
        'address': addrRaw,
        'type': 'BLE', // 明确标记为BLE
        'device': device, // 保存原始设备对象用于连接
      });
    }

    // 添加经典蓝牙设备（Android / Windows / macOS）
    // 使用Set去重，避免重复添加
    final addedAddresses = <String>{};
    if (_supportsClassicBluetooth) {
      for (var device in _classicBtDevices) {
        final rawAddr = (device['address'] ?? '').toString();
        final deviceAddress = _normalizeBluetoothAddress(rawAddr);
        if (deviceAddress.isEmpty) continue;

        final rawName = (device['name'] ?? '').toString();
        final strippedName = _stripBleNameNoise(rawName);
        final displayName = _bleAdvertisedNameIsMeaningful(strippedName)
            ? strippedName
            : (rawAddr.isNotEmpty ? rawAddr : deviceAddress);

        // 去重检查：如果地址已添加，跳过
        if (addedAddresses.contains(deviceAddress)) {
          continue;
        }
        addedAddresses.add(deviceAddress);

        // 确保type字段正确设置为Classic
        allDevices.add({
          'name': displayName,
          'address': rawAddr.isNotEmpty ? rawAddr : deviceAddress,
          'type': 'Classic', // 明确标记为Classic（SPP蓝牙）
        });
        // 注释掉日志，避免每次getter调用时都打印（getter会被频繁调用）
        // debugPrint('✅ [设备列表] 已添加Classic设备: $deviceName ($deviceAddress)');
      }
    }

    // 排序：Classic（SPP）整体靠前；同类内按名称字母序（BLE 仅保留有广播名的条目）。
    allDevices.sort((a, b) {
      final aType = a['type']?.toString() ?? '';
      final bType = b['type']?.toString() ?? '';
      final aName = (a['name'] ?? '').toString().toLowerCase();
      final bName = (b['name'] ?? '').toString().toLowerCase();

      if (aType == 'Classic' && bType != 'Classic') {
        return -1;
      } else if (aType != 'Classic' && bType == 'Classic') {
        return 1;
      }

      return aName.compareTo(bName);
    });

    return allDevices;
  }

  // 存储 OverlayEntry 的引用，以便后续移除
  OverlayEntry? _bluetoothAlertOverlay;

  @override
  void initState() {
    super.initState();
    _connectionService.connectionUiEpoch
        .addListener(_onConnectionUiChangedForDeviceDetail);
    _checkBluetoothState();
    _previouslyConnectedDevices =
        _storageService.loadPreviouslyConnectedDevices();
    _deviceAliases = _storageService.loadDeviceAliases();
    _applySavedConnectionControllersFromCache();
    // 桌面端：像移动端一样，打开页面就显示蓝牙列表（至少能看到“已连接的SPP设备”）
    if ((Platform.isWindows || Platform.isMacOS) &&
        _connectionService.isConnected &&
        _connectionService.currentType == ConnectionType.bluetooth &&
        _connectionService.isClassicBluetooth) {
      _isBluetoothDeviceListVisible = true;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_bootstrapConnectionPage());
    });
    _connectionService.connectionUiEpoch.addListener(_onConnectionUiEpoch);
    final pending = widget.initialOpenDeviceDetail;
    if (pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _openRemoteDeviceDetailNow(pending.displayName, pending.deviceId);
      });
    }
  }

  void _onConnectionUiEpoch() {
    if (!mounted) return;
    if (!_connectionService.isRemoteAssistGuestConnected) {
      _lastAutoOpenedRemoteDeviceId = null;
    } else {
      _maybeOpenRemoteAssistDeviceDetail();
    }
    // 顶栏与设备卡片已各自监听 connectionUiEpoch，避免整页 setState。
  }

  void _maybeOpenRemoteAssistDeviceDetail() {
    if (!_connectionService.isRemoteAssistGuestConnected) return;
    final id = _activeRemoteAssistDeviceId();
    if (id == null || id == _lastAutoOpenedRemoteDeviceId) return;
    if (_embeddedDeviceDetail != null) return;
    _lastAutoOpenedRemoteDeviceId = id;
    final name = _remoteAssistDisplayName(id);
    _scheduleOpenDeviceDetailAfterConnect(name, id);
  }

  /// 分步初始化：首帧先绘制，再串行做蓝牙/USB I/O，避免打开页 ANR。
  Future<void> _bootstrapConnectionPage() async {
    final coldFirstOpen = !_sessionBootstrapDone;
    _sessionBootstrapDone = true;

    PerformanceMonitor()
        .startScenario(PerformanceMonitor.scenarioConnectionPage);
    try {
      // 与全局冷启动门闸对齐，避免与 Hub 错峰任务双重 init SharedPreferences。
      try {
        await RcInputAutoStartService.ensureLaunchResetDone()
            .timeout(const Duration(seconds: 3));
      } catch (_) {}

      if (!mounted) return;

      // 冷启动首次进入：多让出主线程，降低与参数元数据等后台任务叠压。
      await Future<void>.delayed(
        coldFirstOpen
            ? AppPerformanceHints.connectionPageFirstSettleDelay
            : const Duration(milliseconds: 50),
      );
      if (!mounted) return;

      await _loadSavedSettings();
      if (!mounted) return;

      if (_supportsClassicBluetooth) {
        if (coldFirstOpen && Platform.isAndroid) {
          await Future<void>.delayed(
            AppPerformanceHints.connectionPageBluetoothSettleDelay,
          );
          if (!mounted) return;
        }
        await _syncClassicPairedDevicesFromSystem();
        if (!mounted) return;
        if (Platform.isAndroid) {
          setState(() => _isBluetoothDeviceListVisible = true);
        }
      }

      await Future<void>.delayed(Duration.zero);
      await _hydrateClassicBluetoothCardLabels();
      if (!mounted) return;
      await _hydrateDtuDeviceCardIfLinked();
      if (!mounted) return;
      await _hydrateRemoteDeviceCardIfLinked();
      if (!mounted) return;

      // USB 枚举再延后；冷启动首次进入再多等一会，与蓝牙权限检查错开。
      if (Platform.isAndroid || Platform.isWindows || Platform.isLinux) {
        await Future<void>.delayed(
          coldFirstOpen
              ? AppPerformanceHints.connectionPageUsbSettleDelay
              : const Duration(milliseconds: 250),
        );
        if (!mounted) return;
        await _refreshSerialDevices(
          showEmptyHint: false,
          kickAutoConnect: false,
        );
      }
      if (mounted && _connectionService.isConnected) {
        setState(() {
          _leftPanelDevicesCacheKey = null;
        });
      }
    } finally {
      PerformanceMonitor()
          .stopScenario(PerformanceMonitor.scenarioConnectionPage);
    }
  }

  /// 4G 已连接或本地已保存 IMEI 时，确保左侧出现对应设备卡片。
  Future<void> _hydrateDtuDeviceCardIfLinked() async {
    final imei = _activeOrStoredDtuImei();
    if (imei == null) return;
    final id = _dtuPersistId(imei);
    final idNorm = id.toUpperCase();
    final exists = _previouslyConnectedDevices
        .any((e) => (e['id'] ?? '').trim().toUpperCase() == idNorm);
    if (!exists) {
      await _addPreviouslyConnectedDevice(_dtuDefaultDisplayName(imei), id);
    } else if (mounted) {
      setState(() {});
    }
  }

  /// MAVLink 远程协助已连接时，确保左侧出现 Session 设备卡片。
  Future<void> _hydrateRemoteDeviceCardIfLinked() async {
    final session = _activeRemoteSessionId();
    if (session == null) return;
    final id = _remotePersistId(session);
    final idNorm = id.toUpperCase();
    final exists = _previouslyConnectedDevices
        .any((e) => (e['id'] ?? '').trim().toUpperCase() == idNorm);
    if (!exists) {
      await _addPreviouslyConnectedDevice(
          _remoteDefaultDisplayName(session), id);
    } else if (mounted) {
      setState(() {});
    }
  }

  /// 同步读取 TCP/UDP/USB 表单默认值（不触发 I/O 枚举）。
  void _applySavedConnectionControllersFromCache() {
    final tcpSettings = _storageService.loadTcpSettings();
    _tcpHostController.text = tcpSettings['host'];
    _tcpPortController.text = tcpSettings['port'].toString();

    final udpSettings = _storageService.loadUdpSettings();
    _udpHostController.text = udpSettings['host'];
    _udpPortController.text = udpSettings['port'].toString();
    _isUdpServerMode = udpSettings['isServerMode'];

    final usbSettings = _storageService.loadUsbSettings();
    _selectedUsbDevice = usbSettings['deviceName'];
    _usbPortUserSelected = false;
    _usbBaudrate = usbSettings['baudrate'];
  }

  List<Map<String, dynamic>> _parseClassicPairedDevicesResult(List? result) {
    if (result == null) return [];
    final devices = <Map<String, dynamic>>[];
    for (final item in result) {
      if (item is! Map) continue;
      try {
        final deviceMap = <String, dynamic>{};
        item.forEach((key, value) {
          deviceMap[key.toString()] = value;
        });
        deviceMap['type'] = 'Classic';
        devices.add(deviceMap);
      } catch (e) {
        debugPrint('转换设备信息失败: $e, item: $item');
      }
    }
    return devices;
  }

  Map<String, String> _classicPairedNameMapFromDevices(
    List<Map<String, dynamic>> devices,
  ) {
    final map = <String, String>{};
    for (final m in devices) {
      final addr =
          (m['address'] ?? m['deviceId'] ?? '').toString().trim().toUpperCase();
      if (addr.isEmpty) continue;
      final raw = (m['name'] ?? '').toString().trim();
      if (raw.isEmpty) continue;
      if (_looksLikeStrictBleMac(raw)) continue;
      final lower = raw.toLowerCase();
      if (lower == 'bluetooth' ||
          lower == 'bluetooth le' ||
          lower == 'bluetoothlowenergy' ||
          raw == 'Unknown Device' ||
          lower == 'unknown device' ||
          raw == 'Bluetooth') {
        continue;
      }
      map[addr] = raw;
    }
    return map;
  }

  /// 打开页时单次拉取已配对经典蓝牙：更新左侧卡片型号名，并合并进扫描列表。
  Future<void> _syncClassicPairedDevicesFromSystem() async {
    if (!_supportsClassicBluetooth) return;
    if (Platform.isAndroid) {
      final ok = await _requestBluetoothPermissions();
      if (!ok) return;
    }
    try {
      final result = await _connectionService.getClassicBtChannel
          .invokeMethod<List>('getPairedDevices')
          .timeout(const Duration(seconds: 5));
      if (!mounted) return;
      var devices = _parseClassicPairedDevicesResult(result);

      final connectedAddr =
          _connectionService.classicBluetoothDeviceAddress?.toUpperCase();
      if (Platform.isWindows &&
          connectedAddr != null &&
          connectedAddr.isNotEmpty &&
          _connectionService.isConnected &&
          _connectionService.currentType == ConnectionType.bluetooth &&
          _connectionService.isClassicBluetooth) {
        final exists = devices.any(
          (d) =>
              (d['address']?.toString() ?? '').toUpperCase() == connectedAddr,
        );
        if (!exists) {
          final placeholderName = (_connectionService
                      .classicBluetoothDisplayName
                      ?.trim()
                      .isNotEmpty ==
                  true)
              ? _connectionService.classicBluetoothDisplayName!.trim()
              : connectedAddr;
          devices.insert(0, {
            'name': placeholderName,
            'address': connectedAddr,
            'type': 'Classic',
          });
        }
      }

      final nameMap = _classicPairedNameMapFromDevices(devices);
      setState(() {
        _classicPairedNameByMacUpper
          ..clear()
          ..addAll(nameMap);
        if (Platform.isWindows &&
            (_connectionService.isClassicBluetooth &&
                _connectionService.isConnected &&
                _connectionService.currentType == ConnectionType.bluetooth)) {
          _isBluetoothDeviceListVisible = true;
        }
        final scannedAddresses = _classicBtDevices
            .where((d) => d['type'] == 'Classic')
            .map((d) => (d['address'] ?? '').toString().toUpperCase())
            .toSet();
        for (final device in devices) {
          final address = (device['address'] ?? '').toString().toUpperCase();
          if (!scannedAddresses.contains(address)) {
            _classicBtDevices.add(device);
          }
        }
      });
      await _upgradePersistedMacNamesFromPairedMap();
    } catch (e) {
      debugPrint('⚠️ [连接设置] 同步已配对经典蓝牙失败: $e');
    }
  }

  /// 若持久化里仅存 MAC，而已配对列表有型号名，则写回存储，下次冷启动卡片也正确。
  Future<void> _upgradePersistedMacNamesFromPairedMap() async {
    if (_classicPairedNameByMacUpper.isEmpty) return;
    var changed = false;
    for (final e in _previouslyConnectedDevices) {
      final id = (e['id'] ?? '').toString().trim().toUpperCase();
      if (id.isEmpty) continue;
      final persisted = (e['name'] ?? '').toString().trim();
      if (!_looksLikeStrictBleMac(persisted)) continue;
      final idKey = ConnectionService.normalizeMacAddress(id) ?? id;
      final paired = _classicPairedNameByMacUpper[idKey];
      if (paired == null || paired.isEmpty) continue;
      await _storageService.addPreviouslyConnectedDevice(paired, id);
      changed = true;
    }
    if (changed && mounted) {
      setState(() {
        _previouslyConnectedDevices =
            _storageService.loadPreviouslyConnectedDevices();
      });
    }
  }

  /// 已连接 SPP 时从系统配对列表补全友好名并写回持久化，避免左侧卡片仅显示 MAC、无设备动图。
  Future<void> _hydrateClassicBluetoothCardLabels() async {
    if (!mounted) return;
    if (!_connectionService.isConnected ||
        !_connectionService.isClassicBluetooth) return;
    await _connectionService.refreshClassicBluetoothDisplayNameFromSystem();
    if (!mounted) return;
    final addr = _connectionService.classicBluetoothDeviceAddress;
    final dn = _connectionService.classicBluetoothDisplayName?.trim();
    if (addr != null &&
        dn != null &&
        dn.isNotEmpty &&
        !_looksLikeStrictBleMac(dn)) {
      await _storageService.addPreviouslyConnectedDevice(dn, addr);
    }
    if (mounted) {
      setState(() {
        _previouslyConnectedDevices =
            _storageService.loadPreviouslyConnectedDevices();
      });
    }
  }

  bool _isClassicSppConnectedForAddress(String address) {
    final current = _connectionService.classicBluetoothDeviceAddress;
    if (current == null || current.isEmpty) return false;
    if (!_connectionService.isConnected) return false;
    if (_connectionService.currentType != ConnectionType.bluetooth)
      return false;
    if (!_connectionService.isClassicBluetooth) return false;
    return ConnectionService.macAddressesMatch(current, address);
  }

  Future<void> _checkBluetoothState() async {
    // Windows/Linux平台flutter_blue_plus支持有限，跳过状态检查
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        // 每次进页面都会调一次：不保存引用的话监听器会越积越多，
        // 关掉蓝牙时同一个提示会弹多次。
        await _adapterStateSubscription?.cancel();
        _adapterStateSubscription =
            FlutterBluePlus.adapterState.listen((state) {
          if (state == BluetoothAdapterState.off) {
            if (mounted) {
              // 使用自定义Overlay替代SnackBar
              _showCustomBluetoothAlert(context);
            }
          } else {
            // 蓝牙已打开，移除提示
            _hideCustomBluetoothAlert();
          }
        });
      } catch (e) {
        debugPrint('蓝牙状态检查失败: $e');
      }
    }
  }

  void _showCustomBluetoothAlert(BuildContext context) {
    // 如果已经显示，先移除旧的
    if (_bluetoothAlertOverlay != null) {
      _bluetoothAlertOverlay!.remove();
      _bluetoothAlertOverlay = null;
    }

    // 等待下一帧，确保布局完成
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final overlay = Overlay.of(context);

      // 地平仪位置计算
      // 地平仪中心距离屏幕底部 = -10dp（向下偏移10dp）
      // 地平仪半径 = 52.5dp
      // 地平仪顶部距离屏幕底部 = -10 + 52.5 = 42.5dp（从底部向上42.5dp）
      const double attitudeIndicatorTopFromBottom = 42.5;
      const double spacing = 40.0; // 弹窗与地平仪的间距（增加到40dp，避免冲突）

      // 获取屏幕高度
      final double screenHeight = MediaQuery.of(context).size.height;

      // 计算弹窗底部位置（地平仪顶部上方，留出间距）
      const double alertBottom = attitudeIndicatorTopFromBottom + spacing;
      final double alertTop = screenHeight - alertBottom;

      // 仅在获得有效约束后再构建，避免 overlay 未完成布局时参与 hit test 导致断言异常
      _bluetoothAlertOverlay = OverlayEntry(
        builder: (context) => LayoutBuilder(
          builder: (context, constraints) {
            if (!constraints.hasBoundedWidth || !constraints.hasBoundedHeight) {
              return const IgnorePointer(child: SizedBox.shrink());
            }
            return Stack(
              children: [
                Positioned(
                  top: alertTop - 60, // 减去弹窗高度（约60dp），使其底部在地平仪上方
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Builder(
                      builder: (context) {
                        final ColorScheme glass = Theme.of(context).colorScheme;
                        return AgcFlatContainer(
                          borderRadius: BorderRadius.circular(AgcRadius.md),
                          backgroundColor: glass.surface,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            margin: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.bluetooth_disabled,
                                  color: AgcStatus.warning,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  AppLocalizations.of(context)!
                                      .pleaseEnableBluetooth,
                                  style: TextStyle(
                                    color: glass.onSurface,
                                    fontSize: 14,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );

      overlay.insert(_bluetoothAlertOverlay!);

      // 3秒后自动移除
      Future.delayed(const Duration(seconds: 3), () {
        if (_bluetoothAlertOverlay != null && mounted) {
          _bluetoothAlertOverlay!.remove();
          _bluetoothAlertOverlay = null;
        }
      });
    });
  }

  void _hideCustomBluetoothAlert() {
    final overlay = _bluetoothAlertOverlay;
    if (overlay == null) return;
    _bluetoothAlertOverlay = null;
    try {
      overlay.remove();
    } catch (e) {
      debugPrint('⚠️ [连接设置] 移除蓝牙提示 Overlay: $e');
    }
  }

  // 通用的自定义提示方法
  OverlayEntry? _customAlertOverlay;

  void _showCustomAlert(BuildContext context, String message,
      {IconData? icon, Color? iconColor, Duration? duration}) {
    // 如果已经显示，先移除旧的
    if (_customAlertOverlay != null) {
      _customAlertOverlay!.remove();
      _customAlertOverlay = null;
    }

    // 等待下一帧，确保布局完成
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final overlay = Overlay.of(context);

      // 地平仪位置计算
      const double attitudeIndicatorTopFromBottom = 42.5;
      const double spacing = 40.0; // 弹窗与地平仪的间距

      // 获取屏幕高度
      final double screenHeight = MediaQuery.of(context).size.height;

      // 计算弹窗底部位置（地平仪顶部上方，留出间距）
      const double alertBottom = attitudeIndicatorTopFromBottom + spacing;
      final double alertTop = screenHeight - alertBottom;

      // 仅在获得有效约束后再构建，避免 overlay 未完成布局时参与 hit test 导致断言异常
      _customAlertOverlay = OverlayEntry(
        builder: (context) => LayoutBuilder(
          builder: (context, constraints) {
            if (!constraints.hasBoundedWidth || !constraints.hasBoundedHeight) {
              return const IgnorePointer(child: SizedBox.shrink());
            }
            return Stack(
              children: [
                Positioned(
                  top: alertTop - 60, // 减去弹窗高度（约60dp），使其底部在地平仪上方
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Builder(
                      builder: (context) {
                        final ColorScheme glass = Theme.of(context).colorScheme;
                        return AgcFlatContainer(
                          borderRadius: BorderRadius.circular(AgcRadius.md),
                          backgroundColor: glass.surface,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            margin: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (icon != null) ...[
                                  Icon(
                                    icon,
                                    color: iconColor ?? AgcStatus.warning,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Text(
                                  message,
                                  style: TextStyle(
                                    color: glass.onSurface,
                                    fontSize: 14,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );

      overlay.insert(_customAlertOverlay!);

      // 自动移除
      Future.delayed(duration ?? const Duration(seconds: 3), () {
        if (_customAlertOverlay != null && mounted) {
          _customAlertOverlay!.remove();
          _customAlertOverlay = null;
        }
      });
    });
  }

  void _hideCustomAlert() {
    final overlay = _customAlertOverlay;
    if (overlay == null) return;
    _customAlertOverlay = null;
    try {
      overlay.remove();
    } catch (e) {
      debugPrint('⚠️ [连接设置] 移除提示 Overlay: $e');
    }
  }

  Future<void> _loadSavedSettings() async {
    if (!_storageService.isInitialized) {
      await _storageService.init();
    }
    if (!mounted) return;

    _applySavedConnectionControllersFromCache();
    _usbSerialResetOnConnect =
        _storageService.getBool('usb_serial_reset_on_connect', false);
    _usbAutoConnect = _storageService.getUsbAutoConnectEnabled();
    _autoConnectUdpListen = _storageService.getAutoConnectUdpListenEnabled();

    // 仅桌面端在加载设置时刷新串口；Android 由 [_bootstrapConnectionPage] 统一延后，
    // 避免冷启动首次进入与 bootstrap 双重枚举 USB（主线程卡顿）。
    if (supportsDesktopSerialUsb) {
      unawaited(_refreshSerialDevices(
        showEmptyHint: false,
        kickAutoConnect: false,
      ));
    }

    if (mounted) setState(() {});
  }

  Future<void> _loadClassicBluetoothDevices() async {
    if (!_supportsClassicBluetooth) return;

    setState(() {
      _isClassicBtScanning = true;
    });

    try {
      // Android 12+：读取已配对设备列表同样需要运行时蓝牙权限（SCAN + CONNECT）
      if (Platform.isAndroid) {
        final hasPermission = await _requestBluetoothPermissions();
        if (!hasPermission) {
          if (mounted) {
            _showCustomAlert(
              context,
              AppLocalizations.of(context)!
                  .bluetoothPermissionRequiredReadPaired,
              icon: Icons.bluetooth_disabled,
              iconColor: AgcStatus.warning,
            );
          }
          setState(() {
            _isClassicBtScanning = false;
          });
          return;
        }
      }

      final result = await _connectionService.getClassicBtChannel
          .invokeMethod<List>('getPairedDevices')
          .timeout(const Duration(seconds: 5));
      if (result != null) {
        var devices = _parseClassicPairedDevicesResult(result);

        // 桌面端：如果当前已经通过SPP连接了某个设备，确保它在列表里并自动展开列表
        final connectedAddr =
            _connectionService.classicBluetoothDeviceAddress?.toUpperCase();
        if ((Platform.isWindows || Platform.isMacOS) &&
            connectedAddr != null &&
            connectedAddr.isNotEmpty &&
            _connectionService.isConnected &&
            _connectionService.currentType == ConnectionType.bluetooth &&
            _connectionService.isClassicBluetooth) {
          final exists = devices.any((d) =>
              (d['address']?.toString() ?? '').toUpperCase() == connectedAddr);
          if (!exists) {
            final placeholderName = (_connectionService
                        .classicBluetoothDisplayName
                        ?.trim()
                        .isNotEmpty ==
                    true)
                ? _connectionService.classicBluetoothDisplayName!.trim()
                : connectedAddr;
            devices.insert(0, {
              'name': placeholderName,
              'address': connectedAddr,
              'type': 'Classic',
            });
          }
        }

        // 合并已配对设备和扫描发现的设备，避免重复
        if (!mounted) return;
        setState(() {
          if ((Platform.isWindows || Platform.isMacOS) &&
              (_connectionService.isClassicBluetooth &&
                  _connectionService.isConnected &&
                  _connectionService.currentType == ConnectionType.bluetooth)) {
            _isBluetoothDeviceListVisible = true;
          }
          // 获取当前已扫描发现的设备地址集合
          final scannedAddresses = _classicBtDevices
              .where((d) => d['type'] == 'Classic')
              .map((d) => (d['address'] ?? '').toString().toUpperCase())
              .toSet();

          // 添加已配对设备（如果不在扫描列表中）
          for (var device in devices) {
            final address = (device['address'] ?? '').toString().toUpperCase();
            if (!scannedAddresses.contains(address)) {
              _classicBtDevices.add(device);
            }
          }

          _isClassicBtScanning = false;
        });
      } else {
        setState(() {
          // 不清空已扫描发现的设备，只标记扫描完成
          _isClassicBtScanning = false;
        });
      }
    } catch (e) {
      debugPrint('加载经典蓝牙设备列表错误: $e');
      setState(() {
        _isClassicBtScanning = false;
      });
    }
  }

  @override
  void dispose() {
    _connectingCardGuardTimer?.cancel();
    _connectingCardGuardTimer = null;
    // 取消尚未执行的「连接成功 → 设备详情」调度，避免 pop 后仍尝试 setState。
    _deviceDetailOpenGeneration++;
    _embeddedDeviceDetail = null;

    // 清理Overlay
    _hideCustomBluetoothAlert();
    _hideCustomAlert();

    // 清理蓝牙扫描订阅（必须先取消订阅，再停扫描，避免 scanResults 在 dispose 后仍回调 setState）
    _scanSubscription?.cancel();
    _adapterStateSubscription?.cancel();
    _adapterStateSubscription = null;
    _scanSubscription = null;
    _windowsBtScanSubscription?.cancel();
    _requestStopBluetoothScanWindow();
    unawaited(
      FlutterBluePlus.stopScan().catchError((Object e) {
        debugPrint('⚠️ [连接设置] dispose 停止 BLE 扫描: $e');
      }),
    );

    // 停止SPP蓝牙扫描（如果正在扫描）
    if (_isClassicBtScanning) {
      try {
        _connectionService.getClassicBtChannel
            .invokeMethod('stopScan')
            .catchError((e) {
          debugPrint('⚠️ [SPP蓝牙] dispose时停止扫描失败: $e');
        });
      } catch (e) {
        debugPrint('⚠️ [SPP蓝牙] dispose时停止扫描异常: $e');
      }
    }

    // 注意：不要在dispose时自动断开连接！
    // 连接应该独立于界面生命周期，用户可能只是关闭了连接设置界面，但连接应该保持
    // 只有在用户明确点击断开按钮时才应该断开连接
    // 移除自动断开逻辑，避免在界面切换时意外断开连接
    debugPrint('✅ [连接设置] dispose被调用，但不会自动断开连接（连接应独立于界面生命周期）');
    debugPrint(
        '✅ [连接设置] 当前连接类型: ${_connectionService.currentType}, 状态: ${_connectionService.status}');

    // 清理控制器
    _tcpHostController.dispose();
    _tcpPortController.dispose();
    _udpHostController.dispose();
    _udpPortController.dispose();
    _connectionService.connectionUiEpoch
        .removeListener(_onConnectionUiChangedForDeviceDetail);
    _connectingDeviceNotifier.dispose();
    _connectionService.connectionUiEpoch.removeListener(_onConnectionUiEpoch);
    _bluetoothUiRefreshTimer?.cancel();
    _serialDeviceAutoRefreshTimer?.cancel();
    super.dispose();
  }

  @override
  void setState(VoidCallback fn) {
    if (!mounted) return;
    super.setState(fn);
    if (_activeConnectionDialogMode != _ConnectionPaneMode.remote) {
      _connectionDialogSetState?.call(() {});
    }
  }

  void _openTelemetryFromEmbeddedDetail() {
    if (widget.onOpenTelemetry != null) {
      if (_embeddedDeviceDetail != null) {
        setState(() => _embeddedDeviceDetail = null);
      }
      widget.onOpenTelemetry!();
      return;
    }
    _closeEmbeddedDeviceDetail();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (GoRouter.maybeOf(context) != null) {
        context.go('/telemetry');
      }
    });
  }

  void _closeEmbeddedDeviceDetail() {
    if (_embeddedDeviceDetail == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _embeddedDeviceDetail = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final embeddedDetail = _embeddedDeviceDetail;
    return ColoredBox(
      color: Colors.transparent,
      child: Column(
        children: [
          _buildConnectionHeaderBar(),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Offstage(
                  offstage: embeddedDetail != null,
                  child: _buildDeviceCenterList(),
                ),
                if (embeddedDetail != null)
                  DeviceDetailScreen(
                    showAppBar: false,
                    deviceName: embeddedDetail.displayName.isNotEmpty
                        ? embeddedDetail.displayName
                        : embeddedDetail.id,
                    connectionDesc: embeddedDetail.connectionDesc,
                    onBack: _closeEmbeddedDeviceDetail,
                    onOpenTelemetry: _openTelemetryFromEmbeddedDetail,
                    onDisconnect: () {
                      _closeEmbeddedDeviceDetail();
                      _disconnect();
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionHeaderBar() {
    return ListenableBuilder(
      listenable: _connectionService.connectionUiEpoch,
      builder: (context, _) => _buildConnectionHeaderBarContent(),
    );
  }

  Widget _buildConnectionHeaderBarContent() {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final isConnected = _connectionService.isConnected;
    final connecting = _connectionService.status == ConnectionStatus.connecting;
    final isRemoteGuest = _connectionService.isRemoteAssistGuestConnected;
    final type = _getConnectionTypeName(_connectionService.currentType);
    final statusLabel = _isDisconnecting
        ? l10n.disconnecting
        : (isConnected
            ? (isRemoteGuest ? l10n.remoteAssistGuestConnected : l10n.connected)
            : (connecting ? l10n.connecting : l10n.notConnected));
    final subtitle = isConnected
        ? (isRemoteGuest
            ? '${l10n.dtuRemoteAssistInProgress} · ${_connectionSubtitleForCurrentLink()}'
            : '$type · ${_connectionSubtitleForCurrentLink()}')
        : _localConnectionText(zh: AppText.tr('点击右上角 + 添加设备', 'Tap + in the top right to add a device'), en: 'Tap + to add a device');

    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          border: Border(
            bottom:
                BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.9)),
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  if (_embeddedDeviceDetail != null) {
                    _closeEmbeddedDeviceDetail();
                    return;
                  }
                  if (_paneMode != _ConnectionPaneMode.list) {
                    setState(() => _paneMode = _ConnectionPaneMode.list);
                    return;
                  }
                  if (widget.onBack != null) {
                    widget.onBack!();
                  } else {
                    Navigator.pop(context);
                  }
                },
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AgcStatusPill.connection(
                          label: statusLabel,
                          connected: isConnected,
                          connecting: connecting || _isDisconnecting,
                          compact: true,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (isConnected)
                TextButton(
                  onPressed: _isDisconnecting ? null : _disconnect,
                  child: Text(l10n.disconnect),
                )
              else
                IconButton.filled(
                  tooltip: _localConnectionText(zh: AppText.tr('添加设备', 'Add device'), en: 'Add device'),
                  onPressed: _showAddConnectionMethodSheet,
                  icon: const Icon(Icons.add),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _connectionSubtitleForCurrentLink() {
    switch (_connectionService.currentType) {
      case ConnectionType.usb:
        final name = _connectionService.currentUsbDeviceName;
        return [
          if (name != null && name.isNotEmpty) name,
          '$_usbBaudrate',
        ].join(' · ');
      case ConnectionType.bluetooth:
        // SPP 有友好名/地址；BLE 走 remoteId（Windows 为原生 deviceId）。
        // 旧逻辑对 BLE 只给 'Bluetooth'，顶栏看不出连的是哪台。
        if (_connectionService.isClassicBluetooth) {
          return _connectionService.classicBluetoothDisplayName ??
              _connectionService.classicBluetoothDeviceAddress ??
              'Bluetooth';
        }
        final bleId = _connectionService.windowsBluetoothDeviceId ??
            _connectionService.bluetoothBleRemoteId;
        if (bleId == null || bleId.trim().isEmpty) return 'Bluetooth';
        final savedName = _previouslyConnectedDevices
            .where((e) => ConnectionService.connectionDeviceIdsMatch(
                e['id'] ?? '', bleId))
            .map((e) => (e['name'] ?? '').trim())
            .where((n) => n.isNotEmpty);
        final name = savedName.isEmpty
            ? ''
            : _getDeviceDisplayName(savedName.first, bleId);
        return name.isEmpty ? bleId : '$name · $bleId';
      case ConnectionType.tcp:
        return '${_tcpHostController.text}:${_tcpPortController.text}';
      case ConnectionType.udp:
        return _isUdpServerMode
            ? _localConnectionText(
                zh: '${AppText.ui('服务端监听 ')}${_udpPortController.text}',
                en: 'Listening ${_udpPortController.text}')
            : '${_udpHostController.text}:${_udpPortController.text}';
      case ConnectionType.dtuCloud:
      case ConnectionType.dtuLocator:
        return _localConnectionText(zh: AppText.tr('4G 数传', '4G telemetry'), en: 'DTU / 4G');
      case ConnectionType.mavlinkRemote:
        final sid = _connectionService.mavlinkRemoteGuestSessionId?.trim();
        return sid != null && sid.isNotEmpty
            ? sid
            : _localConnectionText(zh: AppText.tr('MAVLink 远程', 'MAVLink remote'), en: 'MAVLink remote');
      case ConnectionType.none:
        return _localConnectionText(zh: AppText.tr('未选择连接方式', 'No connection method selected'), en: 'No connection type');
    }
  }

  String _localConnectionText({required String zh, required String en}) {
    return Localizations.localeOf(context)
            .languageCode
            .toLowerCase()
            .startsWith('zh')
        ? zh
        : en;
  }

  Widget _buildDeviceCenterList() {
    final l10n = AppLocalizations.of(context)!;
    final devices = _leftPanelDevices;
    return ListView(
      padding: const EdgeInsets.all(AgcSpacing.lg),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _localConnectionText(
                    zh: AppText.ui('已连接 / 已保存设备'), en: 'Connected / Saved devices'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: AgcType.medium,
                    ),
              ),
            ),
            FilledButton.icon(
              onPressed: _showAddConnectionMethodSheet,
              icon: const Icon(Icons.add),
              label: Text(_localConnectionText(zh: AppText.tr('添加设备', 'Add device'), en: 'Add')),
            ),
          ],
        ),
        const SizedBox(height: AgcSpacing.md),
        if (devices.isEmpty)
          AgcFlatPanel(
            radius: AgcRadius.lg,
            child: AgcEmptyState(
              icon: Icons.devices_other,
              title: l10n.noConnectedDevices,
              message: _localConnectionText(
                zh: AppText.ui('点击右上角 +，选择蓝牙、USB、TCP、UDP、4G 数传或远程连接添加设备。'),
                en: 'Tap + to add a Bluetooth, USB, TCP, UDP, DTU, or remote device.',
              ),
              actionLabel: _localConnectionText(zh: AppText.tr('添加设备', 'Add device'), en: 'Add device'),
              onAction: _showAddConnectionMethodSheet,
            ),
          )
        else
          Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth:
                    AppBreakpoints.isPhone(context) ? double.infinity : 920,
              ),
              child: _SavedDeviceGrid(
                devices: devices,
                itemBuilder: (e) => _buildSavedDeviceCard(
                  originalName: e['name'] ?? '',
                  id: e['id'] ?? '',
                  linkType: e['linkType'],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// 电脑端右键弹出卡片菜单；手机 / Pad 长按。
  bool get _deviceCardContextMenuUsesRightClick =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  Widget _buildSavedDeviceCard({
    required String originalName,
    required String id,
    String? linkType,
  }) {
    final displayName = _resolveSavedDeviceDisplayName(originalName, id);
    final isUsb = _isUsbDeviceId(id);
    final isDtu = _isDtuDeviceId(id);
    final isRemote = _isRemoteDeviceId(id);
    final isUdp = _isUdpDeviceId(id, displayName: displayName);
    final isTcp = _isTcpDeviceId(id, displayName: displayName);
    final imageAsset = _resolveDeviceImageAsset(
      originalName: originalName,
      displayName: displayName,
      id: id,
    );
    return _SavedDeviceCardTile(
      deviceId: id,
      connectingNotifier: _connectingDeviceNotifier,
      connectionListenable: _connectionService.connectionUiEpoch,
      resolveIsConnected: () => _isDeviceCardCurrentConnection(id),
      builder: (isConnecting, isConnected) {
        final useRightClick = _deviceCardContextMenuUsesRightClick;
        return GestureDetector(
          onLongPressStart: !useRightClick
              ? (details) => _showDeviceCardContextMenu(
                    context,
                    originalName,
                    id,
                    details.globalPosition,
                  )
              : null,
          onSecondaryTapDown: useRightClick
              ? (details) => _showDeviceCardContextMenu(
                    context,
                    originalName,
                    id,
                    details.globalPosition,
                  )
              : null,
          child: _SavedDeviceCard(
            title: displayName,
            subtitle: _deviceCardSubtitle(
              title: displayName,
              id: id,
              isUsb: isUsb,
              isDtu: isDtu,
              isTcp: isTcp,
              isUdp: isUdp,
            ),
            icon: _deviceCardIconFor(id, displayName: displayName),
            imageAsset: imageAsset,
            isUsb: isUsb,
            isDtu: isDtu,
            isRemote: isRemote,
            isTcp: isTcp,
            isUdp: isUdp,
            isConnected: isConnected,
            isConnecting: isConnecting,
            onTap: () =>
                _onSavedDeviceCardTap(displayName, id, linkType: linkType),
          ),
        );
      },
    );
  }

  Widget _buildConnectionDialogContent(_ConnectionPaneMode mode) {
    if (mode == _ConnectionPaneMode.remote) {
      return _buildRemoteConnectionDialogContent();
    }
    return _buildConnectionDetailPane(mode: mode, dialogMode: true);
  }

  Widget _buildRemoteConnectionDialogContent() {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
          child: Row(
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.close),
              ),
              Expanded(
                child: Text(
                  l10n.remoteConnectionTitle,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: AgcType.medium,
                      ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: DtuRemoteAssistScreen(
            embedded: false,  // 整页：true 会渲染成 300px 的实色浮层（浅色即一块纯白）
            preferRemoteTab: true,
            onRemoteConnected: _onRemoteConnectedFromAddPane,
          ),
        ),
      ],
    );
  }

  void _openRemoteDeviceDetailNow(String displayName, String deviceId) {
    _lastAutoOpenedRemoteDeviceId = deviceId;
    unawaited(_addPreviouslyConnectedDevice(displayName, deviceId));
    _openDeviceDetail(displayName, deviceId);
  }

  void _onRemoteConnectedFromAddPane(String displayName, String deviceId) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _dismissConnectionMethodDialogIfOpen();
      setState(() => _paneMode = _ConnectionPaneMode.list);
      Future<void>.delayed(const Duration(milliseconds: 50), () {
        if (!mounted) return;
        _openRemoteDeviceDetailNow(displayName, deviceId);
      });
    });
  }

  Widget _buildConnectionDetailPane({
    _ConnectionPaneMode? mode,
    bool dialogMode = false,
  }) {
    final activeMode = mode ?? _paneMode;
    final title = switch (activeMode) {
      _ConnectionPaneMode.bluetooth =>
        _localConnectionText(zh: AppText.tr('蓝牙连接', 'Bluetooth connection'), en: 'Bluetooth'),
      _ConnectionPaneMode.serial =>
        _localConnectionText(zh: AppText.tr('USB 串口连接', 'USB serial connection'), en: 'USB Serial'),
      _ConnectionPaneMode.elrsBackpack => _elrsBackpackDisplayName,
      _ConnectionPaneMode.tcp => 'TCP',
      _ConnectionPaneMode.udp => 'UDP',
      _ConnectionPaneMode.dtu =>
        _localConnectionText(zh: AppText.tr('4G 数传', '4G telemetry'), en: 'DTU / 4G'),
      _ConnectionPaneMode.remote =>
        AppLocalizations.of(context)!.remoteConnectionTitle,
      _ConnectionPaneMode.list =>
        _localConnectionText(zh: 'LINK MODULES', en: 'LINK MODULES'),
    };
    return ListView(
      padding: const EdgeInsets.all(AgcSpacing.lg),
      children: [
        Row(
          children: [
            if (dialogMode || AppBreakpoints.isPhone(context))
              IconButton(
                onPressed: () {
                  if (dialogMode) {
                    Navigator.of(context).maybePop();
                  } else {
                    setState(() => _paneMode = _ConnectionPaneMode.list);
                  }
                },
                icon: Icon(dialogMode ? Icons.close : Icons.arrow_back),
              ),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: AgcType.medium,
                    ),
              ),
            ),
            if (!dialogMode && !AppBreakpoints.isPhone(context))
              IconButton(
                onPressed: () =>
                    setState(() => _paneMode = _ConnectionPaneMode.list),
                icon: const Icon(Icons.close),
              ),
          ],
        ),
        const SizedBox(height: AgcSpacing.md),
        switch (activeMode) {
          _ConnectionPaneMode.bluetooth => _buildBluetoothMethodSection(),
          _ConnectionPaneMode.serial => _buildSerialMethodSection(),
          _ConnectionPaneMode.elrsBackpack => _buildElrsBackpackMethodSection(),
          _ConnectionPaneMode.tcp => _buildTcpMethodSection(),
          _ConnectionPaneMode.udp => _buildUdpMethodSection(),
          _ConnectionPaneMode.dtu => _buildDtuMethodSection(),
          _ConnectionPaneMode.remote => _buildRemoteMethodSection(),
          _ConnectionPaneMode.list => _buildAddMethodGrid(),
        },
      ],
    );
  }

  Widget _buildAddMethodGrid() {
    return AgcSettingsSection(
      title: _localConnectionText(zh: AppText.tr('选择连接方式', 'Choose a connection method'), en: 'Connection method'),
      accentColor: AgcPalette.connection,
      children: [
        _methodTile(Icons.bluetooth, AppText.ui('蓝牙'), _ConnectionPaneMode.bluetooth),
        _methodTile(Icons.usb, AppText.ui('USB 串口'), _ConnectionPaneMode.serial),
        _methodTile(Icons.wifi, _elrsBackpackDisplayName,
            _ConnectionPaneMode.elrsBackpack),
        _methodTile(Icons.lan, 'TCP', _ConnectionPaneMode.tcp),
        _methodTile(Icons.settings_ethernet, 'UDP', _ConnectionPaneMode.udp),
        _methodTile(Icons.cell_tower, AppText.ui('4G 数传'), _ConnectionPaneMode.dtu),
        _methodTile(
          Icons.screen_share_outlined,
          AppLocalizations.of(context)!.remoteConnectionTitle,
          _ConnectionPaneMode.remote,
        ),
      ],
    );
  }

  Widget _methodTile(IconData icon, String title, _ConnectionPaneMode mode) {
    return AgcSettingsTile(
      title: title,
      icon: icon,
      accentColor: AgcPalette.connection,
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        if (mode == _ConnectionPaneMode.dtu) {
          context.read<DtuTrackingProvider>().loadBindings();
        }
        if (mode == _ConnectionPaneMode.bluetooth) {
          _resetBluetoothDialogSearchPhase();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _beginBluetoothDialogSearch();
          });
        }
        if (mode == _ConnectionPaneMode.elrsBackpack) {
          unawaited(_connectElrsBackpack());
          return;
        }
        setState(() => _paneMode = mode);
      },
    );
  }

  Future<void> _onDtuConnectedFromAddPane() async {
    final p = context.read<DtuTrackingProvider>();
    final imei = p.selectedImei;
    if (imei != null && imei.length == 15) {
      final binding = p.selectedBinding;
      final alias = binding?.alias.trim() ?? '';
      final displayName =
          alias.isNotEmpty ? alias : _dtuDefaultDisplayName(imei);
      await _addPreviouslyConnectedDevice(displayName, _dtuPersistId(imei));
      _scheduleOpenDeviceDetailAfterConnect(displayName, _dtuPersistId(imei));
    }
    await _hydrateDtuDeviceCardIfLinked();
    if (!mounted) return;
    setState(() => _paneMode = _ConnectionPaneMode.list);
    _dismissConnectionMethodDialogIfOpen();
  }

  Future<void> _openDtuImeiBinding() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => DtuImeiBindingScreen(
          onBack: () => Navigator.of(context).pop(),
        ),
      ),
    );
    if (!mounted) return;
    await context.read<DtuTrackingProvider>().loadBindings();
    if (!mounted) return;
    setState(() {});
    _connectionDialogSetState?.call(() {});
  }

  Widget _buildRemoteMethodSection() {
    return SizedBox(
      height: 480,
      child: DtuRemoteAssistScreen(
        embedded: false,  // 整页：true 会渲染成 300px 的实色浮层（浅色即一块纯白）
        preferRemoteTab: true,
        onRemoteConnected: _onRemoteConnectedFromAddPane,
      ),
    );
  }

  Widget _buildDtuMethodSection() {
    return AgcSettingsSection(
      title: _localConnectionText(zh: AppText.tr('4G 数传', '4G telemetry'), en: 'DTU / 4G'),
      accentColor: AgcPalette.mission,
      children: [
        DtuConnectionSettingsPanel(
          compact: true,
          nestedScroll: true,
          showExtras: false,
          onConnected: _onDtuConnectedFromAddPane,
          onManageImei: _openDtuImeiBinding,
        ),
      ],
    );
  }

  Widget _buildBluetoothMethodSection() {
    final l10n = AppLocalizations.of(context)!;
    if (_bluetoothPreferCardMode) {
      return _buildBluetoothPriorityCardSection(l10n);
    }
    return _buildBluetoothFullListSection(l10n);
  }

  Widget _buildBluetoothPriorityCardSection(AppLocalizations l10n) {
    final priorityDevices = _bluetoothPriorityScanDevices;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AgcSpacing.lg),
          child: Column(
            children: [
              BleHeroHalo(
                scanning: _isBluetoothSearching,
                connected: _connectionService.isConnected &&
                    !_connectionService.isClassicBluetooth,
                size: 92,
              ),
              const SizedBox(height: AgcSpacing.md),
              BleScanPill(
                scanning: _isBluetoothSearching,
                onTap: () {
                  if (_isBluetoothSearching) {
                    _requestStopBluetoothScanWindow();
                    unawaited(FlutterBluePlus.stopScan());
                    if (mounted) {
                      setState(() => _isBluetoothSearching = false);
                    }
                  } else {
                    unawaited(_startBluetoothScan());
                  }
                },
              ),
              const SizedBox(height: AgcSpacing.sm),
              Text(
                _isBluetoothSearching
                    ? _localConnectionText(
                        zh: '正在搜索附近飞控…', en: 'Searching nearby FC…')
                    : _localConnectionText(
                        zh: '最近连接 + 本次扫描到的飞控 / SPP 设备',
                        en: 'Recent + FC / SPP devices found in this scan'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AgcType.caption,
                  color: AgcSurface.textTertiary(context),
                ),
              ),
            ],
          ),
        ),
        if (priorityDevices.isNotEmpty)
          AgcSettingsSection(
            title: _localConnectionText(zh: AppText.tr('发现设备', 'Found devices'), en: 'Found devices'),
            accentColor: AgcPalette.connection,
            children: [
              Padding(
                padding: const EdgeInsets.all(AgcSpacing.lg),
                child: _SavedDeviceGrid(
                  devices: priorityDevices,
                  itemBuilder: (e) => _buildScannedBluetoothDeviceCard(
                    originalName: e['name'] ?? '',
                    id: e['id'] ?? '',
                    linkType: e['linkType'],
                  ),
                ),
              ),
            ],
          )
        else
          AgcSettingsSection(
            title: _localConnectionText(zh: AppText.tr('设备列表', 'Device list'), en: 'Devices'),
            accentColor: AgcPalette.connection,
            children: [
              Padding(
                padding: const EdgeInsets.all(AgcSpacing.lg),
                child: AgcEmptyState(
                  icon: _isBluetoothSearching
                      ? Icons.bluetooth_searching
                      : Icons.bluetooth_disabled,
                  title: _isBluetoothSearching
                      ? _localConnectionText(
                          zh: AppText.ui('正在搜索附近飞控'),
                          en: 'Searching nearby flight controllers',
                        )
                      : _localConnectionText(
                          zh: AppText.tr('未发现飞控 / SPP 设备', 'No FC / SPP device found'),
                          en: 'No FC / SPP device found',
                        ),
                  message: _isBluetoothSearching
                      ? _localConnectionText(
                          zh: AppText.ui('正在搜索附近可连接的 AET 飞控'),
                          en: 'Searching for nearby connectable AET flight controllers',
                        )
                      : _localConnectionText(
                          zh: AppText.ui('请确认飞控已开机并在附近，或点击下方「搜索其他设备」'),
                          en: 'Ensure the FC is powered and nearby, or tap Search other devices below',
                        ),
                ),
              ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AgcSpacing.lg,
            0,
            AgcSpacing.lg,
            AgcSpacing.lg,
          ),
          child: Row(
            children: [
              // 卡片区没有「扫描开关」，飞控晚于面板上电时靠这里重扫。
              TextButton.icon(
                onPressed: _isBluetoothSearching
                    ? null
                    : () => unawaited(_startBluetoothScan()),
                icon: _isBluetoothSearching
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                label: Text(
                  _localConnectionText(
                    zh: AppText.tr('重新扫描', 'Scan again'),
                    en: 'Scan again',
                  ),
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _showBluetoothOtherDevicesList,
                icon: const Icon(Icons.list),
                label: Text(
                  _localConnectionText(zh: AppText.tr('搜索其他设备', 'Search other devices'), en: 'Search other devices'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildScannedBluetoothDeviceCard({
    required String originalName,
    required String id,
    String? linkType,
  }) {
    final displayName = _getDeviceDisplayName(originalName, id);
    final imageAsset = _resolveDeviceImageAsset(
      originalName: originalName,
      displayName: displayName,
      id: id,
    );
    return _SavedDeviceCardTile(
      deviceId: id,
      connectingNotifier: _connectingDeviceNotifier,
      connectionListenable: _connectionService.connectionUiEpoch,
      resolveIsConnected: () => _isDeviceCardCurrentConnection(id),
      builder: (isConnecting, isConnected) => _SavedDeviceCard(
        title: displayName,
        subtitle: _deviceCardSubtitle(
          title: displayName,
          id: id,
          isUsb: false,
        ),
        icon: Icons.bluetooth,
        imageAsset: imageAsset,
        isConnected: isConnected,
        isConnecting: isConnecting,
        onTap: () => _onScannedBluetoothCardTap(
          originalName,
          id,
          linkType: linkType,
        ),
      ),
    );
  }

  void _onScannedBluetoothCardTap(
    String name,
    String id, {
    String? linkType,
  }) {
    // 点下去就结束扫描窗口：既让"停止扫描"立刻生效，也避免建链时射频还在分时。
    _requestStopBluetoothScanWindow();
    if (_connectionService.status == ConnectionStatus.connecting ||
        _connectingDeviceNotifier.value != null) {
      return;
    }
    final idUpper = id.toUpperCase();
    final candidates = _allBluetoothDevices
        .cast<Map<String, dynamic>>()
        .where((d) =>
            (d['address'] ?? '').toString().toUpperCase() == idUpper)
        .toList();
    if (candidates.isEmpty) {
      _beginDeviceCardConnect(name, id, linkType: linkType);
      return;
    }
    // 双模飞控同 MAC 会同时有 BLE 与 Classic 两条记录。旧逻辑取 .first，
    // 而排序把 Classic 放在最前，于是点 BLE 卡片也拿到 SPP 条目。
    final wanted = (linkType ?? '').toUpperCase();
    final info = candidates.firstWhere(
      (d) => wanted.isEmpty ||
          (d['type'] ?? '').toString().toUpperCase() == wanted,
      orElse: () => candidates.first,
    );
    _beginBluetoothListDeviceConnect(
      {
        ...info,
        'name': name,
        'address': id,
        'type': (info['type'] ?? '').toString(),
      },
      fromDeviceCard: true,
    );
  }

  Widget _buildBluetoothFullListSection(AppLocalizations l10n) {
    final devices = _allBluetoothDevices;
    return Column(
      children: [
        AgcSettingsSection(
          title: _localConnectionText(zh: AppText.tr('蓝牙扫描', 'Bluetooth scan'), en: 'Bluetooth scan'),
          accentColor: AgcPalette.connection,
          children: [
            AgcSwitchTile(
              title:
                  _localConnectionText(zh: AppText.tr('扫描附近设备', 'Scan nearby devices'), en: 'Scan nearby devices'),
              subtitle: _isBluetoothSearching
                  ? _localConnectionText(zh: AppText.tr('正在搜索...', 'Searching...'), en: 'Scanning...')
                  : _localConnectionText(
                      zh: AppText.ui('显示有名称的 BLE / 经典蓝牙设备'),
                      en: 'Show named BLE / Classic devices'),
              icon: Icons.bluetooth_searching,
              accentColor: AgcPalette.connection,
              value: _isBluetoothSearching,
              onChanged: (enabled) {
                if (enabled && !_isBluetoothSearching) {
                  _startBluetoothScan();
                }
              },
            ),
          ],
        ),
        AgcSettingsSection(
          title: _localConnectionText(zh: AppText.tr('设备列表', 'Device list'), en: 'Devices'),
          accentColor: AgcPalette.connection,
          children: devices.isEmpty
              ? [
                  Padding(
                    padding: const EdgeInsets.all(AgcSpacing.lg),
                    child: AgcEmptyState(
                      icon: Icons.bluetooth_disabled,
                      title: l10n.noDevicesFound,
                      message: _localConnectionText(
                        zh: AppText.ui('开启扫描后会在这里显示可连接设备。'),
                        en: 'Start scanning to list connectable devices here.',
                      ),
                    ),
                  ),
                ]
              : [
                  for (final deviceInfo in devices)
                    _buildBluetoothDeviceTile(deviceInfo),
                ],
        ),
      ],
    );
  }

  Widget _buildBluetoothDeviceTile(Map<String, dynamic> deviceInfo) {
    final l10n = AppLocalizations.of(context)!;
    final deviceName = (deviceInfo['name'] ?? l10n.unknownDevice).toString();
    final deviceAddress = (deviceInfo['address'] ?? '').toString();
    final deviceType = (deviceInfo['type'] ?? 'Unknown').toString();
    final isClassic = deviceType == 'Classic';
    final isConnectedClassic =
        isClassic && _isClassicSppConnectedForAddress(deviceAddress);
    final addressUpper = deviceAddress.toUpperCase();
    return ValueListenableBuilder<String?>(
      valueListenable: _connectingDeviceNotifier,
      builder: (context, connectingId, _) {
        final isConnecting = connectingId == addressUpper;
        return AgcSettingsTile(
          title: deviceName,
          subtitle: deviceAddress,
          icon: isClassic ? Icons.settings_bluetooth : Icons.bluetooth,
          accentColor: isClassic ? AgcPalette.video : AgcPalette.connection,
          isSelected: isConnectedClassic,
          trailing: isConnecting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : isConnectedClassic
                  ? AgcStatusPill.connection(
                      label: l10n.connected,
                      connected: true,
                      compact: true,
                    )
                  : const Icon(Icons.chevron_right),
          onTap: isConnecting
              ? null
              : () => _beginBluetoothListDeviceConnect(deviceInfo),
        );
      },
    );
  }

  Widget _buildSerialMethodSection() {
    final allPortDevices = _usbPortDeviceOptions();
    _syncSelectedUsbPortWithDevices();
    // 蓝牙 SPP 残影口（Windows 上动辄 COM3~COM11 一排「蓝牙链接上的标准串行」）
    // 只要存在真实 USB 串口就不进下拉，避免客户往下翻随手点错；
    // 一个非蓝牙口都没有时仍保留，免得只剩蓝牙串口可用时列表变空。
    final nonBluetooth =
        allPortDevices.where((d) => !UsbPortPriority.isBluetoothPort(d)).toList();
    final portDevices =
        nonBluetooth.isNotEmpty ? nonBluetooth : allPortDevices;
    final portItems = portDevices.map(_usbDevicePortId).toList();
    final currentPort = portItems.contains(_selectedUsbDevice)
        ? _selectedUsbDevice!
        : (portItems.isNotEmpty ? portItems.first : '');
    if (_selectedUsbDevice == null && currentPort.isNotEmpty) {
      _selectedUsbDevice = currentPort;
    } else if (_selectedUsbDevice != currentPort &&
        portItems.contains(currentPort)) {
      _selectedUsbDevice = currentPort;
    }
    const baudRates = [57600, 115200, 230400, 460800, 921600];
    return Column(
      children: [
        AgcSettingsSection(
          title: _localConnectionText(zh: AppText.tr('USB 串口', 'USB serial'), en: 'USB Serial'),
          accentColor: AgcPalette.connection,
          children: [
            AgcSettingsTile(
              title: _localConnectionText(zh: AppText.tr('刷新设备', 'Refresh devices'), en: 'Refresh devices'),
              subtitle: _localConnectionText(
                  zh: AppText.ui('重新读取可用串口/USB 设备'),
                  en: 'Reload available serial / USB devices'),
              icon: Icons.refresh,
              accentColor: AgcPalette.connection,
              trailing: _isUsbRefreshing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.chevron_right),
              onTap: _isUsbRefreshing
                  ? null
                  : () => _refreshSerialDevices(showEmptyHint: true),
            ),
            if (portItems.isNotEmpty)
              AgcDropdownTile<String>(
                title: _localConnectionText(zh: AppText.tr('端口', 'Port'), en: 'Port'),
                value: currentPort,
                items: [
                  for (final device in portDevices)
                    DropdownMenuItem(
                      value: _usbDevicePortId(device),
                      child: Text(_usbDevicePortDropdownLabel(device)),
                    ),
                ],
                onChanged: (v) => setState(() {
                  _selectedUsbDevice = v;
                  _usbPortUserSelected = true;
                }),
                icon: Icons.usb,
                accentColor: AgcPalette.connection,
              )
            else
              AgcSettingsTile(
                title:
                    _localConnectionText(zh: AppText.tr('暂无串口设备', 'No serial devices'), en: 'No serial devices'),
                subtitle: _localConnectionText(
                    zh: AppText.ui('连接设备后点击刷新'), en: 'Connect a device and refresh'),
                icon: Icons.usb_off,
                accentColor: AgcStatus.neutral,
              ),
            AgcDropdownTile<int>(
              title: _localConnectionText(zh: AppText.tr('波特率', 'Baud rate'), en: 'Baud rate'),
              value: _usbBaudrate,
              items: [
                for (final baud in baudRates)
                  DropdownMenuItem(value: baud, child: Text('$baud')),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() => _usbBaudrate = v);
              },
              icon: Icons.speed,
              accentColor: AgcPalette.connection,
            ),
            AgcSwitchTile(
              title:
                  _localConnectionText(zh: AppText.tr('自动连接 USB', 'Auto-connect USB'), en: 'USB auto connect'),
              value: _usbAutoConnect,
              onChanged: (v) async {
                setState(() => _usbAutoConnect = v);
                await _storageService.setUsbAutoConnectEnabled(v);
              },
              icon: Icons.offline_bolt,
              accentColor: AgcPalette.mission,
            ),
            AgcSwitchTile(
              title: _localConnectionText(
                  zh: AppText.ui('连接时 DTR/RTS 复位脉冲'), en: 'DTR/RTS reset pulse'),
              value: _usbSerialResetOnConnect,
              onChanged: (v) async {
                setState(() => _usbSerialResetOnConnect = v);
                await _storageService.setBool('usb_serial_reset_on_connect', v);
              },
              icon: Icons.restart_alt,
              accentColor: AgcPalette.flightControl,
            ),
          ],
        ),
        FilledButton.icon(
          // 桌面端一个口都没枚举到时不放行连接：此前会走完整个 connectUsb 流程
          // 再弹「USB 串口连接失败」，用户完全不知道是设备没插好。
          onPressed: (_isSerialConnecting ||
                  (supportsDesktopSerialUsb && portItems.isEmpty))
              ? null
              : ((_connectionService.currentType == ConnectionType.usb &&
                      _connectionService.isConnected)
                  ? _disconnect
                  : _connectSerial),
          icon: _isSerialConnecting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.usb),
          label: Text(_connectionService.currentType == ConnectionType.usb &&
                  _connectionService.isConnected
              ? AppLocalizations.of(context)!.disconnect
              : _localConnectionText(zh: AppText.tr('连接 USB', 'Connect USB'), en: 'Connect USB')),
        ),
        if (supportsDesktopSerialUsb && portItems.isEmpty) ...[
          const SizedBox(height: 6),
          Text(
            _localConnectionText(
                zh: AppText.ui('未检测到可用串口，已禁用连接按钮；插好设备后点上方「刷新设备」。'),
                en: 'No serial ports detected — connect button disabled. Plug the device in and press Refresh devices.'),
            style: TextStyle(
                fontSize: AgcType.bodySmall, color: AgcStatus.warning),
          ),
        ],
        if (supportsDesktopSerialUsb) ...[
          const SizedBox(height: 12),
          _buildSecondaryLinksPanel(
            hint: AppLocalizations.of(context)!
                .multiDeviceAdditionalSerialConnection,
            addLabel: AppLocalizations.of(context)!
                .addAsMultiDeviceSerialConnection,
            onAdd: _addSecondarySerialFromForm,
          ),
        ],
      ],
    );
  }

  Widget _buildTcpMethodSection() {
    return _buildNetworkMethodSection(
      title: 'TCP',
      icon: Icons.lan,
      hostController: _tcpHostController,
      portController: _tcpPortController,
      connecting: _isTcpConnecting,
      onConnect: _connectTcp,
      accent: AgcPalette.data,
      onAddSecondary: (host, port) =>
          _connectionService.addSecondaryTcp(host, port),
    );
  }

  Widget _buildUdpMethodSection() {
    return Column(
      children: [
        _buildNetworkMethodSection(
          title: 'UDP',
          icon: Icons.settings_ethernet,
          hostController: _udpHostController,
          portController: _udpPortController,
          connecting: _isUdpConnecting,
          onConnect: _connectUdp,
          accent: AgcPalette.mission,
          hideHost: _isUdpServerMode,
          onAddSecondary: _isUdpServerMode
              ? null
              : (host, port) => _connectionService.addSecondaryUdp(host, port),
        ),
        AgcSettingsSection(
          title: _localConnectionText(zh: AppText.tr('UDP 模式', 'UDP mode'), en: 'UDP mode'),
          accentColor: AgcPalette.mission,
          children: [
            AgcSwitchTile(
              title:
                  _localConnectionText(zh: AppText.tr('服务端监听模式', 'Server listen mode'), en: 'Server listen mode'),
              value: _isUdpServerMode,
              onChanged: (v) => setState(() {
                _isUdpServerMode = v;
                if (v) {
                  _udpHostController.text = '0.0.0.0';
                } else if (_udpHostController.text.trim() == '0.0.0.0') {
                  _udpHostController.text = '192.168.1.1';
                }
              }),
              icon: Icons.sensors,
              accentColor: AgcPalette.mission,
            ),
            AgcSwitchTile(
              title: _localConnectionText(
                  zh: AppText.ui('启动时自动监听'), en: 'Auto listen on startup'),
              value: _autoConnectUdpListen,
              onChanged: (v) async {
                setState(() => _autoConnectUdpListen = v);
                await _storageService.setAutoConnectUdpListenEnabled(v);
              },
              icon: Icons.power_settings_new,
              accentColor: AgcPalette.mission,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildElrsBackpackMethodSection() {
    final isConnected = _connectionService.currentType == ConnectionType.udp &&
        _connectionService.isConnected &&
        _lastUdpConnectWasElrsBackpack;

    return Column(
      children: [
        AgcSettingsSection(
          title: _elrsBackpackDisplayName,
          accentColor: AgcPalette.mission,
          children: [
            AgcSettingsTile(
              title: _localConnectionText(
                zh: AppText.ui('ExpressLRS WiFi 一键连接'),
                en: 'ExpressLRS WiFi quick connect',
              ),
              subtitle: _localConnectionText(
                zh: AppText.ui('请先在 ELRS Lua 中将 Backpack Telemetry 设为 WiFi，并连接到背包 WiFi'),
                en: 'Set Backpack Telemetry to WiFi in ELRS Lua, then join the Backpack WiFi',
              ),
              icon: Icons.wifi,
              accentColor: AgcPalette.mission,
            ),
            AgcSettingsTile(
              title: _localConnectionText(zh: AppText.tr('监听地址', 'Listen address'), en: 'Listen address'),
              subtitle: '0.0.0.0:$_elrsBackpackUdpPort',
              icon: Icons.settings_ethernet,
              accentColor: AgcPalette.mission,
            ),
          ],
        ),
        FilledButton.icon(
          onPressed: _isUdpConnecting
              ? null
              : (isConnected ? _disconnect : _connectElrsBackpack),
          icon: _isUdpConnecting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.wifi),
          label: Text(
            isConnected
                ? AppLocalizations.of(context)!.disconnect
                : _localConnectionText(
                    zh: AppText.ui('连接 ELRS Backpack'),
                    en: 'Connect ELRS Backpack',
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildNetworkMethodSection({
    required String title,
    required IconData icon,
    required TextEditingController hostController,
    required TextEditingController portController,
    required bool connecting,
    required Future<void> Function() onConnect,
    required Color accent,
    bool hideHost = false,
    Future<String?> Function(String host, int port)? onAddSecondary,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        AgcSettingsSection(
          title: title,
          accentColor: accent,
          children: [
            if (!hideHost)
              Padding(
                padding: const EdgeInsets.all(AgcSpacing.lg),
                child: TextField(
                  controller: hostController,
                  decoration: InputDecoration(
                    prefixIcon: Icon(icon),
                    labelText: _localConnectionText(zh: AppText.tr('地址', 'Address'), en: 'Host'),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(AgcSpacing.lg),
              child: TextField(
                controller: portController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.tag),
                  labelText: 'Port',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        FilledButton.icon(
          onPressed: connecting ? null : onConnect,
          icon: connecting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(icon),
          label:
              Text(_localConnectionText(zh: AppText.tr('连接 $title', 'Connect $title'), en: 'Connect $title')),
        ),
        if (onAddSecondary != null) ...[
          const SizedBox(height: 12),
          _buildSecondaryLinksPanel(
            hint: l10n.multiDeviceAdditionalTcpConnection,
            addLabel: l10n.addAsMultiDeviceConnection,
            onAdd: () async {
              final host = hostController.text.trim();
              final port = int.tryParse(portController.text.trim());
              if (host.isEmpty || port == null) {
                _showCustomAlert(
                  context,
                  l10n.pleaseEnterValidHostAndPort,
                  icon: Icons.warning_amber,
                  iconColor: AgcStatus.warning,
                );
                return;
              }
              final id = await onAddSecondary(host, port);
              if (!mounted) return;
              setState(() {});
              if (id != null) {
                _showCustomAlert(
                  context,
                  l10n.addedHostPort('$host:$port'),
                  icon: Icons.check_circle,
                  iconColor: AgcStatus.success,
                );
              } else {
                _showCustomAlert(
                  context,
                  l10n.addFailed,
                  icon: Icons.error_outline,
                  iconColor: AgcStatus.danger,
                );
              }
            },
          ),
        ],
      ],
    );
  }

  Widget _buildSecondaryLinksPanel({
    required String hint,
    required String addLabel,
    required Future<void> Function() onAdd,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return AgcSettingsSection(
      title: hint,
      accentColor: AgcPalette.mission,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AgcSpacing.lg,
            0,
            AgcSpacing.lg,
            AgcSpacing.md,
          ),
          child: ValueListenableBuilder<List<VehicleConnectionInfo>>(
            valueListenable: _connectionService.secondaryVehiclesNotifier,
            builder: (context, list, _) {
              if (list.isEmpty) {
                return Text(
                  _localConnectionText(
                    zh: AppText.ui('尚无附加链路。可同时挂多路 TCP/UDP/串口（各飞控 SYSID 须唯一）。'),
                    en:
                        'No secondary links yet. Add multiple TCP/UDP/serial links (unique FC SYSID each).',
                  ),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                );
              }
              return Column(
                children: [
                  for (final v in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Icon(
                            switch (v.kind) {
                              SecondaryLinkKind.tcp => Icons.lan,
                              SecondaryLinkKind.udp => Icons.settings_ethernet,
                              SecondaryLinkKind.serial => Icons.usb,
                            },
                            size: 18,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${v.displayName}${v.systemId != null ? " (sys ${v.systemId})" : ""}',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await _connectionService.removeSecondary(v.id);
                              if (mounted) setState(() {});
                            },
                            child: Text(l10n.disconnect),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AgcSpacing.lg,
            0,
            AgcSpacing.lg,
            AgcSpacing.lg,
          ),
          child: OutlinedButton.icon(
            icon: const Icon(Icons.add, size: 18),
            label: Text(addLabel),
            onPressed: () => unawaited(onAdd()),
          ),
        ),
      ],
    );
  }

  Future<void> _addSecondarySerialFromForm() async {
    final l10n = AppLocalizations.of(context)!;
    final port = _selectedUsbDevice?.trim() ?? '';
    if (port.isEmpty) {
      _showCustomAlert(
        context,
        _localConnectionText(zh: AppText.tr('请先选择串口', 'Select a serial port first'), en: 'Select a serial port first'),
        icon: Icons.warning_amber,
        iconColor: AgcStatus.warning,
      );
      return;
    }
    final id =
        await _connectionService.addSecondarySerial(port, _usbBaudrate);
    if (!mounted) return;
    setState(() {});
    if (id != null) {
      _showCustomAlert(
        context,
        _localConnectionText(
          zh: '${AppText.ui('已添加多设备串口 ')}${port}${' @ '}${_usbBaudrate}',
          en: 'Added multi-device serial $port @ $_usbBaudrate',
        ),
        icon: Icons.check_circle,
        iconColor: AgcStatus.success,
      );
    } else {
      _showCustomAlert(
        context,
        l10n.addFailed,
        icon: Icons.error_outline,
        iconColor: AgcStatus.danger,
      );
    }
  }

  Future<void> _showAddConnectionMethodSheet() async {
    await showAgcCenterSheet<void>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _sheetMethodTile(
              ctx, Icons.bluetooth, AppText.ui('蓝牙'), _ConnectionPaneMode.bluetooth),
          _sheetMethodTile(
              ctx, Icons.usb, AppText.ui('USB 串口'), _ConnectionPaneMode.serial),
          _sheetMethodTile(ctx, Icons.wifi, _elrsBackpackDisplayName,
              _ConnectionPaneMode.elrsBackpack),
          _sheetMethodTile(ctx, Icons.lan, 'TCP', _ConnectionPaneMode.tcp),
          _sheetMethodTile(
              ctx, Icons.settings_ethernet, 'UDP', _ConnectionPaneMode.udp),
          _sheetMethodTile(
              ctx, Icons.cell_tower, AppText.ui('4G 数传'), _ConnectionPaneMode.dtu),
          _sheetMethodTile(
            ctx,
            Icons.screen_share_outlined,
            AppLocalizations.of(context)!.remoteConnectionTitle,
            _ConnectionPaneMode.remote,
          ),
        ],
      ),
    );
  }

  Widget _sheetMethodTile(
    BuildContext sheetContext,
    IconData icon,
    String title,
    _ConnectionPaneMode mode,
  ) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        Navigator.pop(sheetContext);
        if (mode == _ConnectionPaneMode.elrsBackpack) {
          unawaited(_connectElrsBackpack());
          return;
        }
        _openConnectionMethodDialog(mode);
      },
    );
  }

  void _dismissConnectionMethodDialogIfOpen() {
    if (_connectionDialogSetState == null) return;
    _serialDeviceAutoRefreshTimer?.cancel();
    _connectionDialogSetState = null;
    _activeConnectionDialogMode = null;
    if (mounted) {
      Navigator.of(context, rootNavigator: true).maybePop();
    }
  }

  void _resetBluetoothDialogSearchPhase() {
    _bluetoothPreferCardMode = true;
    _currentBluetoothScanDiscoveredIds.clear();
    _isBluetoothListEnabled = true;
    _connectingDeviceNotifier.value = null;
  }

  /// 蓝牙连接结果提示：弹窗内用 AlertDialog，主界面用底部 overlay。
  void _showConnectFeedback(
    String message, {
    IconData? icon,
    Color? iconColor,
  }) {
    if (!mounted) return;
    if (_activeConnectionDialogMode == _ConnectionPaneMode.bluetooth &&
        _connectionDialogSetState != null) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: icon != null ? Icon(icon, color: iconColor, size: 32) : null,
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(MaterialLocalizations.of(ctx).okButtonLabel),
            ),
          ],
        ),
      );
      return;
    }
    _showCustomAlert(
      context,
      message,
      icon: icon,
      iconColor: iconColor,
    );
  }

  void _beginBluetoothListDeviceConnect(
    Map<String, dynamic> deviceInfo, {
    bool fromDeviceCard = false,
  }) {
    final deviceAddress = (deviceInfo['address'] ?? '').toString();
    if (deviceAddress.isEmpty) return;
    final addressUpper = deviceAddress.toUpperCase();
    if (_connectingDeviceNotifier.value == addressUpper) return;
    if (_connectionService.status == ConnectionStatus.connecting &&
        _connectingDeviceNotifier.value != null) {
      return;
    }

    _connectingDeviceNotifier.value = addressUpper;
    _startConnectingCardGuard(addressUpper);
    _refreshBluetoothDialogUi();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_executeBluetoothListDeviceConnect(
        deviceInfo,
        fromDeviceCard: fromDeviceCard,
      ));
    });
  }

  Future<void> _prepareWindowsBleConnect() async {
    if (!Platform.isWindows) return;
    try {
      final svc = WindowsBluetoothService();
      svc.initialize();
      await svc.stopScan();
      await Future<void>.delayed(const Duration(milliseconds: 350));
    } catch (e) {
      debugPrint('⚠️ [Windows BLE] 连接前停止扫描失败: $e');
    }
  }

  Future<void> _executeBluetoothListDeviceConnect(
    Map<String, dynamic> deviceInfo, {
    bool fromDeviceCard = false,
  }) async {
    if (!mounted) return;
    final deviceAddress = (deviceInfo['address'] ?? '').toString();
    final deviceName =
        (deviceInfo['name'] ?? AppLocalizations.of(context)!.unknownDevice)
            .toString();
    final rawKind = parseBluetoothLinkKind(deviceInfo['type']?.toString());
    var deviceType = switch (rawKind) {
      BluetoothLinkKind.ble => 'BLE',
      BluetoothLinkKind.classic => 'Classic',
      BluetoothLinkKind.unknown => 'Unknown',
    };
    if (deviceType == 'Unknown') {
      // 旧逻辑遇到 Unknown 会静默跳过两个分支，卡片清掉转圈但什么都没做。
      final resolved = resolveBluetoothLinkKind(
        name: deviceName,
        id: deviceAddress,
      );
      deviceType = switch (resolved) {
        BluetoothLinkKind.ble => 'BLE',
        BluetoothLinkKind.classic => 'Classic',
        BluetoothLinkKind.unknown =>
          deviceInfo['device'] != null ? 'BLE' : 'Unknown',
      };
    }
    try {
      await _waitForConnectingUiReady();
      if (!mounted) return;
      if (deviceType == 'BLE') {
        if (Platform.isWindows && deviceInfo['isWindows'] == true) {
          final deviceId = deviceInfo['deviceId'] as String? ?? deviceAddress;
          await _prepareWindowsBleConnect();
          await _connectWindowsBluetooth(deviceId);
        } else if (deviceInfo['device'] != null) {
          await _connectBluetooth(deviceInfo['device'] as BluetoothDevice);
        } else {
          // 有类型但没有运行时 BluetoothDevice 对象时，退回按 remoteId 连接。
          await _connectBluetoothFromCard(deviceAddress,
              displayName: deviceName);
        }
      } else if (deviceType == 'Classic') {
        await _connectClassicBluetooth(
          deviceAddress,
          preferredDisplayName: deviceName,
          fromDeviceCard: fromDeviceCard,
        );
      }
    } finally {
      _connectingCardGuardTimer?.cancel();
      if (mounted) {
        _connectingDeviceNotifier.value = null;
        _isBluetoothListEnabled = true;
        _refreshBluetoothDialogUi();
      }
    }
  }

  void _markBluetoothDiscoveredInCurrentScan(String id) {
    final key = id.trim().toUpperCase();
    if (key.isNotEmpty) {
      _currentBluetoothScanDiscoveredIds.add(key);
    }
  }

  void _showBluetoothOtherDevicesList() {
    setState(() => _bluetoothPreferCardMode = false);
    _refreshBluetoothDialogUi();
  }

  /// 进入蓝牙面板即扫描；卡片区恒为 AET 过滤视图。
  ///
  /// 旧逻辑在「5 秒内没扫到 AET 设备」时会自动切到全量列表，于是用户
  /// 一进面板就看到一堆空调 / 电视卡片，反而看不到刚上电的飞控。现在
  /// 只保留卡片区，其它设备由底部的「搜索其他设备」显式切换。
  void _beginBluetoothDialogSearch() {
    _bluetoothPreferCardMode = true;
    if (!_isBluetoothSearching) {
      unawaited(_startBluetoothScan());
    }
  }

  void _refreshBluetoothDialogUi() {
    _connectionDialogSetState?.call(() {});
  }

  void _afterBluetoothDevicesChanged([VoidCallback? updater]) {
    if (!mounted) return;
    updater?.call();
    void flushUi() {
      if (!mounted) return;
      setState(() {});
      _refreshBluetoothDialogUi();
    }

    if (_isBluetoothSearching) {
      _bluetoothUiRefreshTimer?.cancel();
      _bluetoothUiRefreshTimer =
          Timer(const Duration(milliseconds: 200), flushUi);
    } else {
      flushUi();
    }
  }

  /// 本次扫描发现 + 已保存的蓝牙设备（卡片视图）。
  ///
  /// 规则（2026-12-18 修正）：
  /// - 已保存（真正连接成功并识别到飞控协议）的设备一律展示，不再按名字藏；
  /// - Classic / SPP 扫描结果全量展示 —— 之前套 AET 名称白名单导致搜索界面
  ///   永远看不到 SPP（模块广播名常是 BluetoothV4.0 等通用名）；
  /// - BLE 扫描结果仍只保留 AET 飞控家族，挡掉耳机/手环/电视等噪声。
  List<Map<String, String>> get _bluetoothPriorityScanDevices {
    final seen = <String>{};
    final list = <Map<String, String>>[];
    final lastLink = _storageService.loadLastBluetoothLink();
    final lastId = (lastLink.deviceId ?? '').toUpperCase();

    void add({
      required String name,
      required String id,
      required String linkType,
      required bool discovered,
    }) {
      if (name.isEmpty || id.isEmpty) return;
      // 同 MAC 的 -ble / -spp 是两条不同链路，必须分别成卡
      final key = '${id.toUpperCase()}|${linkType.toUpperCase()}';
      if (seen.contains(key)) return;
      seen.add(key);
      list.add({
        'name': name,
        'id': id,
        if (linkType.isNotEmpty) 'linkType': linkType,
        if (discovered) 'discovered': '1',
        if (id.toUpperCase() == lastId) 'recent': '1',
        if (_systemConnectedBleIds.contains(id.toUpperCase()))
          'systemConnected': '1',
      });
    }

    // 1) 已保存（真正连接成功过）的设备：不再要求「本次扫描到」，进面板即出卡。
    //    2026-12-18：不再用 AET 名称白名单二次过滤 —— 已保存记录本身已经过
    //    「连接成功 + 识别到飞控协议」校验；经典蓝牙 SPP 模块的广播名常是
    //    "BluetoothV4.0" / 自定义名，按名字过滤会把真实 SPP 飞控也藏掉。
    for (final e in _previouslyConnectedDevices) {
      final id = (e['id'] ?? '').toString();
      final name = (e['name'] ?? '').toString();
      if (id.isEmpty || name.isEmpty) continue;
      final kind = resolveBluetoothLinkKind(
        persistedLinkType: e['linkType'],
        lastLinkDeviceId: lastLink.deviceId,
        lastLinkIsClassic: lastLink.isClassic,
        name: name,
        id: id,
      );
      if (!isVisibleInBluetoothFlightControllerCards(
        name: name,
        isClassic: kind == BluetoothLinkKind.classic,
        alreadySaved: true,
      )) {
        continue;
      }
      add(
        name: name,
        id: id,
        linkType: switch (kind) {
          BluetoothLinkKind.ble => 'BLE',
          BluetoothLinkKind.classic => 'Classic',
          BluetoothLinkKind.unknown => '',
        },
        discovered: _currentBluetoothScanDiscoveredIds.contains(
          id.toUpperCase(),
        ),
      );
    }

    // 2) 本次扫描发现的设备：BLE 只保留 AET 飞控家族；Classic（SPP）全部保留。
    for (final d in _allBluetoothDevices) {
      final name = (d['name'] ?? '').toString();
      if (name.isEmpty) continue;
      final linkType = (d['type'] ?? '').toString();
      final isClassic = linkType.toUpperCase() == 'CLASSIC';
      if (!isVisibleInBluetoothFlightControllerCards(
        name: name,
        isClassic: isClassic,
      )) {
        continue;
      }
      final id = (d['address'] ?? '').toString();
      if (id.isEmpty) continue;
      final discovered = _currentBluetoothScanDiscoveredIds.contains(
        id.toUpperCase(),
      );
      // 历史卡已按 (id,linkType) 占位时，这里只补 discovered 标记
      final key = '${id.toUpperCase()}|${linkType.toUpperCase()}';
      if (seen.contains(key)) {
        final idx = list.indexWhere(
          (x) =>
              (x['id'] ?? '').toUpperCase() == id.toUpperCase() &&
              (x['linkType'] ?? '').toUpperCase() ==
                  linkType.toUpperCase(),
        );
        if (idx >= 0 && discovered) list[idx]['discovered'] = '1';
        continue;
      }
      add(name: name, id: id, linkType: linkType, discovered: discovered);
    }

    // 3) 最近连接的排最前，其余保持原顺序
    list.sort((a, b) {
      int rank(Map<String, String> e) {
        if (e['systemConnected'] == '1') return 0;
        if (e['recent'] == '1') return 1;
        if (e['discovered'] == '1') return 2;
        return 3;
      }

      final r = rank(a) - rank(b);
      if (r != 0) return r;
      return 0;
    });
    return list;
  }

  Future<void> _openConnectionMethodDialog(_ConnectionPaneMode mode) async {
    if (mode == _ConnectionPaneMode.elrsBackpack) {
      await _connectElrsBackpack();
      return;
    }
    if (mode == _ConnectionPaneMode.dtu) {
      context.read<DtuTrackingProvider>().loadBindings();
    }
    if (mode == _ConnectionPaneMode.bluetooth) {
      _resetBluetoothDialogSearchPhase();
    }
    if (mode == _ConnectionPaneMode.serial) {
      _startSerialDeviceAutoRefresh();
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final size = MediaQuery.sizeOf(dialogContext);
        var bluetoothScanScheduled = false;
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            // 只保留一个「对话框还活着才转调」的闭包。
            //
            // 直接存 `setDialogState` 会在关窗竞态里炸：用户点关闭 →
            // `_dismissConnectionMethodDialogIfOpen()` 先置空再 maybePop，
            // 但 showDialog 的 Future 还没完成，这期间任何异步回调
            //（连接成功后的 `_scheduleOpenDeviceDetailAfterConnect`、`_disconnect`）
            // 调本页 setState 都会转调到已 defunct 的 _StatefulBuilderState 上。
            // 2026-11-19 的 crash.log 里有 4 条 `setState() called after dispose`。
            _connectionDialogSetState = (fn) {
              if (!dialogContext.mounted) return;
              setDialogState(fn);
            };
            _activeConnectionDialogMode = mode;
            if (mode == _ConnectionPaneMode.bluetooth &&
                !bluetoothScanScheduled) {
              bluetoothScanScheduled = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _beginBluetoothDialogSearch();
              });
            }
            return Dialog(
              backgroundColor: AgcSurface.scaffold(dialogContext),
              insetPadding: EdgeInsets.symmetric(
                horizontal: size.width > 900 ? 96 : 18,
                vertical: size.height > 620 ? 48 : 18,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: const BorderSide(color: AgcSpaceColors.lineStrong),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 720,
                  maxHeight: size.height * 0.86,
                ),
                child: _buildConnectionDialogContent(mode),
              ),
            );
          },
        );
      },
    );
    _connectionDialogSetState = null;
    _activeConnectionDialogMode = null;
    _serialDeviceAutoRefreshTimer?.cancel();
    _serialDeviceAutoRefreshTimer = null;
    _bluetoothPreferCardMode = true;
    _currentBluetoothScanDiscoveredIds.clear();
  }

  /// 左侧「已连接设备」区域：标题 + 小卡片网格（上图、设备名、设备 ID）
  // ignore: unused_element
  Widget _buildLeftConnectedDevicesSection() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      color: glass.surface.withOpacity(0.6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            child: Text(
              AppLocalizations.of(context)!.connectedDevices,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            child: _leftPanelDevices.isEmpty
                ? Center(
                    child: Text(
                      AppLocalizations.of(context)!.noConnectedDevices,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: 14,
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        const crossAxisCount = 3;
                        const spacing = 12.0;
                        const maxCardWidth = 120.0;
                        final availableWidth = (constraints.maxWidth -
                                spacing * (crossAxisCount - 1)) /
                            crossAxisCount;
                        final cardWidth = availableWidth > maxCardWidth
                            ? maxCardWidth
                            : availableWidth;
                        return Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: _leftPanelDevices.map((e) {
                            final name = e['name'] ?? '';
                            final id = e['id'] ?? '';
                            final displayName = _getDeviceDisplayName(name, id);
                            return SizedBox(
                              width: cardWidth,
                              child: _buildDeviceCard(
                                displayName,
                                id,
                                originalName: name,
                                isConnected: _isDeviceCardCurrentConnection(id),
                                onTap: () {
                                  if (_isDeviceCardCurrentConnection(id)) {
                                    _openDeviceDetail(displayName, id);
                                  } else {
                                    _beginDeviceCardConnect(name, id);
                                  }
                                },
                                onContextMenu: (position) =>
                                    _showDeviceCardContextMenu(
                                        context, name, id, position),
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// 设备名称与卡片图片资源路径对应：AET-405A-SPP / AET-H743-SPP / AET-U7 / WYNH-MLRS-SPP
  static const Map<String, String> _deviceImageAssets = {
    'AET-405A-SPP': 'assets/images/connection_devices/aet_405a_spp.webp',
    'AET-H743-AIR': 'assets/images/connection_devices/aet_h743_air.webp',
    'AET-H743-SPP': 'assets/images/connection_devices/aet_h743_spp.webp',
    'AET-U7': 'assets/images/connection_devices/aet_u7.webp',
    'WYNH-MLRS-SPP': 'assets/images/connection_devices/WYNH-MLRS-SPP.57.webp',
  };

  /// 按设备名匹配图片资源（不区分大小写，便于 AET-H743-spp、备注名「测试牛马743」等显示正确图片）
  static String? _deviceImageForName(String name) {
    if (name.isEmpty) return null;
    final n = name.toUpperCase();
    for (final entry in _deviceImageAssets.entries) {
      if (n.contains(entry.key.toUpperCase())) return entry.value;
    }
    // 备注名或系统显示名可能不含 AET-H743-SPP，仅含 743（如「测试牛马743」），仍显示 H743 设备图
    // AET-H743-Air 航空版单独 GIF；Basic/SPP 等其余 H743 仍用 aet_h743_spp.gif
    if (n.contains('H743') || n.contains('743')) {
      if (n.contains('AIR')) {
        return _deviceImageAssets['AET-H743-AIR'];
      }
      return _deviceImageAssets['AET-H743-SPP'];
    }
    // AET AT405、AETAT405、AET-AT405A、AET-405A 等组合 -> aet_405a_spp.gif
    if ((n.contains('AET') && (n.contains('AT405') || n.contains('405A'))) ||
        n.contains('AET-AT405A') ||
        n.contains('AET-405A')) {
      return _deviceImageAssets['AET-405A-SPP'];
    }
    // USB 识别到的飞控型号可能为 "AET U7"（空格），与 AET-U7 对应同一图
    if ((n.contains('AET') && n.contains('U7')) || n.contains('AET-U7')) {
      return _deviceImageAssets['AET-U7'];
    }
    return null;
  }

  String? _resolveDeviceImageAsset({
    required String originalName,
    required String displayName,
    required String id,
  }) {
    if (_isRemoteDeviceId(id)) return null;
    String? imageAsset = _deviceImageForName(originalName);
    if (imageAsset == null &&
        displayName.isNotEmpty &&
        displayName != originalName) {
      imageAsset = _deviceImageForName(displayName);
    }
    if (imageAsset == null && _isUsbDeviceId(id)) {
      final usbFriendly = _usbFriendlyNameForId(id);
      if (usbFriendly != null) {
        imageAsset = _deviceImageForName(usbFriendly);
      }
    }
    return imageAsset;
  }

  String _deviceCardSubtitle({
    required String title,
    required String id,
    required bool isUsb,
    bool isDtu = false,
    bool isTcp = false,
    bool isUdp = false,
  }) {
    if (_isRemoteDeviceId(id)) {
      final sid = _remoteSessionFromId(id);
      if (sid != null) return sid;
      return _localConnectionText(zh: AppText.tr('远程协助', 'Remote assistance'), en: 'Remote assist');
    }
    if (isDtu) {
      final imei = _dtuImeiFromId(id);
      if (imei != null) return imei;
    }
    if (isUdp) {
      final parsed = _parseUdpLinkParams(id);
      if (parsed != null) {
        return parsed.serverMode
            ? '0.0.0.0:${parsed.port}'
            : '${parsed.host}:${parsed.port}';
      }
      return _localConnectionText(zh: 'UDP', en: 'UDP');
    }
    if (isTcp) {
      final parsed = _parseTcpLinkParams(id);
      if (parsed != null) return '${parsed.host}:${parsed.port}';
      return _localConnectionText(zh: 'TCP', en: 'TCP');
    }
    final t = title.trim();
    final i = id.trim();
    if (t.isEmpty || i.isEmpty || t.toUpperCase() != i.toUpperCase()) {
      return isDtu ? _localConnectionText(zh: AppText.tr('4G 数传', '4G telemetry'), en: '4G Data Link') : id;
    }
    if (isDtu) {
      return _localConnectionText(zh: AppText.tr('4G 数传', '4G telemetry'), en: '4G Data Link');
    }
    return isUsb
        ? _localConnectionText(zh: AppText.tr('USB 串口', 'USB serial'), en: 'USB Serial')
        : _localConnectionText(zh: AppText.tr('蓝牙设备', 'Bluetooth devices'), en: 'Bluetooth');
  }

  /// 从当前 USB 设备列表中按 id（路径）取产品/制造商名，用于卡片图片匹配
  String? _usbFriendlyNameForId(String id) {
    if (id.isEmpty) return null;
    final idTrimmed = id.trim();
    final idBase =
        idTrimmed.split(RegExp(r'\s|\(')).first; // /dev/bus/usb/001/006 或 COM7
    final match = _usbDevices.cast<Map<String, dynamic>>().where((e) {
      final path = (e['path'] ?? e['name'] ?? '').toString().trim();
      final pathBase = path.split(RegExp(r'\s|\(')).first;
      return path == idTrimmed ||
          pathBase == idBase ||
          path.startsWith(idBase) ||
          idTrimmed.startsWith(pathBase);
    });
    if (match.isEmpty) return null;
    final e = match.first;
    final productName = (e['productName'] ?? '').toString().trim();
    final manufacturerName = (e['manufacturerName'] ?? '').toString().trim();
    if (productName.isNotEmpty && manufacturerName.isNotEmpty)
      return '$manufacturerName $productName';
    if (productName.isNotEmpty) return productName;
    if (manufacturerName.isNotEmpty) return manufacturerName;
    // 电脑端串口/蓝牙 SPP 常无 productName，用 description 参与匹配（部分驱动会带型号如 AET-H743-Basic）
    final description = (e['description'] ?? '').toString().trim();
    if (description.isNotEmpty) return description;
    return null;
  }

  String _usbDevicePortId(Map<String, dynamic> device) =>
      (device['name'] ?? device['path'] ?? '').toString();

  /// 判断串口/USB 设备是否像飞控（用于自动选中端口）。
  ///
  /// 排序与打分统一走 [UsbPortPriority]，避免「下拉顺序」和「自动选中的口」
  /// 用两套判据打架（以前就是各写一套，结果下拉第一项和自动连接的不是同一个）。
  int _usbDeviceFcScore(Map<String, dynamic> device) {
    final type = (device['type'] ?? '').toString();
    if (type == '蓝牙') return -1;
    return UsbPortPriority.autoSelectScore(
      device,
      cachedFcName: _cachedUsbFcName(device),
    );
  }

  /// 该端口本机缓存过的飞控板名（按硬件指纹优先，其次 COM 号）。
  ///
  /// 每次 build 都会调用（标签、排序都要用），而底层是 JSON 反序列化，
  /// 端口多时每秒几十次没必要。这里做一层内存缓存，写缓存后清掉。
  Map<String, String>? _usbFcNameCacheBySerial;
  Map<String, String>? _usbFcNameCacheByPort;

  String? _cachedUsbFcName(Map<String, dynamic> device) {
    try {
      _usbFcNameCacheBySerial ??= _storageService.loadUsbFcNamesBySerial();
      _usbFcNameCacheByPort ??=
          _storageService.loadUsbPortFlightControllerNames();
      final fp = UsbPortPriority.deviceFingerprint(device);
      if (fp != null) {
        final bySerial = _usbFcNameCacheBySerial![fp];
        if (UsbPortPriority.isUsableCachedFcName(bySerial)) {
          return bySerial!.trim();
        }
      }
      final portId = _usbDevicePortId(device).toUpperCase();
      final byPort = _usbFcNameCacheByPort![portId];
      if (UsbPortPriority.isUsableCachedFcName(byPort)) {
        return byPort!.trim();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  void _invalidateUsbFcNameCache() {
    _usbFcNameCacheBySerial = null;
    _usbFcNameCacheByPort = null;
  }

  /// 当前这条 USB 链路的固件标识（`INAV 9.1.0` / `ArduPilot`）。
  ///
  /// 只在「这个口就是当前连接口」时返回。用途是给 MSP 链路兜底：
  /// INAV / Betaflight 没有 STATUSTEXT，读不到板名，下拉里只能显示
  /// `STMicroelectronics Virtual COM Port`，用户会以为软件没认出来。
  /// 用固件名替代虽然不如板名精确，但显然比驱动名有用。
  String? _activeLinkFirmwareLabel(String portId) {
    try {
      if (!_connectionService.isConnected) return null;
      if (_connectionService.currentType != ConnectionType.usb) return null;
      final current = (_connectionService.currentUsbDeviceName ?? '').trim();
      if (current.isEmpty ||
          current.toUpperCase() != portId.trim().toUpperCase()) {
        return null;
      }
      final data = context.read<TelemetryProvider>().telemetryData;
      final name = (data.firmwareName ?? '').trim();
      final version = (data.firmwareVersion ?? '').trim();
      if (name.isEmpty) return null;
      return version.isEmpty ? name : '$name $version';
    } catch (_) {
      return null;
    }
  }

  /// 下拉框显示端口与 [_selectedUsbDevice] 保持一致，避免仍用旧的 COM 名连接。
  ///
  /// 2026-12-19：旧选择只有仍然属于「飞控 / 原生 CDC」档才保留。
  /// 蓝牙 SPP（`蓝牙链接上的标准串行`）、SLCAN、串口桥、未知口一律不沿用，
  /// 每次枚举后按 `UsbPortPriority.autoSelectScore` 重新选最优口 ——
  /// 之前「只要旧口还在列表就原样保留」会让一次连错的 COM3 永久钉死默认值。
  void _syncSelectedUsbPortWithDevices() {
    final options = _usbPortDeviceOptions();
    final ids = options
        .map(_usbDevicePortId)
        .where((id) => id.isNotEmpty)
        .toList();
    if (ids.isEmpty) {
      _selectedUsbDevice = null;
      return;
    }
    if (_selectedUsbDevice != null && ids.contains(_selectedUsbDevice)) {
      if (_usbPortUserSelected) return;
      final selectedDevice = options.cast<Map<String, dynamic>?>().firstWhere(
            (d) => _usbDevicePortId(d!) == _selectedUsbDevice,
            orElse: () => null,
          );
      if (selectedDevice != null &&
          UsbPortPriority.isTrustedFlightControllerPort(
            selectedDevice,
            cachedFcName: _cachedUsbFcName(selectedDevice),
          )) {
        return;
      }
    } else {
      _usbPortUserSelected = false;
    }
    final normalizedSelected = Platform.isMacOS
        ? _connectionService.resolveMacOsCallOutPort(_selectedUsbDevice ?? '')
        : (_selectedUsbDevice ?? '');
    if (normalizedSelected != _selectedUsbDevice &&
        ids.contains(normalizedSelected)) {
      final normalizedDevice = options.cast<Map<String, dynamic>?>().firstWhere(
            (d) => _usbDevicePortId(d!) == normalizedSelected,
            orElse: () => null,
          );
      if (normalizedDevice != null &&
          UsbPortPriority.isTrustedFlightControllerPort(
            normalizedDevice,
            cachedFcName: _cachedUsbFcName(normalizedDevice),
          )) {
        _selectedUsbDevice = normalizedSelected;
        return;
      }
    }

    var bestId = '';
    var bestScore = 0;
    for (final device in options) {
      final id = _usbDevicePortId(device);
      if (id.isEmpty) continue;
      final score = _usbDeviceFcScore(device);
      if (score > bestScore) {
        bestScore = score;
        bestId = id;
      }
    }
    if (bestScore > 0 && bestId.isNotEmpty) {
      _selectedUsbDevice = bestId;
      return;
    }

    // 一个都判不出来：`options` 已按 UsbPortPriority 排过序，
    // 直接取第一个（而不是再按名字里有没有 "usb" 猜）。
    _selectedUsbDevice = ids.first;
  }

  static final RegExp _aetFcModelPattern = RegExp(
    r'\b(AET[- ]?[A-Za-z0-9][\w-]*)\b',
    caseSensitive: false,
  );

  String? _extractAetFlightControllerModel(String text) {
    if (text.isEmpty) return null;
    final match = _aetFcModelPattern.firstMatch(text);
    if (match == null) return null;
    return match.group(1)!.trim().replaceAll(RegExp(r'\s+'), '-');
  }

  /// 只有驱动名、没有板名的标签（不能当飞控型号缓存下来）。
  ///
  /// 以前只认 `ardupilot` / `usb serial` 几个词，结果
  /// `STMicroelectronics Virtual COM Port`、`USB 串行设备` 这类通用驱动名
  /// 会被当成「板名」写进缓存，之后一直显示，看起来就像型号识别错了。
  bool _isGenericUsbFlightControllerLabel(String label) {
    final n = label.trim().toLowerCase();
    if (n.isEmpty) return true;
    if (n == 'ardupilot' ||
        n == 'ardupilot chibios' ||
        n.contains('chibios') ||
        n == 'usb serial' ||
        n.startsWith('usb serial port') ||
        n == 'heuristic match') {
      return true;
    }
    return UsbPortPriority.isGenericDriverLabel(label);
  }

  String _cleanWindowsUsbDescription(String raw, {required String portName}) {
    var s = raw.trim();
    if (s.isEmpty) return '';
    final comMatch = RegExp(r'\(COM\d+\)', caseSensitive: false).firstMatch(s);
    if (comMatch != null) {
      s = s.replaceAll(comMatch.group(0)!, '').trim();
    }
    s = s.replaceAll(RegExp(r'^\s*\(|\)\s*$'), '').trim();
    if (s.toUpperCase() == portName.toUpperCase()) return '';
    return s;
  }

  String? _androidUsbFriendlyName(Map<String, dynamic> device) {
    final productName = (device['productName'] ?? '').toString().trim();
    final manufacturerName =
        (device['manufacturerName'] ?? '').toString().trim();
    if (productName.isNotEmpty && manufacturerName.isNotEmpty) {
      return '$manufacturerName $productName';
    }
    if (productName.isNotEmpty) return productName;
    if (manufacturerName.isNotEmpty) return manufacturerName;
    return null;
  }

  /// 括号内优先展示 AET 型号；系统仅报驱动名时用该设备的**历史缓存板名**。
  ///
  /// 缓存查询按「VID+PID+序列号」优先、COM 号兜底（[StorageService]
  /// 里的 `usb_port_fc_names_by_serial`）。只按 COM 号存的话，同一块板
  /// 换个 USB 口就从 COM22 变 COM5，名字立刻丢失 —— 这正是用户看到
  /// 「有时候名字是对的、有时候又变回驱动名」的直接原因。
  String? _resolveUsbPortBracketLabel(Map<String, dynamic> device) {
    final portId = _usbDevicePortId(device);
    if (portId.isEmpty) return null;

    final rawDesc = (device['description'] ?? '').toString();
    final cleaned = Platform.isWindows
        ? _cleanWindowsUsbDescription(rawDesc, portName: portId)
        : rawDesc.trim();

    // 1) 描述里自带具体板型（AET-H743-Basic / Betaflight STM32F405…）
    final aetFromDesc =
        cleaned.isNotEmpty ? _extractAetFlightControllerModel(cleaned) : null;
    if (aetFromDesc != null) return aetFromDesc;

    // 2) 描述命中飞控关键词（ArduPilot / Pixhawk / Betaflight / INAV / 芯片族…）
    if (cleaned.isNotEmpty &&
        (_deviceNameMatchesKeywords(cleaned) ||
            UsbPortPriority.looksLikeFlightControllerText(cleaned))) {
      return cleaned;
    }

    // 3) 本机缓存过的真实板名，优先级高于「只知道是哪种驱动」
    final cached = _cachedUsbFcName(device);
    if (cached != null && cached.isNotEmpty) return cached;

    // 注意：这里**不**用固件名兜底。这是「板名」，会被写进缓存；
    // 写成 `INAV 9.1.0` 之后，刷个固件版本号就对不上了。
    // 固件名只在展示层用（见 [_usbDevicePortDropdownLabel]）。

    if (Platform.isAndroid) {
      final androidName = _androidUsbFriendlyName(device);
      if (androidName != null) {
        final aet = _extractAetFlightControllerModel(androidName);
        if (aet != null) return aet;
        if (_deviceNameMatchesKeywords(androidName)) return androidName;
      }
    }

    if (cleaned.isNotEmpty && !_isGenericUsbFlightControllerLabel(cleaned)) {
      return cleaned;
    }
    return cleaned.isNotEmpty ? cleaned : null;
  }

  /// 连接成功后把「这块板叫什么」记到本机，下次插上直接显示。
  ///
  /// 两条来源，可靠性递增：
  /// 1. 系统描述里就带型号（AET-H743 / Betaflight …）→ 立刻存；
  /// 2. 只能靠飞控自己报的板名（STATUSTEXT 的 `板名 + UID` 行）—— 连上后
  ///    等几秒再取，此时遥测里才有 `flightControllerName`。
  ///
  /// 存的时候同时写「硬件指纹（VID+PID+序列号）」与「COM 号」两个键，
  /// 换 USB 口后靠指纹仍能查到。
  void _rememberUsbPortFlightControllerName(String portId) {
    if (portId.isEmpty || !mounted) return;

    final device = _usbDevices.cast<Map<String, dynamic>>().where(
          (e) => _usbDevicePortId(e) == portId,
        );
    if (device.isNotEmpty) {
      final target = device.first;
      final bracket = _resolveUsbPortBracketLabel(target);
      if (bracket != null &&
          bracket.isNotEmpty &&
          !_isGenericUsbFlightControllerLabel(bracket)) {
        unawaited(
            _storageService.saveUsbFlightControllerNameForDevice(
          target,
          bracket,
        ));
        _invalidateUsbFcNameCache();
        return;
      }
    }

    Future<void>.delayed(const Duration(seconds: 3), () async {
      if (!mounted) return;
      final fc =
          context.read<TelemetryProvider>().telemetryData.flightControllerName;
      if (fc == null || fc.trim().isEmpty) return;
      final normalized = _extractAetFlightControllerModel(fc) ?? fc.trim();
      final stillPresent = _usbDevices
          .cast<Map<String, dynamic>>()
          .where((e) => _usbDevicePortId(e) == portId);
      if (stillPresent.isNotEmpty) {
        await _storageService.saveUsbFlightControllerNameForDevice(
          stillPresent.first,
          normalized,
        );
        _invalidateUsbFcNameCache();
      } else {
        await _storageService.saveUsbPortFlightControllerName(
            portId, normalized);
        _invalidateUsbFcNameCache();
      }
      if (!mounted) return;
      setState(() {});
      _connectionDialogSetState?.call(() {});
    });
  }

  /// 串口下拉/列表展示：`COM22 (AET-H743-Basic)` / `COM5 (INAV 9.1.0)` 等。
  ///
  /// 只拿到驱动名时（例如 `STMicroelectronics Virtual COM Port`）**不能假装
  /// 那是型号**，否则看起来像「软件认错了板子」。这时只显示 COM 号 + 一句中性
  /// 说明（原生 CDC 标「飞控 CDC」），把长驱动名从主标签里去掉。
  String _usbDevicePortDropdownLabel(Map<String, dynamic> device) {
    final deviceName = _usbDevicePortId(device);
    if (deviceName.isEmpty) {
      return AppLocalizations.of(context)!.unknownDevice;
    }
    final protocol = device['protocol'];

    // SLCAN 是 CAN 适配接口，不是 MAVLink；名字带 ArduPilot 也要标清楚。
    if (UsbPortPriority.isSlcanPort(device)) {
      return '$deviceName (${_localConnectionText(zh: 'SLCAN/CAN 非 MAVLink', en: 'SLCAN/CAN, not MAVLink')})';
    }

    String displayText = deviceName;
    if (protocol != null && protocol.toString().isNotEmpty) {
      displayText = '$deviceName ($protocol)';
    } else {
      final bracket = _resolveUsbPortBracketLabel(device);
      if (bracket != null &&
          bracket.isNotEmpty &&
          bracket.toUpperCase() != deviceName.toUpperCase()) {
        displayText = '$deviceName ($bracket)';
      } else if (Platform.isAndroid) {
        final deviceDescription =
            (device['description'] ?? deviceName).toString();
        final friendly = _androidUsbFriendlyName(device);
        if (friendly != null) {
          displayText = '$deviceName ($friendly)';
        } else if (deviceDescription != deviceName &&
            deviceDescription.isNotEmpty) {
          displayText = '$deviceName - $deviceDescription';
        }
      } else if (Platform.isMacOS || Platform.isLinux) {
        // macOS/Linux 的名字通常就是真实 USB 产品名，照原样带出来。
        final deviceDescription =
            (device['description'] ?? deviceName).toString();
        if (deviceDescription != deviceName && deviceDescription.isNotEmpty) {
          displayText = '$deviceName - $deviceDescription';
        }
      }
    }

    // 只认出驱动、认不出板子时补一句中性说明，避免用户以为识别错了。
    if (UsbPortPriority.needsFlightControllerHint(
      device,
      cachedFcName: _cachedUsbFcName(device),
    )) {
      // MSP 链路（INAV / Betaflight）没有 STATUSTEXT 板名，但固件名是知道的，
      // 用它替代驱动名更有信息量（`COM5 (INAV 9.1.0)` 好过
      // `COM5 - STMicroelectronics Virtual COM Port`）。
      final fw = _activeLinkFirmwareLabel(deviceName);
      if (fw != null && fw.isNotEmpty) {
        displayText = '$deviceName ($fw)';
      } else {
        final hint = _localConnectionText(zh: '飞控 CDC', en: 'FC CDC');
        displayText = '$deviceName ($hint)';
      }
    }
    return displayText;
  }

  List<Map<String, dynamic>> _usbPortDeviceOptions() {
    final seen = <String>{};
    final list = <Map<String, dynamic>>[];
    for (final device in _usbDevices) {
      final id = _usbDevicePortId(device);
      if (id.isEmpty || seen.contains(id)) continue;
      seen.add(id);
      list.add(device);
    }
    // 飞控口排最前，蓝牙 SPP 残影排最后（Windows 默认按驱动注册顺序返回，
    // 用户第一眼全是「蓝牙链接上的标准串行」，很容易选错口）。
    return UsbPortPriority.sortDevices(
      list,
      cachedFcNameOf: (device) => _cachedUsbFcName(device),
    );
  }

  /// 根据设备 id 判断是否为 USB/串口设备（COM口、/dev/tty、/dev/bus/usb 等），否则为蓝牙
  static bool _isUsbDeviceId(String id) {
    if (id.isEmpty) return false;
    final trimmed = id.trim();
    if (RegExp(r'^COM\d+$', caseSensitive: false).hasMatch(trimmed))
      return true;
    if (trimmed.startsWith('/dev/tty') ||
        trimmed.startsWith('/dev/cu.') ||
        trimmed.startsWith('/dev/ttyUSB') ||
        trimmed.startsWith('/dev/ttyACM')) return true;
    if (trimmed.startsWith('/dev/bus/usb')) return true; // 安卓 USB 路径
    return false;
  }

  /// 经典蓝牙 SPP 设备 MAC（AA:BB:CC:DD:EE:FF）
  static bool _isClassicBluetoothMacId(String id) {
    return RegExp(r'^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$',
            caseSensitive: false)
        .hasMatch(id.trim());
  }

  /// BLE remoteId（Darwin/Windows 常为 UUID，非 6 字节 MAC）
  static bool _looksLikeBleRemoteId(String id) {
    if (_isClassicBluetoothMacId(id)) return false;
    final t = id.trim();
    if (RegExp(
      r'^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$',
      caseSensitive: false,
    ).hasMatch(t)) {
      return true;
    }
    return t.length >= 32 && t.contains('-');
  }

  /// 提取 BLE MAC 的 12 位十六进制（去分隔符），用于比较「名称是否已是地址」。
  static String? _bleMacHexCompact(String raw) {
    final h = raw.toUpperCase().replaceAll(RegExp(r'[^0-9A-F]'), '');
    if (h.length < 12) return null;
    return h.length > 12 ? h.substring(h.length - 12) : h;
  }

  /// 标题里已经完整展示 MAC（或 `BLE设备 (xx:…)` 模板）时，副标题再显示同一地址会重复两行。
  static bool _bleSubtitleDuplicatesTitle(String title, String address) {
    if (address.isEmpty) return true;
    final ah = _bleMacHexCompact(address);
    if (ah == null) return false;
    final th = _bleMacHexCompact(title);
    if (th != null && th == ah) return true;
    final normAddr = address.toUpperCase().replaceAll(RegExp(r'\s'), '');
    final normTitle = title.toUpperCase().replaceAll(RegExp(r'\s'), '');
    return normTitle.contains(normAddr);
  }

  /// 蓝牙地址统一比较：忽略大小写与 `:`/`-` 分隔符。
  static String _normalizeBluetoothAddress(String raw) {
    if (raw.isEmpty) return '';
    return raw.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '').toUpperCase();
  }

  /// 去掉零宽字符等，避免与「Bluetooth」等占位比较失败。
  static String _stripBleNameNoise(String raw) {
    return raw
        .replaceAll(RegExp(r'[\u200B-\u200D\uFEFF\u200E\u200F]'), '')
        .trim();
  }

  /// 用于列表展示的名称：优先广播 [BluetoothDevice.advName]，其次系统 [BluetoothDevice.platformName]。
  /// Android 上无广播名时 `platformName` 常被填成占位「Bluetooth」，仅用前者会误杀/误留。
  static String _bleDisplayNameForDeviceList(BluetoothDevice device) {
    final adv = _stripBleNameNoise(device.advName);
    final plat = _stripBleNameNoise(device.platformName);
    if (adv.isNotEmpty) return adv;
    return plat;
  }

  /// 扫描到的 BLE 广播名是否有展示价值：无/系统占位/纯 MAC 的不进列表（用户要求「有名字的靠前，无名的不显示」）。
  /// 与 [_bleAdvertisedNameIsMeaningful] 中 MAC 判定一致（纯硬件地址无型号展示价值）。
  static bool _looksLikeStrictBleMac(String raw) {
    final t = _stripBleNameNoise(raw);
    return RegExp(r'^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$',
            caseSensitive: false)
        .hasMatch(t);
  }

  static bool _bleAdvertisedNameIsMeaningful(String rawName) {
    final t = _stripBleNameNoise(rawName);
    if (t.isEmpty) return false;
    final lower = t.toLowerCase();
    if (t == 'Unknown Device' || lower == 'unknown device') return false;
    if (t == '未知设备') return false;
    // 系统占位（英/中）；部分 ROM 会带前后缀
    if (lower == 'bluetooth' ||
        lower == 'bluetooth le' ||
        lower == 'bluetoothlowenergy' ||
        t == 'Bluetooth') {
      return false;
    }
    // WinRT 无友好名时常返回 "Bluetooth 48:9e:bd:89:f1:68"
    if (RegExp(r'^bluetooth(\s+le)?\s+([0-9a-f]{2}[:-]){5}[0-9a-f]{2}$',
            caseSensitive: false)
        .hasMatch(lower)) {
      return false;
    }
    if (RegExp(r'^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$', caseSensitive: false)
        .hasMatch(t)) {
      return false;
    }
    return true;
  }

  /// Windows BLE 扫描：新增或升级已有条目的展示名（MAC → 真实广播名）。
  void _upsertWindowsBleDevice(WindowsBleDevice device) {
    final idx =
        _windowsBtDevices.indexWhere((d) => d.deviceId == device.deviceId);
    if (idx < 0) {
      _windowsBtDevices.add(device);
      return;
    }
    final existing = _windowsBtDevices[idx];
    final newName = _stripBleNameNoise(device.deviceName);
    final oldName = _stripBleNameNoise(existing.deviceName);
    final newHasName = _bleAdvertisedNameIsMeaningful(newName);
    final oldHasName = _bleAdvertisedNameIsMeaningful(oldName);
    final resolvedName =
        newHasName ? newName : (oldHasName ? oldName : device.deviceName);
    if (resolvedName == existing.deviceName &&
        device.rssi == existing.rssi &&
        device.isConnectable == existing.isConnectable) {
      return;
    }
    _windowsBtDevices[idx] = WindowsBleDevice(
      deviceId: device.deviceId,
      deviceName: resolvedName,
      rssi: device.rssi,
      isConnectable: device.isConnectable,
    );
  }

  /// 已配对 Classic（SPP）设备 MAC → 友好名，用于补全 BLE 扫描仅显示 MAC 的情况。
  Map<String, String> _classicPairedNameByMac() {
    final map = <String, String>{};
    for (final device in _classicBtDevices) {
      final addr = _normalizeBluetoothAddress(
          (device['address'] ?? '').toString());
      final name = _stripBleNameNoise((device['name'] ?? '').toString());
      if (addr.isNotEmpty && _bleAdvertisedNameIsMeaningful(name)) {
        map[addr] = name;
      }
    }
    return map;
  }

  String _windowsBleDisplayName(WindowsBleDevice device, Map<String, String> pairedByMac) {
    final mac = device.deviceId.trim();
    final dn = _stripBleNameNoise(device.deviceName);
    if (_bleAdvertisedNameIsMeaningful(dn)) {
      return dn;
    }
    final paired = pairedByMac[_normalizeBluetoothAddress(mac)];
    if (paired != null && _bleAdvertisedNameIsMeaningful(paired)) {
      return paired;
    }
    return mac;
  }

  static const String _dtuDeviceIdPrefix = 'DTU:';
  static const String _remoteDeviceIdPrefix = 'REMOTE:';

  static bool _isDtuDeviceId(String id) {
    return id.trim().toUpperCase().startsWith(_dtuDeviceIdPrefix);
  }

  static bool _isRemoteDeviceId(String id) {
    return id.trim().toUpperCase().startsWith(_remoteDeviceIdPrefix);
  }

  static const String _tcpDeviceIdPrefix = 'TCP:';

  /// host:port 或 UDP:14550（仅端口）形式的网络链路 id。
  static bool _looksLikeHostPortLinkId(String id) {
    var rest = id.trim();
    if (rest.isEmpty) return false;
    final upper = rest.toUpperCase();
    if (upper.startsWith(_tcpDeviceIdPrefix)) {
      rest = rest.substring(_tcpDeviceIdPrefix.length);
    } else if (upper.startsWith('UDP:')) {
      rest = rest.substring(4);
    }
    if (RegExp(r'^\d{1,5}$').hasMatch(rest)) return true;
    return RegExp(
      r'^(?:(?:\d{1,3}\.){3}\d{1,3}|0\.0\.0\.0|localhost)(:\d{1,5})$',
      caseSensitive: false,
    ).hasMatch(rest);
  }

  _SavedLinkType _savedLinkType(String id, {String? displayName}) {
    if (_isRemoteDeviceId(id)) return _SavedLinkType.remote;
    if (_isDtuDeviceId(id)) return _SavedLinkType.dtu;
    if (_isElrsBackpackDeviceId(id)) return _SavedLinkType.udp;
    if (_isUsbDeviceId(id)) return _SavedLinkType.usb;
    final upper = id.trim().toUpperCase();
    final name = (displayName ?? '').trim().toUpperCase();
    if (upper.startsWith('UDP:') || name.startsWith('UDP ')) {
      return _SavedLinkType.udp;
    }
    if (upper.startsWith(_tcpDeviceIdPrefix) || name.startsWith('TCP ')) {
      return _SavedLinkType.tcp;
    }
    if (_looksLikeHostPortLinkId(id)) {
      if (name.startsWith('TCP ')) return _SavedLinkType.tcp;
      return _SavedLinkType.udp;
    }
    return _SavedLinkType.bluetooth;
  }

  bool _isUdpDeviceId(String id, {String? displayName}) =>
      _savedLinkType(id, displayName: displayName) == _SavedLinkType.udp;

  bool _isTcpDeviceId(String id, {String? displayName}) =>
      _savedLinkType(id, displayName: displayName) == _SavedLinkType.tcp;

  ({bool serverMode, String host, int port})? _parseUdpLinkParams(String id) {
    var trimmed = id.trim();
    if (_isElrsBackpackDeviceId(trimmed)) {
      return (
        serverMode: true,
        host: '0.0.0.0',
        port: _elrsBackpackUdpPort,
      );
    }
    if (trimmed.toUpperCase().startsWith('UDP:')) {
      trimmed = trimmed.substring(4);
    }
    if (RegExp(r'^\d{1,5}$').hasMatch(trimmed)) {
      final port = int.tryParse(trimmed);
      if (port != null) {
        return (serverMode: true, host: '0.0.0.0', port: port);
      }
    }
    final idx = trimmed.lastIndexOf(':');
    if (idx <= 0) return null;
    final host = trimmed.substring(0, idx).trim();
    final port = int.tryParse(trimmed.substring(idx + 1));
    if (port == null) return null;
    return (serverMode: host == '0.0.0.0', host: host, port: port);
  }

  ({String host, int port})? _parseTcpLinkParams(String id) {
    var trimmed = id.trim();
    if (trimmed.toUpperCase().startsWith(_tcpDeviceIdPrefix)) {
      trimmed = trimmed.substring(_tcpDeviceIdPrefix.length);
    }
    final idx = trimmed.lastIndexOf(':');
    if (idx <= 0) return null;
    final host = trimmed.substring(0, idx).trim();
    final port = int.tryParse(trimmed.substring(idx + 1));
    if (port == null || host.isEmpty) return null;
    return (host: host, port: port);
  }

  String _normalizeUdpLinkId(String id) {
    final parsed = _parseUdpLinkParams(id);
    if (parsed == null) return id.trim().toUpperCase();
    return 'UDP:${parsed.host}:${parsed.port}'.toUpperCase();
  }

  String _currentActiveUdpLinkId() {
    final settings = _storageService.loadUdpSettings();
    final serverMode = settings['isServerMode'] as bool;
    final host =
        serverMode ? '0.0.0.0' : (settings['host'] as String).trim();
    final port = settings['port'] as int;
    return _normalizeUdpLinkId('UDP:$host:$port');
  }

  String _currentActiveTcpLinkId() {
    final settings = _storageService.loadTcpSettings();
    final host = (settings['host'] as String).trim();
    final port = settings['port'] as int;
    return '${_tcpDeviceIdPrefix}$host:$port'.toUpperCase();
  }

  IconData _deviceCardIconFor(String id, {String? displayName}) {
    switch (_savedLinkType(id, displayName: displayName)) {
      case _SavedLinkType.remote:
        return Icons.screen_share_outlined;
      case _SavedLinkType.dtu:
        return Icons.cell_tower;
      case _SavedLinkType.usb:
        return Icons.usb;
      case _SavedLinkType.udp:
        return Icons.settings_ethernet;
      case _SavedLinkType.tcp:
        return Icons.lan_outlined;
      case _SavedLinkType.bluetooth:
        return Icons.bluetooth;
    }
  }

  static String _dtuPersistId(String imei) =>
      '$_dtuDeviceIdPrefix${imei.trim()}';

  static String _remotePersistId(String sessionId) =>
      '$_remoteDeviceIdPrefix${sessionId.trim()}';

  static String? _remoteSessionFromId(String id) {
    final trimmed = id.trim();
    if (!trimmed.toUpperCase().startsWith(_remoteDeviceIdPrefix)) return null;
    final sid = trimmed.substring(_remoteDeviceIdPrefix.length).trim();
    return DtuCloudApiService.isValidMavlinkRemoteSessionId(sid) ? sid : null;
  }

  static String? _dtuImeiFromId(String id) {
    final trimmed = id.trim();
    if (!trimmed.toUpperCase().startsWith(_dtuDeviceIdPrefix)) return null;
    final imei = trimmed.substring(_dtuDeviceIdPrefix.length).trim();
    return imei.length == 15 ? imei : null;
  }

  String _dtuDefaultDisplayName(String imei) {
    final tail = imei.length >= 4 ? imei.substring(imei.length - 4) : imei;
    return _localConnectionText(zh: AppText.tr('4G 数传 · $tail', '4G telemetry · $tail'), en: '4G · $tail');
  }

  String _remoteDefaultDisplayName(String sessionId) {
    return _localConnectionText(
      zh: '${AppText.ui('远程协助 · ')}${sessionId}',
      en: 'Remote · $sessionId',
    );
  }

  String? _activeRemoteSessionId() {
    if (_connectionService.currentType == ConnectionType.mavlinkRemote &&
        _connectionService.isConnected) {
      return _connectionService.mavlinkRemoteGuestSessionId?.trim();
    }
    return null;
  }

  String? _activeRemoteAssistDeviceId() {
    final session = _activeRemoteSessionId();
    if (session != null) return _remotePersistId(session);
    final imei = _activeOrStoredDtuImei();
    if (imei != null &&
        _connectionService.isDtuCloudAssistActive &&
        _connectionService.isConnected) {
      return _dtuPersistId(imei);
    }
    return null;
  }

  String _remoteAssistDisplayName(String id) {
    if (_isRemoteDeviceId(id)) {
      final sid = _remoteSessionFromId(id);
      if (sid != null) return _remoteDefaultDisplayName(sid);
    }
    if (_isDtuDeviceId(id)) {
      final imei = _dtuImeiFromId(id);
      if (imei != null) return _dtuDefaultDisplayName(imei);
    }
    return id;
  }

  /// 当前活跃或本地已保存的 DTU IMEI（15 位）。
  String? _activeOrStoredDtuImei() {
    if (_connectionService.isDtuLocatorActive) {
      return _connectionService.dtuLocatorImei;
    }
    if (_connectionService.isDtuCloudAssistActive &&
        _connectionService.isConnected) {
      final assistImei = _connectionService.dtuCloudAssistImei?.trim();
      if (assistImei != null && assistImei.length == 15) return assistImei;
    }
    if (_connectionService.currentType == ConnectionType.dtuCloud &&
        _connectionService.isConnected) {
      final imei =
          (_storageService.loadDtuCloudSettings()['imei'] as String?)?.trim();
      if (imei != null && imei.length == 15) return imei;
    }
    final stored =
        (_storageService.loadDtuCloudSettings()['imei'] as String?)?.trim();
    if (stored != null && stored.length == 15) return stored;
    return null;
  }

  /// 判断该设备卡片是否为当前已连接设备（用于在卡片右上角显示绿色「已连接」）
  bool _isDeviceCardCurrentConnection(String id) {
    if (id.isEmpty) return false;
    if (_isRemoteDeviceId(id)) {
      final sid = _remoteSessionFromId(id);
      if (sid == null) return false;
      return _connectionService.currentType == ConnectionType.mavlinkRemote &&
          _connectionService.isConnected &&
          _connectionService.mavlinkRemoteGuestSessionId?.trim() == sid;
    }
    if (_isDtuDeviceId(id)) {
      final imei = _dtuImeiFromId(id);
      if (imei == null) return false;
      if (_connectionService.currentType == ConnectionType.dtuCloud &&
          _connectionService.isConnected) {
        if (_connectionService.isDtuCloudAssistActive) {
          return _connectionService.dtuCloudAssistImei?.trim() == imei;
        }
        final current =
            (_storageService.loadDtuCloudSettings()['imei'] as String?)?.trim();
        return current == imei;
      }
      if (_connectionService.isDtuLocatorActive) {
        return _connectionService.isDtuLocatorImeiConnected(imei);
      }
      return false;
    }
    if (_connectionService.currentType == ConnectionType.udp &&
        _isUdpDeviceId(id)) {
      if (!_connectionService.isConnected) return false;
      return _normalizeUdpLinkId(id) == _currentActiveUdpLinkId();
    }
    if (_connectionService.currentType == ConnectionType.tcp &&
        _isTcpDeviceId(id)) {
      if (!_connectionService.isConnected) return false;
      final parsed = _parseTcpLinkParams(id);
      if (parsed == null) return false;
      final norm =
          '${_tcpDeviceIdPrefix}${parsed.host}:${parsed.port}'.toUpperCase();
      return norm == _currentActiveTcpLinkId();
    }
    if (!_connectionService.isConnected) return false;
    final idNorm = id.trim().toUpperCase();
    if (_connectionService.currentType == ConnectionType.usb) {
      final usb = _connectionService.currentUsbDeviceName?.trim().toUpperCase();
      return usb != null && usb == idNorm;
    }
    if (_connectionService.currentType == ConnectionType.bluetooth &&
        _connectionService.isClassicBluetooth) {
      final addr = _connectionService.classicBluetoothDeviceAddress;
      return ConnectionService.connectionDeviceIdsMatch(addr, id);
    }
    if (_connectionService.currentType == ConnectionType.bluetooth &&
        !_connectionService.isClassicBluetooth) {
      final bleId = _connectionService.bluetoothBleRemoteId;
      if (ConnectionService.connectionDeviceIdsMatch(bleId, id)) return true;
      if (Platform.isWindows) {
        final winId = _connectionService.windowsBluetoothDeviceId;
        if (ConnectionService.connectionDeviceIdsMatch(winId, id)) return true;
      }
    }
    return false;
  }

  static String _normalizeConnectionDeviceId(String id) =>
      id.trim().toUpperCase();

  static bool _isElrsBackpackDeviceId(String id) =>
      _normalizeConnectionDeviceId(id) == _elrsBackpackDeviceId;

  /// 点击时再次判断：避免卡片「已连接」角标未刷新时误走连接流程。
  bool _shouldOpenDeviceDetailForTap(String id) {
    if (_isDeviceCardCurrentConnection(id)) return true;
    if (!_connectionService.isConnected) return false;
    if (_isUsbDeviceId(id) &&
        _connectionService.currentType == ConnectionType.usb) {
      final a = _normalizeConnectionDeviceId(id);
      final b = _normalizeConnectionDeviceId(
          _connectionService.currentUsbDeviceName ?? '');
      return a.isNotEmpty && a == b;
    }
    if (_isElrsBackpackDeviceId(id) &&
        _connectionService.currentType == ConnectionType.udp) {
      final port = int.tryParse(_udpPortController.text.trim());
      return _isUdpServerMode && port == _elrsBackpackUdpPort;
    }
    if (_isUdpDeviceId(id) &&
        _connectionService.currentType == ConnectionType.udp) {
      return _normalizeUdpLinkId(id) == _currentActiveUdpLinkId();
    }
    if (_isTcpDeviceId(id) &&
        _connectionService.currentType == ConnectionType.tcp) {
      final parsed = _parseTcpLinkParams(id);
      if (parsed == null) return false;
      final norm =
          '${_tcpDeviceIdPrefix}${parsed.host}:${parsed.port}'.toUpperCase();
      return norm == _currentActiveTcpLinkId();
    }
    return false;
  }

  void _onSavedDeviceCardTap(
    String displayName,
    String id, {
    String? linkType,
  }) {
    if (_shouldOpenDeviceDetailForTap(id)) {
      _openDeviceDetail(displayName, id);
      return;
    }
    if (_isRemoteDeviceId(id)) {
      if (_connectionService.status == ConnectionStatus.connecting ||
          _connectingDeviceNotifier.value != null ||
          _isSerialConnecting) {
        return;
      }
      unawaited(_openConnectionMethodDialog(_ConnectionPaneMode.remote));
      return;
    }
    if (_isElrsBackpackDeviceId(id)) {
      unawaited(_connectElrsBackpack());
      return;
    }
    final idUpper = id.trim().toUpperCase();
    final cardConnecting = _connectingDeviceNotifier.value == idUpper;
    final otherConnecting = _connectingDeviceNotifier.value != null &&
        _connectingDeviceNotifier.value != idUpper;
    final staleServiceConnecting =
        _connectionService.status == ConnectionStatus.connecting &&
            _connectingDeviceNotifier.value == null &&
            !_isSerialConnecting;
    if (otherConnecting || _isSerialConnecting) return;
    if (_connectionService.status == ConnectionStatus.connecting &&
        !staleServiceConnecting &&
        !cardConnecting) {
      return;
    }
    _beginDeviceCardConnect(displayName, id, linkType: linkType);
  }

  /// 单张设备卡片：上图为 1:1 设备图，下两行设备名称、设备 ID；点击连接，长按/右键Rename或删除
  /// [displayName] 显示名（含用户备注），[originalName] 设备原名（用于匹配设备图）
  /// [isConnected] 是否为当前已连接设备，为 true 时在卡片右上角显示绿色「已连接」
  /// 打开设备详情页（已连接设备点击进入）。
  void _openDeviceDetail(String displayName, String id) {
    final String connectionDesc;
    if (_isRemoteDeviceId(id)) {
      final sid = _remoteSessionFromId(id);
      connectionDesc = sid != null
          ? '${AppLocalizations.of(context)!.dtuRemoteAssistInProgress} · $sid'
          : AppLocalizations.of(context)!.dtuRemoteAssistInProgress;
    } else if (_isDtuDeviceId(id)) {
      final imei = _dtuImeiFromId(id);
      final type = _connectionService.isDtuCloudAssistActive
          ? AppLocalizations.of(context)!.dtuRemoteAssistInProgress
          : AppLocalizations.of(context)!.dtuCloudConnectionTitle;
      connectionDesc = imei != null ? '$type · $imei' : type;
    } else if (_isElrsBackpackDeviceId(id)) {
      connectionDesc = 'ELRS Backpack · UDP $_elrsBackpackUdpPort';
    } else {
      final type = _getConnectionTypeName(_connectionService.currentType);
      connectionDesc = '$type · $id';
    }
    final name = displayName.isNotEmpty ? displayName : id;

    // 地面站内嵌全屏层：在连接面板内切换，避免 push 被地图层挡住。
    if (widget.onBack != null) {
      setState(() {
        _embeddedDeviceDetail = (
          displayName: name,
          id: id,
          connectionDesc: connectionDesc,
        );
      });
      return;
    }

    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => DeviceDetailScreen(
          deviceName: name,
          connectionDesc: connectionDesc,
          onDisconnect: () {
            Navigator.of(_).maybePop();
            _disconnect();
          },
        ),
      ),
    );
  }

  /// USB 自动连接等不经卡片/按钮的路径：连接成功后进入设备详情。
  void _onConnectionUiChangedForDeviceDetail() {
    if (!mounted) return;
    if (_manualDeviceDetailOpenInProgress) return;
    if (_embeddedDeviceDetail != null) return;
    if (!_connectionService.isConnected) return;

    final epoch = _connectionService.connectionUiEpoch.value;
    if (epoch <= _deviceDetailHandledConnectionEpoch) return;

    final identity = _resolveConnectedDeviceDetailIdentity();
    if (identity == null) return;

    _deviceDetailHandledConnectionEpoch = epoch;
    // 蓝牙必须等协议识别确认是真正连上的设备（而非只有 GATT 的普通外设）
    // 才保存；USB 等链路连接函数本身已做握手，保持原样。
    if (_connectionService.currentType == ConnectionType.bluetooth) {
      unawaited(_addPreviouslyConnectedBluetoothDevice(
        identity.displayName,
        identity.id,
        linkType: _connectionService.isClassicBluetooth ? 'Classic' : 'BLE',
      ));
    } else {
      unawaited(
        _addPreviouslyConnectedDevice(identity.displayName, identity.id),
      );
    }
    // 自动连接（未点卡片）也要缓存板名，否则下次下拉里仍是驱动名 ——
    // 用户会以为「上次还认得出，这次又认不出」。
    if (_connectionService.currentType == ConnectionType.usb) {
      _rememberUsbPortFlightControllerName(identity.id);
    }
    _scheduleOpenDeviceDetailAfterConnect(identity.displayName, identity.id);
  }

  /// 根据当前链路解析设备详情页所需的显示名与 id（USB 自动连接等场景）。
  ({String displayName, String id})? _resolveConnectedDeviceDetailIdentity() {
    if (!_connectionService.isConnected) return null;

    switch (_connectionService.currentType) {
      case ConnectionType.usb:
        final id = (_connectionService.currentUsbDeviceName ??
                _selectedUsbDevice ??
                '')
            .trim();
        if (id.isEmpty) return null;
        final rawName = _resolveUsbConnectedDisplayName(id);
        return (
          displayName: _getDeviceDisplayName(rawName, id),
          id: id,
        );
      case ConnectionType.bluetooth:
        if (_connectionService.isClassicBluetooth) {
          final id =
              (_connectionService.classicBluetoothDeviceAddress ?? '').trim();
          if (id.isEmpty) return null;
          final raw =
              (_connectionService.classicBluetoothDisplayName ?? id).trim();
          return (
            displayName: _getDeviceDisplayName(raw, id),
            id: id,
          );
        }
        // Windows 上 _bluetoothDevice 为 null（走原生 WinRT handler），
        // 设备 id 只有 windowsBluetoothDeviceId，必须一起兜底，否则断线重连
        // 等「自动打开设备详情」的路径拿不到 id，详情页不会出现。
        final id = (_connectionService.bluetoothBleRemoteId ??
                _connectionService.windowsBluetoothDeviceId ??
                '')
            .trim();
        if (id.isEmpty) return null;
        final fromList = _previouslyConnectedDevices
            .cast<Map<String, String>>()
            .where(
                (e) => (e['id'] ?? '').trim().toUpperCase() == id.toUpperCase())
            .map((e) => (e['name'] ?? '').trim())
            .where((n) => n.isNotEmpty);
        final raw = fromList.isEmpty ? id : fromList.first;
        return (
          displayName: _getDeviceDisplayName(raw, id),
          id: id,
        );
      case ConnectionType.tcp:
        final host = _tcpHostController.text.trim();
        final port = _tcpPortController.text.trim();
        if (host.isEmpty || port.isEmpty) return null;
        final id = '${_tcpDeviceIdPrefix}$host:$port';
        return (displayName: 'TCP $host:$port', id: id);
      case ConnectionType.udp:
        if (_lastUdpConnectWasElrsBackpack) {
          return (
            displayName: _elrsBackpackDisplayName,
            id: _elrsBackpackDeviceId,
          );
        }
        final host = _isUdpServerMode
            ? '0.0.0.0'
            : _udpHostController.text.trim();
        final port = _udpPortController.text.trim();
        if (port.isEmpty) return null;
        final id = 'UDP:$host:$port';
        return (displayName: 'UDP $host:$port', id: id);
      case ConnectionType.dtuCloud:
        final imei = context.read<DtuTrackingProvider>().selectedImei;
        if (imei == null || imei.length != 15) return null;
        final id = _dtuPersistId(imei);
        return (
          displayName: _getDeviceDisplayName(_dtuDefaultDisplayName(imei), id),
          id: id,
        );
      default:
        return null;
    }
  }

  /// 连接成功后进入设备详情页（飞控概览 / 遥测 / 飞控设置入口）。
  void _scheduleOpenDeviceDetailAfterConnect(String displayName, String id) {
    _deviceDetailHandledConnectionEpoch =
        _connectionService.connectionUiEpoch.value;
    final gen = ++_deviceDetailOpenGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 原来等 320ms 才跳转，点击后有明显「没反应」的空窗；缩到 120ms，
      // 仍留一帧给连接中 UI 稳定，且保留 generation / connected 校验。
      Future<void>.delayed(const Duration(milliseconds: 120), () {
        if (!mounted) return;
        if (gen != _deviceDetailOpenGeneration) return;
        if (!_connectionService.isConnected) return;
        _openDeviceDetail(displayName, id);
      });
    });
  }

  /// 连接后写进「已保存设备」的显示名。
  ///
  /// 优先级：本机缓存过的真实板名 → 系统给出的具体型号 → 产品/厂商名 → COM 号。
  ///
  /// **不要**把 `STMicroelectronics Virtual COM Port` 这类驱动名当设备名存下来：
  /// 它会一直留在左侧卡片上，看起来像软件把飞控认成了 STM32 开发板。
  String _resolveUsbConnectedDisplayName(String deviceId) {
    final selected = _usbDevices
        .cast<Map<String, dynamic>>()
        .where((e) => (e['path'] ?? e['name'] ?? '').toString() == deviceId);
    if (selected.isEmpty) {
      return _storageService.getUsbPortFlightControllerName(deviceId) ??
          deviceId;
    }
    final e = selected.first;
    final cached = _cachedUsbFcName(e);
    if (cached != null && cached.isNotEmpty) return cached;
    final bracket = _resolveUsbPortBracketLabel(e);
    if (bracket != null &&
        bracket.isNotEmpty &&
        !_isGenericUsbFlightControllerLabel(bracket)) {
      return bracket;
    }
    final productName = (e['productName'] ?? '').toString().trim();
    final manufacturerName = (e['manufacturerName'] ?? '').toString().trim();
    if (productName.isNotEmpty && manufacturerName.isNotEmpty) {
      return '$manufacturerName $productName';
    }
    if (productName.isNotEmpty) return productName;
    if (manufacturerName.isNotEmpty) return manufacturerName;
    return (e['name'] ?? e['path'] ?? deviceId).toString();
  }

  Widget _buildDeviceCard(String displayName, String id,
      {String? originalName,
      bool isConnected = false,
      VoidCallback? onTap,
      void Function(Offset position)? onContextMenu}) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final imageAsset = _resolveDeviceImageAsset(
      originalName: originalName ?? displayName,
      displayName: displayName,
      id: id,
    );
    final isUsb = _isUsbDeviceId(id);
    final cardIcon = _deviceCardIconFor(id, displayName: displayName);
    // USB / TCP / UDP / 远程协助 / 蓝牙 各用对应图标
    final fallbackIcon = imageAsset == null ? cardIcon : null;
    final useRightClick = _deviceCardContextMenuUsesRightClick;
    final widget = GestureDetector(
      onLongPressStart: onContextMenu != null && !useRightClick
          ? (d) {
              _lastDeviceCardContextMenuPosition = d.globalPosition;
            }
          : null,
      onLongPress: onContextMenu != null && !useRightClick
          ? () {
              final pos = _lastDeviceCardContextMenuPosition;
              if (pos != null) onContextMenu(pos);
            }
          : null,
      onSecondaryTapDown: onContextMenu != null && useRightClick
          ? (d) => onContextMenu(d.globalPosition)
          : null,
      child: Card(
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AgcRadius.sm)),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: Container(
                        decoration: BoxDecoration(
                          color: glass.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: imageAsset != null
                            ? _DeviceCardImage(
                                imageAsset: imageAsset,
                                isUsb: isUsb,
                                fallbackIcon: Icon(
                                  cardIcon,
                                  color: glass.onSurfaceVariant,
                                  size: 36,
                                ),
                              )
                            : Icon(
                                fallbackIcon ?? cardIcon,
                                color: glass.onSurfaceVariant,
                                size: 36,
                              ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      displayName.isNotEmpty ? displayName : id,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      id,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.micro,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
                if (isConnected)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Text(
                      AppLocalizations.of(context)!.connected,
                      style: const TextStyle(
                        color: Color(0xFF2E7D32),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return widget;
  }

  /// 获取设备显示名：有备注则显示备注，否则显示原始名
  String _getDeviceDisplayName(String name, String id) {
    final alias = _deviceAliases[id.toUpperCase()];
    return (alias != null && alias.isNotEmpty) ? alias : name;
  }

  /// 左侧卡片用的显示名。
  ///
  /// USB 卡片的持久化名可能是历史上存下来的驱动名
  /// （`STMicroelectronics Virtual COM Port`），甚至只是 `COM5`。
  /// 只要这台设备现在还插着、并且能查到真实板名，就优先用真实板名，
  /// 否则用户会一直看到「软件把飞控认成 STM32 开发板」。
  ///
  /// 用户自己起的备注名优先级最高，不能被覆盖。
  String _resolveSavedDeviceDisplayName(String originalName, String id) {
    final alias = _deviceAliases[id.toUpperCase()];
    if (alias != null && alias.isNotEmpty) return alias;
    if (!_isUsbDeviceId(id)) return originalName;
    final live = _usbDevices.cast<Map<String, dynamic>>().where((e) {
      final path = (e['path'] ?? e['name'] ?? '').toString();
      return path.toUpperCase() == id.trim().toUpperCase();
    });
    if (live.isEmpty) return originalName;
    final name = originalName.trim();
    // 只有「认不出是哪块板」的名字才替换：空、纯 COM 号、通用驱动名。
    // 已经是具体型号（AET-H743-Basic / Pixhawk 4）就保持原样，避免来回跳。
    final isUseless = name.isEmpty ||
        name.toUpperCase() == id.trim().toUpperCase() ||
        _isGenericUsbFlightControllerLabel(name);
    if (!isUseless) return originalName;
    final resolved = _resolveUsbConnectedDisplayName(id);
    return resolved.trim().isEmpty ? originalName : resolved;
  }

  /// 设备名是否匹配关键词（不区分大小写、忽略空格，便于匹配 AET-405A-spp 等）
  bool _deviceNameMatchesKeywords(String name) {
    if (name.isEmpty) return false;
    final n = name.toUpperCase().replaceAll(' ', '');
    return _connectedDeviceKeywords
        .any((k) => n.contains(k.toUpperCase().replaceAll(' ', '')));
  }

  /// 长按或右键设备卡片时弹出菜单（Rename、删除）
  void _showDeviceCardContextMenu(
      BuildContext context, String name, String id, Offset position) {
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
          position.dx, position.dy, position.dx + 1, position.dy + 1),
      items: [
        PopupMenuItem<String>(
          value: 'rename',
          child: Row(
            children: [
              Icon(Icons.edit_outlined,
                  size: 20, color: Theme.of(context).colorScheme.onSurface),
              const SizedBox(width: 8),
              Text(AppLocalizations.of(context)!.rename),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete_outline,
                  size: 20, color: Theme.of(context).colorScheme.onSurface),
              const SizedBox(width: 8),
              Text(AppLocalizations.of(context)!.delete),
            ],
          ),
        ),
      ],
    ).then((value) {
      if (!mounted || !context.mounted) return;
      if (value == 'rename') {
        _showRenameDeviceDialog(context, name, id);
      } else if (value == 'delete') {
        _removeDeviceCard(id);
      }
    });
  }

  /// 显示设备Rename（备注）弹窗
  Future<void> _showRenameDeviceDialog(
      BuildContext context, String originalName, String id) async {
    final displayName = _getDeviceDisplayName(originalName, id);
    final controller = TextEditingController(text: displayName);
    controller.selection =
        TextSelection.collapsed(offset: controller.text.length);
    final ColorScheme glass = Theme.of(context).colorScheme;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.rename),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context)!.deviceLabel(id),
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(
                hintText: AppLocalizations.of(context)!.deviceAliasHint,
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(AppLocalizations.of(context)!.confirm),
          ),
        ],
      ),
    );
    if (result == true && mounted) {
      await _storageService.saveDeviceAlias(id, controller.text);
      if (mounted) {
        setState(() {
          _deviceAliases = _storageService.loadDeviceAliases();
        });
      }
    }
  }

  /// 从设备列表中移除卡片（持久化的从存储删除，仅扫描的从本会话隐藏）
  Future<void> _removeDeviceCard(String id) async {
    if (id.isEmpty) return;
    final idNorm = id.toUpperCase();
    await _storageService.removePreviouslyConnectedDevice(id);
    _hiddenDeviceIds.add(idNorm);
    if (mounted) {
      setState(() {
        _previouslyConnectedDevices =
            _storageService.loadPreviouslyConnectedDevices();
      });
    }
  }

  /// 等待连接中 UI 完成绘制并留出转圈动画时间，再执行连接逻辑。
  Future<void> _waitForConnectingUiReady() async {
    await SchedulerBinding.instance.endOfFrame;
    await SchedulerBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 16));
  }

  /// 点击卡片：仅更新 ValueNotifier（只刷新被点中的那张卡），下一帧再连接。
  /// 独立于连接 await 的转圈兜底：底层连接挂起时 finally 永远不会执行。
  void _startConnectingCardGuard(String idUpper) {
    _connectingCardGuardTimer?.cancel();
    _connectingCardGuardTimer = Timer(const Duration(seconds: 35), () {
      if (!mounted) return;
      if (_connectingDeviceNotifier.value == idUpper) {
        debugPrint('⚠️ [设备卡片] 连接超时兜底，清除卡片转圈: $idUpper');
        _connectingDeviceNotifier.value = null;
        _endManualDeviceDetailOpen();
        _refreshBluetoothDialogUi();
      }
    });
  }

  void _beginDeviceCardConnect(
    String name,
    String id, {
    String? linkType,
  }) {
    if (id.isEmpty) return;
    // 断开进行中禁止重连：UI 8s 超时后后台 disconnect 仍可能误关新 socket
    if (_isDisconnecting) {
      debugPrint('⚠️ [连接] 正在断开中，忽略设备卡片连接请求');
      return;
    }
    if (_isRemoteDeviceId(id)) {
      unawaited(_openConnectionMethodDialog(_ConnectionPaneMode.remote));
      return;
    }
    final idUpper = id.toUpperCase();
    if (_connectingDeviceNotifier.value == idUpper) return;
    if (_isDtuDeviceId(id)) {
      final imei = _dtuImeiFromId(id);
      if (imei == null) return;
      _connectingDeviceNotifier.value = _dtuPersistId(imei).toUpperCase();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_connectDtuFromCard(imei, displayName: name));
      });
      return;
    }
    final isUsb = _isUsbDeviceId(id);
    if (isUsb &&
        _connectingDeviceNotifier.value != null &&
        _connectingDeviceNotifier.value != idUpper) {
      _connectionService.cancelPendingUsbLink(reason: 'card_switch');
    }
    _connectingDeviceNotifier.value = idUpper;
    _startConnectingCardGuard(idUpper);
    if (isUsb) {
      // 避免 USB 自动连接与手动点卡片竞态
      UsbAutoConnectService.instance.stop();
      UsbAutoConnectService.instance.resetSuppressions();
      _selectedUsbDevice = id;
    } else if (!_isUdpDeviceId(id, displayName: name) &&
        !_isTcpDeviceId(id, displayName: name) &&
        _supportsClassicBluetooth &&
        !_looksLikeBleRemoteId(id)) {
      // macOS 经典蓝牙：点击即预加载配对列表，避免首次连接时列表为空
      unawaited(_ensureClassicPairedLoadedForCard());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_executeDeviceCardConnect(
        name,
        id,
        isUsb: isUsb,
        linkType: linkType,
      ));
    });
  }

  /// 卡片点击连接经典蓝牙前，刷新系统已配对列表（macOS 等不会自动扫描）。
  Future<void> _ensureClassicPairedLoadedForCard() async {
    if (!_supportsClassicBluetooth) return;
    try {
      await _loadClassicBluetoothDevices();
    } catch (e) {
      debugPrint('⚠️ [设备卡片] 加载已配对经典蓝牙失败: $e');
    }
  }

  /// 在 UI 已显示转圈后执行实际连接。
  Future<void> _executeDeviceCardConnect(
    String name,
    String id, {
    required bool isUsb,
    String? linkType,
  }) async {
    if (_isRemoteDeviceId(id)) {
      _connectingCardGuardTimer?.cancel();
      _connectingDeviceNotifier.value = null;
      return;
    }
    if (!isUsb && _shouldOpenDeviceDetailForTap(id)) {
      _connectingCardGuardTimer?.cancel();
      _connectingDeviceNotifier.value = null;
      _openDeviceDetail(name, id);
      return;
    }
    // 卡片持久化 / 扫描结果里的链路类型优先。Android 的 BLE remoteId 同样是
    // MAC，不能再靠「是否 MAC」猜类型 —— 旧逻辑因此把已保存的 BLE 设备
    // 全部送到 SPP 的 createBond() 配对，且永远等不到连接就绪。
    final lastBtLink = _storageService.loadLastBluetoothLink();
    final linkKind = resolveBluetoothLinkKind(
      persistedLinkType: linkType,
      lastLinkDeviceId: lastBtLink.deviceId,
      lastLinkIsClassic: lastBtLink.isClassic,
      name: name,
      id: id,
    );
    final useBle = switch (linkKind) {
      BluetoothLinkKind.ble => true,
      BluetoothLinkKind.classic => false,
      // 信息不足时保留旧行为，避免影响 macOS / Windows 的既有链路。
      BluetoothLinkKind.unknown => _looksLikeBleRemoteId(id),
    };
    _beginManualDeviceDetailOpen();
    await _waitForConnectingUiReady();
    if (!mounted) return;
    try {
      if (isUsb) {
        await _connectSerial(
          openDetailDisplayName: name,
          openDetailDeviceId: id,
        );
      } else if (_isUdpDeviceId(id, displayName: name)) {
        await _connectUdpFromCard(id, displayName: name);
      } else if (_isTcpDeviceId(id, displayName: name)) {
        await _connectTcpFromCard(id, displayName: name);
      } else if (Platform.isWindows && useBle) {
        await _prepareWindowsBleConnect();
        await _connectWindowsBluetoothFromCard(id, displayName: name);
      } else if (useBle) {
        await _connectBluetoothFromCard(id, displayName: name);
      } else {
        await _ensureClassicPairedLoadedForCard();
        if (!mounted) return;
        await _connectClassicBluetooth(
          id,
          preferredDisplayName: name,
          fromDeviceCard: true,
        );
      }
    } finally {
      _connectingCardGuardTimer?.cancel();
      _endManualDeviceDetailOpen();
      _connectingDeviceNotifier.value = null;
      if (isUsb) {
        _isSerialConnecting = false;
        if (_usbAutoConnect) {
          UsbAutoConnectService.instance.start(_connectionService);
        }
      }
    }
  }

  Future<void> _connectUdpFromCard(String id, {String? displayName}) async {
    final parsed = _parseUdpLinkParams(id);
    if (parsed == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.udpConnectionFailed,
            ),
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _lastUdpConnectWasElrsBackpack = _isElrsBackpackDeviceId(id);
      _isUdpServerMode = parsed.serverMode;
      _udpHostController.text = parsed.host;
      _udpPortController.text = '${parsed.port}';
    });
    await _connectUdp();
  }

  Future<void> _connectTcpFromCard(String id, {String? displayName}) async {
    final parsed = _parseTcpLinkParams(id);
    if (parsed == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.tcpConnectionFailed,
            ),
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _tcpHostController.text = parsed.host;
      _tcpPortController.text = '${parsed.port}';
    });
    await _connectTcp();
  }

  Future<void> _connectBluetoothFromCard(String remoteId,
      {String? displayName}) async {
    _requestStopBluetoothScanWindow();
    try {
      // 重启后没有扫描上下文时 fromId() 得到的是「裸设备」，GATT 回调可能
      // 一直不触发。优先复用本次扫描拿到的真实 BluetoothDevice 对象。
      final idUpper = remoteId.trim().toUpperCase();
      BluetoothDevice device = BluetoothDevice.fromId(remoteId);
      for (final scanned in _bluetoothDevices) {
        if (scanned.remoteId.toString().toUpperCase() == idUpper) {
          device = scanned;
          break;
        }
      }
      final success = await _connectionService.connectBluetooth(device);
      if (!mounted) return;
      if (success) {
        final name = (displayName ?? '').trim().isNotEmpty
            ? displayName!.trim()
            : (device.platformName.isNotEmpty
                ? device.platformName
                : device.remoteId.toString());
        unawaited(_addPreviouslyConnectedBluetoothDevice(
          name,
          device.remoteId.toString(),
          linkType: 'BLE',
        ));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.bluetoothConnectionSuccess,
            ),
          ),
        );
        _scheduleOpenDeviceDetailAfterConnect(name, device.remoteId.toString());
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.bluetoothConnectionFailed,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bluetooth connect failed: $e')),
        );
      }
    } finally {
      _connectingCardGuardTimer?.cancel();
      if (mounted) {
        _connectingDeviceNotifier.value = null;
        setState(() => _isBluetoothListEnabled = true);
      }
    }
  }

  Future<void> _connectWindowsBluetoothFromCard(String deviceId,
      {String? displayName}) async {
    try {
      final success =
          await _connectionService.connectWindowsBluetooth(deviceId);
      if (!mounted) return;
      if (success) {
        final name = (displayName ?? '').trim().isNotEmpty
            ? displayName!.trim()
            : deviceId;
        unawaited(_addPreviouslyConnectedBluetoothDevice(
          name,
          deviceId,
          linkType: 'BLE',
        ));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.bluetoothConnectionSuccess,
            ),
          ),
        );
        _scheduleOpenDeviceDetailAfterConnect(name, deviceId);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.bluetoothConnectionFailed,
            ),
          ),
        );
      }
    } catch (e, st) {
      debugPrint('❌ [连接] Windows 蓝牙连接异常: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.bluetoothConnectionFailed,
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBluetoothListEnabled = true);
      }
    }
  }

  Future<void> _connectDtuFromCard(String imei, {String? displayName}) async {
    final l10n = AppLocalizations.of(context)!;
    final token = _storageService.getToken();
    if (token == null || token.isEmpty) {
      _connectingDeviceNotifier.value = null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.dtuCloudLoginRequired)),
      );
      return;
    }
    final id = _dtuPersistId(imei);
    await _waitForConnectingUiReady();
    if (!mounted) return;
    try {
      final ok = await _connectionService.connectDtuCloud(imei);
      if (!mounted) return;
      if (ok) {
        final name = (displayName ?? '').trim().isNotEmpty
            ? displayName!.trim()
            : _dtuDefaultDisplayName(imei);
        await _addPreviouslyConnectedDevice(name, id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.dtuCloudConnectionSuccess)),
          );
          _dismissConnectionMethodDialogIfOpen();
          _scheduleOpenDeviceDetailAfterConnect(name, id);
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.dtuCloudConnectionFailed)),
        );
      }
    } catch (e, st) {
      debugPrint('❌ [连接] 4G 云连接异常: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.dtuCloudConnectionFailed)),
        );
      }
    } finally {
      _connectingDeviceNotifier.value = null;
    }
  }

  /// Connection successful时调用：将设备加入左侧卡片并持久化（不限制名称，蓝牙/USB 都加入）
  Future<void> _addPreviouslyConnectedDevice(
    String name,
    String id, {
    String? linkType,
  }) async {
    await _storageService.addPreviouslyConnectedDevice(
      name,
      id,
      linkType: linkType,
    );
    if (mounted) {
      setState(() {
        _previouslyConnectedDevices =
            _storageService.loadPreviouslyConnectedDevices();
      });
    }
  }

  /// 等待蓝牙连接被协议层确认为「真正可用的连接」。
  ///
  /// `connectBluetooth()` 返回 true 只代表 GATT 连上并订阅了 notify：
  /// 手环、耳机、打印机、电视附近的 BLE 外设都会返回成功，但软件收不到
  /// 任何可识别的飞控协议帧。只有 ConnectionService 识别出 MAVLink / MSP /
  /// CRSF 等协议（`detectedProtocol != unknown`）才算真正
  /// 连接成功；期间断开、切到别的设备、或链路类型变化（BLE↔SPP）都判失败。
  Future<bool> _waitForBluetoothProtocolVerified(
    String id,
    String? linkType,
  ) async {
    final kind = (linkType ?? '').trim().toUpperCase();
    final wantClassic = kind == 'CLASSIC';
    final wantBle = kind == 'BLE';
    final deadline = DateTime.now().add(const Duration(seconds: 8));
    while (true) {
      if (!_connectionService.isConnected ||
          _connectionService.currentType != ConnectionType.bluetooth ||
          (!_connectionService.isClassicBluetooth && wantClassic) ||
          (_connectionService.isClassicBluetooth && wantBle) ||
          !_isDeviceCardCurrentConnection(id)) {
        return false;
      }
      if (_connectionService.detectedProtocol != ProtocolType.unknown) {
        return true;
      }
      if (DateTime.now().isAfter(deadline)) return false;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  /// 蓝牙设备专用：只有「软件真正连上 + 识别到飞控协议」才写入已保存设备。
  ///
  /// 普通 BLE 外设（耳机/手环/打印机）GATT 能连上但没有飞控协议，不保存；
  /// 扫描到但未连接的设备本来就不走这里（扫描列表也不再并入保存列表）。
  Future<void> _addPreviouslyConnectedBluetoothDevice(
    String name,
    String id, {
    String? linkType,
  }) async {
    final idNorm = id.trim().toUpperCase();
    if (idNorm.isEmpty) return;
    final key = '$idNorm|${(linkType ?? '').trim().toUpperCase()}';
    if (!_verifiedDeviceSaveKeys.add(key)) return;
    try {
      final verified = await _waitForBluetoothProtocolVerified(id, linkType);
      if (!verified) {
        debugPrint(
          '⏭️ [连接] 蓝牙未确认飞控协议，不写入已保存设备: $name ($id)',
        );
        return;
      }
      await _addPreviouslyConnectedDevice(name, id, linkType: linkType);
      debugPrint('💾 [连接] 蓝牙已确认飞控协议，保存设备: $name ($id)');
    } finally {
      _verifiedDeviceSaveKeys.remove(key);
    }
  }

  // ignore: unused_element
  Widget _buildHeader() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back, color: glass.onSurface),
            onPressed: () {
              if (widget.onBack != null) {
                widget.onBack!();
              } else {
                Navigator.pop(context);
              }
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.connectionSettings,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ignore: unused_element
  Widget _buildConnectionStatus() {
    return Consumer<TelemetryProvider>(
      builder: (context, provider, child) {
        final localizations = AppLocalizations.of(context)!;
        final isConnected = _connectionService.isConnected;
        final status = _connectionService.status;

        String statusText = localizations.notConnected;
        Color statusColor = AgcStatus.danger;
        IconData statusIcon = Icons.error_outline;

        if (_isDisconnecting) {
          statusText = localizations.disconnecting;
          statusColor = AgcStatus.warning;
          statusIcon = Icons.sync;
        } else if (isConnected) {
          statusText = localizations.connected;
          statusColor = AgcStatus.success;
          statusIcon = Icons.check_circle;
        } else if (status == ConnectionStatus.connecting) {
          statusText = localizations.connecting;
          statusColor = AgcStatus.warning;
          statusIcon = Icons.sync;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              localizations.connectionStatus,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () {
                if (isConnected && !_isDisconnecting) {
                  _disconnect();
                }
              },
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    // 图标放在浅灰色方块背景中
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(
                        statusIcon,
                        color: statusColor,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            statusText,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: 16,
                            ),
                          ),
                          if (!isConnected)
                            Text(
                              _getConnectionTypeName(
                                  _connectionService.currentType),
                              style: const TextStyle(
                                color: Color(0xFF999999),
                                fontSize: AgcType.bodySmall,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (isConnected)
                      const Icon(
                        Icons.arrow_downward,
                        color: Color(0xFF999999), // 箭头颜色，与主菜单界面一致
                        size: 16,
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ignore: unused_element
  Widget _buildBluetoothCard() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(Icons.bluetooth,
                    color: Theme.of(context).colorScheme.onSurface, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  AppLocalizations.of(context)!.bluetoothConnection,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 16,
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: (_isBluetoothSearching || _isClassicBtScanning)
                    ? null
                    : () {
                        _startBluetoothScan();
                        // Android：与 BLE 扫描并行预拉已配对列表。Windows：_startBluetoothScan 内已负责
                        // SPP 扫描与 getPairedDevices，此处再调会与原生通道并发，易触发不稳定。
                        if (Platform.isAndroid || Platform.isMacOS) {
                          _loadClassicBluetoothDevices();
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2196F3),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  minimumSize: const Size(80, 36),
                ),
                child: Text((_isBluetoothSearching || _isClassicBtScanning)
                    ? AppLocalizations.of(context)!.searching
                    : AppLocalizations.of(context)!.search),
              ),
            ],
          ),
          if (_isBluetoothDeviceListVisible ||
              (_isBluetoothSearching || _isClassicBtScanning) ||
              (_supportsClassicBluetooth && _classicBtDevices.isNotEmpty) ||
              ((Platform.isWindows || Platform.isMacOS) &&
                  _connectionService.isConnected &&
                  _connectionService.currentType == ConnectionType.bluetooth &&
                  _connectionService.isClassicBluetooth)) ...[
            const SizedBox(height: 12),
            if (_isBluetoothSearching || _isClassicBtScanning)
              Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: Row(
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(Color(0xFF2196F3)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      AppLocalizations.of(context)!.searching,
                      style: TextStyle(color: Colors.grey[400], fontSize: AgcType.bodySmall),
                    ),
                  ],
                ),
              ),
            if (!_isBluetoothSearching &&
                !_isClassicBtScanning &&
                _allBluetoothDevices.isEmpty)
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: Center(
                  child: Text(
                    AppLocalizations.of(context)!.noDevicesFound,
                    style: TextStyle(
                      color: Colors.grey[400],
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                ),
              )
            else
              Container(
                constraints: const BoxConstraints(maxHeight: 400),
                decoration: BoxDecoration(
                  color: glass.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                ),
                child: IgnorePointer(
                  ignoring: !_isBluetoothListEnabled,
                  child: Opacity(
                    opacity: _isBluetoothListEnabled ? 1.0 : 0.5,
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: _allBluetoothDevices.length,
                      itemBuilder: (context, index) {
                        final deviceInfo = _allBluetoothDevices[index];
                        final deviceName = deviceInfo['name'] ??
                            AppLocalizations.of(context)!.unknownDevice;
                        final deviceAddress = deviceInfo['address'] ?? '';
                        final deviceType = deviceInfo['type'] ?? 'Unknown';
                        final isBLE = deviceType == 'BLE';
                        final isClassic = deviceType == 'Classic';
                        final isConnectedClassic = isClassic &&
                            _isClassicSppConnectedForAddress(
                                deviceAddress.toString());

                        return ListTile(
                          leading: Icon(
                            isConnectedClassic
                                ? Icons.bluetooth_connected
                                : Icons.bluetooth,
                            color: isConnectedClassic
                                ? AgcStatus.success
                                : (isClassic
                                    ? const Color(0xFF9C27B0)
                                    : const Color(0xFF2196F3)),
                            size: 20,
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  deviceName,
                                  style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      fontSize: 14),
                                ),
                              ),
                              if (isConnectedClassic) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AgcStatus.success.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(AgcRadius.xs),
                                    border: Border.all(
                                        color: AgcStatus.success, width: 1),
                                  ),
                                  child: Text(
                                    AppLocalizations.of(context)!.connected,
                                    style: TextStyle(
                                      color: AgcStatus.success,
                                      fontSize: AgcType.micro,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isClassic
                                      ? const Color(0xFF9C27B0).withOpacity(0.2)
                                      : (isBLE
                                          ? const Color(0xFF2196F3)
                                              .withOpacity(0.2)
                                          : Colors.grey.withOpacity(0.2)),
                                  borderRadius: BorderRadius.circular(AgcRadius.xs),
                                  border: Border.all(
                                    color: isClassic
                                        ? const Color(0xFF9C27B0)
                                        : (isBLE
                                            ? const Color(0xFF2196F3)
                                            : Colors.grey),
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  isClassic
                                      ? AppLocalizations.of(context)!
                                          .classicBluetoothShort
                                      : (isBLE
                                          ? 'BLE'
                                          : AppLocalizations.of(context)!
                                              .unknown),
                                  style: TextStyle(
                                    color: isClassic
                                        ? const Color(0xFF9C27B0)
                                        : (isBLE
                                            ? const Color(0xFF2196F3)
                                            : Colors.grey),
                                    fontSize: AgcType.micro,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          subtitle: (!(isBLE &&
                                      _bleSubtitleDuplicatesTitle(
                                        deviceName.toString(),
                                        deviceAddress.toString(),
                                      )) &&
                                  deviceAddress.toString().isNotEmpty)
                              ? Text(
                                  deviceAddress,
                                  style: const TextStyle(
                                      color: Color(0xFF999999), fontSize: AgcType.bodySmall),
                                )
                              : null,
                          trailing: Icon(
                            Icons.chevron_right,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.8),
                            size: 16,
                          ),
                          onTap: () {
                            _beginBluetoothListDeviceConnect(deviceInfo);
                          },
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _connectClassicBluetooth(String address,
      {String? preferredDisplayName, bool fromDeviceCard = false}) async {
    if (!_supportsClassicBluetooth) return;

    final alreadyLinked = _connectionService.isConnected &&
        _connectionService.currentType == ConnectionType.bluetooth &&
        _connectionService.isClassicBluetooth &&
        ConnectionService.macAddressesMatch(
          _connectionService.classicBluetoothDeviceAddress,
          address,
        );
    if (alreadyLinked) {
      final display = (preferredDisplayName?.trim().isNotEmpty == true
              ? preferredDisplayName!.trim()
              : (_connectionService.classicBluetoothDisplayName ?? address))
          .trim();
      if (mounted) {
        _openDeviceDetail(display, address);
      }
      return;
    }

    // 检查设备是否在已配对列表中
    final isPaired =
        _classicBtDevices.any((d) => ConnectionService.macAddressesMatch(
              d['address']?.toString(),
              address,
            ));

    // 如果设备未配对，显示配对提示
    if (!isPaired) {
      if (mounted) {
        _showCustomAlert(
          context,
          AppLocalizations.of(context)!.deviceNotPaired,
          icon: Icons.bluetooth_searching,
          iconColor: AgcStatus.warning,
        );
      }
    }

    try {
      final success = await _connectionService.connectClassicBluetooth(
        address,
        displayName: preferredDisplayName,
      );
      if (mounted) {
        // 恢复UI状态，确保列表可以再次点击
        setState(() {
          _isBluetoothListEnabled = true;
        });

        if (success) {
          await _connectionService
              .refreshClassicBluetoothDisplayNameFromSystem();
          if (!mounted) return;
          final entry = _classicBtDevices
              .cast<Map<String, dynamic>>()
              .firstWhere(
                (d) => ConnectionService.macAddressesMatch(
                  d['address']?.toString(),
                  address,
                ),
                orElse: () => <String, dynamic>{'name': '', 'address': address},
              );
          final fromList = (entry['name'] ?? '').toString().trim();
          final fromSvc =
              _connectionService.classicBluetoothDisplayName?.trim() ?? '';
          String best;
          final pref = preferredDisplayName?.trim() ?? '';
          if (pref.isNotEmpty && !_looksLikeStrictBleMac(pref)) {
            best = pref;
          } else if (fromSvc.isNotEmpty) {
            best = fromSvc;
          } else if (fromList.isNotEmpty &&
              fromList.toUpperCase() != address.toUpperCase() &&
              !_looksLikeStrictBleMac(fromList)) {
            best = fromList;
          } else {
            best = address;
          }
          unawaited(_addPreviouslyConnectedBluetoothDevice(
            best,
            address,
            linkType: 'Classic',
          ));
          if (!mounted) return;
          if (fromDeviceCard) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  AppLocalizations.of(context)!
                      .classicBluetoothConnectionSuccess,
                ),
              ),
            );
            _dismissConnectionMethodDialogIfOpen();
            _scheduleOpenDeviceDetailAfterConnect(best, address);
          } else {
            final hadDialog = _connectionDialogSetState != null;
            _dismissConnectionMethodDialogIfOpen();
            if (!hadDialog) {
              _showCustomAlert(
                context,
                AppLocalizations.of(context)!.classicBluetoothConnectionSuccess,
                icon: Icons.check_circle,
                iconColor: AgcStatus.success,
              );
            }
            _scheduleOpenDeviceDetailAfterConnect(best, address);
          }
        } else {
          // 检查是否是配对失败
          String errorMessage =
              _connectionService.lastClassicBtConnectError?.trim().isNotEmpty ==
                      true
                  ? _connectionService.lastClassicBtConnectError!.trim()
                  : (Platform.isWindows
                      ? AppLocalizations.of(context)!
                          .sppBluetoothConnectionFailedDetailed
                      : AppLocalizations.of(context)!
                          .classicBluetoothConnectionFailed);
          _showConnectFeedback(
            errorMessage,
            icon: Icons.error_outline,
            iconColor: AgcStatus.danger,
          );
        }
      }
    } catch (e) {
      // 处理配对失败等异常
      if (mounted) {
        // 恢复UI状态
        setState(() {
          _isBluetoothListEnabled = true;
        });

        String errorMessage =
            AppLocalizations.of(context)!.classicBluetoothConnectionFailed;
        if (e.toString().contains('PAIRING_FAILED') ||
            e.toString().contains('pair')) {
          errorMessage = AppLocalizations.of(context)!.devicePairingFailedRetry;
        } else if (Platform.isWindows) {
          errorMessage = AppLocalizations.of(context)!
              .sppBluetoothConnectionException('$e');
        }
        _showConnectFeedback(
          errorMessage,
          icon: Icons.error_outline,
          iconColor: AgcStatus.danger,
        );
      }
    } finally {
      // 无论Connection successful还是失败，都恢复列表使能状态
      if (mounted) {
        setState(() {
          _isBluetoothListEnabled = true;
        });
      }
    }
  }

  // ignore: unused_element
  Widget _buildSerialCard() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    // 排序只算一次：飞控口在前、蓝牙 SPP 残影在后（见 UsbPortPriority）。
    final sortedUsbDevices = _usbPortDeviceOptions();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(Icons.usb,
                    color: Theme.of(context).colorScheme.onSurface, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  AppLocalizations.of(context)!.usbSerialConnection,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 16,
                  ),
                ),
              ),
              // Windows/Linux/Android平台都支持串口连接
              if (supportsDesktopSerialUsb || supportsNativeUsbMethodChannel)
                ElevatedButton(
                  onPressed: (_connectionService.isConnected &&
                          _connectionService.currentType == ConnectionType.usb)
                      ? (_isDisconnecting ? null : _disconnect)
                      : (_isSerialConnecting ? null : _connectSerial),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4CAF50),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    minimumSize: const Size(60, 32),
                  ),
                  child: Text(
                    _connectionService.isConnected &&
                            _connectionService.currentType == ConnectionType.usb
                        ? (_isDisconnecting
                            ? AppLocalizations.of(context)!.disconnecting
                            : AppLocalizations.of(context)!.disconnect)
                        : (_isSerialConnecting
                            ? AppLocalizations.of(context)!.connecting
                            : AppLocalizations.of(context)!.connect),
                  ),
                ),
            ],
          ),
          // Windows/Linux/Android平台都支持串口连接
          if (supportsDesktopSerialUsb || supportsNativeUsbMethodChannel) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ElevatedButton(
                  onPressed: _isUsbRefreshing
                      ? null
                      : () => _refreshSerialDevices(showEmptyHint: true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2196F3),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    minimumSize: const Size(80, 32),
                  ),
                  child: _isUsbRefreshing
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                                Theme.of(context).colorScheme.onPrimary),
                          ),
                        )
                      : Text(AppLocalizations.of(context)!.refreshDevice),
                ),
                DropdownButton<int>(
                  value: _usbBaudrate,
                  items: [
                    1200,
                    2400,
                    4800,
                    9600,
                    19200,
                    38400,
                    57600,
                    111100,
                    115200,
                    230400,
                    256000,
                    460800,
                    500000,
                    921600,
                    1500000,
                  ]
                      .map((baud) => DropdownMenuItem(
                            value: baud,
                            child: Text(
                              '$baud',
                            ),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        _usbBaudrate = value;
                      });
                    }
                  },
                  dropdownColor: AppTheme.dropdownMenuBackground(context),
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 14),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!
                        .usbAutoConnectFlightController,
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: AgcType.bodySmall,
                      height: 1.25,
                    ),
                  ),
                ),
                Switch(
                  value: _usbAutoConnect,
                  onChanged: (v) async {
                    await _storageService.setUsbAutoConnectEnabled(v);
                    if (mounted) {
                      setState(() => _usbAutoConnect = v);
                    }
                    if (v) {
                      _connectionService.clearUserManuallyDisconnectedUsb();
                      _kickUsbAutoConnect();
                    }
                  },
                ),
              ],
            ),
            if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context)!.usbResetWithDtrRtsOnConnect,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.bodySmall,
                        height: 1.25,
                      ),
                    ),
                  ),
                  Switch(
                    value: _usbSerialResetOnConnect,
                    onChanged: (v) async {
                      await _storageService.init();
                      await _storageService.setBool(
                          'usb_serial_reset_on_connect', v);
                      if (mounted) {
                        setState(() => _usbSerialResetOnConnect = v);
                      }
                    },
                  ),
                ],
              ),
            ],
            if (_usbDevices.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                constraints: const BoxConstraints(maxHeight: 200),
                decoration: BoxDecoration(
                  color: glass.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: sortedUsbDevices.length,
                  itemBuilder: (context, index) {
                    final device = sortedUsbDevices[index];
                    final deviceName = device['name'] ??
                        AppLocalizations.of(context)!.unknownDevice;
                    final deviceType = device['type'] ?? 'USB'; // 设备类型：USB或蓝牙
                    final isSelected = _selectedUsbDevice == deviceName;
                    final displayText = _usbDevicePortDropdownLabel(device);
                    final isBluetooth =
                        deviceType == 'Bluetooth' || deviceType == '蓝牙';

                    return ListTile(
                      title: Row(
                        children: [
                          // 飞控口给一个明确的图标，用户一眼能看出「这个才是飞机」。
                          if (UsbPortPriority.tierOf(
                                device,
                                cachedFcName: _cachedUsbFcName(device),
                              ) ==
                              UsbPortTier.flightController) ...[
                            const Icon(
                              Icons.flight,
                              size: 16,
                              color: AgcStatus.success,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              displayText,
                              style: TextStyle(
                                color: isSelected
                                    ? AgcStatus.success
                                    : glass.onSurface,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          // Windows平台：如果是蓝牙串口，显示蓝牙图标
                          if (Platform.isWindows && isBluetooth) ...[
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.bluetooth,
                              color: Color(0xFF2196F3),
                              size: 18,
                            ),
                          ],
                        ],
                      ),
                      trailing: isSelected
                          ? const Icon(Icons.check,
                              color: AgcStatus.success, size: 20)
                          : null,
                      onTap: () {
                        setState(() {
                          _selectedUsbDevice = deviceName;
                        });
                      },
                    );
                  },
                ),
              ),
            ] else if (!_isUsbRefreshing) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: Center(
                  child: Text(
                    AppLocalizations.of(context)!.noUsbDevicesFound,
                    style: TextStyle(
                      color: Colors.grey[400],
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                ),
              ),
            ],
          ],
          // Windows/Linux平台也支持串口连接，移除警告
        ],
      ),
    );
  }

  void _kickUsbAutoConnect() {
    if (!_usbAutoConnect) return;
    if (_connectionService.status == ConnectionStatus.connected ||
        _connectionService.status == ConnectionStatus.connecting) {
      return;
    }
    _connectionService.clearUserManuallyDisconnectedUsb();
    UsbAutoConnectService.instance.resetSuppressions(connectImmediately: true);
    UsbAutoConnectService.instance.start(_connectionService);
    unawaited(UsbAutoConnectService.instance.tick());
  }

  void _startSerialDeviceAutoRefresh() {
    _serialDeviceAutoRefreshTimer?.cancel();
    unawaited(_pollSerialDevices());
    _serialDeviceAutoRefreshTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        if (_activeConnectionDialogMode == _ConnectionPaneMode.serial) {
          unawaited(_pollSerialDevices());
        }
      },
    );
  }

  Future<void> _pollSerialDevices() async {
    if (!mounted ||
        _serialRefreshInFlight != null ||
        (!supportsDesktopSerialUsb && !supportsNativeUsbMethodChannel)) {
      return;
    }
    try {
      final devices = await _connectionService.getUsbDevices();
      if (!mounted) return;
      if (_serialDeviceListSignature(devices) ==
          _serialDeviceListSignature(_usbDevices)) {
        return;
      }
      setState(() {
        _usbDevices = devices;
        _syncSelectedUsbPortWithDevices();
      });
      // 端口下拉在 showDialog 的 StatefulBuilder 里，本页 setState 不会重建它；
      // 不转调的话，首次打开拿到的「裸 COM/蓝牙残影」快照会一直停在界面上。
      _connectionDialogSetState?.call(() {});
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [串口] 自动刷新设备列表失败: $e');
      }
    }
  }

  String _serialDeviceListSignature(List<Map<String, dynamic>> devices) {
    final rows = devices.map((device) {
      return [
        device['name'],
        device['description'],
        device['vendorId'],
        device['productId'],
        device['serialNumber'],
        device['type'],
      ].join('\u0001');
    }).toList()
      ..sort();
    return rows.join('\u0002');
  }

  Future<void> _refreshSerialDevices({
    bool showEmptyHint = true,
    bool kickAutoConnect = true,
  }) async {
    // Windows/Linux/Android平台都支持串口
    if (!supportsDesktopSerialUsb && !supportsNativeUsbMethodChannel) return;

    final existingRefresh = _serialRefreshInFlight;
    if (existingRefresh != null) {
      await existingRefresh;
      return;
    }

    final generation = ++_serialRefreshGeneration;
    final refresh = _refreshSerialDevicesInner(
      generation: generation,
      showEmptyHint: showEmptyHint,
      kickAutoConnect: kickAutoConnect,
    );
    _serialRefreshInFlight = refresh;
    try {
      await refresh;
    } finally {
      if (identical(_serialRefreshInFlight, refresh)) {
        _serialRefreshInFlight = null;
      }
    }
  }

  Future<void> _refreshSerialDevicesInner({
    required int generation,
    required bool showEmptyHint,
    required bool kickAutoConnect,
  }) async {
    if (!mounted || generation != _serialRefreshGeneration) return;
    setState(() {
      _usbDevices = [];
      _isUsbRefreshing = true;
    });
    _connectionDialogSetState?.call(() {});

    try {
      debugPrint('🔄 [串口] 开始刷新串口设备列表...');
      final devices = await _connectionService.getUsbDevices();
      debugPrint('🔄 [串口] 获取到 ${devices.length} 个设备');

      if (!mounted || generation != _serialRefreshGeneration) return;
      setState(() {
        _usbDevices = devices;
        _isUsbRefreshing = false;
        _syncSelectedUsbPortWithDevices();
      });
      _connectionDialogSetState?.call(() {});

      if (kickAutoConnect) {
        _kickUsbAutoConnect();
      }

      if (showEmptyHint && devices.isEmpty && supportsDesktopSerialUsb) {
        // 桌面端如果没有找到设备，给出提示
        if (!mounted || generation != _serialRefreshGeneration) return;
        _showCustomAlert(
          context,
          AppLocalizations.of(context)!.noSerialDevicesFound,
          icon: Icons.info_outline,
          iconColor: AgcStatus.warning,
          duration: const Duration(seconds: 5),
        );
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [串口] 刷新串口设备列表错误: $e');
      debugPrint('堆栈: $stackTrace');
      if (!mounted || generation != _serialRefreshGeneration) return;
      setState(() {
        _isUsbRefreshing = false;
      });
      _connectionDialogSetState?.call(() {});

      _showCustomAlert(
        context,
        '${AppLocalizations.of(context)!.refreshSerialDeviceListFailed}: $e',
        icon: Icons.error_outline,
        iconColor: AgcStatus.danger,
      );
    }
  }

  /// 串口连接失败的可见原因。
  ///
  /// 原生 `openPort` 只回错误码（`windows/runner/virtual_serial_bridge_handler.cpp:135-145`），
  /// 以前这些码只进 `debugPrint`，用户只看到「USB 串口连接失败」。
  /// 这里按码翻译成一句话的原因；处置建议与原生 message 只进日志，
  /// 因为提示条只有一行，长文案会被截断。
  String _usbConnectFailureText(BuildContext context) {
    final base = AppLocalizations.of(context)!.usbSerialConnectionFailed;
    final code = _connectionService.lastUsbConnectErrorCode;
    final detail = _connectionService.lastUsbConnectErrorDetail;
    final port = _selectedUsbDevice ?? '';
    String hint;
    switch (code) {
      case 'ACCESS_DENIED':
        hint = AppText.tr(
          '端口 $port 被其它程序占用或无权限访问。请关闭 HiMOS、官方 INAV 配置器、串口助手等占用该口的程序后重试。',
          'Port $port is busy or access is denied. Close HiMOS / iNav Configurator / serial monitors holding the port, then retry.',
        );
        break;
      case 'PORT_NOT_FOUND':
        hint = AppText.tr(
          '端口 $port 已不存在，设备可能已拔出或驱动未就绪。请重新插拔后点「刷新设备」。',
          'Port $port no longer exists. The device may be unplugged or its driver not ready. Re-plug and press Refresh devices.',
        );
        break;
      case 'TIMEOUT':
        hint = AppText.tr(
          '打开 $port 超时（>10s）。请确认设备未被其它程序占用，并尝试以管理员身份运行。',
          'Timed out opening $port (>10s). Make sure no other app holds the port and try running as administrator.',
        );
        break;
      case 'INVALID_ARGUMENT':
        hint = AppText.tr(
          '端口名无效（$port）。请在列表中重新选择端口。',
          'Invalid port name ($port). Pick the port again from the list.',
        );
        break;
      default:
        hint = AppText.tr(
          '端口 $port 打开失败（OPEN_FAILED）。请检查 USB 线缆 / 驱动，或换一个 USB 口重试。',
          'Failed to open $port (OPEN_FAILED). Check the USB cable / driver, or try another USB port.',
        );
    }
    // 提示条只放第一句（原因），后面的处置建议与原生 message 只进日志：
    // 一行宽度放不下整段，截断后反而丢失重点。
    final full = '$base：$hint'
        '${detail == null || detail.isEmpty ? '' : '（$detail）'}';
    if (code != null || detail != null) {
      debugPrint('[USB连接失败] code=$code detail=$detail → $full');
    }
    return '$base：${firstSentenceOf(hint)}';
  }

  Future<bool> _connectSerial({
    String? openDetailDisplayName,
    String? openDetailDeviceId,
  }) async {
    if (_isSerialConnecting) return false;
    setState(() => _isSerialConnecting = true);
    _beginManualDeviceDetailOpen();
    // Windows/Linux/Android平台都支持串口
    if (!supportsDesktopSerialUsb && !supportsNativeUsbMethodChannel) {
      _endManualDeviceDetailOpen();
      return false;
    }
    if (_selectedUsbDevice == null || _selectedUsbDevice!.isEmpty) {
      _syncSelectedUsbPortWithDevices();
    }
    if (_selectedUsbDevice == null || _selectedUsbDevice!.isEmpty) {
      _showCustomAlert(
        context,
        AppLocalizations.of(context)!.pleaseSelectUsbDevice,
        icon: Icons.warning,
        iconColor: AgcStatus.warning,
      );
      _endManualDeviceDetailOpen();
      return false;
    }
    final activeType = _connectionService.currentType;
    final activeStatus = _connectionService.status;
    final linkOverride = _storageService.getInt('link_protocol_override', 0);
    final selectedMatches = _usbDevices
        .where((e) =>
            (e['path'] ?? e['name'] ?? '').toString() == _selectedUsbDevice)
        .toList();
    if (kDebugMode) {
      debugPrint(
          '🔎 [USB连接请求] selected=$_selectedUsbDevice baud=$_usbBaudrate override=$linkOverride activeType=$activeType status=$activeStatus matches=${selectedMatches.length}');
    }
    // 调试/联调阶段：connectUsb 内部会先断开其它链路，无需在此拦截。
    try {
      final success = await _connectionService
          .connectUsb(_selectedUsbDevice!, _usbBaudrate)
          .timeout(
        const Duration(seconds: 25),
        onTimeout: () {
          debugPrint('⚠️ [USB] connectUsb 超时(25秒)');
          return false;
        },
      );
      if (mounted) {
        if (success) {
          final deviceId = openDetailDeviceId ?? _selectedUsbDevice!;
          final persistName = _resolveUsbConnectedDisplayName(deviceId);
          final detailTitle = openDetailDisplayName ?? deviceId;
          await _addPreviouslyConnectedDevice(persistName, deviceId);
          if (mounted) {
            setState(() {});
            _rememberUsbPortFlightControllerName(deviceId);
            _dismissConnectionMethodDialogIfOpen();
            _scheduleOpenDeviceDetailAfterConnect(detailTitle, deviceId);
          }
          return true;
        } else {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                duration: const Duration(seconds: 6),
                content: Text(
                  _usbConnectFailureText(context),
                ),
              ),
            );
          }
          return false;
        }
      }
      return false;
    } finally {
      _endManualDeviceDetailOpen();
      if (mounted) {
        setState(() => _isSerialConnecting = false);
      }
    }
  }

  // ignore: unused_element
  Widget _buildTcpCard() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.outlineVariant.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              // 图标放在浅灰色方块背景中
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: glass.surfaceContainerHighest, // 跟随主题
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(Icons.lan, color: glass.onSurface, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  AppLocalizations.of(context)!.tcpConnectionTitle,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 16,
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: (_connectionService.isConnected &&
                        _connectionService.currentType == ConnectionType.tcp)
                    ? (_isDisconnecting ? null : _disconnect)
                    : (_isTcpConnecting ? null : _connectTcp),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4CAF50),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  minimumSize: const Size(80, 36),
                ),
                child: Text(
                  _connectionService.isConnected &&
                          _connectionService.currentType == ConnectionType.tcp
                      ? (_isDisconnecting
                          ? AppLocalizations.of(context)!.disconnecting
                          : AppLocalizations.of(context)!.disconnect)
                      : (_isTcpConnecting
                          ? AppLocalizations.of(context)!.connecting
                          : AppLocalizations.of(context)!.connect),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                width: 80,
                child: Text(
                  AppLocalizations.of(context)!.hostAddress,
                  style: TextStyle(
                    color: glass.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: _tcpHostController,
                  style:
                      TextStyle(color: Theme.of(context).colorScheme.onSurface),
                  decoration: InputDecoration(
                    hintText: '192.168.1.1',
                    hintStyle: TextStyle(color: glass.onSurfaceVariant),
                    filled: true,
                    fillColor:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.all(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(
                width: 80,
                child: Text(
                  'Port',
                  style: TextStyle(
                    color: Color(0xFFCCCCCC),
                    fontSize: 14,
                  ),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: _tcpPortController,
                  keyboardType: TextInputType.number,
                  style:
                      TextStyle(color: Theme.of(context).colorScheme.onSurface),
                  decoration: InputDecoration(
                    hintText: '14550',
                    hintStyle: const TextStyle(color: Color(0xFF666666)),
                    filled: true,
                    fillColor:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.all(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Text(
            AppLocalizations.of(context)!.multiDeviceAdditionalTcpConnection,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<List<VehicleConnectionInfo>>(
            valueListenable: _connectionService.secondaryVehiclesNotifier,
            builder: (context, list, _) {
              if (list.isEmpty) {
                return const SizedBox.shrink();
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...list.map((v) => Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${v.displayName}${v.systemId != null ? " (sys ${v.systemId})" : ""}',
                                style: TextStyle(
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () async {
                                await _connectionService.removeSecondary(v.id);
                                if (mounted) setState(() {});
                              },
                              child: Text(
                                  AppLocalizations.of(context)!.disconnect),
                            ),
                          ],
                        ),
                      )),
                ],
              );
            },
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            icon: const Icon(Icons.add, size: 18),
            label:
                Text(AppLocalizations.of(context)!.addAsMultiDeviceConnection),
            onPressed: _isTcpConnecting
                ? null
                : () async {
                    final host = _tcpHostController.text.trim();
                    final port = int.tryParse(_tcpPortController.text.trim());
                    if (host.isEmpty || port == null) {
                      _showCustomAlert(
                          context,
                          AppLocalizations.of(context)!
                              .pleaseEnterValidHostAndPort,
                          icon: Icons.warning_amber,
                          iconColor: AgcStatus.warning);
                      return;
                    }
                    final id =
                        await _connectionService.addSecondaryTcp(host, port);
                    if (!mounted) return;
                    setState(() {});
                    if (id != null) {
                      _showCustomAlert(
                          context,
                          AppLocalizations.of(context)!
                              .addedHostPort('$host:$port'),
                          icon: Icons.check_circle,
                          iconColor: AgcStatus.success);
                    } else {
                      _showCustomAlert(
                          context, AppLocalizations.of(context)!.addFailed,
                          icon: Icons.error_outline,
                          iconColor: AgcStatus.danger);
                    }
                  },
          ),
        ],
      ),
    );
  }

  // ignore: unused_element
  Widget _buildUdpCard() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.outlineVariant.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              // 图标放在浅灰色方块背景中
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: glass.surfaceContainerHighest, // 跟随主题
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(Icons.wifi, color: glass.onSurface, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  AppLocalizations.of(context)!.udpConnectionTitle,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 16,
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: (_connectionService.isConnected &&
                        _connectionService.currentType == ConnectionType.udp)
                    ? (_isDisconnecting ? null : _disconnect)
                    : (_isUdpConnecting ? null : _connectUdp),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF9800),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  minimumSize: const Size(80, 36),
                ),
                child: Text(
                  _connectionService.isConnected &&
                          _connectionService.currentType == ConnectionType.udp
                      ? (_isDisconnecting
                          ? AppLocalizations.of(context)!.disconnecting
                          : AppLocalizations.of(context)!.disconnect)
                      : (_isUdpConnecting
                          ? AppLocalizations.of(context)!.connecting
                          : AppLocalizations.of(context)!.connect),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                width: 80,
                child: Text(
                  AppLocalizations.of(context)!.udpMode,
                  style: TextStyle(
                    color: Color(0xFFCCCCCC),
                    fontSize: 14,
                  ),
                ),
              ),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: glass.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(AgcRadius.sm),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              _isUdpServerMode = true;
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _isUdpServerMode
                                  ? const Color(0xFF00BFFF)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(AgcRadius.sm),
                            ),
                            child: Text(
                              AppLocalizations.of(context)!.serverMode,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _isUdpServerMode
                                    ? Theme.of(context).colorScheme.onPrimary
                                    : glass.onSurfaceVariant,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              _isUdpServerMode = false;
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: !_isUdpServerMode
                                  ? const Color(0xFF00BFFF)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(AgcRadius.sm),
                            ),
                            child: Text(
                              AppLocalizations.of(context)!.clientMode,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: !_isUdpServerMode
                                    ? Theme.of(context).colorScheme.onPrimary
                                    : glass.onSurfaceVariant,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (!_isUdpServerMode) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  width: 80,
                  child: Text(
                    AppLocalizations.of(context)!.hostAddress,
                    style: TextStyle(
                      color: Color(0xFFCCCCCC),
                      fontSize: 14,
                    ),
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: _udpHostController,
                    style: TextStyle(color: glass.onSurface),
                    decoration: InputDecoration(
                      hintText: '192.168.1.1',
                      hintStyle: const TextStyle(color: Color(0xFF666666)),
                      filled: true,
                      fillColor: glass.surfaceContainerHighest,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AgcRadius.sm),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.all(8),
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(
                width: 80,
                child: Text(
                  'Port',
                  style: TextStyle(
                    color: Color(0xFFCCCCCC),
                    fontSize: 14,
                  ),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: _udpPortController,
                  keyboardType: TextInputType.number,
                  style: TextStyle(color: glass.onSurface),
                  decoration: InputDecoration(
                    hintText: '14550',
                    hintStyle: const TextStyle(color: Color(0xFF666666)),
                    filled: true,
                    fillColor: glass.surfaceContainerHighest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.all(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.info_outline,
                size: 16,
                color: Color(0xFFFF9800),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  _isUdpServerMode
                      ? AppLocalizations.of(context)!.serverModeDescription
                      : AppLocalizations.of(context)!.clientModeDescription,
                  style: const TextStyle(
                    color: Color(0xFFFF9800),
                    fontSize: AgcType.bodySmall,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              Localizations.localeOf(context).languageCode.startsWith('zh')
                  ? AppText.ui('启动时自动 UDP 监听 14550')
                  : 'Auto UDP listen 14550 at startup',
              style: TextStyle(color: glass.onSurface, fontSize: 14),
            ),
            subtitle: Text(
              Localizations.localeOf(context).languageCode.startsWith('zh')
                  ? AppText.ui('类似 QGC AutoConnect；未保存连接类型时生效')
                  : 'QGC-style; when no saved connection type',
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
            ),
            value: _autoConnectUdpListen,
            activeColor: const Color(0xFF00BFFF),
            onChanged: (v) async {
              setState(() => _autoConnectUdpListen = v);
              await _storageService.setAutoConnectUdpListenEnabled(v);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _startBluetoothScan() async {
    if (_isBluetoothSearching) return;

    // 立即更新开关状态，避免 await 断开连接期间 Switch 因 value 未变而弹回
    _afterBluetoothDevicesChanged(() {
      _isBluetoothSearching = true;
      _isBluetoothDeviceListVisible = true;
      // 不再 clear：保留上一轮扫到的 BluetoothDevice 对象，卡片不闪、也不用
      // BluetoothDevice.fromId() 重新构造裸设备（那会让 FBP 的服务缓存失效）。
      // 只清「本次扫描发现」标记，让"未在附近"的判定从新一轮重新计。
      _currentBluetoothScanDiscoveredIds.clear();
      // 防止长时间反复扫描无限堆积：只保留最近 40 个。
      if (_bluetoothDevices.length > 40) {
        _bluetoothDevices.removeRange(0, _bluetoothDevices.length - 40);
      }
    });

    // 进面板不再主动断开现有蓝牙链路。
    // 旧逻辑在这里 disconnectSilently() + 等 500ms，等于「想看一眼设备列表，先把
    // 正在用的飞控踢掉」，重连还要再吃 FBP 的 2s 断开规避延迟。
    // 换设备的断开交给 connectBluetooth() 里的 _disconnectIfNeededBeforeConnect()，
    // 它会按「同设备 / 异设备」精确判断，扫描本身不需要独占适配器。

    if (!mounted) return;

    try {
      // Windows平台使用 Windows 蓝牙服务进行扫描
      if (Platform.isWindows) {
        try {
          setState(() {
            _windowsBtDevices.clear();
            _classicBtDevices.clear(); // 清空经典蓝牙设备列表
          });

          final windowsBtService = WindowsBluetoothService();
          windowsBtService.initialize();

          // 先拉已配对 BLE（C++ GetBondedDevices；未广播时仍可有 AET-H743-AIR-ble 等名称）
          try {
            final bondedEarly = await windowsBtService.getBondedDevices();
            if (mounted && bondedEarly.isNotEmpty) {
              _afterBluetoothDevicesChanged(() {
                for (final device in bondedEarly) {
                  _upsertWindowsBleDevice(device);
                }
              });
            }
          } catch (e) {
            debugPrint('获取已配对BLE设备(扫描前)失败: $e');
          }

          // 订阅BLE设备发现事件
          _windowsBtScanSubscription =
              windowsBtService.onDeviceFound.listen((device) {
            if (mounted) {
              _afterBluetoothDevicesChanged(() {
                _upsertWindowsBleDevice(device);
                _markBluetoothDiscoveredInCurrentScan(device.deviceId);
              });
            }
          });

          // 开始 BLE 扫描（先 BLE，避免与经典蓝牙 Inquiry 争用适配器）
          final success = await windowsBtService.startScan();
          if (!success) {
            throw Exception('Failed to start BLE scan');
          }

          // 等待 BLE 扫描完成（10秒）
          await Future.delayed(const Duration(seconds: 10));

          // 停止 BLE 扫描
          await windowsBtService.stopScan();
          await _windowsBtScanSubscription?.cancel();
          _windowsBtScanSubscription = null;

          // BLE 结束后再拉取经典蓝牙（已配对/已记住，不发起 Inquiry）
          try {
            _connectionService.getClassicBtChannel
                .setMethodCallHandler((call) async {
              if (call.method == 'onDeviceFound') {
                final deviceData = call.arguments as Map<dynamic, dynamic>?;
                if (deviceData != null && mounted) {
                  final deviceName =
                      deviceData['name']?.toString() ?? 'Unknown Device';
                  final deviceAddress = deviceData['address']?.toString() ?? '';

                  if (deviceAddress.isEmpty) {
                    return;
                  }

                  _afterBluetoothDevicesChanged(() {
                    final addressUpper = deviceAddress.toUpperCase();
                    final exists = _classicBtDevices.any((d) =>
                        (d['address'] ?? '').toString().toUpperCase() ==
                        addressUpper);

                    if (!exists) {
                      _classicBtDevices.add({
                        'name': deviceName,
                        'address': deviceAddress,
                        'type': 'Classic',
                      });
                      debugPrint(
                          '✅ [Windows SPP蓝牙] 发现设备: $deviceName ($deviceAddress)');
                    }
                    _markBluetoothDiscoveredInCurrentScan(deviceAddress);
                  });
                }
              }
            });

            await _connectionService.getClassicBtChannel
                .invokeMethod('startScan');
            debugPrint('✅ [Windows SPP蓝牙] 扫描已启动');
            await Future.delayed(const Duration(seconds: 10));
            await _connectionService.getClassicBtChannel
                .invokeMethod('stopScan');
            debugPrint('✅ [Windows SPP蓝牙] 扫描已停止');
          } catch (e) {
            debugPrint('⚠️ [Windows SPP蓝牙] 扫描失败: $e');
          }

          // 同时获取已配对设备（BLE）
          try {
            final bondedDevices = await windowsBtService.getBondedDevices();
            if (mounted) {
              _afterBluetoothDevicesChanged(() {
                for (var device in bondedDevices) {
                  _upsertWindowsBleDevice(device);
                }
              });
            }
          } catch (e) {
            debugPrint('获取已配对BLE设备失败: $e');
          }

          // 获取已配对的SPP蓝牙设备
          try {
            final result = await _connectionService.getClassicBtChannel
                .invokeMethod<List>('getPairedDevices')
                .timeout(const Duration(seconds: 5));
            if (result != null) {
              final List<Map<String, dynamic>> devices = [];
              for (var item in result) {
                if (item is Map) {
                  try {
                    final deviceMap = <String, dynamic>{};
                    item.forEach((key, value) {
                      deviceMap[key.toString()] = value;
                    });
                    deviceMap['type'] = 'Classic';
                    devices.add(deviceMap);
                  } catch (e) {
                    debugPrint('转换SPP设备信息失败: $e');
                  }
                }
              }

              if (mounted) {
                _afterBluetoothDevicesChanged(() {
                  for (var device in devices) {
                    final address =
                        (device['address'] ?? '').toString().toUpperCase();
                    if (!_classicBtDevices.any((d) =>
                        (d['address'] ?? '').toString().toUpperCase() ==
                        address)) {
                      _classicBtDevices.add(device);
                      debugPrint(
                          '✅ [Windows SPP蓝牙] 已配对设备: ${device['name']} ($address)');
                    }
                  }
                });
              }
            }
          } catch (e) {
            debugPrint('获取已配对SPP设备失败: $e');
          }
        } catch (e) {
          debugPrint('Bluetooth scan failed on Windows: $e');
          if (mounted) {
            _showCustomAlert(
              context,
              'Bluetooth scan failed on Windows: $e',
              icon: Icons.error_outline,
              iconColor: AgcStatus.danger,
            );
          }
        }
        if (mounted) {
          _bluetoothUiRefreshTimer?.cancel();
          setState(() {
            _isBluetoothSearching = false;
          });
          _refreshBluetoothDialogUi();
        }
        return;
      }

      // Linux平台flutter_blue_plus支持有限，检查平台支持
      if (Platform.isLinux) {
        // Linux平台可能不支持BLE扫描，尝试获取已配对设备
        try {
          final bondedDevices = await FlutterBluePlus.bondedDevices;
          if (mounted) {
            setState(() {
              for (var device in bondedDevices) {
                final deviceName = device.platformName;
                if (deviceName.isNotEmpty &&
                    deviceName != 'Unknown Device' &&
                    deviceName != 'Unknown Device') {
                  if (!_bluetoothDevices
                      .any((d) => d.remoteId == device.remoteId)) {
                    _bluetoothDevices.add(device);
                  }
                }
              }
            });
          }
        } catch (e) {
          debugPrint('Linux平台获取已配对设备失败: $e');
          if (mounted) {
            _showCustomAlert(
              context,
              'Bluetooth scan capability is limited on Linux. Please use paired devices.',
              icon: Icons.info_outline,
              iconColor: AgcStatus.warning,
            );
          }
        }
        if (mounted) {
          setState(() {
            _isBluetoothSearching = false;
          });
        }
        return;
      }

      // macOS：加载系统已配对经典蓝牙（SPP）；应用内不扫描，需先在「系统设置 → 蓝牙」配对
      if (Platform.isMacOS) {
        await _loadClassicBluetoothDevices();
      }

      // Android/iOS/macOS 平台 BLE 扫描；经典蓝牙扫描仅 Android
      var ridBleSuspended = false;
      try {
        await _releaseBleForFlightControllerScan();
        ridBleSuspended = true;

        if (!await _ensureBleAdapterReadyForScan()) {
          if (mounted) {
            _showCustomAlert(
              context,
              AppLocalizations.of(context)!.pleaseEnableBluetooth,
              icon: Icons.bluetooth_disabled,
              iconColor: AgcStatus.warning,
            );
          }
          return;
        }

        // 同时加载经典蓝牙设备（仅Android）
        if (Platform.isAndroid) {
          // 关键修复：在扫描前请求蓝牙权限（Android 12+ 需要 BLUETOOTH_SCAN + BLUETOOTH_CONNECT）
          final hasPermission = await _requestBluetoothPermissions();
          if (!hasPermission) {
            if (mounted) {
              _showCustomAlert(
                context,
                AppLocalizations.of(context)!
                    .bluetoothPermissionRequiredScanDevices,
                icon: Icons.bluetooth_disabled,
                iconColor: AgcStatus.warning,
              );
            }
            return;
          }

          _loadClassicBluetoothDevices();

          // 设置经典蓝牙扫描的设备发现回调
          _connectionService.getClassicBtChannel
              .setMethodCallHandler((call) async {
            if (call.method == 'onDeviceFound') {
              final deviceData = call.arguments as Map<dynamic, dynamic>?;
              if (deviceData != null && mounted) {
                final deviceName =
                    deviceData['name']?.toString() ?? 'Unknown Device';
                final deviceAddress = deviceData['address']?.toString() ?? '';
                final deviceType = deviceData['type']?.toString() ?? 'Classic';

                // 安全检查：确保type是Classic（Android端应该已经过滤了BLE设备）
                if (deviceType != 'Classic') {
                  debugPrint(
                      '⚠️ [经典蓝牙扫描] 收到非Classic设备，已忽略: $deviceName ($deviceAddress), type=$deviceType');
                  return;
                }

                // 与 BLE 同址时也保留 Classic，列表合并时优先展示 SPP
                final addressNorm = _normalizeBluetoothAddress(deviceAddress);

                // 检查是否已在经典蓝牙列表中（去重）
                final exists = _classicBtDevices.any((d) =>
                    _normalizeBluetoothAddress(
                            (d['address']?.toString() ?? '')) ==
                    addressNorm);

                if (!exists && deviceAddress.isNotEmpty) {
                  if (!mounted) return;
                  _afterBluetoothDevicesChanged(() {
                    _classicBtDevices.add({
                      'name': deviceName,
                      'address': deviceAddress,
                      'type': 'Classic',
                    });
                    _markBluetoothDiscoveredInCurrentScan(deviceAddress);
                  });
                  debugPrint(
                      '✅ [经典蓝牙扫描] 发现新Classic设备: $deviceName ($deviceAddress)');
                } else if (exists) {
                  _markBluetoothDiscoveredInCurrentScan(deviceAddress);
                  debugPrint(
                      '⏭️ [经典蓝牙扫描] 设备已存在，跳过: $deviceName ($deviceAddress)');
                }
              }
            }
          });

          // 开始经典蓝牙扫描
          try {
            await _connectionService.startClassicBluetoothScan();
            debugPrint('✅ [经典蓝牙扫描] 已启动');
          } catch (e) {
            debugPrint('❌ [经典蓝牙扫描] 启动失败: $e');
          }
        }

        // 先问系统要一遍「已经连着的 BLE 设备」（含其它 App 连的）。
        // 它们 ACL 已建立，点一下直接进入 GATT 层，比扫描后再连快得多。
        try {
          final systemDevices = await FlutterBluePlus.systemDevices([]);
          if (systemDevices.isNotEmpty) {
            _afterBluetoothDevicesChanged(() {
              for (final d in systemDevices) {
                _systemConnectedBleIds.add(d.remoteId.toString().toUpperCase());
                if (!_bluetoothDevices
                    .any((e) => e.remoteId == d.remoteId)) {
                  _bluetoothDevices.add(d);
                }
              }
            });
            debugPrint(
                '🔗 [BLE] 系统已连接设备 ${systemDevices.length} 台，已并入列表');
          }
        } catch (e) {
          debugPrint('⚠️ [BLE] 获取系统已连接设备失败: $e');
        }

        // 先取消旧订阅，避免多次进入扫描时重复监听或 dispose 后仍持有旧回调
        await _scanSubscription?.cancel();
        _scanSubscription = null;

        // 设置扫描过滤器，扫描BLE设备
        // Android 12+：Manifest 已声明 neverForLocation，勿再要求定位
        var androidUsesFineLocation = false;
        var androidCheckLocationServices = false;
        if (Platform.isAndroid) {
          try {
            final sdkInt =
                (await DeviceInfoPlugin().androidInfo).version.sdkInt;
            androidUsesFineLocation = sdkInt < 31;
            androidCheckLocationServices = sdkInt < 31;
          } catch (_) {}
        }

        // Android：蓝牙关着就直接拉起系统的「允许开启」对话框，
        // 而不是让用户自己跑去设置里开。竞品的 turnOn 就是这个能力。
        if (Platform.isAndroid && !await _ensureBleAdapterReadyForScan()) {
          try {
            await FlutterBluePlus.turnOn()
                .timeout(const Duration(seconds: 30));
          } catch (e) {
            debugPrint('⚠️ [BLE] 开启蓝牙被拒绝或失败: $e');
            if (mounted) _showCustomBluetoothAlert(context);
            return;
          }
        }

        Future<void> startBleScanOnce() => _startFlutterBluePlusBleScan(
              androidUsesFineLocation: androidUsesFineLocation,
              androidCheckLocationServices: androidCheckLocationServices,
            );

        try {
          await startBleScanOnce();
        } on PlatformException catch (e) {
          if (Platform.isAndroid && e.code == 'startScan') {
            debugPrint('⚠️ [BLE扫描] 首次启动失败，停止经典扫描后重试: $e');
            try {
              await _connectionService.stopClassicBluetoothScan();
            } catch (_) {}
            await Future.delayed(const Duration(milliseconds: 400));
            await startBleScanOnce();
          } else {
            rethrow;
          }
        }

        // 异步间隙用户可能已离开界面：勿在 dispose 后再 listen
        if (!mounted) {
          try {
            await FlutterBluePlus.stopScan();
          } catch (_) {}
          return;
        }

        _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
          if (!mounted) return;
          _afterBluetoothDevicesChanged(() {
            for (var result in results) {
              final device = result.device;
              final deviceName = device.platformName;
              final deviceAddress = device.remoteId.toString();

              debugPrint(
                  '📡 [BLE扫描] 发现设备: name="$deviceName", address=$deviceAddress, rssi=${result.rssi}');

              _markBluetoothDiscoveredInCurrentScan(deviceAddress);
              if (!_bluetoothDevices
                  .any((d) => d.remoteId == device.remoteId)) {
                _bluetoothDevices.add(device);
              }
            }
          });
        });

        // 同时获取已配对的BLE设备（排除经典蓝牙设备）
        // 注意：FlutterBluePlus.bondedDevices只返回BLE设备，经典蓝牙设备通过getPairedDevices获取
        try {
          final bondedDevices = await FlutterBluePlus.bondedDevices;
          if (!mounted) {
            await _scanSubscription?.cancel();
            _scanSubscription = null;
            try {
              await FlutterBluePlus.stopScan();
            } catch (_) {}
            return;
          }
          final classicBtAddresses = _classicBtDevices
              .map((d) => _normalizeBluetoothAddress(
                  (d['address'] ?? '').toString()))
              .where((a) => a.isNotEmpty)
              .toSet();

          _afterBluetoothDevicesChanged(() {
            for (var device in bondedDevices) {
              final deviceName = device.platformName;
              final deviceAddress = device.remoteId.toString();
              final addrNorm = _normalizeBluetoothAddress(deviceAddress);

              if (classicBtAddresses.contains(addrNorm)) {
                debugPrint(
                    '⏭️ [已配对BLE] 跳过经典蓝牙设备（已在经典蓝牙列表中）: $deviceName ($deviceAddress)');
                continue;
              }

              if (!_bluetoothDevices
                  .any((d) => d.remoteId == device.remoteId)) {
                _bluetoothDevices.add(device);
                final displayName = deviceName.isEmpty ||
                        deviceName == 'Unknown Device' ||
                        deviceName == 'Unknown Device'
                    ? 'BLE Device ($deviceAddress)'
                    : deviceName;
                debugPrint('✅ [已配对BLE] 已添加设备: $displayName ($deviceAddress)');
              }
            }
          });
        } catch (e) {
          // 忽略获取已配对设备的错误
          debugPrint('获取已配对BLE设备失败: $e');
        }

        // 可被「点设备 / 停止扫描 / 离开页面」提前唤醒，不再死等 10 秒。
        await _waitScanWindow(const Duration(seconds: 10));
        await _scanSubscription?.cancel();
        _scanSubscription = null;
        try {
          await FlutterBluePlus.stopScan();
        } catch (_) {}

        // 停止经典蓝牙扫描（仅Android）
        if (Platform.isAndroid) {
          try {
            await _connectionService.stopClassicBluetoothScan();
            debugPrint('✅ [经典蓝牙扫描] 已停止');
          } catch (e) {
            debugPrint('❌ [经典蓝牙扫描] 停止失败: $e');
          }
        }
      } finally {
        if (ridBleSuspended) {
          await _restoreBleAfterFlightControllerScan();
        }
      }
    } catch (e) {
      if (mounted) {
        _showCustomAlert(
          context,
          _bluetoothScanErrorMessage(e),
          icon: Icons.error_outline,
          iconColor: AgcStatus.danger,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isBluetoothSearching = false;
        });
      }
    }
  }

  Future<void> _connectBluetooth(BluetoothDevice device) async {
    _requestStopBluetoothScanWindow();
    try {
      final success = await _connectionService.connectBluetooth(device);
      if (mounted) {
        if (success) {
          final name = device.platformName.isNotEmpty
              ? device.platformName
              : device.remoteId.toString();
          try {
            unawaited(_addPreviouslyConnectedBluetoothDevice(
              name,
              device.remoteId.toString(),
              linkType: 'BLE',
            ));
          } catch (e, st) {
            debugPrint('⚠️ [连接] 保存已连接设备失败: $e\n$st');
          }
          if (!mounted) return;
          final hadDialog = _connectionDialogSetState != null;
          _dismissConnectionMethodDialogIfOpen();
          if (!hadDialog) {
            _showCustomAlert(
              context,
              AppLocalizations.of(context)!.bluetoothConnectionSuccess,
              icon: Icons.check_circle,
              iconColor: AgcStatus.success,
            );
          }
          _scheduleOpenDeviceDetailAfterConnect(
              name, device.remoteId.toString());
        } else {
          _showConnectFeedback(
            AppLocalizations.of(context)!.bluetoothConnectionFailed,
            icon: Icons.error_outline,
            iconColor: AgcStatus.danger,
          );
        }
        setState(() {});
      }
    } finally {
      // 无论Connection successful还是失败，都恢复列表使能状态
      if (mounted) {
        setState(() {
          _isBluetoothListEnabled = true;
        });
      }
    }
  }

  Future<void> _connectWindowsBluetooth(String deviceId) async {
    if (!Platform.isWindows) return;

    try {
      final success =
          await _connectionService.connectWindowsBluetooth(deviceId);
      if (mounted) {
        if (success) {
          final match = _windowsBtDevices.where((d) => d.deviceId == deviceId);
          final name = match.isEmpty ? deviceId : match.first.deviceName;
          unawaited(_addPreviouslyConnectedBluetoothDevice(
            name,
            deviceId,
            linkType: 'BLE',
          ));
          final hadDialog = _connectionDialogSetState != null;
          _dismissConnectionMethodDialogIfOpen();
          if (!hadDialog) {
            _showCustomAlert(
              context,
              AppLocalizations.of(context)!.bluetoothConnectionSuccess,
              icon: Icons.check_circle,
              iconColor: AgcStatus.success,
            );
          }
          _scheduleOpenDeviceDetailAfterConnect(name, deviceId);
        } else {
          _showConnectFeedback(
            AppLocalizations.of(context)!.bluetoothConnectionFailed,
            icon: Icons.error_outline,
            iconColor: AgcStatus.danger,
          );
        }
        setState(() {});
      }
    } finally {
      // 无论Connection successful还是失败，都恢复列表使能状态
      if (mounted) {
        setState(() {
          _isBluetoothListEnabled = true;
        });
      }
    }
  }

  Future<void> _connectTcp() async {
    final host = _tcpHostController.text.trim();
    final port = int.tryParse(_tcpPortController.text.trim());

    if (host.isEmpty || port == null) {
      _showCustomAlert(
        context,
        AppLocalizations.of(context)!.pleaseEnterValidHostAndPort,
        icon: Icons.warning_amber,
        iconColor: AgcStatus.warning,
      );
      return;
    }

    try {
      setState(() {
        _isTcpConnecting = true;
      });

      final success = await _connectionService.connectTcp(host, port);
      if (mounted) {
        if (success) {
          final linkId = '${_tcpDeviceIdPrefix}$host:$port';
          final displayName = 'TCP $host:$port';
          await _addPreviouslyConnectedDevice(displayName, linkId);
          final hadDialog = _connectionDialogSetState != null;
          _dismissConnectionMethodDialogIfOpen();
          if (!hadDialog) {
            _showCustomAlert(
              context,
              AppLocalizations.of(context)!.tcpConnectionSuccess,
              icon: Icons.check_circle,
              iconColor: AgcStatus.success,
            );
          }
          _scheduleOpenDeviceDetailAfterConnect(displayName, linkId);
        } else {
          _showCustomAlert(
            context,
            AppLocalizations.of(context)!.tcpConnectionFailed,
            icon: Icons.error_outline,
            iconColor: AgcStatus.danger,
          );
        }
        setState(() {});
      }
    } finally {
      // 无论Connection successful还是失败，都恢复按钮使能状态
      if (mounted) {
        setState(() {
          _isTcpConnecting = false;
        });
      }
    }
  }

  Future<void> _connectUdp() async {
    if (_isDisconnecting) {
      debugPrint('⚠️ [UDP] 正在断开中，忽略连接请求');
      return;
    }
    final port = int.tryParse(_udpPortController.text.trim());

    if (port == null) {
      _showCustomAlert(
        context,
        AppLocalizations.of(context)!.pleaseEnterValidPort,
        icon: Icons.warning_amber,
        iconColor: AgcStatus.warning,
      );
      return;
    }

    if (!_isUdpServerMode) {
      final host = _udpHostController.text.trim();
      if (host.isEmpty) {
        _showCustomAlert(
          context,
          AppLocalizations.of(context)!.pleaseEnterHostAddress,
          icon: Icons.warning_amber,
          iconColor: AgcStatus.warning,
        );
        return;
      }
    }

    try {
      setState(() {
        _lastUdpConnectWasElrsBackpack = false;
        _isUdpConnecting = true;
      });

      bool success;
      if (_isUdpServerMode) {
        success = await _connectionService.connectUdpServer(port);
      } else {
        final host = _udpHostController.text.trim();
        success = await _connectionService.connectUdpClient(host, port);
      }

      if (mounted) {
        if (success) {
          final host = _isUdpServerMode
              ? '0.0.0.0'
              : _udpHostController.text.trim();
          final linkId = 'UDP:$host:$port';
          final displayName = 'UDP $host:$port';
          await _addPreviouslyConnectedDevice(displayName, linkId);
          final hadDialog = _connectionDialogSetState != null;
          _dismissConnectionMethodDialogIfOpen();
          if (!hadDialog) {
            _showCustomAlert(
              context,
              AppLocalizations.of(context)!.udpConnectionSuccess,
              icon: Icons.check_circle,
              iconColor: AgcStatus.success,
            );
          }
          _scheduleOpenDeviceDetailAfterConnect(displayName, linkId);
        } else {
          _showCustomAlert(
            context,
            AppLocalizations.of(context)!.udpConnectionFailed,
            icon: Icons.error_outline,
            iconColor: AgcStatus.danger,
          );
        }
        setState(() {});
      }
    } finally {
      // 无论Connection successful还是失败，都恢复按钮使能状态
      if (mounted) {
        setState(() {
          _isUdpConnecting = false;
        });
      }
    }
  }

  Future<void> _connectElrsBackpack() async {
    try {
      setState(() {
        _lastUdpConnectWasElrsBackpack = true;
        _isUdpConnecting = true;
        _isUdpServerMode = true;
        _udpHostController.text = '0.0.0.0';
        _udpPortController.text = '$_elrsBackpackUdpPort';
      });

      final success =
          await _connectionService.connectUdpServer(_elrsBackpackUdpPort);
      if (!mounted) return;

      if (success) {
        await _addPreviouslyConnectedDevice(
          _elrsBackpackDisplayName,
          _elrsBackpackDeviceId,
        );
        if (!mounted) return;
        _dismissConnectionMethodDialogIfOpen();
        _showCustomAlert(
          context,
          _localConnectionText(
            zh: AppText.ui('ELRS Backpack 已开始监听 UDP 14550'),
            en: 'ELRS Backpack is listening on UDP 14550',
          ),
          icon: Icons.check_circle,
          iconColor: AgcStatus.success,
        );
        _scheduleOpenDeviceDetailAfterConnect(
          _elrsBackpackDisplayName,
          _elrsBackpackDeviceId,
        );
      } else {
        _lastUdpConnectWasElrsBackpack = false;
        _showCustomAlert(
          context,
          AppLocalizations.of(context)!.udpConnectionFailed,
          icon: Icons.error_outline,
          iconColor: AgcStatus.danger,
        );
      }
      setState(() {});
    } finally {
      if (mounted) {
        setState(() {
          _isUdpConnecting = false;
        });
      }
    }
  }

  Future<bool> _ensureBleAdapterReadyForScan() async {
    try {
      if (await FlutterBluePlus.isSupported == false) return false;
    } catch (_) {
      return false;
    }
    try {
      final state = await FlutterBluePlus.adapterState.first
          .timeout(const Duration(seconds: 4));
      return state == BluetoothAdapterState.on;
    } catch (_) {
      return false;
    }
  }

  Future<void> _releaseBleForFlightControllerScan() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
    try {
      await RidBleScanService.instance.stop();
    } catch (_) {}
  }

  Future<void> _restoreBleAfterFlightControllerScan() async {
    try {
      await context
          .read<RidNearbyScanController>()
          .resyncHardwareAfterExternalBleScan();
    } catch (_) {}
  }

  String _bluetoothScanErrorMessage(Object error) {
    final l10n = AppLocalizations.of(context)!;
    if (error is PlatformException && error.code == 'startScan') {
      final msg = (error.message ?? '').toLowerCase();
      if (msg.contains('bluetooth must be turned on') ||
          msg.contains('adapter on') ||
          msg.contains('getbluetoothlescanner')) {
        return l10n.pleaseEnableBluetooth;
      }
      if (msg.contains('permission')) {
        return l10n.bluetoothPermissionRequiredScanDevices;
      }
      if (msg.contains('location')) {
        return _localConnectionText(
          zh: AppText.ui('扫描蓝牙设备需要开启定位服务'),
          en: 'Location services must be enabled for Bluetooth scan',
        );
      }
    }
    return _localConnectionText(
      zh: AppText.ui('蓝牙扫描失败，请重试'),
      en: 'Bluetooth scan failed. Please try again.',
    );
  }

  Future<void> _startFlutterBluePlusBleScan({
    required bool androidUsesFineLocation,
    required bool androidCheckLocationServices,
  }) async {
    await FlutterBluePlus.startScan(
      timeout: const Duration(seconds: 10),
      androidUsesFineLocation: androidUsesFineLocation,
      androidCheckLocationServices: androidCheckLocationServices,
    );
  }

  /// 请求蓝牙权限（Android 12+ 需要 BLUETOOTH_SCAN + BLUETOOTH_CONNECT）
  Future<bool> _requestBluetoothPermissions() async {
    if (!Platform.isAndroid) {
      return true; // 非Android平台不需要权限
    }

    try {
      _cachedAndroidSdkInt ??=
          (await DeviceInfoPlugin().androidInfo).version.sdkInt;
      final sdkInt = _cachedAndroidSdkInt!;

      if (sdkInt >= 31) {
        // Android 12+ (API 31+): 需要 BLUETOOTH_SCAN + BLUETOOTH_CONNECT 权限
        try {
          final scanStatus = await Permission.bluetoothScan.status;
          final connectStatus = await Permission.bluetoothConnect.status;

          if (scanStatus.isGranted && connectStatus.isGranted) {
            debugPrint('✅ [权限] BLUETOOTH_SCAN/CONNECT 权限已授予');
            return true;
          }

          // 一次性请求两个权限，避免“只拿到SCAN但缺CONNECT导致原生崩溃”
          final requested = await [
            Permission.bluetoothScan,
            Permission.bluetoothConnect,
          ].request();

          final requestedScan = requested[Permission.bluetoothScan];
          final requestedConnect = requested[Permission.bluetoothConnect];

          if ((requestedScan?.isGranted ?? false) &&
              (requestedConnect?.isGranted ?? false)) {
            debugPrint('✅ [权限] BLUETOOTH_SCAN/CONNECT 权限已授予');
            return true;
          } else if ((requestedScan?.isPermanentlyDenied ?? false) ||
              (requestedConnect?.isPermanentlyDenied ?? false)) {
            debugPrint(
                '❌ [权限] 蓝牙权限被永久拒绝，需要到设置中开启: scan=$requestedScan, connect=$requestedConnect');
            return false;
          } else {
            debugPrint(
                '❌ [权限] 蓝牙权限被拒绝: scan=$requestedScan, connect=$requestedConnect');
            return false;
          }
        } catch (e) {
          // Android 12+ 上，定位权限不能替代 BLUETOOTH_CONNECT/SCAN（否则原生层会直接抛 SecurityException）
          debugPrint('❌ [权限] 蓝牙权限请求失败（Android 12+ 必须请求SCAN/CONNECT）: $e');
          return false;
        }
      } else {
        // Android 11 及以下: 需要 BLUETOOTH 和 BLUETOOTH_ADMIN 权限
        // 这些权限在旧版本Android中是安装时授予的，不需要运行时请求
        // 但为了兼容性，可以请求定位权限（某些设备可能需要）
        final locationStatus = await Permission.location.status;
        if (locationStatus.isDenied) {
          final requestedStatus = await Permission.location.request();
          if (!requestedStatus.isGranted) {
            debugPrint('⚠️ [权限] 定位权限被拒绝，可能影响蓝牙扫描');
          }
        }
        debugPrint('✅ [权限] Android $sdkInt 使用安装时权限');
        return true;
      }
    } catch (e) {
      debugPrint('❌ [权限] 请求蓝牙权限失败: $e');
      // Android 上权限请求失败时，不要继续进行扫描/读取（否则可能在原生层崩溃）
      return false;
    }
  }

  Future<void> _disconnect() async {
    if (_isDisconnecting) return;
    _isDisconnecting = true;
    if (mounted) setState(() {}); // 立即显示"正在断开..."
    // 关键：让出事件循环一帧，确保"正在断开"先完成渲染，否则可能卡在disconnect中导致UI永不更新
    await Future.delayed(Duration.zero);
    if (!mounted) return;

    try {
      await _connectionService.disconnect().timeout(
        const Duration(seconds: 8),
        onTimeout: () {
          debugPrint('⚠️ [断开连接] 操作超时(8秒)，强制恢复UI');
          throw TimeoutException('断开连接超时');
        },
      );
      if (mounted) {
        setState(() {});
        _showCustomAlert(
          context,
          AppLocalizations.of(context)!.disconnected,
          icon: Icons.info_outline,
          iconColor: AgcStatus.info,
        );
      }
    } catch (e) {
      debugPrint('⚠️ [断开连接] 断开失败: $e');
      if (mounted) {
        _showCustomAlert(
          context,
          AppLocalizations.of(context)!.disconnectErrorRetry,
          icon: Icons.warning,
          iconColor: AgcStatus.warning,
        );
      }
    } finally {
      if (mounted) {
        _isDisconnecting = false;
        setState(() {});
      }
    }
  }

  String _getConnectionTypeName(ConnectionType type) {
    switch (type) {
      case ConnectionType.bluetooth:
        return AppLocalizations.of(context)!.bluetooth;
      case ConnectionType.tcp:
        return AppLocalizations.of(context)!.tcpConnectionTitle;
      case ConnectionType.dtuCloud:
        return AppLocalizations.of(context)!.dtuCloudConnectionTitle;
      case ConnectionType.dtuLocator:
        return AppLocalizations.of(context)!.dtu4gModeLocatorOnly;
      case ConnectionType.mavlinkRemote:
        return AppLocalizations.of(context)!.dtuRemoteAssistInProgress;
      case ConnectionType.udp:
        return AppLocalizations.of(context)!.udpConnectionTitle;
      case ConnectionType.usb:
        return AppLocalizations.of(context)!.usbConnectionShort;
      default:
        return AppLocalizations.of(context)!.notConnected;
    }
  }
}

/// 仅在被点中的卡片连接状态变化时 setState，避免整网格随 ValueNotifier 重建。
class _SavedDeviceCardTile extends StatefulWidget {
  const _SavedDeviceCardTile({
    required this.deviceId,
    required this.connectingNotifier,
    required this.connectionListenable,
    required this.resolveIsConnected,
    required this.builder,
  });

  final String deviceId;
  final ValueNotifier<String?> connectingNotifier;
  final ValueNotifier<int> connectionListenable;
  final bool Function() resolveIsConnected;
  final Widget Function(bool isConnecting, bool isConnected) builder;

  @override
  State<_SavedDeviceCardTile> createState() => _SavedDeviceCardTileState();
}

class _SavedDeviceCardTileState extends State<_SavedDeviceCardTile> {
  late bool _isConnecting;
  late bool _isConnected;
  late String _idNorm;

  @override
  void initState() {
    super.initState();
    _idNorm = widget.deviceId.toUpperCase();
    _isConnecting = widget.connectingNotifier.value == _idNorm;
    _isConnected = widget.resolveIsConnected();
    widget.connectingNotifier.addListener(_onConnectingChanged);
    widget.connectionListenable.addListener(_onConnectionUiChanged);
  }

  @override
  void didUpdateWidget(covariant _SavedDeviceCardTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deviceId != widget.deviceId) {
      _idNorm = widget.deviceId.toUpperCase();
      _syncConnectingState();
      _syncConnectedState();
    }
    if (!identical(oldWidget.connectingNotifier, widget.connectingNotifier)) {
      oldWidget.connectingNotifier.removeListener(_onConnectingChanged);
      widget.connectingNotifier.addListener(_onConnectingChanged);
      _syncConnectingState();
    }
    if (!identical(
        oldWidget.connectionListenable, widget.connectionListenable)) {
      oldWidget.connectionListenable.removeListener(_onConnectionUiChanged);
      widget.connectionListenable.addListener(_onConnectionUiChanged);
      _syncConnectedState();
    }
  }

  @override
  void dispose() {
    widget.connectingNotifier.removeListener(_onConnectingChanged);
    widget.connectionListenable.removeListener(_onConnectionUiChanged);
    super.dispose();
  }

  void _onConnectingChanged() => _syncConnectingState();

  void _onConnectionUiChanged() => _syncConnectedState();

  void _syncConnectingState() {
    final next = widget.connectingNotifier.value == _idNorm;
    if (next != _isConnecting && mounted) {
      setState(() => _isConnecting = next);
    }
  }

  void _syncConnectedState() {
    final next = widget.resolveIsConnected();
    if (next != _isConnected && mounted) {
      setState(() => _isConnected = next);
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(_isConnecting, _isConnected);
}

class _SavedDeviceGrid extends StatelessWidget {
  const _SavedDeviceGrid({
    required this.devices,
    required this.itemBuilder,
  });

  final List<Map<String, String>> devices;
  final Widget Function(Map<String, String> device) itemBuilder;

  static const _minTileWidth = 320.0;
  static const _maxTileWidth = 560.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const gap = AgcSpacing.md;
        // 行式卡片：手机上 1 列，平板/桌面最多 2 列。
        // 旧实现 148px 起 4 列，卡片被压成 1:1 大空方块，是「看起来粗糙」的主因。
        final columns =
            ((width + gap) / (_minTileWidth + gap)).floor().clamp(1, 2);
        final tileWidth = ((width - gap * (columns - 1)) / columns).clamp(
          _minTileWidth,
          _maxTileWidth,
        );
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final device in devices)
              RepaintBoundary(
                child: SizedBox(
                  width: tileWidth,
                  child: itemBuilder(device),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SavedDeviceCard extends StatelessWidget {
  const _SavedDeviceCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isConnected,
    required this.isConnecting,
    required this.onTap,
    this.imageAsset,
    this.isUsb = false,
    this.isDtu = false,
    this.isRemote = false,
    this.isTcp = false,
    this.isUdp = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String? imageAsset;
  final bool isUsb;
  final bool isDtu;
  final bool isRemote;
  final bool isTcp;
  final bool isUdp;
  final bool isConnected;
  final bool isConnecting;
  final VoidCallback onTap;

  bool get _hasImage => imageAsset != null && imageAsset!.isNotEmpty;

  Color _accent(BuildContext context) => isConnected
      ? AgcStatus.connection(connected: true)
      : AgcPalette.connection;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AgcRadius.lg);
    final accent = _accent(context);
    return Material(
      color: Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        splashColor: AgcSurface.accent(context).withValues(alpha: 0.10),
        highlightColor: AgcSurface.accent(context).withValues(alpha: 0.05),
        child: Ink(
          decoration: BoxDecoration(
            color: agcGlassFill(context),
            borderRadius: radius,
            border: Border.all(
              color: isConnected
                  ? accent.withValues(alpha: 0.55)
                  : AgcSurface.line(context),
            ),
            boxShadow: [
              BoxShadow(
                color: (isConnected ? accent : Colors.black)
                    .withValues(alpha: isConnected ? 0.14 : 0.10),
                blurRadius: isConnected ? 14 : 8,
                offset: Offset(0, isConnected ? 4 : 2),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AgcSpacing.md,
              vertical: AgcSpacing.md,
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AgcSurface.carbon(context),
                    borderRadius: BorderRadius.circular(AgcRadius.tile),
                    border: Border.all(color: AgcSurface.line(context)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _hasImage
                          ? RepaintBoundary(
                              child: _DeviceCardImage(
                                imageAsset: imageAsset!,
                                isUsb: isUsb,
                                fallbackIcon: _buildIconFallback(context),
                              ),
                            )
                          : _buildIconFallback(context),
                      if (isConnecting)
                        ColoredBox(
                          color: Colors.black.withValues(alpha: 0.38),
                          child: Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AgcPalette.connection,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AgcSpacing.md),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AgcSurface.textPrimary(context),
                          fontSize: AgcType.subtitle,
                          fontWeight: AgcType.medium,
                          letterSpacing: 0.1,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          _ConnectionTypeBadge(
                            isUsb: isUsb,
                            isDtu: isDtu,
                            isRemote: isRemote,
                            isTcp: isTcp,
                            isUdp: isUdp,
                            icon: icon,
                            color: accent,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AgcSurface.textTertiary(context),
                                fontSize: AgcType.caption,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AgcSpacing.sm),
                if (isConnected)
                  AgcStatusPill.connection(
                    label: ConnectionService().isRemoteAssistGuestConnected
                        ? AppLocalizations.of(context)!.
                            remoteAssistGuestConnected
                        : AppLocalizations.of(context)!.connected,
                    connected: true,
                    compact: true,
                  )
                else
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: AgcSurface.textTertiary(context),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIconFallback(BuildContext context) {
    return Center(
      child: Icon(
        icon,
        color: _accent(context),
        size: 24,
      ),
    );
  }
}

class _ConnectionTypeBadge extends StatelessWidget {
  const _ConnectionTypeBadge({
    required this.isUsb,
    required this.icon,
    required this.color,
    this.isDtu = false,
    this.isRemote = false,
    this.isTcp = false,
    this.isUdp = false,
  });

  final bool isUsb;
  final bool isDtu;
  final bool isRemote;
  final bool isTcp;
  final bool isUdp;
  final IconData icon;
  final Color color;

  String _label(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode.startsWith('zh');
    if (isRemote) return isZh ? '远程' : 'Remote';
    if (isDtu) return '4G';
    if (isUsb) return 'USB';
    if (isTcp) return 'TCP';
    if (isUdp) return 'UDP';
    return 'BT';
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: agcGlassFill(context),
        borderRadius: BorderRadius.circular(AgcRadius.badge),
        border: Border.all(color: AgcSurface.line(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
            Text(
              _label(context),
              style: TextStyle(
                color: AgcSurface.textSecondary(context),
                fontSize: AgcType.micro,
                fontWeight: AgcType.medium,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 设备卡片缩略图：优先 GIF 动图；GIF 不可用时回退到配套 PNG 或图标。
class _DeviceCardImage extends StatelessWidget {
  const _DeviceCardImage({
    required this.imageAsset,
    required this.isUsb,
    required this.fallbackIcon,
  });
  final String imageAsset;
  final bool isUsb;
  final Widget fallbackIcon;

  static const int _thumbPx = 148;

  /// 动图（动画 WebP/GIF）加载失败时的静态 PNG 备选（仅部分设备有配套静图）。
  static const Map<String, String> _staticFallbackByAsset = {
    'assets/images/connection_devices/aet_405a_spp.webp':
        'assets/images/connection_devices/aet_405a_spp.png',
    'assets/images/connection_devices/aet_h743_spp.webp':
        'assets/images/connection_devices/aet_h743_spp.png',
    'assets/images/connection_devices/aet_u7.webp':
        'assets/images/connection_devices/aet_u7.png',
  };

  static final Map<String, Future<ByteData>> _gifLoadCache = {};

  static String? _staticFallbackFor(String asset) =>
      _staticFallbackByAsset[asset];

  @override
  Widget build(BuildContext context) {
    // GIF 与动画 WebP 都走同一路径：Image.asset 会按帧播放，保持动效
    final isAnimated = imageAsset.toLowerCase().endsWith('.gif') ||
        imageAsset.toLowerCase().endsWith('.webp');

    final Widget imageWidget;
    if (isAnimated) {
      imageWidget = _buildAnimatedAssetImage();
    } else {
      imageWidget = Image.asset(
        imageAsset,
        fit: BoxFit.contain,
        cacheWidth: _thumbPx,
        cacheHeight: _thumbPx,
        filterQuality: FilterQuality.low,
        errorBuilder: (context, error, stackTrace) {
          debugPrint('❌ [设备图] 图片加载失败: $imageAsset 错误: $error');
          return fallbackIcon;
        },
      );
    }

    return ColoredBox(
      color: AgcSurface.carbon(context),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: imageWidget,
      ),
    );
  }

  Widget _buildAnimatedAssetImage() {
    return Image.asset(
      imageAsset,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      cacheWidth: _thumbPx,
      cacheHeight: _thumbPx,
      filterQuality: FilterQuality.low,
      errorBuilder: (context, error, stackTrace) {
        debugPrint('❌ [设备图] 动图加载失败: $imageAsset 错误: $error');
        return _loadAnimatedFromMemoryFallback();
      },
    );
  }

  Widget? _buildStaticFallbackImage() {
    final staticAsset = _staticFallbackFor(imageAsset);
    if (staticAsset == null) return null;
    return Image.asset(
      staticAsset,
      fit: BoxFit.contain,
      cacheWidth: _thumbPx,
      cacheHeight: _thumbPx,
      filterQuality: FilterQuality.low,
      errorBuilder: (_, __, ___) => fallbackIcon,
    );
  }

  Widget _loadAnimatedFromMemoryFallback() {
    final future = _gifLoadCache.putIfAbsent(
        imageAsset, () => rootBundle.load(imageAsset));
    return FutureBuilder<ByteData>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.hasError || !snapshot.hasData) {
          return _buildStaticFallbackImage() ?? fallbackIcon;
        }
        return Padding(
          padding: const EdgeInsets.all(6),
          child: Image.memory(
            snapshot.data!.buffer.asUint8List(),
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) =>
                _buildStaticFallbackImage() ?? fallbackIcon,
          ),
        );
      },
    );
  }
}

/// 取文案的第一句：到中文句号或英文「句号 + 空格」为止。
///
/// 串口失败提示的 SnackBar 只有一行宽，整段文案（原因 + 处置建议 + 原生
/// 错误码）会被截断且丢掉重点，所以界面只展示第一句原因，其余只进日志。
String firstSentenceOf(String text) {
  final m = RegExp(r'。|\.\s').firstMatch(text);
  if (m == null) return text.trim();
  return text.substring(0, m.end).trim();
}
