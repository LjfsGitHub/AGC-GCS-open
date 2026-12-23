import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../config/app_theme.dart';
import '../../widgets/agc/agc_center_sheet.dart';
import '../../firmware/px4/px4_param_manifest.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../screens/flight_control_settings/px4/px4_param_tile.dart';
import '../../services/fc_settings_param_manifest.dart';
import '../../providers/dronecan_provider.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../protocol/dronecan/dronecan_encoder.dart';
import '../../protocol/dronecan/dronecan_models.dart';
import '../../services/can_forward_service.dart';
import '../../services/dronecan_slcan_serial_service.dart';
import '../../services/dronecan_udp_multicast_service.dart';
import '../../services/parameter_metadata_service.dart';
import '../../providers/language_provider.dart';
import '../../widgets/parameter_input_widget.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../utils/app_text.dart';

/// DroneCAN 连接方式：MAVLink 转发、SLCAN 串口、UDP 组播。
enum DroneCanConnection {
  none,
  mavlinkCan1,
  mavlinkCan2,
  slcan,
  multicast,
}

/// DroneCAN 配置页：常用 CAN 参数、连接方式、节点列表、节点详情
class DronecanSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const DronecanSettings({
    super.key,
    required this.setParameterSync,
  });

  @override
  State<DronecanSettings> createState() => _DronecanSettingsState();
}

class _DronecanSettingsState extends State<DronecanSettings> {
  final CanForwardService _canForwardService = CanForwardService();
  final DronecanSlcanSerialService _slcan = DronecanSlcanSerialService();
  final DronecanUdpMulticastService _udpMc = DronecanUdpMulticastService();
  DroneCanConnection _connection = DroneCanConnection.none;
  int _currentBus = 0;
  Timer? _offlineCheckTimer;

  String? _slcanPortName;
  int _slcanBaud = 115200;
  // 串口列表改为异步枚举后缓存，避免在 build 内同步调用 SerialPort.availablePorts 阻塞 UI。
  List<String> _slcanPorts = <String>[];
  bool _slcanPortsLoading = false;
  bool _slcanPortsRequested = false;
  final TextEditingController _multicastHostController =
      TextEditingController(text: '239.0.0.1');
  final TextEditingController _multicastPortController =
      TextEditingController(text: '3333');

  /// dispose 时不能再使用 [context] 查找 Provider，在此缓存引用（见 Flutter 文档）。
  AiContextRegistryProvider? _aiRegistry;
  TelemetryProvider? _telemetryProvider;
  DronecanProvider? _dronecanProvider;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    ParameterMetadataService.instance.ensureMetadataLoaded();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final telemetry = Provider.of<TelemetryProvider>(context, listen: false);
      if (telemetry.isConnected) {
        final manifest = FcSettingsParamManifest.forScreen(
          FcSettingsScreenId.droneCan,
          telemetry.telemetryData.mavType,
        );
        if (!manifest.any((n) => telemetry.parameters.containsKey(n))) {
          telemetry.requestParamsForFcUi(FcSettingsScreenId.droneCan);
        }
      }
      try {
        _aiRegistry?.register(
          ownerToken: this,
          builder: _buildAiScreenContext,
        );
      } catch (e) {
        debugPrint('⚠️ [DroneCAN] 注册 AiContextRegistryProvider 失败: $e');
      }
    });
    _offlineCheckTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _connection != DroneCanConnection.none) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _aiRegistry = context.read<AiContextRegistryProvider>();
    _telemetryProvider = context.read<TelemetryProvider>();
    _dronecanProvider = context.read<DronecanProvider>();
  }

  ScreenContext? _buildAiScreenContext() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final related = <String, double>{};
    for (final entry in parameters.entries) {
      final key = entry.key.toString();
      final upper = key.toUpperCase();
      if (upper.startsWith('CAN_') ||
          upper.startsWith('UAVCAN_') ||
          upper.startsWith('CYPHAL_')) {
        related[key] = entry.value;
      }
    }
    if (related.isEmpty) return null;
    return ScreenContext(
      type: ScreenType.flightControlDronecan,
      name: AppText.ui('飞控设置 - DroneCAN'),
      description: AppText.ui('DroneCAN 总线通信相关参数'),
      relatedParameters: related,
    );
  }

  @override
  void dispose() {
    try {
      _aiRegistry?.unregister(this);
    } catch (_) {}
    _offlineCheckTimer?.cancel();
    _offlineCheckTimer = null;
    _canForwardService.stop();
    _telemetryProvider?.setCanFrameCallback(null);
    unawaited(_slcan.stop());
    unawaited(_udpMc.stop());
    _multicastHostController.dispose();
    _multicastPortController.dispose();
    try {
      _dronecanProvider?.onNeedNodeInfo = null;
    } catch (_) {}
    super.dispose();
  }

  Future<void> _applyConnection(DroneCanConnection conn) async {
    final tp = Provider.of<TelemetryProvider>(context, listen: false);
    final dronecan = Provider.of<DronecanProvider>(context, listen: false);
    final cs = tp.connectionService;
    final fcT = tp.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    await _slcan.stop();
    await _udpMc.stop();
    _canForwardService.stop();
    tp.setCanFrameCallback(null);
    dronecan.clearNodes();
    dronecan.onNeedNodeInfo = null;
    _currentBus = 0;

    if (conn == DroneCanConnection.mavlinkCan1) {
      _currentBus = 1;
      _canForwardService.start(cs, targetSystem, targetComponent, 1);
      tp.setCanFrameCallback((bus, id, isCanFd, data) {
        dronecan.processCanFrame(bus, id, isCanFd, data);
      });
      dronecan.onNeedNodeInfo = (nodeId) => _sendGetNodeInfoRequest(nodeId);
    } else if (conn == DroneCanConnection.mavlinkCan2) {
      _currentBus = 2;
      _canForwardService.start(cs, targetSystem, targetComponent, 2);
      tp.setCanFrameCallback((bus, id, isCanFd, data) {
        dronecan.processCanFrame(bus, id, isCanFd, data);
      });
      dronecan.onNeedNodeInfo = (nodeId) => _sendGetNodeInfoRequest(nodeId);
    } else if (conn == DroneCanConnection.slcan ||
        conn == DroneCanConnection.multicast) {
      _currentBus = 1;
      dronecan.onNeedNodeInfo = (nodeId) => _sendGetNodeInfoRequest(nodeId);
    }

    if (mounted) setState(() => _connection = conn);
  }

  Future<void> _sendGetNodeInfoRequest(int nodeId) async {
    if (_currentBus < 1) return;
    final l = AppLocalizations.of(context)!;
    final dronecan = Provider.of<DronecanProvider>(context, listen: false);
    final transferId = dronecan.nextTransferId();
    final canId = dronecanCanIdGetNodeInfoRequest(destNodeId: nodeId);
    final payload = dronecanEncodeGetNodeInfoRequest(transferId);

    bool ok = false;
    if (_connection == DroneCanConnection.slcan) {
      if (!_slcan.isRunning) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l.droneCanTapStartFirst),
            duration: const Duration(seconds: 2),
          ),
        );
        return;
      }
      ok = await _slcan.sendExtendedFrame(canId, payload);
    } else if (_connection == DroneCanConnection.multicast) {
      if (!_udpMc.isRunning) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l.droneCanTapStartFirst),
            duration: const Duration(seconds: 2),
          ),
        );
        return;
      }
      final host = _multicastHostController.text.trim();
      final port = int.tryParse(_multicastPortController.text.trim()) ?? 0;
      if (host.isEmpty || port <= 0) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l.droneCanMulticastNotSupported),
            duration: const Duration(seconds: 2),
          ),
        );
        return;
      }
      ok = await _udpMc.sendBinaryExtendedFrame(host, port, canId, payload);
    } else {
      final tp = Provider.of<TelemetryProvider>(context, listen: false);
      final cs = tp.connectionService;
      final fcT = tp.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;
      ok = await MavlinkCommandBuilder.sendCanFrameToFlightController(
        cs,
        targetSystem,
        targetComponent,
        _currentBus,
        canId,
        false,
        payload,
      );
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? _t(
                  zh: '${AppText.ui('已发送节点信息请求（节点 ')}${nodeId}${'）'}',
                  en: 'Node info request sent (node $nodeId)')
              : _t(zh: '发送失败，请检查连接', en: 'Send failed, please check connection'),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _toggleSlcanListen(AppLocalizations l) async {
    if (_slcan.isRunning) {
      await _slcan.stop();
      if (mounted) setState(() {});
      return;
    }
    if (!DronecanSlcanSerialService.supported) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.droneCanSlcanNotSupported)),
      );
      return;
    }
    final port = _slcanPortName;
    if (port == null || port.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(_t(zh: '请选择串口', en: 'Please select a serial port'))),
      );
      return;
    }
    final dronecan = Provider.of<DronecanProvider>(context, listen: false);
    final ok = await _slcan.start(
      portName: port,
      baudRate: _slcanBaud,
      onFrame: (bus, id, isCanFd, data) {
        dronecan.processCanFrame(1, id, isCanFd, data);
      },
    );
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(_t(zh: '打开 SLCAN 失败', en: 'Failed to open SLCAN'))),
      );
    }
    setState(() {});
  }

  Future<void> _toggleMulticastReceive(AppLocalizations l) async {
    if (_udpMc.isRunning) {
      await _udpMc.stop();
      if (mounted) setState(() {});
      return;
    }
    if (!DronecanUdpMulticastService.supported) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.droneCanMulticastNotSupported)),
      );
      return;
    }
    final host = _multicastHostController.text.trim();
    final port = int.tryParse(_multicastPortController.text.trim());
    if (host.isEmpty || port == null || port <= 0 || port > 65535) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(_t(
                zh: AppText.ui('请输入有效的组播地址和端口'),
                en: 'Please enter a valid multicast address and port'))),
      );
      return;
    }
    final dronecan = Provider.of<DronecanProvider>(context, listen: false);
    final ok = await _udpMc.start(
      multicastHost: host,
      listenPort: port,
      onFrame: (bus, id, isCanFd, data) {
        dronecan.processCanFrame(1, id, isCanFd, data);
      },
    );
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(_t(
                zh: AppText.ui('绑定或加入组播失败'), en: 'Failed to bind or join multicast'))),
      );
    }
    setState(() {});
  }

  /// 异步枚举 SLCAN 串口并缓存，避免在 build 内同步阻塞主线程。
  Future<void> _refreshSlcanPorts() async {
    if (_slcanPortsLoading) return;
    _slcanPortsLoading = true;
    _slcanPortsRequested = true;
    try {
      final ports = await DronecanSlcanSerialService.listPortsAsync();
      if (!mounted) return;
      setState(() {
        _slcanPorts = ports;
        // 当前选中口已不存在时清空选择。
        if (_slcanPortName != null &&
            _slcanPortName!.isNotEmpty &&
            !ports.contains(_slcanPortName)) {
          _slcanPortName = null;
        }
      });
    } finally {
      _slcanPortsLoading = false;
    }
  }

  Widget _buildSlcanOptions(AppLocalizations l, ColorScheme glass) {
    final ports = _slcanPorts;
    // 首次展示 SLCAN 选项时异步拉取一次串口列表（不阻塞 build）。
    if (!_slcanPortsRequested) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshSlcanPorts();
      });
    }
    const baudChoices = <int>[
      115200,
      230400,
      460800,
      500000,
      921600,
      1000000,
      2000000,
    ];
    final baudValue =
        baudChoices.contains(_slcanBaud) ? _slcanBaud : baudChoices.first;
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.droneCanSlcanSerialConflictHint,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: l.droneCanSlcanSerialPort,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: _slcanPortName != null &&
                              ports.contains(_slcanPortName)
                          ? _slcanPortName
                          : null,
                      hint: Text(
                        ports.isEmpty
                            ? _t(zh: '（无可用串口）', en: '(No serial ports available)')
                            : _t(zh: '选择串口', en: 'Select serial port'),
                        style:
                            TextStyle(color: glass.onSurfaceVariant, fontSize: 13),
                      ),
                      items: ports
                          .map(
                            (p) => DropdownMenuItem<String>(
                              value: p,
                              child: Text(p, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: _slcan.isRunning
                          ? null
                          : (v) => setState(() => _slcanPortName = v),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: l.droneCanSlcanRefreshPorts,
                onPressed: (_slcan.isRunning || _slcanPortsLoading)
                    ? null
                    : () => _refreshSlcanPorts(),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 8),
          InputDecorator(
            decoration: InputDecoration(
              labelText: l.droneCanSlcanBaudRate,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                isExpanded: true,
                value: baudValue,
                items: baudChoices
                    .map(
                      (b) => DropdownMenuItem<int>(
                        value: b,
                        child: Text('$b'),
                      ),
                    )
                    .toList(),
                onChanged: _slcan.isRunning
                    ? null
                    : (v) {
                        if (v != null) setState(() => _slcanBaud = v);
                      },
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FilledButton.icon(
                onPressed: () => _toggleSlcanListen(l),
                icon: Icon(_slcan.isRunning ? Icons.stop : Icons.play_arrow),
                label: Text(_slcan.isRunning
                    ? l.droneCanSlcanStop
                    : l.droneCanSlcanStart),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMulticastOptions(AppLocalizations l, ColorScheme glass) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _multicastHostController,
            enabled: !_udpMc.isRunning,
            decoration: InputDecoration(
              labelText: l.droneCanMulticastAddress,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            style: TextStyle(color: glass.onSurface, fontSize: 14),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _multicastPortController,
            enabled: !_udpMc.isRunning,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l.droneCanMulticastPort,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            style: TextStyle(color: glass.onSurface, fontSize: 14),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => _toggleMulticastReceive(l),
            icon: Icon(_udpMc.isRunning ? Icons.stop : Icons.play_arrow),
            label: Text(
              _udpMc.isRunning
                  ? l.droneCanMulticastStop
                  : l.droneCanMulticastStart,
            ),
          ),
        ],
      ),
    );
  }

  static String _healthLabel(AppLocalizations l, int? health) {
    if (health == null) return '—';
    switch (health) {
      case 0:
        return l.droneCanHealthOk;
      case 1:
        return l.droneCanHealthWarning;
      case 2:
        return l.droneCanHealthError;
      case 3:
        return l.droneCanHealthCritical;
      default:
        return '$health';
    }
  }

  static String _modeLabel(AppLocalizations l, int? mode) {
    if (mode == null) return '—';
    switch (mode) {
      case 0:
        return l.droneCanModeOperational;
      case 1:
        return l.droneCanModeInit;
      case 2:
        return l.droneCanModeMaintenance;
      case 3:
        return l.droneCanModeSoftwareUpdate;
      case 7:
        return l.droneCanModeOffline;
      default:
        return '$mode';
    }
  }

  void _showNodeDetail(DronecanNode node) {
    final l = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;
    showAgcCenterSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${l.droneCanDetail} — ${l.droneCanNodeId} ${node.nodeId}',
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            _detailRow(l.droneCanNodeName, node.name ?? '—', glass),
            _detailRow(l.droneCanHealth, _healthLabel(l, node.health), glass),
            _detailRow(l.droneCanMode, _modeLabel(l, node.mode), glass),
            _detailRow(l.droneCanUptime,
                node.uptimeSec != null
                    ? '${node.uptimeSec} ${_t(zh: "秒", en: "s")}'
                    : '—',
                glass),
            if (node.softwareVersion != null)
              _detailRow(
                  l.droneCanSoftwareVersion, node.softwareVersion!, glass),
            if (node.hardwareVersion != null)
              _detailRow(
                  l.droneCanHardwareVersion, node.hardwareVersion!, glass),
            if (node.softwareVersionImageCrc != null)
              _detailRow(
                  l.droneCanSoftwareCrc,
                  node.softwareVersionImageCrc!.toRadixString(16).toUpperCase(),
                  glass),
            if (node.hardwareUid != null && node.hardwareUid!.isNotEmpty)
              _detailRow(
                  _t(zh: '硬件 UID', en: 'Hardware UID'),
                  node.hardwareUid!
                      .map((e) => e.toRadixString(16).padLeft(2, '0'))
                      .join(' '),
                  glass),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _currentBus >= 1
                    ? () async {
                        Navigator.of(ctx).pop();
                        await _sendGetNodeInfoRequest(node.nodeId);
                      }
                    : null,
                icon: const Icon(Icons.refresh),
                label: Text(l.droneCanRequestNodeInfo),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value, ColorScheme glass) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tableCell(ColorScheme glass, String text,
      {required bool isHeader, Color? textColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Text(
        text,
        style: TextStyle(
          color:
              textColor ?? (isHeader ? glass.onSurfaceVariant : glass.onSurface),
          fontSize: AgcType.bodySmall,
          fontWeight: isHeader ? FontWeight.w600 : FontWeight.normal,
        ),
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
      ),
    );
  }

  /// 每路 CAN：物理层 → DroneCAN 核心 → 电调/舵机 → 厂商协议 → 测试（仅展示飞控已上报的键）。
  static List<String> _quickParamNamesForBus(int bus) => [
        'CAN_P${bus}_DRIVER',
        'CAN_P${bus}_PROTOCOL',
        'CAN_P${bus}_DEBUG',
        'CAN_P${bus}_FDBITRATE',
        'CAN_P${bus}_BITRATE',
        'CAN_P${bus}_UC_NODE',
        'CAN_P${bus}_UC_ESC_BM',
        'CAN_P${bus}_UC_SRV_BM',
        'CAN_D${bus}_PROTOCOL',
        'CAN_D${bus}_DRIVER',
        'CAN_D${bus}_DEBUG',
        'CAN_D${bus}_BITRATE',
        'CAN_D${bus}_UC_NODE',
        'CAN_D${bus}_UC_OPTION',
        'CAN_D${bus}_UC_POOL',
        'CAN_D${bus}_UC_ESC_BM',
        'CAN_D${bus}_UC_ESC_OF',
        'CAN_D${bus}_UC_SRV_BM',
        'CAN_D${bus}_UC_NTF_RT',
        'CAN_D${bus}_UC_SRV_RT',
        'CAN_D${bus}_UC_ESC_RT',
        'CAN_D${bus}_KDE_NPOLE',
        'CAN_D${bus}_PC_ESC_BM',
        'CAN_D${bus}_PC_SRV_BM',
        'CAN_D${bus}_PC_ESC_RT',
        'CAN_D${bus}_PC_SRV_RT',
        'CAN_D${bus}_TST_ID',
        'CAN_D${bus}_TST_LPR8',
      ];

  /// 与总线号无关的全局 CAN 参数（SLCAN、日志级别等）。
  static const List<String> _globalCanQuickParamNames = [
    'CAN_LOGLEVEL',
    'CAN_SLCAN_TIMOUT',
    'CAN_SLCAN_SDELAY',
    'CAN_SLCAN_SERNUM',
    'CAN_SLCAN_CPORT',
  ];

  static bool _busHasAnyQuickParam(Map<String, double> parameters, int bus) {
    for (final name in _quickParamNamesForBus(bus)) {
      if (parameters.containsKey(name)) return true;
    }
    return false;
  }

  static bool _globalHasAnyQuickParam(Map<String, double> parameters) {
    for (final name in _globalCanQuickParamNames) {
      if (parameters.containsKey(name)) return true;
    }
    return false;
  }

  static List<int> _discoverQuickCanBuses(Map<String, double> parameters) {
    final buses = <int>[];
    for (final b in [1, 2]) {
      if (_busHasAnyQuickParam(parameters, b)) buses.add(b);
    }
    if (_busHasAnyQuickParam(parameters, 3)) buses.add(3);
    return buses;
  }

  static bool _isCanPhysicalDriverParam(String name) {
    return name == 'CAN_P1_DRIVER' ||
        name == 'CAN_P2_DRIVER' ||
        name == 'CAN_P3_DRIVER';
  }

  Future<void> _onCanQuickParamChanged(
      String paramName, double newValue) async {
    final ok = await widget.setParameterSync(paramName, newValue);
    if (!ok) return;
    if (!mounted) return;
    if (_isCanPhysicalDriverParam(paramName)) {
      final loc = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(loc.droneCanPhysicalDriverRebootHint),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  Widget _buildCanParameterInput(
    TelemetryProvider tp,
    String paramName,
    double paramValue,
    bool enabled,
  ) {
    final mavType = tp.telemetryData.mavType;
    final locale = Provider.of<LanguageProvider>(context, listen: false).locale;
    ParameterMetadataService.instance.ensureMetadataLoaded();
    final metadata = ParameterMetadataService.instance.getParameterMetadata(
      paramName,
      mavType: mavType,
      locale: locale,
    );
    return ParameterInputWidget(
      key: ValueKey('can_quick_$paramName'),
      paramName: paramName,
      paramValue: paramValue,
      metadata: metadata,
      enabled: enabled,
      onChanged: (newValue) => _onCanQuickParamChanged(paramName, newValue),
    );
  }

  Widget _buildCanQuickParamsSection(
    AppLocalizations l,
    ColorScheme glass,
    TelemetryProvider tp,
    bool isConnected,
  ) {
    final parameters = tp.parameters;
    final buses = _discoverQuickCanBuses(parameters);
    final hasGlobal = _globalHasAnyQuickParam(parameters);

    return Padding(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (buses.isEmpty && !hasGlobal)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AgcSpacing.lg),
              decoration: AgcSurface.inputCard(context),
              child: Text(
                l.droneCanQuickParamsEmpty,
                style: TextStyle(
                  color: glass.onSurfaceVariant,
                  fontSize: AgcType.label,
                ),
              ),
            )
          else
            Column(
              children: [
                if (hasGlobal)
                  _buildCanParamExpansionBlock(
                    title: l.droneCanGlobalSection,
                    initiallyExpanded: buses.isEmpty,
                    orderedParamNames: _globalCanQuickParamNames,
                    glass: glass,
                    tp: tp,
                    isConnected: isConnected,
                  ),
                for (final bus in buses)
                  _buildCanParamExpansionBlock(
                    title: l.droneCanBusSection(bus),
                    initiallyExpanded: bus == 1,
                    orderedParamNames: _quickParamNamesForBus(bus),
                    glass: glass,
                    tp: tp,
                    isConnected: isConnected,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// 折叠块内可用宽度大于等于此值时，参数改为双列（横屏平板 / 宽手机）；否则单列。
  static const double _kCanParamsTwoColumnMinWidth = 520;

  /// 与垂起/固定翼卡片一致：过滤无意义的占位说明。
  String _effectiveCanParamDesc(String raw, AppLocalizations l) {
    final t = raw.trim();
    if (t.isEmpty) return '';
    if (t == l.parameterDescription || t == l.parameterNoLocalDocumentation) {
      return '';
    }
    if (t == '参数说明' || t == '參數說明' || t == 'Parameter Description') {
      return '';
    }
    return t;
  }

  /// DroneCAN 参数卡片：Agc 扁平 inputCard 风格。
  BoxDecoration _canQuickParamCardDecoration(BuildContext context) =>
      AgcSurface.inputCard(context);

  Color _canQuickParamMetaColor(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return scheme.onSurfaceVariant.withValues(alpha: isDark ? 0.92 : 0.88);
  }

  /// 本地化短标题、单位、说明（来自参数库 / 翻译表）。
  Map<String, String> _canParamUiStrings(
    String paramName,
    TelemetryProvider tp,
    Locale locale,
    AppLocalizations l,
  ) {
    final mavType = tp.telemetryData.mavType;
    ParameterMetadataService.instance.ensureMetadataLoaded();
    final info = ParameterMetadataService.instance.getParameterInfo(
      paramName,
      mavType: mavType,
      locale: locale,
    );
    final displayName = (info['displayName'] ?? '').trim();
    final unit = (info['unit'] ?? '').trim();
    final desc = _effectiveCanParamDesc((info['desc'] ?? '').trim(), l);
    return {
      'title': displayName.isNotEmpty ? displayName : paramName,
      'unit': unit,
      'desc': desc,
    };
  }

  Widget _buildCanParamFieldTile({
    required BuildContext context,
    required String name,
    required ColorScheme glass,
    required TelemetryProvider tp,
    required Map<String, double> parameters,
    required bool isConnected,
    EdgeInsets outerPadding = const EdgeInsets.fromLTRB(12, 0, 12, 10),
  }) {
    final l = AppLocalizations.of(context)!;
    final locale = Provider.of<LanguageProvider>(context, listen: false).locale;
    final ui = _canParamUiStrings(name, tp, locale, l);
    final title = ui['title']!;
    final unit = ui['unit']!;
    final desc = ui['desc']!;

    return Padding(
      padding: outerPadding,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: _canQuickParamCardDecoration(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Text(
                    '($unit)',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '($name)',
              style: TextStyle(
                color: _canQuickParamMetaColor(context),
                fontSize: 11,
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(height: 8),
            _buildCanParameterInput(
              tp,
              name,
              parameters[name]!,
              isConnected,
            ),
            if (desc.isNotEmpty) ...[
              const SizedBox(height: 6),
              Tooltip(
                message: desc,
                child: Text(
                  desc,
                  style: TextStyle(
                    color: _canQuickParamMetaColor(context),
                    fontSize: 11,
                    height: 1.35,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCanParamsColumnLayout({
    required BuildContext context,
    required List<String> rows,
    required ColorScheme glass,
    required TelemetryProvider tp,
    required Map<String, double> parameters,
    required bool isConnected,
    required double maxWidth,
  }) {
    final w = maxWidth;
    final useTwoCols = w.isFinite &&
        w >= _kCanParamsTwoColumnMinWidth &&
        rows.length > 1 &&
        MediaQuery.orientationOf(context) != Orientation.portrait;
    if (!useTwoCols) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final name in rows)
            _buildCanParamFieldTile(
              context: context,
              name: name,
              glass: glass,
              tp: tp,
              parameters: parameters,
              isConnected: isConnected,
            ),
        ],
      );
    }
    final mid = (rows.length + 1) ~/ 2;
    final left = rows.sublist(0, mid);
    final right = rows.sublist(mid);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final name in left)
                _buildCanParamFieldTile(
                  context: context,
                  name: name,
                  glass: glass,
                  tp: tp,
                  parameters: parameters,
                  isConnected: isConnected,
                  outerPadding: const EdgeInsets.fromLTRB(12, 0, 6, 10),
                ),
            ],
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final name in right)
                _buildCanParamFieldTile(
                  context: context,
                  name: name,
                  glass: glass,
                  tp: tp,
                  parameters: parameters,
                  isConnected: isConnected,
                  outerPadding: const EdgeInsets.fromLTRB(6, 0, 12, 10),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCanParamExpansionBlock({
    required String title,
    required bool initiallyExpanded,
    required List<String> orderedParamNames,
    required ColorScheme glass,
    required TelemetryProvider tp,
    required bool isConnected,
  }) {
    final parameters = tp.parameters;
    final rows = orderedParamNames
        .where((name) => parameters.containsKey(name))
        .toList();
    if (rows.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AgcSpacing.sm),
      child: Material(
        color: Colors.transparent,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: glass.outlineVariant),
          child: Container(
            decoration: AgcSurface.inputCard(context),
            child: ExpansionTile(
              initiallyExpanded: initiallyExpanded,
              tilePadding: const EdgeInsets.symmetric(horizontal: AgcSpacing.md),
              childrenPadding: const EdgeInsets.only(bottom: AgcSpacing.sm),
              iconColor: glass.onSurfaceVariant,
              collapsedIconColor: glass.onSurfaceVariant,
              title: Text(
                title,
                style: TextStyle(
                  color: glass.onSurface,
                  fontSize: AgcType.body,
                  fontWeight: AgcType.medium,
                ),
              ),
              children: [
                LayoutBuilder(
                  builder: (ctx, constraints) {
                    return _buildCanParamsColumnLayout(
                      context: ctx,
                      rows: rows,
                      glass: glass,
                      tp: tp,
                      parameters: parameters,
                      isConnected: isConnected,
                      maxWidth: constraints.maxWidth,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _onDisconnected() {
    if (_connection != DroneCanConnection.mavlinkCan1 &&
        _connection != DroneCanConnection.mavlinkCan2) {
      return;
    }
    _canForwardService.stop();
    Provider.of<TelemetryProvider>(context, listen: false)
        .setCanFrameCallback(null);
    Provider.of<DronecanProvider>(context, listen: false).onNeedNodeInfo = null;
    setState(() {
      _connection = DroneCanConnection.none;
      _currentBus = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final provider = Provider.of<TelemetryProvider>(context);
    final isConnected = provider.isConnected;
    final isPx4 = provider.telemetryData.autopilotType ==
        MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;
    final usingMavlinkCanBus = _connection == DroneCanConnection.mavlinkCan1 ||
        _connection == DroneCanConnection.mavlinkCan2;
    if (!isConnected && usingMavlinkCanBus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onDisconnected();
      });
    }

    if (isPx4) {
      return _buildPx4DronecanView(context, provider);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AgcSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FcSettingsInfoBanner(
            icon: Icons.info_outline,
            message: localizations.droneCanDescription,
            accent: AgcPalette.connection,
          ),
          const SizedBox(height: AgcSpacing.lg),
          if (!isConnected)
            Padding(
              padding: const EdgeInsets.only(bottom: AgcSpacing.lg),
              child: FcSettingsInfoBanner(
                icon: Icons.link_off,
                message: _t(
                  zh: AppText.ui('请先通过 MAVLink 连接飞控'),
                  en: 'Please connect to the flight controller via MAVLink first',
                ),
                accent: AgcStatus.warning,
              ),
            ),
          FcSettingsSectionCard(
            title: _t(zh: 'CAN 参数', en: 'CAN Parameters'),
            icon: Icons.settings_ethernet,
            showTitle: true,
            accentColor: AgcPalette.flightControl,
            margin: EdgeInsets.zero,
            children: [
              Consumer<TelemetryProvider>(
                builder: (context, tp, _) {
                  return _buildCanQuickParamsSection(
                    localizations,
                    glass,
                    tp,
                    isConnected,
                  );
                },
              ),
            ],
          ),
          FcSettingsSectionCard(
            title: localizations.droneCanConnectionMethod,
            icon: Icons.cable,
            showTitle: true,
            accentColor: AgcPalette.connection,
            margin: EdgeInsets.zero,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AgcSpacing.md,
                  vertical: AgcSpacing.xs,
                ),
                decoration: AgcSurface.inputCard(context),
                child: DropdownButton<DroneCanConnection>(
                  value: _connection,
                  isExpanded: true,
                  underline: const SizedBox(),
                  dropdownColor: AppTheme.dropdownMenuBackground(context),
                  style: TextStyle(color: glass.onSurface, fontSize: 14),
                  items: [
                    DropdownMenuItem(
                      value: DroneCanConnection.none,
                      child: Text(_t(zh: '未选择', en: 'Not selected')),
                    ),
                    DropdownMenuItem(
                      value: DroneCanConnection.mavlinkCan1,
                      child: Text(_t(zh: 'MAVLink CAN1', en: 'MAVLink CAN1')),
                    ),
                    DropdownMenuItem(
                      value: DroneCanConnection.mavlinkCan2,
                      child: Text(_t(zh: 'MAVLink CAN2', en: 'MAVLink CAN2')),
                    ),
                    DropdownMenuItem(
                      value: DroneCanConnection.slcan,
                      child: Text(localizations.droneCanConnectSlcan),
                    ),
                    DropdownMenuItem(
                      value: DroneCanConnection.multicast,
                      child: Text(localizations.droneCanConnectMulticast),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    unawaited(_applyConnection(v));
                  },
                ),
              ),
              if (_connection == DroneCanConnection.slcan) ...[
                const SizedBox(height: AgcSpacing.md),
                _buildSlcanOptions(localizations, glass),
              ],
              if (_connection == DroneCanConnection.multicast) ...[
                const SizedBox(height: AgcSpacing.md),
                _buildMulticastOptions(localizations, glass),
              ],
            ],
          ),
          FcSettingsSectionCard(
            title: localizations.droneCanNodeList,
            icon: Icons.hub,
            showTitle: true,
            accentColor: AgcPalette.video,
            padding: const EdgeInsets.all(AgcSpacing.md),
            margin: EdgeInsets.zero,
            children: [
              Consumer<DronecanProvider>(
                builder: (context, dronecan, _) {
                  final list = dronecan.nodes;
                if (list.isEmpty) {
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AgcSpacing.lg,
                      vertical: AgcSpacing.xl,
                    ),
                    decoration: AgcSurface.inputCard(context),
                    child: Text(
                      localizations.droneCanNoNodes,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.label,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                return Container(
                  decoration: AgcSurface.inputCard(context),
                  child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 720),
                    child: Table(
                      columnWidths: const {
                        0: FlexColumnWidth(0.6),
                        1: FlexColumnWidth(2.0),
                        2: FlexColumnWidth(1.0),
                        3: FlexColumnWidth(0.8),
                        4: FlexColumnWidth(0.8),
                        5: FlexColumnWidth(1.0),
                        6: FlexColumnWidth(1.2),
                        7: FlexColumnWidth(1.2),
                        8: IntrinsicColumnWidth(),
                      },
                      border: TableBorder(
                        horizontalInside:
                            BorderSide(color: glass.outlineVariant, width: 1),
                        verticalInside:
                            BorderSide(color: glass.outlineVariant, width: 1),
                      ),
                      children: [
                        TableRow(
                          decoration: BoxDecoration(
                              color: glass.outlineVariant.withValues(alpha: 0.3)),
                          children: [
                            _tableCell(glass, localizations.droneCanNodeId,
                                isHeader: true),
                            _tableCell(glass, localizations.droneCanNodeName,
                                isHeader: true),
                            _tableCell(glass, localizations.droneCanMode,
                                isHeader: true),
                            _tableCell(glass, localizations.droneCanHealth,
                                isHeader: true),
                            _tableCell(glass, localizations.droneCanUptime,
                                isHeader: true),
                            _tableCell(
                                glass, localizations.droneCanHardwareVersion,
                                isHeader: true),
                            _tableCell(
                                glass, localizations.droneCanSoftwareVersion,
                                isHeader: true),
                            _tableCell(glass, localizations.droneCanSoftwareCrc,
                                isHeader: true),
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 6),
                              child: SizedBox(width: 56),
                            ),
                          ],
                        ),
                        ...list.map((node) {
                          final isOffline = node.isOffline;
                          final textColor = isOffline
                              ? glass.onSurfaceVariant.withValues(alpha: 0.8)
                              : glass.onSurface;
                          final nameStr = node.name ?? '—';
                          return TableRow(
                            children: [
                              _tableCell(glass, '${node.nodeId}',
                                  isHeader: false, textColor: textColor),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 6),
                                child: Tooltip(
                                  message: nameStr,
                                  child: Text(
                                    nameStr,
                                    style: TextStyle(
                                        color: textColor, fontSize: AgcType.bodySmall),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                  ),
                                ),
                              ),
                              _tableCell(
                                  glass, _modeLabel(localizations, node.mode),
                                  isHeader: false, textColor: textColor),
                              _tableCell(glass,
                                  _healthLabel(localizations, node.health),
                                  isHeader: false, textColor: textColor),
                              _tableCell(
                                glass,
                                node.uptimeSec != null
                                    ? '${node.uptimeSec}${_t(zh: "秒", en: "s")}'
                                    : '—',
                                isHeader: false,
                                textColor: textColor,
                              ),
                              _tableCell(glass, node.hardwareVersion ?? '—',
                                  isHeader: false, textColor: textColor),
                              _tableCell(glass, node.softwareVersion ?? '—',
                                  isHeader: false, textColor: textColor),
                              _tableCell(
                                glass,
                                node.softwareVersionImageCrc != null
                                    ? node.softwareVersionImageCrc!
                                        .toRadixString(16)
                                        .toUpperCase()
                                    : '—',
                                isHeader: false,
                                textColor: textColor,
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 4),
                                child: TextButton(
                                  onPressed: () => _showNodeDetail(node),
                                  child: Text(localizations.droneCanDetail,
                                      style: const TextStyle(fontSize: AgcType.bodySmall)),
                                ),
                              ),
                            ],
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// PX4 专用 DroneCAN/Cyphal 参数页：使用 manifest 的 UAVCAN_* / CANNODE_TERM 列表 + px4 tile。
  /// 隐藏 AP CAN_P/D 预设列表。
  Widget _buildPx4DronecanView(BuildContext context, TelemetryProvider provider) {
    final mavType = provider.telemetryData.mavType;
    final autopilot = provider.telemetryData.autopilotType;
    final parameters = provider.parameters
        .map((k, v) => MapEntry(k.toString(), v));
    final names = Px4ParamManifest.forScreen(FcSettingsScreenId.droneCan, mavType);
    final loc = AppLocalizations.of(context)!;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AgcSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FcSettingsInfoBanner(
            icon: Icons.info_outline,
            message:
                AppText.ui('参数来自 PX4 manifest（UAVCAN_*、CANNODE_TERM 等）。PX4 使用 UAVCAN v1 / Cyphal，部分与 ArduPilot DroneCAN 命名不同。'),
            accent: AgcPalette.flightControl,
          ),
          const SizedBox(height: AgcSpacing.lg),
          FcSettingsSectionCard(
            title: AppText.tr('PX4 DroneCAN / Cyphal 参数', 'PX4 DroneCAN / Cyphal parameters'),
            icon: Icons.settings_ethernet,
            showTitle: true,
            accentColor: AgcPalette.flightControl,
            margin: EdgeInsets.zero,
            children: px4ParamTiles(
              context,
              names: names,
              parameters: parameters,
              mavType: mavType,
              autopilotType: autopilot,
              setParameterSync: widget.setParameterSync,
              emptyMessage: loc.fcPx4ParamsNotLoaded,
            ),
          ),
          const SizedBox(height: AgcSpacing.md),
          FcSettingsInfoBanner(
            icon: Icons.lightbulb_outline,
            message:
                AppText.ui('提示：完整 DroneCAN/Cyphal 配置与节点管理在 PX4 推荐使用 QGC Actuator / DroneCAN 工具或直接编辑全部参数。'),
          ),
        ],
      ),
    );
  }
}
